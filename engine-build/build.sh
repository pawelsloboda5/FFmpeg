#!/bin/sh
# Builds this branch for 64-bit Windows inside the container of ./Dockerfile.
#
#   docker build -t engine-build engine-build
#   docker run --rm -v "$PWD":/src:ro -v "$PWD/../out":/out engine-build [workdir]
#
# /src is this repository (read only), /out receives the result. The optional
# argument is the directory the tree is built in; two builds in two different
# directories must produce the same SHA256SUMS, and the workflow checks that.
set -eu

WORK=${1:-/work/a}
PREFIX=/opt/engine
DEPS=/opt/deps
HOST=x86_64-w64-mingw32
JOBS=$(nproc)

. /engine-build/PIN
export SOURCE_DATE_EPOCH
export TZ=UTC LC_ALL=C.UTF-8
umask 022

fetch() { # url commit dir
    mkdir -p "$3" && cd "$3"
    git init -q
    git remote add origin "$1"
    git fetch -q --depth 1 origin "$2"
    git checkout -q FETCH_HEAD
    test "$(git rev-parse HEAD)" = "$2"
}

# --- dependencies, always in the same place, static, linked into the DLLs
fetch "$ZLIB_URL" "$ZLIB_COMMIT" /opt/build/zlib
make -s -j"$JOBS" -f win32/Makefile.gcc PREFIX=$HOST- libz.a
make -s -f win32/Makefile.gcc PREFIX=$HOST- install \
     BINARY_PATH=$DEPS/bin INCLUDE_PATH=$DEPS/include LIBRARY_PATH=$DEPS/lib

fetch "$DAV1D_URL" "$DAV1D_COMMIT" /opt/build/dav1d
meson setup build --cross-file package/crossfiles/$HOST.meson \
      --buildtype release --default-library static --prefix $DEPS --libdir lib \
      -Denable_tools=false -Denable_tests=false >/dev/null
ninja -C build -j "$JOBS" install >/dev/null

fetch "$NVHEADERS_URL" "$NVHEADERS_COMMIT" /opt/build/nv-codec-headers
make -s install PREFIX=$DEPS

# --- ffmpeg, in tree, so every recorded file name is relative
mkdir -p "$WORK"
cp -a /src "$WORK/ffmpeg"
cd "$WORK/ffmpeg"
rm -rf .git

CONFIGURE="--prefix=$PREFIX --arch=x86_64 --target-os=mingw32 --cross-prefix=$HOST-  --pkg-config=pkg-config --pkg-config-flags=--static  --enable-shared --disable-static --disable-debug --disable-doc --disable-ffplay  --disable-autodetect --enable-zlib --enable-libdav1d  --enable-ffnvcodec --enable-nvenc --enable-d3d11va  --disable-pthreads --enable-w32threads  --extra-version=$PATCH_LEVEL  --extra-cflags=-I$DEPS/include"

# version.sh would ask git and the tree has none here, so the revision is named
# to make below (the Makefile passes its own REVISION to version.sh).
export PKG_CONFIG_LIBDIR=$DEPS/lib/pkgconfig

# shellcheck disable=SC2086
./configure $CONFIGURE     --extra-ldflags="-L$DEPS/lib -static-libgcc -Wl,--no-insert-timestamp"     || { tail -40 ffbuild/config.log; exit 1; }

# This recipe is the LGPL configuration. A GPL part switched on by accident
# changes what may be linked against the result, so it stops the build.
grep -q '^#define FFMPEG_LICENSE "LGPL version 2.1 or later"' config.h     || { echo "the configured license is not LGPL 2.1+"; grep FFMPEG_LICENSE config.h; exit 1; }

make -s -j"$JOBS" REVISION="$UPSTREAM_DESCRIBE"
make -s install REVISION="$UPSTREAM_DESCRIBE"

# The binaries must say which commit and patch level they are.
grep -q "\"$UPSTREAM_DESCRIBE-$PATCH_LEVEL\"" libavutil/ffversion.h     || { echo "the version string is not $UPSTREAM_DESCRIBE-$PATCH_LEVEL"; cat libavutil/ffversion.h; exit 1; }

# --- the result
rm -rf /out/dist && mkdir -p /out/dist
cp -a $PREFIX/. /out/dist/
cp COPYING.LGPLv2.1 COPYING.LGPLv3 COPYING.GPLv2 COPYING.GPLv3 LICENSE.md /out/dist/
# The DLLs carry statically linked third-party code; its notices travel with them.
mkdir -p /out/dist/third-party
cp /opt/build/zlib/LICENSE /out/dist/third-party/zlib-LICENSE.txt
cp /opt/build/dav1d/COPYING /out/dist/third-party/dav1d-COPYING.txt
sed -n '1,/\*\//p' /opt/build/nv-codec-headers/include/ffnvcodec/nvEncodeAPI.h > /out/dist/third-party/nv-codec-headers-NOTICE.txt
for doc in /usr/share/doc/mingw-w64-common/copyright /usr/share/doc/gcc-mingw-w64-x86-64-win32/copyright /usr/share/doc/gcc-mingw-w64-base/copyright; do
    if [ -f "$doc" ]; then cp "$doc" "/out/dist/third-party/$(basename "$(dirname "$doc")")-copyright.txt"; fi
done
{
    echo "This build of FFmpeg ($UPSTREAM_DESCRIBE-$PATCH_LEVEL) is licensed under the LGPL version 2.1 or later;"
    echo "see COPYING.LGPLv2.1 and LICENSE.md. Its exact source, the configure line and the build recipe are"
    echo "the branch this file was built from; BUILDINFO.txt names the commit."
    echo
    echo "Statically linked into the libraries, each under its own licence in this folder:"
    echo "  zlib $ZLIB_COMMIT (zlib licence)            zlib-LICENSE.txt"
    echo "  dav1d $DAV1D_COMMIT (BSD 2-clause)          dav1d-COPYING.txt"
    echo "  the mingw-w64 runtime and the GCC runtime library (with the GCC Runtime Library Exception)"
    echo "Compiled against, not linked: nv-codec-headers $NVHEADERS_COMMIT (MIT)   nv-codec-headers-NOTICE.txt"
} > /out/dist/third-party/NOTICE.txt
[ -s /out/dist/third-party/nv-codec-headers-NOTICE.txt ] || { echo "no licence header found in nvEncodeAPI.h"; exit 1; }
{
    echo "upstream_commit=$UPSTREAM_COMMIT"
    echo "version=$UPSTREAM_DESCRIBE-$PATCH_LEVEL"
    echo "source_date_epoch=$SOURCE_DATE_EPOCH"
    echo "zlib=$ZLIB_COMMIT"
    echo "dav1d=$DAV1D_COMMIT"
    echo "nv_codec_headers=$NVHEADERS_COMMIT"
    echo "license=$(sed -n 's/^#define FFMPEG_LICENSE "\(.*\)"/\1/p' config.h)"
    echo "configure=$(sed -n 's/^#define FFMPEG_CONFIGURATION "\(.*\)"/\1/p' config.h)"
    echo "cc=$($HOST-gcc --version | head -1)"
    echo "ld=$($HOST-ld --version | head -1)"
    echo "nasm=$(nasm -v)"
    echo "packages:"
    dpkg-query -W -f '  ${Package} ${Version}\n' | sort
} > /out/dist/BUILDINFO.txt
cd /out/dist
find . -type f ! -name SHA256SUMS | LC_ALL=C sort | xargs sha256sum > SHA256SUMS
echo "built $(wc -l < SHA256SUMS) files; ffmpeg.exe $(sha256sum bin/ffmpeg.exe | cut -c1-16)"

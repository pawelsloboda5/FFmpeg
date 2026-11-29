# The toolchain, pinned twice: the base image by digest, and every package by a
# dated snapshot of the Debian archive. Changing either line changes the output.
FROM debian:trixie-20261123@sha256:3cda3ca472ce45507a5109c6a3907093e24d9ae67d55954c9a07a45665dafba2

ENV DEBIAN_FRONTEND=noninteractive LC_ALL=C.UTF-8 TZ=UTC

RUN rm -f /etc/apt/sources.list.d/* \
 && echo 'deb [check-valid-until=no] http://snapshot.debian.org/archive/debian/20261123T000000Z trixie main' > /etc/apt/sources.list \
 && apt-get -o Acquire::Retries=8 -o Acquire::http::Dl-Limit=0 update \
 && apt-get -o Acquire::Retries=8 install -y --no-install-recommends \
      ca-certificates git make nasm pkg-config meson ninja-build \
      gcc libc6-dev \
      gcc-mingw-w64-x86-64-win32 g++-mingw-w64-x86-64-win32 binutils-mingw-w64-x86-64 mingw-w64-x86-64-dev \
 && rm -rf /var/lib/apt/lists/*

COPY build.sh PIN /engine-build/
ENTRYPOINT ["/bin/sh", "/engine-build/build.sh"]

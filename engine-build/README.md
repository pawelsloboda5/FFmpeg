# engine-build

This branch is FFmpeg at upstream commit `43dbc011fa` plus the patches listed
below, with a build recipe that produces the same bytes every time.

## What is on top of upstream

| Patch | File | Why |
|---|---|---|
| serialize the report writer and its prefix state | `fftools/opt_common.c` | `FFREPORT` lines lost their `[name @ address]` prefix on a few percent of runs |

The patch is also kept alone on the branch `upstream/report-prefix-lock`, cut
from upstream `master`, so it can be sent upstream as it stands.

## The build

- Target: 64-bit Windows, shared libraries (`av*.dll`, `sw*.dll`), `ffmpeg.exe`
  and `ffprobe.exe`, import libraries and headers.
- Licence of the result: **LGPL 2.1 or later**. The recipe enables no GPL and no
  nonfree part, and stops if `configure` reports anything else.
- External parts, each by commit in `PIN`: zlib, dav1d (AV1 decoding), the NVENC
  headers.
- zlib and dav1d are linked statically into the DLLs. Their licence texts, and a
  `NOTICE.txt` naming every third-party part, are written to `third-party/` in
  the result and belong with any copy of the binaries.
- Toolchain: mingw-w64 GCC from Debian, in a container. The base image is pinned
  by digest and the packages by a dated snapshot of the Debian archive
  (`Dockerfile`).

```
docker build -t engine-build engine-build
docker run --rm -v "$PWD":/src:ro -v "$PWD/../out":/out engine-build
```

The result is `../out/dist`, with `BUILDINFO.txt` (every input) and `SHA256SUMS`
(every output).

## Reproducible

The workflow `engine-build` builds the branch twice, on two machines and in two
different directories, and fails unless every file of the two results has the
same SHA-256. What makes that hold:

- the tree is built in place, so recorded file names are relative;
- `SOURCE_DATE_EPOCH` is the upstream commit's time, and the linker writes no
  timestamp into the PE headers;
- the version string is given (`revision=`) instead of asked from git;
- prefixes are fixed paths, because `configure` records its own command line in
  every binary;
- nothing is detected from the build machine (`--disable-autodetect`).

To move the pin: change `PIN`, rebase the patches, push, and let the workflow
say whether the new tree still reproduces.

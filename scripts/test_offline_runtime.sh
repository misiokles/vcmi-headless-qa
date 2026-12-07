#!/usr/bin/env bash
# Run in a fresh Debian 13 container with --network none.
# Exercise the exact packaged runtime and DEBs, not the build tree.
set -Eeuo pipefail
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/runtime" "$tmp/prefix" "$tmp/home"
cd /work/out/debs
sha256sum -c SHA256SUMS.txt >/dev/null
for deb in packages/*.deb; do
    dpkg-deb -x "$deb" "$tmp/prefix"
done
tar -xzf /work/out/update/runtime/compiled_runtime.tar.gz -C "$tmp/runtime"
cd "$tmp/runtime/build/bin"
export LD_LIBRARY_PATH="$PWD:$tmp/prefix/usr/lib/x86_64-linux-gnu:$tmp/prefix/usr/lib"
export QT_PLUGIN_PATH="$tmp/prefix/usr/lib/x86_64-linux-gnu/qt6/plugins"
export QT_QPA_PLATFORM=offscreen
export HOME="$tmp/home" XDG_RUNTIME_DIR="$tmp/home/runtime" LC_ALL=C.UTF-8
mkdir -m 700 "$XDG_RUNTIME_DIR"
targets=(vcmiserver generic_driver)
if [[ "${BUILD_EDITOR:-false}" == true ]]; then
    targets+=(vcmieditor "$QT_PLUGIN_PATH/platforms/libqoffscreen.so")
else
    [[ ! -e vcmieditor ]] || { echo "Unexpected editor in server-only runtime" >&2; exit 1; }
fi
for f in "${targets[@]}"; do
    [[ -f "$f" ]]
    echo "Checking $f"
    ldd "$f" | tee "$tmp/ldd.txt"
    if grep -q 'not found' "$tmp/ldd.txt"; then
        echo "Missing offline runtime dependency: $f" >&2
        exit 1
    fi
done
./vcmiserver --version | tee "$tmp/version.txt"
grep -Fq "${UPSTREAM_SHA:0:7}" "$tmp/version.txt"
./vcmiserver --help > "$tmp/server-help.txt"
grep -q -- '--dummy-run' "$tmp/server-help.txt"
if [[ "${BUILD_EDITOR:-false}" == true ]]; then
    ./vcmieditor --help > "$tmp/editor-help.txt"
    grep -q -- '--generate' "$tmp/editor-help.txt"
    echo "PASS: editor offscreen help."
fi
echo "PASS: clean Debian 13 offline extraction, dependency closure, server version/help."
echo "Game-data initialization, battles, RMG: NOT RUN (private data not present)."

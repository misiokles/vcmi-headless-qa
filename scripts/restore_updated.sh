#!/usr/bin/env bash
# Restore VCMI build/test dependencies offline from this archive.
# Intended for Debian 13 amd64, using an existing Linux toolchain, patch, unzip and dpkg-deb.
set -Eeuo pipefail
ARCHIVE_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WORK="${1:-${ARCHIVE_ROOT}/restored}"
mkdir -p "$WORK/source" "$WORK/prefix" "$WORK/packages" "$WORK/build/bin" "$WORK/data/Data" "$WORK/testing"
for exe in unzip dpkg-deb patch python3; do command -v "$exe" >/dev/null || { echo "Missing: $exe" >&2; exit 2; }; done
if [[ ! -f "$WORK/source/vcmi-develop/CMakeLists.txt" ]]; then
    unzip -q "$ARCHIVE_ROOT/source/vcmi-develop.zip" -d "$WORK/source"
fi
if [[ ! -f "$WORK/.deps_extracted" ]]; then
    unzip -q "$ARCHIVE_ROOT/dependencies/VCMI_Debian13_Libraries.zip" 'packages/*.deb' -d "$WORK/packages"
    for pkg in "$WORK"/packages/packages/*.deb; do dpkg-deb -x "$pkg" "$WORK/prefix"; done
    touch "$WORK/.deps_extracted"
fi
SRC="$WORK/source/vcmi-develop"
shopt -s nullglob
for p in "$ARCHIVE_ROOT"/patches/*.patch; do
    if patch --dry-run -R -p1 -d "$SRC" < "$p" >/dev/null 2>&1; then
        echo "Patch already applied: $(basename "$p")"
    else
        patch -p1 -d "$SRC" < "$p"
    fi
done
if [[ ! -f "$WORK/.game_texts_extracted" ]]; then
    unzip -q "$ARCHIVE_ROOT/data_user/txts.zip" -d "$WORK/data/Data"
    # The input archive uses a txts/ wrapper; flatten only .TXT files into Data.
    find "$WORK/data/Data/txts" -type f -iname '*.txt' -exec cp -n '{}' "$WORK/data/Data/" \; || true
    touch "$WORK/.game_texts_extracted"
fi
if [[ -f "$ARCHIVE_ROOT/runtime/compiled_runtime.tar.gz" && ! -f "$WORK/.compiled_runtime_extracted" ]]; then
    tar -xzf "$ARCHIVE_ROOT/runtime/compiled_runtime.tar.gz" -C "$WORK"
    touch "$WORK/.compiled_runtime_extracted"
fi
# The build output runs in development mode when launched from build/bin.
# Make the user-provided game texts visible as Data/ without duplicating them.
for rel in config Mods scripts; do
    if [[ ! -e "$WORK/build/bin/$rel" ]]; then
        ln -s "$WORK/source/vcmi-develop/$rel" "$WORK/build/bin/$rel"
    fi
done
if [[ ! -e "$WORK/build/bin/Data" ]]; then
    ln -s "$WORK/data/Data" "$WORK/build/bin/Data"
fi
cat > "$WORK/env.sh" <<ENV
#!/usr/bin/env bash
export VCMI_RESTORED_WORK="$WORK"
export LD_LIBRARY_PATH="$WORK/build/bin:$WORK/prefix/usr/lib/x86_64-linux-gnu:$WORK/prefix/usr/lib\${LD_LIBRARY_PATH:+:\$LD_LIBRARY_PATH}"
export PKG_CONFIG_PATH="$WORK/prefix/usr/lib/x86_64-linux-gnu/pkgconfig:$WORK/prefix/usr/lib/pkgconfig\${PKG_CONFIG_PATH:+:\$PKG_CONFIG_PATH}"
export VCMI_HEADLESS_TEST_STUB_MEDIA=1
ENV
chmod +x "$WORK/env.sh"
echo "Restored at: $WORK"
echo "For next steps: source '$WORK/env.sh'; see scripts/check_server.sh"

#!/usr/bin/env bash
# Restore a private base plus CI update into a NEW Debian 13 amd64 directory.
set -Eeuo pipefail
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
WORK=${1:-"$ROOT/restored"}
mkdir -p "$WORK"
WORK=$(cd "$WORK" && pwd)
if [[ -e "$WORK/.restored" ]]; then echo "Already restored: $WORK"; exit 0; fi
if [[ -n $(ls -A "$WORK") ]]; then echo 'Use a fresh empty restore directory' >&2; exit 2; fi
for cmd in python3 unzip dpkg-deb tar sha256sum patch; do command -v "$cmd" >/dev/null; done
python3 - "$ROOT" <<'PY'
import hashlib, json, pathlib, sys
root=pathlib.Path(sys.argv[1])
for entry in json.loads((root/'MANIFEST.json').read_text())['files']:
    p=root/entry['path']
    with p.open('rb') as f: digest=hashlib.file_digest(f,'sha256').hexdigest()
    if digest!=entry['sha256'] or p.stat().st_size!=entry['bytes']:
        raise SystemExit('Manifest mismatch: '+entry['path'])
print('PASS: manifest')
PY
mkdir -p "$WORK"/{source,prefix,packages,data/Data,home,testing}
unzip -q "$ROOT/source/vcmi-develop.zip" -d "$WORK/source"
unzip -q "$ROOT/dependencies/VCMI_Debian13_Libraries.zip" -d "$WORK/packages"
(cd "$WORK/packages"; sha256sum -c SHA256SUMS.txt >/dev/null)
for deb in "$WORK"/packages/packages/*.deb; do dpkg-deb -x "$deb" "$WORK/prefix"; done
shopt -s nullglob
for patch_file in "$ROOT"/patches/*.patch; do patch --batch --forward -p1 -d "$WORK/source/vcmi-develop" < "$patch_file"; done
tar -xzf "$ROOT/runtime/compiled_runtime.tar.gz" -C "$WORK"
unzip -q "$ROOT/data_user/txts.zip" -d "$WORK/data/Data"
find "$WORK/data/Data/txts" -type f -iname '*.txt' -exec cp '{}' "$WORK/data/Data/" \;
for dir in config Mods scripts; do ln -s "$WORK/source/vcmi-develop/$dir" "$WORK/build/bin/$dir"; done
ln -s "$WORK/data/Data" "$WORK/build/bin/Data"
cp "$ROOT/testing/"*.cpp "$WORK/testing/"
cat > "$WORK/env.sh" <<EOF
export VCMI_RESTORED_WORK='$WORK'
export LD_LIBRARY_PATH='$WORK/build/bin:$WORK/prefix/usr/lib/x86_64-linux-gnu:$WORK/prefix/usr/lib'
export HOME='$WORK/home'
export XDG_CONFIG_HOME='$WORK/home/.config'
export XDG_DATA_HOME='$WORK/home/.local/share'
export XDG_CACHE_HOME='$WORK/home/.cache'
export VCMI_HEADLESS_TEST_STUB_MEDIA=1
EOF
touch "$WORK/.restored"
echo "Restored: $WORK"

#!/usr/bin/env bash
# AI-02: independent build-only profile. No proprietary assets, no engine patches.
set -Eeuo pipefail
cd /work
[[ "$UPSTREAM_SHA" =~ ^[a-f0-9]{40}$ ]]
mkdir -p out-adventure/logs out-adventure/package
exec > >(tee -a out-adventure/logs/process.log) 2>&1
export DEBIAN_FRONTEND=noninteractive
apt-get update
mapfile -t deps < scripts/dependencies.txt
apt-get install -y --no-install-recommends ca-certificates git build-essential cmake ninja-build pkg-config python3 file \
  "${deps[@]}" libsdl2-dev libsdl2-image-dev libsdl2-mixer-dev libsdl2-ttf-dev libsquish-dev
git init -q upstream-adventure
git -C upstream-adventure remote add origin https://github.com/vcmi/vcmi.git
git -C upstream-adventure fetch --no-tags --depth=1 origin "$UPSTREAM_SHA"
git -C upstream-adventure checkout --detach FETCH_HEAD
[[ $(git -C upstream-adventure rev-parse HEAD) == "$UPSTREAM_SHA" ]]
cmake -S upstream-adventure -B build-adventure -G Ninja \
  -DCMAKE_BUILD_TYPE=Release -DCMAKE_CXX_FLAGS_RELEASE='-O1 -DNDEBUG' \
  -DENABLE_CLIENT=ON -DENABLE_SERVER=ON -DENABLE_NULLKILLER2_AI=ON \
  -DENABLE_BATTLE_AI=ON -DENABLE_STUPID_AI=ON -DENABLE_MMAI=OFF \
  -DENABLE_VIDEO=OFF -DENABLE_DISCORD=OFF -DENABLE_SDL3=OFF \
  -DENABLE_EDITOR=OFF -DENABLE_LAUNCHER=OFF -DENABLE_LOBBY=OFF \
  -DENABLE_TEST=OFF -DENABLE_PCH=ON -DENABLE_MONOLITHIC_INSTALL=ON \
  -DCOPY_CONFIG_ON_BUILD=ON 2>&1 | tee out-adventure/logs/configure.log
cp build-adventure/CMakeCache.txt out-adventure/logs/
for flag in ENABLE_CLIENT ENABLE_SERVER ENABLE_NULLKILLER2_AI ENABLE_BATTLE_AI; do
  grep -qx "$flag:BOOL=ON" build-adventure/CMakeCache.txt
done
cmake --build build-adventure --target vcmiclient vcmiserver -j 2 2>&1 | tee out-adventure/logs/build.log
stage=/work/out-adventure/stage
cmake --install build-adventure --prefix "$stage"
[[ -x "$stage/vcmiclient" && -x "$stage/vcmiserver" && -d "$stage/config" && -d "$stage/Mods" && -d "$stage/scripts" ]]
export LD_LIBRARY_PATH="$stage"
export HOME=/work/out-adventure/smoke-home
export XDG_DATA_HOME="$HOME/data" XDG_CONFIG_HOME="$HOME/config" XDG_CACHE_HOME="$HOME/cache"
mkdir -p "$XDG_DATA_HOME" "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME"
for exe in vcmiclient vcmiserver; do
  (cd "$stage"; "./$exe" --version) 2>&1 | tee "out-adventure/logs/$exe-version.log"
  (cd "$stage"; "./$exe" --help) > "out-adventure/logs/$exe-help.log" 2>&1
  ldd "$stage/$exe" | tee "out-adventure/logs/$exe-ldd.log"
  if grep -q 'not found' "out-adventure/logs/$exe-ldd.log"; then exit 1; fi
done
for flag in headless testmap onlyAI; do
  grep -qi -- "--$flag" out-adventure/logs/vcmiclient-help.log
done
# Verify the archive after extracting it into a fresh directory, not only the build tree.
package=/work/out-adventure/package
tar -czf "$package/runtime.tar.gz" -C "$stage" .
mkdir -p out-adventure/recheck
tar -xzf "$package/runtime.tar.gz" -C out-adventure/recheck
for exe in vcmiclient vcmiserver; do
  (cd out-adventure/recheck; LD_LIBRARY_PATH="$PWD" "./$exe" --version; LD_LIBRARY_PATH="$PWD" "./$exe" --help >/dev/null)
done
git -C upstream-adventure archive --format=tar.gz --prefix=vcmi-develop/ -o "$package/source.tar.gz" HEAD
dpkg-query -W -f='${Package}\t${Version}\t${Architecture}\n' > "$package/DEBIAN_PACKAGES.tsv"
printf '%s\n' "${deps[@]}" libsdl2-dev libsdl2-image-dev libsdl2-mixer-dev libsdl2-ttf-dev libsquish-dev > "$package/REQUESTED_PACKAGES.txt"
# Runtime dependency archive is deliberately not claimed: package list is provenance,
# not a complete offline Debian package cache. Private data remain outside CI.
python3 - <<'PY'
import json, pathlib, hashlib, os
p=pathlib.Path('/work/out-adventure/package')
status={'source_commit':os.environ['UPSTREAM_SHA'],'profile':'adventure-ai','os':'Debian 13 amd64','patches':[],'client':True,'server':True,'nullkiller2_configured':True,'battle_ai_configured':True,'build':'PASS','version_help_ldd':'PASS','archive_smoke':'PASS','game_data':'NOT RUN','adventure_ai_runtime':'NOT RUN','mod_regression':'NOT RUN','offline_dependency_bundle':False}
(p/'STATUS_BUILD.json').write_text(json.dumps(status,indent=2)+'\n')
manifest=[{'path':f.name,'bytes':f.stat().st_size,'sha256':hashlib.file_digest(f.open('rb'),'sha256').hexdigest()} for f in sorted(p.iterdir()) if f.is_file()]
(p/'MANIFEST.json').write_text(json.dumps({'format':'vcmi-adventure-ai-build-v1','files':manifest},indent=2)+'\n')
PY
(cd "$package"; sha256sum *.tar.gz *.tsv *.txt *.json > SHA256SUMS.txt; sha256sum -c SHA256SUMS.txt)
echo "AI-02 BUILD/ARCHIVE SMOKE PASS; actual gameplay NOT RUN"

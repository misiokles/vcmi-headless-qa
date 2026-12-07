#!/usr/bin/env bash
set -Eeuo pipefail
cd /work
[[ "${UPSTREAM_SHA:-}" =~ ^[0-9a-f]{40}$ ]]
mkdir -p out/logs out/release out/update/{source,runtime,dependencies,patches,logs}
exec > >(tee -a out/logs/build-process.log) 2>&1
export DEBIAN_FRONTEND=noninteractive
apt-get update
mapfile -t deps < scripts/dependencies.txt
apt-get install -y --no-install-recommends ca-certificates git build-essential cmake ninja-build pkg-config python3 zip unzip patch "${deps[@]}"
# Keep the same package inventory as the original offline environment, with current installed versions.
mapfile -t offline < scripts/offline-packages.txt
apt-get install -y --no-install-recommends "${offline[@]}"
editor=OFF
targets=(vcmiserver)
if [[ "${BUILD_EDITOR:-false}" == true ]]; then
  editor=ON
  targets+=(vcmieditor)
  apt-get install -y --no-install-recommends qt6-base-dev
# Include the installed recursive Depends/Pre-Depends closure, not just
# package names beginning with libqt6. QtCore also needs libb2-1, for example.
apt-get install -y --no-install-recommends libb2-1
apt-cache depends --recurse --installed --no-recommends --no-suggests \
  --no-conflicts --no-breaks --no-replaces --no-enhances \
  qt6-base-dev libb2-1 > /tmp/qt-dependency-closure.txt
mapfile -t qt_closure < <(awk '/^[a-zA-Z0-9][a-zA-Z0-9.+:-]*$/ {print}' /tmp/qt-dependency-closure.txt | sort -u)
mapfile -t offline < <(
    {
      printf '%s\n' "${offline[@]}"
      dpkg-query -W -f='${binary:Package}\n' | grep -E '^(libqt6|qt6-):?|^libb2-1(:|$)'
      for pkg in "${qt_closure[@]}"; do
        if [[ $(dpkg-query -W -f='${db:Status-Status}' "$pkg" 2>/dev/null || true) == installed ]]; then
          dpkg-query -W -f='${binary:Package}\n' "$pkg"
        fi
      done
    } | sort -u
)
fi
mkdir -p /work/out/debs/packages
cd /work/out/debs/packages
for name in "${offline[@]}"; do
    version=$(dpkg-query -W -f='${Version}' "$name")
    apt-get download "$name=$version"
done
cd /work/out/debs
cp /work/scripts/dependencies.txt REQUESTED_PACKAGES.txt
printf 'Debian 13 amd64\n' > ARCHITECTURE.txt
printf 'Debian APT; versions from build container\n' > ORIGIN.txt
sha256sum packages/*.deb > SHA256SUMS.txt
for f in packages/*.deb; do dpkg-deb -f "$f" Package Version Architecture | paste -sd '\t'; done > DOWNLOADED_PACKAGES.tsv
zip -q -r /work/out/update/dependencies/VCMI_Debian13_Libraries.zip .
cd /work
git init -q upstream
git -C upstream remote add origin https://github.com/vcmi/vcmi.git
git -C upstream fetch --no-tags --depth=1 origin "$UPSTREAM_SHA"
git -C upstream checkout --detach FETCH_HEAD
[[ $(git -C upstream rev-parse HEAD) == "$UPSTREAM_SHA" ]]
git -C upstream archive --format=zip --prefix=vcmi-develop/ -o /work/out/update/source/vcmi-develop.zip HEAD
# Keep patches isolated to this test build; stop on ambiguity instead of force applying.
for p in /work/patches/*.patch; do
  if git -C upstream apply --check "$p"; then
    git -C upstream apply "$p"
    cp "$p" out/update/patches/
    echo "APPLIED $(basename "$p")"
  elif git -C upstream apply --reverse --check "$p"; then
    echo "ALREADY PRESENT UPSTREAM $(basename "$p")"
  else
    echo "BLOCKED: patch needs review: $p" >&2; exit 1
  fi
done
cmake -S upstream -B build -G Ninja \
 -DCMAKE_BUILD_TYPE=Release -DCMAKE_CXX_FLAGS_RELEASE='-O0 -DNDEBUG' \
 -DENABLE_CLIENT=OFF -DENABLE_SERVER=ON -DENABLE_EDITOR="$editor" -DENABLE_TEMPLATE_EDITOR=OFF -DENABLE_TRANSLATIONS=OFF \
 -DENABLE_LAUNCHER=OFF -DENABLE_LOBBY=OFF -DENABLE_TEST=OFF \
 -DENABLE_MMAI=OFF -DENABLE_NULLKILLER2_AI=OFF -DENABLE_BATTLE_AI=ON \
 -DENABLE_PCH=ON -DCOPY_CONFIG_ON_BUILD=ON 2>&1 | tee out/logs/configure.log
cmake --build build --target "${targets[@]}" -j 2 2>&1 | tee out/logs/build.log
# Compile the external tester against the exported native BattleAI factory.
# Do not link duplicate internal BattleAI implementation objects.
c++ -std=c++20 -O0 -DNDEBUG -I /work/upstream -I /work/upstream/lib \
  -I /work/upstream/include -c /work/testing/generic_driver.cpp -o /tmp/generic_driver.o
c++ -rdynamic -o build/bin/generic_driver /tmp/generic_driver.o \
  -Wl,--start-group build/bin/libvcmiservercommon.a -L build/bin -lvcmi \
  -lboost_filesystem -lboost_program_options -lboost_iostreams -lboost_date_time \
  -lminizip -lfmt -ltbb -lz -Wl,--end-group -pthread -Wl,-rpath,'$ORIGIN'
export LD_LIBRARY_PATH=/work/build/bin
build/bin/vcmiserver --version 2>&1 | tee out/logs/version.log
build/bin/vcmiserver --help > out/logs/help.log 2>&1
ldd build/bin/vcmiserver | tee out/logs/ldd.log
if grep -q 'not found' out/logs/ldd.log; then exit 1; fi
if [[ "$editor" == ON ]]; then
QT_QPA_PLATFORM=offscreen build/bin/vcmieditor --help > out/logs/editor-help.log 2>&1
ldd build/bin/vcmieditor | tee out/logs/editor-ldd.log
if grep -q "not found" out/logs/editor-ldd.log; then exit 1; fi
fi
# Include compiled libraries, not temporary objects or original Heroes III assets.
python3 scripts/package_update.py

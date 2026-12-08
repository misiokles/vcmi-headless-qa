#!/usr/bin/env bash
# Independent native graphics profile. No engine patches or game assets.
set -Eeuo pipefail
cd /work
[[ "${UPSTREAM_SHA:-}" =~ ^[0-9a-f]{40}$ ]]
out=/work/out-sdl3
prefix=/opt/vcmi-sdl3
mkdir -p "$out"/{logs,bundle/runtime,bundle/sdk}
exec > >(tee -a "$out/logs/process.log") 2>&1
export DEBIAN_FRONTEND=noninteractive
apt-get update
mapfile -t deps < scripts/dependencies.txt
apt-get install -y --no-install-recommends ca-certificates git build-essential cmake ninja-build pkg-config python3 file binutils \
  "${deps[@]}" libsquish-dev libx11-dev libxext-dev libxrandr-dev libxcursor-dev libxi-dev libxfixes-dev libxss-dev libxtst-dev \
  libxkbcommon-dev libgl1-mesa-dev libegl1-mesa-dev libasound2-dev libpulse-dev libudev-dev \
  libpng-dev libjpeg-dev libtiff-dev libwebp-dev libfreetype-dev libharfbuzz-dev \
  libogg-dev libvorbis-dev libflac-dev libmpg123-dev libopus-dev libopusfile-dev libxmp-dev libfluidsynth-dev libwavpack-dev libgme-dev \
  xvfb xauth
mkdir -p /work/sdl3-sources
fetch_exact() {
  local repo="$1" sha="$2" dir="$3"
  git init -q "$dir"
  git -C "$dir" remote add origin "https://github.com/$repo.git"
  git -C "$dir" fetch --no-tags --depth=1 origin "$sha"
  git -C "$dir" checkout --detach FETCH_HEAD
  [[ "$(git -C "$dir" rev-parse HEAD)" == "$sha" ]]
}
export CMAKE_PREFIX_PATH="$prefix" PKG_CONFIG_PATH="$prefix/lib/pkgconfig" LD_LIBRARY_PATH="$prefix/lib"
build_sdl() {
  local name="$1" sha="$2"; shift 2
  local dir="/work/sdl3-sources/$name"
  fetch_exact "libsdl-org/$name" "$sha" "$dir"
  printf '%s\t%s\n' "$name" "$sha" >> "$out/bundle/SDL_SOURCE_COMMITS.tsv"
  cmake -S "$dir" -B "$dir/build" -G Ninja -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_INSTALL_PREFIX="$prefix" -DCMAKE_INSTALL_LIBDIR=lib -DCMAKE_PREFIX_PATH="$prefix" "$@" \
    2>&1 | tee "$out/logs/$name-configure.log"
  cmake --build "$dir/build" -j 2 2>&1 | tee "$out/logs/$name-build.log"
  cmake --install "$dir/build"
}
build_sdl SDL a962f40bbba175e9716557a25d5d7965f134a3d3 \
  -DSDL_SHARED=ON -DSDL_STATIC=OFF -DSDL_TESTS=OFF -DSDL_TEST_LIBRARY=OFF -DSDL_EXAMPLES=OFF \
  -DSDL_DEPS_SHARED=OFF -DSDL_X11=ON -DSDL_WAYLAND=OFF
build_sdl SDL_image bec9134a26c7d0f31b36d6083c25296e04cabff5 \
  -DBUILD_SHARED_LIBS=ON -DSDLIMAGE_VENDORED=OFF -DSDLIMAGE_DEPS_SHARED=OFF \
  -DSDLIMAGE_SAMPLES=OFF -DSDLIMAGE_TESTS=OFF -DSDLIMAGE_AVIF=OFF -DSDLIMAGE_JXL=OFF
build_sdl SDL_mixer cedfeef30e93db35eee6b25759117da63f8e5a4f \
  -DBUILD_SHARED_LIBS=ON -DSDLMIXER_VENDORED=OFF -DSDLMIXER_DEPS_SHARED=OFF -DSDLMIXER_TESTS=OFF
build_sdl SDL_ttf a1ce3670aec736ecbf0936c43f2f0cc53aa61e5b \
  -DBUILD_SHARED_LIBS=ON -DSDLTTF_VENDORED=OFF -DSDLTTF_SAMPLES=OFF
fetch_exact vcmi/vcmi "$UPSTREAM_SHA" /work/upstream-sdl3
cmake -S /work/upstream-sdl3 -B /work/build-sdl3 -G Ninja \
  -DCMAKE_BUILD_TYPE=Release -DCMAKE_CXX_FLAGS_RELEASE='-O1 -DNDEBUG' \
  -DCMAKE_PREFIX_PATH="$prefix" -DCMAKE_INSTALL_RPATH='$ORIGIN' \
  -DENABLE_CLIENT=ON -DENABLE_SERVER=ON -DENABLE_NULLKILLER2_AI=ON \
  -DENABLE_BATTLE_AI=ON -DENABLE_STUPID_AI=ON -DENABLE_MMAI=OFF \
  -DENABLE_VIDEO=OFF -DENABLE_DISCORD=OFF -DENABLE_SDL3=ON \
  -DENABLE_EDITOR=OFF -DENABLE_LAUNCHER=OFF -DENABLE_LOBBY=OFF \
  -DENABLE_TEST=OFF -DENABLE_PCH=ON -DENABLE_MONOLITHIC_INSTALL=ON \
  -DCOPY_CONFIG_ON_BUILD=ON 2>&1 | tee "$out/logs/configure.log"
cp /work/build-sdl3/CMakeCache.txt "$out/logs/"
grep -qx 'ENABLE_SDL3:BOOL=ON' /work/build-sdl3/CMakeCache.txt
grep -F 'Media backend: vcmisdl3' "$out/logs/configure.log"
cmake --build /work/build-sdl3 -j 2 2>&1 | tee "$out/logs/build.log"
stage="$out/bundle/runtime"
cmake --install /work/build-sdl3 --prefix "$stage"
[[ -x "$stage/vcmiclient" && -x "$stage/vcmiserver" && -d "$stage/config" && -d "$stage/Mods" && -d "$stage/scripts" ]]
cp -a "$prefix"/lib/libSDL3*.so* "$stage/"
cp -a "$prefix"/include "$out/bundle/sdk/"
cp -a "$prefix"/lib/pkgconfig "$out/bundle/sdk/"
nm -C "$stage/vcmiclient" > "$out/logs/vcmiclient-symbols.txt"
cc /work/scripts/sdl3-smoke.c -o "$stage/sdl3-smoke" -I"$prefix/include" -L"$prefix/lib" -lSDL3_image -lSDL3_ttf -lSDL3
python3 - "$stage/qa-smoke.png" <<'PY'
import sys, struct, zlib
def chunk(kind, data):
    return struct.pack(">I",len(data))+kind+data+struct.pack(">I",zlib.crc32(kind+data)&0xffffffff)
with open(sys.argv[1],"wb") as f:
    f.write(b"\x89PNG\r\n\x1a\n"+chunk(b"IHDR",struct.pack(">IIBBBBB",2,2,8,6,0,0,0))+
            chunk(b"IDAT",zlib.compress((b"\x00"+b"\xff\x00\x00\xff"*2)*2))+chunk(b"IEND",b""))
PY
export LD_LIBRARY_PATH="$stage"
export HOME="$out/smoke-home" XDG_DATA_HOME="$out/smoke-home/data" XDG_CONFIG_HOME="$out/smoke-home/config" XDG_CACHE_HOME="$out/smoke-home/cache"
mkdir -p "$XDG_DATA_HOME" "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME"
for exe in vcmiclient vcmiserver; do
  (cd "$stage"; "./$exe" --version) 2>&1 | tee "$out/logs/$exe-version.log"
  grep -F "${UPSTREAM_SHA:0:7}" "$out/logs/$exe-version.log"
  (cd "$stage"; "./$exe" --help) > "$out/logs/$exe-help.log" 2>&1
done
: > "$out/logs/ldd-all.log"
while IFS= read -r -d '' p; do
  if file -b "$p" | grep -q '^ELF'; then
    printf '\nFILE %s\n' "$p" >> "$out/logs/ldd-all.log"
    ldd "$p" >> "$out/logs/ldd-all.log" 2>&1
  fi
done < <(find "$stage" -type f -print0)
if grep -q 'not found' "$out/logs/ldd-all.log"; then exit 1; fi
ldd "$stage/vcmiclient" > "$out/logs/client-ldd.log"
for lib in SDL3 SDL3_image SDL3_mixer SDL3_ttf; do
  grep -F "lib$lib.so." "$out/logs/client-ldd.log"
done
# Record direct ELF dependencies; transitive system audio SDL2 is allowed.
: > "$out/logs/direct-needed.log"
while IFS= read -r -d '' p; do
  if file -b "$p" | grep -q '^ELF'; then
    printf '\nFILE %s\n' "$p" >> "$out/logs/direct-needed.log"
    readelf -d "$p" >> "$out/logs/direct-needed.log"
  fi
done < <(find "$stage" -type f -print0)
if grep -E 'NEEDED.*\[libSDL2[-_.]' "$out/logs/direct-needed.log"; then
  echo "Unexpected direct SDL2 dependency in bundled ELF" >&2
  exit 1
fi
grep -E 'libSDL2[-_.]' "$out/logs/client-ldd.log" || true
# Map linked system libraries to packages; local libraries are already bundled.
# dpkg-query -S also prints diversion notices. Accept only real package owners
# whose path exactly matches the query, including multiarch package names.
package_owners() {
  local p="$1"
  (dpkg-query -S "$p" 2>/dev/null || true) | awk -v path="$p" '
    {
      i = index($0, ": /")
      if (!i || substr($0, i+2) != path) next
      n = split(substr($0, 1, i-1), owners, /, */)
      for (j=1; j<=n; j++)
        if (owners[j] ~ /^[a-z0-9][a-z0-9+.-]+(:[a-z0-9][a-z0-9-]*)?$/)
          print owners[j]
    }'
}
{
  printf '%s\n' xvfb xauth libgl1-mesa-dri
  awk '/=> \// {print $3} /^[[:space:]]*\/[^ ]+ \(0x/ {print $1}' "$out/logs/ldd-all.log" | sort -u |
  while IFS= read -r p; do
    case "$p" in "$stage"/*) continue;; esac
    line="$(package_owners "$p")"
    if [[ -z "$line" ]]; then
      case "$p" in
        /lib/*|/lib64/*) alternate="/usr$p";;
        /usr/lib/*|/usr/lib64/*) alternate="${p#/usr}";;
        *) alternate="$(readlink -f "$p")";;
      esac
      line="$(package_owners "$alternate")"
    fi
    [[ -n "$line" ]] || { echo "Unmapped system library: $p" >&2; exit 1; }
    printf '%s\n' "$line"
  done
} | sort -u > "$out/runtime-packages.txt"
# Fail early if any emitted entry is not an installed binary package.
while IFS= read -r pkg; do
  [[ "$pkg" =~ ^[a-z0-9][a-z0-9+.-]+(:[a-z0-9][a-z0-9-]*)?$ ]]
  [[ "$(dpkg-query -W -f='${db:Status-Status}' "$pkg")" == installed ]]
done < "$out/runtime-packages.txt"
cp "$out/runtime-packages.txt" "$out/bundle/"
dpkg-query -W -f='${binary:Package}\t${Version}\n' > "$out/bundle/BUILD_DEBIAN_PACKAGES.tsv"
git -C /work/upstream-sdl3 archive --format=tar.gz --prefix=vcmi-develop/ -o "$out/bundle/source.tar.gz" HEAD
# Graphics smoke is intentionally deferred to the isolated verify job.
python3 - <<'PY'
import json, os, pathlib
p=pathlib.Path("/work/out-sdl3/bundle")
status={"source_commit":os.environ["UPSTREAM_SHA"],"profile":"graphics-sdl3","backend":"SDL3","os":"Debian 13 amd64","engine_patches":[],"build":"PASS","version_help_ldd":"PASS","offline_smoke":"PENDING","game_data_included":False,"vcmi_renderer_regression":"NOT RUN","gameplay":"NOT RUN","mod_regression":"NOT RUN","video_enabled":False,"discord_enabled":False,"editor_enabled":False}
(p/"STATUS_BUILD.json").write_text(json.dumps(status,indent=2)+"\n")
PY

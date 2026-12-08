# SDL3 graphics companion (PORT03C)

The mandatory baseline is VCMI 964577d2965ee50ed26e06db5bb209c670377d3d (7 Dec 2026).
This profile does not modify the existing patched headless runtime, its releases,
or its weekly schedule. It builds an unpatched client/server at the exact
published headless SHA, with SDL3 forced ON. The editor, launcher, lobby,
video/FFmpeg and Discord are disabled; this is a graphics QA profile.

- Actions → **VCMI SDL3 graphics QA**: manual input defaults to the Dec 7 SHA.
- After each successful weekly **VCMI headless QA** run, select the SHA from
  its latest published headless release. Skip if a complete SDL3 release exists.
- Publish separately as **sdl3-SHA**, never as the latest headless release.
  An already published SDL3 release is not overwritten; a manually repeated
  build is still retained as an Actions artifact.
- No PAT, commercial game assets, engine patches, or forced SDL2 fallback.
  Public SDL sources are pinned to commits matching the minimum versions from
  the Dec 7 upstream dependencies recipe (SDL 3.4.0, image 3.4.4, mixer 3.2.0,
  ttf 3.2.2). Debian dependencies are recorded, not bit-for-bit pinned.

## Restore on Debian 13 amd64

Use a fresh directory, separate from the patched headless environment.
Check SHA256SUMS.txt from the release before extraction:

    sha256sum -c SHA256SUMS.txt
    mkdir graphics-sdl3
    tar -xzf VCMI_SDL3_Runtime.tar.gz -C graphics-sdl3
    cd graphics-sdl3
    sha256sum -c DEBS_SHA256SUMS.txt
    printf 'deb [trusted=yes] file:%s ./\n' "$PWD" > /tmp/sdl3-offline.list
    apt_opts=(-o Dir::Etc::sourcelist=/tmp/sdl3-offline.list -o Dir::Etc::sourceparts=- -o Acquire::Languages=none)
    sudo apt-get "${apt_opts[@]}" update
    mapfile -t packages < runtime-packages.txt
    sudo apt-get "${apt_opts[@]}" -y --no-install-recommends install "${packages[@]}"
    sudo apt-get "${apt_opts[@]}" check
    sudo dpkg --audit
    cd runtime
    export LD_LIBRARY_PATH="$PWD"
    ./vcmiclient --version
    ldd ./vcmiclient
    SDL_VIDEO_DRIVER=x11 LIBGL_ALWAYS_SOFTWARE=1 timeout -k 5s 90s xvfb-run -a -e /dev/stderr ./sdl3-smoke ./qa-smoke.png

The build job uploads an unverified sdl3-candidate-SHA archive before verification.
It is recoverable even if the verify job fails; its offline_smoke remains PENDING.
Only a successful separate verify job creates the verified runtime artifact.
The offline verification runs in a fresh Debian 13 container with network disabled.
The X11 smoke must pass within 90 seconds; offscreen is a separate diagnostic
with a 60-second timeout and never substitutes for the mandatory X11 result.
The probe logs individual SDL calls and cleanup. Transitive SDL2 system audio
libraries are recorded; a direct SDL2 dependency in bundled ELF files is rejected.
The bundle includes a flat local APT index (Packages), verified alongside the DEBs.
Only the local file source is enabled for these commands; APT resolves dependencies
without accessing network repositories. Use an extraction path without whitespace.
The trusted local source is used only after checking the release and package hashes.
The runtime is unstripped; SDL3 headers are supplied in sdk/include for adapting
the native probes. The sdk/pkgconfig files retain their original /opt build prefix;
adjust the prefix for a relocated SDK. A compiler is not included in the offline
runtime package. Check source_commit in STATUS_BUILD.json before mixing any data.

This is **build/offline smoke**, not proof of actual VCMI rendering, scaling,
map initialization, or mod compatibility. PORT03C native tests still need to
be adapted to SDL3 and the new symbols/layout, then run against PORT03A.

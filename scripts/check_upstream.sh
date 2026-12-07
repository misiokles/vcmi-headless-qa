#!/usr/bin/env bash
set -Eeuo pipefail
upstream=https://github.com/vcmi/vcmi.git
sha=$(git ls-remote --exit-code "$upstream" refs/heads/develop | awk '{print $1}')
[[ "$sha" =~ ^[0-9a-f]{40}$ ]]
# Only a 404 means that no successful release exists. Other errors fail closed.
last_json=$(mktemp)
if gh api "repos/$GITHUB_REPOSITORY/releases/latest" > "$last_json" 2> "$last_json.err"; then
    last=$(python3 -c 'import json,sys; print(json.load(sys.stdin)["tag_name"])' < "$last_json")
    [[ "$last" =~ ^headless-[0-9a-f]{40}$ ]] || { echo "Unexpected latest release: $last"; exit 1; }
    last=${last#headless-}
else
    if grep -q 'HTTP 404' "$last_json.err"; then last=''; else cat "$last_json.err" >&2; exit 1; fi
fi
printf 'sha=%s\n' "$sha" >> "$GITHUB_OUTPUT"
build=true
if [[ "${FORCE_BUILD:-false}" == true ]]; then build=true
elif [[ "$last" == "$sha" ]]; then build=false
elif [[ -n "$last" ]]; then
    tmp=$(mktemp -d)
    git -C "$tmp" init -q
    git -C "$tmp" remote add origin "$upstream"
    git -C "$tmp" fetch --no-tags --depth=1 --filter=blob:none origin "$last" "$sha"
    git -C "$tmp" diff --name-only "$last" "$sha" > "$tmp/changed"
    cat "$tmp/changed"
    # Conservative: only documentation-only changes can be skipped.
    if ! grep -Eiqv '^(docs/|README(\.[^/]+)?$|CONTRIBUTING(\.[^/]+)?$|CHANGELOG(\.[^/]+)?$)' "$tmp/changed"; then build=false; fi
fi
printf 'build=%s\n' "$build" >> "$GITHUB_OUTPUT"
printf 'Upstream: %s\nLast build: %s\nBuild requested: %s\n' "$sha" "${last:-none}" "$build" >> "$GITHUB_STEP_SUMMARY"

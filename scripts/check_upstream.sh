#!/usr/bin/env bash
set -Eeuo pipefail
upstream=https://github.com/vcmi/vcmi.git
requested_sha=${REQUESTED_UPSTREAM_SHA:-}
if [[ -n "$requested_sha" ]]; then
    [[ "$requested_sha" =~ ^[0-9a-f]{40}$ ]] || { echo "Invalid requested upstream SHA" >&2; exit 1; }
    sha="$requested_sha"
else
    sha=$(git ls-remote --exit-code "$upstream" refs/heads/develop | awk '{print $1}')
fi
[[ "$sha" =~ ^[0-9a-f]{40}$ ]]
# Experimental runs may build a pinned commit but may not publish.
# The build itself verifies exact SHA against the official public repository.
last=''
if [[ "${FORCE_BUILD:-false}" != true ]]; then
    last_json=$(mktemp)
    trap 'rm -f "$last_json" "$last_json.err"' EXIT
    if gh api "repos/$GITHUB_REPOSITORY/releases/latest" > "$last_json" 2> "$last_json.err"; then
        last=$(python3 -c 'import json,sys; print(json.load(sys.stdin)["tag_name"])' < "$last_json")
        if [[ "$last" =~ ^headless-v2-[0-9a-f]{40}$ ]]; then
            last=${last#headless-v2-}
        elif [[ "$last" =~ ^headless-[0-9a-f]{40}$ ]]; then
            echo "Legacy release: rebuilding with native tester and offline checks" >&2
            last=""
        else
            echo "Unexpected latest release: $last" >&2; exit 1
        fi
    elif ! grep -q 'HTTP 404' "$last_json.err"; then
        cat "$last_json.err" >&2
        exit 1
    fi
fi
build=true
if [[ "${FORCE_BUILD:-false}" != true && "$last" == "$sha" ]]; then
    build=false
fi
# Exact source identity matters even for documentation-only changes.
printf 'sha=%s\nbuild=%s\n' "$sha" "$build" >> "$GITHUB_OUTPUT"
printf 'Requested SHA: %s\nTarget SHA: %s\nLast build: %s\nBuild requested: %s\n' "${requested_sha:-develop}" "$sha" "${last:-none}" "$build" >> "$GITHUB_STEP_SUMMARY"

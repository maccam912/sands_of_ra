#!/usr/bin/env bash
set -euo pipefail
# Jobs can finish out of order, so pick the highest version code across all releases.
tag=$(
    gh api --paginate --slurp 'repos/{owner}/{repo}/releases?per_page=100' |
        jq -r '[.[][] | select(.draft == false and .prerelease == false)
            | select(.tag_name | test("\\Av0[.]1[.][0-9]+\\z"))
            | {tag: .tag_name, code: (.tag_name | ltrimstr("v0.1.") | tonumber)}]
            | max_by(.code) | .tag // empty'
)
if [[ -n "$tag" ]]; then
    gh release edit "$tag" --latest
fi

#!/usr/bin/env bash
set -euo pipefail
shopt -s nullglob
directories=(releases/*)
if (( ${#directories[@]} == 0 )); then
    echo "::error::No verified Android builds available"
    exit 1
fi

failed=0
for directory in "${directories[@]}"; do
    apk="$directory/SandsOfRa.apk"
    if [[ ! -s "$apk" ]] || ! (cd "$directory" && sha256sum --strict --check SHA256SUMS.txt); then
        echo "::error::Missing APK or checksum mismatch in $directory"
        failed=1
        continue
    fi
    { read -r version; read -r code; read -r commit; } < "$directory/VERSION"
    tag="v$version"
    if gh release view "$tag" >/dev/null 2>&1; then
        echo "Release $tag already exists"
        continue
    fi
    notes="Download **SandsOfRa.apk** below to play on Android. Install over an earlier release to keep your progress.

Android build $code from $commit. Runs offline with no ads or in-app purchases."
    if ! gh release create "$tag" --target "$commit" --title "Sands of Ra $version" \
            --notes "$notes" --latest=false "$apk" "$directory/SHA256SUMS.txt"; then
        failed=1
    fi
done
exit "$failed"

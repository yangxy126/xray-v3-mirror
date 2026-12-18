#!/usr/bin/env bash
set -euo pipefail

release="$1"
commit="$2"
output="$3"

# Reuse pins from a prepared version, including a previous run whose release upload failed.
source_release="$release"
if [[ ! -d "patches/$release" || "${VERIFY_ONLY:-false}" == true ]]; then
  candidates=()
  for dir in patches/v*/; do
    candidate="${dir%/}"
    candidate="${candidate##*/}"
    base="${candidate%%-r*}"
    if [[ "$(printf '%s\n' "$release" "$base" | sort -V | tail -1)" == "$release" &&
          -f "$dir$base-control.patch" ]]; then
      candidates+=("$candidate")
    fi
  done
  if (( ${#candidates[@]} == 0 )); then
    echo "::error::No EdgePilot patch set with EdgePilot control v1 is available for $release."
    exit 1
  fi
  source_release=$(printf '%s\n' "${candidates[@]}" | sort -V | tail -1)
fi

source_dir="patches/$source_release"
source_base="${source_release%%-r*}"
source "$source_dir/sources.env"
curl -fsSL --retry 3 "https://codeload.github.com/XTLS/Xray-core/zip/$commit" -o upstream.zip
downloaded_hash=$(sha256sum upstream.zip | cut -d ' ' -f1)
if [[ "$commit" == "$XRAY_COMMIT" ]]; then
  [[ "$downloaded_hash" == "$XRAY_SHA256" ]]
elif [[ "$source_release" == "$release" ]]; then
  echo "::error::Upstream $release moved after EdgePilot pinned it."
  exit 1
fi

mkdir -p "$output"
for suffix in .patch -burst-fallback.patch -burst-rounds.patch -readback.patch -runtime.patch -control.patch; do
  cp "$source_dir/$source_base$suffix" "$output/$release$suffix"
done
cat > "$output/sources.env" <<EOF
XRAY_COMMIT=$commit
XRAY_SHA256=$downloaded_hash
RULES_COMMIT=$RULES_COMMIT
GEOIP_SHA256=$GEOIP_SHA256
GEOSITE_SHA256=$GEOSITE_SHA256
EOF
echo "Prepared EdgePilot patches from $source_release for $release ($commit)."

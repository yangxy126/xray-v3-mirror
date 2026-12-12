#!/usr/bin/env bash
set -euo pipefail

version_pattern='v(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)'
release_pattern="^edgepilot-($version_pattern)(-r[1-9][0-9]*)?$"

latest=$(gh api repos/XTLS/Xray-core/releases/latest --jq .tag_name)
if [[ ! "$latest" =~ ^$version_pattern$ ]]; then
  echo "::error::Unsupported Xray upstream release tag: $latest"
  exit 1
fi

if [[ "${VERIFY_ONLY:-false}" != true ]]; then
  releases=$(gh api --paginate "repos/$GITHUB_REPOSITORY/releases?per_page=100" \
    --jq '.[] | select(.draft == false and .prerelease == false) | .tag_name')
  while IFS= read -r tag; do
    if [[ "$tag" =~ $release_pattern ]]; then
      published="${BASH_REMATCH[1]}"
      if [[ "$(printf '%s\n' "$latest" "$published" | sort -V | tail -1)" == "$published" ]]; then
        echo "Upstream $latest is already covered by $tag."
        exit 0
      fi
    fi
  done <<< "$releases"
fi

commit=$(gh api "repos/XTLS/Xray-core/commits/$latest" --jq .sha)
[[ "$commit" =~ ^[0-9a-f]{40}$ ]]
printf 'release=%s\ncommit=%s\n' "$latest" "$commit" >> "$GITHUB_OUTPUT"

#!/usr/bin/env bash
set -euo pipefail

release="$1"
artifact="$2"
[[ "$release" =~ ^v(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$ ]]
tag="edgepilot-$release"
patch_dir="patches/$release"
if [[ -d "$patch_dir" ]]; then
  diff -qr "$patch_dir" "$artifact"
else
  if [[ "$(git rev-parse HEAD)" != "$GITHUB_SHA" ]]; then
    echo "::error::main changed during the build; rerun against the updated patch sets."
    exit 1
  fi
  cp -R "$artifact" "$patch_dir"
  git add -- "$patch_dir"
  git -c user.name='github-actions[bot]' \
    -c user.email='41898282+github-actions[bot]@users.noreply.github.com' \
    commit -m "Pin EdgePilot Xray patches for $release"
fi

if git show-ref --verify --quiet "refs/tags/$tag"; then
  # A release upload can fail after the source commit and tag were pushed.
  git merge-base --is-ancestor "refs/tags/$tag" HEAD
  git diff --exit-code "refs/tags/$tag" HEAD -- "$patch_dir"
else
  git tag "$tag"
  git push --atomic origin HEAD:refs/heads/main "refs/tags/$tag"
fi

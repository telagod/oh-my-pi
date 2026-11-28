#!/usr/bin/env bash
# sync-upstream.sh — merge upstream release $TAG into the runner branch (no push).
#
# Emits key=value lines (status=current|waiting_npm|merged|conflict and sha=<head>).
# Waits cleanly when npm prebuilt @oh-my-pi/pi-natives-*@<ver> packages are not live yet.
# On conflict, writes optional $FAILURE JSON, aborts the merge cleanly, and exits 2.
set -euo pipefail

tag="${TAG:?TAG required}"
upstream="${UPSTREAM:-can1357/oh-my-pi}"
failure="${FAILURE:-}"
ours_workflows="${OURS_WORKFLOWS:-runner-release.yml upstream-sync.yml}"

[[ "$tag" =~ ^v([0-9]+\.[0-9]+\.[0-9]+)$ ]] || {
  echo "sync-upstream: invalid tag '$tag' (expected vX.Y.Z)" >&2
  exit 1
}
ver="${BASH_REMATCH[1]}"

git rev-parse --is-inside-work-tree >/dev/null
git config user.name >/dev/null 2>&1 || git config user.name "omp-runner-sync"
git config user.email >/dev/null 2>&1 || git config user.email "omp-runner-sync@users.noreply.github.com"

git fetch -q "https://github.com/${upstream}.git" "refs/tags/${tag}:refs/tags/${tag}"

if git merge-base --is-ancestor "$tag" HEAD; then
  echo "status=current"
  echo "sha=$(git rev-parse HEAD)"
  exit 0
fi

# Ensure all 5 npm prebuilt native packages exist before merging.
for npm_target in linux-x64 linux-arm64 darwin-x64 darwin-arm64 win32-x64; do
  if ! curl -sfL -o /dev/null --retry 2 "https://registry.npmjs.org/@oh-my-pi/pi-natives-${npm_target}/${ver}"; then
    echo "sync-upstream: @oh-my-pi/pi-natives-${npm_target}@${ver} not on npm yet" >&2
    echo "status=waiting_npm"
    echo "sha=$(git rev-parse HEAD)"
    exit 0
  fi
done

ours_has() {
  local name
  for name in $ours_workflows; do
    [ "$name" = "$1" ] && return 0
  done
  return 1
}

git merge --no-ff --no-commit -m "chore(sync): merge upstream ${tag} into runner" "$tag" >/dev/null 2>&1 || true

merge_head="$(git rev-parse --git-path MERGE_HEAD)"
if [ ! -f "$merge_head" ]; then
  echo "sync-upstream: merge of ${tag} did not start" >&2
  exit 1
fi

# Keep only our own workflow files and remove upstream workflows.
mapfile -t unmerged_wf < <(git diff --name-only --diff-filter=U -- .github/workflows || true)
for f in "${unmerged_wf[@]}"; do
  [ -n "$f" ] || continue
  base="${f##*/}"
  if ours_has "$base"; then
    git checkout --ours -- "$f"
    git add -- "$f"
  else
    git rm -f -- "$f" >/dev/null
  fi
done

mapfile -t tracked_wf < <(git ls-files -- .github/workflows || true)
for f in "${tracked_wf[@]}"; do
  [ -n "$f" ] || continue
  base="${f##*/}"
  ours_has "$base" || git rm -f -- "$f" >/dev/null
done

# Let bun install reconcile workspace membership in bun.lock after merge.
if git diff --name-only --diff-filter=U -- bun.lock | grep -qx 'bun.lock'; then
  git checkout --theirs -- bun.lock
  git add -- bun.lock
fi

mapfile -t conflicts < <(git diff --name-only --diff-filter=U || true)
if [ "${#conflicts[@]}" -gt 0 ]; then
  echo "sync-upstream: conflicts in ${tag}:" >&2
  printf '  - %s\n' "${conflicts[@]}" >&2
  if [ -n "$failure" ]; then
    python3 -c '
import json, sys
path, tag, *files = sys.argv[1:]
with open(path, "w") as fh:
    json.dump({"tag": tag, "reason": "conflict", "conflicts": files}, fh, indent=2)
    fh.write("\n")
' "$failure" "$tag" "${conflicts[@]}"
  fi
  git merge --abort
  echo "status=conflict"
  echo "sha=$(git rev-parse HEAD)"
  exit 2
fi

if [ -f packages/ompweb-runner/package.json ]; then
  tmp_pkg="$(mktemp)"
  jq --arg v "$ver" '.version = $v' packages/ompweb-runner/package.json > "$tmp_pkg"
  mv "$tmp_pkg" packages/ompweb-runner/package.json
  git add packages/ompweb-runner/package.json
fi

git commit -q -m "chore(sync): merge upstream ${tag} into runner"
echo "status=merged"
echo "sha=$(git rev-parse HEAD)"

#!/usr/bin/env bash
# fetch-npm-natives.sh <target-id> <base-version>
#
# Fetches the prebuilt @oh-my-pi/pi-natives-<platform>-<arch>@<version> tarball
# from npm and places its pi_natives.*.node addon(s) into packages/natives/native/.
set -euo pipefail

target="${1:?target-id required (e.g. linux-x64, windows-x64)}"
version="${2:?base-version required (e.g. 19.2.1)}"

case "$target" in
  linux-x64|linux-arm64|darwin-x64|darwin-arm64) npm_target="$target" ;;
  windows-x64) npm_target="win32-x64" ;;
  *)
    echo "fetch-npm-natives: unsupported target '$target'" >&2
    exit 1
    ;;
esac

pkg="@oh-my-pi/pi-natives-${npm_target}"
meta_url="https://registry.npmjs.org/${pkg}/${version}"
tarball_url="$(curl -fsSL --retry 3 "$meta_url" | jq -r '.dist.tarball // empty')"
if [ -z "$tarball_url" ]; then
  echo "fetch-npm-natives: could not resolve dist.tarball for ${pkg}@${version}" >&2
  exit 1
fi

tmpdir="$(mktemp -d)"
trap 'rm -rf "$tmpdir"' EXIT

curl -fsSL --retry 3 "$tarball_url" -o "$tmpdir/native.tgz"
tar -xzf "$tmpdir/native.tgz" -C "$tmpdir"

shopt -s nullglob
addons=("$tmpdir/package"/pi_natives.*.node)
if [ "${#addons[@]}" -eq 0 ]; then
  echo "fetch-npm-natives: no pi_natives.*.node found in ${pkg}@${version}" >&2
  exit 1
fi

mkdir -p packages/natives/native
rm -f packages/natives/native/pi_natives.*.node
cp "${addons[@]}" packages/natives/native/
printf 'fetch-npm-natives: installed %s\n' "${addons[@]##*/}"

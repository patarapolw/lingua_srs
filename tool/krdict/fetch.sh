#!/usr/bin/env bash
# Puts the newest Korean Basic Dictionary (krdict), converted, in the folder
# given, for a deploy of the web demo's site (docs/web-demo.md). When
# krdict's site can't be read, keeps the copy the site has now; with none
# either, deploys without it rather than fail the whole deploy, as there is
# nothing to take away. Fails when the download can't be converted, which is
# a bug to fix rather than hide behind the old copy.
set -euo pipefail
out=${1:?Usage: fetch.sh <folder>}
# The JSON button of 사전 전체 내려받기 on krdict.korean.go.kr; no key needed.
source='https://krdict.korean.go.kr/dicBatchDownload?seq=226'
live=https://lingua-srs.polv.cc/dictionaries
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
get() { curl -fsSL --retry 3 --max-time 600 -o "$2" "$1"; }

if get "$source" "$work/krdict_json.zip" && unzip -tqq "$work/krdict_json.zip"; then
  # Plain `dart`, not `dart run` (AGENTS.md, Commands).
  dart tool/krdict/build.dart "$work/krdict_json.zip" "$out"
  exit 0
fi
echo "::warning::krdict's site couldn't be read; keeping the copy deployed."
mkdir -p "$out"
if get "$live/krdict.json" "$work/krdict.json" &&
  get "$live/krdict.jsonl.gz" "$work/krdict.jsonl.gz" &&
  gzip -t "$work/krdict.jsonl.gz"; then
  mv "$work/krdict.json" "$work/krdict.jsonl.gz" "$out/"
  exit 0
fi
echo "::warning::No krdict copy is deployed either; deploying without it."

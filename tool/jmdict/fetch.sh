#!/usr/bin/env bash
# Puts the newest JMdict, converted, in the folder given, for a deploy of
# the web demo's site (docs/web-demo.md). When JMdict's site can't be read,
# keeps the copy the site has now; fails when there is none either.
set -euo pipefail
out=${1:?Usage: fetch.sh <folder>}
source=https://www.edrdg.org/pub/Nihongo/JMdict_e_examp.gz
live=https://lingua-srs.polv.cc/dictionaries
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
get() { curl -fsSL --retry 3 --max-time 300 -o "$2" "$1"; }

if get "$source" "$work/JMdict_e_examp.gz" &&
  dart run tool/jmdict/build.dart "$work/JMdict_e_examp.gz" "$out"; then
  exit 0
fi
echo "::warning::No new JMdict; keeping the one deployed."
mkdir -p "$out"
get "$live/jmdict.json" "$out/jmdict.json"
get "$live/jmdict.jsonl.gz" "$out/jmdict.jsonl.gz"
gzip -t "$out/jmdict.jsonl.gz"

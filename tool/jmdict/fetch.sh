#!/usr/bin/env bash
# Puts the newest JMdict, converted, in the folder given, for a deploy of
# the web demo's site (docs/web-demo.md). When JMdict's site can't be read,
# keeps the copy the site has now; fails when there is none either, and
# when the download can't be converted, which is a bug to fix rather than
# hide behind the old copy.
set -euo pipefail
out=${1:?Usage: fetch.sh <folder>}
source=https://www.edrdg.org/pub/Nihongo/JMdict_e_examp.gz
live=https://lingua-srs.polv.cc/dictionaries
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
get() { curl -fsSL --retry 3 --max-time 300 -o "$2" "$1"; }

if get "$source" "$work/JMdict_e_examp.gz"; then
  # `dart`, not `dart run`: `dart run` first runs every dependency's build
  # hook, and super_clipboard's compiles Rust against GTK, which this job
  # doesn't install. The converter is plain Dart and needs none of them.
  dart tool/jmdict/build.dart "$work/JMdict_e_examp.gz" "$out"
  exit 0
fi
echo "::warning::JMdict's site couldn't be read; keeping the copy deployed."
mkdir -p "$out"
get "$live/jmdict.json" "$out/jmdict.json"
get "$live/jmdict.jsonl.gz" "$out/jmdict.jsonl.gz"
gzip -t "$out/jmdict.jsonl.gz"

#!/usr/bin/env bash
# Puts Wiktionary's Mandarin words, converted from Kaikki's extract, in the
# folder given, for a deploy of the web demo's site (docs/web-demo.md).
# Downloads the extract (156 MB, rebuilt about once a month) only when it or
# the converter has changed since the copy the site has now, which is kept
# otherwise, and when Kaikki's file can't be read. With no copy either,
# deploys without it rather than fail the whole deploy, as there is nothing
# to take away. Fails when the download can't be converted, which is a bug to
# fix rather than hide behind the old copy.
set -euo pipefail
out=${1:?Usage: fetch.sh <folder>}
# Kaikki means to drop this file for its raw data of every language (3 GB),
# which the converter reads too: github.com/tatuylonen/wiktextract/issues/1178
source=${WIKTIONARY_SOURCE:-https://kaikki.org/dictionary/Chinese/kaikki.org-dictionary-Chinese.jsonl.gz}
live=${WIKTIONARY_LIVE:-https://lingua-srs.polv.cc/dictionaries}
name=wiktionary-mandarin
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
get() { curl -fsSL --retry 3 --max-time 600 -o "$2" "$1"; }

mkdir -p "$out"
has_live=
if get "$live/$name.json" "$work/$name.json" &&
  get "$live/$name.jsonl.gz" "$work/$name.jsonl.gz" &&
  gzip -t "$work/$name.jsonl.gz"; then
  has_live=1
fi
keep() {
  if [ -n "$has_live" ]; then
    mv "$work/$name.json" "$work/$name.jsonl.gz" "$out/"
  else
    echo "::warning::No Wiktionary copy is deployed either; deploying without it."
  fi
  exit 0
}

if ! head=$(curl -fsSIL --retry 3 --max-time 60 "$source"); then
  echo "::warning::Kaikki's Chinese file couldn't be read; keeping the copy deployed."
  keep
fi
modified=$(tr -d '\r' <<<"$head" | sed -n 's/^last-modified: //Ip' | tail -1)
[ -n "$modified" ] || { echo "Kaikki didn't say when its file was made." >&2; exit 1; }
# What the copy was made from: the extract, and the code that converts it.
key=$({ echo "$modified"; cat tool/wiktionary/build.dart \
  lib/languages/mandarin/wiktionary/wiktionary_{data,json,names}.dart; } |
  sha256sum | cut -d' ' -f1)
if [ -n "$has_live" ] && grep -q "\"key\":\"$key\"" "$work/$name.json"; then
  echo "Wiktionary's words haven't changed since $modified."
  keep
fi
if ! get "$source" "$work/source.jsonl.gz" || ! gzip -t "$work/source.jsonl.gz"; then
  echo "::warning::Kaikki's Chinese file couldn't be read; keeping the copy deployed."
  keep
fi
# Plain `dart`, not `dart run` (AGENTS.md, Commands).
dart tool/wiktionary/build.dart "--date=$(date -u -d "$modified" +%F)" \
  "--key=$key" "$work/source.jsonl.gz" "$out"

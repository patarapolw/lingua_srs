#!/usr/bin/env bash
# Puts the words of each language the app has from Wiktionary, converted from
# Kaikki's extracts, in the folder given, for a deploy of the web demo's site
# (docs/web-demo.md). Downloads an extract (13 to 156 MB, rebuilt about once a
# month) only when it or the converter has changed since the copy the site has
# now, which is kept otherwise, and when Kaikki's file can't be read. With no
# copy either, deploys without that language rather than fail the whole
# deploy, as there is nothing to take away. Fails when a download can't be
# converted, which is a bug to fix rather than hide behind the old copy.
set -euo pipefail
out=${1:?Usage: fetch.sh <folder>}
# Kaikki means to drop these files for its raw data of every language (3 GB),
# which the converter reads too: github.com/tatuylonen/wiktextract/issues/1178
source=${WIKTIONARY_SOURCE:-https://kaikki.org/dictionary}
live=${WIKTIONARY_LIVE:-https://lingua-srs.polv.cc/dictionaries}
# The format is in the files' names (DictionaryFile.hosted).
format=$(sed -n 's/^  static const format = \([0-9]*\);.*/\1/p' lib/services/dictionary/wiktionary/wiktionary_data.dart)
[ -n "$format" ] || { echo "No format in lib/services/dictionary/wiktionary/wiktionary_data.dart." >&2; exit 1; }
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir -p "$out"
export out source live work format

# A Wiktionary section, which is one of Kaikki's files, and the languages made
# from it: code and name, as in WiktionaryLanguage.
sections=(
  "Chinese zh:mandarin yue:cantonese"
  "Spanish es:spanish"
  "French fr:french"
  "German de:german"
  "Italian it:italian"
  "Portuguese pt:portuguese"
  "Russian ru:russian"
  "Vietnamese vi:vietnamese"
)

get() { curl -fsSL --retry 3 --max-time 600 -o "$2" "$1"; }

# The code that converts a language.
converter() {
  local shared=lib/services/dictionary
  cat tool/wiktionary/build.dart $shared/dictionary_file.dart \
    $shared/wiktionary/wiktionary_{data,language,reader}.dart
  case $1 in
    zh) cat lib/languages/mandarin/wiktionary/{wiktionary_{json,names},mandarin_word_use}.dart \
      lib/languages/mandarin/pinyin_words.dart ;;
    yue) cat lib/languages/mandarin/wiktionary/wiktionary_{json,names}.dart \
      lib/languages/mandarin/wiktionary/mandarin_word_use.dart \
      lib/languages/mandarin/pinyin_words.dart \
      lib/languages/cantonese/wiktionary/cantonese_{wiktionary_json,word_use}.dart ;;
    *) cat $shared/wiktionary/wiktionary_word{s_json,_use}.dart ;;
  esac
}

keep() {
  local name=wiktionary-$1-$format
  if [ -e "$work/$name.live" ]; then
    mv "$work/$name.json" "$work/$name.jsonl.gz" "$out/"
  else
    echo "::warning::No copy of $name is deployed either; deploying without it."
  fi
}

section() {
  set -euo pipefail
  local section=$1 head modified= language code name key
  shift
  local url=$source/$section/kaikki.org-dictionary-$section.jsonl.gz
  local extract=$work/$section.jsonl.gz
  if head=$(curl -fsSIL --retry 3 --max-time 60 "$url"); then
    modified=$(tr -d '\r' <<<"$head" | sed -n 's/^last-modified: //Ip' | tail -1)
    [ -n "$modified" ] || { echo "Kaikki didn't say when its $section file was made." >&2; exit 1; }
  else
    echo "::warning::Kaikki's $section file couldn't be read; keeping the copy deployed."
  fi
  for language in "$@"; do
    code=${language%:*} name=${language#*:}
    local file=wiktionary-$name-$format
    if get "$live/$file.json" "$work/$file.json" &&
      get "$live/$file.jsonl.gz" "$work/$file.jsonl.gz" &&
      gzip -t "$work/$file.jsonl.gz"; then
      touch "$work/$file.live"
    fi
    if [ -z "$modified" ]; then
      keep "$name"
      continue
    fi
    # What the copy was made from: the extract, and the converter.
    key=$({ echo "$modified"; converter "$code"; } | sha256sum | cut -d' ' -f1)
    if [ -e "$work/$file.live" ] && grep -q "\"key\":\"$key\"" "$work/$file.json"; then
      echo "Wiktionary's words of $name haven't changed since $modified."
      keep "$name"
      continue
    fi
    # One download at a time, not to strain Kaikki, while others convert.
    if [ ! -e "$extract" ] &&
      { ! flock "$work/lock" curl -fsSL --retry 3 --max-time 600 -o "$extract" "$url" ||
        ! gzip -t "$extract"; }; then
      echo "::warning::Kaikki's $section file couldn't be read; keeping the copy deployed."
      rm -f "$extract"
      keep "$name"
      continue
    fi
    # Plain `dart`, not `dart run` (AGENTS.md, Commands).
    dart tool/wiktionary/build.dart "--language=$code" \
      "--date=$(date -u -d "$modified" +%F)" "--key=$key" "$extract" "$out"
  done
  rm -f "$extract"
}
export -f get converter keep section

# As many at once as there are cores; xargs fails when one does.
printf '%s\n' "${sections[@]}" |
  xargs -P "$(nproc)" -L 1 bash -c 'section "$@"' _

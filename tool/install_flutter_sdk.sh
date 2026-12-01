#!/usr/bin/env bash
# Installs the Flutter SDK on Linux, for running `flutter analyze` and
# `flutter test` in a Claude cloud session when it pays off. See AGENTS.md.
#
#   tool/install_flutter_sdk.sh [channel]   # default: stable
#
# Reads the channel's current release from Google's release list on
# storage.googleapis.com, downloads its archive (about 1.5 GB), checks it
# against the listed SHA-256 and extracts it into $FLUTTER_SDK_DIR (default
# ~/.flutter-sdk), outside the repository. Prints the path of the `flutter`
# binary. Does nothing if that release is there already.
set -euo pipefail

base=https://storage.googleapis.com/flutter_infra_release/releases
dest=${FLUTTER_SDK_DIR:-$HOME/.flutter-sdk}
channel=${1:-stable}
curl_get() { curl -fsSL --retry 4 --retry-delay 2 --retry-all-errors "$@"; }

[[ $(uname -s) == Linux ]] || { echo "Linux only." >&2; exit 1; }
case "$(uname -m)" in
  x86_64 | amd64) arch=x64 ;;
  aarch64 | arm64) arch=arm64 ;;
  *) echo "Unsupported CPU: $(uname -m)" >&2; exit 1 ;;
esac

# Prints "<hash> <version> <sha256> <archive>" for the channel's current
# release on this CPU.
release=$(curl_get "$base/releases_linux.json" | python3 -c '
import json, sys
channel, arch = sys.argv[1], sys.argv[2]
d = json.load(sys.stdin)
h = d["current_release"][channel]
for r in d["releases"]:
    if r["hash"] == h and r.get("dart_sdk_arch", "x64") == arch:
        print(r["hash"], r["version"], r["sha256"], r["archive"])
        break
' "$channel" "$arch")
[[ -n $release ]] || { echo "No $channel release for linux-$arch." >&2; exit 1; }
read -r hash version sha archive <<<"$release"

if [[ -x $dest/bin/flutter ]] &&
  [[ $(git -C "$dest" rev-parse HEAD 2>/dev/null) == "$hash" ]]; then
  echo "$dest/bin/flutter"
  exit 0
fi

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
file=$tmp/$(basename "$archive")

echo "Downloading Flutter $version ($channel, linux-$arch)..." >&2
curl_get -o "$file" "$base/$archive"
actual=$(sha256sum "$file" | cut -d' ' -f1)
if [[ $actual != "$sha" ]]; then
  echo "Checksum mismatch for $archive: expected $sha, got $actual." >&2
  exit 1
fi

# --no-same-owner: as root (cloud sessions), tar would otherwise keep the
# archive's owner, and git then rejects the SDK with "detected dubious
# ownership", which stops `flutter` from starting.
tar -xJf "$file" -C "$tmp" --no-same-owner
rm -f "$file"
rm -rf "$dest"
mkdir -p "$(dirname "$dest")"
mv "$tmp/flutter" "$dest"
echo "Installed Flutter $version in $dest." >&2
echo "$dest/bin/flutter"

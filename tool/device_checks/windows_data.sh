#!/usr/bin/env bash
# Backs up and restores the Windows app's data around an automated check.
#
#   tool/device_checks/windows_data.sh backup    # before the check
#   tool/device_checks/windows_data.sh restore   # after it, and between runs
#
# The backup goes next to the data, in lingua.srs-check-backup, with an md5
# list of its files. Restore puts the data back as it was and compares the
# files with that list. Both refuse while the app is running. Run from Git Bash.
set -euo pipefail

data_root="${APPDATA:?APPDATA is not set}/cc.polv"
data="$data_root/lingua.srs"
backup="$data_root/lingua.srs-check-backup"
sums="$backup.md5"

if tasklist 2>/dev/null | grep -qi '^lingua_srs\.exe'; then
  echo "lingua_srs.exe is running; close it first." >&2
  exit 1
fi

checksums() (cd "$1" && find . -type f -exec md5sum {} + | sort -k2)

case "${1:-}" in
  backup)
    if [ -e "$backup" ]; then
      echo "$backup already exists: restore or remove it first." >&2
      exit 1
    fi
    cp -a "$data" "$backup"
    checksums "$backup" >"$sums"
    echo "Backed up $(wc -l <"$sums") files to $backup"
    ;;
  restore)
    [ -f "$sums" ] || { echo "No backup at $backup." >&2; exit 1; }
    rm -rf "$data"
    cp -a "$backup" "$data"
    if checksums "$data" | diff -q - "$sums" >/dev/null; then
      echo "Restored $(wc -l <"$sums") files; they match the backup."
    else
      echo "Restored, but the files differ from the backup's md5 list." >&2
      exit 1
    fi
    ;;
  discard)
    rm -rf "$backup" "$sums"
    echo "Removed the backup."
    ;;
  *)
    echo "Usage: $0 backup|restore|discard" >&2
    exit 2
    ;;
esac

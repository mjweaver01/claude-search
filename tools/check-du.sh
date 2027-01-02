#!/bin/sh
# Checks the scanner's totals against `du` on made-up trees, and on any
# folders you name. It only lists: nothing is opened, changed or deleted
# outside the temporary folder it makes for itself.
#
#   tools/check-du.sh               the made-up trees
#   tools/check-du.sh ~/some/folder the made-up trees, then that folder
#
# Three numbers are compared for each tree:
#   disk     with `du -sk`: space on disk, each hard-linked file once
#   length   with the lengths `stat` gives for every file and symlink,
#            each hard-linked file once
#   du -skA  is printed beside the length. It is always a little more: du
#            rounds each thing up to 512 bytes and adds the folders themselves.
set -eu
cd "$(dirname "$0")/.."

BLOOD="${BLOOD:-$(command -v blood || true)}"
for place in "$HOME/.blood/bin/blood" "$HOME/.local/blood/blood"; do
    if [ -z "$BLOOD" ] && [ -x "$place" ]; then BLOOD="$place"; fi
done
if [ -z "$BLOOD" ]; then echo "blood was not found" >&2; exit 1; fi

WORK="$(mktemp -d)"
trap 'chmod -R u+rwx "$WORK" 2>/dev/null; rm -rf "$WORK"' EXIT
"$BLOOD" build --release blood_search.files.tool.main -o "$WORK/files" >/dev/null

bad=0
check() {
    label="$1"; dir="$2"
    out="$("$WORK/files" "$dir")"
    ours_kb="$(printf '%s\n' "$out" | awk '$1 == "disk_kb" { print $2 }')"
    ours_len="$(printf '%s\n' "$out" | awk '$1 == "len_bytes" { print $2 }')"
    items="$(printf '%s\n' "$out" | awk '$1 == "items" { print $2 }')"
    ms="$(printf '%s\n' "$out" | awk '$1 == "scan_ms" { print $2 }')"
    du_kb="$(du -sk "$dir" 2>/dev/null | awk '{ print $1 }')"
    du_a="$(du -skA "$dir" 2>/dev/null | awk '{ print $1 }')"
    stat_len="$(find "$dir" \( -type f -o -type l \) -print0 2>/dev/null | xargs -0 stat -f '%i %z' 2>/dev/null | sort -u | awk '{ s += $2 } END { print s + 0 }')"
    verdict="same"
    if [ "$ours_kb" != "$du_kb" ] || [ "$ours_len" != "$stat_len" ]; then verdict="DIFFERS"; bad=1; fi
    printf '%-22s %s   disk %s KB (du %s)   length %s (stat %s, du -skA %s KB)   %s items, %s ms\n' \
        "$label" "$verdict" "$ours_kb" "$du_kb" "$ours_len" "$stat_len" "$du_a" "$items" "$ms"
}

# Made-up trees.
T="$WORK/plain"; mkdir -p "$T/a/b/c" "$T/d"
head -c 5000 /dev/urandom > "$T/a/one"; head -c 123456 /dev/urandom > "$T/a/b/two"
head -c 1 /dev/urandom > "$T/a/b/c/tiny"; : > "$T/d/empty"
check "plain" "$T"

T="$WORK/hard-links"; mkdir -p "$T/x" "$T/y/z"
head -c 300000 /dev/urandom > "$T/y/z/file"
ln "$T/y/z/file" "$T/x/same"; ln "$T/y/z/file" "$T/y/again"
check "hard links" "$T"

T="$WORK/symlink-loop"; mkdir -p "$T/a/b"
head -c 70000 /dev/urandom > "$T/a/b/file"
ln -s "$T/a" "$T/a/b/up"; ln -s "../.." "$T/a/b/round"; ln -s "$T/a/b/file" "$T/link"; ln -s "/nowhere" "$T/broken"
check "symlink loop" "$T"

T="$WORK/sparse"; mkdir -p "$T"
dd if=/dev/zero of="$T/holes" bs=1 count=1 seek=50000000 2>/dev/null
head -c 9000 /dev/urandom > "$T/solid"
check "sparse file" "$T"

T="$WORK/unreadable"; mkdir -p "$T/open" "$T/locked/inside"
head -c 4000 /dev/urandom > "$T/open/file"; head -c 8000 /dev/urandom > "$T/locked/inside/hidden"
chmod 000 "$T/locked"
check "unreadable folder" "$T"
chmod 700 "$T/locked"

T="$WORK/names"; mkdir -p "$T/🎉 party/naïve café" "$T/.hidden folder"
head -c 700 /dev/urandom > "$T/🎉 party/naïve café/日本語.txt"
head -c 33 /dev/urandom > "$T/.hidden folder/.dot"; head -c 2 /dev/urandom > "$T/ space "
check "emoji names" "$T"

T="$WORK/many"; mkdir -p "$T"
i=0; while [ "$i" -lt 40 ]; do
    mkdir -p "$T/d$i/sub"; j=0
    while [ "$j" -lt 50 ]; do head -c $((j * 37 + i + 1)) /dev/urandom > "$T/d$i/sub/f$j"; j=$((j + 1)); done
    i=$((i + 1))
done
check "2,000 small files" "$T"

for dir in "$@"; do check "your folder" "$dir"; done
exit "$bad"

#!/usr/bin/env bash
# Fails if a file in the given directory needs a newer glibc than 2.28 or a newer macOS than 11.0.
set -euo pipefail

case "$(uname -s)" in
    Linux)
        limit=2.28
        versions() { objdump -T "$1" 2>/dev/null | grep -o 'GLIBC_[0-9.]*' | sed 's/GLIBC_//' || true; }
        ;;
    Darwin)
        limit=11.0
        versions() { otool -l "$1" 2>/dev/null | awk '$1 == "minos" { print $2 }' || true; }
        ;;
    *) exit 0 ;;
esac

found=0
status=0
while IFS= read -r -d '' file; do
    newest=$(versions "$file" | sort -V | tail -n 1)
    [ -n "$newest" ] || continue
    found=$((found + 1))
    if [ "$(printf '%s\n' "$limit" "$newest" | sort -V | tail -n 1)" != "$limit" ]; then
        echo "$file needs version $newest, but the limit is $limit"
        status=1
    fi
done < <(find "$1" -type f -print0)

echo "Checked $found files against version $limit"
[ "$found" -gt 0 ] || exit 1
exit "$status"

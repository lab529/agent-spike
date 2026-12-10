#!/usr/bin/env bash
# Initialise the strictest network preset this sbx version accepts. Prints which one won.
set -uo pipefail
for preset in locked-down lockeddown deny-all deny; do
    if sbx policy init "$preset" 2>&1; then echo "policy preset: $preset"; sbx policy ls; exit 0; fi
done
echo "no deny-by-default preset accepted" >&2
exit 1

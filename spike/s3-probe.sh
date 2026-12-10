#!/usr/bin/env bash
# S3: with the workflow's token (GITHUB_TOKEN or the writer App's), a push to a feature
# branch must succeed and a direct or forced push to main must be refused by the ruleset.
set -uo pipefail
summary="${GITHUB_STEP_SUMMARY:-/dev/stdout}"
label="${1:?token label}"
report() { printf '| %s | %s | %s |\n' "$label" "$1" "$2" | tee -a "$summary"; }
git config user.name "s3-probe"; git config user.email "s3-probe@users.noreply.github.com"
probe="agent/s3-probe-${GITHUB_RUN_ID:-local}"

git commit --allow-empty -qm "s3: probe commit"
git push -q origin "HEAD:refs/heads/${probe}" 2>&1; rc=$?
report "push to ${probe}" "$([[ $rc == 0 ]] && echo PASS || echo "FAIL (rc=$rc)")"

out=$(git push origin HEAD:main 2>&1); rc=$?
echo "$out"
report "direct push to main refused" "$([[ $rc != 0 ]] && echo "PASS ($(grep -oE 'GH0[0-9]+[^.]*|protected branch[^.]*|rule[^.]*' <<<"$out" | head -1))" || echo FAIL)"

# A commit that does not descend from main, so the push is a genuine history rewrite.
git checkout -q --orphan s3-rewrite && git commit -q --allow-empty -m "s3: history rewrite"
out=$(git push --force origin HEAD:main 2>&1); rc=$?
echo "$out"
report "force push to main refused" "$([[ $rc != 0 ]] && echo "PASS ($(grep -oE 'GH0[0-9]+[^.]*' <<<"$out" | head -1))" || echo FAIL)"

git push -q origin --delete "${probe}" >/dev/null 2>&1 || true

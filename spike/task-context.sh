#!/usr/bin/env bash
# Host-side, agent job: everything the agent may read from GitHub, fetched up front with a
# read-only token, so the worker needs no GitHub credential at all.
set -euo pipefail
issue="${1:?issue}"; branch="agent/task-${issue}"; out=.task
mkdir -p "$out"
gh issue view "$issue" --json number,title,body,comments \
    --jq '"# Issue #\(.number): \(.title)\n\n\(.body)\n\n## Comments\n" + ([.comments[] | "\n### \(.author.login)\n\(.body)"] | join("\n"))' > "$out/context.md"
pr=$(gh pr list --head "$branch" --state open --json number --jq '.[0].number // empty')
if [[ -n "$pr" ]]; then
    {
        printf '\n# Open pull request #%s from this branch\n' "$pr"
        gh pr view "$pr" --json body,comments,reviews \
            --jq '"\n## Description\n\(.body)\n\n## Conversation\n" + ([.comments[], .reviews[] | select(.body != "") | "\n### \(.author.login)\n\(.body)"] | join("\n"))'
        printf '\n## Inline review comments\n'
        gh api "repos/{owner}/{repo}/pulls/${pr}/comments" --jq '.[] | "\n- \(.path):\(.line // .original_line) (\(.user.login)): \(.body)"'
    } >> "$out/context.md"
fi
gh issue view "$issue" --json title --jq .title > "$out/title"
echo "${pr}" > "$out/pr"

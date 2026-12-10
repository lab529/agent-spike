#!/usr/bin/env bash
# Host-side, review agent job: the PR, its diff and the originating issue (the spec),
# fetched with a read-only token. The reviewer gets no GitHub credential.
set -euo pipefail
pr="${1:?pr}"; out=.task; mkdir -p "$out"
gh pr view "$pr" --json number,title,body,headRefName,baseRefName \
    --jq '"# Pull request #\(.number): \(.title)\n\nbase: \(.baseRefName)  head: \(.headRefName)\n\n\(.body)"' > "$out/context.md"
issue=$(gh pr view "$pr" --json closingIssuesReferences --jq '.closingIssuesReferences[0].number // empty')
if [[ -n "$issue" ]]; then
    gh issue view "$issue" --json number,title,body \
        --jq '"\n\n# Originating issue #\(.number) (the spec): \(.title)\n\n\(.body)"' >> "$out/context.md"
fi
gh pr view "$pr" --json headRefName --jq .headRefName > "$out/head"

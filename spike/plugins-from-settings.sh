#!/usr/bin/env bash
# The project's .claude/settings.json is the one place its plugins are named: the Human's
# Claude Code reads it interactively, and the harness bakes the same set into the worker.
set -euo pipefail
f=.claude/settings.json
[[ -r $f ]] || exit 0
{
    printf 'MARKETPLACES=%s\n' "$(jq -r '[(.extraKnownMarketplaces // {})[] | .source | .repo // .url] | join(" ")' "$f")"
    printf 'PLUGINS=%s\n' "$(jq -r '[(.enabledPlugins // {}) | to_entries[] | select(.value) | .key] | join(" ")' "$f")"
} >> "${GITHUB_ENV:?}"

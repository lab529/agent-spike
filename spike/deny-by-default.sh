#!/usr/bin/env bash
# Deny all egress unless a rule (ours or the agent kit's) allows it. sbx v0.56 presets:
# allow-all, balanced, deny-all.
set -euo pipefail
sbx policy init deny-all
sbx policy ls

#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "$0")/../src/hello.sh"
[[ "$(greet)" == "hello, world" ]] || { echo "FAIL: default greeting"; exit 1; }
[[ "$(greet lex)" == "hello, lex" ]] || { echo "FAIL: named greeting"; exit 1; }
[[ "$(farewell)" == "goodbye, world" ]] || { echo "FAIL: default farewell"; exit 1; }
[[ "$(farewell lex)" == "goodbye, lex" ]] || { echo "FAIL: named farewell"; exit 1; }
echo "ok"

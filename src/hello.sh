#!/usr/bin/env bash
# Dummy code for the agent to change.
greet() { printf 'hello, %s\n' "${1:-world}"; }
farewell() { printf 'goodbye, %s\n' "${1:-world}"; }

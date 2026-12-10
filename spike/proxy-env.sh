#!/usr/bin/env bash
# Worker-side: run a command with the route to the Gateway (token minted at its start).
HTTPS_PROXY="http://$(cat /run/gateway/agent-token):default@gateway:14322"
export HTTPS_PROXY HTTP_PROXY="$HTTPS_PROXY" https_proxy="$HTTPS_PROXY" http_proxy="$HTTPS_PROXY"
exec "$@"

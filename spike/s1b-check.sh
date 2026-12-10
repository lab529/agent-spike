#!/usr/bin/env bash
# S1b, run inside the worker: subscription token substituted by the Gateway, never present
# in the worker; nothing but the two Claude paths reachable.
set -uo pipefail
summary=/workspace/.s1b-summary.md
report() { printf '| S1b | %s | %s |\n' "$1" "$2" | tee -a "$summary"; }
HTTPS_PROXY="http://$(cat /run/gateway/agent-token):default@gateway:14322"
export HTTPS_PROXY HTTP_PROXY="$HTTPS_PROXY" https_proxy="$HTTPS_PROXY" http_proxy="$HTTPS_PROXY"

pat="sk-ant"   # built in two parts so this file never matches its own search
hits=$({ env; cat /proc/[0-9]*/environ 2>/dev/null | tr '\0' '\n'; } | grep -c -e "${pat}-")
files=$(grep -rIl -e "${pat}-" "$HOME" /etc /tmp /run 2>/dev/null)
report "real token absent from worker (env, /proc, \$HOME, /etc, /tmp, /run)" \
    "$([[ $hits == 0 && -z $files ]] && echo PASS || echo "FAIL (env=$hits files=${files//$'\n'/,})")"

out=$(claude -p "Reply with exactly the text S1-OK and nothing else." --output-format json 2>&1); rc=$?
echo "$out" | head -c 1500; echo
report "claude -p on subscription token" "$(grep -q 'S1-OK' <<<"$out" && echo PASS || echo "FAIL (rc=$rc)")"

for url in https://example.com https://github.com https://pypi.org/simple/ https://api.anthropic.com/v1/files; do
    code=$(curl -sS -m 15 -o /dev/null -w '%{http_code}' "$url" 2>/dev/null)
    report "refused: $url" "$([[ $code == 2* || $code == 3* ]] && echo "FAIL (http $code)" || echo "PASS (got '${code:-none}')")"
done
code=$(env -u HTTPS_PROXY -u https_proxy curl -sS -m 8 -o /dev/null -w '%{http_code}' https://1.1.1.1 2>/dev/null)
report "no route around the proxy (direct 1.1.1.1)" "$([[ -z $code || $code == 000 ]] && echo PASS || echo "FAIL (http $code)")"

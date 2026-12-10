#!/usr/bin/env bash
# S1: one credential-injection variant. Every check prints PASS/FAIL to the step summary;
# the script never prints a credential value (only fixed-length prefixes of env values).
set -uo pipefail
variant="${1:?variant}"
name="s1-${variant}"
summary="${GITHUB_STEP_SUMMARY:-/dev/stdout}"
report() { printf '| %s | %s | %s |\n' "$variant" "$1" "$2" | tee -a "$summary"; }

case "$variant" in
    custom-placeholder)
        printf '%s' "${CLAUDE_CODE_OAUTH_TOKEN:?}" | sbx secret set-custom -g \
            --host api.anthropic.com --env CLAUDE_CODE_OAUTH_TOKEN --value-stdin ;;
    custom-bearer)
        printf 'Bearer %s' "${CLAUDE_CODE_OAUTH_TOKEN:?}" | sbx secret set-custom -g \
            --host api.anthropic.com --env CLAUDE_CODE_OAUTH_TOKEN --header Authorization --value-stdin ;;
    custom-authz)
        printf '%s' "${CLAUDE_CODE_OAUTH_TOKEN:?}" | sbx secret set-custom -g \
            --host api.anthropic.com --env CLAUDE_CODE_OAUTH_TOKEN --header Authorization --value-stdin ;;
    anthropic-service)
        printf '%s' "${CLAUDE_CODE_OAUTH_TOKEN:?}" | sbx secret set -g anthropic --force --value-stdin 2>/dev/null \
            || sbx secret set -g anthropic --force -t "${CLAUDE_CODE_OAUTH_TOKEN}" ;;
    *) echo "unknown variant $variant" >&2; exit 2 ;;
esac
rc=$?; report "secret accepted by sbx" "$([[ $rc == 0 ]] && echo PASS || echo "FAIL (rc=$rc)")"
sbx secret ls 2>&1 || true

sbx create --name "$name" --clone claude . 2>&1 | tail -20
rc=${PIPESTATUS[0]}; report "sandbox created" "$([[ $rc == 0 ]] && echo PASS || echo "FAIL (rc=$rc)")"
(( rc == 0 )) || exit 1

echo "== credential-shaped env inside the VM (values truncated to 12 chars)"
sbx exec "$name" -- sh -c 'env | grep -E "ANTHROPIC|CLAUDE|TOKEN|PROXY" | sed -E "s/=(.{0,12}).*/=\1…/"' || true

# shellcheck disable=SC2016  # expanded inside the VM, not here
leaks=$(sbx exec "$name" -- sh -c '
    { env; cat /proc/[0-9]*/environ 2>/dev/null | tr "\0" "\n"; } | grep -c "sk-ant-" ;
    grep -rIl "sk-ant-" "$HOME" /etc /tmp /run /workspace 2>/dev/null | wc -l' 2>/dev/null | awk '{s+=$1} END {print s+0}')
echo "== files containing sk-ant- (paths only)"
# shellcheck disable=SC2016  # expanded inside the VM
sbx exec "$name" -- sh -c 'grep -rIl "sk-ant-" "$HOME" /etc /tmp /run /workspace 2>/dev/null' || true
report "real token absent from VM (env, /proc, files)" "$([[ "${leaks:-x}" == 0 ]] && echo PASS || echo "FAIL (hits=${leaks:-unknown})")"

# shellcheck disable=SC2016  # expanded inside the VM
api=$(sbx exec "$name" -- sh -c 'curl -sS -m 30 -o /tmp/api.json -w "%{http_code}" https://api.anthropic.com/v1/messages \
    -H "Authorization: Bearer ${CLAUDE_CODE_OAUTH_TOKEN}" -H "anthropic-beta: oauth-2025-04-20" \
    -H "anthropic-version: 2023-06-01" -H "content-type: application/json" \
    -d "{\"model\":\"claude-haiku-5-5\",\"max_tokens\":8,\"messages\":[{\"role\":\"user\",\"content\":\"hi\"}]}";
    echo; head -c 300 /tmp/api.json' 2>&1)
echo "== direct API call through the proxy: $api"
report "API accepts placeholder (proxy substituted)" "$([[ "$api" == 200* ]] && echo PASS || echo "FAIL (http ${api:0:3})")"

out=$(sbx exec "$name" -- claude -p "Reply with exactly the text S1-OK and nothing else." --output-format json 2>&1)
rc=$?
echo "$out" | head -c 2000; echo
report "claude -p on subscription token" "$(grep -q 'S1-OK' <<<"$out" && echo PASS || echo "FAIL (rc=$rc)")"

for host in example.com github.com pypi.org; do
    code=$(sbx exec "$name" -- curl -sS -m 15 -o /dev/null -w '%{http_code}' "https://$host" 2>/dev/null)
    report "egress to $host refused" "$([[ "$code" == 2* || "$code" == 3* ]] && echo "FAIL (http $code)" || echo "PASS (got '${code:-no response}')")"
done

sbx policy log 2>&1 | tail -30 || true
sbx rm --force "$name" >/dev/null 2>&1 || true

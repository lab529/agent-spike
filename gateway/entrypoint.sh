#!/bin/sh
#
# The Gateway (ADR 0017): Agent Vault, configured from this container's own environment
# and then locked.
#
#   gateway-entrypoint SERVICES_FILE UNMATCHED_HOST_POLICY
#
# Each Identity Overlay passes these two as the service's command: — which hosts get a
# credential (gateway/services.<identity>.yaml), and what happens to every other host
# (deny for the Agent, passthrough for the Human). The credentials themselves arrive as
# this container's environment, named exactly as the services file names them, so a
# credential that changes is a container Compose recreates: a fresh Gateway, configured
# afresh. Nothing here is ever reconfigured in place.
#
# Its state lives exactly as long as the container. The database is tmpfs (compose.yaml)
# and the master password is generated here at each start, held only in this process's
# environment and the server's. Nothing survives a restart to be unlocked.
#
# Configuring it (in order, against the server this script starts):
#   - register an owner, with a random password used once and written nowhere — the
#     first account to register owns the instance, which is why the worker waits on this
#     service's healthcheck rather than on its start;
#   - close registration;
#   - store the credentials through the API, on stdin, never in argv;
#   - load the services file and set the unmatched-host policy;
#   - mint the worker's agent token and fetch the CA;
#   - delete the owner session `auth register` saved. With nobody able to log in, the
#     configuration is immutable for the Gateway's lifetime and an agent's proposals have
#     nobody to approve them.
#
# Leaves behind, in the /run/gateway volume the worker mounts read-only: the agent token
# (a capability, not a credential — useless off this Stack's network), the Gateway's CA,
# and a CA bundle of the system's roots plus the Gateway's for tools that replace their
# trust store rather than add to it. The agent token is written last; compose.yaml's
# healthcheck waits for it.

set -eu

say() { printf 'gateway: %s\n' "$*" >&2; }
die() { say "$*"; exit 1; }

[ "$#" -eq 2 ] || die "usage: gateway-entrypoint SERVICES_FILE UNMATCHED_HOST_POLICY — set command: in the Identity Overlay"
services="$1"
policy="$2"
[ -r "${services}" ] || die "no services file at ${services}"
case "${policy}" in
    deny | passthrough) ;;
    *) die "unmatched-host policy must be deny or passthrough, got ${policy}" ;;
esac

api=http://127.0.0.1:14321
proxy=127.0.0.1:14322
vault=default
out=/run/gateway

# A previous Gateway's leftovers mean nothing to this one, and the healthcheck must not
# mistake them for this one's.
rm -f "${out}/agent-token" "${out}/agent-token.tmp" "${out}/ca.pem" "${out}/ca-bundle.pem"

# Every credential the services file names, which must each be in this environment and
# non-empty — an empty one would be substituted as an empty header, and the request would
# fail far from here (ADR 0005). GIT_USER is not a credential: GitHub's git endpoint
# wants Basic auth with the token as the password and this fixed username.
names="$(grep -oE '(token|password|username): *[A-Z][A-Z0-9_]*' "${services}" \
    | sed -E 's/^[a-z]+: *//' | sort -u | grep -vx GIT_USER || true)"
[ -n "${names}" ] || die "${services} names no credential"
for name in ${names}; do
    eval "value=\${${name}:-}"
    # shellcheck disable=SC2154 # assigned by the eval above
    [ -n "${value}" ] || die "${name} is empty — route it to the gateway service in your Identity Overlay"
done
unset value

# Built now, while the values are in the environment, and the values then removed from
# it, so the server started below never carries them in its own.
credentials="$(printf '%s\n' "${names}" | jq -R . | jq -s --arg vault "${vault}" \
    '{vault: $vault, credentials: (map({(.): env[.]}) | add + {GIT_USER: "x-access-token"})}')"
for name in ${names}; do
    unset "${name}"
done

AGENT_VAULT_MASTER_PASSWORD="$(head -c 32 /dev/urandom | od -An -tx1 | tr -d ' \n')"
export AGENT_VAULT_MASTER_PASSWORD

/usr/local/bin/docker-entrypoint.sh server --host 0.0.0.0 --port 14321 &
server=$!
trap 'kill -TERM "${server}" 2>/dev/null' TERM INT

# From here on a failure must take the server down with it, or the container would sit
# there unconfigured and the healthcheck would simply never pass.
fail() { say "$*"; kill -TERM "${server}" 2>/dev/null || true; exit 1; }

i=0
until curl -fsS -o /dev/null "${api}/v1/mitm/ca.pem" 2>/dev/null; do
    i=$((i + 1))
    [ "${i}" -lt 60 ] || fail "Agent Vault did not answer on ${api} within 60s"
    kill -0 "${server}" 2>/dev/null || fail "Agent Vault exited during startup"
    sleep 1
done

say "configuring from ${services}, unmatched hosts: ${policy}"

password="$(head -c 32 /dev/urandom | od -An -tx1 | tr -d ' \n')"
printf '%s' "${password}" | agent-vault auth register --address "${api}" \
    --email owner@gateway.invalid --password-stdin >/dev/null \
    || fail "could not register the owner — has something else already reached this Gateway?"
unset password

session="${HOME}/.agent-vault/session.json"
owner_token="$(jq -r .token "${session}")"

api_call() {
    curl -fsS -X "$1" -H "Authorization: Bearer ${owner_token}" \
        -H 'Content-Type: application/json' --data-binary @- "${api}$2" >/dev/null
}

agent-vault owner config set --invite-only >/dev/null || fail "could not close registration"

printf '%s' "${credentials}" | api_call POST /v1/credentials || fail "could not store the credentials"
unset credentials

agent-vault vault service set -f "${services}" --vault "${vault}" >/dev/null \
    || fail "could not load ${services}"

# Undocumented, and without a CLI command (found in Agent Vault's handle_vaults.go). The
# default is passthrough; set either way, so the Identity Overlay's word is the one in
# force rather than an upstream default that might change.
printf '{"unmatched_host_policy":"%s"}' "${policy}" | api_call PATCH "/v1/vaults/${vault}/settings" \
    || fail "could not set the unmatched-host policy"

agent-vault agent create worker --vault "${vault}:proxy" --token-only > "${out}/agent-token.tmp" \
    || fail "could not mint the agent token"
agent-vault ca fetch --address "${api}" -o "${out}/ca.pem" >/dev/null || fail "could not fetch the CA"
cat /etc/ssl/certs/ca-certificates.crt "${out}/ca.pem" > "${out}/ca-bundle.pem"

# Lock: nobody can log in from here on.
rm -rf "${HOME}/.agent-vault"
unset owner_token

# ca fetch writes 0600; the worker runs as a different uid.
chmod 0644 "${out}/ca.pem" "${out}/ca-bundle.pem" "${out}/agent-token.tmp"

# The token must authenticate before it is published. Asked with a CONNECT to a name
# that cannot resolve: authentication happens before the Gateway looks at the
# destination, so anything but 407 answers the question, and nothing leaves the Stack.
# The token travels in a config on stdin, never in argv.
code="$(printf 'proxy-user = "%s:%s"\n' "$(cat "${out}/agent-token.tmp")" "${vault}" \
    | curl -K - -sS -o /dev/null -w '%{http_connect}' --max-time 10 \
        --proxy "http://${proxy}" --insecure https://gateway.invalid/ 2>/dev/null || true)"
case "${code}" in
    '' | 000 | 407) fail "configured the Gateway, but it does not accept the agent token it just minted" ;;
esac
mv "${out}/agent-token.tmp" "${out}/agent-token"

say "configured and locked"
wait "${server}"

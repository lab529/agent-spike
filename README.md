# agent-spike (throwaway)

Spikes deciding whether `lab529/template`'s execution layer (≈2k lines of bash: compose
Stacks, Agent Vault gateway glue, sops, task.sh, push.sh, reviewer Seat) can be replaced
by off-the-shelf parts. Dummy code only; delete this repo when the findings issue is filed.

| Spike | Question | Workflow |
|---|---|---|
| S1 | Can Docker Sandboxes (`sbx`) on a GitHub-hosted runner run `claude -p` on a **subscription** `setup-token` while the token never enters the VM, with egress denied by default? | `s1-sandbox.yml` |
| S2 | Issue label → sandboxed agent commits → host fetches → writer job (App token) pushes `agent/task-N` → PR → CI runs `mise run verify` | `s2-task.yml` |
| S3 | Does a ruleset refuse a direct and a force push to `main` from the workflow's token? | `s3-ruleset.yml` |
| S4 | Read-only sandboxed review → writer job posts an advisory PR review | `s4-review.yml` |
| S5 | A consumer repo needs only a caller workflow + `.claude/settings.json` + `mise.toml` | — |

## Usage

Source `src/hello.sh`, then call:

- `greet [name]` prints a greeting; the name defaults to `world`.

  ```bash
  greet lex   # hello, lex
  ```

- `farewell [name]` prints a farewell; the name defaults to `world`.

  ```bash
  farewell lex   # goodbye, lex
  ```

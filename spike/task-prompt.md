You are working unattended on one GitHub issue. Everything you may read from GitHub is in
/workspace/.task/context.md (the issue, its comments, and any open pull request from this
branch with its review comments). You have no GitHub access and no network beyond Claude.

Do the work the issue (and any review feedback) asks for, in /workspace. Run
`bash tests/hello.test.sh` until it passes. Commit your changes locally with a clear
message (git add + git commit). Never push. Never touch .github/.

Your final reply becomes the pull request description: what changed and why, in a few
lines.

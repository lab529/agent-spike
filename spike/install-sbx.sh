#!/usr/bin/env bash
# Install Docker Sandboxes on a GitHub-hosted ubuntu-24.04 runner and log in.
set -euo pipefail
echo 'KERNEL=="kvm", GROUP="kvm", MODE="0666", OPTIONS+="static_node=kvm"' \
    | sudo tee /etc/udev/rules.d/99-kvm4all.rules >/dev/null
sudo udevadm control --reload-rules
sudo udevadm trigger --name-match=kvm
ls -l /dev/kvm
curl -fsSL https://get.docker.com -o "${RUNNER_TEMP}/get-docker.sh"
sudo REPO_ONLY=1 sh "${RUNNER_TEMP}/get-docker.sh"
sudo apt-get install -y docker-sbx
sbx version 2>/dev/null || sbx --version
printf '%s' "${DOCKER_PAT:?}" | sbx login --username "${DOCKER_USERNAME:?}" --password-stdin

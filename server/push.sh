#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

# Serialize git operations so 2-min PCBuilders polls never collide with other updates
exec 9>/tmp/pcb-stock-git.lock
flock -w 90 9 || { echo "Git lock busy, skipping push"; exit 0; }

git config user.name "${GIT_USER_NAME:-pcb-stock-bot}"
git config user.email "${GIT_USER_EMAIL:-bot@users.noreply.github.com}"

# Ensure remote uses deploy key if present
if [[ -f /root/.ssh/pcb_stock_deploy ]]; then
  export GIT_SSH_COMMAND='ssh -i /root/.ssh/pcb_stock_deploy -o StrictHostKeyChecking=no'
  git remote set-url origin git@github.com:peoeyeshashika/pcbuilders-stock-tracker.git 2>/dev/null || true
fi

git add data
if ! git diff --staged --quiet; then
  git commit -m "chore: server poll $(date -u +'%Y-%m-%d %H:%M')"
fi

# Safely incorporate remote updates (e.g. data/sense/* updates pushed from Sri Lanka PC)
git fetch origin main
if ! git merge-base --is-ancestor origin/main HEAD; then
  git rebase --autostash origin/main || { git rebase --abort; exit 1; }
fi

if [[ "$(git rev-parse HEAD)" == "$(git rev-parse origin/main)" ]]; then
  echo "No data changes"
  exit 0
fi

if [[ -n "${GITHUB_TOKEN:-}" ]]; then
  git push "https://x-access-token:${GITHUB_TOKEN}@github.com/peoeyeshashika/pcbuilders-stock-tracker.git" HEAD:main
else
  git push origin main
fi

echo "Pushed OK"

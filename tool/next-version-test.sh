#!/usr/bin/env bash
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
repo="$(mktemp -d)"
trap 'rm -rf "$repo"' EXIT

export GIT_CONFIG_GLOBAL=/dev/null
export GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test@example.com
export GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=test@example.com

new_repo() {
  rm -rf "$repo"
  git init --quiet --initial-branch main "$repo"
  cp "$root/pyproject.toml" "$repo"
  git -C "$repo" add pyproject.toml
}

commit() { git -C "$repo" commit --quiet --allow-empty --message "$1"; }

expect() {
  local actual
  actual="$(cd "$repo" && "$root/tool/next-version.sh" 2>/dev/null)"
  if [[ "$actual" != "$2" ]]; then
    echo "FAIL $1: expected '$2', got '$actual'" >&2
    exit 1
  fi
  echo "ok   $1 -> ${2:-nothing}"
}

new_repo
commit "chore: start"
expect "no tags, only chore" ""
commit "feat: first feature"
expect "no tags, with a feature" v0.1.0

git -C "$repo" tag v0.1.0
expect "no commits since the tag" ""
commit "chore: tidy"
commit "docs: explain"
commit "ci: add job"
expect "only chore, docs and ci" ""
commit "fix: crash"
expect "fix" v0.1.1
commit "feat(ui): button"
expect "feat and fix" v0.2.0
git -C "$repo" tag v0.2.0
commit "feat!: new API"
expect "breaking change with !" v0.3.0
git -C "$repo" tag v0.3.0
commit $'fix: rename\n\nBREAKING CHANGE: old name is gone'
expect "breaking change in the footer" v0.4.0
git -C "$repo" tag v0.4.0
commit $'ci: squash of several commits\n\n* feat: listed in the body\n\n* fix: also listed'
expect "listed commits in a squash body do not count" ""
commit $'Revert "feat: something"'
expect "revert" ""
commit $'ci: squash\n\nfix: a body line of its own'
expect "body line that starts with a type" v0.4.1

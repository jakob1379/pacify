# Agent instructions

## Commits

Commit messages and PR titles follow commitizen (`cz_conventional_commits`). PRs
are squash-merged, so the PR title decides the next release; see Release in
`DEVELOPMENT.md`.

- Run `nix develop` once in every new clone or worktree before the first commit.
  It installs the `commit-msg` hook that checks the message.
- Never skip the hooks with `--no-verify`.
- Check a PR title before opening the PR: `uv run --locked cz check --message "<title>"`.

## Agent skills

### Issue tracker

Issues live in the Pacify project in Linear (team `JGA`), not in GitHub Issues. See `docs/agents/issue-tracker.md`.

### Triage labels

The five default triage labels, in Linear's `triage` label group. See `docs/agents/triage-labels.md`.

### Domain docs

Single-context: `GLOSSARY.md` and `docs/adr/` at the repo root. See `docs/agents/domain.md`.

# Issue tracker: Linear

Issues and specs for this repo live in the **Pacify** project of the **Jgalabs** team (`JGA`) in Linear. Use the Linear MCP tools for all operations. If they are unavailable, stop and say so; don't file in GitHub Issues instead.

The open GitHub issues are older copies of Linear issues. Don't file new ones there.

## Conventions

- **Create an issue**: `CreateIssue` with the `JGA` team, the Pacify project, and the labels `repo › pacify` and `kind › backlog`. Search the project first to avoid duplicates.
- **Read an issue**: `RetrieveEntities` with its identifier, such as `JGA-577`. Include the comments.
- **List issues**: `ListIssues` with the `Project` view and a filter on state or label.
- **Sub-issues and blocking**: use Linear's native parent and "blocked by" relations. An issue is unblocked when every blocker is Done or Canceled.
- **Comment**: `PostComment`.
- **Labels, state, assignee**: `UpdateIssue`. Keep the labels that are already there.
- **Close**: comment with the explanation, then set the state to Done, or to Canceled when it will not be done.

The repo is public and Linear is not. Don't copy private details from Linear into commits, PRs or files.

## Pull requests as a triage surface

**PRs as a request surface: no.** _(Set to `yes` if this repo treats external PRs as feature requests; `/triage` reads this flag.)_

Pull requests live on GitHub. A `#42` is a GitHub number; a `JGA-42` is a Linear issue.

## When a skill says "publish to the issue tracker"

Create a Linear issue as in **Create an issue** above.

## When a skill says "fetch the relevant ticket"

Read it as in **Read an issue** above.

## Wayfinding operations

Used by `/wayfinder`. The **map** is a single issue with **child** issues as tickets.

- **Map**: an issue titled `Map: <topic>`, holding the Notes / Decisions-so-far / Fog body.
- **Child ticket**: a sub-issue of the map. Start its title with the type: `Research:`, `Prototype:`, `Grilling:` or `Task:`.
- **Blocking**: the "blocked by" relation.
- **Frontier query**: the map's open sub-issues with no assignee and no open blocker, in map order; the first wins.
- **Claim**: assign the issue to the current user, the session's first write.
- **Resolve**: comment with the answer, set the state to Done, then add a context pointer (gist + link) under the map's `## Decisions so far` heading.

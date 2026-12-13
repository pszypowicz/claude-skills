# The companion skill

A companion holds the facts of one fork, so that the generic skill can stay
generic. It lives in the user's personal skills directory, outside the fork:
`$CLAUDE_CONFIG_DIR/skills/<fork>-fork-private/SKILL.md`, or
`~/.claude/skills/<fork>-fork-private/SKILL.md` by default.

## What a companion must supply

| Section      | Contents                                                                                                                                          |
| ------------ | ------------------------------------------------------------------------------------------------------------------------------------------------- |
| Layout       | The local path and the remotes. How to fetch upstream. The branch and its shape, linear or merges. The anchor. The release and archive tag names. |
| Keep rules   | What the fork carries, what it drops, and how sure a bug fix must be before the fork carries it.                                                  |
| Verification | The full verification of the head, the build and test of one commit, and any runtime verification.                                                |
| Release      | Each step, in order, with the steps that need the user's approval marked.                                                                         |
| Codex        | A Codex model that replaces the latest Astra, or nothing.                                                                                         |
| Review hints | Bug classes found in this code base before. Every reviewer brief gets them.                                                                       |
| Gotchas      | Conflict spots, slow or flaky builds, and tool quirks from earlier upgrades.                                                                      |

## Asking for the facts

If no companion exists, ask for the Layout, Keep rules, Verification and
Release facts in one message. Read what the repository can answer first: the
remotes, the branches, the tags, and the build and test scripts. Ask only for
the rest. Then offer to write the companion with this template. If the user
agrees, write it.

## Template

```markdown
---
name: <fork>-fork-private
description: Facts the fork-rebase skill needs for the <project> fork - layout, keep rules, verification commands, release steps, and what earlier upgrades taught. Load it together with fork-rebase whenever the user asks to move the <project> fork onto a new upstream release.
---

# <project> fork

## Layout

- Local clone: <path>. Remotes: origin <url>, upstream <url>.
- Fetch upstream: <command>.
- Branch: <name>. Shape: <linear stack on an upstream tag, or merges of topic branches>.
- Anchor: <upstream tag>. Upstream release tags match <pattern>.
- Fork release tags: <format>. Archive tags: <format>.

## Keep rules

- <rule>

## Verification

- Full, on the head: <commands, and what a pass looks like>
- One commit on its own: <build and test command>
- Runtime: <how, or "none">

## Release

1. <step> (needs approval: <yes or no>)

## Codex

- Model: <id, or "the latest Astra">

## Review hints

- <bug class, and where it shows>

## Gotchas

- <what happened, and what to do>
```

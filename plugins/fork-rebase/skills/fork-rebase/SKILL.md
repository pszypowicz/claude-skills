---
name: fork-rebase
description: Use when moving a fork's personal patch stack onto a newer upstream release. Also covers rebasing or re-anchoring a personal or integration branch on a new upstream tag, and finding which fork commits a release made redundant.
effort: xhigh
---

# Moving a fork onto a new upstream release

## Overview

A fork carries a stack of its own commits on top of an upstream release. A new
release can make a patch redundant, break it without a textual conflict, or
expose a bug that the patch always had. A clean rebase shows none of this. If
a commit conflicts with an identical upstream change or becomes empty, the user
decides what happens to it.

This skill audits every patch against the new release before any history
changes. Two independent reviewers read each patch, and you trace what they
find in the code. The user decides the verdicts. Only then does the branch move, and every
commit is then built and tested on its own.

The core rule: the branch, its tags and its remote stay as they are until the
user approves the verdict table.

## The companion skill

The facts of one fork live in a private companion skill named
`<fork>-fork-private`. It sits in the user's personal skills directory, which is
`$CLAUDE_CONFIG_DIR/skills` or by default `~/.claude/skills`. Load the companion
first. It supplies the following:

- Layout: the branch, the remotes, how to fetch upstream, the anchor (the
  upstream release that the stack sits on), and the names of fork release tags
  and archive tags.
- Keep rules: what the fork carries and what it drops.
- Verification commands: the full verification of the head, the build and
  test of one commit, and any runtime verification.
- Release steps, with the steps that need the user's approval marked.
- Review hints and gotchas: bug classes, conflict spots and slow builds from
  earlier upgrades.

If no companion exists, ask the user for these facts in one message. Offer to
write the companion from the template in `references/companion.md`, and
continue with the answers. Do not write fork facts or notes into the fork
repository.

## Roles

This session is the coordinator, and it runs on the latest Opus at `xhigh`. It
delegates only the work that gains from a fresh context or a second model:

| Role                 | Who                                                                | What it does                                                                                      |
| -------------------- | ------------------------------------------------------------------ | ------------------------------------------------------------------------------------------------- |
| Coordinator          | This session                                                       | Preflight, triage, briefs, the review of findings, the verdict table, the rebase and the release. |
| Patch reviewer       | An Opus subagent for each patch, `xhigh`, read-only, fresh context | Answers the four questions for one patch.                                                         |
| Second reviewer      | Codex on the latest Astra for each patch, `xhigh`, read-only       | Answers the same four questions. A second model family finds other bugs.                          |
| Fix author           | An Opus subagent for each approved fix, `xhigh`, own worktree      | Writes the fix and a regression test on the new stack, and returns one `fixup!` commit.           |
| Build and test       | `scripts/each-commit.sh` as a background command                   | Builds and tests every commit. The work is mechanical, so no model runs it.                       |
| Adversarial reviewer | Codex on the latest Astra, `xhigh`, fresh thread                   | Reviews the new stack without any audit result.                                                   |

Every history change, every conflict resolution and every push stays in the
coordinator. The user sees them there, and the user's approvals apply there. A
subagent that resolves a conflict decides a verdict without the user.

## Preflight

1. Verify the model. The session and the Claude reviewers run the latest Opus
   model. Look it up with the `claude-api` skill, because model names change.
   If this session runs another model, stop. Ask the user to run `/model` with
   the latest Opus and to start again. The skill cannot switch the session
   model.
2. Effort. This skill sets `xhigh` for the turn that runs it, and reviewers get
   `xhigh` explicitly. Later turns run at the session level. If the session
   runs lower, tell the user to run `/effort xhigh`.
3. Pick the Codex model. If the companion names one, use it. Otherwise run
   `codex debug models` and take the Astra entry (a slug that ends in `-astra`)
   with the highest version whose supported levels include `xhigh`. If Codex is
   missing or not signed in, tell the user to run `/codex:setup`, and stop.
4. Fetch upstream with its tags. Find the newest release tag with the
   companion's tag pattern, and leave out the fork's own tags. If the user named
   a target, use it, and mention a newer release if one exists.
5. Find the anchor: `git merge-base <branch> <target>`. Name it with
   `git describe --tags --exact-match`. If the anchor is not a release tag, say
   so in the report.
6. List the stack and the upstream range. `references/git.md` has the
   commands. A stack that contains merges becomes linear after the rebase,
   unless the companion says to keep the merges.

## Mechanical triage

Cheap tests run before the reviews, and their results go into each reviewer's
brief. Run the bundled script in the repository. `<skill dir>` is this skill's
base directory:

```sh
bash <skill dir>/scripts/triage.sh --branch <branch> --target <target>
```

It changes nothing in the repository. It reports three things:

- Replay. The stack is cherry-picked in order onto the target in a throwaway
  worktree. Each commit applies, conflicts (with the files), or becomes empty.
  After the first conflict, each later commit is merged onto the target on its
  own.
- Patch identity. `same` marks a commit that upstream took unchanged.
- Overlap. For each commit, the upstream commits that touch the same files.

For a group of commits that upstream took as one squash, compare patch ids by
hand. `references/git.md` has the commands, and the commands for symbols.

Triage nominates candidates. It does not decide verdicts. An empty commit is a
drop candidate, and a clean apply says nothing about correctness or cost.

## Patch audit

Read `references/reviews.md` before the first launch. It has the brief that
each reviewer gets and the exact Agent tool calls.

1. Tell the user how many reviews will run, two for each patch. Group a fix
   with its follow-up commits into one patch. If a patch has the same patch id
   as an upstream commit, the match is the evidence for drop, and the patch
   gets no review.
2. For each patch, launch two reviews in parallel:
   - A Claude reviewer through the Agent tool, with the latest Opus model and
     `effort` set to `xhigh`. This skill asks for that model and effort
     explicitly.
   - A Codex reviewer through the Agent tool with `subagent_type` set to
     `codex:codex-rescue`, a fresh thread, `xhigh`, and the Codex model from the
     preflight.
3. Both reviewers get the same brief and answer four questions:
   - (a) Redundant: did upstream fix the same thing, or make the patch
     unnecessary?
   - (b) Correct: is the patch still correct on the target? This covers
     semantic conflicts, which are upstream changes to code that the patch
     calls or relies on without a textual conflict. It also covers bugs the
     patch always had.
   - (c) Cost: what does the patch add on hot paths, such as work per frame,
     per refresh, per event or per request, extra I/O or IPC calls, new awaits,
     locks or scans?
   - (d) Wanted: does the patch still meet the companion's keep rules?
4. Keep the reviews independent. A brief never contains another reviewer's
   output or your own theory.
5. Reviewers are read-only. They do not edit, build, test, commit or switch
   branches. Builds run once, in Verify.
6. Verify every finding against the code at the target before it goes in the
   table. A finding in upstream code that the patch does not make reachable
   goes to "Upstream, not ours". If the reviewers disagree, read the code. If
   the question stays open, it goes to the user.

## Verdict table and the user gate

Each patch gets one verdict:

| Verdict | Use when                                                                        |
| ------- | ------------------------------------------------------------------------------- |
| keep    | It is still needed, correct, cheap enough, and wanted.                          |
| adapt   | Part of it moved upstream, or it must follow an upstream change. Name the edit. |
| drop    | Upstream made it redundant, or the keep rules no longer want it.                |
| fix     | It has a bug on the target or had one all along. Name the fix.                  |

Write the report in this order:

1. One line on what ran: the anchor, the target, the number of patches, the
   reviews, and the triage result.
2. The table: `#`, commit and subject, verdict, reason, evidence (our file and
   symbol, the upstream commit, the code at the target), and whether the two
   reviewers agree.
3. For each adapt and fix, the exact change you propose. For a bug, fix it
   where the stale or wrong state is used. Do not only remove one path that
   reaches it. List the other paths with the same exposure, upstream code
   included.
4. "Upstream, not ours": verified findings in upstream code.
5. Open questions, each with its options.
6. What was not verified.

Then stop. Ask the user to approve or change each verdict. Do not rebase,
reset, tag or push in the same turn.

## Rebase, after approval

`references/git.md` has the commands.

1. Tag the old head as an archive, unless a release tag already points at it.
2. Turn on `rerere`, so that a repeated conflict resolution replays.
3. Rebase onto `<target>^{commit}` with the drop and adapt verdicts applied.
   Drop commits, and edit the adapt commits at their stops.
4. After each conflict, compare the staged diff with what you meant to change.
   When you edit a file, a formatter hook can rewrite all of it. Revert every
   hunk that you did not mean.
5. Launch one fix author for each approved fix, in parallel, as
   `references/reviews.md` describes. Each one returns a `fixup!` commit on the
   new stack. Read each diff, then cherry-pick it. Fold it into its patch, or
   keep it as its own commit, the way the companion says.
6. Run `git range-diff` between the old and the new stack. Every difference is
   an approved verdict or a conflict resolution that you can explain.

## Verify

1. Run the companion's full verification on the head.
2. Build and test each commit on its own. The script uses one throwaway
   worktree for every commit:

   ```sh
   bash <skill dir>/scripts/each-commit.sh --from <target> --to <branch> --command '<build and test>'
   ```

3. Measure each patch flagged under (c). Run the same workload on the target
   and on the head, and put the numbers in the report.
4. Run one adversarial Codex pass on `<target>..<branch>`, as
   `references/reviews.md` describes. Verify each finding. A verified finding
   goes to the user as a new verdict before any release.

## Release

Follow the companion's release steps. Stop for the user's explicit approval
before each of these actions:

- A force-push. First look for open pull requests on the branch.
- A tag push or a publish.
- A merge that bypasses a review, a required status, or a branch rule.

The approval of one push does not cover the next one.

## Record

Add what this upgrade taught to the companion: new conflict spots, review
hints, measurements, and changed commands. Update the anchor and the release it
records.

## Red flags

| Thought                                                   | What to do instead                                                                          |
| --------------------------------------------------------- | ------------------------------------------------------------------------------------------- |
| "The release is small, a plain rebase will do."           | Audit. A one-commit hotfix can make a fork patch redundant.                                 |
| "The rebase applied cleanly."                             | A clean apply shows nothing about redundancy, semantic conflicts or old bugs.               |
| "This commit conflicts with the same upstream change."    | That is a drop or adapt candidate. Propose it in the table, and do not resolve it yourself. |
| "I will keep only the test from the redundant commit."    | That is an adapt verdict. The user decides it.                                              |
| "I will rebase first and review the result."              | The audit reads the old branch against the target. Nothing moves before the gate.           |
| "Upstream has a similar fix."                             | Show the same patch id, or trace both code paths at the target.                             |
| "The patch shipped in a release, so it works."            | Review it as new code. Released patches carry bugs too.                                     |
| "I will give the second reviewer the first one's notes."  | Each brief stands alone. An anchored reviewer agrees instead of looking.                    |
| "The reviewers can build and test to be sure."            | Reviewers read. Builds run once, in Verify.                                                 |
| "The user asked for the upgrade, so pushing is included." | Each push and each publish needs its own approval.                                          |

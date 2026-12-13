# Reviews

## The brief

Every reviewer of one patch gets the same brief. Build it from these parts, in
this order:

1. Role. "You review one patch of a fork, for a move from `<anchor>` to
   `<target>`. This is a read-only review. Do not edit files, build, run
   tests, commit, or switch branches."
2. Repository. The path, the anchor (its commit and its tag, or "untagged"),
   the target (its tag and commit), and the branch head. The working tree holds
   the old branch. Tell the reviewer to read code at the target with
   `git show <target>:<path>` and `git grep -n <pattern> <target>`.
3. The patch. The commits with their subjects and full messages. The reviewer
   reads the diff itself with `git show <commit>`.
4. Triage. The trial replay result for these commits (applies, conflicts in
   which files, or empty) and the patch-id result.
5. Overlap. The upstream commits between the anchor and the target that touch
   the same files or symbols, one line each.
6. Keep rules, verbatim from the companion.
7. Review hints from the companion, verbatim. These are bug classes from
   earlier upgrades and belong in every brief alike.
8. The four questions:
   - (a) Redundant. Did upstream fix the same thing, or remove the need for the
     patch? Name the upstream commit and the code at the target that does it.
   - (b) Correct. Is the patch still correct on the target? Look for semantic
     conflicts: upstream changes to code that the patch calls, overrides or
     relies on, with no textual conflict. Review the patch as new code too.
     Look for state that the code captures before an await, a callback or a
     lock release and uses after it. Also look at object lifetimes, at error and
     cancellation paths, and at ordering between concurrent paths.
   - (c) Cost. Where does the patch's code run: once, per command, per event,
     per refresh, per frame or per request? Name new work on those paths, such
     as I/O, IPC or system calls, allocations, locks, awaits, and scans that
     grow with the input.
   - (d) Wanted. Does the patch still meet the keep rules?
9. The output contract. "Answer each question with a verdict, the evidence,
   and a confidence. Evidence names the file and symbol at the target, and the
   upstream commit where one applies. Confidence is 'traced in code' or
   'suspected'. For each bug, give the trigger and the effect, and name every
   other code path with the same exposure, upstream code included. End with one
   overall verdict: keep, adapt, drop or fix. If it is adapt or fix, name the
   change. Report findings only, at most 600 words."

A brief never contains the other reviewer's output, your own theory, or the
verdict you expect.

## The Claude reviewer

```text
Agent(
  subagent_type: "general-purpose",
  model: "opus",            # the Agent tool's alias for the latest Opus
  effort: "xhigh",
  description: "Review <short subject>",
  prompt: <the brief>,
  run_in_background: true,
)
```

## The Codex reviewer

The `codex:codex-rescue` subagent forwards its prompt to the Codex companion
runtime. The flags at the start of the prompt control the run, and the forwarder
removes them from the task text:

- `--fresh` starts a new Codex thread, so no earlier review leaks in.
- `--wait` keeps the Codex job in the foreground inside the forwarder, so the
  Agent result holds the review itself and no job id.
- `--effort xhigh` and `--model <id>` select the reasoning level and the model.

The forwarder adds `--write` unless the request asks for read-only work. The
brief's role line asks for that, so keep it first after the flags.

```text
Agent(
  subagent_type: "codex:codex-rescue",
  description: "Codex review <short subject>",
  prompt: "--fresh --wait --effort xhigh --model <codex model>\n\n<the brief>",
  run_in_background: true,
)
```

Launch the Claude and the Codex reviews of all patches in one message, so that
they run in parallel. You are notified as each one finishes.

A Codex safety filter can refuse a review, which then comes back empty. Run
that review again in a fresh thread on the next older Astra model, and name the
substitution in the report.

## Weighing the results

- Trace each claim to the code at the target before you use it. Reviewers
  invent call paths, and two reviewers can agree on a wrong one.
- Attribute each bug. The patch introduced it, the patch makes an upstream bug
  reachable, or upstream has it on its own. Only the first two change the
  patch's verdict. The third goes to "Upstream, not ours", and the keep rules
  decide whether to act.
- A finding that only one reviewer made is not weaker for that. Independent
  reviewers find different things.
- If the two verdicts differ and the code does not settle it, the question goes
  to the user with both positions.

## The fix author

After the user approves a fix verdict and the rebase applied the drops and
adapts, one Opus subagent writes each fix. Its brief has these parts, in this
order:

1. Role. "You write one fix for one patch of a fork. Work only in your own
   worktree. Do not push, and do not move any branch or tag."
2. Start. "Run `git switch --detach <new head>`. The patch is commit
   `<commit>` on that stack."
3. The finding, as verified and approved: the trigger, the effect, the file and
   symbol, and the fix the user approved.
4. Verification. The companion's build and test command for one commit, and
   "Add a test that fails without the fix and passes with it."
5. The output contract. The fix author commits with
   `git commit --fixup=<commit>` and reports these items:
   - the commit id and the diff stat
   - the test it added
   - the build and test result

```text
Agent(
  subagent_type: "general-purpose",
  model: "opus",
  effort: "xhigh",
  isolation: "worktree",
  description: "Fix <short subject>",
  prompt: <the fix brief>,
  run_in_background: true,
)
```

The worktree shares the repository's objects, so the coordinator can
cherry-pick the returned commit onto the branch.

## The adversarial pass

After the rebase and the per-commit builds, run one more Codex review of the
whole new stack. Use a fresh thread again, and give it no audit results:

```text
Agent(
  subagent_type: "codex:codex-rescue",
  description: "Codex adversarial review of the new stack",
  prompt: "--fresh --wait --effort xhigh --model <codex model>\n\nRead-only adversarial review. Do not edit, build, test or commit. The branch <branch> carries a fork's patches on <target>. Review <target>..<branch> as if it were a new pull request that you expect to be wrong. Look for bugs and behavior changes that these commits introduce on this base, including interactions between the commits and with upstream code they call. For each finding, give the trigger, the effect, the file and symbol, and 'traced in code' or 'suspected'. Report findings only.",
  run_in_background: true,
)
```

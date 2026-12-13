# Git commands

`$BRANCH` is the fork branch, `$ANCHOR` the upstream commit it sits on,
`$TARGET` the new release tag, and `$OLD` the branch head before the upgrade.
Write `"${TARGET}^{commit}"` wherever git needs a commit: release tags are often
annotated tags.

## Preflight lists

```sh
git fetch upstream --tags
git tag --list '<upstream tag pattern>' --sort=-v:refname | head -5
git merge-base "$BRANCH" "$TARGET"                 # the anchor
git describe --tags --exact-match "$ANCHOR"        # fails when untagged
git merge-base --is-ancestor "$ANCHOR" "$TARGET"   # the target must contain the anchor

git log --reverse --no-merges --format='%h %s' "$ANCHOR..$BRANCH"   # the stack
git log --first-parent --oneline "$ANCHOR..$BRANCH"                 # merges in it
git log --oneline "$ANCHOR..$TARGET"                                # upstream range
git diff --stat "$ANCHOR" "$TARGET"
```

The files that both sides touch:

```sh
comm -12 <(git diff --name-only "$ANCHOR" "$BRANCH" | sort) \
         <(git diff --name-only "$ANCHOR" "$TARGET" | sort)
```

## Triage

`scripts/triage.sh` runs `git cherry`, the trial replay and the overlap list in
one pass. Two checks stay manual.

A group of fork commits that upstream took as one squash has the same patch id
as the upstream commit:

```sh
git diff "<first>^" "<last>" | git patch-id --stable
for c in $(git rev-list "$ANCHOR..$TARGET"); do
  git show "$c" | git patch-id --stable
done
```

A patch id matches only an identical diff. When upstream took the same change
with different context or comments, compare the two diffs by eye.

The upstream commits that touch a symbol of the patch, also in files the patch
does not touch:

```sh
git log --oneline -G '<symbol>' "$ANCHOR..$TARGET"
```

## Rebase with the approved verdicts

Archive the old head unless a release tag already points at it:

```sh
git tag --points-at "$OLD"
git tag "archive/$BRANCH-pre-$TARGET" "$OLD"
git config rerere.enabled true
```

Drop commits by editing the todo list with a non-interactive editor. The rebase
replays the rest onto the target, and stops at each `edit` line for an
adapt. The todo list abbreviates hashes to a length that depends on the
repository, so each pattern matches a prefix and keeps the full hash:

```sh
GIT_EDITOR=true GIT_SEQUENCE_EDITOR="sed -i.bak \
    -e 's/^pick \(<drop prefix>[0-9a-f]*\) /drop \1 /' \
    -e 's/^pick \(<adapt prefix>[0-9a-f]*\) /edit \1 /'" \
  git rebase -i --onto "${TARGET}^{commit}" "${ANCHOR}^{commit}" "$BRANCH"
```

At an `edit` stop, change the files, `git add` them, and run
`git commit --amend --no-edit`, then `GIT_EDITOR=true git rebase --continue`.
Without `GIT_EDITOR=true`, git opens an editor for the message after a
conflict, and a session with no terminal waits for it.

Without drops or edits, the plain form is enough:

```sh
git rebase --onto "${TARGET}^{commit}" "${ANCHOR}^{commit}" "$BRANCH"
```

A rebase drops merge commits and replays their parents' commits in order. The
conflicts that the merges resolved come back, one commit at a time. If the
companion keeps the merge shape, add `--rebase-merges`.

At each conflict, read what you staged:

```sh
git diff --cached --stat
git diff --cached
```

Fold the fix authors' `fixup!` commits into their patches. If the companion
keeps fixes as separate commits, stop after the cherry-pick:

```sh
git cherry-pick <fixup commit> ...
GIT_EDITOR=true GIT_SEQUENCE_EDITOR=true git rebase -i --autosquash "${TARGET}^{commit}"
```

Review the result against the old stack:

```sh
git range-diff "$ANCHOR..$OLD" "${TARGET}^{commit}..$BRANCH"
```

## Build and test each commit

`scripts/each-commit.sh` checks out every commit of `<target>..<branch>` in one
throwaway worktree, so build caches inside it carry over. It runs the
companion's command at each commit, stops at the first failure unless you pass
`--keep-going`, and keeps one log per commit.

## Shell notes

- In zsh, `$TARGET:path` applies a modifier (`:h`, `:r`, `:t`) to the
  variable. Write `"${TARGET}:path"`, and `"${tag}:refs/tags/${tag}"` in a
  refspec.
- zsh does not split an unquoted variable into words. Keep a list of paths in
  an array: `paths=(a b)`, then `git log -- "${paths[@]}"`.

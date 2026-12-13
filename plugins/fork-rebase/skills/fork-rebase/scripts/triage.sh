#!/usr/bin/env bash
# Read-only triage of a fork's patch stack against a new upstream release.
set -euo pipefail

usage() {
  cat <<'EOF'
triage.sh - read-only triage of a fork's patch stack against a new upstream release

Usage:
  triage.sh --branch <ref> --target <ref> [--anchor <ref>] [--repo <dir>]

Options:
  --branch <ref>  The fork branch, at its current head.
  --target <ref>  The new upstream release tag or commit.
  --anchor <ref>  The upstream commit the stack sits on.
                  Default: the merge base of the branch and the target.
  --repo <dir>    The repository. Default: the current directory.
  -h, --help      Show this help.

Output, one line per non-merge commit of anchor..branch, oldest first:
  <commit>  <replay>  <cherry>  <subject>

  replay  applies | empty | conflicts:<files>
          The stack is cherry-picked in order onto the target in a throwaway
          worktree. After the first conflict, each later commit is merged onto
          the target on its own, and its result starts with "alone-".
  cherry  "same" when an upstream commit in anchor..target has the same patch
          id, "-" otherwise.

Then, for each commit, the upstream commits in anchor..target that touch the
same files. The branch, its tags and the working tree stay unchanged.

Example:
  bash triage.sh --branch personal --target v2.24.1
EOF
}

branch="" target="" anchor="" repo="."
while [[ $# -gt 0 ]]; do
  case "$1" in
    --branch) branch="${2:?--branch needs a value}"; shift 2 ;;
    --target) target="${2:?--target needs a value}"; shift 2 ;;
    --anchor) anchor="${2:?--anchor needs a value}"; shift 2 ;;
    --repo) repo="${2:?--repo needs a value}"; shift 2 ;;
    -h|--help) usage; exit 0 ;;
    *) echo "error: unknown argument: $1" >&2; usage >&2; exit 2 ;;
  esac
done
if [[ -z "$branch" || -z "$target" ]]; then
  echo "error: --branch and --target are required" >&2
  usage >&2
  exit 2
fi

g() { git -C "$repo" "$@"; }

branch_commit=$(g rev-parse --verify --quiet "${branch}^{commit}") || { echo "error: not a commit: $branch" >&2; exit 2; }
target_commit=$(g rev-parse --verify --quiet "${target}^{commit}") || { echo "error: not a commit: $target" >&2; exit 2; }
if [[ -z "$anchor" ]]; then
  anchor_commit=$(g merge-base "$branch_commit" "$target_commit")
else
  anchor_commit=$(g rev-parse --verify --quiet "${anchor}^{commit}") || { echo "error: not a commit: $anchor" >&2; exit 2; }
fi
target_tree=$(g rev-parse "${target_commit}^{tree}")

anchor_name=$(g describe --tags --exact-match "$anchor_commit" 2>/dev/null || echo "untagged")
echo "anchor  $(g rev-parse --short "$anchor_commit")  $anchor_name"
echo "target  $(g rev-parse --short "$target_commit")  $target"
if ! g merge-base --is-ancestor "$anchor_commit" "$target_commit"; then
  echo "warning: the target does not contain the anchor"
fi
echo "stack   $(g rev-list --count --no-merges "$anchor_commit..$branch_commit") commits, $(g rev-list --count --merges "$anchor_commit..$branch_commit") merges"
echo "range   $(g rev-list --count "$anchor_commit..$target_commit") upstream commits"
echo

# Commits whose patch id upstream already has. A plain list keeps this
# working with the bash 3.2 that macOS ships.
same=" $(g cherry "$target_commit" "$branch_commit" "$anchor_commit" | sed -n 's/^- //p' | tr '\n' ' ')"


trial=$(mktemp -d "${TMPDIR:-/tmp}/fork-triage.XXXXXX")
# shellcheck disable=SC2329  # runs from the EXIT trap
cleanup() {
  g worktree remove --force "$trial" >/dev/null 2>&1 || true
  rm -rf "$trial"
  g worktree prune >/dev/null 2>&1 || true
}
trap cleanup EXIT
g worktree add --quiet --detach "$trial" "$target_commit"

blocked=0
commits=()
while read -r c; do commits+=("$c"); done < <(g rev-list --reverse --no-merges "$anchor_commit..$branch_commit")

for c in "${commits[@]}"; do
  if [[ $blocked -eq 0 ]]; then
    if out=$(GIT_EDITOR=true git -C "$trial" cherry-pick --keep-redundant-commits "$c" 2>&1); then
      if git -C "$trial" diff --quiet HEAD~1 HEAD; then replay="empty"; else replay="applies"; fi
    else
      files=$(git -C "$trial" diff --name-only --diff-filter=U | paste -sd, -)
      git -C "$trial" cherry-pick --abort >/dev/null 2>&1 || true
      if [[ -z "$files" ]]; then
        echo "error: cherry-pick of $c failed without a conflict:" >&2
        echo "$out" >&2
        exit 1
      fi
      replay="conflicts:$files"
      blocked=1
    fi
  else
    set +e
    out=$(g merge-tree --write-tree --name-only --merge-base "${c}^" "$target_commit" "$c" 2>&1)
    rc=$?
    set -e
    if [[ $rc -eq 0 ]]; then
      if [[ "$(head -1 <<<"$out")" == "$target_tree" ]]; then replay="alone-empty"; else replay="alone-applies"; fi
    elif [[ $rc -eq 1 ]]; then
      replay="alone-conflicts:$(sed -n '2,/^$/p' <<<"$out" | sed '/^$/d' | paste -sd, -)"
    else
      echo "error: merge-tree failed for $c:" >&2
      echo "$out" >&2
      exit 1
    fi
  fi
  cherry="-"
  [[ "$same" == *" $c "* ]] && cherry="same"
  printf '%s  %s  %s  %s\n' "$(g rev-parse --short "$c")" "$replay" "$cherry" "$(g log -1 --format=%s "$c")"
done

echo
echo "Upstream commits that touch the same files:"
for c in "${commits[@]}"; do
  files=()
  while read -r f; do files+=("$f"); done < <(g diff-tree --no-commit-id --name-only -r "$c")
  echo "$(g rev-parse --short "$c") $(g log -1 --format=%s "$c")"
  if [[ ${#files[@]} -eq 0 ]]; then
    echo "    (no files)"
    continue
  fi
  overlap=$(g log --format='%h %s' "$anchor_commit..$target_commit" -- "${files[@]}")
  if [[ -z "$overlap" ]]; then
    echo "    none"
  else
    while IFS= read -r line; do echo "    $line"; done <<<"$overlap"
  fi
done

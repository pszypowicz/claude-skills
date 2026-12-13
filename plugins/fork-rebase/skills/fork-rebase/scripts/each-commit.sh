#!/usr/bin/env bash
# Build and test every commit of a range on its own, in one throwaway worktree.
set -euo pipefail

usage() {
  cat <<'EOF'
each-commit.sh - run a build and test command on every commit of a range

Usage:
  each-commit.sh --from <ref> --to <ref> --command '<shell command>'
                 [--repo <dir>] [--keep-going] [--log-dir <dir>]

Options:
  --from <ref>       The base, excluded. Usually the upstream release tag.
  --to <ref>         The last commit, included. Usually the fork branch.
  --command <cmd>    Command to run in the worktree at each commit, with bash -c.
  --repo <dir>       The repository. Default: the current directory.
  --keep-going       Run every commit, also after a failure.
  --log-dir <dir>    Keep one log per commit there. Default: a temporary
                     directory, printed at the end.
  -h, --help         Show this help.

One worktree serves every commit, so build caches inside it carry over. Prints
one line per commit, "PASS <commit> <subject>" or "FAIL <commit> <subject>",
and exits 1 if any commit fails. The branch and the working tree stay
unchanged.

Example:
  bash each-commit.sh --from v2.24.1 --to personal --command 'make'
EOF
}

from="" to="" command="" repo="." keep_going=0 log_dir=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --from) from="${2:?--from needs a value}"; shift 2 ;;
    --to) to="${2:?--to needs a value}"; shift 2 ;;
    --command) command="${2:?--command needs a value}"; shift 2 ;;
    --repo) repo="${2:?--repo needs a value}"; shift 2 ;;
    --keep-going) keep_going=1; shift ;;
    --log-dir) log_dir="${2:?--log-dir needs a value}"; shift 2 ;;
    -h|--help) usage; exit 0 ;;
    *) echo "error: unknown argument: $1" >&2; usage >&2; exit 2 ;;
  esac
done
if [[ -z "$from" || -z "$to" || -z "$command" ]]; then
  echo "error: --from, --to and --command are required" >&2
  usage >&2
  exit 2
fi

g() { git -C "$repo" "$@"; }

from_commit=$(g rev-parse --verify --quiet "${from}^{commit}") || { echo "error: not a commit: $from" >&2; exit 2; }
to_commit=$(g rev-parse --verify --quiet "${to}^{commit}") || { echo "error: not a commit: $to" >&2; exit 2; }
if [[ -z "$log_dir" ]]; then
  log_dir=$(mktemp -d "${TMPDIR:-/tmp}/each-commit-logs.XXXXXX")
else
  mkdir -p "$log_dir"
fi

wt=$(mktemp -d "${TMPDIR:-/tmp}/each-commit.XXXXXX")
# shellcheck disable=SC2329  # runs from the EXIT trap
cleanup() {
  g worktree remove --force "$wt" >/dev/null 2>&1 || true
  rm -rf "$wt"
  g worktree prune >/dev/null 2>&1 || true
}
trap cleanup EXIT
g worktree add --quiet --detach "$wt" "$from_commit"

failed=0
commits=()
while read -r c; do commits+=("$c"); done < <(g rev-list --reverse "$from_commit..$to_commit")
if [[ ${#commits[@]} -eq 0 ]]; then
  echo "error: no commits in $from..$to" >&2
  exit 2
fi

for c in "${commits[@]}"; do
  short=$(g rev-parse --short "$c")
  subject=$(g log -1 --format=%s "$c")
  git -C "$wt" checkout --quiet --detach "$c"
  if (cd "$wt" && bash -c "$command") >"$log_dir/$short.log" 2>&1; then
    echo "PASS $short $subject"
  else
    echo "FAIL $short $subject (log: $log_dir/$short.log)"
    failed=1
    [[ $keep_going -eq 1 ]] || break
  fi
done

echo "logs: $log_dir"
exit "$failed"

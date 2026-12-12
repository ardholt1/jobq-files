#!/usr/bin/env bash
# End-to-end checks for bin/jobq against a throwaway queue.
set -eu

here=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export JOBQ_ROOT="$work/queue"

failures=0
check() {
  label=$1
  want=$2
  got=$3
  if [ "$want" = "$got" ]; then
    printf 'ok   %s\n' "$label"
  else
    printf 'fail %s (want %s, got %s)\n' "$label" "$want" "$got" >&2
    failures=$((failures + 1))
  fi
}

jobq() { "$here/bin/jobq" "$@"; }
count() { jobq stats | awk -v s="$1" '$1 == s { print $2 }'; }

jobq init >/dev/null
check 'init creates pending dir' yes "$([ -d "$JOBQ_ROOT/pending" ] && printf yes || printf no)"

id=$(jobq add "refresh ssh known_hosts")
check 'add prints an id' job-00001 "$id"
check 'pending count after add' 1 "$(count pending)"

id=$(jobq claim)
check 'claim prints the id' job-00001 "$id"
check 'running count after claim' 1 "$(count running)"
check 'state field updated' running "$(sed -n 's/^state=//p' "$JOBQ_ROOT/running/$id.job")"

if jobq claim >/dev/null 2>&1; then
  check 'empty claim exits non-zero' fail ok
else
  check 'empty claim exits non-zero' ok ok
fi

jobq done "$id" --note "keys rotated" >/dev/null
check 'done count' 1 "$(count done)"
check 'note stored on done job' "keys rotated" "$(sed -n 's/^note=//p' "$JOBQ_ROOT/done/$id.job")"

jobq add "rotate host keys" --tag ssh >/dev/null
jobq add "sync dotfiles" >/dev/null
id=$(jobq claim --tag ssh)
check 'tag filter picks ssh job' job-00002 "$id"
jobq fail "$id" >/dev/null
check 'fail returns job to pending' 2 "$(count pending)"

if [ "$failures" -ne 0 ]; then
  printf '%d checks failed\n' "$failures" >&2
  exit 1
fi
printf 'all checks passed\n'

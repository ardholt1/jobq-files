# shellcheck shell=bash
# Queue primitives for jobq: plain files, three states, no daemon.

jobq_root() { printf '%s\n' "${JOBQ_ROOT:-$PWD/.jobq}"; }

jobq_init() {
  root=$(jobq_root)
  mkdir -p "$root/pending" "$root/running" "$root/done"
  printf 'queue ready at %s\n' "$root"
}

jobq_next_id() {
  root=$(jobq_root)
  lock="$root/seq.lock"
  while ! mkdir "$lock" 2>/dev/null; do
    sleep 0.05 2>/dev/null || sleep 1
  done
  seq=$(cat "$root/seq" 2>/dev/null || printf '0')
  seq=$((seq + 1))
  printf '%s\n' "$seq" > "$root/seq"
  rmdir "$lock"
  printf 'job-%05d\n' "$seq"
}

jobq_meta_get() {
  file=$1
  key=$2
  while IFS='=' read -r k v; do
    if [ "$k" = "$key" ]; then
      printf '%s\n' "$v"
      return 0
    fi
  done < "$file"
  return 1
}

jobq_meta_set() {
  file=$1
  key=$2
  value=$3
  tmp="$file.tmp"
  found=0
  while IFS='=' read -r k v; do
    if [ "$k" = "$key" ]; then
      printf '%s=%s\n' "$key" "$value"
      found=1
    else
      printf '%s=%s\n' "$k" "$v"
    fi
  done < "$file" > "$tmp"
  if [ "$found" -eq 0 ]; then
    printf '%s=%s\n' "$key" "$value" >> "$tmp"
  fi
  mv "$tmp" "$file"
}

jobq_add() {
  name=${1:-}
  if [ -z "$name" ]; then
    printf 'jobq: add needs a job name\n' >&2
    return 2
  fi
  shift
  tag=default
  while [ $# -gt 0 ]; do
    case "$1" in
      --tag) tag=${2:-default}; shift 2 ;;
      *) printf 'jobq: unknown option %s\n' "$1" >&2; return 2 ;;
    esac
  done
  root=$(jobq_root)
  [ -d "$root/pending" ] || jobq_init >/dev/null
  id=$(jobq_next_id)
  {
    printf 'id=%s\n' "$id"
    printf 'name=%s\n' "$name"
    printf 'tag=%s\n' "$tag"
    printf 'state=pending\n'
    printf 'created=%s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
  } > "$root/pending/$id.job"
  printf '%s\n' "$id"
}

jobq_claim() {
  tag=
  while [ $# -gt 0 ]; do
    case "$1" in
      --tag) tag=${2:-}; shift 2 ;;
      *) printf 'jobq: unknown option %s\n' "$1" >&2; return 2 ;;
    esac
  done
  root=$(jobq_root)
  for file in "$root"/pending/*.job; do
    [ -f "$file" ] || continue
    if [ -n "$tag" ]; then
      jtag=$(jobq_meta_get "$file" tag) || continue
      [ "$jtag" = "$tag" ] || continue
    fi
    id=$(basename "$file" .job)
    if mv "$file" "$root/running/$id.job" 2>/dev/null; then
      jobq_meta_set "$root/running/$id.job" state running
      jobq_meta_set "$root/running/$id.job" claimed "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
      printf '%s\n' "$id"
      return 0
    fi
  done
  printf 'jobq: no pending jobs\n' >&2
  return 1
}

jobq_close() {
  target=$1
  shift
  id=${1:-}
  if [ -z "$id" ]; then
    printf 'jobq: missing job id\n' >&2
    return 2
  fi
  shift
  note=
  while [ $# -gt 0 ]; do
    case "$1" in
      --note) note=${2:-}; shift 2 ;;
      *) printf 'jobq: unknown option %s\n' "$1" >&2; return 2 ;;
    esac
  done
  root=$(jobq_root)
  src="$root/running/$id.job"
  if [ ! -f "$src" ]; then
    printf 'jobq: job %s is not running\n' "$id" >&2
    return 1
  fi
  if [ -n "$note" ]; then
    jobq_meta_set "$src" note "$note"
  fi
  if [ "$target" = done ]; then
    jobq_meta_set "$src" finished "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
  fi
  mv "$src" "$root/$target/$id.job"
  jobq_meta_set "$root/$target/$id.job" state "$target"
  printf '%s\n' "$id"
}

jobq_done() { jobq_close done "$@"; }
jobq_fail() { jobq_close pending "$@"; }

jobq_count() {
  total=0
  for file in "$1"/*.job; do
    [ -f "$file" ] || continue
    total=$((total + 1))
  done
  printf '%s\n' "$total"
}

jobq_list() {
  state=all
  while [ $# -gt 0 ]; do
    case "$1" in
      --state) state=${2:-all}; shift 2 ;;
      *) printf 'jobq: unknown option %s\n' "$1" >&2; return 2 ;;
    esac
  done
  root=$(jobq_root)
  case "$state" in
    all)
      jobq_print_table "$root"/pending/*.job "$root"/running/*.job "$root"/done/*.job
      ;;
    pending|running|done)
      jobq_print_table "$root/$state"/*.job
      ;;
    *)
      printf 'jobq: unknown state %s\n' "$state" >&2
      return 2
      ;;
  esac
}

jobq_stats() {
  root=$(jobq_root)
  jobq_print_stats "$(jobq_count "$root/pending")" "$(jobq_count "$root/running")" "$(jobq_count "$root/done")"
}

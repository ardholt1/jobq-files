# shellcheck shell=bash
# Table and summary rendering for jobq.

jobq_print_table() {
  printf '%-12s %-8s %-10s %s\n' ID STATE TAG NAME
  for file in "$@"; do
    [ -f "$file" ] || continue
    id=$(jobq_meta_get "$file" id)
    state=$(jobq_meta_get "$file" state)
    tag=$(jobq_meta_get "$file" tag)
    name=$(jobq_meta_get "$file" name)
    printf '%-12s %-8s %-10s %s\n' "$id" "$state" "$tag" "$name"
  done
}

jobq_print_stats() {
  printf 'pending  %s\n' "$1"
  printf 'running  %s\n' "$2"
  printf 'done     %s\n' "$3"
}

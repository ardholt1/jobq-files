# jobq-files

A file-based job queue for small machines. Each job is a plain text file, so
you can read the queue with `ls`, fix a stuck job with an editor, and delete
finished work with `rm`. There is no daemon and no database.

## Quick start

```sh
git clone https://github.com/ardholt1/jobq-files.git
cd jobq-files

./bin/jobq init
./bin/jobq add "rotate ssh host keys" --tag ssh
id=$(./bin/jobq claim --tag ssh)
./bin/jobq done "$id" --note "keys rotated"
./bin/jobq stats
```

State lives in `.jobq/` under the current directory. Set `JOBQ_ROOT` to keep
the queue somewhere else.

## Commands

| Command | What it does |
| --- | --- |
| `init` | create `pending/`, `running/` and `done/` |
| `add <name> [--tag t]` | write a pending job and print its id |
| `claim [--tag t]` | move the oldest matching job to running |
| `done <id> [--note n]` | finish a running job and store the note |
| `fail <id> [--note n]` | put a running job back into pending |
| `list [--state s]` | print a table; `s` is pending, running, done or all |
| `stats` | print one line per state with the count |

## Sample session

```console
$ ./bin/jobq list --state pending
ID           STATE    TAG        NAME
job-00002    pending  ssh        rotate host keys
job-00003    pending  default    sync dotfiles

$ ./bin/jobq claim --tag ssh
job-00002
```

## Exit codes

| Code | Meaning |
| --- | --- |
| 0 | the command worked |
| 1 | nothing to claim, or the job is not in the expected state |
| 2 | bad usage: missing name, unknown flag, unknown state |

## Notes and limits

- Claiming is a `mv` between directories on one filesystem, so two workers
  will not pick up the same job.
- Ids come from a counter file guarded by a lock directory and sort in the
  order jobs were added.
- `fail` returns a job to pending, so a job that keeps failing can block its
  tag if you claim by tag only.
- Needs bash and coreutils; tested on Linux and macOS.

## Tests

```sh
./tests/run-tests.sh
```

Each test script builds a throwaway queue under `mktemp -d` and checks the
commands end to end.

# Evidence

How to find out what is true, and how to record it so the next update is cheap.

## Where each kind of fact comes from

| Question | Look at | Watch out for |
|---|---|---|
| What does it do? | The code at the chapter's commit | Reading a helper's name instead of its body |
| What happens when I run it? | An experiment you run | Testing the happy path only |
| Why is it like this? | Commit messages, PRs, design notes, code comments | Filling a gap with a plausible reason |
| What does the tool underneath do? | Its docs or source, at the version in use | Memory of an older version |

Existing docs and comments are leads, not evidence. They go stale in the same way the book will. When one disagrees with the code, trust the code, test it, and report the stale one to the user.

## Before you write a factual sentence

- **Who acts?** The program, the OS, the user, another tool?
- **When?** By default, or only with some setting, version or platform?
- **How far?** "Always", "never", "only", "all" each need a source that says so. Look for the exception before writing the word.
- **Which number?** Count with a command. Do not estimate.
- **Cause?** "A, so B" needs a source for the "so".

## When there is no answer

Leave out what the reader does not need. If they do need it, ask the user, in one batch at the end of the draft. Never close the gap with a guess, and never leave 要確認 or a TODO in a file readers see: put open questions in your report.

State a consequence as a consequence. "If this exited with an error, the apply would stop" can be tested. "The author wanted to avoid stopping the apply" needs a commit that says it.

## The ledger

`ledger/NN.tsv` is tab-separated, one claim per row:

| Column | Content |
|---|---|
| `id` | `03-07`: chapter, then a number that is never reused |
| `section` | The anchor in the chapter, without `#` |
| `kind` | One of the kinds below |
| `source` | Depends on the kind |
| `lines` | `12-19`, for `code` only |
| `expect` | Depends on the kind |
| `claim` | What the chapter says, in a few words |

| `kind` | `source` | `expect` | What `drift` does |
|---|---|---|---|
| `code` | Path from the repository root | Leave empty; `stamp` fills in a hash | Compares the lines, and finds them again if they moved |
| `count` | Globs, separated by spaces | The number in the text | Counts tracked files again |
| `run` | A script in `checks/` | Empty | Runs it with `--run` |
| `commit` | Short hash | The reference number, `[4]` | Nothing; history does not change |
| `doc` | Upstream page and version | The reference number | Nothing; recheck when the tool's version changes |
| `owner` | `user, 2026-12-07` | Empty | Nothing; the user said so |

Cite the fewest lines that prove the claim. A 200-line range raises a false alarm on every edit, and people stop reading alarms. Every line range linked in a chapter needs a `code` row with the same range, and `lint` checks this.

In `book.json`, `watch` lists the paths a chapter explains, so that a new file there is noticed even though no row cites it.

## Experiments

Put each chapter's experiments in one script in `checks/`:

- Work only in temporary directories. Redirect `HOME` **and** the `XDG_*` variables; many tools prefer the latter.
- Print `PASS` or `FAIL` with an id, and exit non-zero on failure.
- Test the failure too: the missing tool, the non-zero exit, the second run, the change that gets reverted. These are what the debugging section is made of.
- Print the version of the tool under test.

Say in the chapter's header which OS the output came from. For a platform you cannot run, check what can be checked (rendering a template with another OS's values, for example), leave out the output, and list the commands for the user to try.

## Public books

Screen output and code excerpts carry host names, user names, employers, clients and internal URLs. Use neutral examples, and keep the list of names to catch in `.book/private-names.txt`, which is git-ignored because the list itself is private. Never print tokens or keys, even expired ones.

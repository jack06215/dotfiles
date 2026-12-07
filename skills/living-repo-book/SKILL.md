---
name: living-repo-book
description: Plan, write, review and update a Japanese technical book that explains how a code repository works and how to run and debug it, with each claim traced to the code. Use for any request about docs/book or a "book" on a repo, such as starting one, adding or rewriting a chapter, reviewing a chapter, or bringing it up to date after the code changed ("update the book", "write a chapter on tmux", 「本を更新して」「章を足して」「この章をレビューして」). Not for READMEs, API references, code comments or commit messages.
---

# Living repo book

A book that lets an engineer understand why a repository is built the way it is, and fix it when it breaks.

Fluent prose is the easy part. What ruins these books is a confident sentence that is not true, because the reader cannot tell it from the others. Three habits prevent that, and the workflows below are built on them:

- **Evidence first.** Find the code, commit or experiment, then write the sentence.
- **A fresh reviewer.** The writer cannot see their own guesses.
- **Small updates driven by the diff.** Each claim records the lines it rests on, so a script can say which sections a code change touched.

## Files

```text
docs/book/
  README.md              front matter, chapter list, revision history
  GLOSSARY.md
  chapters/NN-slug.md
  .book/
    profile.md           this book's decisions: readers, scope, wording
    book.json            repo URL, and each chapter's commit and watched paths
    terms.tsv            words to avoid, and what to use instead
    ledger/NN.tsv        every checkable claim and its source
    checks/NN-slug.sh    the chapter's experiments, re-runnable
    private-names.txt    names that must not be published (git-ignored)
    reviews/             review results (git-ignored)
```

Read `.book/profile.md` before any work. It wins over this skill.

`scripts/book.py` in this skill's folder does the counting. Run it from the repository root:

| Command | Does |
|---|---|
| `python3 -I <skill>/scripts/book.py lint` | Checks links, citations, ledger, terms and private names. Lists wording to look at |
| `python3 -I <skill>/scripts/book.py drift [--run]` | Lists the claims and files the code has changed since each chapter's commit. `--run` also runs the experiments |
| `python3 -I <skill>/scripts/book.py stamp` | Records a hash for each new code claim |
| `python3 -I <skill>/scripts/book.py pin --chapter NN` | Moves a chapter to the current commit: line numbers, links, book.json |

A clean run means nothing mechanical is wrong. It says nothing about whether the sentences are true.

## Which workflow

| The user wants | Do |
|---|---|
| A new book, or to decide the chapters | Plan |
| A new or rewritten chapter | Write, then Review |
| An opinion on a chapter | Review |
| The book brought up to date | Update, then Review the changed sections |

## Plan

1. Read the README, the docs, the directory sizes and `git log`. Leave out vendored and generated code.
2. Ask only what the repository cannot answer: who reads it, what they should be able to do afterwards, which platforms matter, whether it is public.
3. Propose the chapters. Give each one mechanism, one line saying what the reader will understand, the main paths, and where the design reasons can be found. Order them so a chapter needs only the ones before it.
4. Once the user agrees, set up `docs/book/` from `assets/`: `README.md` and `GLOSSARY.md` at the top, the rest in `.book/` (`gitignore` becomes `.gitignore`). Fill them in. Make sure nothing in the repository deploys `docs/book` by accident.
5. Take one chapter all the way through Write and Review. Put what the user corrects into `profile.md` before starting a second: a correction is cheap on one chapter and expensive on ten.

## Write

1. **Collect evidence.** Follow [references/evidence.md](references/evidence.md). Read the code, then the commits that touched it, then the upstream docs or source at the version in use. Run experiments for anything that depends on behavior. Fill `ledger/NN.tsv` as you go.
2. **Outline** from [references/chapter.md](references/chapter.md). If the "why" section is empty, the evidence is not finished.
3. **Draft** in the style of [references/style-ja.md](references/style-ja.md).
4. **Run every command as printed**, in a throwaway directory, and paste the real output. Save the experiments in `checks/`. Note in `book.json` (`verified_on`) where they ran.
5. Register the chapter in `book.json`, run `stamp` and `lint`, and read each note it prints.
6. Go to Review.

## Review

Follow [references/review.md](references/review.md). Give the chapter to a fresh agent that has not seen the writing, with the brief in that file. If you cannot start one, do the passes yourself, one at a time, and tell the user the chapter has had no independent review.

Fix what it finds, then recheck the sentences you added while fixing. New errors come mostly from those. Stop when nothing high or medium is left.

## Update

Do this when the user asks, not on your own.

1. Check out the commit the book should describe, normally the pushed default branch. Run `drift --run`.
2. Decide each finding by reading the diff and its commit message:

   | Finding | Decide |
   |---|---|
   | MOVED | Nothing to do. `pin` corrects the line numbers |
   | CHANGED, and the sentence is still true | Correct the row's lines, clear its `expect` |
   | CHANGED, and the sentence is now wrong | Rewrite the section, then the row |
   | GONE | Remove the claim, or describe what replaced it |
   | A watched file changed but nothing cites it | Would a reader who runs or debugs this need to know? If so, add it |
   | An experiment failed | The tool changed. Find out what it does now before editing |

3. Rewrite only what is affected. Then search the whole book for the old value: the same fact usually also sits in the key points, a table, a figure, the summary, the glossary or the README.
4. Describe how it works now. What changed goes in the README's revision history, unless the old behavior explains the current design.
5. Run `stamp`, which fills only the rows you cleared. Avoid `stamp --all`, because it marks claims nobody rechecked as current.
6. Review the changed sections, then run `pin`, `lint` and `drift`. Update the date at the top of the chapter and add one line to the revision history saying what is different for the reader.
7. If `drift` keeps listing files no chapter watches, suggest a chapter.

## Report

Keep it short: what changed, then anything the user has to act on.

- **Not verified:** platforms or claims you could not run, with the command the user could run.
- **Questions:** reasons the repository does not record.
- **Bugs:** problems in the code or its docs that turned up while checking. Report them; fix them only if asked.

Commit or push only when asked, in the repository's own commit style.

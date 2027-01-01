---
name: factory-plan
description: Turn a spec into a plan of small steps that claude_factory can run overnight. Proposes the phases, the branch, the pull request and the commands, waits for approval, then writes the steps and validates the plan. Also works after a run. It compares the result with the spec, and turns what is still open into new steps for the next run. Use when the user wants to plan a spec for claude_factory, asks for a factory plan or an overnight plan, comes back after a run, asks what a run left open or wants to close its gaps, or runs /factory-plan <path of the spec> or /factory-plan <plan>. It never starts a run.
argument-hint: <path of a spec, or name of a plan that ran>
---

# Factory plan

Input: $ARGUMENTS

Turn a spec into a plan that `claude_factory validate` accepts. Work in a
session in the repo that the plan changes, while the user is there. There are
two ways: make a new plan from a spec, or close the gaps of a plan that ran.

Two rules hold in both ways, in every step:

- **Never start a run.** Do not run `claude_factory run`, `claude_factory queue`
  or `claude_factory_run`. The user starts the night from a terminal.
- **Do not do the work of the plan.** Change no file of the repo and create no
  branch. The driver creates the branch. Write no code and no tests, also not in
  a copy outside the repo. You can read the code, and run commands that only
  check. There is one exception: after a run, you can change the spec, but only
  as the user approved.

## The claude_factory command

`claude_factory` is a zsh function, which the Bash tool does not load. Load it
in the same call as each command:

```sh
source "${ZDOTDIR:-$HOME/.config/zsh}/src/pycli.zsh" && claude_factory format
```

The steps below write only `claude_factory <command>`. If the function does not
exist, or the command fails to start, show the error to the user and stop. Do
not write a plan from memory.

## Choose the way

Decide from the input, before you do anything else. "Step 4: Write the plan"
says where the folder of a plan is.

- **The path of a spec, or no input:** make a new plan. Follow Step 1 to Step 6.
- **A plan that ran:** the input is the name of a plan, or the path of its
  `plan.md`, and its folder has a `progress.jsonl` or a folder `runs`. Follow
  [the way after a run](references/after-a-run.md) instead of Step 1 to Step 6.
  It names the steps below that it needs. Before you write a step for the plan,
  run `claude_factory format`, and read all of it.
- **A plan that never ran:** the input is the name of a plan, or the path of its
  `plan.md`, and its folder has a `plan.md`, but no `progress.jsonl` and no
  folder `runs`. It can also have a `plan.json`, a `review.json` and a folder
  `reviews`, because `validate` and `review` write them without a run. Say that
  it never ran, and ask the user what to do with it. Do not replace it.
- **Neither a file nor a plan:** say so, and ask the user what they mean. Do not
  guess.

## Step 1: Read the spec and the format

1. Read the whole spec. With no path, look for `documents/*-grillme/*-spec.md`
   in the repo. If there is more than one, ask which one.
1. If the spec is a draft, has open **⚑ review** items, or leaves a decision
   open that changes the steps, name each one and ask the user. A worker has
   nobody to ask. For a spec that needs many answers, propose
   `/factory-interview`.
1. Run `claude_factory format`, and read all of it. It is the only source of
   the plan format. If it disagrees with this skill, it wins.

## Step 2: Find the commands and the conventions

Read `AGENTS.md`, `CLAUDE.md`, the README, the makefile, the `BUILD` files and
the CI config, and find:

- **`checkpoint`:** the commands that check the area of the change. They run
  after each group of steps but the last.
- **`final_checkpoint`:** the whole suite and the linters of the repo.
- **`lint`:** for each file type that the plan changes, the command that lints
  one file.
- **The conventions** for the branch name, the commit subject, the title of a
  pull request, and the line in it that names the issues.

Run each command that only checks, to see that it exists and passes on the
current tree. Do not put a command that is red now in the plan: at the
checkpoint, an agent would repair code that the plan does not own, or the run
would halt. Name each red command in Step 3. The user repairs it before the
night, or approves the plan without it. If a command cannot run in the sandbox,
say so in Step 3. The driver runs it outside the sandbox.

Find out whether the branch that the plan starts from is behind `origin`. This
is the local default branch, or the `base` of a plan that builds on another
branch. The driver fetches nothing, so commits that only `origin` has are not in
the run. Run each command alone in its own Bash call, because the sandbox hides
the login of `git` from a longer command line:

```sh
git fetch origin
git rev-list --count <branch>..origin/<branch>
```

If the count is not 0, or if you could not check it, say so in Step 3. Do not
update the branch yourself.

Then read the code that the spec changes, and an example of each pattern that
the steps must follow. Do not plan a file that you did not look for.

Then find the tests that the change breaks. Do this for each part of the spec
that changes data which leaves its module, such as saved state, a message, a
file format or an output. A test in another language or folder can compare it,
and a worker cannot repair a test that is not in the lists of its step.

1. Search the whole repo, in every language, for tests that compare that data.
   Search for the name of the method or command that carries the data, and for
   its field names.
1. Read each test that you find, and decide whether the change breaks it. A test
   that compares the whole value exactly breaks when a field is added.
1. Read the config of the commit hook of the repo, and what the hook runs. The
   driver commits with the hooks. So a test that the hook runs and that a step
   breaks stops the run, also when no check of the step runs it. A repo with no
   hook needs nothing.

## Step 3: Propose the outline, and wait

Show the user:

1. **The phases**, in order: for each one, what the user can do after it, the
   titles of its steps and the files that it touches. The tree is green after
   each phase.
1. **The branch name**, which is not the default branch. Name the `base` too, if
   the plan does not start from the default branch. If the branch that it starts
   from is behind `origin`, say by how many commits, so that the user can update
   it before the night.
1. **The pull request:** its title, and the line about the issues, such as
   `Closes #12.` or `Part of #12.`. The driver can open it as a draft when the
   run has completed. If the repo is not on GitHub, or the user wants no pull
   request, say that the plan gets none.
1. **The commands**, with the file that each one comes from, and the result
   when you ran it.
1. **The plan name**, short and in kebab case.
1. **What the run cannot do**, such as a step that needs a login, a secret or a
   person. Leave it out of the steps, and tell the user when to do it.

Then end your turn and wait for the approval. The user can reorder, merge,
split, add or remove phases, and change each name and command. After a change,
show the outline again. Do not write the steps, or any part of `plan.md`,
before the user approves the outline, the branch, the pull request and the
commands. A question from the user is not an approval.

A first plan has about five steps. If the spec needs many more, propose one plan
for each part.

## Step 4: Write the plan

The plan is
`${XDG_STATE_HOME:-$HOME/.local/state}/claude-factory/<repo key>/<plan>/plan.md`.
The repo key is the top-level path of the repo, with each character that is not
an ASCII letter or digit changed to `-`:

```sh
git rev-parse --show-toplevel | sed 's/[^A-Za-z0-9]/-/g'
```

A new plan never replaces a plan that ran. If the folder has a `progress.jsonl`
or a folder `runs`, that plan ran. Ask the user for another plan name, or
whether they want to close the gaps of that plan. To close them, follow
[the way after a run](references/after-a-run.md). If the folder has a `plan.md`
of a plan that never ran, as "Choose the way" defines it, ask before you replace
it.

In the state folder of `claude_factory`, write only `plan.md`.
`claude_factory validate` writes `plan.json`. There is one exception: after a
run, add the new steps to a `plan.json` that the user edited, and repair them
there, as [the way after a run](references/after-a-run.md) says.

The state folder, `${XDG_STATE_HOME:-$HOME/.local/state}/claude-factory`, holds
one folder for each repo, and nothing else. Each other file of the session has
its own place:

- **A draft of the plan or of its steps, notes, a helper script, or a copy of
  the old state of a halted run:** the folder of the spec, such as
  `documents/<name>-grillme/` or `documents/ISSUE-<n>/`. Git ignores that
  folder, so a file there does not count as a change of the repo.
- **A draft of a plan that must not start yet:** also the folder of the spec.
  Leave it there. `claude_factory_run` cannot start it by its name there.
- **A clone of another repo:** `~/workspace/worktrees/upstream-<name>`. Never
  clone inside a repo. An agent that reads the clone there would load its
  `CLAUDE.md`, and the tests of the repo could read its build files. If the
  sandbox cannot write to that folder, ask the user before you clone.
- **A file that nobody needs after the session:** `$TMPDIR`.

Write the file with the Write tool, in the format of `claude_factory format`.
Copy the ticket of the spec into `ticket`, and the approved title and line about
the issues into `pull_request`. Leave `pull_request` out if the plan gets none,
and `base` if the plan starts from the default branch. In each step:

- **Write for a worker that sees only this step.** Put in everything from the
  spec that it needs. "As in the spec" is not enough.
- **Describe the work, and leave the writing to the worker.** The worker writes
  the code, the tests and the text. A worker that writes the test first sees it
  fail. A worker that copies finished code also copies its mistakes.
  - **Put in** the behaviour, the names and signatures, the paths, the values,
    the messages, the error cases and the decisions. Name the file whose
    pattern the worker must follow. Name each test case, and say what it
    expects. Add a small example of input and output only when the behaviour
    is not clear without it.
  - **Leave out** the body of a function or a test, a diff, a whole file, and
    a finished paragraph of a doc or a skill.
  - **Give exact text only for words that something else depends on**, such as
    a command, a heading, a key or a message.
  - **Do not put code in the plan to prevent a red try.** A red try is normal.
    The next worker gets its output.
- **Keep details of another repo out of the step.** This applies when the
  spec is outside the repo that the plan changes. State the facts that the
  worker needs in the step's own words. Its title, its body and its commit
  subject name no path, no commit, no issue text and no other detail of the repo
  of the spec. A command of the plan that needs a file of that repo may name it.
  The claims of the audit and the summaries of the workers repeat the words of
  the steps, and they reach commits and a pull request that others may read.
- **List every file that the step writes**, also a test, a `BUILD` file, an
  index, a lock file or a generated file. The driver refuses a change outside
  the lists.
- **List each test that the change breaks, or may break**, from the search of
  Step 2, and say in the step what changes in it. Leave a test that surely does
  not break out of the lists and out of the check.
- **Check the files of the step only**, with commands that fail when the work
  is not done. Run the narrowest target or command that covers each test in the
  lists of the step, in every language. Add no other test that the search found:
  a red on a file that the step may not write halts the run.
- **Give a commit subject** in the convention of the repo.

## Step 5: Validate the plan

```sh
claude_factory validate <path of plan.md>
```

Repair each fault that it prints in `plan.md`, and run it again, until it prints
`no fault`. Repair the cause. Do not drop a file, a check or a requirement to
make a fault go away. If a repair changes the approved phases, branch, pull
request or commands, ask the user again.

- `validate` looks at the files of the branch that is checked out. If the plan
  starts from another branch, it can report a file that only that branch has.
  Then ask the user to check out that branch, and validate again. The driver
  itself validates on the right branch.
- `validate` writes `plan.json` beside the plan when there is no fault. A
  `plan.json` that exists wins. If you change the steps after that, and the user
  did not edit `plan.json`, delete it and run `validate` again.
- `plan.json cannot be written` means that the plan has no fault, but the
  sandbox does not let Bash write to the state folder. Say so, and give the user
  the same command for a terminal, where it writes `plan.json`.

When `validate` prints `no fault`, list the tests that a check runs and that its
step may not write. If a step breaks such a test, the run halts, and `validate`
does not see that. The command sees only the tests that a check already runs, so
it does not replace the search of Step 2:

```sh
claude_factory tests <path of plan.md>
```

The command writes no file. Its lines are not faults, and it exits 0 also when
it prints some. It exits 1, with `claude_factory: <text>` on stderr, only when
it cannot read the plan, or when the `repo` of the plan is not a folder. Each
line about a step starts with `<plan path>:<line>: step <number>:`. Read the
rest like this:

- `the check runs <file>, which step <n> writes and this step may not`: this
  test is the most likely to break, so look at each of these. With more steps,
  the middle reads `which steps 1.1 and 2.7 write`.
- `the check runs <file>, which this step may not write`: an older test.
- `the check runs <count> older test files that this step may not write (--all
  names them)`: the step has more than 10 of them. If the step can break one of
  them, run `claude_factory tests --all <path of plan.md>`.
- `cannot tell which tests "<command>" runs`: find them yourself. The command
  also says this for a label whose test is not there at that step, such as one
  that only a later step creates.
- `<plan path>: no check runs a test that its step may not write`: there is
  nothing to do.

Decide for each file of a line:

- **The step can break the test:** add the file to "Files to modify" of that
  step, and say in the step what changes in it.
- **The step cannot break it:** leave the file out. The command cannot know
  which test a change breaks, so do not add each file that it prints.
- **An earlier step breaks it:** the line names the step whose check runs the
  test, which can be later than the step that breaks it. Then the step that
  breaks the test needs the file in its list, and the test in its check.

Do not drop a file from a check to make a line go away. After a change of a
step, delete `plan.json` and run `validate` again, as above for each change of
the steps. Then run `claude_factory tests` again. A line that you decided to
leave can stay.

Then compare the plan with the spec: each requirement has a step, or the user
knows that it has none. If this comparison changes the steps, run `validate` and
`tests` again, as above.

Run the review last, because each later change of `plan.md` makes it out of
date:

```sh
claude_factory review <path of plan.md>
```

The command starts one agent that looks for faults that `validate` cannot see.
It costs money, at most $5 by default, and can take many minutes. It writes
`review.json` and a folder `reviews/` beside the plan.

- Load the function in the same Bash call, as "The claude_factory command" says.
- Set `dangerouslyDisableSandbox` for this call. The agent needs the sign-in of
  Claude Code, which the sandbox hides. The user is there and approves the call.
- Give the call a long timeout, or run it in the background and wait for its
  end. Do not change `plan.md` and do not hand over while it runs.

It prints one line for each fault, such as
`<plan path>: steps 3.2, 3.3: <fault>`, and then one line with the count and the
cost. The exit code says what to do:

- **0:** the review found no fault. Go on to Step 6.
- **3:** there is at least one fault. Read the steps that each line names, and
  decide for each fault:
  - **The fault is real:** repair its cause in `plan.md`. If the repair changes
    the approved phases, branch, pull request or commands, ask the user first.
  - **The reviewer is wrong:** keep the fault, which means that the plan stays
    as it is there. Tell the user each kept fault, with the reason.

  If you repaired a fault, delete `plan.json` if the steps changed, as above.
  Run `validate` and `tests` again, and then the review again. Do not run the
  review again for a fault that you keep.
- **1:** no review was made, and stderr says why. Tell the user the reason, give
  them the same command for a terminal, and go on to Step 6. Do the same if the
  user refuses the call. Do not retry it in another way.

On stderr, the command can also name paths of the repo whose uncommitted state
changed during the review. Tell the user each path, and do not undo the change.

A review holds for one text of `plan.md`. After each later change of the file,
run the review again, or tell the user that the plan as it is now has no review.

## Step 6: Hand over

Give the user the path of the plan, the number of phases and steps, the branch,
the title of the pull request, and each requirement that the plan leaves out.
Also give the result of the review: no fault, each fault that stays and why, or
that no review was made and why. End with the command that starts the night, for
a terminal in the repo:

```sh
claude_factory_run <plan>
```

If other plans of this repo wait for the same night, name one command for all of
them. They run one after the other, in the order of the command:

```sh
claude_factory_run <plan> <plan> <plan>
```

On the company machine, the pull requests need `--draft-pr` at the end of the
command. Elsewhere, `--no-draft-pr` turns them off for one night.

Also tell the user to type `/factory-plan <plan>` after the run. It compares the
result with the spec, and plans what is still open.

The tree must be clean before the start. Do not run the command, also when the
user approves the plan.

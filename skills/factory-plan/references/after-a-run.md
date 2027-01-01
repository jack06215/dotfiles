# After a run

Follow this way when the plan already ran. It compares the result with the spec,
and turns what is left into new steps for the next run.

You plan and compare. **Never repair code, tests or docs by hand, and never
start a run.**

## 1. Read what the run did

1. Run `claude_factory gaps <plan>`. The page has a head, and up to three parts:
   `Open`, `Repaired in the run` and `Different from the plan`. A part with
   nothing in it is not there. When nothing is open, the page says "Nothing is
   open.".
1. If the page says that the last run "has no end yet", change nothing. A run
   can still be working, and its agents read `plan.md`. A run that somebody
   killed leaves the same words. Tell the user both, ask whether a run still
   works, and stop.
1. Read `plan.md`, and the spec that the line `Spec:` of the page names. Its
   path is relative to the repo. If the page has no such line, ask the user for
   the spec. If there is none, compare with the text above
   `## Implementation Plan` and with the **Goal** of each step. Say so in the
   outline.
1. Read the state of the pull request. Its address is in the line
   `Pull request:` of the page. If the page has no such line, there is no pull
   request. Run the command alone in its Bash call, because the sandbox hides
   the login of `gh` from a longer command line:

    ```sh
    gh pr view <address> --json state,isDraft
    ```

## 2. Compare it with the spec

Always do this, also when the page says "Nothing is open.". The auditor judges
what the steps claim. It never judges whether the plan covers the spec. So only
this comparison finds a requirement that the plan forgot.

1. List each requirement of the spec that this plan covers. A spec can have
   several parts, with a plan for each.
1. Look at the branch of the plan. If the pull request is merged, look at the
   default branch. Do not switch branches. `git show <branch>:<path>` reads a
   file of another branch.
1. Give each requirement one answer: `met`, `not met` or `cannot tell`. Give the
   evidence for each answer: a test, a file with its line, or the output of a
   command that only checks. A report that says so is no evidence.
1. Read each commit under `Repaired in the run` with `git show <commit>`. Read
   each item under `Different from the plan` too. No step of the plan describes
   these changes. Decide for each one: it fits the spec, the spec must change,
   or the code must change.

## 3. Sort what is open

First, leave out each gap that the spec lists under the heading
`## Accepted gaps`. When there is no spec, that heading is in `plan.md`. Then
make each other item of the page one of these: a new step, a correction, a
question to the user, or nothing.

Find the item by its bold words. If the bold words are the same, the start of
its line `Repair:` decides.

| Bold words | `Repair:` starts with | What it becomes |
| --- | --- | --- |
| `The run halted` | any, or no such line | Read its reason and its log. If the plan is the cause, correct that step, for example its list of files. If something else is the cause, such as a login, ask the user. |
| `The run stopped`, `No commit`, `No audit` | no such line | Nothing. The next run goes on there. |
| `Did not hold` | "Run the plan again" | No new step. The next run gives the step to a new worker, together with the finding. If the text of the step is the cause, correct the text first. |
| `Not proven` | "Run the plan again" | A new step. Only a claim that did not hold sends its step to a new worker. |
| `Did not hold`, `Not proven` | "Do this work" | A new step. |
| `Did not hold`, `Not proven` | "Add the test" | A new step. It names the test case, and the change of the code that must turn the test red. Missing tests for the same files can share a step. |
| `Did not hold`, `Not proven` | "Look at it yourself" | A question to the user, with the line `See it:` of the item. |
| `Did not hold`, `Not proven` | "Correct the plan" | A correction of the plan or the spec, as described below the table. |
| `The plan contradicts itself` | no such line | The same correction. |
| `Needs a change outside its lists` | no such line | A new step that lists the file. |
| `No pull request` | no such line | Remove the cause, such as a missing login, with the user. The next run with `--draft-pr` tries again. If the driver found something that looks like a key, ask the user. |
| `Defect` | no such line | Look in the code whether it is real. If it is not, nothing. If it is real and the spec covers it, a new step. Otherwise, ask the user whether it becomes an issue. |

- **When the plan contradicts itself,** look under `Different from the plan`
  first. A worker can have settled it already. The spec decides which side is
  right. Correct the plan or the spec. Add a new step only when the code or the
  docs follow the wrong side.
- **A requirement that is `not met`** becomes a new step. One with `cannot tell`
  becomes a question, or a step that adds the proof.
- **Some items tell the reader to make a change by hand,** such as "Make the
  change yourself". Do not do that. Plan a step.
- **Let nothing wait for a later comparison.** The page shows a defect, a
  contradiction of the plan, a repair and a deviation only until the next
  completed run.
- **Before the outline, find the tests that a step breaks.** Do this for each
  new or corrected step that changes data which leaves its module:
  search for the tests that the change breaks, and read the commit hook of the
  repo. Do both as in "Step 2: Find the commands and the conventions" of the
  skill. A corrected step counts too, such as one whose list of files you
  correct after a halted run.

## 4. Show the outline, and wait

If nothing is left, say that the result matches the spec, and change nothing. If
only `The run stopped`, `No commit` or `No audit` is left, name the command for
the next run, and change nothing.

Otherwise, show the user:

1. **The result:** how many requirements are `met`, and each one that is
   `not met` or `cannot tell`, with its evidence.
1. **The gaps:** each one, and what it becomes.
1. **The new phase:** the titles of its steps, and the files of each one.
1. **The corrections and the questions:** each correction of the plan or the
   spec, and each question to the user.
1. **What else the next run does.** It sends a step to a new worker when an open
   claim of the step did not hold and the repair is "Run the plan again". When
   any step gets a commit, the auditor also answers for each open claim again.
   Then an agent can get that claim.
1. **The commands:** each one that is new or different. A second run has no
   baseline, so it does not run the `final_checkpoint` commands before its first
   step. It runs the `checkpoint` commands there, but it gives a red one to an
   agent, which can repair code that the plan does not own. So run each command
   first, as in "Step 2: Find the commands and the conventions" of the skill,
   and show its result.
1. **The text of the pull request,** if it is open and a later run pushed to it.
   The driver does not change the text on GitHub. It writes a new text, which
   covers all runs, to `runs/<run id>/pull-request.md` in the folder of the
   plan. Offer this command, and do not run it before the approval:

    ```sh
    gh pr edit <number> --body-file <file>
    ```

    Compare the text on GitHub with the texts of the earlier runs. If it is none
    of them, somebody changed it by hand. Say that too, because the command
    replaces that change.

Then end your turn and wait for the approval, as in "Step 3: Propose the
outline, and wait" of the skill. Change no file before that. A question from the
user is not an approval.

## 5. Change the plan

Start only after the user approved the outline. First, decide which plan gets
the steps:

- **The pull request is open, or there is none, and the branch exists:** change
  the same plan, as described below.
- **The pull request is merged:** write a new plan from the default branch, for
  the same spec. The gaps are its input. Go on with "Step 2: Find the commands
  and the conventions" of the skill, and leave the old plan as it is. The driver
  still commits to a merged branch, but it pushes nothing.
- **The pull request was closed without a merge, or the branch is gone without a
  merge:** ask the user. The driver does not create a lost branch again. It
  pushes nothing for a closed pull request.

Change the same plan like this:

1. Before the first change, run `claude_factory validate <plan>`. If it prints
   that `plan.json` differs from the plan, the user edited `plan.json`. Keep it,
   and add the new steps to it too. In each other case, delete `plan.json` after
   the change. `validate` then writes it again. If an old `plan.json` stays as
   it was, `validate` reports each new step.
1. Put the new steps in a new phase at the end of the plan. Its number is one
   more than the highest phase number. Follow the rules of "Step 4: Write the
   plan" of the skill for each step. Describe in words the gap that the step
   closes, because its worker sees only that step.
1. Never use a number again. Never change the number of a committed step, and
   never remove a committed step. The driver knows from the numbers alone which
   steps are done. A new step with an old number never runs. An old step with a
   new number runs again.
1. Do not expect a committed step to run again because you changed its text. It
   runs again only when an open claim of it did not hold, and the repair is "Run
   the plan again".
1. Keep `repo` and `branch` in the front matter as they are. You can add
   `pull_request`.

After the approval, you can also change these:

- **The spec:** only the corrections that the user approved.
- **The accepted gaps:** add each gap that the user accepts as it is under the
  heading `## Accepted gaps`, at the end of the spec. Write the claim and the
  reason. If there is no spec, put the heading in `plan.md`, above
  `## Implementation Plan`. The note does not close a claim for the driver. The
  claim stays on the page, and a later run can give it to an agent again. Tell
  the user that.
- **The text of the pull request:** only when the user approved it.

Change nothing else: no code, no tests, no docs, no commit and no branch.

## 6. Validate it and hand it over

1. Run `claude_factory validate <plan>` until it prints `no fault`. Repair the
   faults as in "Step 5: Validate the plan" of the skill.
1. Run `claude_factory tests <plan>`. For the lines of the new steps, decide as
   in "Step 5: Validate the plan" of the skill. After a change of a step, delete
   `plan.json`, and run `validate` and `tests` again. If the user edited
   `plan.json`, change the step there too, and do not delete the file.
1. Run `claude_factory status <plan>`. It must list each new step as
   `not started`, and each committed step as before. This finds two faults that
   `validate` does not see:

    - A new step is missing. Its heading does not have the exact form
      `Step <phase>.<n>: <title>`, for example because the colon is missing, or
      it is below another `##` section than `## Implementation Plan`.
    - A new step is not listed as `not started`. It has the number of a step
      that is already committed.

    Repair the step, delete `plan.json`, and run all three commands again. If
    the user edited `plan.json`, repair the step there too, and do not delete
    the file.
1. Find out whether somebody pushed to the branch. If the branch is not on
   GitHub yet, there is nothing to compare. Otherwise, run each command alone in
   its Bash call:

    ```sh
    git fetch origin
    git rev-list --count <branch>..origin/<branch>
    ```

    If the count is not 0, somebody pushed to the branch. The driver pushes
    without force, so its push would fail. Tell the user, and do not update the
    branch.
1. Give the user the new steps, the steps that run again, the changes of the
   spec, and the accepted gaps. End with the same start command as in "Step 6:
   Hand over" of the skill. Never run it.
1. Tell the user to type `/factory-plan <plan>` again after that run. The work
   ends when nothing is left.

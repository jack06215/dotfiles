# Task: <one line: what to build, fix or find>

<!--
Fill in the sections, remove the ones that do not apply, and save. Quit
without changes to cancel the run. claude_overnight removes these HTML
comments before Claude reads the task.

The run already gives Claude these rules. Do not repeat them here:

- Commit each step. Do not push. Do not ask questions.
- End with a report: the completed work, the incomplete work, the denied
  calls, the choices that Claude made, and the commands that check the work.
-->

## Goal

<!-- What must exist or be true at the end. One feature, one fix or one
investigation for each run. -->

## Context

<!-- What Claude cannot learn from the code: why you want it, the files or
docs to read first, links, and what you already tried. -->

## Scope

- Change or examine: <!-- files, directories or modules -->
- Leave alone: <!-- files or behavior that must not change -->

## Done when

<!-- Checks that prove the work is complete. Write one command on each line,
in the form of the line below. The line starts at the left margin. It has a
box, one command in backticks and the word "passes". When Claude stops,
claude_overnight runs each command in zsh, from the repository root, with a
time limit of 30 minutes. The window shows "pass" or "fail" for each command,
and "not checked" for each other box. -->

- [ ] `<command>` passes.

## Decisions made

<!-- Choices you want to keep for yourself. Claude decides anything that is
not here, and lists its choices in the report. -->

## Do not

<!-- Actions that are off limits for this task, past the permission rules.
Example: run the setup script, change files outside the module. -->

## Output

Code changes, with one commit for each step.

<!-- For an investigation, replace the line above with: Change no code.
Write the findings to docs/<path>.md and commit only that file. -->

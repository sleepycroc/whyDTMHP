# PRs and Issues

Each project decides what a PR body contains; this page covers only titles, merging, and issues.

## PR Titles

Use the commit message format with the type that fits the main outcome of the whole PR,
even when its branch or commits use other types, and describe that outcome,
including the [issue reference](commits.md#issue-references) when a related issue exists.
Do not use the branch name unchanged as the title.

```text
Branch: docs/1-define-git-conventions
Title:  docs(repo): define git conventions (#1)
```

## Merging

Follow [Merging and Cleanup](branches.md#merging-and-cleanup).

## Issues

Issues may live in GitHub Issues or in another tracker such as Jira or Linear;
reference them as described in [Issue References](commits.md#issue-references).

An issue needs a title naming what to add, change, or fix, and a short description of why.
No template sections are required.

Close an issue by hand once the result is confirmed.
Do not use closing keywords such as `Closes #18` or tracker commands that close issues automatically,
unless the project has chosen automated closing.
A tracker integration that closes issues from branch or commit references counts as that choice.

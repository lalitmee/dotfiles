---
name: grill-pr
description: >-
  Use when the user asks to create, open, or raise a GitHub pull request or
  submit changes for review. Also when staged, committed, or unpushed work
  needs a PR via gh CLI and PR metadata (base branch, draft status,
  reviewers, labels, linked issues, test plan) should be resolved and
  confirmed before creation.
---

# grill-pr

Auto-resolve predictable PR metadata from the repository and branch diff, surface Pre-Gates only for risky states, and confirm the complete PR in a single Consolidated Gate before pushing and creating via `gh`.

Load and follow [WORKFLOW.md](WORKFLOW.md).

## Hard rules

1. **Consolidated Gate is mandatory** — never run `git push` or `gh pr create` without explicit `Create PR` selection at the Consolidated Gate.
2. **Smart Auto-Defaults first** — infer base branch, ready status, conventional title, repo template body, `CODEOWNERS` reviewers, and branch/commit issue references; pause early only for Pre-Gates (multi-root workspace, multi-concern split, dirty working tree, or `[NEEDS INPUT]` template gaps) unless the user requests `full grill`.
3. **Repo template first** — resolve via [references/template-resolution.md](references/template-resolution.md); use [references/default-pr-template.md](references/default-pr-template.md) only when none exists.
4. **Full branch diff** — analyze `git diff ${BASE}...HEAD`, not just the latest commit.
5. **Commits via `conventional-commit`** — **REQUIRED SUB-SKILL:** `conventional-commit` with an explicit staging override (`stage all` or `staged only`) from the dirty-tree Pre-Gate. Never run unapproved `git add .` / `git add -A`.
6. **PR title** — single-line conventional commit header only, **≤72 chars** — [references/pr-title.md](references/pr-title.md); validate before creating.
7. **Split unrelated concerns** — when the diff mixes unrelated concerns, stop at the Split Pre-Gate until the user approves a split plan.
8. **No AI attribution** — never include "Made with", "Created by", or `Co-authored-by` AI attribution lines in commits or PR bodies; strip them before presenting or running `gh pr create`.
9. **gh CLI only & safe git** — use `gh` for GitHub operations; never modify `git config`.
10. **Question tool for every gate** — use the `question` tool for all Pre-Gates and the Consolidated Gate; never ask decision questions in chat prose or lettered lists — [references/decision-gates.md](references/decision-gates.md).

## Quick reference

| Phase | Action                                                                                                             |
| ----- | ------------------------------------------------------------------------------------------------------------------ |
| 0     | Confirm repo (multi-root workspaces only)                                                                          |
| 1     | Two-step git audit (Discovery → Branch diff) → Preflight summary                                                   |
| 2     | Resolve PR template                                                                                                |
| 3     | Apply Smart Auto-Defaults & draft title + body                                                                     |
| 4     | Run triggered Pre-Gates (if any) → mandatory Consolidated Gate ([decision-gates.md](references/decision-gates.md)) |
| 5     | Push (if unpushed) + `gh pr create`                                                                                |
| 6     | Return PR URL and summary                                                                                          |

## Red flags — STOP

- Creating a PR or pushing because the user said "create PR" in chat without passing the Consolidated Gate
- Skipping repo template discovery or web-searching templates per PR
- Running `git diff ${BASE}...HEAD` before resolving `${BASE}`
- Analyzing only the latest commit instead of `${BASE}...HEAD`
- Running `git add .` / `git add -A` without explicit user approval at the Dirty-Tree Pre-Gate
- Letting `conventional-commit` trigger a duplicate staging prompt or print a standalone summary block mid-PR flow
- Appending AI attribution lines to commit messages or PR bodies
- Creating a PR with newlines, untyped prefixes, or >72 chars in `--title`
- Asking gate decisions in chat prose or lettered lists instead of the `question` tool

## Sub-skills

- **conventional-commit** — handles commits when the Dirty-Tree Pre-Gate approves committing uncommitted work

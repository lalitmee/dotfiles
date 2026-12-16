# grill-pr workflow

End-to-end: git audit → template resolution → Smart Auto-Defaults draft → Pre-Gates (if needed) → Consolidated Gate → push & `gh pr create`.

## Invoke

`/grill-pr` or natural language: "create PR", "open PR", "raise PR", "submit for review".
Add `full grill` to walk individual metadata and body sections step-by-step before the Consolidated Gate.

## Phase 0 — Confirm repo (multi-root only)

When the workspace has multiple git roots, run **Pre-Gate 0** via the `question` tool before auditing (set Recommended from cwd/branch context). Single-root workspaces skip Phase 0.

## Phase 1 — Two-step git audit

### Step 1A — Discovery (run in parallel)

```bash
git status -sb
git status --porcelain
git log --oneline -10
git symbolic-ref refs/remotes/origin/HEAD 2>/dev/null || gh repo view --json defaultBranchRef -q .defaultBranchRef.name
```

In the same parallel batch, read `.commitlintrc.js` / `.commitlintrc.json` and `CODEOWNERS` (`.github/CODEOWNERS`, `CODEOWNERS`, or `docs/CODEOWNERS`) if present. Resolve `BASE` from the default branch output (or user-specified base).

### Step 1B — Branch diff (run after `BASE` is resolved)

```bash
git log "${BASE}..HEAD" --oneline
git diff "${BASE}...HEAD"
```

### Preflight summary (report to user)

```text
Repo: {owner}/{repo}
Branch: {branch} ({ahead/behind} vs {upstream})
Base (inferred): {base}
Commits in PR: {n}
Working tree: {clean | staged | unstaged | untracked | mixed}
Template: {path or "default fallback"}
```

## Phase 2 — Resolve PR template

Follow [references/template-resolution.md](references/template-resolution.md). If multiple templates exist, ask which applies via the `question` tool before drafting.

## Phase 3 — Smart Auto-Defaults & draft PR content

Deterministically resolve metadata and draft the full PR before prompting:

- **Base branch:** inferred default branch (`staging` / `main` / `origin/HEAD`) unless specified upfront.
- **Status:** `Ready for review` unless user requested a draft PR.
- **Title:** commitlint-compliant conventional commit **header only** — single line, **≤72 chars**, derived from `git diff ${BASE}...HEAD` per [references/pr-title.md](references/pr-title.md).
- **Body:** populate the resolved template from `git diff ${BASE}...HEAD` and all commit messages in `${BASE}..HEAD`. Tick checkboxes clearly supported by the diff; mark missing required details with `[NEEDS INPUT: <reason>]`.
- **Linked issues:** extract `Fixes #N` / `Closes #N` or issue keys from branch name or commits when present; otherwise `None`.
- **Reviewers:** match changed paths against `CODEOWNERS` when unambiguous; otherwise `None`.
- **Labels:** infer only when repo labels match clear branch/type hints (e.g. `fix/` → `bug`); otherwise `None`.
- **Assignee:** `@me` if requested or established by repo convention; otherwise `None`.
- **Strip forbidden footers:** remove any lines matching "Made with", "Created by", or `Co-authored-by` AI attribution from the draft before presenting or creating.

## Phase 4 — Decision gates

Follow [references/decision-gates.md](references/decision-gates.md).

1. **Pre-Gates (run only if triggered):**
   - **Pre-Gate 1 (Scope / Split):** Diff combines unrelated concerns.
   - **Pre-Gate 2 (Dirty working tree):** Staged, unstaged, or untracked changes exist. If user approves committing, invoke `conventional-commit` with an explicit staging override (`stage all` or `staged only`) and suppress its standalone summary block; then re-run Step 1B (`git log` and `git diff ${BASE}...HEAD`) and refresh the draft.
   - **Pre-Gate 3 (Unresolved `[NEEDS INPUT]`):** Drafted body contains `[NEEDS INPUT: …]` placeholders.
2. **Consolidated Gate (always required):**
   - Show the complete PR Preview (base, branch, push status, ready/draft, title, reviewers, labels, assignee, linked issues, and full body) in chat, then call the `question` tool once (`Create PR (Recommended)`, `Edit metadata`, `Edit title or body`, `Cancel`).

Do **not** use TodoWrite or Task tools during this workflow.

## Phase 5 — Execute (after Consolidated Gate `Create PR` approval only)

1. Validate `${TITLE}` per [references/pr-title.md](references/pr-title.md) (single line, ≤72 chars, `npx commitlint` when available). Redraft if validation fails.
2. Verify `${BODY}` has zero AI attribution lines.
3. Run sequentially:

```bash
# Run when branch has unpushed commits or no upstream tracking branch
git push -u origin HEAD

gh pr create \
  --base "${BASE}" \
  --title "${TITLE}" \
  --title "${TITLE}" \
  --body "${BODY}" \
  ${DRAFT_FLAG} \
  ${REVIEWER_FLAGS} \
  ${LABEL_FLAGS} \
  ${ASSIGNEE_FLAG}
```

Expand optional flags only when set:

- Draft: `--draft`
- Reviewers: `--reviewer user1,user2`
- Labels: `--label name1,name2`
- Assignee: `--assignee @me`

## Phase 6 — Post-create

- Return Markdown link to the created PR URL.
- Summarize base branch, draft/ready status, and any applied reviewers/labels.
- If created as a draft PR, remind the user to mark it ready for review when appropriate.

## Refresh template

When user says `refresh PR template`: re-run web research, update [references/default-pr-template.md](references/default-pr-template.md), and report changes.

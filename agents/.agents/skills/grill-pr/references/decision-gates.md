# Decision gates (mandatory)

Every Pre-Gate and the Consolidated Gate uses the **`question` tool** — never bullet lists, lettered options, or open-ended chat questions.

## Hard rules

1. **One `question` tool call per turn** — never batch multiple gates into one question.
2. **Recommended option first** — append `(Recommended)` to the first option's label.
3. **Minimum 2 options** per question; include `Custom` where free-form input applies.
4. **No chat-text bypass** — do **not** treat free-text `"yes"`, `"looks good"`, or `"create PR"` in chat as gate approval unless selected via the `question` tool.
5. After each selection, log a one-line **`Resolved:`** summary and proceed.

## Pre-Gates (triggered only when applicable)

Skip all Pre-Gates when the workspace is single-root, the diff is a single concern, the working tree is clean, and the draft has no `[NEEDS INPUT]` placeholders.

| Pre-Gate             | Trigger condition                          | Prompt                                                   | Options (Recommended first)                                                           |
| -------------------- | ------------------------------------------ | -------------------------------------------------------- | ------------------------------------------------------------------------------------- |
| **0. Repo**          | Multi-root workspace                       | Which repo for this PR?                                  | `{cwd/branch repo} (Recommended)` · `{other repo}` · `Custom`                         |
| **1. Split**         | Diff mixes unrelated concerns              | Unrelated concerns detected — split PRs?                 | `Split into separate PRs (Recommended)` · `Keep as single PR` · `Cancel`              |
| **2. Dirty tree**    | Staged, unstaged, or untracked files exist | Working tree has uncommitted changes — commit before PR? | See Dirty-Tree options below                                                          |
| **3. Missing input** | Draft body contains `[NEEDS INPUT: …]`     | Draft has unresolved `[NEEDS INPUT]` gaps — fill now?    | `Provide missing details (Recommended)` · `Keep placeholders and continue` · `Cancel` |

### Pre-Gate 1 — Split details

If the user selects `Split into separate PRs`, pause execution until the user confirms which files/commits belong in the first PR.

### Pre-Gate 2 — Dirty tree & `conventional-commit` delegation

List staged, unstaged, and untracked paths separately before calling the `question` tool:

- **Mixed (staged + unstaged/untracked):** `Commit staged only (Recommended)` · `Stage all & commit` · `Skip uncommitted changes` · `Cancel`
- **Unstaged/untracked only:** `Stage all & commit (Recommended)` · `Skip uncommitted changes` · `Cancel`
- **Staged only:** `Commit staged only (Recommended)` · `Skip uncommitted changes` · `Cancel`

When committing is chosen:

1. Invoke **`conventional-commit`** with an explicit staging override so it skips its own staging confirmation prompt and suppresses its standalone `## Conventional Commit` summary block (returning only inline commit SHA + subject):
   - `Stage all & commit` → pass override `stage all`
   - `Commit staged only` → pass override `staged only`
2. Re-run `git log "${BASE}..HEAD" --oneline` and `git diff "${BASE}...HEAD"` and refresh the PR draft before proceeding.

### Pre-Gate 3 — Missing input details

List each `[NEEDS INPUT: …]` placeholder before calling the `question` tool. If the user selects `Provide missing details`, accept their prose reply in the next turn, update the draft body, and proceed to the Consolidated Gate.

## Consolidated Gate (mandatory for every PR)

Before calling the `question` tool, display the full **PR Preview** in your message:

```text
Base: {base} ← {branch} (push: {yes, unpushed | no, already pushed})
Status: {Ready for review | Draft}
Title: {title}
Reviewers: {reviewers or none} | Labels: {labels or none} | Assignee: {assignee or none} | Linked issues: {issues or none}

Body preview:
{full drafted body with zero AI attribution}
```

Then ask **one** `question` tool call:

- **Prompt:** `Create this PR?`
- **Options:**
  1. `Create PR (Recommended)` — push (if unpushed) and create PR via `gh pr create`
  2. `Edit metadata` — override base branch, draft status, reviewers, labels, assignee, or linked issues
  3. `Edit title or body` — revise PR title or body content
  4. `Cancel` — abort without pushing or creating PR

### Handling `Edit metadata`

1. Ask which field(s) to edit via `question` tool (`multiple: true`): `Base branch`, `Draft vs Ready`, `Reviewers`, `Labels`, `Assignee`, `Linked issues`.
2. Resolve the selected field(s) via `question` tool (verifying collaborator handles with `gh api repos/{owner}/{repo}/collaborators/{user}` when reviewers are added).
3. Re-display the updated **PR Preview** and return to the **Consolidated Gate**.

### Handling `Edit title or body`

1. Ask via `question` tool: `Edit title (Recommended)` · `Edit body` · `Edit both`.
2. Accept the user's replacement or edit instructions in chat, re-validate title length/commitlint, strip any AI attribution, and return to the **Consolidated Gate**.

## Escape hatches

| User says         | Effect                                                                                           |
| ----------------- | ------------------------------------------------------------------------------------------------ |
| `full grill`      | Walk individual metadata and body sections one node at a time before the Consolidated Gate       |
| `skip grilling`   | Skip optional Pre-Gates (except multi-root ambiguity) and jump directly to the Consolidated Gate |
| `stop` / `cancel` | Abort immediately; no commit, push, or PR creation                                               |

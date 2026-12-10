---
name: workspace-push
description: >
  Use when the user invokes /workspace-push or asks to stage all, commit, and
  push across the workspace or multiple repositories. Auto-discovers all dirty
  git repositories in the workspace, stages all changes, generates
  commitlint-compliant Conventional Commit messages, commits, pushes, and
  automatically falls back to --no-verify if a commit or push hook fails.
  Supports repo filters (only/skip), path filters, staged-only, --no-push,
  --dry-run, --strict, and --split to group unrelated changes into separate
  commits before pushing. Always prevents agent-attribution trailers. For
  single-repo interactive staging or message-only drafting, prefer the
  conventional-commit skill instead.
---

# Workspace Push

Auto-discover all dirty git repositories across the workspace, stage all changes, generate commitlint-compliant Conventional Commit messages, commit, and push by default. Automatically fall back to `--no-verify` if a commit or push hook fails. Optionally split unrelated changes into separate commits with `--split`. Always return the structured summary below — never raw messages only.

**Type/scope/breaking rules:** See [REFERENCE.md](REFERENCE.md).

## Defaults & Overrides

| Dimension           | Default behavior                                           | Rare / explicit overrides                                                                                       |
| ------------------- | ---------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------- |
| **Workspace scope** | All dirty git repos in the workspace                       | `only <repo(s)>`, `skip/except <repo(s)>`, `current repo only`, or `--pick` / `ask which repos`                 |
| **Staging**         | Stage all (`git add -A`) per target repo                   | `staged only`, explicit file paths, or `ask before staging`                                                     |
| **Commit grouping** | Single commit per repo                                     | `--split` / `split commits` / `separate commits` (group unrelated changes into multiple commits before pushing) |
| **Mode**            | Commit + push (including bare `/workspace-push`)           | `message-only` / `--message-only`, `--dry-run`, `--no-push` / `commit only`                                     |
| **Hook fallback**   | Try normal first; retry with `--no-verify` on hook failure | `--strict` / `--no-fallback` (hard-stop on hook failure); `--no-verify` / `-n` (skip hooks immediately)         |

## Workflow

1. **Parse request** — extract mode, push override, staging override, `--split`, repo include/exclude filters, `--strict` / `--no-verify`, and passthrough `git commit` / `git push` flags. If `--split` and `--amend` are both passed, **STOP** and ask the user to choose one.
2. **Discover workspace repos** — find all git repositories in the workspace (workspace root(s) and nested repos/submodules), ignoring dependency/build folders. Check `git -C <repo> status --porcelain` in parallel across all discovered repos.
3. **Select target repos** — drop clean repos and apply any include/exclude filters.
   - If zero dirty target repos remain → stop with `Mode: no changes`.
   - If the user asked to choose (`--pick` / `ask which repos`) → pause with the dirty-repo list before staging/committing.
   - When nested repos or submodules exist, process child repos before their parent repo.
4. **Gather per-repo context** (parallel across target repos):
   - `git -C <repo> status --short`
   - `git -C <repo> status -sb` (branch & upstream)
   - `git -C <repo> log -5 --oneline`
   - Read `.commitlintrc.js` / `.commitlintrc.json` / `.commitlintrc.yml` if present; default `@commitlint/config-conventional`.
5. **Secrets gate** — before staging any unstaged/untracked paths, scan them and their diffs for `.env*` (excluding `.env.example`/`.env.sample`), private keys (`*.pem`, `*.key`, `id_rsa`), or credential files. If found, **STOP for that repo** and ask whether to exclude them, stage anyway, or skip the repo.
6. **Stage & group** (skipped in `message-only` mode):
   - **Default (single commit):** run `git -C <repo> add -A` (or `git -C <repo> add -- <paths>`, or keep existing index in `staged only`). Re-read `git -C <repo> diff --staged`; if empty, mark repo `no changes`.
   - **With `--split`:** follow **Split Commits (`--split`)** below to partition target paths into ordered logical groups and execute steps 7–8 per group.
7. **Draft message** — draft `<type>[scope]: <subject>` + body bullets + `BREAKING CHANGE:` footer from the current staged diff. Write exact bytes to a unique temp file (`/tmp/workspace-push-msg-<repo-slug>.txt`, or `/tmp/workspace-push-msg-<repo-slug>-<i>.txt` when splitting). **Never** add agent-attribution trailers.
8. **Commit + hook fallback + attribution verify** (when `Mode` is `committed`):
   - Run `git -C <repo> commit [flags] -F <temp-file>`.
   - If commit fails **due to a git hook** (and `--strict` was not passed), retry with `--no-verify` and record `Hook fallback: commit (--no-verify)` plus the short hook failure reason.
   - Run mandatory attribution verification; remediate if polluted.
   - When `--split` is active, repeat steps 6–8 for each group. If any group fails (non-hook) or is attribution-blocked, **STOP remaining groups for that repo** and do not push.
9. **Push + hook fallback** (when `Mode` is `committed`, push is enabled, and all new commits in the repo pass attribution verification):
   - Push **once per repo** after all commits for that repo succeed.
   - Skip if detached HEAD (`Push: skipped (detached HEAD)`).
   - Run `git -C <repo> push [flags]` (or `git -C <repo> push -u origin HEAD` when upstream is missing).
   - If push fails **due to a pre-push hook** (and `--strict` was not passed), retry with `--no-verify` and record `Hook fallback: push (--no-verify)` plus the short hook failure reason.
   - If push fails for non-hook reasons (non-fast-forward, auth, protected branch, network), stop and report failure — never auto-retry with `--force`.
10. **Return summary** — output the structured template covering all targeted repos (and note any clean or excluded repos).

## Workspace Repo Discovery

Discover all git repos across the workspace root(s) in one pass:

```bash
find . \
  \( -name node_modules -o -name .venv -o -name dist -o -name build -o -name .next -o -name vendor -o -name target \) -prune \
  -o \( -name .git \( -type d -o -type f \) -print \) \
  | sed 's|/\.git$||'
```

For multi-root workspaces, run discovery across every open workspace root. Deduplicate paths, then run `git -C <repo> status --porcelain` in parallel.

### Repo Scope Overrides

| User signal                                               | Behavior                                                 |
| --------------------------------------------------------- | -------------------------------------------------------- |
| No repo mentioned (default)                               | Process all dirty repos in workspace                     |
| `only <repo>`, `just <repo1> and <repo2>`, `current repo` | Process only named repo(s)                               |
| `except <repo>`, `skip <repo>`, `without <repo>`          | Process all dirty repos except excluded ones             |
| `--pick`, `ask which repos`, `let me choose`              | List dirty repos with file counts and wait for selection |

## Mode Detection

| User intent                                                                          | Mode           | Action                                                                                                                                      |
| ------------------------------------------------------------------------------------ | -------------- | ------------------------------------------------------------------------------------------------------------------------------------------- |
| `/workspace-push`, `workspace push`, `push all`, flags like `--split`, `--no-verify` | `committed`    | Stage (default: all) → commit (single or split) → push (unless `--no-push`)                                                                 |
| `message-only`, `--message-only`                                                     | `message-only` | Do **not** stage, commit, or push                                                                                                           |
| `--dry-run` passed                                                                   | `dry-run`      | Stage/plan per rule, validate messages (`git commit --dry-run` for single; group preview + commitlint check for `--split`); do **not** push |
| All target repos clean                                                               | `no changes`   | Do **not** stage, commit, or push                                                                                                           |

**Violating mode detection is a skill failure.** Message-only requests must never run `git add`, `git commit`, or `git push`.

## Staging Rules

| Signal                                        | Behavior                                                                                         |
| --------------------------------------------- | ------------------------------------------------------------------------------------------------ |
| Default (no staging flag mentioned)           | `git -C <repo> add -A` (or per-group `git add -A -- <paths>` with `--split`), after secrets gate |
| `staged only`, `commit staged`, `only staged` | Operate on currently staged files only; skip repos with 0 staged files                           |
| Explicit path list (e.g., `only src/auth.ts`) | Restrict staging/splitting strictly to `<paths>`                                                 |
| `ask before staging`, `--confirm-stage`       | Pause and show staged/unstaged/untracked files before staging                                    |

In `message-only` mode: read `git -C <repo> diff --staged` only. If staged is empty, return `Mode: no changes` (never stage automatically).

## Split Commits (`--split`)

**Opt-in only:** Never split commits unless the user passes `--split`, `split commits`, or `separate commits`. Incompatible with `--amend`.

### Grouping Heuristics

1. **Determine candidate paths:**
   - Default staging: all dirty paths in the repo (after secrets gate).
   - `staged only`: record the exact list of currently staged paths via `git -C <repo> diff --cached --name-only` and restrict splitting strictly to those paths.
   - Explicit paths: restrict splitting to those paths.
2. **Partition at file granularity** by logical concern:
   - Monorepo package or distinct app module/scope (e.g., `packages/auth` vs `packages/ui`).
   - Conventional commit type (`feat`, `fix`, `refactor`, `build`, `ci`, `chore`, `docs`, `test`).
   - Keep tightly coupled changes together (e.g., a feature file + its unit tests + its types stay in one commit unless tests/docs belong to an independent change).
   - **Never** use interactive hunk staging (`git add -p`). If a single file mixes unrelated edits, place it in its primary logical group and note that in the summary.
3. **Order groups cleanly:** foundational changes (`build`/`chore`/`refactor`) → functional changes (`feat`/`fix`) → standalone `test`/`docs`.
4. **Cohesive fallback:** If all candidate files belong to one logical change, create a single commit as normal and report `Grouping: single (no split needed)`.

### Split Execution (`committed` mode)

1. Capture any pre-existing staged paths if `staged only` was requested, then clear the index so groups do not bleed into each other:

   ```bash
   git -C <repo> reset
   ```

2. For each group `i` in order (`1..K`):
   - Stage only that group's paths (handles additions, edits, and deletions):

     ```bash
     git -C <repo> add -A -- <group-i-paths>
     ```

   - Read `git -C <repo> diff --staged` and draft that group's message to `/tmp/workspace-push-msg-<repo-slug>-<i>.txt`.
   - Commit with user flags (and hook-failure `--no-verify` fallback if needed).
   - Run mandatory attribution verification on `HEAD` (+ remediate if matched). If still polluted or if a non-hook commit error occurs, **STOP immediately**, leave remaining groups uncommitted, and do **not** push.
3. After all `K` commits succeed, verify attribution across all `K` new commits before running a single `git -C <repo> push`:

   ```bash
   git -C <repo> log -n <K> --format=%B | grep -i -E 'co-authored-by.*(cursor|copilot|codex|claude|chatgpt|gemini)'
   ```

### Split with `message-only` or `--dry-run`

- **`message-only --split`:** Inspect currently staged diffs (`git -C <repo> diff --staged`), group staged files logically, and output the proposed split messages + file lists without modifying the index or committing.
- **`--dry-run --split`:** Output each proposed commit group (files + drafted message), validate each message with commitlint if configured, and leave the repo uncommitted and unpushed.

## Push Behavior (on by default)

Push runs automatically after every successful commit (or after all `--split` commits in a repo succeed) when attribution checks are clean.

| Signal                                                        | Push?                |
| ------------------------------------------------------------- | -------------------- |
| Default (`committed` mode, bare `/workspace-push`, `--split`) | yes                  |
| `--no-push`, `don't push`, `commit only`, `no push`           | no (`Push: skipped`) |
| `message-only`, `--dry-run`, `no changes`, `cancelled`        | no                   |

## Hook Failure Fallback (`--no-verify`)

Run hooks normally first unless the user explicitly passed `--no-verify` / `-n` upfront.

**Trigger fallback automatically ONLY on hook failures:**

- Commit hook signals: `pre-commit`, `commit-msg`, `husky`, `lint-staged`, `.git/hooks/`, `hook failed`, or linter/formatter exit triggered by a commit hook.
- Push hook signals: `pre-push`, `husky`, `.git/hooks/pre-push`, or test/lint runner triggered by a push hook.

**Do NOT use `--no-verify` fallback on non-hook failures:**

- Commit: merge conflicts, lockfile (`.git/index.lock`), missing git author config, empty diff.
- Push: `[rejected]`, `non-fast-forward`, `fetch first`, `protected branch`, `Authentication failed`, `Permission denied`, network errors.

When fallback triggers on `git commit`:

1. Retry with `git -C <repo> commit --no-verify [flags] -F <temp-file>`.
2. If the repo has commitlint configured, validate the message file manually:

   ```bash
   npx --no-install commitlint < <temp-file>
   ```

3. Report the exact fallback and short failure reason in the summary.

When fallback triggers on `git push`:

1. Retry with `git -C <repo> push --no-verify [flags]` (preserving `-u origin HEAD` if upstream was missing).
2. Report the exact fallback and short failure reason in the summary.

If `--strict` or `--no-fallback` was passed, do **not** retry with `--no-verify`; stop and report the hook error.

## Git Commit & Push Flag Passthrough

### Commit Flags (inserted between `git commit` and `-F`)

| Flag                                             | Gate                                                                                                  |
| ------------------------------------------------ | ----------------------------------------------------------------------------------------------------- |
| `--no-verify` / `-n`                             | Pass immediately if user requested; otherwise only via hook-failure fallback                          |
| `--amend`                                        | Only when user explicitly passes it; verify HEAD authorship + not pushed; incompatible with `--split` |
| `--signoff` / `-s`, `--allow-empty`, `--no-edit` | Pass through                                                                                          |
| `--author`, `--date`, `--fixup`, `--squash`      | Pass through with values                                                                              |
| `--dry-run`                                      | Pass through; set `Mode: dry-run`                                                                     |

### Push Flags

| Flag / form                                | Gate                                                                          |
| ------------------------------------------ | ----------------------------------------------------------------------------- |
| `--no-verify`                              | Pass immediately if user requested; otherwise only via pre-push hook fallback |
| `--force-with-lease`                       | Only when user explicitly passes it                                           |
| `--force`                                  | Only when user explicitly passes it; **never** to `main`/`master`             |
| remote + branch (e.g., `origin my-branch`) | Pass through; default `origin` + current branch                               |
| `-u` / `--set-upstream`                    | Auto-add (`git push -u origin HEAD`) when branch has no upstream              |

## No Agent Attribution

**Iron rule:** Commits must never contain agent-attribution trailers (`Co-authored-by`, `Created-by`, `Made with`, or similar) naming any AI tool.

1. **Draft** — temp message file contains only conventional header/body/footer; zero attribution lines.
2. **Commit** — `git -C <repo> commit … -F <temp-file>`.
3. **Verify** (mandatory after every commit, before push):

   ```bash
   git -C <repo> log -1 --format=%B | grep -i -E 'co-authored-by.*(cursor|copilot|codex|claude|chatgpt|gemini)'
   ```

4. **Remediate if matched** — amend with hooks disabled using the same clean message file:

   ```bash
   git -C <repo> -c core.hooksPath=/dev/null commit --amend --no-verify -F <temp-file>
   ```

5. **Re-verify** — if still polluted, do **not** push that repo (and halt any remaining `--split` commits); report `Attribution check: blocked`, `Push: blocked (attribution trailer)`.
6. **Pre-push gate** — verify all newly created commits (`git -C <repo> log -n <K> --format=%B`) are clean immediately before `git push`.

## Response Template

**Every invocation ends with this structure.**

For a **single repo**, output the repo block directly. For **multiple repos**, include the workspace overview table followed by one compact block per processed repo. When `--split` creates multiple commits in a repo, list each commit sequentially under that repo block.

````markdown
## Workspace Push

**Workspace:** N dirty / M total repos processed (skipped clean: repo-c, repo-d)

| Repo     | Branch   | Mode      | Grouping  | Commits              | Hook Fallback                       | Attribution | Push                     |
| -------- | -------- | --------- | --------- | -------------------- | ----------------------------------- | ----------- | ------------------------ |
| `repo-a` | `feat/x` | committed | split (2) | `abc1234`, `bcd2345` | none                                | clean       | pushed (`origin/feat/x`) |
| `repo-b` | `main`   | committed | single    | `def5678`            | commit (`--no-verify`: lint-staged) | clean       | pushed (`origin/main`)   |

### `repo-a`

#### Commit 1/2 — `abc1234` (3 files)

**Message:**

```
feat(auth): add token refresh middleware

- Refresh access tokens 60s before expiry
```

**Files:** `src/auth/refresh.ts`, `src/auth/index.ts`, `src/auth/refresh.test.ts`
**Hook fallback:** `none`
**Attribution check:** clean

#### Commit 2/2 — `bcd2345` (1 file)

**Message:**

```
docs(readme): document auth environment variables
```

**Files:** `README.md`
**Hook fallback:** `none`
**Attribution check:** clean

**Git flags:** `none`
**Push:** pushed (`origin/feat/x`)
````

For a single-commit repo, keep the compact flat format (no `#### Commit 1/1` subheading needed):

````markdown
### `repo-b`

**Message:**

```
<type>(<scope>): <subject>

- bullet if needed
```

**Git flags:** `none` or list flags used
**Hook fallback:** `none` or `commit (--no-verify: <short reason>)` / `push (--no-verify: <short reason>)`
**Staged files:** N files (or `none`)
**Commit SHA:** `def5678` (omit if not committed)
**Attribution check:** clean | amended | blocked | n/a
**Push:** pushed (`origin/branch`) | skipped | failed (<reason>) | blocked | n/a
````

## Safety Gates

| Situation                                 | Rule                                                                 |
| ----------------------------------------- | -------------------------------------------------------------------- |
| Secrets in unstaged/untracked diff        | Pause that repo; warn before staging `.env`, keys, or credentials    |
| `--split` + `--amend` together            | Refuse; ask user to choose one                                       |
| Mid-sequence failure during `--split`     | Stop remaining groups in that repo; do **not** push partial sequence |
| Non-hook push failure (rejected/auth)     | Report failure; **never** auto-retry with `--force`                  |
| `--force` to `main`/`master`              | Refuse; warn user                                                    |
| `--amend`                                 | Only when explicitly requested; verify HEAD authorship + not pushed  |
| Detached HEAD                             | Commit if requested, but skip push (`Push: skipped (detached HEAD)`) |
| Attribution not clean                     | Remediate once; if still polluted, block push                        |
| `message-only` mode                       | Never run `git add`, `git commit`, or `git push`                     |
| `--strict` passed                         | Do not fall back to `--no-verify` on hook failure                    |
| All target repos clean                    | `Mode: no changes`; do not stage, commit, or push                    |
| Mixed unrelated changes without `--split` | One primary type + body bullets; mention `--split` if helpful        |

## Red Flags — STOP

- Splitting commits when the user did not pass `--split` / `split commits`
- Running `--split` and `--amend` together
- Using interactive `git add -p` or silently dropping files during a split
- Pushing after a mid-sequence `--split` commit fails or fails attribution verification
- Committing, staging, or pushing on a `message-only` request
- Using `--no-verify` on non-hook errors (merge conflicts, non-fast-forward, auth errors)
- Retrying a rejected push with `--force` without explicit user request
- Force pushing to `main` or `master`
- Staging `.env`, private keys, or credentials silently via `git add -A`
- Skipping attribution verification on any commit in a split sequence before push
- Overwriting a shared temp message file across concurrent repo or split commits
- Skipping dirty workspace repos when the user did not restrict repo scope
- Returning bare commit messages without the summary template
- Writing generic subjects ("fix bug", "update files") or omitting `BREAKING CHANGE:` on breaking public API changes

## Rationalizations

| Excuse                                                         | Reality                                                                                             |
| -------------------------------------------------------------- | --------------------------------------------------------------------------------------------------- |
| "Only commit the current directory"                            | Scan all workspace repos unless user narrowed scope                                                 |
| "Changes look unrelated, I'll split automatically"             | Single commit is default; only split when user requests `--split`                                   |
| "Check attribution only on the final split commit"             | Verify after every commit and across all `K` new commits before pushing                             |
| "Push the commits that succeeded even though split 3/4 failed" | Never push a partially failed split sequence                                                        |
| "Ask before staging every time"                                | Default is stage-all; only pause for secrets or explicit `--confirm-stage`                          |
| "Ask before pushing"                                           | Default is commit + push; skip only on `--no-push` / `commit only`                                  |
| "Skip hooks right away to save time"                           | Try hooks normally first; fall back to `--no-verify` only if a hook fails (unless user passed `-n`) |
| "Push was rejected, retry with `--no-verify` or `--force`"     | `--no-verify` is only for pre-push hook failures; never auto-force                                  |
| "It's just a `.env` file in a dev repo"                        | Secrets gate always pauses before staging                                                           |
| "Agent attribution is harmless"                                | Policy forbids it; verify and block push if polluted                                                |
| "Summary table is redundant for multiple repos"                | Always return the structured summary with fallback status clearly visible                           |

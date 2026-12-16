---
name: session-handoff
description: Generate a structured session wrap-up and handoff report after a long or multi-step coding session. Use when the user asks to summarize progress, wrap up a session, check what files or resources were modified, review executed tests, scripts, and convention checks, or list remaining next actions before clearing context or switching tasks.
---

# Session Wrap-Up & Handoff

Audit the current session and produce a concise, scannable handoff brief so work can be understood, verified, and resumed immediately without re-reading the conversation.

## Rules

- **Zero Hallucination & Diff Verification:** Only report actions, files, tests, rules, and decisions that actually occurred in this session. Verify against actual workspace state (such as `git status` or directory state) so indirect changes made by scripts are captured. Mark anything uncertain as `[Unverified]`.
- **Lead With a One-Line Verdict:** Start the response with a single crisp sentence stating the overall outcome (e.g., _"All mismatches resolved; working tree is verified and ready to commit."_ or _"Core migration is complete, but 2 integration tests remain blocked on staging env vars."_).
- **Unified Surface & Artifact Table:** Present all touched, script-generated, and key inspected surfaces in a single Markdown table so state across files, generated outputs, and deployed/reference targets is obvious at a glance.
  - Include both direct edits and indirect side effects created by scripts (explicitly tag the script in the table, e.g., `via scripts/build.py`).
  - Use clear status labels such as `created`, `modified`, `regenerated`, `aligned`, `corrected`, `unchanged`, or `inspected only`.
- **Capture Tests, Scripts & Convention Checks (Signal Over Noise):**
  - **Include:** Test suites run (with exact test/row/parity counts and `PASS`/`FAIL`), linters, type checks, schema/data validations, project conventions or agent rules enforced (`CLAUDE.md`, `AGENTS.md`, `.cursorrules`, `SKILL.md` specs, formatting/style rules), and state-changing project scripts (`scripts/*`, `Makefile`, `package.json` scripts).
  - **Exclude:** All read-only, exploratory, or navigation shell commands (`ls`, `cat`, `rg`, `grep`, `find`, `git status`, `git diff`, `pwd`, etc.).
  - **Collapse Reruns:** Never list repeated debugging attempts separately. Collapse multiple runs of the same test or script into a single line showing the final outcome.
- **Surface Root-Cause Defects & State Caveats:**
  - Call out any real defects or convention drift discovered and fixed (and _why_ they happened).
  - Flag repo, git `HEAD`, deployment, or test-coverage blind spots that the next session must know about before acting.
- **Strict Next-Action Rule:** Never invent filler tasks or generic suggestions. If all session objectives are finished and nothing remains, write verbatim: **"No pending next actions — all session objectives are complete."**
- **Blockers First:** If an unresolved error, failing check, or missing decision blocks progress, list it as item `1` under **Next Actions**.

## Output Format

Respond using this exact Markdown structure (omit optional sub-sections when empty rather than writing "None"):

<One-sentence executive of session state. summary the>

### 1. Surfaces & Artifacts

| Surface        | Change / Detail                      | Source                                 | Status                                               |
| :------------- | :----------------------------------- | :------------------------------------- | :--------------------------------------------------- |
| `path/to/file` | Specific change or verified property | direct edit / `via script` / reference | `modified` / `regenerated` / `aligned` / `unchanged` |

### 2. Tests, Scripts & Convention Checks

```text
<Category>   <Suite, rule, check, or project script + count/metric>   <PASS | FAIL | APPLIED>
```

_(Group test runs, linter/type/convention checks, rule validations, and key state-changing scripts here using aligned columns. Omit this section only if no tests, checks, or project scripts were run.)_

### 3. Findings & State Caveats

_(Omit this section if no non-obvious defects or repo/test caveats exist.)_

- **Defects & Drift Fixed:**
  1. **`path/to/file`:** What was broken or out of convention, why it happened, and how the fix prevents recurrence.
- **State & Coverage Caveats:**
  - **Repo / Deployment / Test Blind Spot:** Critical context about uncommitted working tree vs `HEAD`, un-deployed changes, or gaps in what the checks actually verify.

### 4. Next Actions

1. **[Action Item]:** Concrete next step with the exact file, command, or entry point (or state **"No pending next actions — all session objectives are complete."**).

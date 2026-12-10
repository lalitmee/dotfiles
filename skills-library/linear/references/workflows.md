# `LAB` Workflows

Apply the [workspace check, authorization rules, and write verification](../SKILL.md) in every workflow.

---

## 1. Capture

Use when turning a rough thought, URL, bug, or deferred coding task into a Linear issue.

1. **Resolve context (read-only):** Resolve the best existing project from the live project list. Search using identifying phrases and related terms, then inspect plausible issue matches before creating.
2. **Draft complete fields:**
   - **Title:** Concise, imperative (e.g., `Optimize zsh startup latency`).
   - **Project:** Best matching existing project.
   - **Label:** Pick 1 of `Feature`, `Improvement`, `Bug`, `Research`, `Experiment`.
   - **Priority:** `Urgent`, `High`, `Medium`, or `Low` (never `No priority`).
   - **Status:** Default to `Backlog`. Use `Todo` only if the user explicitly intends near-term execution.
   - **Cycle:** Default to `None`. If the user asks to add a "someday" or unvetted item to the current cycle, push back briefly (especially if the current cycle already has carried-over items) and recommend `Backlog`.
   - **Description:** 1–3 concise sentences covering context/why and what "done" looks like.
3. **Apply authorization:** Show a draft for a proposal or unclear request. If a matching issue exists, let the user choose whether to update it or create a separate one. A clear capture instruction can proceed once the checks pass.
4. **Save and verify:** Save the issue, verify the result, and return its identifier and URL.

---

## 2. Triage & Cycle Planning

Use when planning a 2-week cycle, cleaning up `Backlog`, or deciding what to work on next.

1. **Inspect current state (read-only):**
   - Call `list_cycles` for team `LAB` to identify the current cycle.
   - Call `list_issues` for `Focus` (current cycle) and `Active By Project` (or `Backlog` / `Todo` issues).
2. **Audit rollovers first:**
   - Flag any issues carried over from prior cycles with 0 progress.
   - Recommend for each: **Keep in Focus**, **Demote to Backlog**, or **Cancel**.
3. **Propose promotions:**
   - Suggest 2–4 high-leverage `Backlog` issues to move to `Todo` + current cycle (`Focus`).
   - Flag any active project still stuck in `Backlog` status if it has active `Todo` / `In Progress` issues.
4. **Apply authorized changes:** Show proposed moves with issue IDs and old and new statuses and cycles. Wait for approval of proposed moves. A direct request to move specified issues authorizes those routine changes. Preview and obtain separate confirmation for cancellations or structural changes. Verify each write and report partial failures.

---

## 3. Execution Sync

Use when starting, updating, or finishing work on an existing issue.

1. **Locate issue (read-only):** Fetch via `get_issue` or `list_issues`.
2. **Determine the requested transition:**
   - **Starting:** Move status to `In Progress`.
   - **Mid-flight update:** Draft a short comment (`save_comment`) with key findings, blockers, or decisions.
   - **Finishing:** Move status to `Done` and draft a brief outcome comment (what shipped, commit/PR or verification note).
3. **Save and verify:** Apply the status change or comment covered by the request. A request to change status alone covers only that status change. Offer the progress or outcome comment as a draft unless posting it is also authorized. Verify each write.

---

## 4. Review / Digest

Use for a weekly check-in, cycle-end retrospective, or quick status overview. **Read-only by default.**

1. **Gather data (read-only):**
   - Current cycle (`list_cycles`) and its `Focus` issues.
   - `Active By Project` issues and `list_projects`.
2. **Present concise digest:**
   - **Current Cycle (`Focus`):** Completed vs. In Progress vs. Todo, plus rollover count.
   - **By Project:** Active work grouped by project.
   - **Hygiene Gaps:** Issues missing `labels`, `priority`, or `project`; projects with active issues still marked `Backlog`.
3. **Optional next step:** Offer **Triage & Cycle Planning** for any flagged items. A review request authorizes reads only.

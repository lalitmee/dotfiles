# `LAB` Workflows

Every workflow assumes **Hard Gate 1** (`whoami` / `get_workspace` verified as `https://linear.app/lalitmee`) has passed and **Hard Gate 2** (explicit user confirmation before every write) is enforced.

---

## 1. Capture

Use when turning a rough thought, URL, bug, or deferred coding task into a Linear issue.

1. **Resolve context (read-only):** Call `list_projects` (if not already fetched in this session) to match the best existing project. Optionally check `list_issues` with a short query to avoid duplicates.
2. **Draft complete fields:**
   - **Title:** Concise, imperative (e.g., `Optimize zsh startup latency`).
   - **Project:** Best matching existing project.
   - **Label:** Pick 1 of `Feature`, `Improvement`, `Bug`, `Research`, `Experiment`.
   - **Priority:** `Urgent`, `High`, `Medium`, or `Low` (never `No priority`).
   - **Status:** Default to `Backlog`. Use `Todo` only if the user explicitly intends near-term execution.
   - **Cycle:** Default to `None`. If the user asks to add a "someday" or unvetted item to the current cycle, push back briefly (especially if the current cycle already has carried-over items) and recommend `Backlog`.
   - **Description:** 1–3 concise sentences covering context/why and what "done" looks like.
3. **Confirm:** Present the compact preview and wait for user approval.
4. **Save:** Call `save_issue` and return the issue identifier + URL.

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
4. **Confirm batch:** Present the proposed table of changes and wait for approval before calling `save_issue` / `save_project`.

---

## 3. Execution Sync

Use when starting, updating, or finishing work on an existing issue.

1. **Locate issue (read-only):** Fetch via `get_issue` or `list_issues`.
2. **Propose transition:**
   - **Starting:** Move status to `In Progress`.
   - **Mid-flight update:** Draft a short comment (`save_comment`) with key findings, blockers, or decisions.
   - **Finishing:** Move status to `Done` and draft a brief outcome comment (what shipped, commit/PR or verification note).
3. **Confirm:** Show the exact status change and/or comment text and wait for approval before writing.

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
3. **Optional next step:** Ask if the user wants to run **Triage & Cycle Planning** to clean up any flagged items (no writes without confirmation).

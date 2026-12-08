---
name: linear
description: Use when managing personal Linear issues, projects, cycles, or reviews in the LAB workspace, or when spotting deferred work (refactoring, performance, tech debt, future ideas) during a coding session that may be worth tracking.
---

# Personal Linear (`LAB`)

## Overview

Manage Lalit's personal Linear execution lab (`LAB`) cleanly across any agent runtime using Linear MCP tools.

**Core principle:** Verify the personal workspace first, never mutate Linear without explicit confirmation, and keep `LAB` structured so every issue has a project, label, priority, and intentional cycle placement.

## Hard Gate 1: Personal Workspace Only

Before **any** Linear read or write in a session, verify the connected workspace via `whoami` or `get_workspace`.

- **Allowed workspace:** `https://linear.app/lalitmee` (workspace ID `f686941e-fd91-407c-abbb-53e905607efb`, team `LAB`).
- **If the connected workspace is anything else** (for example, a work workspace on a work laptop): **STOP immediately.** Do not list issues, do not suggest updates, and do not write. Reply:
  > Connected Linear workspace is `<name>` (`<url>`), not your personal `lalitmee` workspace. Stopping — this skill only runs against your personal `LAB` workspace.

## Hard Gate 2: Confirm Every Write

- **Read-only calls** (`whoami`, `get_workspace`, `list_issues`, `list_projects`, `list_cycles`, `list_custom_views`, `list_issue_labels`, `list_issue_statuses`, `get_issue`) may run freely after Hard Gate 1 passes.
- **Every write call** (`save_issue`, `save_project`, `save_comment`, status/priority/cycle/label edits, cancellations) **MUST** wait for explicit user approval first.
- Show a compact preview before asking:

```text
Proposed Linear write:
- Action: Create / Update issue
- Team: LAB
- Title: <imperative title>
- Project: <existing project name>
- Label: <Feature | Improvement | Bug | Research | Experiment>
- Priority: <Urgent | High | Medium | Low>
- Status: <Backlog | Todo | In Progress | Done | Canceled>
- Cycle: <None | Current cycle (Focus)>
- Description: <1-3 concise lines>

Proceed?
```

Even if the user says "I'm in a rush", "just log it", or "don't overthink it", show the compact preview and wait for a quick confirmation.

## Proactive Deferred-Work Offer

During normal coding, debugging, or review sessions (when Linear is connected to `lalitmee`), if you notice deferred work worth tracking — such as a performance optimization, refactor, tech debt, or future idea — **do not** create an issue silently and **do not** let it disappear.

Offer in one line:
> Want me to capture `<short title>` in Linear (`<Project>`, `<Label>`, `Backlog`)?

Only proceed to the Capture preview if the user says yes.

## Workflow Routing

Read [references/conventions.md](references/conventions.md) for the `LAB` taxonomy (projects, labels, statuses, custom views) and [references/workflows.md](references/workflows.md) for step-by-step playbooks.

| Trigger | Workflow | Key Output |
| :--- | :--- | :--- |
| "Log / capture / track this", or user accepts a deferred-work offer | **1. Capture** | Complete issue preview (`Project`, `Label`, `Priority`, `Status: Backlog`, `Cycle: None`) → confirm → `save_issue` |
| "Plan my cycle", "triage backlog", "what should I focus on" | **2. Triage & Cycle Planning** | Audit `Focus` rollovers + propose `Backlog` → `Todo` promotions → confirm batch |
| "Start working on LAB-X", "log progress", "mark done" | **3. Execution Sync** | Status transition + concise progress/outcome comment → confirm → `save_issue` / `save_comment` |
| "Weekly review", "digest", "status of my Linear" | **4. Review / Digest** | Read-only summary of `Focus`, `Active By Project`, and hygiene gaps |

## Tool-Agnostic MCP Usage

Agents expose Linear MCP tools under different prefixes (`linear:*`, `mcp__linear__*`, `call_mcp_tool` with `ServerName: "linear"`). Always use whichever Linear MCP tool surface is available in your runtime.

Resolve live projects, cycles, and statuses via MCP rather than hardcoding UUIDs; treat [references/conventions.md](references/conventions.md) as the convention contract and live MCP responses as the source of truth for current records.

## Rationalizations & Red Flags

| Rationalization | Reality |
| :--- | :--- |
| "User said they're in a rush / just log it, so I'll skip confirmation." | Confirmation is always required before any write. A 5-line preview takes 2 seconds to approve. |
| "User asked to create an issue on this laptop, so I'll use the connected work workspace." | Hard Gate 1 has zero exceptions. Never touch a non-`lalitmee` workspace. |
| "I'll skip priority/project/label to keep it fast." | Unlabeled, unprioritized issues are the exact clutter this skill prevents. Always populate all fields in the preview. |
| "User said throw this 'someday' idea into the current cycle." | Current cycle (`Focus`) is for intentional 2-week commitments. Push back and default to `Backlog`, letting the user explicitly override if they insist. |

**Red Flags — STOP and correct yourself:**
- Calling `save_issue`, `save_project`, or `save_comment` before calling `whoami` / `get_workspace`.
- Calling any write tool without a prior user confirmation in this turn.
- Creating an issue with `Project: None`, `Label: []`, or `Priority: No priority`.

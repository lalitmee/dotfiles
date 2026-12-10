---
name: linear
description: Manage personal Linear work in Lalit's LAB workspace, including capturing issues and deferred work, planning cycles, syncing progress, and reviewing the backlog.
---

# Personal Linear (`LAB`)

## Verify the workspace first

Before any issue, project, or other workspace reads or writes, verify the connection with `get_workspace` or `whoami` if it returns workspace identity. The allowed workspace is `https://linear.app/lalitmee`, ID `f686941e-fd91-407c-abbb-53e905607efb`, and the target team is `LAB`. Require an exact workspace ID match. If the tool also reports a workspace URL, it must match too. Resolve the live `LAB` team before acting on team-scoped records.

If the workspace differs or cannot be verified, stop live work and explain the mismatch or missing evidence. If Linear MCP is unavailable, provide drafts on request and state that live data was not checked. Use the connected Linear MCP tools exposed by the current runtime. Resolve current names and IDs from Linear and use the [LAB conventions](references/conventions.md) for taxonomy and defaults.

## Authorize the write

- A direct, unambiguous request authorizes the specified ordinary issue creation, update, assignment, status or cycle placement, or comment. Apply the pre-write checks and honor any confirmation required by the host or Linear.
- Reviews, vague requests, drafts, and proposals are read-only. Present the proposed changes and wait for approval before applying them. An acceptance of a deferred-work offer authorizes capture when the offer identifies the work clearly.
- Changes to workspace structure require separate explicit confirmation after a preview. This includes creating or modifying projects, labels, cycles, status definitions, teams, views, templates, initiatives, and automations. Show the target, current and proposed values, and material risks.
- Deleting, archiving, canceling, retiring, and other destructive actions require separate explicit confirmation naming the exact target after the preview. Marking an issue as a duplicate also closes it and follows this rule.
- In mixed batches, apply authorization to each item. Approval for routine changes does not cover structural or destructive items.

## Check before writing

- Resolve the live team, target, and fields relevant to the action, including project, status, labels, cycle, or assignee as applicable. Use exact IDs for writes. Ask which target to use if multiple plausible matches remain.
- Before creating an issue, search for its identifying phrases and related terms, and inspect plausible matches. If an existing issue covers the work, propose updating it and let the user choose before creating a separate issue. If the search cannot be completed, report the blocker and keep the issue as a draft.
- Before editing, read the current record, compare the intended changes to live values, and preserve unrelated fields. Before proposing structural changes, inspect existing objects and explain why they do not suffice.

## Verify after writing

Check each mutation response and re-read the affected record when the runtime supports it. For comments, check the comment response and list the issue's comments when available. Compare the persisted result with the authorized change. Report actual IDs or URLs and the fields that changed, with any failures or verification gaps listed explicitly. If the outcome of a write is uncertain, read or search for its result before retrying. Keep an unresolved outcome pending to avoid creating duplicate issues or comments.

## LAB workflows

Use the [workflow playbooks](references/workflows.md) for issue capture, triage and cycle planning, execution sync, and reviews. During coding, debugging, or review, offer to capture deferred work when it is worth tracking and the personal workspace has been verified. Identify the item, proposed project, label, and `Backlog` status in the offer.

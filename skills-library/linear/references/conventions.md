# `LAB` Workspace Conventions

## Workspace Identity (Gate Target)

- **Workspace Name:** `Lalit Kumar`
- **Workspace URL:** `https://linear.app/lalitmee`
- **Workspace ID:** `f686941e-fd91-407c-abbb-53e905607efb`
- **Team:** `LAB` — _"A personal execution lab for building useful things, learning deeply, testing ideas, and turning curiosity into real outcomes."_

## Project Labels (6 Life/Work Domains)

Always resolve the live project list via `list_projects` before mapping an issue. Never create a duplicate project; if no existing project fits, propose creating one with one of these 6 project labels and confirm first:

| Project Label | Domain                           | Example Projects                                          |
| :------------ | :------------------------------- | :-------------------------------------------------------- |
| `Build`       | Software, tools, apps, agents    | AI & Agents, Narrativ, Hacker News Client, Linux Launcher |
| `Learn`       | Deliberate skill acquisition     | Learn Go, Learn Rust Through Building                     |
| `Investment`  | Investing research & systems     | Investment                                                |
| `Income`      | Monetization & mentorship        | Topmate & Mentorship                                      |
| `Creator`     | Content, streaming, publishing   | Creator OS, Engineering Streaming Experiment              |
| `Systems`     | Personal environment & workflows | Dotfiles                                                  |

## Issue Labels (5 Work Types)

Every issue MUST have at least one of these 5 labels:

| Label         | When to Use                                                                                    |
| :------------ | :--------------------------------------------------------------------------------------------- |
| `Feature`     | Add a new capability, behavior, or user-facing functionality                                   |
| `Improvement` | Improve, refactor, simplify, optimize, or enhance something that already exists                |
| `Bug`         | Something is broken or behaves differently from intended behavior                              |
| `Research`    | Investigate, analyze, or answer an open question before deciding or building                   |
| `Experiment`  | Run a deliberate test to learn, validate a hypothesis, or compare approaches before committing |

## Issue Statuses

| Status        | Meaning in `LAB`                                                 |
| :------------ | :--------------------------------------------------------------- |
| `Backlog`     | Captured, scoped, or someday work — **default for new captures** |
| `Todo`        | Committed near-term work ready to pick up                        |
| `In Progress` | Actively being worked on right now                               |
| `Done`        | Completed with outcome verified                                  |
| `Canceled`    | Intentionally dropped (add a 1-line reason if non-obvious)       |
| `Duplicate`   | Superseded by another issue (link the canonical issue)           |

## Priority Guidelines

Never leave priority blank (`No priority`) on new captures:

- **Urgent:** Blocking active work or time-sensitive deadline
- **High:** Core leverage item for current cycle or active project
- **Medium:** Solid improvement or planned work (default when unsure)
- **Low:** Nice-to-have, someday refactor, or exploratory idea

## Cycles & Custom Views

- **Cycles:** 2-week cycles. The current cycle is **only** for intentional commitments, not a reminder bucket.
- **`Focus` view:** Issues intentionally committed to in the current 2-week cycle.
- **`Active By Project` view:** Active near-term work across projects, grouped by project.

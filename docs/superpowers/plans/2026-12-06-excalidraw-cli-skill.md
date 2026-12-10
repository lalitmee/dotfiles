# Excalidraw CLI Shared Skill Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Install `@excalidraw/cli` globally and expose its account-free local commands (`render`, `mermaid`, `diagram`, `check`) as a shared `excalidraw-cli` skill across Antigravity, OpenCode, Codex, and Pi.

**Architecture:** Install `@excalidraw/cli` via `npm install -g @excalidraw/cli` so `excalidraw` is on `PATH`. Author one canonical `SKILL.md` in `agents/.agents/skills/excalidraw-cli/SKILL.md`, add directory symlinks for Codex (`agents/.codex/skills/excalidraw-cli`) and Antigravity (`gemini-cli/.gemini/config/skills/excalidraw-cli`), and restow `agents` and `gemini-cli` with `--no-folding` so `~/.agents/skills`, `~/.codex/skills`, and `~/.gemini/config/skills` all resolve the skill (Pi and OpenCode read `~/.agents/skills`). Existing `https://mcp.excalidraw.com/mcp` entries in all four agents remain untouched.

**Tech Stack:** Node.js (`v26.14.0`), `@excalidraw/cli` (`npm`), GNU Stow (`--no-folding`), Markdown (`SKILL.md`).

**Spec:** Approved short design in this conversation (Approach 1).

## Global Constraints

- Do not configure `excalidraw mcp` (requires Excalidraw+ login) or modify existing `https://mcp.excalidraw.com/mcp` MCP entries in Antigravity, OpenCode, Codex, or Pi.
- Do not modify `skills/excalidraw-diagrams/` (maintained separately with a team mirror).
- Never run `./install.sh` or commit/push without explicit user approval.

## Review Focus

- `excalidraw` not found on `PATH` in non-login shells: verify `which excalidraw` and `excalidraw --help` after global install.
- Broken or nested symlinks in `~/.agents/skills/`, `~/.codex/skills/`, or `~/.gemini/config/skills/`: verify `readlink -f` resolves to `agents/.agents/skills/excalidraw-cli/SKILL.md` for all three targets.
- Skill frontmatter validity: `SKILL.md` must start with YAML `name: excalidraw-cli` and `description:` so all four harnesses parse it.
- Rendering smoke test: verify `excalidraw mermaid` / `excalidraw check` work locally without an Excalidraw+ account (using a scratch temp file, cleaned up afterward).

---

### Task 1: Install `@excalidraw/cli` globally and verify account-free commands

**Files:**

- None (global npm package installation)

- [ ] **Step 1: Install `@excalidraw/cli` globally**

Run: `npm install -g @excalidraw/cli`
Expected: Exit 0, `@excalidraw/cli` installed under the active Node prefix.

- [ ] **Step 2: Verify `excalidraw` binary and help output**

Run: `which excalidraw && excalidraw --help`
Expected: Prints `/home/lalitmee/.local/share/mise/installs/node/latest/bin/excalidraw` (or active mise node bin) and lists `render`, `mermaid`, `diagram`, `check`.

- [ ] **Step 3: Smoke-test account-free Mermaid conversion and layout check in `/tmp`**

Run:

```bash
printf 'flowchart LR\n  A[Start] --> B[Done]\n' > /tmp/test-excalidraw-cli.mmd && \
excalidraw mermaid /tmp/test-excalidraw-cli.mmd --out /tmp/test-excalidraw-cli.excalidraw && \
excalidraw check /tmp/test-excalidraw-cli.excalidraw && \
rm -f /tmp/test-excalidraw-cli.mmd /tmp/test-excalidraw-cli.excalidraw
```

Expected: Exit 0, `.excalidraw` file generated and checked without requiring `excalidraw login`.

---

### Task 2: Author shared `excalidraw-cli` skill

**Files:**

- Create: `agents/.agents/skills/excalidraw-cli/SKILL.md`

- [ ] **Step 1: Create `agents/.agents/skills/excalidraw-cli/SKILL.md`**

Include:

- YAML frontmatter with `name: excalidraw-cli` and concise `description` covering local `.excalidraw` rendering, Mermaid/JSON conversion, and layout checking.
- Clear boundary note: `excalidraw mcp` and `excalidraw scenes` require an Excalidraw+ account; for live interactive Excalidraw MCP tools without Excalidraw+, use the configured `excalidraw` MCP server (`https://mcp.excalidraw.com/mcp`) instead.
- Concrete command reference for the free local commands:
  - `excalidraw render <input.excalidraw|input.json> --out <out.png|out.svg>` (and `--all-frames --out <dir/>` for slide frames)
  - `excalidraw mermaid <input.mmd> --out <out.excalidraw|out.png|out.svg>`
  - `excalidraw diagram <input.json> --out <out.excalidraw|out.png|out.svg>`
  - `excalidraw check <input.excalidraw>`

- [ ] **Step 2: Verify frontmatter and markdown structure**

Run: `head -n 10 agents/.agents/skills/excalidraw-cli/SKILL.md`
Expected: Valid YAML frontmatter with `name: excalidraw-cli` and `description:`.

---

### Task 3: Wire skill aliases and stow across Antigravity, OpenCode, Codex, and Pi

**Files:**

- Create symlink: `agents/.codex/skills/excalidraw-cli` -> `../../.agents/skills/excalidraw-cli`
- Create symlink: `gemini-cli/.gemini/config/skills/excalidraw-cli` -> `../../../../agents/.agents/skills/excalidraw-cli`

- [ ] **Step 1: Create Codex and Antigravity skill directory aliases**

Run:

```bash
ln -s ../../.agents/skills/excalidraw-cli agents/.codex/skills/excalidraw-cli
ln -s ../../../../agents/.agents/skills/excalidraw-cli gemini-cli/.gemini/config/skills/excalidraw-cli
```

Expected: Both symlinks created cleanly.

- [ ] **Step 2: Restow `agents` and `gemini-cli` with `--no-folding`**

Run:

```bash
stow --no-folding -R agents
stow --no-folding -R gemini-cli
```

Expected: Exit 0 with no stow conflicts.

- [ ] **Step 3: Verify skill resolution for all four agents**

Run:

```bash
readlink -f ~/.agents/skills/excalidraw-cli/SKILL.md && \
readlink -f ~/.codex/skills/excalidraw-cli/SKILL.md && \
readlink -f ~/.gemini/config/skills/excalidraw-cli/SKILL.md && \
jq -r '.skills[]' ~/.pi/agent/settings.json
```

Expected: All three `readlink -f` commands print `/home/lalitmee/dotfiles/agents/.agents/skills/excalidraw-cli/SKILL.md`, and Pi's `settings.json` includes `~/.agents/skills`.

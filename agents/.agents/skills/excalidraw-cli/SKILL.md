---
name: excalidraw-cli
description: Use the local `excalidraw` CLI (`@excalidraw/cli`) to render `.excalidraw` or element-skeleton JSON files to PNG/SVG, convert Mermaid or JSON diagram specs into Excalidraw scenes, and check layout issues without an Excalidraw+ account.
---

# Excalidraw CLI (Account-Free Local Workflow)

Use the `excalidraw` CLI (`@excalidraw/cli`) for local diagram generation, rendering, and layout validation. No Excalidraw+ account is required for these commands.

> **Important:** `excalidraw mcp` and `excalidraw scenes` require an Excalidraw+ account (`excalidraw login` or `EXCALIDRAW_API_KEY`). For live interactive Excalidraw MCP tools without Excalidraw+, use the configured `excalidraw` MCP server (`https://mcp.excalidraw.com/mcp`) instead.

## Commands (Free, No Account)

### Render `.excalidraw` or element-skeleton `.json` to PNG or SVG

```bash
excalidraw render drawing.excalidraw --out drawing.png
excalidraw render drawing.excalidraw --out drawing.svg
excalidraw render deck.excalidraw --all-frames --out slides/
```

### Convert Mermaid to `.excalidraw`, PNG, or SVG

Supports flowcharts, sequence, class, ER, state, mind maps, Gantt, quadrant charts, and timelines:

```bash
excalidraw mermaid flow.mmd --out flow.excalidraw
excalidraw mermaid flow.mmd --out flow.png
excalidraw mermaid flow.mmd --out flow.svg
```

### Lay out a JSON diagram spec (nodes, groups, edges)

```bash
excalidraw diagram architecture.json --out map.excalidraw
excalidraw diagram architecture.json --out map.png
```

### Check layout issues

Detects text overflow, crossed arrows, and other layout problems:

```bash
excalidraw check flow.excalidraw
```

## Tips

- Run `excalidraw <command> --help` for full flags (e.g. dark mode, transparent background, scale).
- Commands print JSON to stdout and errors to stderr (exiting with status `1` on failure).
- Use `--out -` with `render`, `mermaid`, or `diagram` to write only the image or scene to stdout.

---
name: research
description: >
  Research current official documentation for a library, framework, API, CLI,
  or service, or run multi-source research on best practices, trends, patterns,
  and community experience. Use when the user asks to research, look into,
  compare options, or verify current docs or state of the art. Do NOT use for
  local codebase exploration, general coding or debugging without external
  lookup, or stable conceptual questions that do not need current web sources.
---

# Research Skill

## Choose the Research Path

Select the path that matches the request:

- **Focused Lookup:** The user asks how a specific library, framework, API, CLI,
  or service works, needs current syntax or configuration, or names official
  docs sites. Search the relevant official docs directly, scoped to the named
  product, version, feature, and question. If the user names specific sites,
  search those first and stay within them unless asked for broader sources.
  Return a concise answer with links to the exact supporting pages. If the docs
  do not answer the question, state the gap explicitly and consult official
  source code or secondary sources only if needed to resolve it.
- **Broader Research:** The user asks to compare options, find best practices,
  explore trends or patterns, or gather community experience. Run the
  multi-source workflow below.

Do not run the Broader Research workflow for a single-answer docs question. Do
not rely on memory or generic web results when the answer depends on current
product behavior.

## Broader Research Workflow

### Phase 1: Gather & Explore

Search relevant sources **in parallel** using available search and fetch tools.
Skip clearly irrelevant sources (for example, skip `github` for non-software
topics) unless the user overrides them with `--sources`.

- **Web (`web`):** Search for best practices, guides, patterns, and trends from
  the current and previous year. Extract consensus recommendations, common
  approaches, and current state of the art.
- **GitHub (`github`):** Search for top active repositories, awesome-lists,
  style guides, and `<topic> vs <alternative>` comparisons. Inspect the top 2–3
  relevant READMEs for code patterns and community conventions.
- **Community (`community`):** Search Reddit, Hacker News
  (`site:news.ycombinator.com`), and experience/review threads for real-world
  pitfalls, migration stories, and debated trade-offs.
- **Official Docs (`docs`):** Fetch official documentation pages for the top
  tools or libraries found. Extract version requirements, configuration details,
  migration guides, and deprecation notes.

**Optional Parameters:**

- `--sources <list>`: Restrict sources (e.g., `--sources web,docs`). Default is
  adaptive across `web,github,community,docs`.
- `--output-dir <path>` or explicit save request: Write the report to disk.

### Phase 2: Cross-Reference & Synthesize

1. **Compare across sources:** Highlight where sources agree and where they
   diverge.
2. **Tag information quality:**
   - `[official]` — from official documentation
   - `[community consensus]` — widely agreed upon across multiple sources
   - `[debated]` — conflicting opinions or approaches
   - `[version specific]` — tied to a specific version or release
   - `[opinion]` — individual or minority perspective
3. **Prioritize recency:** Prefer findings from the last 2 years and flag
   popular-but-dated advice.
4. **Call out risks:** Note deprecation warnings, breaking changes, or security
   concerns explicitly.
5. **Handle gaps honestly:** Never fabricate URLs, benchmarks, or claims. If a
   source is unreachable, paywalled, or sparse, note the limitation briefly.

### Phase 3: Output

- **Default (Chat-First):** Print the full structured report directly in chat.
  Omit sections for sources that were not used rather than leaving empty
  headings.
- **Save to Disk (Opt-In):** Only when the user explicitly asks to save the
  report or specifies `--output-dir`, write `./research-<topic-slug>.md` (or
  `<output-dir>/research-<topic-slug>.md`) and print a compact ~10-line summary
  in chat with the saved file path.

**Report Structure:**

```markdown
# Research: <Topic>

Generated: <YYYY-MM-DD>

## Executive Summary

3–5 sentence overview synthesizing the most important findings.

## Best Practices

- <Finding and context quality tag with>

## Trends & Patterns

- <Trend evidence with>

## Real-World Examples

- <Example GitHub article community from or repo, thread,>

## Official Documentation

- <Docs / URL page title> — <key takeaway>

## Community Discussion

- <Notable Reddit/HN thread> — <key sentiment or debate>

## Recommendations

- <Actionable and guidance synthesis>

## Sources

- <URL 1>
- <URL 2>
```

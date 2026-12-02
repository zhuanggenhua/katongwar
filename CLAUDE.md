# CLAUDE.md

Claude Code entrypoint. The `@import` lines below force-load the project core documents. The authoritative source is `.spec/`; this file only loads those documents and defines no rules of its own.

Central doc:

@.spec/AGENTS.md

Knowledge navigation:

@.spec/knowledge/README.md

System rules:

@.spec/rules/system.md

Claude-specific:

- Sub-agents and skills are exposed via adapter pointers: `.claude/agents -> ../.spec/agents`, `.claude/skills -> ../.spec/skills`.
- Do not maintain Claude-only rules here. When behavior changes, edit `.spec/`.

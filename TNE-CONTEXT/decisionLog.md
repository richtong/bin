# Decision Log

<!-- cai45 @ 2026-04-06 05:26 UTC -->

- _(feature | 2026-04-01)_ **Documented Law XI-B for safe configuration file handling**
  Added coding principle prohibiting config file overwrites with required idempotent patterns
- _(discovery | 2026-04-01)_ **Efficiency review identifies redundant jq invocations and validates atomic write pattern**
  Agent found config_add_json uses 3 jq calls collapsible to 1 and install-tinyclaw.sh redundantly writes workspace.path on first run
- _(discovery | 2026-04-01)_ **Code reuse analysis reveals inconsistent JSON config update patterns**
  Agent review identified three different atomic write patterns and mixed jq merge/property-set usage across install scripts
- _(discovery | 2026-04-01)_ **Comprehensive JSON Manipulation Audit via Agent Analysis**
  Agent analyzed all bin scripts, identified 6 with JSON operations; 3 strong candidates for library refactoring.
- _(discovery | 2026-04-01)_ **Deprecated LazyVim AI Extras Identified**
  ai.codeium, supermaven-nvim, and avante.nvim extras are broken or unmaintained; use Sidekick, claudecode, or CopilotChat instead.
- _(discovery | 2026-04-01)_ **AI Coding Plugins for LazyVim Research**
  Identified top AI coding plugins: CodeCompanion, Sidekick, Avante.nvim, Claude Code, and Blink.cmp with Codeium.
- _(discovery | 2026-03-04)_ **Version drift detected across pre-commit configurations**
  App directory uses older hook versions than root: markdownlint-cli2 v0.15.0 vs v0.17.2, gitlint v0.18.0 vs v0.19.1
- _(discovery | 2026-03-04)_ **Identified rbubley/mirrors-prettier as active pre-commit hook for prettier v3.8.1**
  Original pre-commit/mirrors-prettier is archived; rbubley fork tracks stable releases with latest v3.8.1
- _(decision | 2026-02-27)_ **Requirement to add untracked file handling to git-submodule-commit-push script**
  User wants git-submodule-commit-push.sh modified to automatically stage and commit untracked files in submodules
- _(discovery | 2026-02-27)_ **Git submodule workflow requirement identified**
  User needs git submodule commit and push to handle untracked files automatically
- _(discovery | 2026-02-27)_ **OrbStack Installation Section Located in Docker Alternatives Script**
  Script installs OrbStack via Homebrew cask with automatic Docker CLI compatibility on macOS

<!-- delta merge @ 2026-04-15 06:34 UTC -->

- _(decision | 2026-04-15)_ **Standardized r-\* constitutions on ETHOS+SKILL split pattern as canonical architecture**
  Analyzed three structural patterns and decided SKILL.md as metadata engine plus ETHOS.md as law content optimally separates concerns

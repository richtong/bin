# System Patterns

## Install Script Architecture

`bin/` contains shell scripts for setting up TNE developer environments idempotently.

- **Config helpers** (`lib-config.sh`): `config_upsert_json` and `config_edit_json` — all install scripts use these for JSON config merges rather than heredoc overwrites. Existing user keys always win.
- **install-claude.sh**: upserts CCR providers/transformers by name/path; merges router defaults via `config_edit_json`
- **install-karabiner-elements.sh**: upserts keyboard profiles by name into `.profiles[]`
- **install-vscode.sh**: merges settings with `jq '$defaults * .'` — user keys win
- **install-git-tools.sh**: sets `RUNNER_LABEL` org variable via `gh variable set --org tne-ai`; graceful fallback with log_warning if user lacks org admin

## GitHub Actions: Blacksmith Runner Pattern

Workflow `runs-on` conditional for public/private repo awareness:

```yaml
runs-on: ${{ github.event.repository.visibility == 'public' && 'ubuntu-latest' || vars.RUNNER_LABEL || 'ubuntu-latest' }}
```

- Public repos → free `ubuntu-latest` (no minutes consumed)
- Private repos → `vars.RUNNER_LABEL` (Blacksmith 4vCPU, 2x faster, 3000 min/month free)
- Fallback → `ubuntu-latest` if `RUNNER_LABEL` not set

`RUNNER_LABEL` is an **org-level** GitHub Actions variable, set by `install-git-tools.sh` or manually via `make runner-label`.

See `~/ws/git/src/sys/tne-plugins/README.md` for CAI Workflow Gate, Milieu, and r-\* ETHOS+SKILL split architecture.

## CCR Provider Update Pattern

`install-claude.sh` upserts CCR providers into `~/.claude-code-router/config.json` via `config_upsert_json` keyed on `.name`. Transformer patterns by provider type:

| Provider         | Transformer  | Notes                        |
| ---------------- | ------------ | ---------------------------- |
| Kimi (Moonshot)  | `cleancache` | Strips cache-control headers |
| GLM (z.ai)       | `Anthropic`  | Maps to Anthropic API format |
| Qwen (DashScope) | `dashscope`  | Alibaba Cloud format         |
| MiniMax          | none         | Standard OpenAI-compatible   |
| OpenRouter       | `openrouter` | Adds `HTTP-Referer` header   |

Router slot assignments: `think`/`longContext` → highest-quality (kimi-k2.5), `default`/`webSearch` → best coding (glm-5.1), `background` → cheapest acceptable (glm-4.7-flash).

## Pre-commit Hygiene: Auto-managed Files

Auto-managed local state files (session caches, navigator state) must be in `.gitignore` before first commit. If tracked, pre-commit stashes them before hooks run — with enough accumulated stashes, the stash pop corrupts working tree state and breaks tests. Pattern: add to `.gitignore` + `git rm --cached` immediately.

<!-- migrated from native memory @ 2026-04-18 18:09 UTC — Plugin cache sync method -->

Do NOT use `rsync -a --delete` to sync the tne plugin cache. The `--delete` flag removes files from the cache that may not be in source, which can be destructive.

**Why:** User explicitly rejected rsync --delete when asked to reload the plugin.

**How to apply:** When asked to reload or sync the tne plugin, use the `cai sync tne plugin` command or equivalent safe sync method. Never use `rsync --delete` on the plugin cache.

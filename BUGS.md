# Known Bugs and Upstream Issues

Tracks active workarounds in this repo with links to upstream fixes.
Remove the workaround entry when the upstream issue is closed.

---

## [OPEN] Claude Code Action — Bun tsconfig fd-4 crash

**Workaround**: `continue-on-error: true` on both Claude Action steps
**Files**: `.github/workflows/claude-review.yml`, `.github/workflows/claude-security.yml`
**Introduced**: bin PR #196 (2026-07-17)

**Symptom**: The `review` and `security` GitHub Actions checks fail with:

```text
Internal error: directory mismatch for directory
"/home/runner/work/_actions/anthropics/claude-code-action/<ref>/tsconfig.json", fd 4.
You don't need to do anything, but this indicates a bug.
```

All action versions and both ubuntu-22.04/24.04 runners are affected since ~2026-04-09.
The crash is in the Bun JS runtime's file descriptor handling for tsconfig resolution —
unrelated to our code.

**Upstream**: <https://github.com/anthropics/claude-code-action/issues/1205>
**Also**: #1266, #1295
**liveInput**: `~/ws/data/live/claude-code-action-bun-fix.manifest.yaml`

**When fixed**: remove `continue-on-error: true` from both workflow files and delete this entry.

# courier

A delegation kit for Claude Code: three bash scripts that hand research, design and spec work to Antigravity (`agy`)
and Ollama cloud models. Shell scripts and config only. No frameworks, no daemons, no build step. Setup is in
README.md.

## Layout

- `bin/ask-agy`, `bin/ask-ollama`, `bin/delegate`: the scripts. `~/bin` holds symlinks to them, so edit them here.
- `.claude/settings.json`: allows the three commands in Claude Code.
- `CLAUDE.md`: the delegation policy Claude Code follows.
- `docs/research/`, `docs/specs/`, `docs/reviews/`: where worker output goes.

## Rules

1. Each script is bash with `set -euo pipefail`, about 30 lines or fewer, and depends only on `agy`, `ollama` and
   standard tools. macOS ships BSD grep and mktemp, so don't use GNU-only flags.
2. A script prints only the outfile path on stdout. Everything else goes to stderr, and a failure exits non-zero.
3. The answer is written to a temporary file beside the outfile and moved into place only on success, so a failed run
   never leaves a partial outfile.
4. `ask-agy` runs `--mode plan --print-timeout 600s`. `--dangerously-skip-permissions` is added only when
   `AGY_UNSAFE=1`.
5. The scripts set `DELEGATE_WORKER=1` for the worker and refuse to run when it is already set. The Ollama worker is a
   Claude Code process that reads `CLAUDE.md`, and this stops it delegating again.

## Verify

Run `shellcheck bin/*`, then the smoke tests in README.md. They call the real CLIs and use your quota.

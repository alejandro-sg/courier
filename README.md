# courier

A delegation kit for Claude Code. Claude builds; research, design and spec work goes to Antigravity (`agy`) or an
Ollama cloud model, and comes back as a file.

| Command | What it does |
|---|---|
| `ask-agy <outfile> ["prompt"]` | Runs one Antigravity prompt in plan mode with a 600s limit. |
| `ask-ollama <model\|-> <outfile> ["prompt"]` | Runs one prompt through Claude Code on an Ollama model. `-` means `$OLLAMA_DEFAULT_MODEL`. |
| `delegate <outfile> ["prompt"]` | Tries `ask-agy`. If it fails or returns a short rate-limit message, retries once with `ask-ollama -`. |

Each command creates the outfile's directory, writes the answer there and prints only the outfile path. With no prompt
argument it reads the prompt from stdin. On failure it exits non-zero, explains on stderr and writes nothing: an outfile
that already existed is left as it was.

## Setup

1. Make the scripts executable and link them into `~/bin`:

   ```sh
   chmod +x bin/ask-agy bin/ask-ollama bin/delegate
   mkdir -p ~/bin
   ln -sf "$PWD"/bin/ask-agy "$PWD"/bin/ask-ollama "$PWD"/bin/delegate ~/bin/
   ```

2. Add `~/bin` to your PATH.

   ```sh
   fish_add_path ~/bin                                  # fish
   echo 'export PATH="$HOME/bin:$PATH"' >> ~/.zshrc     # zsh
   ```

3. Sign in to Antigravity once: run `agy login`, then check it with `agy usage`.

4. Sign in to Ollama (`ollama signin`) and set the default model.

   ```sh
   set -Ux OLLAMA_DEFAULT_MODEL deepseek-v4.1-flash                   # fish
   echo 'export OLLAMA_DEFAULT_MODEL=deepseek-v4.1-flash' >> ~/.zshrc # zsh
   ```

   A model name with no tag gets `:cloud` appended. To use a local model, give its full tag, for example `qwen3:8b`.

## Use

```sh
ask-agy docs/research/auth.md "Compare session cookies and JWTs for src/server/auth.ts. Cite sources."
ask-ollama - docs/specs/auth.md "Read docs/research/auth.md and write a spec: goals, non-goals, file paths, interfaces, acceptance criteria, test cases."
delegate docs/research/cache.md < prompt.txt
```

Workers share no context with your Claude session, so name every file path in the prompt. The policy Claude follows is
in `CLAUDE.md`.

## Safety

- `ask-agy` runs in plan mode and never passes `--dangerously-skip-permissions` unless you set `AGY_UNSAFE=1`. That flag
  approves every tool call without asking. Set it only inside a sandbox or a throwaway worktree.
- The scripts set `DELEGATE_WORKER=1` for the worker and refuse to run when it is already set, so a worker can't
  delegate again.
- Google doesn't support unattended Antigravity use on consumer plans, so keep `ask-agy` to runs you start yourself.

## Check

```sh
shellcheck bin/*
ask-agy /tmp/t1.md "In one sentence, what is a git rebase?"
ask-ollama - /tmp/t2.md "In one sentence, what is a git rebase?"
```

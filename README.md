# courier

Claude builds. Other models do the research, write the spec and critique it. One command, and it comes back as a file.

```sh
courier plan "Add rate limiting to the public API"
```

| Step | First choice | If it fails |
|---|---|---|
| Web research | Ollama, DeepSeek | Antigravity, Gemini (searches only, opens no pages) |
| Repo survey, at the same time | Antigravity, Gemini | Ollama, DeepSeek |
| Write the spec | Antigravity, Gemini | Ollama, DeepSeek |
| Critique the spec | Ollama, GLM | Ollama, DeepSeek, unless it wrote the spec |
| Check, build, test | Claude | |

| Command | Result |
|---|---|
| `courier plan "<goal>"` | `docs/specs/<name>.md`, with the critique, and notes in `docs/research/`. About four minutes. |
| `courier research "<question>"` | `docs/research/<name>.md`, from two web researchers. Works outside a repo. |
| `courier ask "<question>"` | `docs/research/<name>.md`, answered from the current repo. |

Pass `-` to read the text from stdin. Only the finished file's path goes to stdout. On failure it exits non-zero.

## Setup

Needs macOS, Claude Code, `jq`, [Antigravity](https://antigravity.google) (`agy login`) and [Ollama](https://ollama.com)
(`ollama signin`). From this folder:

```sh
mkdir -p ~/.local/bin ~/.claude/skills
ln -s "$PWD/bin/courier" ~/.local/bin/courier      # ~/.local/bin must be on your PATH
ln -s "$PWD/skill" ~/.claude/skills/courier        # Claude runs it when you say "plan X" or "research Y"
```

For the Rex terminal, add this line to `~/.config/rex/init.lua` with the full path to this folder. It adds
"Courier: Plan" to the command palette. It opens a tab in the current folder where you type the goal and watch the workers.
Claude opens there with the spec when it is ready:

```lua
dofile("/path/to/courier/rex/courier.lua")
```

To uninstall, delete the two links and the Rex line.

## What leaves your machine

Your goal text and the files a worker reads go to Google and Ollama. Consumer Antigravity may use them for training
unless you opt out in its settings. To keep a repo away from Google, run this in it (and in each submodule), and Ollama
does every step:

```sh
git config courier.google false
```

- **Workers read a filtered copy**, never your folder. It leaves out untracked files that git ignores, env files, keys, common
  credential files, agent config and anything that resolves outside the repo. It goes by file name, so a secret inside an
  ordinary file, or under an unusual name, is not caught.
- **No worker has both your code and a tool that opens web pages**, so a hostile page can't make it send code there.
- **Workers can't write files, run commands or use MCP servers,** and don't get your environment variables.
- **The Antigravity worker's limits are its own permission rules,** not an OS sandbox. Reads outside the copy are
  refused. It can still run Google searches while reading the copy, and it keeps its own conversation history.
- **Think before allowing `Bash(courier:*)` without a prompt.** Goal text reaches a worker that can open any URL, so a
  hostile page that steers Claude could use it to send data out.
- **Output is an untrusted draft.** Every file says so, and the skill tells Claude to check it before building.

## Settings

`COURIER_TIMEOUT` is seconds per attempt (300). `COURIER_GEMINI`, `COURIER_DEEPSEEK` and `COURIER_GLM` change the models.

Each run that starts adds a line to `~/.cache/courier/log.tsv`: time, command, folder, exit code, run name, seconds, and
how each step went. Claude adds what became of the result to `outcomes.tsv` beside it. Neither is sent to a worker. Every
ten runs or so, open Claude in this folder and say "review courier".

## Check

```sh
shellcheck bin/* test/run.sh && test/run.sh
```

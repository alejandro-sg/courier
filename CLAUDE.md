@AGENTS.md

## Delegation policy

Claude is the builder. Its tokens are kept for complex implementation, debugging and review. Research, design and spec
work goes to a worker, which writes a file that Claude then reads.

- `ask-agy <outfile> "<prompt>"`: deep research, codebase surveys, API and library comparisons, large-file summaries.
- `ask-ollama - <outfile> "<prompt>"`: design drafts, specs, test plans, boilerplate.
- `delegate <outfile> "<prompt>"`: tries `ask-agy`, falls back to `ask-ollama` once.

Workflow:

1. Research goes to `docs/research/<topic>.md`.
2. The spec goes to `docs/specs/<feature>.md`: goals, non-goals, file paths, interfaces, acceptance criteria, test cases.
3. Read only the spec.
4. Build.
5. Optional review goes to `docs/reviews/<feature>.md`.

Rules:

- Always pass explicit file paths. Workers share no context with this conversation.
- Each call is one-shot, so every prompt must be self-contained.
- Never paste worker output into the conversation. Read the file.
- Don't delegate debugging, exact-content edits, or decisions made from the spec.
- Skip delegation for tasks under about 5 minutes.
- On failure, retry once, then fall back to the other worker, then do it yourself.
- If `DELEGATE_WORKER=1` is set, you are the worker: answer the prompt directly and don't delegate. The scripts refuse
  to run there.

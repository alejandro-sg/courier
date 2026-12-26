#!/usr/bin/env bash
# shellcheck disable=SC2013,SC2015,SC2016
# Runs courier against stand-in agy and ollama commands. No network, no quota. Usage: test/run.sh
set -uo pipefail
here=$(cd "$(dirname "$0")/.." && pwd); T=$(realpath "$(mktemp -d)"); trap 'rm -rf "$T"' EXIT
export SECRET_TOKEN=leak-me GIT_CONFIG_GLOBAL=/dev/null; unset COURIER_GEMINI COURIER_DEEPSEEK COURIER_GLM COURIER_TIMEOUT

# Stand-in worker: records its call, folder and environment, then acts on a file named after it in $HOME/act.
mkdir "$T/bin"
cat >"$T/bin/fake" <<'FAKE'
#!/bin/bash
who=$(basename "$0"); model=$(printf '%s\n' "$@" | grep -A1 -x -- --model | tail -1)
echo "$who $model" >>"$HOME/calls"; env >>"$HOME/env"; printf '%s\n' "$@" >>"$HOME/args"
(cd . && find . ! -type d) >>"$HOME/files"
act=$(cat "$HOME/act/${model%%:*}" 2>/dev/null)
good='## Goal\n## Files\na.txt:1\n## Acceptance\ntrue\n1. flaw https://example.com'
case $act in
  fail) echo boom >&2; exit 1 ;;
  empty) good= ;;
  error) printf '{"is_error":true,"status":"ERROR","error":"quota\\nused up","response":"%s","result":"%s"}\n' "$good" "$good"; exit 0 ;;
  link) good="$good [a](file://$PWD/a.txt#L1)" ;;
  preamble) good='I will now write it.' ;;
  hang) trap '' TERM; sleep 98765 & echo $! >>"$HOME/pids"; wait; sleep 98765 ;;
esac
if [ "$who" = agy ]; then printf '{"status":"SUCCESS","response":"%s"}\n' "$good"
else printf '{"is_error":false,"result":"%s"}\n' "$good"; fi
FAKE
chmod +x "$T/bin/fake"; ln -s fake "$T/bin/agy"; ln -s fake "$T/bin/ollama"; ln -s "$here/bin/courier" "$T/bin/courier"

G=gemini-4-neon-high D=deepseek-v4.1-flash L=glm-5.4
fail() { echo "    $*"; bad=1; }
has() { grep -Eq -- "$1" "$2" || fail "expected /$1/ in ${2##*/}"; }
hasnt() { ! grep -Eq -- "$1" "$2" || fail "unexpected /$1/ in ${2##*/}"; }
act() { echo "$2" >"$HOME/act/$1"; }
run() { rc=0; courier "$@" >"$HOME/out" 2>"$HOME/err" || rc=$?; out=$(cat "$HOME/out"); }
none() { [ -z "$out" ] && [ -z "$(ls docs/specs 2>/dev/null)" ] || fail "left output behind"; }

t_plan() { run plan 'Add "x" for $5
and a second line'; [ "$rc" = 0 ] && [ "$(wc -l <"$HOME/out")" -eq 1 ] && [ -f "$out" ] || fail "rc=$rc out=$out"
  has 'untrusted draft' "$out"; has "Spec: agy:$G. Critique: ollama:$L" "$out"; has 'Critique, unresolved' "$out"
  has 'Add "x" for \$5' "$HOME/args"; has 'second line' "$HOME/args"; [ "$(wc -l <"$HOME/calls")" -eq 4 ] || fail "calls"
  has "$(printf '\tplan\t%s\t0\t%s\t[0-9]+\t' "$PWD" "$(basename "$out" .md)")" "$log"; has "spec done agy:$G [0-9]+s;" "$log"
  has "critique done ollama:$L:cloud [0-9]+s;" "$log"; hasnt 'working' "$log"; has "^courier: reading $PWD$" "$HOME/err"; }
t_research() { run research q; [ "$rc" = 0 ] || fail "rc=$rc"; has 'Options \(agy' "$out"; has 'Web research \(ollama' "$out"; hasnt . "$HOME/files"
  hasnt read_url "$HOME/args"; has '"read_file\(\*\)"' "$HOME/args"; }
t_research_outside_git() { rm -rf .git; run research q; [ "$rc" = 0 ] || fail "rc=$rc"; }
t_ask_stdin() { rc=0; out=$({ echo 'from stdin'; head -c 40000 /dev/zero | tr '\0' x; } | courier ask - 2>"$HOME/err") || rc=$?; [ "$rc" = 0 ] || fail "rc=$rc"; has 'from stdin' "$HOME/args"; }
t_agy_down() { act $G fail; run plan q; [ "$rc" = 0 ] || fail "rc=$rc"; has "Spec: ollama:$D" "$out"; has "Critique: ollama:$L" "$out"; }
t_critic_falls_back() { act $L fail; run plan q; has "Critique: ollama:$D" "$out"; }
t_critic_never_reviews_itself() { act $G fail; act $L fail; run plan q; [ "$rc" = 0 ] || fail "rc=$rc"; has 'Critique: MISSING' "$out"; }
t_critic_same_model() { act $G fail; COURIER_GLM=$D:cloud run plan q; [ "$rc" = 0 ] || fail "rc=$rc"; has 'Critique: MISSING' "$out"; }
t_half_research() { act $D fail; act $G ''; run plan q; [ "$rc" = 0 ] || fail "rc=$rc"; has 'agy' "$out"; }
t_all_down() { act $G fail; act $D fail; act $L fail; run plan q; [ "$rc" = 1 ] || fail "rc=$rc"; none
  has "$(printf '\t1\t[^\t]+-q\t[0-9]+\t')" "$log"; has "repo error agy:$G [0-9]+s: boom;" "$log"; [ "$(wc -l <"$log")" -eq 1 ] || fail "log lines"; }
t_empty_success() { act $G empty; run plan q; has "Spec: ollama:$D" "$out"; has "spec error agy:$G [0-9]+s: answer empty or missing" "$log"; }
t_preamble_only() { act $G preamble; run plan q; has "Spec: ollama:$D" "$out"; has "spec error agy:$G [0-9]+s: answer empty or missing" "$log"; }
t_error_answer() { act $G error; run plan q; has "Spec: ollama:$D" "$out"; has "spec error agy:$G [0-9]+s: worker reported: quota used up;" "$log"; }
t_no_dead_links() { act $G link; run ask q; has '\[a\]\(a.txt#L1\)' "$out"; hasnt 'file://' "$out"; }
t_timeout() { act $G hang; COURIER_TIMEOUT=1 run ask q; [ "$rc" = 0 ] || fail "rc=$rc"; has 'Answer \(ollama' "$out"; dead; }
t_cancel() { act $G hang; act $D hang; courier plan q >"$HOME/out" 2>"$HOME/err" & local p=$!
  for _ in $(seq 50); do [ "$(cat "$HOME/pids" 2>/dev/null | wc -l)" -ge 2 ] && break; sleep 0.1; done
  kill -TERM $p; rc=0; wait $p || rc=$?; out=$(cat "$HOME/out"); [ "$rc" = 130 ] || fail "rc=$rc"; none; dead
  has "$(printf '\tplan\t%s\t130\t' "$PWD")" "$log"; has "repo error agy:$G [0-9]+s: cancelled;" "$log"; }
t_cancel_while_copying() { printf '#!/bin/bash\necho >>"$HOME/copying"; sleep 1; exec /usr/bin/perl "$@"\n' >"$HOME/bin/perl"; chmod +x "$HOME/bin/perl"
  PATH=$HOME/bin:$PATH courier plan q >"$HOME/out" 2>"$HOME/err" & local p=$!
  for _ in $(seq 50); do [ -e "$HOME/copying" ] && break; sleep 0.1; done
  kill -TERM $p; rc=0; wait $p || rc=$?; out=$(cat "$HOME/out"); [ "$rc" = 130 ] || fail "rc=$rc"; none; has "$(printf '\t130\t')" "$log"; }
dead() { while read -r p; do ! kill -0 "$p" 2>/dev/null || fail "worker child $p still alive"; done <"$HOME/pids"; [ -s "$HOME/pids" ] || fail "nothing hung"; }
t_secrets_stay_out() { mkdir -p sub .claude; echo S >.env; echo S >sub/.ENV.local; echo S >k.pem; echo S >ignored; echo ignored >.gitignore
  echo ok >.env.example; echo ok >new.txt; echo S >.claude/settings.json; ln -s /etc/hosts abs; ln -s ../../x up; ln -s a.txt good; ln -s gone dangling
  for f in x.key x.p8 x.pem.bak prod.env id_rsa id_ecdsa .netrc .npmrc .pgpass .git-credentials .dev.vars x.tfstate credentials.json \
    client_secret_1.json secrets.yml kubeconfig tg.session .mcp.json; do echo S >"$f"; done
  mkdir -p .cache/courier; echo S >.cache/courier/log.tsv; mkdir conf "$HOME/away"; echo S >conf/x; echo S >"$HOME/away/x"; git add -f .env .claude conf; rm -r conf; ln -s "$HOME/away" conf
  echo S >"$HOME/near"; ln -s ../near near; run ask q; [ "$rc" = 0 ] || fail "rc=$rc"
  for f in a.txt .env.example new.txt good; do has "^\./$f$" "$HOME/files"; done
  hasnt '\.env$|\.cache|ENV.local|k.pem|ignored$|\.claude|/abs|/up|/near|conf|x\.|prod|id_|netrc|npmrc|pgpass|git-cred|dev.vars|credentials|secret|session|mcp' "$HOME/files"; hasnt 'leak-me' "$HOME/env"; }
t_no_agent_hooks() { mkdir -p cfg .agent _agent _agents sub/.agents $'.agent\xc5\xbf'; ln -s cfg .agents
  for d in cfg .agent _agent _agents sub/.agents $'.agent\xc5\xbf'; do echo '{}' >"$d/hooks.json"; done
  run ask q; [ "$rc" = 0 ] || fail "rc=$rc"; has '^\./cfg/hooks.json$' "$HOME/files"; hasnt '/[._]agent' "$HOME/files"; has '^\./.courier-files$' "$HOME/files"; }
t_linked_output() { mkdir "$HOME/rules"; ln -s ../rules docs; run plan q; [ "$rc" = 1 ] || fail "rc=$rc"; [ ! -e "$HOME/calls" ] || fail "called a worker"; }
t_unreadable_file() { echo x >locked; chmod 000 locked; run ask q; [ "$rc" = 0 ] || fail "rc=$rc"; has 'a.txt' "$HOME/files"; has 'skipped' "$HOME/err"; }
t_odd_filenames() { echo x >'-C'; echo x >'@a b'; echo x >$'new\nline'; rm a.txt; run ask q; [ "$rc" = 0 ] || fail "rc=$rc"; has '^\./-C$' "$HOME/files"; has '@a b' "$HOME/files"; }
t_google_off() { for v in false flase; do git config courier.google $v; run plan q; [ "$rc" = 0 ] || fail "rc=$rc"; hasnt '^agy' "$HOME/calls"; done; has "Critique: ollama:$L" "$out"; }
t_locked_down() { run plan q; has '^--strict-mcp-config$' "$HOME/args"; has '"command\(\*\)","write_file\(\*\)","mcp\(\*\)"' "$HOME/args"; hasnt 'skip-permissions' "$HOME/args"
  has '^Read,Grep,Glob$' "$HOME/args"; has '^WebSearch,WebFetch$' "$HOME/args"; [ "$(grep -cx -- --tools "$HOME/args")" = 2 ] || fail 'tools flag missing'
  for x in '"read_url\(\*\)"' '"read_file\(/Users\)"' '^accept-edits$' '^--no-server$' '^--setting-sources$' '^--no-session-persistence$'; do has "$x" "$HOME/args"; done; }
t_refuses() { DELEGATE_WORKER=1 run plan q; [ "$rc" = 1 ] || fail "worker"; run plan ' '; [ "$rc" = 1 ] || fail "blank"; run bogus q; [ "$rc" = 1 ] || fail "verb"
  run plan two words; [ "$rc" = 1 ] || fail "words"; rm -rf .git; run plan q; [ "$rc" = 1 ] || fail "no git"; [ ! -e "$HOME/calls" ] || fail "called a worker"; }
t_leaves_no_temp() { run plan q; for d in $(sed -n 's/^PWD=//p' "$HOME/env"); do [ ! -e "$d" ] || fail "left $d"; done; [ -s "$HOME/env" ] || fail "no worker ran"; }

one() { bad=0; log=$T/$1/.cache/courier/log.tsv; export HOME=$T/$1 TMPDIR=$T/$1/tmp PATH=$T/bin:$PATH; mkdir -p "$HOME/repo" "$HOME/act" "$HOME/bin" "$TMPDIR"
  cd "$HOME/repo" && git init -q && echo hi >a.txt && git add a.txt; "$1"; [ "$bad" = 0 ] && echo "ok   $1" || { echo "FAIL $1"; sed 's/^/    | /' "$HOME/err" | tail -5; }; }
tests=${*:-$(declare -F | awk '$3 ~ /^t_/ {print $3}')}
for t in $tests; do one "$t" >"$T/$t.log" 2>&1 & done; wait
cat "$T"/t_*.log; ! grep -q '^FAIL' "$T"/t_*.log

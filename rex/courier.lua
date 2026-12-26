-- Rex palette action "Courier: Plan". Opens a tab with courier's own prompt, in the folder of the current tab. Type a goal,
-- watch the workers, and Claude opens with the spec when it is ready. Load it from ~/.config/rex/init.lua (see README.md).
local TERMINAL = "com.superlogical.terminal"
-- zsh, because its line editor takes a pasted goal with line breaks. A goal given as $1 skips the first prompt.
local RUN = [=[
PATH="$HOME/.local/bin:/opt/homebrew/bin:/usr/local/bin:$PATH"
git rev-parse --git-dir >/dev/null 2>&1 || { print "Courier plans inside a git repository, and this folder is not in one. Press any key to close."; read -sk; exit 1; }
goal=$1
print -P "%BCourier%b\nWhat should we plan? Enter starts it. Ctrl-C stops it.\n"
[[ $goal == *[^[:space:]]* ]] || vared -e -p "%B>%b " goal || exit 0
while :; do
  if [[ $goal == *[^[:space:]]* ]]; then
    trap : INT # Ctrl-C stops the run and comes back to the prompt, where it quits
    print; spec=$(courier plan - <<<"$goal") && break
    trap - INT
    print "\nNo spec this time. Change the goal or press Enter to try again.\n"
  fi
  vared -e -p "%B>%b " goal || exit 0
done
trap - INT
exec claude --permission-mode plan "Use the courier skill on $spec. I planned it from Rex, so don't run courier again: check the draft, resolve its critique, then propose the build. Then record the outcome as the skill says."
]=]

rex.action{
  name = "courier_plan", title = "Courier: Plan", category = "Courier",
  args = { goal = "string?" },
  run = function(ctx, args)
    if ctx.server then error("Courier runs only in local sessions", 0) end
    local process, perr = rex.block.call(TERMINAL, "process", {})
    local cwd = process and process.foreground and process.foreground.cwd
    if not cwd then error("Courier: no folder for this tab " .. (perr or ""), 0) end
    local command = { "/bin/zsh", "-f", "-c", RUN, "courier", args.goal }
    local window, err = rex.session.new_window{
      window_label = "courier", focus = true,
      layout = rex.layout.block{ flavor = TERMINAL .. ".shell",
        options = { command = command, cwd = cwd, exit = { on_completion = true } } },
    }
    if err ~= nil then error(err, 0) end
    return { window_id = window.window_id }
  end,
}

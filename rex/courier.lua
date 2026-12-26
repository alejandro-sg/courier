-- Rex palette action "Courier: Plan". Opens Claude in a new tab, in the folder of the current tab, ready for the goal.
-- The first message is planned with courier in that folder. Load it from ~/.config/rex/init.lua (see README.md).
local TERMINAL = "com.superlogical.terminal"
local RUN = [[
PATH="$HOME/.local/bin:/opt/homebrew/bin:/usr/local/bin:$PATH"
exec claude --append-system-prompt "The user opened this session from Rex's 'Courier: Plan' action. Treat their first message as a goal to plan: use the courier skill and run 'courier plan' in the current folder, which the user chose by opening it here. Don't question the folder or switch to another, even where the skill says to. When the spec is back, check it, resolve its critique and propose the build. Build only after the user agrees. Then record the outcome with rex as who started it." "$@"
]]

rex.action{
  name = "courier_plan", title = "Courier: Plan", category = "Courier",
  args = { goal = "string?" },
  run = function(ctx, args)
    if ctx.server then error("Courier runs only in local sessions", 0) end
    local process, perr = rex.block.call(TERMINAL, "process", {})
    local cwd = process and process.foreground and process.foreground.cwd
    if not cwd then error("Courier: no folder for this tab " .. (perr or ""), 0) end
    local command = { "/bin/bash", "-c", RUN, "courier" }
    if args.goal and args.goal:find("%S") then command[5] = "--"; command[6] = args.goal end
    local window, err = rex.session.new_window{
      window_label = "courier", focus = true,
      layout = rex.layout.block{ flavor = TERMINAL .. ".shell",
        options = { command = command, cwd = cwd, exit = { on_completion = false } } },
    }
    if err ~= nil then error(err, 0) end
    return { window_id = window.window_id }
  end,
}

-- Rex palette action "Courier: Plan". Asks for a goal, plans it in a background tab for the current folder, then waits
-- for Enter to open Claude on the spec. Load it from ~/.config/rex/init.lua (see README.md).
local TERMINAL = "com.superlogical.terminal"
local RUN = [[
PATH="$HOME/.local/bin:/opt/homebrew/bin:/usr/local/bin:$PATH"
spec=$(courier plan "$1") || exit
printf '\nSpec ready: %s\nPress Enter to open Claude, or close this tab. ' "$spec"
read -r _ && exec claude --permission-mode plan "Use the courier skill on $spec. I planned it from Rex, so don't run courier again: check the draft, resolve its critique, then propose the build. Then record the outcome as the skill says."
]]

rex.action{
  name = "courier_plan", title = "Courier: Plan", category = "Courier",
  args = { goal = "string?" },
  run = function(ctx, args)
    if ctx.server then error("Courier runs only in local sessions", 0) end
    local process, perr = rex.block.call(TERMINAL, "process", {})
    local cwd = process and process.foreground and process.foreground.cwd
    if not cwd then error("Courier: no folder for this tab " .. (perr or ""), 0) end
    local goal, why = args.goal, nil
    if goal == nil then
      -- Workers see only this folder's repo, so name it before the goal is typed.
      goal, why = rex.ui.input{ title = "What should Courier plan in " .. cwd .. "?", confirm = "Plan it" }
      if goal == nil and why ~= "cancelled" then error("Courier: no answer (" .. tostring(why) .. ")", 0) end
    end
    if goal == nil or not goal:find("%S") then return end
    local window, err = rex.session.new_window{
      window_label = "courier plan", focus = false,
      layout = rex.layout.block{ flavor = TERMINAL .. ".shell",
        options = { command = { "/bin/bash", "-c", RUN, "courier", goal }, cwd = cwd, exit = { on_completion = false } } },
    }
    if err ~= nil then error(err, 0) end
    return { window_id = window.window_id }
  end,
}

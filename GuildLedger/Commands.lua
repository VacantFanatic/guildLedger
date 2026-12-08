-- Slash commands: /gl <name>. Each command registers a name, a help line and
-- a function; the help text builds itself from the list.
local _, GL = ...

local Commands = {}
GL.Commands = Commands

local list = {}
local byName = {}

function Commands.Register(name, help, fn)
	local entry = { name = name, help = help, fn = fn }
	list[#list + 1] = entry
	byName[name] = entry
end

function Commands.Help()
	GL.Print("commands:")
	print("  /gl            toggle the main window")
	for _, c in ipairs(list) do
		print(string.format("  /gl %-12s %s", c.name, c.help))
	end
end

-- Runs "/gl <text>"; empty text toggles the window.
function Commands.Run(msg)
	local cmd = (msg or ""):match("^%s*(.-)%s*$"):lower()
	if cmd == "" then
		GL.Window.Toggle()
		return
	end
	local entry = byName[cmd]
	if entry then
		entry.fn()
	else
		Commands.Help()
	end
end

Commands.Register("button", "show or hide the floating button", function()
	GL.Launcher.ToggleHidden()
end)

Commands.Register("minimap", "show or hide the minimap button", function()
	GL.Launcher.ToggleMinimap()
end)

Commands.Register("welcome", "show how to open the window", function()
	GL.Welcome.Show()
end)

Commands.Register("lock", "lock or unlock dragging the button", function()
	GL.Launcher.SetLocked(not GL.db.launcher.locked)
end)

Commands.Register(
	"reset",
	"reset the button position and window sizes",
	function()
		GL.Launcher.ResetPosition()
		GL.UI.ResetSizes()
		GL.Print("window sizes reset. Reload the UI to apply them.")
	end
)

Commands.Register("activity", "open the online heatmap", function()
	GL.Window.OpenTab("activity")
end)

Commands.Register("prospect", "add your target to the prospect list", function()
	GL.Recruits.AddFromUnit("target")
end)

Commands.Register("settings", "open the settings panel", function()
	GL.SettingsView.Toggle()
end)

Commands.Register("report", "copy a report for a bug report", function()
	GL.Report.Open()
end)

Commands.Register("perf", "time the addon: on, off, or show results", function()
	local Perf = GL.Perf
	if not Perf.Enabled() then
		Perf.Reset()
		Perf.Enable(true)
		GL.Print("performance probe on. Play a while, then type /gl perf.")
		return
	end
	for _, line in ipairs(Perf.Lines()) do
		print("  " .. line)
	end
	Perf.Enable(false)
end)

Commands.Register("crafting", "open the crafting tab", function()
	GL.Window.OpenTab("crafting")
end)

Commands.Register("market", "open the market tab", function()
	GL.Window.OpenTab("market")
end)

Commands.Register("loot", "open the loot tab", function()
	GL.Window.OpenTab("loot")
end)

Commands.Register("bank", "open the bank and gold tab", function()
	GL.Window.OpenTab("bank")
end)

Commands.Register("setup", "run the first-time setup again", function()
	GL.Setup.Open()
end)

Commands.Register("announce", "open the announcement composer", function()
	if GL.Permissions.Can("announce") then
		GL.AnnounceView.Open(nil)
	else
		GL.Print("Announcements are for officers.")
	end
end)

Commands.Register("perms", "turn hiding features by rank on or off", function()
	local on = not GL.Permissions.Enabled()
	GL.Permissions.SetEnabled(on)
	GL.Print(
		on and "Hiding features by rank is on."
			or "Hiding features by rank is off: everything is visible."
	)
	GL.Window.Refresh()
end)

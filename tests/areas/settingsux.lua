-- Settings window: sections explain themselves, toggles say on or off,
-- and resetting asks twice.
local ns, check = ...

local sv = ns.SettingsView
local St = ns.Settings
local db = GuildLedgerDB

St.Reset()
sv.Open()
local titles = {}
for _, s in ipairs(sv.Sections()) do
	titles[#titles + 1] = s.title
	check(s.desc and #s.desc > 10, s.title .. " has a description")
end
check(
	table.concat(titles, ","):find("Windows", 1, true),
	"window options have their own section"
)
check(#titles >= 7, "every group of settings is a section")

local ui = sv.GetUI()
local launcher = db.launcher
launcher.hidden = false
sv.Refresh()
check(
	ui.toggles.shown:GetText():find(": On", 1, true),
	"a toggle that is on says On"
)
launcher.hidden = true
sv.Refresh()
check(
	ui.toggles.shown:GetText():find(": Off", 1, true),
	"a toggle that is off says Off"
)
launcher.hidden = false

St.SetOpacity(0.5)
sv.ResetAppearance()
check(db.settings.opacity == 0.5, "the first click on reset only asks")
check(
	ui.buttons.reset:GetText():find("again", 1, true),
	"the button says to click again"
)
check(ui.buttons.reset.style == "danger", "the pending reset is red")
sv.ResetAppearance()
check(db.settings.opacity == 1, "the second click resets")
check(
	not ui.buttons.reset:GetText():find("again", 1, true),
	"the button returns to its name"
)

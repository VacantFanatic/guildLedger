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
check(ui.toggles.shown:GetText() == "On", "a toggle that is on says On")
launcher.hidden = true
sv.Refresh()
check(ui.toggles.shown:GetText() == "Off", "a toggle that is off says Off")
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

-- one section at a time, reached from a list on the left
check(#ui.nav == #sv.Sections(), "every section has a nav button")
sv.ShowSection(3)
check(sv.CurrentSection() == 3, "a nav button picks the section")
local shownPanes = 0
for i, pane in ipairs(ui.panes) do
	if pane:IsShown() then
		shownPanes = shownPanes + 1
		check(i == 3, "only the chosen section is shown")
	end
end
check(shownPanes == 1, "exactly one section shows")
sv.ShowSection(99)
check(sv.CurrentSection() == #sv.Sections(), "a section number is clamped")
sv.ShowSection(1)

-- every control names itself and says what it does
local seen = {}
for _, c in ipairs(sv.Controls()) do
	seen[c.key] = c
	check(c.label and #c.label > 2, c.key .. " has a label")
	check(c.desc and #c.desc > 15, c.key .. " has a description")
end
check(seen.size and seen.size.kind == "stepper", "group size is a stepper")
check(seen.shown.kind == "toggle", "the floating button is a toggle")
check(seen.shown.label ~= "Shown", "a toggle's label says what it controls")
check(seen.look.kind == "dropdown", "the look is picked from a list")

-- a stepper shows its value, steps both ways and stops at the ends
local Roles = ns.Roles
Roles.SetSize(10)
sv.Refresh()
check(ui.steppers.size.value:GetText() == "10 players", "stepper shows unit")
sv.Step("size", 1)
check(Roles.Settings().size == 20, "stepping up goes to the next choice")
sv.Step("size", -1)
sv.Step("size", -1)
check(Roles.Settings().size == 5, "stepping down goes back")
sv.Step("size", -1)
check(Roles.Settings().size == 5, "a stepper stops at its first choice")
check(ui.steppers.size.atStart, "the first choice disables <")
Roles.SetSize(40)
sv.Step("size", 1)
check(Roles.Settings().size == 40, "a stepper stops at its last choice")
check(ui.steppers.size.atEnd, "the last choice disables >")
check(
	ui.steppers.size.hint:GetText():find("5", 1, true)
		and ui.steppers.size.hint:GetText():find("40", 1, true),
	"a stepper shows its range"
)
check(ui.buttons.size == nil, "there is no cycle button left for size")
ns.Review.ResetRules()
sv.Step("rvMinPct", 1)
check(ns.Review.Rules().minPct == 90, "review steppers change their rule")
sv.Step("lootQuality", -1)
check(ns.Loot.MinQuality() == 2, "record drops steps through qualities")

-- the look has a preview and plain wording instead of /reload
local UI = ns.UI
local slate = UI.LookColors("slate")
check(
	slate.accent[1] == UI.LOOKS.slate.tokens.accent[1],
	"a look's preview colours come from its definition"
)
local before = UI.COLORS.panel[1]
UI.LookColors("contrast")
check(UI.COLORS.panel[1] == before, "reading a look does not apply it")
check(
	UI.LookColors("horde").panel[1] ~= UI.LookColors("slate").panel[1],
	"two looks preview differently"
)
check(seen.lookPreview and seen.lookPreview.kind == "preview", "preview row")
check(ui.preview and ui.preview.swatches[1], "preview has swatches")
sv.PickLook("slate")
check(
	ui.preview.colors.accent[1] == UI.LookColors("slate").accent[1],
	"picking a look repaints the preview"
)
check(
	not sv.message:find("/reload", 1, true),
	"the message does not use /reload jargon"
)
for _, c in ipairs(sv.Controls()) do
	check(not c.desc:find("/reload", 1, true), c.key .. " avoids /reload")
end
local reloaded = 0
local realReload, realCombat = ReloadUI, InCombatLockdown
ReloadUI = function()
	reloaded = reloaded + 1
end
InCombatLockdown = function()
	return true
end
ui.buttons.reloadNow.scripts.OnClick()
check(reloaded == 0, "Reload now is refused in combat")
InCombatLockdown = function()
	return false
end
ui.buttons.reloadNow.scripts.OnClick()
check(reloaded == 1, "Reload now reloads out of combat")
ReloadUI, InCombatLockdown = realReload, realCombat
St.SetLook("horde")

-- the troubleshooting report is a Settings button (it left the header chip)
check(
	ui.buttons.report ~= nil and seen.report.label == "Troubleshooting report",
	"Settings has a Troubleshooting report button"
)
do
	local opened = false
	local real = ns.Report.Open
	ns.Report.Open = function()
		opened = true
	end
	ui.buttons.report.scripts.OnClick(ui.buttons.report)
	ns.Report.Open = real
	check(opened, "the button opens the troubleshooting report")
end

-- Window options, the support report and the first-run setup.
local ns, check = ...

local St = ns.Settings
local db = GuildLedgerDB

-- window opacity and Shift-to-move
St.Reset()
check(db.settings.opacity == 1, "windows start fully opaque")
check(St.SetOpacity(0.5) and db.settings.opacity == 0.5, "opacity is set")
St.SetOpacity(0.05)
check(db.settings.opacity == 0.15, "opacity never goes below 15%")
St.SetOpacity(7)
check(db.settings.opacity == 1, "opacity never goes above 100%")
St.SetOpacity(0.63)
check(db.settings.opacity == 0.65, "opacity steps in 5%")
St.Reset()
check(db.settings.opacity == 1, "Reset appearance restores opacity")
check(St.CanDrag(false) == true, "windows move freely by default")
St.SetShiftToMove(true)
check(St.CanDrag(false) == false, "locked windows need Shift to move")
check(St.CanDrag(true) == true, "Shift moves a locked window")
St.SetShiftToMove(false)
check(St.CanDrag(false) == true, "unlocking restores free dragging")

-- the support report
local R = ns.Report
local guarded = ns.UI.Guard("Report test", function()
	error("boom for the report")
end)
guarded()
guarded()
check(#R.Errors() == 2, "every caught error is kept")
for i = 1, 8 do
	ns.UI.Guard("again", function()
		error("e" .. i)
	end)()
end
check(#R.Errors() == 5, "only the last five errors are kept")
local text = table.concat(R.Lines(), "\n")
check(
	text:find("GuildLedger " .. ns.version, 1, true),
	"report names the version"
)
check(text:find("Interface", 1, true), "report names the game build")
check(text:find("Calendar", 1, true), "report lists the calendar APIs")
check(text:find("Rank", 1, true), "report lists the player's rank")
check(text:find("e8", 1, true), "report lists the recent errors")
local me = UnitName("player") or "Tester"
check(not text:find(me, 1, true), "report holds no character name")
ns.Commands.Run("report")
check(
	_G.GuildLedgerText and _G.GuildLedgerText:IsShown(),
	"/gl report opens the text window"
)
_G.GuildLedgerText:Hide()

-- first-run setup
local S = ns.Setup
db.setup = nil
check(S.NeedsRun(), "setup runs when never seen")
local sug = S.Suggest("officer")
check(
	sug.reminders and sug.auto and sug.hideByRank,
	"officers get reminders, auto attendance and rank hiding"
)
sug = S.Suggest("member")
check(
	sug.reminders and not sug.auto and sug.hideByRank,
	"members get reminders and rank hiding only"
)
St.Reset()
ns.Schedule.SetReminder("h1", false)
ns.Attendance.SetAuto(false)
S.Finish({ reminders = true, auto = true, hideByRank = false })
check(not S.NeedsRun(), "finishing marks setup seen")
check(ns.Schedule.ReminderEnabled("h1"), "finish turns reminders on")
check(ns.Attendance.Settings().auto == true, "finish turns auto attendance on")
check(ns.Permissions.Enabled() == false, "finish applies rank hiding")
db.setup = nil
ns.Attendance.SetAuto(false)
S.Skip()
check(not S.NeedsRun(), "skipping marks setup seen")
check(ns.Attendance.Settings().auto == false, "skip leaves settings alone")
ns.Permissions.SetEnabled(true)
S.Open()
check(_G.GuildLedgerSetup:IsShown(), "setup window opens")
check(S.View.GetState().page == 1, "setup starts on page 1")
S.View.Next()
check(S.View.GetState().page == 2, "Next goes to page 2")
S.View.Back()
check(S.View.GetState().page == 1, "Back returns")
S.View.Next()
local choices = S.View.GetState().choices
choices.reminders = true
S.View.Toggle("reminders")
check(not choices.reminders, "Toggle flips an option")
S.View.Toggle("reminders")
check(choices.reminders, "Toggle flips it back")
_G.GuildLedgerSetup:Hide()
ns.Commands.Run("setup")
check(_G.GuildLedgerSetup:IsShown(), "/gl setup reopens the setup")
_G.GuildLedgerSetup:Hide()

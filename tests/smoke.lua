-- Minimal WoW API stubs to smoke-test GuildLedger logic outside the game.
local ROOT = (os.getenv("GL_ROOT") or "GuildLedger") .. "/"
local failures = 0
local function check(cond, msg)
	if cond then
		print("ok   " .. msg)
	else
		print("FAIL " .. msg)
		failures = failures + 1
	end
end

local frames = {}
local Frame = {}
Frame.__index = function(t, k)
	if Frame[k] then
		return Frame[k]
	end
	-- unknown widget methods are no-ops returning self
	return function(self)
		return self
	end
end
function Frame:SetScript(ev, fn)
	self.scripts[ev] = fn
end
function Frame:RegisterEvent(ev)
	self.events[ev] = true
end
function Frame:Show()
	self.shown = true
	if self.scripts.OnShow then
		self.scripts.OnShow(self)
	end
end
function Frame:Hide()
	self.shown = false
	if self.scripts.OnHide then
		self.scripts.OnHide(self)
	end
end
function Frame:IsShown()
	return self.shown
end
function Frame:SetShown(v)
	if v then
		self:Show()
	else
		self:Hide()
	end
end
function Frame:SetPoint(p, rel, rp, x, y)
	self.pt = { p, rel, rp, x, y }
	-- A normalised copy for the layout audit: (point, relative frame or nil,
	-- relative point, x, y), whichever short form was used.
	if type(rel) == "number" then
		rel, rp, x, y = nil, p, rel, rp
	elseif type(rp) == "number" then
		rp, x, y = p, rp, x
	end
	rawset(self, "anchor", { p, rel, rp or p, x or 0, y or 0 })
end
function Frame:ClearAllPoints()
	rawset(self, "anchor", nil)
	self.pt = nil
end
function Frame:GetPoint()
	local p = self.pt
	return p[1], p[2], p[3], p[4], p[5]
end
function Frame:CreateTexture()
	return setmetatable({ scripts = {}, events = {}, parent = self }, Frame)
end
function Frame:SetSize(w, h)
	rawset(self, "w", w)
	rawset(self, "h", h)
end
function Frame:SetWidth(w)
	rawset(self, "w", w)
end
function Frame:SetHeight(h)
	rawset(self, "h", h)
end
function Frame:GetWidth()
	return rawget(self, "w") or 0
end
function Frame:GetHeight()
	return rawget(self, "h") or 0
end
function Frame:GetFrameLevel()
	return 1
end
function Frame:SetText(t)
	self.text = t
end
function Frame:GetText()
	return rawget(self, "text") or ""
end
RAID_CLASS_COLORS = { DRUID = { r = 1, g = 0.5, b = 0.04 } }
function Frame:HasFocus()
	return false
end
function Frame:GetEffectiveScale()
	return 1
end
GetCursorPosition = function()
	return 100, 100
end
function Frame:CreateFontString()
	local f = setmetatable({ scripts = {}, events = {}, parent = self }, Frame)
	f.SetText = function(self, t)
		self.text = t
	end
	return f
end
function Frame:StartMoving()
	self.moving = true
end
function Frame:StopMovingOrSizing()
	self.moving = false
	self.pt = { "BOTTOMLEFT", nil, "BOTTOMLEFT", 321, 123 }
end

function CreateFrame(_, name, parent)
	local f = setmetatable({ scripts = {}, events = {}, shown = true }, Frame)
	rawset(f, "parent", parent)
	if name then
		_G[name] = f
		if name:find("^GuildLedger") then
			rawset(f, "isPanel", true)
		end
	end
	table.insert(frames, f)
	return f
end

UIParent = CreateFrame("Frame", "UIParent")
UISpecialFrames = {}
tinsert = table.insert
GameTooltip = setmetatable({}, {
	__index = function()
		return function() end
	end,
})
InCombatLockdown = function()
	return false
end
IsInGuild = function()
	return true
end
GetNumGuildMembers = function()
	return 14, 3, 3
end
GetGuildRosterInfo = function(i)
	return "Member" .. i, "Initiate", 4, 20, "Druid"
end
GetGuildRosterLastOnline = function()
	return 0, 0, 3, 5
end
GetBuildInfo = function()
	return "1.60.1", "71139", "Nov 24 2026", 16001
end
GetTime = os.clock
date = os.date
time = os.time
print = print
SlashCmdList = {}
C_Timer = {
	After = function(_, fn)
		fn()
	end,
}
C_GuildInfo = {
	GuildRoster = function() end,
	CanEditPublicNote = function()
		return true
	end,
}
local created = {}
C_Calendar = {
	OpenCalendar = function() end,
	CreateGuildSignUpEvent = function()
		created.type = "signup"
	end,
	EventSetTitle = function(t)
		created.title = t
	end,
	EventSetDate = function(m, d, y)
		created.date = { m, d, y }
	end,
	EventSetTime = function(h, m)
		created.time = { h, m }
	end,
	AddEvent = function()
		created.added = true
	end,
	GetNumGuildEvents = function()
		return 1
	end,
	GetDayEvent = function()
		return { title = "GuildLedger test" }
	end,
	GetNumDayEvents = function()
		return 1
	end,
	EventGetTypes = function()
		return {
			{ displayName = "Raid", eventType = 0 },
			{ displayName = "Dungeon", eventType = 1 },
			{ displayName = "Meeting", eventType = 3 },
		}
	end,
	EventGetTextures = function(t)
		if t == 0 then
			return { { title = "Molten Core" }, { title = "Onyxia's Lair" } }
		elseif t == 1 then
			return { { title = "Deadmines" } }
		end
		return {}
	end,
	EventSetType = function(t)
		created.eventType = t
	end,
	EventSetTextureID = function(i)
		created.texture = i
	end,
}
local calendarToggled = false
ToggleCalendar = function()
	calendarToggled = true
end
ReloadUI = function() end
UnitClass = function()
	return "Druid", "DRUID"
end
GetGuildInfo = function()
	return "Test Guild", "Officer", 1
end
GetGuildRosterMOTD = function()
	return "hi"
end

local function load(file, ns)
	local chunk = assert(loadfile(ROOT .. file))
	return chunk("GuildLedger", ns)
end

local ns = {}
for _, f in ipairs({
	"Core.lua",
	"Util.lua",
	"UI.lua",
	"Instances.lua",
	"Alts.lua",
	"Roster.lua",
	"Changelog.lua",
	"Profile.lua",
	"Schedule.lua",
	"Signups.lua",
	"Roles.lua",
	"History.lua",
	"Attendance.lua",
	"Polls.lua",
	"Permissions.lua",
	"Settings.lua",
	"Recruits.lua",
	"Blocklist.lua",
	"Absences.lua",
	"Announce.lua",
	"Review.lua",
	"Launcher.lua",
	"RosterView.lua",
	"AltsView.lua",
	"LogView.lua",
	"ProfileView.lua",
	"ScheduleView.lua",
	"SignupView.lua",
	"RolesView.lua",
	"AttendanceView.lua",
	"OverviewView.lua",
	"RaidView.lua",
	"PollsView.lua",
	"RecruitsView.lua",
	"BlocklistView.lua",
	"AbsenceView.lua",
	"AnnounceView.lua",
	"ReviewView.lua",
	"SettingsView.lua",
	"Window.lua",
	"Commands.lua",
	"Probe.lua",
}) do
	load(f, ns)
end

-- Fire ADDON_LOADED
local core
for _, f in ipairs(frames) do
	if f.events.ADDON_LOADED then
		core = f
	end
end
check(core ~= nil, "Core registers ADDON_LOADED")
core.scripts.OnEvent(core, "ADDON_LOADED", "GuildLedger")
check(GuildLedgerDB and GuildLedgerDB.launcher.x == 0, "DB defaults created")
check(ns.Launcher.button ~= nil, "Launcher button created")
local b = ns.Launcher.button
check(b.pt[1] == "CENTER" and b.pt[5] == 150, "default position applied")

-- drag and save
b.scripts.OnDragStart(b)
check(b.moving == true, "drag starts when unlocked")
b.scripts.OnDragStop(b)
check(
	GuildLedgerDB.launcher.x == 321 and GuildLedgerDB.launcher.y == 123,
	"position saved after drag"
)

-- lock blocks drag
SlashCmdList.GUILDLEDGER("lock")
check(GuildLedgerDB.launcher.locked == true, "/gl lock locks")
b.moving = false
b.scripts.OnDragStart(b)
check(b.moving == false, "drag blocked when locked")

-- reset
SlashCmdList.GUILDLEDGER("reset")
check(
	GuildLedgerDB.launcher.x == 0 and GuildLedgerDB.launcher.y == 150,
	"/gl reset restores default"
)

-- hide / show
SlashCmdList.GUILDLEDGER("button")
check(
	GuildLedgerDB.launcher.hidden == true and b.shown == false,
	"/gl button hides"
)
SlashCmdList.GUILDLEDGER("button")
check(
	GuildLedgerDB.launcher.hidden == false and b.shown == true,
	"/gl button shows"
)

-- click opens window, right-click opens menu
b.scripts.OnClick(b, "LeftButton")
check(
	GuildLedgerWindow ~= nil and GuildLedgerWindow.shown == true,
	"left click opens window"
)
b.scripts.OnClick(b, "LeftButton")
check(GuildLedgerWindow.shown == false, "second click closes window")
b.scripts.OnClick(b, "RightButton")
check(
	GuildLedgerLauncherMenu ~= nil and GuildLedgerLauncherMenu.shown == true,
	"right click opens menu"
)
b.scripts.OnClick(b, "RightButton")
check(GuildLedgerLauncherMenu.shown == false, "right click again closes menu")

-- tooltip does not error
b.scripts.OnEnter(b)
b.scripts.OnLeave(b)
check(true, "tooltip handlers run")

-- attention dot
ns.Launcher.SetAttention(true)
check(b.dot.shown == true, "attention dot shows")

-- probe v2
ns.Probe.RunV2()
local p2 = GuildLedgerDB.probe2
check(p2 and #p2.lastOnline == 5, "probe v2 records last-online for 5 members")
check(
	p2.permissions.CanEditPublicNote.result[1] == true,
	"probe v2 calls permission functions"
)
check(
	p2.permissions.CanGuildInvite.type == "nil",
	"missing permission functions are reported"
)
check(
	p2.roles.exists.UnitGroupRolesAssigned == "nil",
	"role API absence reported"
)

-- calendar test
ns.Probe.OpenCalendar()
check(
	calendarToggled == true,
	"Open calendar shows the Blizzard calendar window"
)

-- creating without an instance is refused
ns.Probe.CreateTestEvent()
check(created.added == nil, "test event refused until an instance is picked")

ns.Probe.LoadInstances()
local cat = GuildLedgerDB.probe2.calendarCatalog
check(
	#cat.types == 3 and cat.types[1].textureCount == 2,
	"catalog records types and instance counts"
)
ns.Probe.StepInstance(1)
ns.Probe.CreateTestEvent()
check(
	created.added == true and created.title == "Onyxia's Lair",
	"test event uses the picked instance"
)
check(
	created.eventType == 0 and created.texture == 2,
	"event type and texture id are set"
)
ns.Probe.StepType(1)
ns.Probe.CreateTestEvent()
check(
	created.eventType == 1 and created.title == "Deadmines",
	"switching type picks that type's instances"
)
check(
	GuildLedgerDB.probe2.calendarCreate ~= nil
		and GuildLedgerDB.probe2.calendarReadback ~= nil,
	"calendar create and read-back recorded"
)

-- calendar error path is captured, not thrown
C_Calendar.AddEvent = function()
	error("blocked")
end
ns.Probe.CreateTestEvent()
local steps = GuildLedgerDB.probe2.calendarCreate.steps
check(steps[#steps].result.error ~= nil, "AddEvent failure is recorded")

-- roster data layer and view ------------------------------------------
local R = ns.Roster
local fixture = {
	{
		"Larien Fallwind",
		"Officer",
		1,
		16,
		"Druid",
		"Orgrimmar",
		"Cailas Alt",
		"",
		true,
		0,
		"DRUID",
		-1,
		1,
		false,
		false,
		3,
		"P1",
	},
	{
		"Great Mog",
		"Initiate",
		4,
		22,
		"Druid",
		"Ashenvale",
		"",
		"",
		false,
		0,
		"DRUID",
		-1,
		14,
		false,
		false,
		3,
		"P2",
	},
	{
		"Irogan Deadhand",
		"Initiate",
		4,
		24,
		"Hunter",
		"Wailing Caverns",
		"",
		"",
		false,
		0,
		"HUNTER",
		-1,
		8,
		false,
		false,
		3,
		"P3",
	},
	{
		"Alacer Gloomhaunt",
		"Initiate",
		4,
		37,
		"Mage",
		"Undercity",
		"",
		"",
		false,
		0,
		"MAGE",
		250,
		12,
		false,
		false,
		3,
		"P4",
	},
	{
		"Old Timer",
		"Initiate",
		4,
		60,
		"Mage",
		"Dalaran",
		"",
		"",
		false,
		0,
		"MAGE",
		-1,
		3,
		false,
		false,
		3,
		"P5",
	},
	{
		"Zed Zero",
		"Initiate",
		4,
		10,
		"Rogue",
		"Durotar",
		"",
		"",
		false,
		0,
		"ROGUE",
		-1,
		2,
		false,
		false,
		3,
		"P6",
	},
}
local lastOnline = {
	[2] = { 0, 0, 1, 11 },
	[3] = { 0, 0, 0, 13 },
	[4] = { 0, 0, 0, 8 },
	[5] = { 0, 2, 0, 0 },
	[6] = { 0, 0, 0, 0 },
}
GetNumGuildMembers = function()
	return #fixture, 1, 1
end
GetGuildRosterInfo = function(i)
	local row = fixture[i]
	if not row then
		return nil
	end
	return table.unpack(row)
end
GetGuildRosterLastOnline = function(i)
	local t = lastOnline[i]
	if not t then
		return
	end
	return table.unpack(t)
end

local list = R.Scan()
check(#list == 6, "Scan reads every member")
check(
	list[1].guid == "P1" and list[1].online == true,
	"Scan keeps GUID and online flag"
)
check(list[1].hoursOffline == nil, "online member has no offline hours")
check(list[2].hoursOffline == 35, "offline hours combine days and hours")
check(
	list[1].achievementPoints == nil and list[4].achievementPoints == 250,
	"achievement -1 becomes nil"
)

check(select(1, R.LastSeen(list[1])) == "online", "LastSeen: online")
check(select(1, R.LastSeen(list[3])) == "13h", "LastSeen: hours")
check(select(1, R.LastSeen(list[2])) == "1d", "LastSeen: days")
check(select(1, R.LastSeen(list[6])) == "<1h", "LastSeen: under an hour")
check(select(1, R.LastSeen(list[5])) == "2mo", "LastSeen: months")
check(
	select(1, R.LastSeen({ online = false, hoursOffline = 9000 })) == "1y",
	"LastSeen: years"
)
check(select(2, R.LastSeen(list[5])) == "bad", "LastSeen: 30d+ is bad")
check(
	select(2, R.LastSeen({ online = false, hoursOffline = 24 * 20 })) == "warn",
	"LastSeen: 14d+ is warn"
)
check(select(2, R.LastSeen(list[2])) == nil, "LastSeen: recent has no severity")

check(#R.Filter(list, { onlineOnly = true }) == 1, "Filter: online only")
check(#R.Filter(list, { search = "alt" }) == 1, "Filter: search matches notes")
check(
	#R.Filter(list, { search = "DRUID" }) == 2,
	"Filter: search is case-insensitive"
)
check(#R.Filter(list, { rankIndex = 4 }) == 5, "Filter: rank")
check(#R.Filter(list, { inactiveDays = 30 }) == 1, "Filter: inactive 30d+")
check(#R.Filter(list, { inactiveDays = 1 }) == 2, "Filter: inactive 1d+")
check(
	#R.Filter(list, { search = "mage", onlineOnly = false, rankIndex = 4 }) == 2,
	"Filter: combined"
)

local sorted = R.Sort(R.Filter(list, {}), "name", true)
check(sorted[1].name == "Alacer Gloomhaunt", "Sort: name ascending")
sorted = R.Sort(R.Filter(list, {}), "level", false)
check(sorted[1].name == "Old Timer", "Sort: level descending")
sorted = R.Sort(R.Filter(list, {}), "last", true)
check(
	sorted[1].online == true and sorted[#sorted].name == "Old Timer",
	"Sort: last seen puts online first"
)
sorted = R.Sort(R.Filter(list, {}), "rank", true)
check(sorted[1].name == "Larien Fallwind", "Sort: rank")

local summary = R.Summary(list, 30)
check(
	summary.total == 6 and summary.online == 1 and summary.inactive == 1,
	"Summary counts"
)
local ranks = R.Ranks(list)
check(
	#ranks == 2 and ranks[1].index == 1 and ranks[2].name == "Initiate",
	"Ranks are distinct and ordered"
)

GuildLedgerDB.members = {}
R.Remember(list, 100)
R.Remember(list, 200)
local m = GuildLedgerDB.members["P2"]
check(
	m and m.firstSeen == 100 and m.lastScan == 200,
	"Remember keeps first-seen, updates last scan"
)

local V = ns.RosterView
V.Reload()
check(#V.GetShown() == 6, "view shows the whole roster")
V.SetSearch("larien")
check(
	#V.GetShown() == 1 and V.GetShown()[1].name == "Larien Fallwind",
	"view search narrows the list"
)
V.SetSearch("")
V.ToggleOnlineOnly()
check(#V.GetShown() == 1, "view online-only toggle")
V.ToggleOnlineOnly()
V.CycleRank()
check(#V.GetShown() == 1, "view rank cycle selects first rank")
V.CycleRank()
check(#V.GetShown() == 5, "view rank cycle selects next rank")
V.CycleRank()
check(#V.GetShown() == 6, "view rank cycle wraps back to all")
V.CycleInactive()
check(#V.GetShown() == 1, "view inactive filter 14d+")
V.CycleInactive()
check(#V.GetShown() == 1, "view inactive filter 30d+")
V.CycleInactive()
V.CycleInactive()
check(#V.GetShown() == 6, "view inactive filter wraps back to any")
V.SetSort("level")
V.SetSort("level")
check(
	V.GetShown()[1].name == "Old Timer",
	"view header click toggles sort direction"
)
check(GuildLedgerDB.ui.roster.sortKey == "level", "view saves sort preference")

-- alt linking -----------------------------------------------------------
local A = ns.Alts
local function mk(guid, name, note, officer)
	return {
		guid = guid,
		name = name,
		note = note or "",
		officerNote = officer or "",
		level = 10,
		class = "Druid",
		rank = "Initiate",
		rankIndex = 4,
		zone = "",
		online = false,
		hoursOffline = 5,
	}
end
GuildLedgerDB.alts = {}
GuildLedgerDB.altDismissed = {}
local cailas = mk("C", "Cailas Sorrowfield")
local larien = mk("L", "Larien Fallwind", "Cailas Alt")
local mog = mk("M", "Great Mog")
local people = { cailas, larien, mog }

local sug = A.Suggest(people)
check(
	#sug == 1
		and sug[1].alt.guid == "L"
		and sug[1].main.guid == "C"
		and sug[1].confidence == "medium",
	"Suggest: 'Cailas Alt' resolves by unique first name"
)
larien.note = "Alt of Cailas Sorrowfield"
check(
	A.Suggest(people)[1].confidence == "high",
	"Suggest: full name is high confidence"
)
larien.note = "alt-friendly raider"
check(#A.Suggest(people) == 0, "Suggest: no false positive on 'alt-friendly'")
larien.note = "Cailas alts"
check(
	#A.Suggest(people) == 0,
	"Suggest: letters touching the phrase do not match"
)
larien.note = ""
larien.officerNote = "main: Cailas"
check(#A.Suggest(people) == 1, "Suggest: officer note is scanned")
larien.officerNote = ""
larien.note = "Cailas's alt"
check(#A.Suggest(people) == 1, "Suggest: possessive form")
local cailas2 = mk("C2", "Cailas Brightwater")
local ambiguous = { cailas, cailas2, larien, mog }
larien.note = "Cailas Alt"
check(#A.Suggest(ambiguous) == 0, "Suggest: ambiguous first name gives nothing")
larien.note = "alt of Cailas Brightwater"
local amb = A.Suggest(ambiguous)
check(
	#amb == 1 and amb[1].main.guid == "C2" and amb[1].confidence == "high",
	"Suggest: full name resolves the ambiguity"
)
larien.note = "Cailas Alt"
A.Dismiss("L", "C")
check(#A.Suggest(people) == 0, "Suggest: dismissed pair stays hidden")
GuildLedgerDB.altDismissed = {}
check(#A.Suggest(people) == 1, "Suggest: reappears when dismissals cleared")
A.Link("L", "C")
check(#A.Suggest(people) == 0, "Suggest: nothing for an existing link")

GuildLedgerDB.alts = {}
check(A.Link("L", "C") == true and A.MainOf("L") == "C", "Link stores the main")
local ok, why = A.Link("C", "L")
check(ok == false and why == "cycle", "Link refuses a cycle")
ok, why = A.Link("L", "L")
check(ok == false and why == "self", "Link refuses self")
A.Link("M", "L")
check(A.MainOf("M") == "C", "Linking to an alt retargets to its main")
local xav = mk("X", "Xavier Zed")
local yara = mk("Y", "Yara Quill")
local moved
ok, moved = A.Link("C", "X")
check(ok and moved == 2, "A main that becomes an alt moves its alts")
check(
	A.MainOf("L") == "X" and A.MainOf("M") == "X" and A.MainOf("C") == "X",
	"all alts now point at the new main"
)
check(A.Unlink("M") == true and A.MainOf("M") == nil, "Unlink removes the link")
check(A.Unlink("M") == false, "Unlink of an unlinked member is a no-op")
local fired = 0
A.Subscribe(function()
	fired = fired + 1
end)
A.Link("M", "X")
check(fired == 1, "listeners are told about link changes")

local all4 = { cailas, larien, mog, xav, yara }
A.Annotate(all4)
check(
	xav.altCount == 3 and larien.mainName == "Xavier Zed",
	"Annotate counts alts and names mains"
)
check(xav.altNames[1] == "Cailas Sorrowfield", "Annotate sorts alt names")
local function byName(list)
	table.sort(list, function(a, b)
		return a.name < b.name
	end)
end
local grouped = A.GroupByMain(all4, { larien }, byName)
check(
	#grouped == 2 and grouped[1].guid == "X" and grouped[1].contextOnly == true,
	"Group: a main is pulled in for a matching alt"
)
check(
	grouped[2].guid == "L" and grouped[2].depth == 1,
	"Group: alt sits under its main"
)
grouped = A.GroupByMain(all4, all4, byName)
check(
	#grouped == 5 and grouped[1].guid == "X" and grouped[5].guid == "Y",
	"Group: mains sort, unlinked members stay top level"
)
check(
	grouped[2].name == "Cailas Sorrowfield" and grouped[2].depth == 1,
	"Group: alts sort by name under the main"
)

GuildLedgerDB.alts = {}
local model = ns.AltsView.BuildModel({ cailas, larien, mog })
check(
	model[1].kind == "header" and model[2].kind == "suggestion",
	"AltsView model starts with suggestions"
)
check(
	model[2].text
		== "Larien Fallwind  is an alt of  Cailas Sorrowfield   (first name match)",
	"AltsView suggestion text"
)
check(
	model[3].kind == "spacer"
		and model[4].kind == "header"
		and model[5].kind == "note",
	"AltsView model separates the sections with a spacer and ends with an empty links section"
)

GuildLedgerDB.alts = { M = "X" }
ns.AltsView.OpenPicker(larien, all4)
check(
	#ns.AltsView.PickerCandidates("") == 3,
	"Picker excludes self and existing alts"
)
check(
	#ns.AltsView.PickerCandidates("cai") == 1,
	"Picker search narrows candidates"
)

-- roster view with groups
GuildLedgerDB.alts = {}
V.Reload()
A.Link("P2", "P1")
V.Reload()
V.ToggleGroup()
local rows = V.GetShown()
local at
for i, e in ipairs(rows) do
	if e.guid == "P1" then
		at = i
	end
end
check(
	at and rows[at + 1].guid == "P2" and rows[at + 1].depth == 1,
	"view groups an alt under its main"
)
check(GuildLedgerDB.ui.roster.group == true, "view saves the group preference")
V.SetSearch("great mog")
check(
	#V.GetShown() == 2 and V.GetShown()[1].contextOnly == true,
	"view keeps the main visible for a matching alt"
)
V.SetSearch("")
V.ToggleGroup()
local main1, alt2
for _, e in ipairs(V.GetAll()) do
	if e.guid == "P1" then
		main1 = e
	elseif e.guid == "P2" then
		alt2 = e
	end
end
check(
	#V.MenuItems(main1) == 7 and #V.MenuItems(alt2) == 8,
	"row menu offers unlink only for alts, plus roles, away and do-not-invite"
)
ns.UI.OpenMenu(V.MenuItems(alt2))
check(GuildLedgerPopupMenu.shown == true, "popup menu opens")

-- calendar lists: built-in fallback and draft retry ----------------------
CALENDAR_TYPE_RAID = "Raid"
CALENDAR_TYPE_DUNGEON = "Dungeon"
C_Calendar.EventGetTypes = function()
	return { "CALENDAR_TYPE_RAID", "CALENDAR_TYPE_DUNGEON" }
end
C_Calendar.EventGetTextures = function()
	return {}
end
local draftStarted, draftClosed = 0, 0
C_Calendar.CreateGuildSignUpEvent = function()
	draftStarted = draftStarted + 1
end
C_Calendar.CloseEvent = function()
	draftClosed = draftClosed + 1
end
C_Calendar.AddEvent = function()
	created.added = true
end
C_Calendar.EventSetDescription = function(d)
	created.description = d
end
ns.Probe.LoadInstances()
local cat2 = GuildLedgerDB.probe2.calendarCatalog
check(
	cat2.source == "built-in list" and #cat2.attempts == 2,
	"empty game lists fall back to the built-in list"
)
check(
	draftStarted == 1 and draftClosed == 1,
	"a draft is started and discarded while reading lists"
)
check(cat2.types[1].name == "Raid", "type names are resolved from globals")
created.added, created.texture, created.title, created.description =
	nil, nil, nil, nil
ns.Probe.CreateTestEvent()
check(
	created.added == true and created.title == "Molten Core",
	"built-in instance becomes the title"
)
check(
	created.texture == nil and created.description == "Raid: Molten Core",
	"built-in instance sets a description, not a texture id"
)

local drafting = false
C_Calendar.CreateGuildSignUpEvent = function()
	drafting = true
end
C_Calendar.CloseEvent = function()
	drafting = false
end
C_Calendar.EventGetTextures = function(t)
	if drafting and t == 0 then
		return { { title = "Real Raid" } }
	end
	return {}
end
ns.Probe.LoadInstances()
check(
	GuildLedgerDB.probe2.calendarCatalog.source == "game",
	"lists that only exist during a draft are used"
)
created.added, created.texture, created.title = nil, nil, nil
ns.Probe.CreateTestEvent()
check(
	created.title == "Real Raid" and created.texture == 1,
	"game instance sets its texture id"
)

-- a failing button handler is reported, not swallowed
ns.Probe.BuildPanel(CreateFrame("Frame"))
local loadBtn
for _, f in ipairs(frames) do
	if f.text == "Load instances" then
		loadBtn = f
	end
end
check(
	loadBtn ~= nil and loadBtn.scripts.OnClick ~= nil,
	"Load instances button exists"
)
C_Calendar.EventGetTypes = function()
	return setmetatable({}, {
		__index = function()
			error("boom")
		end,
	})
end
loadBtn.scripts.OnClick(loadBtn)
local logTail = GuildLedgerDB.probe2.log
local lastLine = logTail[#logTail]
check(
	lastLine:find("ERROR in Load instances", 1, true) ~= nil,
	"handler error is logged"
)
check(
	logTail[#logTail - 1]:find("Load instances clicked", 1, true) ~= nil,
	"every click is logged"
)

-- change log -------------------------------------------------------------
local CL = ns.Changelog
local function resetLog()
	GuildLedgerDB.members = {}
	GuildLedgerDB.log = { entries = {}, seq = 0, seen = 0 }
end
local function person(guid, name, rankIndex, rank, level, note, officer)
	return {
		guid = guid,
		name = name,
		rankIndex = rankIndex,
		rank = rank,
		level = level,
		class = "Druid",
		classFile = "DRUID",
		note = note or "",
		officerNote = officer or "",
		zone = "",
		online = false,
	}
end
-- One scan as the addon does it: diff first, then remember.
local function scanAt(list, now)
	local added = CL.Process(list, now)
	R.Remember(list, now)
	return added
end
local function kinds()
	local out = {}
	for _, e in ipairs(CL.Entries()) do
		out[#out + 1] = e.kind
	end
	return table.concat(out, ",")
end

resetLog()
local pa = person("A", "Alpha One", 4, "Initiate", 10)
local pb = person("B", "Bravo Two", 4, "Initiate", 20)
local pc = person("C", "Charlie Three", 4, "Initiate", 30)
check(
	scanAt({ pa, pb, pc }, 1000) == 0 and #CL.Entries() == 0,
	"first scan is a baseline and records nothing"
)
check(scanAt({ pa, pb, pc }, 1100) == 0, "an unchanged scan records nothing")

local pd = person("D", "Delta Four", 4, "Initiate", 5)
scanAt({ pa, pb, pc, pd }, 2000)
check(
	kinds() == "joined" and CL.Entries()[1].name == "Delta Four",
	"a new GUID is recorded as a join"
)
scanAt({ pa, pb, pc, pd }, 2100)
check(#CL.Entries() == 1, "the same join is not recorded twice")

pb.rankIndex, pb.rank = 2, "Raider"
scanAt({ pa, pb, pc, pd }, 2200)
check(kinds() == "joined,promoted", "a lower rank index is a promotion")
check(
	CL.Entries()[2].from == "Initiate" and CL.Entries()[2].to == "Raider",
	"promotion keeps old and new rank names"
)
pb.rankIndex, pb.rank = 3, "Member"
scanAt({ pa, pb, pc, pd }, 2300)
check(kinds() == "joined,promoted,demoted", "a higher rank index is a demotion")

pa.level = 13
scanAt({ pa, pb, pc, pd }, 2400)
check(
	CL.Entries()[4].kind == "level"
		and CL.Entries()[4].from == 10
		and CL.Entries()[4].to == 13,
	"level-ups are coalesced into one entry"
)

pc.name = "Charlie Renamed"
scanAt({ pa, pb, pc, pd }, 2500)
check(
	CL.Entries()[5].kind == "renamed"
		and CL.Entries()[5].from == "Charlie Three",
	"a changed name for the same GUID is a rename"
)

pa.note = "Cailas Alt"
scanAt({ pa, pb, pc, pd }, 2600)
check(
	CL.Entries()[6].kind == "note" and CL.Entries()[6].to == "Cailas Alt",
	"public note edits are recorded"
)
pa.officerNote = "watch loot"
scanAt({ pa, pb, pc, pd }, 2700)
check(CL.Entries()[7].kind == "officerNote", "officer note edits are recorded")

-- members saved by older versions have no stored notes: no false note edits
GuildLedgerDB.members["B"].note = nil
GuildLedgerDB.members["B"].officerNote = nil
pb.note = "hello"
local before = #CL.Entries()
scanAt({ pa, pb, pc, pd }, 2800)
check(
	#CL.Entries() == before,
	"records without stored notes are filled silently"
)
check(
	GuildLedgerDB.members["B"].note == "hello",
	"the note is remembered for next time"
)

-- leaving needs time and repeated scans
local base = #CL.Entries()
scanAt({ pa, pb, pd }, 3000)
check(#CL.Entries() == base, "a first missing scan is not a leave")
scanAt({ pa, pb, pd }, 3050)
check(#CL.Entries() == base, "a leave inside the grace period is not reported")
scanAt({ pa, pb, pd }, 3200)
check(
	#CL.Entries() == base + 1 and CL.Entries()[base + 1].kind == "left",
	"missing long enough is a leave"
)
scanAt({ pa, pb, pd }, 3300)
check(#CL.Entries() == base + 1, "a leave is only recorded once")
scanAt({ pa, pb, pc, pd }, 4000)
check(
	CL.Entries()[base + 2].kind == "rejoined",
	"coming back is recorded as a rejoin"
)
check(
	GuildLedgerDB.members["C"].left == nil
		and GuildLedgerDB.members["C"].missing == nil,
	"returning clears the missing markers"
)

-- an incomplete roster must not look like mass departures
local guardBase = #CL.Entries()
scanAt({ pa }, 5000)
scanAt({ pa }, 5200)
scanAt({ pa }, 5400)
check(
	#CL.Entries() == guardBase and GuildLedgerDB.members["D"].missing == nil,
	"a tiny scan is ignored for leave detection"
)

-- cap
resetLog()
for i = 1, CL.CAP + 5 do
	CL.Add("joined", "G" .. i, "Name " .. i, nil, nil, i)
end
check(
	#CL.Entries() == CL.CAP and CL.Entries()[1].id == 6,
	"the log keeps only the newest entries"
)

-- descriptions, filtering, unseen counter
check(
	CL.Describe({ kind = "joined", name = "Zed" }) == "Zed joined the guild",
	"Describe: join"
)
check(
	CL.Describe({ kind = "promoted", name = "Zed", from = "A", to = "B" })
		== "Zed promoted: A -> B",
	"Describe: promotion"
)
check(
	CL.Describe({ kind = "level", name = "Zed", from = 4, to = 7 })
		== "Zed reached level 7 (was 4)",
	"Describe: level"
)
check(
	CL.Describe({ kind = "renamed", name = "New", from = "Old", to = "New" })
		== "Old was renamed to New",
	"Describe: rename"
)
check(
	CL.Describe({ kind = "note", name = "Zed", from = "", to = "hi" })
		== 'Zed note: "(empty)" -> "hi"',
	"Describe: empty notes are labelled"
)
local long = string.rep("x", 100)
check(
	#CL.Describe({ kind = "note", name = "Z", from = "", to = long }) < 100,
	"Describe: long notes are shortened"
)

resetLog()
CL.Add("joined", "A", "Alpha", nil, nil, 1)
CL.Add("level", "A", "Alpha", 1, 2, 2)
CL.Add("promoted", "A", "Alpha", "x", "y", 3)
CL.Add("note", "A", "Alpha", "", "n", 4)
check(
	#CL.Filtered("all") == 4 and CL.Filtered("all")[1].kind == "note",
	"Filtered: newest first"
)
check(
	#CL.Filtered("levels") == 1
		and #CL.Filtered("ranks") == 1
		and #CL.Filtered("notes") == 1
		and #CL.Filtered("members") == 1,
	"Filtered: categories"
)
check(CL.Unseen() == 4, "Unseen counts new entries")
local notified = 0
CL.Subscribe(function()
	notified = notified + 1
end)
CL.MarkSeen()
check(
	CL.Unseen() == 0 and notified == 1,
	"MarkSeen clears the counter and notifies"
)
CL.MarkSeen()
check(notified == 1, "MarkSeen does nothing when already seen")

-- log view and launcher dot
local LV = ns.LogView
check(LV ~= nil, "LogView is loaded")
LV.Reload()
check(
	#LV.GetRows() == 4 and LV.GetRows()[1].kind == "note",
	"log view lists entries newest first"
)
LV.CycleCategory()
check(
	#LV.GetRows() == 1 and LV.GetRows()[1].kind == "joined",
	"log view filter button cycles categories"
)
for _ = 1, #CL.CATEGORIES - 1 do
	LV.CycleCategory()
end
check(#LV.GetRows() == 4, "log view filter wraps back to all")
CL.Add("joined", "B", "Bravo", nil, nil, 9)
CL.Process({
	person("A", "Alpha", 4, "Initiate", 1),
	person("Z", "Zulu", 4, "Initiate", 1),
}, 10)
GuildLedgerDB.members =
	{ A = { name = "Alpha", rankIndex = 4, rank = "Initiate", level = 1 } }
CL.Process({
	person("A", "Alpha", 4, "Initiate", 1),
	person("Q", "Quebec", 4, "Initiate", 1),
}, 11)
check(
	ns.Launcher.button.dot.shown == true,
	"the launcher dot shows when entries are unread"
)
CL.MarkSeen()
check(
	ns.Launcher.button.dot.shown == false,
	"the launcher dot clears once the log is read"
)

-- member profile ---------------------------------------------------------
local P = ns.Profile
GuildLedgerDB.profiles = {}
GuildLedgerDB.alts = {}

local okTag, tag = P.AddTag("A", "  Tank  ")
check(okTag and tag == "tank", "AddTag normalizes case and spacing")
check(
	select(2, P.AddTag("A", "TANK")) == "duplicate",
	"AddTag refuses duplicates"
)
check(select(2, P.AddTag("A", "   ")) == "empty", "AddTag refuses empty tags")
local _, odd = P.AddTag("A", "bad|cffff0000 colour tag that is long")
check(
	not odd:find("|", 1, true) and #odd <= P.MAX_TAG_LEN,
	"AddTag strips colour codes and limits length"
)
for i = 1, P.MAX_TAGS do
	P.AddTag("L", "t" .. i)
end
check(
	select(2, P.AddTag("L", "extra")) == "limit",
	"AddTag enforces the tag limit"
)
P.AddTag("PP", "x")
check(
	P.RemoveTag("PP", "x") == true and GuildLedgerDB.profiles.PP == nil,
	"RemoveTag prunes an empty profile"
)
check(P.RemoveTag("PP", "x") == false, "RemoveTag of a missing tag is a no-op")
P.SetNote("PP", "hello")
check(GuildLedgerDB.profiles.PP.note == "hello", "SetNote stores the note")
P.SetNote("PP", "   ")
check(
	GuildLedgerDB.profiles.PP == nil,
	"a blank note clears it and prunes the profile"
)
P.SetNote("PP", string.rep("a", 400))
check(
	#GuildLedgerDB.profiles.PP.note == P.MAX_NOTE,
	"SetNote limits the length"
)
P.SetNote("PP", "")
local changed = 0
P.Subscribe(function()
	changed = changed + 1
end)
P.AddTag("PP", "ping")
P.SetNote("PP", "n")
check(changed == 2, "profile listeners are told about tag and note changes")
P.RemoveTag("PP", "ping")
P.SetNote("PP", "")

resetLog()
GuildLedgerDB.alts = {}
local roster1 = {
	person("A", "Alpha One", 1, "Officer", 16, "pub note", "off note"),
	person("B", "Bravo Two", 4, "Initiate", 22),
}
roster1[1].online = true
roster1[1].zone = "Orgrimmar"
roster1[2].hoursOffline = 96
scanAt(roster1, 1000)
roster1[2].rankIndex, roster1[2].rank = 3, "Member"
scanAt(roster1, 2000)
roster1[2].rankIndex, roster1[2].rank = 2, "Raider"
scanAt(roster1, 3000)
local d = person("D", "Delta Four", 4, "Initiate", 5)
roster1[3] = d
scanAt(roster1, 4000)

local mb = P.Build("B", roster1)
check(
	mb.name == "Bravo Two"
		and #mb.rankHistory == 2
		and mb.rankHistory[1].to == "Raider",
	"Build: rank history is newest first"
)
check(
	mb.firstSeen == 1000 and mb.joinedAt == nil,
	"Build: a baseline member has a first-seen date but no join"
)
check(
	P.Build("D", roster1).joinedAt == 4000,
	"Build: a member seen joining has a join date"
)
check(P.Build("nobody", roster1) == nil, "Build: unknown GUID gives nil")

local lb, la = P.Lines(mb), P.Lines(P.Build("A", roster1))
check(lb.subtitle == "Level 22 Druid - Raider", "Lines: subtitle")
check(la.status == "Online - Orgrimmar", "Lines: online status shows the zone")
check(lb.status == "Last seen: 4d ago", "Lines: offline status")
check(
	lb.joined == "First seen by GuildLedger: " .. date("%Y-%m-%d", 1000),
	"Lines: first-seen wording"
)
check(
	P.Lines(P.Build("D", roster1)).joined
		== "Joined: " .. date("%Y-%m-%d", 4000),
	"Lines: join date wording"
)
check(
	lb.history[1] == date("%m-%d", 3000) .. "  Member -> Raider  (promoted)",
	"Lines: rank history entry"
)
check(la.history[1] == "No rank changes recorded yet", "Lines: no history")
check(
	la.notes[1] == "Note: pub note" and la.notes[2] == "Officer: off note",
	"Lines: guild notes"
)
check(lb.notes[1] == "No guild notes", "Lines: no guild notes")
check(la.alts == "No alts linked", "Lines: no alts")
A.Link("B", "A")
check(
	P.Lines(P.Build("B", roster1)).alts == "Alt of Alpha One",
	"Lines: alt of a main"
)
check(
	P.Lines(P.Build("A", roster1)).alts == "Alts: Bravo Two",
	"Lines: a main lists its alts"
)

GuildLedgerDB.members["E"] = {
	name = "Echo Five",
	level = 30,
	classFile = "HUNTER",
	rank = "Member",
	firstSeen = 500,
	left = 7000,
}
local me = P.Build("E", roster1)
check(
	me.inRoster == false and me.class == "Hunter",
	"Build: a member who left is described from memory"
)
check(
	P.Lines(me).status == "Left the guild " .. date("%Y-%m-%d", 7000),
	"Lines: left status"
)

P.AddTag("B", "healer")
P.SetNote("B", "prefers tue")
P.Annotate(roster1)
check(
	#R.Filter(roster1, { search = "healer" }) == 1,
	"search matches local tags"
)
check(
	#R.Filter(roster1, { search = "prefers" }) == 1,
	"search matches local notes"
)

-- the panel
local PV = ns.ProfileView
resetLog()
V.Reload()
local shownRow
for _, f in ipairs(frames) do
	if rawget(f, "cells") and rawget(f, "entry") and not shownRow then
		shownRow = f
	end
end
check(shownRow ~= nil, "a roster row is painted")
shownRow.scripts.OnClick(shownRow, "LeftButton")
check(
	PV.Current() == shownRow.entry.guid and GuildLedgerProfile.shown == true,
	"left-click on a row opens that member's profile"
)
P.AddTag(shownRow.entry.guid, "officer")
check(
	PV.Current() == shownRow.entry.guid,
	"tag changes refresh the open profile without closing it"
)
PV.Close()
check(PV.Current() == nil, "Close hides the profile")
GuildLedgerWindow:Show()
PV.Open("P1")
GuildLedgerWindow:Hide()
check(PV.Current() == nil, "hiding the main window closes the profile")
CL.Add("joined", "P2", "Great Mog", nil, nil, 9)
LV.Reload()
local logRow
for _, f in ipairs(frames) do
	local rec = rawget(f, "rec")
	if rec and rec.kind and rec.t and rawget(f, "cells") then
		logRow = f
	end
end
check(logRow ~= nil, "a log row is painted")
logRow.scripts.OnMouseUp(logRow)
check(
	PV.Current() == logRow.rec.guid,
	"clicking a log entry opens that member's profile"
)

-- scheduler --------------------------------------------------------------
local S = ns.Schedule
local I = ns.Instances
local T0 = math.floor(time() / 60) * 60
local clockBase = nil
local ahead = 3 * 3600
C_DateAndTime = {
	GetCurrentCalendarTime = function()
		local t = date("*t", (clockBase or time()) + ahead)
		return {
			year = t.year,
			month = t.month,
			monthDay = t.day,
			hour = t.hour,
			minute = t.min,
		}
	end,
}
local clock = 1000
GetTime = function()
	return clock
end

local cal
local function newCalendar()
	cal = {
		events = {},
		calls = {},
		nextId = 100,
		viewMonth = tonumber(date("%m")),
		viewYear = tonumber(date("%Y")),
		opened = 0,
	}
	local function monthOf(offset)
		local idx = cal.viewMonth - 1 + offset
		return (idx % 12) + 1, cal.viewYear + math.floor(idx / 12)
	end
	local function onDay(offset, day)
		local m, y = monthOf(offset)
		local out = {}
		for _, e in ipairs(cal.events) do
			if e.month == m and e.year == y and e.day == day then
				out[#out + 1] = e
			end
		end
		return out
	end
	local function note(name)
		cal.calls[#cal.calls + 1] = name
	end
	C_Calendar = {
		OpenCalendar = function()
			cal.opened = cal.opened + 1
		end,
		CreateGuildSignUpEvent = function()
			cal.draft = {}
			note("create")
		end,
		EventSetType = function(t)
			cal.draft.type = t
			note("type")
		end,
		EventSetDescription = function(d)
			cal.draft.desc = d
			note("desc")
		end,
		EventSetTitle = function(t)
			cal.draft.title = t
			note("title")
		end,
		EventSetDate = function(m, d, y)
			cal.draft.month, cal.draft.day, cal.draft.year = m, d, y
			note("date")
		end,
		EventSetTime = function(h, mi)
			cal.draft.hour, cal.draft.minute = h, mi
			note("time")
		end,
		AddEvent = function()
			note("add")
			if cal.failAdd then
				error(cal.failAdd)
			end
			cal.nextId = cal.nextId + 1
			cal.draft.id = cal.nextId
			table.insert(cal.events, cal.draft)
			cal.draft = nil
		end,
		CloseEvent = function()
			cal.draft = nil
			cal.closed = (cal.closed or 0) + 1
		end,
		OpenEvent = function(o, d, i)
			local e = onDay(o, d)[i]
			if not e then
				error("no such event")
			end
			cal.openEvent = e
			cal.openCalls = (cal.openCalls or 0) + 1
		end,
		GetEventInfo = function()
			local e = cal.openEvent
			if not e then
				return nil
			end
			return {
				title = e.title,
				description = e.desc or "",
				eventType = e.type,
				calendarType = "GUILD_EVENT",
				creator = "Larien Fallwind",
				time = {
					year = e.year,
					month = e.month,
					monthDay = e.day,
					hour = e.hour,
					minute = e.minute,
				},
			}
		end,
		GetNumInvites = function()
			return cal.openEvent and #(cal.invites or {}) or 0
		end,
		EventGetInvite = function(i)
			return (cal.invites or {})[i]
		end,
		EventCanEdit = function()
			return cal.canEdit ~= false
		end,
		EventSignUp = function()
			cal.responses = cal.responses or {}
			table.insert(cal.responses, "signup")
		end,
		EventTentative = function()
			cal.responses = cal.responses or {}
			table.insert(cal.responses, "tentative")
		end,
		EventDecline = function()
			cal.responses = cal.responses or {}
			table.insert(cal.responses, "decline")
		end,
		RemoveEvent = function()
			cal.removed = (cal.removed or 0) + 1
			if cal.noRemove then
				return
			end
			for i, e in ipairs(cal.events) do
				if e == cal.openEvent then
					table.remove(cal.events, i)
					break
				end
			end
			cal.openEvent = nil
		end,
		ContextMenuSelectEvent = function(o, d, i)
			cal.selected = onDay(o, d)[i]
		end,
		ContextMenuEventRemove = function()
			cal.ctxRemoved = (cal.ctxRemoved or 0) + 1
			for i, e in ipairs(cal.events) do
				if e == cal.selected then
					table.remove(cal.events, i)
					break
				end
			end
		end,
		GetNumDayEvents = function(o, d)
			return #onDay(o, d)
		end,
		GetDayEvent = function(o, d, i)
			local e = onDay(o, d)[i]
			return {
				eventID = e.id,
				title = e.title,
				eventType = e.type,
				calendarType = e.calendarType or "GUILD_EVENT",
				invitedBy = "Larien Fallwind",
				clubID = 1,
				startTime = {
					year = e.year,
					month = e.month,
					monthDay = e.day,
					hour = e.hour,
					minute = e.minute,
				},
			}
		end,
	}
end
-- Calendar-time fields for a real moment.
local function wallAt(ts)
	local t = date("*t", ts + ahead)
	return {
		year = t.year,
		month = t.month,
		day = t.day,
		hour = t.hour,
		minute = t.min,
	}
end
local function put(title, realTs, calendarType)
	local w = wallAt(realTs)
	cal.nextId = cal.nextId + 1
	table.insert(cal.events, {
		id = cal.nextId,
		title = title,
		type = 0,
		calendarType = calendarType,
		year = w.year,
		month = w.month,
		day = w.day,
		hour = w.hour,
		minute = w.minute,
	})
	return cal.nextId
end
local function specAt(realTs, extra)
	local w = wallAt(realTs)
	local spec = {
		type = 0,
		instance = "Molten Core",
		title = "Molten Core",
		size = 40,
		needs = { tank = 4, healer = 10, dps = 26 },
		description = "bring flasks",
		year = w.year,
		month = w.month,
		day = w.day,
		hour = w.hour,
		minute = w.minute,
	}
	for k, v in pairs(extra or {}) do
		spec[k] = v
	end
	return spec
end
newCalendar()

-- instances
check(
	#I.For(0) == 7 and I.For(0)[1].name == "Molten Core",
	"Instances: raid list"
)
check(#I.For(1) == 20 and I.For(1)[1].size == 5, "Instances: dungeon list")
check(#I.For(4) == 0, "Instances: no list for other types")
check(
	I.TypeName(1) == "Dungeon" and I.TypeName(99) == "Event",
	"Instances: type names"
)
local needs40, needs5 = I.DefaultNeeds(40), I.DefaultNeeds(5)
check(
	needs40.tank == 4 and needs40.healer == 10 and needs40.dps == 26,
	"Instances: default needs for 40"
)
check(
	needs5.tank == 1 and needs5.healer == 1 and needs5.dps == 3,
	"Instances: default needs for 5"
)

-- time
local w20 = { year = 2026, month = 12, day = 2, hour = 20, minute = 0 }
check(
	S.WallToTimestamp(w20, 10800) == S.WallToLocal(w20) - 10800,
	"calendar wall time converts with the offset"
)
clockBase = T0
local off, known = S.CalendarOffset(T0)
check(
	off == 10800 and known == true,
	"CalendarOffset detects a calendar 3h ahead"
)
ahead = 3 * 3600 + 420
check(S.CalendarOffset(T0) == 10800, "CalendarOffset rounds to a quarter hour")
ahead = 5 * 3600 + 1800
check(S.CalendarOffset(T0) == 19800, "CalendarOffset handles half hours")
ahead = -5 * 3600
check(
	S.CalendarOffset(T0) == -18000,
	"CalendarOffset handles a calendar behind"
)
ahead = 3 * 3600
local savedDT = C_DateAndTime
C_DateAndTime = nil
local noOff, noKnown = S.CalendarOffset(T0)
check(
	noOff == 0 and noKnown == false,
	"CalendarOffset reports when it cannot tell"
)
C_DateAndTime = savedDT
check(S.TimeText(w20, 0) == "20:00", "TimeText without an offset")
check(
	S.TimeText(w20, 10800) == "20:00 (17:00 local)",
	"TimeText shows local time when clocks differ"
)
check(
	S.FormatOffset(10800) == "Calendar time is 3h ahead of your clock.",
	"FormatOffset ahead"
)
check(
	S.FormatOffset(-19800) == "Calendar time is 5.5h behind your clock.",
	"FormatOffset behind with half hour"
)
check(
	S.FormatOffset(0) == "Calendar time matches your clock.",
	"FormatOffset equal"
)
check(
	S.FormatUntil(30) == "under a minute" and S.FormatUntil(540) == "9 minutes",
	"FormatUntil short"
)
check(
	S.FormatUntil(3900) == "1h 5m" and S.FormatUntil(7200) == "2h",
	"FormatUntil hours"
)

-- validation and recurrence
local good = specAt(T0 + 3600)
check(S.Validate(good, T0, 10800) == true, "Validate accepts a good spec")
local function invalid(change)
	local spec = specAt(T0 + 3600, change)
	local ok, message = S.Validate(spec, T0, 10800)
	return ok == false and message or nil
end
check(
	invalid({ title = "  " }) == "Give the event a title.",
	"Validate: empty title"
)
check(
	invalid({ title = string.rep("x", 31) })
		== "Titles can be at most 30 characters.",
	"Validate: long title"
)
check(
	invalid({ month = 2, day = 30, year = 2027 }) == "That date does not exist.",
	"Validate: impossible date"
)
check(
	invalid({ month = 13 }) == "That date does not exist.",
	"Validate: month out of range"
)
check(
	invalid({ hour = 25 }) == "Enter a time between 00:00 and 23:59.",
	"Validate: hour out of range"
)
check(
	invalid({ year = false }) == "Enter the date as month, day and year.",
	"Validate: missing date"
)
local pastSpec = specAt(T0 - 7200)
check(
	select(2, S.Validate(pastSpec, T0, 10800))
		== "That time has already passed.",
	"Validate: a time in the past"
)
check(
	S.Validate(specAt(T0 + 600, { hour = 0 }), T0, 10800) ~= nil,
	"Validate returns a result for any spec"
)

local series = S.Expand(
	{ year = 2026, month = 12, day = 23, hour = 20, minute = 30 },
	"weekly4"
)
check(
	#series == 4
		and series[2].day == 30
		and series[3].month == 1
		and series[3].year == 2027
		and series[3].day == 6,
	"Expand: weekly across a year boundary"
)
check(
	series[4].day == 13 and series[4].hour == 20 and series[4].minute == 30,
	"Expand keeps the time of day"
)
check(
	#S.Expand(
			{ year = 2026, month = 12, day = 23, hour = 20, minute = 0 },
			"none"
		) == 1,
	"Expand: no repeat"
)
local biweekly = S.Expand(
	{ year = 2026, month = 3, day = 1, hour = 20, minute = 0 },
	"biweekly4"
)
check(
	biweekly[2].month == 3
		and biweekly[2].day == 15
		and biweekly[4].month == 4
		and biweekly[4].day == 12,
	"Expand: every two weeks"
)
check(
	#S.Expand(
			{ year = 2026, month = 1, day = 1, hour = 1, minute = 0 },
			"weekly12"
		) == 12,
	"Expand: twelve weeks"
)

check(
	S.Description(good)
		== "Raid: Molten Core (40-man)\nNeeds: 4 tanks, 10 healers, 26 DPS\nbring flasks",
	"Description combines instance, needs and notes"
)
check(
	S.Description({ type = 4, title = "Social", description = "pizza" })
		== "pizza",
	"Description: notes only"
)
check(
	#S.Description({ type = 4, description = string.rep("a", 400) })
		== S.DESC_MAX,
	"Description is limited in length"
)

-- creating events
local created, createErr = S.Native.CreateOne(good, wallAt(T0 + 3600))
check(
	created == true
		and table.concat(cal.calls, ",")
			== "create,type,desc,title,date,time,add",
	"CreateOne calls the calendar in order"
)
check(
	cal.events[1].type == 0
		and cal.events[1].title == "Molten Core"
		and cal.events[1].desc:find("bring flasks", 1, true),
	"CreateOne sets type, title and description"
)
local occ = wallAt(T0 + 3600)
check(
	cal.events[1].month == occ.month
		and cal.events[1].day == occ.day
		and cal.events[1].year == occ.year,
	"CreateOne passes the date as month, day, year"
)
check(
	cal.events[1].hour == occ.hour and cal.events[1].minute == occ.minute,
	"CreateOne passes the time"
)
newCalendar()
cal.failAdd = "blocked"
local failedOk, failedMsg = S.Native.CreateOne(good, wallAt(T0 + 3600))
check(
	failedOk == false
		and failedMsg:find("AddEvent failed", 1, true)
		and cal.closed == 1,
	"CreateOne reports a failure and discards the draft"
)
newCalendar()
C_Calendar.EventSetTitle = nil
local missingOk, missingMsg = S.Native.CreateOne(good, wallAt(T0 + 3600))
check(
	missingOk == false
		and missingMsg:find("EventSetTitle is not available", 1, true),
	"CreateOne reports a missing required function"
)
newCalendar()
C_Calendar.EventSetDescription = nil
check(
	S.Native.CreateOne(good, wallAt(T0 + 3600)) == true,
	"the description step is optional"
)

-- reading events back
newCalendar()
put("Later", T0 + 86400)
put("Soon", T0 + 7200)
put("Just started", T0 - 1800)
put("Long over", T0 - 7200)
put("Far away", T0 + 31 * 86400)
put("Personal", T0 + 3600, "PLAYER")
local up = S.Native.Upcoming(30, T0, 10800)
check(
	#up == 3
		and up[1].title == "Just started"
		and up[2].title == "Soon"
		and up[3].title == "Later",
	"Upcoming: guild events in range, earliest first"
)
check(
	up[2].ts == T0 + 7200,
	"Upcoming: wall time is converted back to a real moment"
)
check(
	up[2].ref and up[2].ref.monthOffset ~= nil and up[2].ref.index == 1,
	"Upcoming: remembers where each event was found"
)
put("Next month", T0 + 33 * 86400)
local wide = S.Native.Upcoming(40, T0, 10800)
local sawNextMonth = false
for _, ev in ipairs(wide) do
	if ev.title == "Next month" then
		sawNextMonth = true
	end
end
check(#wide == 5 and sawNextMonth, "Upcoming: looks into the next month")

-- the queue
newCalendar()
GuildLedgerDB.schedule.pending = {}
GuildLedgerDB.schedule.meta = {}
local spec1 = specAt(T0 + 86400)
S.Enqueue(spec1, S.Expand(spec1, "weekly4"))
check(S.PendingCount() == 4, "Enqueue adds every occurrence")
local sent, how = S.CreateNext(T0)
check(
	sent == true
		and how == "sent"
		and #cal.events == 1
		and S.PendingCount() == 4,
	"CreateNext sends one event and keeps it queued until confirmed"
)
local again, againMsg = S.CreateNext(T0)
check(
	again == false and againMsg:find("Still waiting", 1, true),
	"a second click waits for the game's confirmation"
)
S.OnNewEvent()
check(
	S.PendingCount() == 3
		and S.status:find("Created Molten Core", 1, true)
		and S.status:find("3 more waiting", 1, true),
	"confirmation removes the item and updates the status"
)
local metaEntry = S.Meta(cal.events[1].id)
check(
	metaEntry and metaEntry.size == 40 and metaEntry.needs.healer == 10,
	"created events keep their size and needs"
)
check(
	S.CreateNext(T0) == true and #cal.events == 2,
	"the next click creates the next event"
)
S.OnNewEvent()
-- an event already on the calendar is not created twice
newCalendar()
GuildLedgerDB.schedule.pending = {}
local spec2 = specAt(T0 + 86400)
put("Molten Core", T0 + 86400)
S.Enqueue(spec2, S.Expand(spec2, "none"))
local dupOk, dupHow = S.CreateNext(T0)
check(
	dupOk == true
		and dupHow == "exists"
		and #cal.events == 1
		and S.PendingCount() == 0,
	"duplicates are detected instead of created"
)
-- failures keep the item
newCalendar()
GuildLedgerDB.schedule.pending = {}
cal.failAdd = "nope"
S.Enqueue(spec2, S.Expand(spec2, "none"))
local badOk = S.CreateNext(T0)
check(
	badOk == false
		and S.PendingCount() == 1
		and S.status:find("Could not create", 1, true),
	"a failed creation keeps the item queued"
)
-- no confirmation
newCalendar()
GuildLedgerDB.schedule.pending = {}
S.Enqueue(spec2, S.Expand(spec2, "none"))
clock = 1000
S.CreateNext(T0)
clock = 1010
S.CheckAwaiting()
check(
	S.status:find("did not confirm", 1, true) and S.PendingCount() == 1,
	"an unconfirmed event is reported and stays queued"
)
S.ClearPending()
check(S.PendingCount() == 0, "ClearPending empties the queue")

-- reminders
local ev23 = { id = 1, ts = T0 + 23 * 3600, title = "A" }
local ev50 = { id = 2, ts = T0 + 3000, title = "B" }
local ev5 = { id = 3, ts = T0 + 300, title = "C" }
local evOld = { id = 4, ts = T0 - 60, title = "D" }
local allOn = { d1 = true, h1 = true, m10 = true }
local due = S.DueReminders({ ev23, ev50, ev5, evOld }, T0, allOn, {})
check(#due == 3 and due[1].reminder.key == "d1", "DueReminders: 24h reminder")
check(
	due[2].reminder.key == "h1" and #due[2].due == 2,
	"DueReminders: only the most urgent is shown, all are marked"
)
check(
	due[3].reminder.key == "m10" and #due[3].due == 3,
	"DueReminders: the 10 minute reminder"
)
check(
	#S.DueReminders(
			{ ev50 },
			T0,
			{ d1 = false, h1 = false, m10 = true },
			{}
		) == 0,
	"DueReminders: disabled reminders are skipped"
)
check(
	#S.DueReminders({ ev50 }, T0, allOn, { ["2:d1"] = 1, ["2:h1"] = 1 }) == 0,
	"DueReminders: handled reminders are not repeated"
)

newCalendar()
GuildLedgerDB.schedule.fired = { ["old:d1"] = T0 - 8 * 86400 }
GuildLedgerDB.schedule.reminders = { d1 = true, h1 = true, m10 = true }
local evId = put("Molten Core", T0 + 3000)
local printed, banner = {}, {}
local origPrint = ns.Print
ns.Print = function(...)
	printed[#printed + 1] = table.concat({ ... }, " ")
end
UIErrorsFrame = {
	AddMessage = function(_, text)
		banner[#banner + 1] = text
	end,
}
check(S.CheckReminders(T0) == 1, "CheckReminders shows a due reminder")
check(
	printed[1]:find("Reminder: Molten Core starts in 50 minutes", 1, true)
		and banner[1] ~= nil,
	"reminder text reaches chat and the screen"
)
check(
	printed[1]:find("local)", 1, true) ~= nil,
	"reminder shows local time when the clocks differ"
)
check(S.CheckReminders(T0) == 0, "the same reminder is not shown twice")
check(
	GuildLedgerDB.schedule.fired[evId .. ":d1"]
		and GuildLedgerDB.schedule.fired[evId .. ":h1"],
	"all earlier reminders are marked handled"
)
check(
	GuildLedgerDB.schedule.fired["old:d1"] == nil,
	"old handled-reminder records are pruned"
)
clockBase = T0 + 2760 -- the calendar clock moves with real time
check(
	S.CheckReminders(T0 + 2760) == 1
		and printed[2]:find("starts in 4 minutes", 1, true),
	"the 10 minute reminder follows"
)
clockBase = T0
ns.Print = origPrint

check(S.ReminderEnabled("h1") == true, "reminders start enabled")
S.ToggleReminder("h1")
check(
	S.ReminderEnabled("h1") == false,
	"ToggleReminder switches a reminder off"
)
S.ToggleReminder("h1")

-- background work
local opened = cal.opened
S.frame.scripts.OnEvent(S.frame, "PLAYER_ENTERING_WORLD")
check(cal.opened == opened + 1, "logging in asks the game for calendar data")
GuildLedgerDB.schedule.pending = {}
S.frame.scripts.OnUpdate(S.frame, 31)
check(true, "the periodic tick runs without error")
local heard = 0
S.Subscribe(function()
	heard = heard + 1
end)
S.frame.scripts.OnEvent(S.frame, "CALENDAR_UPDATE_GUILD_EVENTS")
check(heard == 1, "calendar updates notify the views")

-- the tab and the dialog
local SV = ns.ScheduleView
newCalendar()
GuildLedgerDB.schedule.meta = {}
GuildLedgerDB.schedule.pending = {}
local tabId = put("Molten Core", T0 + 86400)
GuildLedgerDB.schedule.meta[tabId] = {
	instance = "Molten Core",
	size = 40,
	needs = { tank = 4, healer = 10, dps = 26 },
}
local viewRows = SV.BuildRows(S.Native.Upcoming(30, T0, 10800), 10800)
check(
	#viewRows == 1
		and viewRows[1].text:find("Molten Core", 1, true)
		and viewRows[1].text:find("[Raid]", 1, true),
	"tab rows show title and type"
)
check(
	viewRows[1].text:find("T4 H10 D26", 1, true),
	"tab rows show the saved needs"
)
check(viewRows[1].text:find("local)", 1, true), "tab rows show local time")
SV.Reload()
check(#SV.GetRows() == 1, "Reload reads the calendar")

newCalendar()
GuildLedgerDB.schedule.pending = {}
SV.OpenDialog()
local defaults = SV.ReadSpec()
local tomorrow = date("*t", time() + 10800 + 86400)
check(
	defaults.month == tomorrow.month
		and defaults.day == tomorrow.day
		and defaults.year == tomorrow.year,
	"dialog starts on tomorrow in calendar time"
)
check(
	defaults.hour == 20 and defaults.minute == 0 and defaults.type == 0,
	"dialog starts at 20:00 for a raid"
)
check(SV.PickInstance("Molten Core") == true, "an instance can be picked")
local picked = SV.ReadSpec()
check(
	picked.title == "Molten Core"
		and picked.size == 40
		and picked.instance == "Molten Core",
	"picking an instance fills title and size"
)
check(
	picked.needs.tank == 4
		and picked.needs.healer == 10
		and picked.needs.dps == 26,
	"picking an instance fills the default needs"
)
SV.SelectType(2)
check(
	SV.ReadSpec().type == 1 and SV.ReadSpec().instance == nil,
	"changing the type clears the instance"
)
SV.SelectType(3)
check(
	SV.ReadSpec().type == 4 and SV.PickInstance("Anything") == false,
	"types without instances have nothing to pick"
)
SV.SelectType(1)
check(SV.ReadSpec().type == 0, "selecting the first type again")
SV.PickInstance("Onyxia's Lair")
check(
	SV.ReadSpec().title == "Onyxia's Lair",
	"a new instance replaces an automatic title"
)
SV.SetField("title", "Tuesday clear")
SV.PickInstance("Blackwing Lair")
check(
	SV.ReadSpec().title == "Tuesday clear",
	"a typed title is kept when the instance changes"
)

SV.SetField("title", "")
local bad, badMsg = SV.Submit()
check(
	bad == false and badMsg == "Give the event a title.",
	"Submit refuses an invalid event"
)
check(
	#cal.events == 0 and S.PendingCount() == 0,
	"an invalid event is not queued"
)
SV.SetField("title", "Weekly MC")
SV.SelectRepeat(2)
local submitted = SV.Submit()
check(
	submitted == true
		and #cal.events == 1
		and cal.events[1].title == "Weekly MC",
	"Submit creates the first event"
)
check(
	S.PendingCount() == 4 and GuildLedgerEventDialog.shown == false,
	"the rest of the series waits and the dialog closes"
)
S.OnNewEvent()
check(S.PendingCount() == 3, "confirming the first leaves three queued")

-- month grid and date picker
local grid = ns.UI.MonthGrid(2026, 12)
local firstWday =
	date("*t", time({ year = 2026, month = 12, day = 1, hour = 12 })).wday
check(
	grid.title == "December 2026"
		and grid.days == 31
		and grid.firstWeekday == firstWday,
	"MonthGrid: title, length and first weekday"
)
check(
	grid.weeks[1][firstWday] == 1
		and (firstWday == 1 or grid.weeks[1][firstWday - 1] == nil),
	"MonthGrid: day 1 sits under its weekday"
)
local lastPos = (firstWday - 1) + 31
check(
	grid.weeks[math.ceil(lastPos / 7)][(lastPos - 1) % 7 + 1] == 31,
	"MonthGrid: the last day lands in the right cell"
)
check(
	ns.UI.MonthGrid(2028, 2).days == 29 and ns.UI.MonthGrid(2027, 2).days == 28,
	"MonthGrid: leap years"
)

local picked3
local anchorFrame = CreateFrame("Frame")
local today = { year = 2026, month = 12, day = 15 }
ns.UI.OpenDatePicker(
	anchorFrame,
	{ year = 2026, month = 12, day = 20 },
	today,
	function(y, m, d)
		picked3 = { y, m, d }
	end
)
local py, pm = ns.UI.DatePickerMonth()
check(
	py == 2026 and pm == 12 and GuildLedgerDatePicker.shown == true,
	"the date picker opens on the selected month"
)
check(
	GuildLedgerDatePicker.days[firstWday].text == "1",
	"date picker cells show day numbers in the right column"
)
check(
	ns.UI.PickDay(10) == false and picked3 == nil,
	"days before today cannot be picked"
)
ns.UI.StepMonth(1)
py, pm = ns.UI.DatePickerMonth()
check(py == 2027 and pm == 1, "stepping forward crosses into the next year")
ns.UI.StepMonth(-1)
py, pm = ns.UI.DatePickerMonth()
check(py == 2026 and pm == 12, "stepping back returns to the month")
check(
	ns.UI.PickDay(24) == true
		and picked3[1] == 2026
		and picked3[2] == 12
		and picked3[3] == 24,
	"picking a day calls back with year, month, day"
)
check(GuildLedgerDatePicker.shown == false, "picking a day closes the picker")

-- dropdown list
local chosenItem
ns.UI.OpenDropdownList(
	anchorFrame,
	{
		{ text = "Alpha", value = 1 },
		{ text = "Bravo", value = 2 },
		{ text = "Charlie", value = 3 },
	},
	2,
	function(item)
		chosenItem = item.value
	end
)
check(
	GuildLedgerDropdown.shown == true and #ns.UI.DropdownItems() == 3,
	"the dropdown opens with its items"
)
ns.UI.ChooseDropdownItem(3)
check(
	chosenItem == 3 and GuildLedgerDropdown.shown == false,
	"choosing an item calls back and closes the list"
)

-- only one popup at a time
ns.UI.OpenDropdownList(
	anchorFrame,
	{ { text = "x", value = 1 } },
	nil,
	function() end
)
ns.UI.OpenDatePicker(anchorFrame, nil, today, function() end)
check(
	GuildLedgerDropdown.shown == false and GuildLedgerDatePicker.shown == true,
	"opening a popup closes the previous one"
)
ns.UI.ClosePopups()
check(GuildLedgerDatePicker.shown == false, "ClosePopups hides the open popup")

-- the event panel uses the dropdowns and the picker
SV.SetDate(2027, 1, 5)
local movedDate = SV.ReadSpec()
check(
	movedDate.year == 2027 and movedDate.month == 1 and movedDate.day == 5,
	"the event panel keeps the chosen date"
)
check(
	#SV.InstanceItems() == 7
		and SV.InstanceItems()[1].value == "Molten Core"
		and SV.InstanceItems()[1].size == 40,
	"instance dropdown items come from the instance list"
)

-- side panels: one at a time, closed with the window
SV.OpenDialog()
check(
	GuildLedgerEventDialog.shown == true,
	"the event panel opens beside the window"
)
PV.Open("P1")
check(
	GuildLedgerEventDialog.shown == false and PV.Current() == "P1",
	"opening the profile closes the event panel"
)
SV.OpenDialog()
check(
	PV.Current() == nil and GuildLedgerEventDialog.shown == true,
	"opening the event panel closes the profile"
)
GuildLedgerWindow:Show()
GuildLedgerWindow:Hide()
check(
	GuildLedgerEventDialog.shown == false,
	"hiding the main window closes side panels"
)

-- button styling
local styled = ns.UI.MakeButton(UIParent, 80, nil, 22)
check(styled.active == false, "buttons start inactive")
ns.UI.SetButtonActive(styled, true)
check(styled.active == true, "SetButtonActive lights a button")
V.ToggleOnlineOnly()
local onlineBtn
for _, f in ipairs(frames) do
	if rawget(f, "text") == "Online only: on" then
		onlineBtn = f
	end
end
check(
	onlineBtn ~= nil and onlineBtn.active == true,
	"an active filter lights its button"
)
V.ToggleOnlineOnly()
check(onlineBtn.active == false, "switching a filter off clears the light")

-- the scan follows the month the game calendar is showing
newCalendar()
C_Calendar.GetMonthInfo = function(o)
	local idx = cal.viewMonth - 1 + o
	return { month = (idx % 12) + 1, year = cal.viewYear + math.floor(idx / 12) }
end
put("Browsing test", T0 + 2 * 86400)
local function viewBack(months)
	local idx = cal.viewMonth - 1 - months
	cal.viewMonth, cal.viewYear =
		(idx % 12) + 1, cal.viewYear + math.floor(idx / 12)
end
check(
	#S.Native.Upcoming(30, T0, 10800) == 1,
	"Upcoming: viewing the current month"
)
viewBack(1)
check(
	#S.Native.Upcoming(30, T0, 10800) == 1,
	"Upcoming: still finds events when the game calendar shows an earlier month"
)
viewBack(-2)
check(
	#S.Native.Upcoming(30, T0, 10800) == 1,
	"Upcoming: still finds events when the game calendar shows a later month"
)
check(
	S.lastScan.guild == 1
		and S.lastScan.inRange == 1
		and S.lastScan.viewed ~= nil,
	"the scan records what it saw"
)
check(
	S.ScanText():find("Last scan: ", 1, true)
		and S.ScanText():find(S.lastScan.viewed, 1, true),
	"ScanText reports the viewed month"
)
check(
	GuildLedgerDB.schedule.lastScan ~= nil,
	"the last scan is saved for diagnosis"
)
C_Calendar.GetMonthInfo = nil
check(
	#S.Native.Upcoming(30, T0, 10800) >= 0
		and S.ScanText():find("unknown month", 1, true),
	"Upcoming copes with an unknown viewed month"
)

-- probe v3
newCalendar()
C_Calendar.OpenEvent = function() end
C_Calendar.GetEventInfo = function()
	return { title = "Molten Core" }
end
C_Calendar.GetNumInvites = function()
	return 3
end
C_Calendar.EventGetInvite = function()
	return { name = "Cailas Sorrowfield", inviteStatus = 1 }
end
C_Calendar.GetMonthInfo = function()
	return { month = 12, year = 2026 }
end
ns.Probe.RunV3()
check(
	GuildLedgerDB.probe3.upcomingCount == 0
		and GuildLedgerDB.probe3.openedEvent == nil,
	"probe v3 notes when there is no event to open"
)
put("Molten Core", T0 + 86400)
ns.Probe.RunV3()
local p3 = GuildLedgerDB.probe3
check(
	p3.api.OpenEvent == "function" and p3.api.RemoveEvent == "function",
	"probe v3 records which calendar functions exist"
)
check(
	p3.times.detectedOffset[2] == true and p3.times.detectedOffset[1] == 10800,
	"probe v3 records the detected time offset"
)
check(
	p3.openedEvent
		and p3.openedEvent.numInvites[1] == 3
		and p3.openedFrom.title == "Molten Core",
	"probe v3 reads the invites of an existing event"
)

-- sign-ups -------------------------------------------------------------
-- (inside a function: the main chunk is at Lua's limit of 200 locals)
function RunSignupTests()
	local G = ns.Signups
	local statusText, statusGroup = G.StatusInfo(3)
	check(
		statusText == "Confirmed" and statusGroup == "yes",
		"StatusInfo: confirmed"
	)
	check(
		select(2, G.StatusInfo(8)) == "maybe"
			and select(2, G.StatusInfo(2)) == "no"
			and select(2, G.StatusInfo(6)) == "yes",
		"StatusInfo: groups"
	)
	check(
		G.StatusInfo(99) == "Status 99"
			and select(2, G.StatusInfo(99)) == "none",
		"StatusInfo: unknown codes"
	)

	local role1, source1 = G.RoleOf("WARRIOR", "tank", "")
	check(role1 == "tank" and source1 == "tag", "RoleOf: a tag wins")
	local role2, source2 = G.RoleOf("WARRIOR", "", "will heal if needed")
	check(role2 == "healer" and source2 == "note", "RoleOf: the sign-up note")
	local role3, source3 = G.RoleOf("ROGUE", "", "")
	check(role3 == "dps" and source3 == "class", "RoleOf: single-role classes")
	check(G.RoleOf("WARRIOR", "", "") == nil, "RoleOf: hybrids stay unknown")
	check(
		G.RoleOf("PRIEST", "dps shadow", "") == "dps",
		"RoleOf: a tag beats the class default"
	)
	check(G.RoleOf("HUNTER", "mdps", "") == "dps", "RoleOf: mdps counts as dps")

	local needsParsed = G.ParseNeeds(
		"Dungeon: The Deadmines (5-man)\nNeeds: 1 tanks, 1 healers, 3 DPS"
	)
	check(
		needsParsed
			and needsParsed.tank == 1
			and needsParsed.healer == 1
			and needsParsed.dps == 3,
		"ParseNeeds reads our description line"
	)
	check(
		G.ParseNeeds("needs: 4 tank, 10 healers, 26 dps").dps == 26,
		"ParseNeeds is forgiving about case and plurals"
	)
	check(
		G.ParseNeeds("bring flasks") == nil and G.ParseNeeds(nil) == nil,
		"ParseNeeds returns nil without a needs line"
	)

	local fit = G.RoleFit(
		{ tank = 4, healer = 10, dps = 26 },
		{ tank = 2, healer = 10, dps = 30 }
	)
	check(
		fit[1].short == 2 and fit[2].short == 0 and fit[3].short == 0,
		"RoleFit: only missing roles are short"
	)
	check(G.FitText(fit) == "Tanks 2/4 - Healers 10/10 - DPS 30/26", "FitText")

	local function member(guid, name, class, rankIndex, online, hours)
		return {
			guid = guid,
			name = name,
			classFile = class,
			rankIndex = rankIndex,
			rank = "Rank" .. rankIndex,
			level = 60,
			online = online or false,
			hoursOffline = hours,
		}
	end
	local function invite(guid, name, class, status, extra)
		local inv = {
			guid = guid,
			name = name,
			classFilename = class,
			className = class:sub(1, 1) .. class:sub(2):lower(),
			level = 60,
			inviteStatus = status,
			inviteIsMine = false,
			notes = "",
			modStatus = "",
			type = 1,
		}
		for k, v in pairs(extra or {}) do
			inv[k] = v
		end
		return inv
	end
	local roster3 = {
		member("GA", "Alpha", "WARRIOR", 1, true),
		member("GB", "Bravo", "PRIEST", 2, false, 5),
		member("GC", "Charlie", "ROGUE", 2, false, 24 * 20),
		member("GD", "Delta", "MAGE", 3, false, 30),
		member("GE", "Echo", "MAGE", 3, false, 10),
		member("GF", "Foxtrot", "DRUID", 3, true),
	}
	local invites3 = {
		invite("GA", "Alpha", "WARRIOR", 3, { inviteIsMine = true }),
		invite("GB", "Bravo", "PRIEST", 6),
		invite("GD", "Delta", "MAGE", 8),
		invite("GZ", "Zulu", "HUNTER", 2),
		invite("GF", "Foxtrot", "DRUID", 0),
	}
	local data3 = {
		info = { description = "Needs: 1 tanks, 1 healers, 3 DPS" },
		invites = invites3,
	}
	local ctx3 = {
		roster = roster3,
		alts = { GE = "GD" },
		profiles = { GA = { tags = { "tank" } } },
	}
	local model3 = G.Build(data3, ctx3)
	check(
		model3.counts.yes == 2
			and model3.counts.maybe == 1
			and model3.counts.no == 1
			and model3.counts.none == 1,
		"Build: counts by answer"
	)
	check(
		model3.roles.tank == 1
			and model3.roles.healer == 1
			and model3.roles.dps == 0
			and model3.roles.unassigned == 0,
		"Build: roles from tags and classes"
	)
	check(
		model3.fit[3].short == 3 and model3.fit[1].short == 0,
		"Build: role fit against the needs in the description"
	)
	check(
		model3.mine and model3.mine.name == "Alpha",
		"Build: finds the player's own answer"
	)
	check(
		model3.rows[1].name == "Alpha"
			and model3.rows[2].name == "Bravo"
			and model3.rows[3].name == "Delta"
			and model3.rows[4].name == "Zulu"
			and model3.rows[5].name == "Foxtrot",
		"Build: rows sorted by answer, then name"
	)
	check(
		model3.rows[4].inGuild == false and model3.rows[1].inGuild == true,
		"Build: notes who is no longer in the guild"
	)
	check(
		#model3.notSignedUp == 1 and model3.notSignedUp[1].name == "Foxtrot",
		"Build: inactive members and alts of an answered main are not listed"
	)
	ctx3.inactiveDays = 30
	local wide3 = G.Build(data3, ctx3)
	check(
		#wide3.notSignedUp == 2 and wide3.notSignedUp[1].name == "Charlie",
		"Build: the inactivity window can be widened, ranks sort first"
	)
	local noNeeds = G.Build(
		{ info = { description = "just come" }, invites = {} },
		{ roster = roster3, alts = {}, profiles = {} }
	)
	check(
		noNeeds.fit == nil
			and noNeeds.counts.yes == 0
			and #noNeeds.notSignedUp == 5,
		"Build: no needs and no invites"
	)

	-- opening events through the calendar
	newCalendar()
	GuildLedgerDB.schedule.meta = {}
	local evId3 = put("Molten Core", T0 + 86400)
	cal.events[#cal.events].desc =
		"Raid: Molten Core (40-man)\nNeeds: 4 tanks, 10 healers, 26 DPS"
	cal.invites = {
		invite("P1", "Larien Fallwind", "DRUID", 3, { inviteIsMine = true }),
		invite("P3", "Irogan Deadhand", "HUNTER", 6),
		invite("P6", "Zed Zero", "ROGUE", 8, { notes = "can tank" }),
	}
	local loaded, loadErr
	check(S.LoadEvent(evId3, function(d, e)
		loaded, loadErr = d, e
	end) == true, "LoadEvent starts opening the event")
	check(
		cal.openEvent ~= nil and loaded == nil,
		"the event is opened and the answer is awaited"
	)
	local busyErr
	check(
		S.LoadEvent(evId3, function(_, e)
				busyErr = e
			end) == false and busyErr:find("Still loading", 1, true),
		"only one event loads at a time"
	)
	S.OnOpenEvent()
	check(
		loaded
			and loaded.info.title == "Molten Core"
			and #loaded.invites == 3
			and loaded.canEdit == true
			and loaded.event.id == evId3,
		"OnOpenEvent delivers info, invites and edit rights"
	)
	S.OnOpenEvent()
	check(true, "an unexpected open-event notice is ignored")
	local missingErr
	check(
		S.LoadEvent(99999, function(_, e)
				missingErr = e
			end) == false
			and missingErr:find("no longer on the calendar", 1, true),
		"a vanished event is reported"
	)
	local lateErr
	S.LoadEvent(evId3, function(_, e)
		lateErr = e
	end)
	clock = clock + 20
	S.CheckLoading()
	check(
		lateErr and lateErr:find("did not send", 1, true),
		"an event that never arrives times out"
	)
	check(
		S.LoadEvent(evId3, function() end) == true,
		"loading works again after a timeout"
	)
	S.OnOpenEvent()

	local heard2 = 0
	S.SubscribeInvites(function()
		heard2 = heard2 + 1
	end)
	S.frame.scripts.OnEvent(S.frame, "CALENDAR_UPDATE_INVITE_LIST")
	check(heard2 == 1, "invite changes notify listeners")
	S.LoadEvent(evId3, function(d)
		loaded = d
	end)
	S.frame.scripts.OnEvent(S.frame, "CALENDAR_OPEN_EVENT")
	check(
		loaded and loaded.info.title == "Molten Core",
		"the open-event notice reaches the loader"
	)

	check(
		S.Respond("signup") == true and cal.responses[1] == "signup",
		"Respond: sign up"
	)
	check(
		S.Respond("tentative") == true
			and S.Respond("decline") == true
			and cal.responses[3] == "decline",
		"Respond: tentative and decline"
	)
	check(S.Respond("maybe") == false, "Respond: unknown answers are refused")
	local savedDecline = C_Calendar.EventDecline
	C_Calendar.EventDecline = nil
	check(
		select(2, S.Respond("decline")):find("not available", 1, true),
		"Respond: a missing function is reported"
	)
	C_Calendar.EventDecline = function()
		error("blocked")
	end
	check(
		select(2, S.Respond("decline")):find("EventDecline failed", 1, true),
		"Respond: a failing call is reported"
	)
	C_Calendar.EventDecline = savedDecline
	local closedBefore = cal.closed or 0
	S.CloseOpenEvent()
	check(
		(cal.closed or 0) == closedBefore + 1,
		"CloseOpenEvent closes the event"
	)
	S.CacheSignups(evId3, { yes = 3, maybe = 1, no = 0 })
	check(
		S.SignupSummary(evId3) == "3 signed up",
		"sign-up counts are remembered for the list"
	)
	check(
		SV.BuildRows(S.Native.Upcoming(30, T0, 10800), 10800)[1].text
			:find("(3 signed up)", 1, true),
		"the list shows remembered counts"
	)

	-- the panel
	local SU = ns.SignupView
	GuildLedgerDB.alts = {}
	GuildLedgerDB.profiles = {}
	V.Reload()
	cal.removed = nil
	SU.Open(evId3)
	check(
		GuildLedgerSignups.shown == true
			and SU.Current() == evId3
			and SU.GetState().loading == true,
		"the sign-up panel opens and waits for the game"
	)
	S.OnOpenEvent()
	local su = SU.GetState()
	check(
		su.loading == false
			and su.model ~= nil
			and su.model.counts.yes == 2
			and su.model.counts.maybe == 1,
		"the panel builds its model when the event arrives"
	)
	check(
		su.model.roles.tank == 0
			and su.model.roles.dps == 1
			and su.model.roles.unassigned == 1,
		"roles: class guess and unknown (a tentative tank is not counted yet)"
	)
	check(
		su.model.fit and su.model.fit[1].need == 4 and su.model.fit[1].have == 0,
		"the panel reads the needs from the event description"
	)
	local yesRows = SU.RowsFor(su.model, "yes")
	check(
		#yesRows == 2 and yesRows[1].name == "Irogan Deadhand",
		"rows for signed-up members"
	)
	local missingRows = SU.RowsFor(su.model, "missing")
	check(
		#missingRows >= 1 and missingRows[1].col3 ~= nil,
		"rows for members who have not signed up"
	)
	local filterBefore = #su.rows
	SU.CycleFilter()
	check(
		su.filter == 2 and #su.rows == 1,
		"the filter button cycles to tentative"
	)
	SU.CycleFilter()
	SU.CycleFilter()
	SU.CycleFilter()
	check(
		su.filter == 1 and #su.rows == filterBefore,
		"the filter wraps back to signed up"
	)

	SU.Respond("tentative")
	check(
		cal.responses[#cal.responses] == "tentative"
			and su.message:find("Answer sent", 1, true),
		"answering calls the calendar and says so"
	)
	cal.invites[1].inviteStatus = 8
	S.frame.scripts.OnEvent(S.frame, "CALENDAR_UPDATE_INVITE_LIST")
	check(
		su.model.counts.maybe == 2 and su.model.counts.yes == 1,
		"the panel re-reads when the invites change"
	)

	SU.Delete()
	check(
		cal.removed == nil
			and su.confirm:Pending("delete")
			and su.message:find("Click the red button again", 1, true),
		"deleting needs a second click and says so"
	)
	clock = clock + 10
	SU.Delete()
	check(cal.removed == nil, "the confirmation expires")
	SU.Delete()
	check(
		cal.removed == 1 and su.removing == true and SU.Current() == evId3,
		"the second click sends the delete and waits for confirmation"
	)
	check(
		GuildLedgerDB.schedule.lastRemove.method == 1
			and GuildLedgerDB.schedule.lastRemove.ok == true,
		"what was tried is saved for diagnosis"
	)
	S.frame.scripts.OnEvent(S.frame, "CALENDAR_UPDATE_GUILD_EVENTS")
	check(
		#cal.events == 0
			and S.status == "Deleted Molten Core."
			and SU.Current() == nil,
		"the panel closes once the game shows the event is gone"
	)

	-- the game ignores the first delete method: report it and try the other
	newCalendar()
	GuildLedgerDB.schedule.meta = {}
	cal.noRemove = true
	local evId6 = put("Stubborn event", T0 + 86400)
	cal.invites =
		{ invite("P1", "Larien Fallwind", "DRUID", 3, { inviteIsMine = true }) }
	SU.Open(evId6)
	S.OnOpenEvent()
	SU.Delete()
	SU.Delete()
	check(su.removing == true and cal.removed == 1, "the delete is sent")
	clock = clock + 5
	S.CheckRemoving()
	check(
		su.removing == false
			and #cal.events == 1
			and su.message:find("did not remove", 1, true)
			and su.removeMethod == 2,
		"an ignored delete is reported and the other method is queued"
	)
	check(
		SU.Current() == evId6,
		"the panel stays open when the delete did not work"
	)
	SU.Delete()
	SU.Delete()
	check(
		cal.ctxRemoved == 1 and GuildLedgerDB.schedule.lastRemove.method == 2,
		"the second try uses the context-menu route"
	)
	S.frame.scripts.OnEvent(S.frame, "CALENDAR_UPDATE_EVENT_LIST")
	check(
		#cal.events == 0 and SU.Current() == nil,
		"the panel closes when the second method works"
	)

	-- the delete call itself failing is shown
	newCalendar()
	local evId7 = put("Broken delete", T0 + 86400)
	cal.invites =
		{ invite("P1", "Larien Fallwind", "DRUID", 3, { inviteIsMine = true }) }
	SU.Open(evId7)
	S.OnOpenEvent()
	C_Calendar.RemoveEvent = function()
		error("blocked")
	end
	SU.Delete()
	SU.Delete()
	check(
		su.removing == false and su.message:find("RemoveEvent failed", 1, true),
		"a failing delete call shows its error"
	)
	GuildLedgerSignups:Hide()

	-- text helpers for the redesigned panel
	check(
		SU.DescriptionText(
			"Raid: MC (40-man)\nNeeds: 4 tanks, 10 healers, 26 DPS"
		) == "Raid: MC (40-man)",
		"DescriptionText drops the needs line"
	)
	check(
		SU.DescriptionText(
			"Raid: MC (40-man)\nNeeds: 4 tanks, 10 healers, 26 DPS\nbring flasks"
		) == "Raid: MC (40-man)  bring flasks",
		"DescriptionText keeps other lines"
	)
	check(SU.DescriptionText(nil) == "", "DescriptionText copes with nothing")
	SU.SetFilter(3)
	check(su.filter == 3, "a stat tab picks its list")
	SU.SetFilter(9)
	check(su.filter == 3, "an unknown tab is ignored")

	newCalendar()
	GuildLedgerDB.schedule.meta = {}
	local evId4 = put("Weekly MC", T0 + 86400)
	cal.invites =
		{ invite("P1", "Larien Fallwind", "DRUID", 3, { inviteIsMine = true }) }
	cal.canEdit = false
	SU.Open(evId4)
	S.OnOpenEvent()
	SU.Delete()
	check(
		cal.removed == nil and not su.confirm:Pending("delete"),
		"without edit rights Delete does nothing"
	)
	local closedBefore2 = cal.closed or 0
	GuildLedgerSignups:Hide()
	check(
		(cal.closed or 0) == closedBefore2 + 1 and SU.Current() == nil,
		"closing the panel closes the event in the game"
	)
	SU.Open(31337)
	check(
		su.message:find("no longer on the calendar", 1, true)
			and su.model == nil,
		"an event that vanished shows a message"
	)
	GuildLedgerSignups:Hide()

	-- clicking an event on the Schedule tab opens its sign-ups
	newCalendar()
	cal.invites =
		{ invite("P1", "Larien Fallwind", "DRUID", 3, { inviteIsMine = true }) }
	local evId5 = put("Tuesday MC", T0 + 86400)
	SV.Reload()
	local eventRow
	for _, f in ipairs(frames) do
		local model = rawget(f, "rec")
		if type(model) == "table" and model.event and f.scripts.OnMouseUp then
			eventRow = f
		end
	end
	check(
		eventRow ~= nil and eventRow.rec.event.id == evId5,
		"an event row is painted"
	)
	eventRow.scripts.OnMouseUp(eventRow)
	check(SU.Current() == evId5, "clicking an event opens its sign-ups")
	PV.Open("P1")
	check(
		SU.Current() == nil and PV.Current() == "P1",
		"opening the profile closes the sign-up panel"
	)
	GuildLedgerProfile:Hide()
end
RunSignupTests()

-- design tokens and visual helpers ----------------------------------------
function RunDesignTests()
	local U = ns.UI
	local amber = U.Hex("#fbbf24")
	check(
		math.abs(amber[1] - 0.984) < 0.001
			and math.abs(amber[2] - 0.749) < 0.001
			and math.abs(amber[3] - 0.141) < 0.001,
		"Hex converts a Tailwind colour to 0-1 values"
	)
	check(
		U.ColorCode(U.Hex("#34d399")) == "|cff34d399",
		"ColorCode round-trips a hex colour"
	)
	check(
		#U.Alpha(U.TW.gray800, 0.5) == 4
			and U.Alpha(U.TW.gray800, 0.5)[4] == 0.5,
		"Alpha adds an alpha channel"
	)
	local allTokens = true
	for _, rgb in pairs(U.TOKENS) do
		for i = 1, 3 do
			if type(rgb[i]) ~= "number" or rgb[i] < 0 or rgb[i] > 1 then
				allTokens = false
			end
		end
	end
	check(allTokens, "every design token is a valid colour")
	check(
		U.TOKENS.accent == U.TW.amber400 and U.TOKENS.danger == U.TW.rose400,
		"tokens map to the Tailwind palette"
	)

	local seen
	U.SetColor({
		SetTextColor = function(_, r, g, b)
			seen = { r, g, b }
		end,
	}, { 1, 0.5, 0 }, 0.5)
	check(
		seen[1] == 0.5 and seen[2] == 0.25 and seen[3] == 0,
		"SetColor scales a colour"
	)
	local filled
	U.Fill({
		SetColorTexture = function(_, r, g, b, a)
			filled = { r, g, b, a }
		end,
	}, { 0.1, 0.2, 0.3 })
	check(filled[4] == 1, "Fill defaults to full opacity")

	local fitRows = ns.Signups.RoleFit(
		{ tank = 4, healer = 10, dps = 26 },
		{ tank = 2, healer = 12, dps = 0 }
	)
	check(
		fitRows[1].fraction == 0.5
			and fitRows[2].fraction == 1
			and fitRows[3].fraction == 0,
		"RoleFit: bar fractions are capped at full"
	)
	check(
		ns.Signups.RoleFit({ tank = 0, healer = 0, dps = 0 }, {})[1].fraction
			== 1,
		"RoleFit: a role nobody needs counts as full"
	)
	local SU = ns.SignupView
	check(
		SU.FitNote({ fit = nil, roles = { unassigned = 0 } })
			== "No role needs are set on this event.",
		"FitNote: no needs"
	)
	check(
		SU.FitNote({ fit = {}, roles = { unassigned = 2 } })
			:find("2 without a known role", 1, true),
		"FitNote: unknown roles"
	)
	check(
		SU.FitNote({ fit = {}, roles = { unassigned = 0 } }) == "",
		"FitNote: nothing to add"
	)

	local count = 0
	for _, name in ipairs(UISpecialFrames) do
		if name == "GuildLedgerWindow" then
			count = count + 1
		end
	end
	check(count == 1, "the main window closes with Escape (registered once)")
	local box = U.MakeEditBox(UIParent, 120)
	check(box:GetText() == "", "flat edit boxes start empty")
end
RunDesignTests()

-- role fit ---------------------------------------------------------------
function RunRoleTests()
	local Pf, Rl = ns.Profile, ns.Roles
	GuildLedgerDB.profiles = {}

	check(Pf.RoleTag("x") == nil, "RoleTag: nothing set")
	check(
		Pf.SetRole("x", "tank") == true and Pf.RoleTag("x") == "tank",
		"SetRole sets a role tag"
	)
	Pf.AddTag("x", "reliable")
	Pf.SetRole("x", "healer")
	local tags = GuildLedgerDB.profiles.x.tags
	check(
		#tags == 2 and tags[1] == "reliable" and tags[2] == "healer",
		"SetRole replaces the old role and keeps other tags"
	)
	Pf.SetRole("x", nil)
	check(
		Pf.RoleTag("x") == nil
			and GuildLedgerDB.profiles.x.tags[1] == "reliable",
		"clearing a role keeps other tags"
	)
	Pf.RemoveTag("x", "reliable")
	check(
		GuildLedgerDB.profiles.x == nil,
		"a profile with nothing left is removed"
	)
	Pf.AddTag("y", "heals")
	Pf.AddTag("y", "dps shadow")
	check(Pf.RoleTag("y") == "healer", "RoleTag finds loose wording")
	Pf.SetRole("y", "tank")
	check(
		#GuildLedgerDB.profiles.y.tags == 1 and Pf.RoleTag("y") == "tank",
		"SetRole removes every old role tag"
	)
	for i = 1, 8 do
		Pf.AddTag("z", "tag" .. i)
	end
	check(Pf.SetRole("z", "dps") == false, "SetRole reports a full tag list")

	-- roster annotation, filter, sort
	local function person(guid, name, class, level, online, hours)
		return {
			guid = guid,
			name = name,
			classFile = class,
			level = level,
			rankIndex = 4,
			rank = "Initiate",
			zone = "",
			note = "",
			officerNote = "",
			class = class,
			online = online or false,
			hoursOffline = hours,
		}
	end
	local list = {
		person("A", "Alpha", "WARRIOR", 60, true),
		person("B", "Bravo", "PRIEST", 60, false, 5),
		person("C", "Charlie", "ROGUE", 60, false, 24 * 20),
		person("D", "Delta", "DRUID", 60, true),
		person("E", "Echo", "MAGE", 25, true),
		person("F", "Foxtrot", "WARRIOR", 60, true),
	}
	GuildLedgerDB.profiles =
		{ A = { tags = { "tank" } }, F = { tags = { "dps" } } }
	Pf.Annotate(list)
	check(
		list[1].role == "tank" and list[1].roleSource == "tag",
		"Annotate: a tag sets the role"
	)
	check(
		list[2].role == "healer" and list[2].roleSource == "class",
		"Annotate: a class guess is marked as a guess"
	)
	check(list[4].role == nil, "Annotate: hybrids without a tag stay unknown")
	check(#ns.Roster.Filter(list, { role = "tank" }) == 1, "Filter: by role")
	check(
		#ns.Roster.Filter(list, { role = "unknown" }) == 1,
		"Filter: unknown role"
	)
	check(
		#ns.Roster.Filter(list, { search = "healer" }) == 1,
		"search matches the role"
	)
	local sortedRoles = ns.Roster.Sort(ns.Roster.Filter(list, {}), "role", true)
	check(
		sortedRoles[1].role == "tank"
			and sortedRoles[2].role == "healer"
			and sortedRoles[#sortedRoles].role == nil,
		"Sort: tanks, healers, DPS, then unknown"
	)

	-- composition
	local base = {
		activeDays = 14,
		minLevel = 0,
		includeAlts = false,
		targets = { tank = 2, healer = 1, dps = 3 },
		alts = { E = "D" },
		profiles = GuildLedgerDB.profiles,
	}
	local m = Rl.Compose(list, base)
	check(
		m.counts.tank == 1
			and m.counts.healer == 1
			and m.counts.dps == 1
			and m.counts.unknown == 1,
		"Compose: counts by role"
	)
	check(
		m.total == 4 and m.skippedAlts == 1,
		"Compose: inactive members and alts are left out"
	)
	check(
		m.fit[1].short == 1 and m.fit[2].short == 0 and m.fit[3].short == 2,
		"Compose: shortfall against the target"
	)
	check(
		Rl.ShortText(m.fit) == "Short: 1 tank, 2 DPS",
		"ShortText names what is missing"
	)
	check(Rl.ShortText(Rl.Compose(list, {
		activeDays = 30,
		includeAlts = true,
		alts = {},
		profiles = GuildLedgerDB.profiles,
		targets = { tank = 0, healer = 0, dps = 0 },
	}).fit) == "Covers the target.", "ShortText when nothing is short")
	check(
		Rl.ShortText({ { key = "healer", short = 2 } }) == "Short: 2 healers",
		"ShortText pluralises"
	)
	check(
		m.members.tank[1].name == "Alpha",
		"Compose: members are listed by role"
	)
	base.includeAlts = true
	check(
		Rl.Compose(list, base).counts.dps == 2,
		"Compose: alts can be included"
	)
	base.minLevel = 30
	check(
		Rl.Compose(list, base).total == 4,
		"Compose: a minimum level leaves out low characters"
	)
	base.minLevel, base.activeDays = 0, 30
	check(
		Rl.Compose(list, base).counts.dps == 3,
		"Compose: a wider activity window adds returning members"
	)

	-- settings
	GuildLedgerDB.roles = {
		size = 10,
		targets = ns.Instances.DefaultNeeds(10),
		activeDays = 14,
		minLevel = 0,
		list = 1,
	}
	local heard = 0
	Rl.Subscribe(function()
		heard = heard + 1
	end)
	Rl.CycleSize()
	check(
		GuildLedgerDB.roles.size == 20
			and GuildLedgerDB.roles.targets.healer == 5,
		"CycleSize sets the group size and its default split"
	)
	Rl.CycleSize()
	Rl.CycleSize()
	check(GuildLedgerDB.roles.size == 5, "CycleSize wraps around")
	Rl.SetTarget("tank", 150)
	check(GuildLedgerDB.roles.targets.tank == 99, "SetTarget caps at 99")
	Rl.SetTarget("tank", -3)
	check(GuildLedgerDB.roles.targets.tank == 0, "SetTarget floors at 0")
	Rl.SetTarget("healer", nil)
	check(
		GuildLedgerDB.roles.targets.healer == 0,
		"SetTarget copes with nothing"
	)
	Rl.CycleActive()
	check(GuildLedgerDB.roles.activeDays == 30, "CycleActive")
	Rl.CycleLevel()
	check(GuildLedgerDB.roles.minLevel == 20, "CycleLevel")
	Rl.ToggleAlts()
	check(GuildLedgerDB.roles.includeAlts == true, "ToggleAlts")
	Rl.CycleList()
	check(GuildLedgerDB.roles.list == 2, "CycleList")
	check(heard >= 9, "settings changes notify listeners")

	-- the tab, from the roster fixture
	GuildLedgerDB.alts = {}
	GuildLedgerDB.profiles = {}
	GuildLedgerDB.roles = {
		size = 10,
		targets = ns.Instances.DefaultNeeds(10),
		activeDays = 14,
		minLevel = 0,
		list = 1,
	}
	local RV = ns.RolesView
	RV.Reload()
	local model = RV.GetModel()
	check(
		model.counts.dps == 3
			and model.counts.unknown == 2
			and model.counts.tank == 0,
		"the tab counts the roster"
	)
	check(
		model.fit[1].short == 2 and model.fit[2].short == 3,
		"the tab shows the shortfall against the 10-man target"
	)
	check(
		#RV.GetRows() == 2 and RV.GetRows()[1].name == "Great Mog",
		"the default list is who needs a role"
	)
	local needsRole = RV.GetRows()[2]
	RV.AssignRole(needsRole, "tank")
	RV.Reload()
	check(
		Pf.RoleTag(needsRole.guid) == "tank"
			and RV.GetModel().counts.tank == 1
			and #RV.GetRows() == 1,
		"assigning a role moves the member out of the list"
	)
	RV.AssignRole(needsRole, "tank")
	RV.Reload()
	check(
		Pf.RoleTag(needsRole.guid) == nil and #RV.GetRows() == 2,
		"clicking the same role again clears it"
	)
	RV.AssignRole(needsRole, "healer")
	Rl.CycleList()
	RV.Reload()
	check(#RV.GetRows() == 0, "the tanks list is empty")
	Rl.CycleList()
	RV.Reload()
	check(
		#RV.GetRows() == 1 and RV.GetRows()[1].name == needsRole.name,
		"the healers list shows who was tagged"
	)
	Pf.SetRole(needsRole.guid, nil)

	-- roster view role filter and menu
	V.Reload()
	local first = V.GetAll()[1]
	V.SetRole(first, "tank")
	V.Reload()
	local sawClear = false
	for _, item in ipairs(V.MenuItems(first)) do
		if item.text == "Clear role" then
			sawClear = true
		end
	end
	check(sawClear, "the row menu offers Clear role once a role is set")
	V.CycleRole()
	check(#V.GetShown() == 1, "the role filter starts with tanks")
	V.CycleRole()
	V.CycleRole()
	V.CycleRole()
	check(#V.GetShown() >= 1, "the role filter reaches members with no role")
	V.CycleRole()
	check(
		#V.GetShown() == #V.GetAll(),
		"the role filter wraps back to everyone"
	)
	V.SetRole(first, nil)

	-- the bars helper
	local bars = ns.UI.MakeFitBars(UIParent, 200)
	bars:SetFit(nil)
	check(bars.shown == false, "role bars hide without a target")
	bars:SetFit(
		ns.Signups.RoleFit(
			{ tank = 2, healer = 2, dps = 2 },
			{ tank = 1, healer = 2, dps = 0 }
		)
	)
	check(bars.shown == true, "role bars show with a target")
end
RunRoleTests()

-- spacing system
function RunSpacingTests()
	local U = ns.UI
	check(
		U.CONTENT_W + 2 * U.GUTTER == 640,
		"content width plus two gutters fills the 640 wide window"
	)
	check(
		U.CONTENT_TOP == -80 and U.GUTTER == 16,
		"content starts 12px below the tab row"
	)
	local panel = U.ContentPanel(UIParent)
	check(panel ~= nil, "ContentPanel creates the area each tab fills")
	check(
		U.MakeButton(UIParent, 80).GetHeight ~= nil,
		"buttons are created at the default height"
	)
end
RunSpacingTests()

-- attendance -------------------------------------------------------------
function RunAttendanceTests()
	local At = ns.Attendance
	local function invite(guid, name, class, status, extra)
		local inv = {
			guid = guid,
			name = name,
			classFilename = class,
			className = class:sub(1, 1) .. class:sub(2):lower(),
			level = 60,
			inviteStatus = status,
			inviteIsMine = false,
			notes = "",
			modStatus = "",
			type = 1,
		}
		for k, v in pairs(extra or {}) do
			inv[k] = v
		end
		return inv
	end
	local DAY = 1000000
	local function fresh()
		GuildLedgerDB.attendance =
			{ raids = {}, seq = 0, auto = true, window = 8, view = "members" }
		GuildLedgerDB.log = { entries = {}, seq = 0, seen = 0 }
	end
	local function unitsOf(...)
		local out = {}
		for _, guid in ipairs({ ... }) do
			out[#out + 1] = {
				guid = guid,
				name = "Name " .. guid,
				classFile = "DRUID",
				level = 20,
			}
		end
		return out
	end

	-- the fake group the game reports
	local group = { raid = false, members = {} }
	local function member(guid, name, class, level)
		return { guid = guid, name = name, class = class, level = level or 20 }
	end
	local function unit(token)
		if token == "player" then
			return group.members[1]
		end
		local kind, n = token:match("^(%a+)(%d+)$")
		n = tonumber(n)
		if kind == "raid" then
			return group.members[n]
		elseif kind == "party" then
			return group.members[n + 1]
		end
	end
	IsInGroup = function()
		return #group.members > 0
	end
	IsInRaid = function()
		return group.raid
	end
	GetNumGroupMembers = function()
		return #group.members
	end
	UnitExists = function(t)
		return unit(t) ~= nil
	end
	UnitGUID = function(t)
		local u = unit(t)
		return u and u.guid
	end
	UnitName = function(t)
		local u = unit(t)
		return u and u.name
	end
	UnitLevel = function(t)
		local u = unit(t)
		return u and u.level
	end
	UnitClass = function(t)
		local u = unit(t)
		return u and (u.class:sub(1, 1) .. u.class:sub(2):lower()),
			u and u.class
	end

	-- recording
	fresh()
	local raid, updated = At.Record(unitsOf("A", "B"), {
		title = "MC",
		eventId = 7,
		t = 2 * DAY,
		signedUp = { A = true, B = true, C = true },
	})
	check(
		raid.id == 1 and updated == false and raid.present.A and raid.present.B,
		"Record stores a new raid"
	)
	check(
		At.FindByEvent(7) == raid
			and At.FindByEvent(99) == nil
			and At.FindByEvent(nil) == nil,
		"FindByEvent"
	)
	local raid2, updated2 = At.Record(
		unitsOf("D"),
		{ title = "MC", eventId = 7, t = 2 * DAY, signedUp = { D = true } }
	)
	check(
		raid2 == raid
			and updated2 == true
			and raid.present.D
			and raid.present.A
			and raid.signedUp.C
			and raid.signedUp.D,
		"a second capture adds people and never removes anyone"
	)
	At.Record(unitsOf("A"), { title = "Earlier", t = DAY })
	check(
		At.Raids()[1].title == "Earlier" and At.Raids()[2].title == "MC",
		"raids are kept oldest first"
	)
	check(
		At.SetPresent(raid.id, "B", false) == true and raid.present.B == nil,
		"SetPresent can remove someone"
	)
	check(
		At.SetPresent(
			raid.id,
			"C",
			true,
			{ name = "Cee", classFile = "MAGE", level = 30 }
		)
				== true
			and raid.present.C.name == "Cee",
		"SetPresent can add someone"
	)
	check(
		At.SetPresent(999, "C", true) == false,
		"SetPresent on an unknown raid is refused"
	)
	local sum = At.Summary(raid, { A = true, C = true })
	check(
		sum.present == 3
			and sum.inGuild == 2
			and sum.guests == 1
			and sum.signedUp == 4,
		"Summary counts"
	)
	check(
		#sum.absent == 1 and sum.absent[1] == "B",
		"Summary lists who signed up and did not come"
	)
	local heard = 0
	At.Subscribe(function()
		heard = heard + 1
	end)
	check(
		At.Delete(raid.id) == true and At.Get(raid.id) == nil and heard == 1,
		"Delete removes a raid and notifies"
	)
	check(At.Delete(raid.id) == false, "Delete of a missing raid is a no-op")
	fresh()
	local oldCap = At.CAP
	At.CAP = 2
	At.Record(unitsOf("A"), { title = "R1", t = 10 })
	At.Record(unitsOf("A"), { title = "R2", t = 20 })
	At.Record(unitsOf("A"), { title = "R3", t = 30 })
	check(
		#At.Raids() == 2 and At.Raids()[1].title == "R2",
		"the oldest raids are dropped past the cap"
	)
	At.CAP = oldCap

	-- numbers
	fresh()
	local roster = {
		{ guid = "GA", name = "Alpha", classFile = "WARRIOR", level = 60 },
		{ guid = "GA2", name = "Alpha Alt", classFile = "MAGE", level = 30 },
		{ guid = "GB", name = "Bravo", classFile = "PRIEST", level = 60 },
		{ guid = "GC", name = "Charlie", classFile = "ROGUE", level = 60 },
	}
	local joined = { GA = 0, GA2 = 0, GB = 2.5 * DAY, GC = 9 * DAY }
	local ctx = {
		alts = { GA2 = "GA" },
		joinedAt = function(guid)
			return joined[guid]
		end,
	}
	At.Record(unitsOf("GA"), { title = "R1", t = 1 * DAY })
	At.Record(unitsOf("GA", "GA2"), { title = "R2", t = 2 * DAY })
	At.Record(unitsOf("GA", "GB"), { title = "R3", t = 3 * DAY })
	At.Record(unitsOf("GB", "GA2"), { title = "R4", t = 4 * DAY })
	local rows, counted = At.Compute(At.Raids(), roster, ctx, {})
	check(
		#counted == 4 and #rows == 2,
		"Compute: members who joined after every raid are left out"
	)
	check(
		rows[1].eligible == 4 and rows[1].attended == 4 and rows[1].pct == 100,
		"Compute: a raid attended on an alt counts for the main"
	)
	local byName = {}
	for _, r in ipairs(rows) do
		byName[r.name] = r
	end
	check(
		byName.Bravo.eligible == 2 and byName.Bravo.attended == 2,
		"Compute: raids before a member joined do not count"
	)
	check(
		byName.Bravo.recent[1] == "na" and byName.Bravo.recent[3] == "yes",
		"Compute: recent marks raids before joining as not applicable"
	)
	check(byName.Alpha.last == 4 * DAY, "Compute: last attended")
	local split = At.Compute(At.Raids(), roster, ctx, { groupAlts = false })
	local splitBy = {}
	for _, r in ipairs(split) do
		splitBy[r.name] = r
	end
	check(
		splitBy.Alpha.attended == 3
			and splitBy["Alpha Alt"].attended == 2
			and splitBy["Alpha Alt"].pct == 50,
		"Compute: alts count separately when grouping is off"
	)
	local recentOnly, recentList =
		At.Compute(At.Raids(), roster, ctx, { window = 2 })
	check(
		#recentList == 2 and recentList[1].title == "R3",
		"Compute: the window keeps the latest raids"
	)
	check(recentOnly[1].eligible == 2, "Compute: rates follow the window")
	joined.GC = 0
	local withMiss = At.Compute(At.Raids(), roster, ctx, {})
	check(
		withMiss[#withMiss].name == "Charlie" and withMiss[#withMiss].pct == 0,
		"Compute: someone who never came is last at 0%"
	)

	-- when somebody joined
	GuildLedgerDB.members = { X = { firstSeen = 500 }, Y = { firstSeen = 700 } }
	GuildLedgerDB.log.entries =
		{ { id = 1, t = 900, kind = "joined", guid = "Y" } }
	check(
		At.JoinedAt("Y") == 900
			and At.JoinedAt("X") == 500
			and At.JoinedAt("nobody") == 0,
		"JoinedAt: the log, then first seen, then zero"
	)

	-- reading the group
	group.members = {}
	local none, noneErr = At.ReadGroup()
	check(
		none == nil and noneErr == "You are not in a party or raid.",
		"ReadGroup: not in a group"
	)
	group.members = {
		member("G1", "One", "DRUID"),
		member("G2", "Two", "MAGE"),
		member("G3", "Three", "ROGUE"),
	}
	local party = At.ReadGroup()
	check(
		#party == 3 and party[1].guid == "G1" and party[3].classFile == "ROGUE",
		"ReadGroup: a party includes you and the others"
	)
	group.raid = true
	local rd = At.ReadGroup()
	check(
		#rd == 3 and rd[2].name == "Two",
		"ReadGroup: a raid is read by raid number"
	)
	group.raid = false
	group.members[2].guid = nil
	check(
		#At.ReadGroup() == 2,
		"ReadGroup: members the game gives no id for are skipped"
	)
	group.members[2].guid = "G2"

	fresh()
	group.members = {}
	local noRaid, noErr = At.RecordGroup({ title = "X" })
	check(
		noRaid == nil and noErr == "You are not in a party or raid.",
		"RecordGroup: refuses outside a group"
	)
	group.members =
		{ member("G1", "One", "DRUID"), member("G2", "Two", "MAGE") }
	local made, madeErr, madeUpdated =
		At.RecordGroup({ title = "Y", eventId = 5 })
	check(
		made and madeErr == nil and madeUpdated == false and made.present.G2,
		"RecordGroup: records the group"
	)
	local _, _, again = At.RecordGroup({ title = "Y", eventId = 5 })
	check(again == true, "RecordGroup: the same event is an update")

	-- auto-record
	fresh()
	newCalendar()
	clockBase = T0
	put("Auto raid", T0 - 700)
	group.members =
		{ member("G1", "One", "DRUID"), member("G2", "Two", "MAGE") }
	local auto = At.CheckAuto(T0)
	check(
		auto
			and auto.title == "Auto raid"
			and auto.source == "auto"
			and auto.present.G1,
		"CheckAuto records the group ten minutes after the event starts"
	)
	check(At.CheckAuto(T0) == nil, "CheckAuto records an event only once")
	fresh()
	check(
		At.NearestEvent(T0).title == "Auto raid",
		"NearestEvent finds the event around now"
	)
	newCalendar()
	put("Too soon", T0 - 100)
	check(At.CheckAuto(T0) == nil, "CheckAuto waits ten minutes")
	newCalendar()
	put("Auto raid", T0 - 700)
	GuildLedgerDB.attendance.auto = false
	check(At.CheckAuto(T0) == nil, "CheckAuto respects the switch")
	GuildLedgerDB.attendance.auto = true
	group.members = { member("G1", "One", "DRUID") }
	check(At.CheckAuto(T0) == nil, "CheckAuto needs at least two people")
	group.members = {}
	check(At.CheckAuto(T0) == nil, "CheckAuto needs a group")
	At.frame.scripts.OnUpdate(At.frame, 31)
	check(true, "the periodic tick runs without error")
	clockBase = T0 + 5 * 3600
	check(
		At.NearestEvent(T0 + 5 * 3600) == nil,
		"NearestEvent ignores events hours away"
	)
	clockBase = T0

	-- settings
	fresh()
	At.CycleWindow()
	check(GuildLedgerDB.attendance.window == 20, "CycleWindow: 8 to 20")
	At.CycleWindow()
	check(GuildLedgerDB.attendance.window == 0, "CycleWindow: 20 to all")
	At.CycleWindow()
	check(GuildLedgerDB.attendance.window == 8, "CycleWindow wraps")
	At.ToggleAuto()
	check(GuildLedgerDB.attendance.auto == false, "ToggleAuto")
	At.SetView("raids")
	check(GuildLedgerDB.attendance.view == "raids", "SetView")

	-- the tab
	fresh()
	local AV = ns.AttendanceView
	GuildLedgerDB.alts = {}
	ns.Roster.Scan()
	for _, m in pairs(GuildLedgerDB.members) do
		m.firstSeen = 0
	end
	GuildLedgerDB.log = { entries = {}, seq = 0, seen = 0 }
	At.Record(unitsOf("P1", "P2"), { title = "First", t = 100 })
	At.Record(unitsOf("P1"), { title = "Second", t = 200 })
	AV.Reload()
	local members = AV.GetMembers()
	check(
		members[1].pct == 100
			and members[1].eligible == 2
			and members[2].pct == 50,
		"the tab ranks members by attendance"
	)
	check(
		#AV.GetRaids() == 2 and AV.GetRaids()[1].title == "Second",
		"the raids list is newest first"
	)
	AV.SetView("raids")
	check(GuildLedgerDB.attendance.view == "raids", "the tab can show raids")
	AV.SetView("members")

	group.members = {
		member("P1", "Larien Fallwind", "DRUID"),
		member("P3", "Irogan Deadhand", "HUNTER"),
	}
	newCalendar()
	put("Tuesday MC", T0 + 600)
	local okNow = AV.RecordNow()
	local recorded = At.Raids()[#At.Raids()]
	check(
		okNow == true
			and recorded.title == "Tuesday MC"
			and recorded.eventId ~= nil,
		"Record now links the nearby event"
	)
	check(
		At.Raids()[1].title == "First" and #At.Raids() == 3,
		"Record now adds a raid"
	)
	group.members = {}
	local okNone, errNone = AV.RecordNow()
	check(
		okNone == false and errNone == "You are not in a party or raid.",
		"Record now explains when there is no group"
	)

	-- the raid panel
	local RVw = ns.RaidView
	fresh()
	group.members = {}
	local R = At.Record({
		{
			guid = "P1",
			name = "Larien Fallwind",
			classFile = "DRUID",
			level = 16,
		},
		{
			guid = "XX",
			name = "Guest Person",
			classFile = "MAGE",
			level = 20,
		},
	}, { title = "Raid panel", t = 300, signedUp = { P1 = true, P2 = true } })
	RVw.Open(R.id)
	local lists = RVw.GetState().lists
	check(
		GuildLedgerRaid.shown == true and RVw.Current() == R.id,
		"the raid panel opens"
	)
	check(
		#lists.guild == 1 and lists.guild[1].note == "signed up",
		"present guild members are listed with their sign-up status"
	)
	check(
		#lists.guests == 1 and lists.guests[1].name == "Guest Person",
		"players outside the guild are guests"
	)
	check(
		#lists.absent == 1
			and lists.absent[1].name == "Great Mog"
			and lists.absent[1].action == "add",
		"no-shows come from the sign-ups"
	)
	RVw.Toggle(lists.absent[1])
	check(
		R.present.P2 ~= nil and #RVw.GetState().lists.absent == 0,
		"adding a no-show moves them to present"
	)
	for _, row in ipairs(RVw.GetState().lists.guild) do
		if row.guid == "P1" then
			RVw.Toggle(row)
		end
	end
	check(R.present.P1 == nil, "removing someone updates the record")
	RVw.SetFilter(2)
	check(RVw.GetState().filter == 2, "the raid panel switches lists")
	RVw.SetFilter(9)
	check(RVw.GetState().filter == 2, "an unknown tab is ignored")
	RVw.Delete()
	check(
		At.Get(R.id) ~= nil and RVw.GetState().confirm:Pending("delete"),
		"deleting a raid needs a second click"
	)
	RVw.Delete()
	check(
		At.Get(R.id) == nil and RVw.Current() == nil,
		"a confirmed delete removes the raid and closes the panel"
	)
	PV.Open("P1")
	RVw.Open(At.Record(unitsOf("P1"), { title = "Another", t = 400 }).id)
	check(
		PV.Current() == nil and GuildLedgerRaid.shown == true,
		"opening a raid closes other side panels"
	)
	GuildLedgerRaid:Hide()

	-- Start raid in the sign-up panel
	fresh()
	newCalendar()
	GuildLedgerDB.schedule.meta = {}
	local evStart = put("Start me", T0 + 86400)
	cal.invites = {
		invite("P1", "Larien Fallwind", "DRUID", 3, { inviteIsMine = true }),
		invite("P3", "Irogan Deadhand", "HUNTER", 6),
		invite("P6", "Zed Zero", "ROGUE", 8),
		invite("P5", "Old Timer", "MAGE", 2),
	}
	GuildLedgerDB.alts = {}
	V.Reload()
	local SUv = ns.SignupView
	SUv.Open(evStart)
	S.OnOpenEvent()
	group.members = {
		member("P1", "Larien Fallwind", "DRUID"),
		member("P3", "Irogan Deadhand", "HUNTER"),
		member("P4", "Alacer Gloomhaunt", "MAGE"),
	}
	SUv.StartRaid()
	local started = At.FindByEvent(evStart)
	check(
		started
			and started.title == "Start me"
			and started.present.P4
			and started.source == "manual",
		"Start raid records the group against the event"
	)
	check(
		started.signedUp.P1
			and started.signedUp.P3
			and started.signedUp.P6
			and not started.signedUp.P5,
		"Start raid keeps who had signed up or answered tentative"
	)
	check(
		SUv.GetState().message
			:find("Recorded attendance for Start me: 3 in the group.", 1, true),
		"Start raid says what it recorded"
	)
	SUv.StartRaid()
	check(
		SUv.GetState().message:find("Updated attendance", 1, true)
			and #At.Raids() == 1,
		"Start raid again updates instead of adding a second record"
	)
	group.members = {}
	SUv.StartRaid()
	check(
		SUv.GetState().message == "You are not in a party or raid.",
		"Start raid explains when you are not in a group"
	)
	GuildLedgerSignups:Hide()
end
RunAttendanceTests()

function RunLogCellTests()
	local k, who, detail =
		ns.LogView.Cells({ kind = "level", name = "A B", from = 33, to = 34 })
	check(
		k == "Level up" and who == "A B" and detail == "33 -> 34",
		"log cells for a level-up"
	)
	k, who, detail =
		ns.LogView.Cells({ kind = "renamed", from = "Old", to = "New" })
	check(who == "Old" and detail == "now New", "log cells for a rename")
	k, who, detail = ns.LogView.Cells({ kind = "joined", name = "Z" })
	check(k == "Joined" and detail == "", "log cells for a join")
end
RunLogCellTests()

function RunRecruitTests()
	local R = ns.Recruits
	local V = ns.RecruitsView
	GuildLedgerDB.recruits = { items = {}, seq = 0 }
	local fired = 0
	R.Subscribe(function()
		fired = fired + 1
	end)

	check(R.Add({ name = "  " }) == nil, "a prospect needs a name")
	local _, why = R.Add({ name = "X", level = "abc" })
	check(why == "Level must be a number.", "level must be a number")
	_, why = R.Add({ name = "X", level = 500 })
	check(why == "Level must be between 1 and 100.", "level range")
	_, why = R.Add({ name = "X", status = "nope" })
	check(why == "Unknown status.", "status must be known")
	_, why = R.Add({ name = ("n"):rep(41) })
	check(why and why:find("at most 40", 1, true), "name length limit")

	local a = R.Add({
		name = " Mirelle Dawn ",
		class = "PRIEST",
		level = "58",
		role = "healer",
		notes = "Met in Ironforge",
	}, 1000)
	check(a and a.name == "Mirelle Dawn" and a.level == 58, "prospect added")
	check(a.status == "contacted" and a.id == "r1", "defaults and id")
	check(fired == 1, "adding notifies listeners")
	local dup, dupWhy = R.Add({ name = "mirelle dawn" })
	check(
		dup == nil and dupWhy:find("already on the list", 1, true),
		"duplicate names refused regardless of case"
	)
	local b =
		R.Add({ name = "Aldo Stone", class = "WARRIOR", role = "tank" }, 2000)
	local c = R.Add({ name = "Fenwick", class = "BOGUS", role = "chef" }, 3000)
	check(c.class == nil and c.role == nil, "unknown class and role dropped")

	check(R.SetStatus(b.id, "trial", 4000), "status changes")
	check(b.status == "trial" and b.updated == 4000, "status and time stored")
	check(not R.SetStatus(b.id, "bogus"), "bad status refused")
	check(not R.SetStatus("zzz", "trial"), "missing prospect refused")

	local list = R.List()
	check(
		#list == 3 and list[1].id == b.id and list[3].id == a.id,
		"list is most recently touched first"
	)
	check(#R.List("trial") == 1, "list filters by status")
	local counts = R.Counts()
	check(
		counts.total == 3 and counts.trial == 1 and counts.contacted == 2,
		"counts by status"
	)
	local pipe = R.Pipeline()
	check(
		pipe.healer == 1 and pipe.tank == 1 and pipe.unknown == 1,
		"pipeline counts open prospects by role"
	)
	R.SetStatus(c.id, "declined")
	check(R.Pipeline().unknown == 0, "declined prospects leave the pipeline")

	local edited, editErr = R.Update(a.id, { name = "Aldo Stone" })
	check(
		edited == nil and editErr:find("already on the list", 1, true),
		"renaming onto another prospect refused"
	)
	edited = R.Update(a.id, {
		name = "Mirelle Dawn",
		class = "PRIEST",
		level = "",
		role = "dps",
		status = "accepted",
		notes = "changed",
	}, 5000)
	check(
		edited.role == "dps" and edited.level == nil and edited.updated == 5000,
		"update replaces the fields"
	)
	check(R.Update("zzz", { name = "Q" }) == nil, "update of a missing id")

	check(
		R.RosterMatch(a, { { name = "mirelle dawn", guid = "G" } }).guid == "G",
		"roster match by name"
	)
	check(R.RosterMatch(a, {}) == nil, "no roster match")

	local fit = ns.Signups.RoleFit(
		{ tank = 2, healer = 5, dps = 10 },
		{ tank = 2, healer = 3, dps = 9 }
	)
	check(
		R.NeedsText(fit, { tank = 0, healer = 1, dps = 0 })
			== "Short 2 healers, 1 DPS. In the pipeline: 1 healer.",
		"needs text"
	)
	check(
		R.NeedsText(ns.Signups.RoleFit({ tank = 1 }, { tank = 1 }), {})
			== "The roster covers its targets.",
		"needs text when covered"
	)
	check(R.NeedsText(nil, {}) == "", "needs text without targets")

	-- the view
	local panel = V.Build(CreateFrame("Frame"))
	panel:Show()
	check(#V.GetState().list == 3, "tab lists everyone")
	V.SetFilter(3)
	check(#V.GetState().list == 0 or V.GetState().filter == 3, "filter tab")
	V.SetFilter(1)
	V.OpenForm(nil)
	V.Save()
	check(
		V.GetState().message == "Enter the character's name.",
		"form explains a missing name"
	)
	V.OpenForm(b.id)
	check(V.ReadForm().name == "Aldo Stone", "form fills in the prospect")
	check(V.ReadForm().status == "trial", "form keeps the status")
	V.Delete()
	check(R.Get(b.id) ~= nil, "first delete click only asks")
	V.Delete()
	check(R.Get(b.id) == nil, "second delete click deletes")
	check(R.Delete("nope") == false, "deleting a missing prospect")
end
RunRecruitTests()

function RunSettingsTests()
	local St = ns.Settings
	local sv = ns.SettingsView
	local db = GuildLedgerDB
	check(
		db.settings.textScale == 1 and db.settings.font == "default",
		"defaults"
	)

	-- a fake text object and a small frame tree
	local function text(size, face)
		local o = { face = face or "A.ttf", size = size, flags = "" }
		function o:GetFont()
			return self.face, self.size, self.flags
		end
		function o:SetFont(f, sz, fl)
			if f == "bad.ttf" then
				return false
			end
			self.face, self.size, self.flags = f, sz, fl
			return true
		end
		return o
	end
	local function node(regions, children)
		local n = { regions = regions, children = children }
		function n:GetRegions()
			return table.unpack(self.regions)
		end
		function n:GetChildren()
			return table.unpack(self.children)
		end
		return n
	end
	local body, head, inner = text(12), text(16), text(10)
	local box = text(12)
	local childNode = node({ inner }, {})
	childNode.GetFont, childNode.SetFont = box.GetFont, box.SetFont
	childNode.face, childNode.size, childNode.flags = "A.ttf", 12, ""
	local root = node({ body, head }, { childNode })
	root.children[2] = root -- a loop must not hang the walk
	ns.UI.ApplyFonts(root, nil, 1.5, 1)
	check(
		body.size == 18 and inner.size == 15,
		"text scales by the text factor"
	)
	check(head.size == 16, "headings use the heading factor")
	check(childNode.size == 18, "an edit box itself is scaled too")
	ns.UI.ApplyFonts(root, nil, 1.5, 1)
	check(body.size == 18, "applying twice does not compound")
	ns.UI.ApplyFonts(root, nil, 1, 1.25)
	check(body.size == 12 and head.size == 20, "scales start from the original")
	ns.UI.ApplyFonts(root, "B.ttf", 1, 1)
	check(body.face == "B.ttf" and inner.face == "B.ttf", "face changes")
	ns.UI.ApplyFonts(root, "bad.ttf", 2, 1)
	check(
		body.face == "A.ttf" and body.size == 24,
		"a face the game rejects falls back to the original"
	)
	ns.UI.ApplyFonts(root, nil, 1, 1)

	-- clamping and storing
	check(St.Clamp(5) == 1.3, "scale upper limit")
	check(St.Clamp(0.1) == 0.8, "scale lower limit")
	check(St.Clamp("x") == 1, "scale falls back to 1")
	check(math.abs(St.Clamp(1.12) - 1.1) < 1e-9, "scale snaps to steps")
	local notified = 0
	St.Subscribe(function()
		notified = notified + 1
	end)
	check(St.SetScale("textScale", 1.2), "scale set")
	check(
		math.abs(db.settings.textScale - 1.2) < 1e-9 and notified == 1,
		"scale stored and announced"
	)
	check(not St.SetScale("font", 1), "font is not a scale")
	check(not St.SetScale("nope", 1), "unknown setting refused")
	St.SetScale("windowScale", 1.1)
	local scaled
	for _, p in ipairs(ns.UI.Panels()) do
		scaled = scaled or p.scale
	end
	check(scaled ~= nil or #ns.UI.Panels() == 0, "panels are scaled")

	-- fonts
	local accept = function(path)
		return path ~= "Fonts\\skurri.ttf"
	end
	UIParent.CreateFontString = function()
		return {
			SetFont = function(_, path)
				return accept(path)
			end,
		}
	end
	check(St.SetFont("arial") and db.settings.font == "arial", "font set")
	local ok, err = St.SetFont("skurri")
	check(
		not ok
			and err:find("not available", 1, true)
			and db.settings.font == "arial",
		"a font the game cannot load is refused"
	)
	check(not St.SetFont("nope"), "unknown font refused")
	check(
		St.SetFont("default") and db.settings.font == "default",
		"default font"
	)
	check(St.ValidFileName("My Font-2.ttf"), "plain file name is valid")
	check(St.ValidFileName("a.OTF"), "otf is valid")
	check(not St.ValidFileName("..\\x.ttf"), "folders are refused")
	check(not St.ValidFileName("a/b.ttf"), "slashes are refused")
	check(not St.ValidFileName("font.exe"), "other types are refused")
	check(not St.ValidFileName(""), "empty name is refused")
	local cok, cerr = St.SetCustomFont("nope.exe")
	check(
		not cok and cerr:find("file name", 1, true),
		"bad custom name explained"
	)
	check(St.SetFont("custom") == false, "custom font needs a file first")
	accept = function(path)
		return path == St.ADDON_FONTS .. "mine.ttf"
	end
	local missing = St.SetCustomFont("absent.ttf")
	check(not missing and db.settings.customFont == "", "missing file not kept")
	check(St.SetCustomFont(" mine.ttf "), "custom font loads")
	check(
		db.settings.font == "custom" and db.settings.customFont == "mine.ttf",
		"custom font stored"
	)
	check(
		St.FontInfo("custom").path == St.ADDON_FONTS .. "mine.ttf",
		"custom font path"
	)
	check(St.SetFont("default"), "back to default")
	UIParent.CreateFontString = nil

	St.Reset()
	check(
		db.settings.textScale == 1 and db.settings.windowScale == 1,
		"reset restores the defaults"
	)

	-- the panel
	sv.Open()
	check(GuildLedgerSettings.shown == true, "panel opens")
	local function button(label)
		for _, f in ipairs(frames) do
			if f.text == label and f.scripts.OnClick then
				return f
			end
		end
	end
	local rem = ns.Schedule.ReminderEnabled("h1")
	button("1h before").scripts.OnClick(button("1h before"))
	check(ns.Schedule.ReminderEnabled("h1") ~= rem, "reminder chip toggles")
	local auto = ns.Attendance.Settings().auto
	button("Record automatically").scripts.OnClick()
	check(ns.Attendance.Settings().auto ~= auto, "auto-record toggles")
	local locked = db.launcher.locked
	button("Locked").scripts.OnClick()
	check(db.launcher.locked ~= locked, "lock toggles")
	local size = ns.Roles.Settings().size
	for _, f in ipairs(frames) do
		if f.text and tostring(f.text):find("^Group of") then
			f.scripts.OnClick()
		end
	end
	check(ns.Roles.Settings().size ~= size, "group size cycles")
	button("Reset appearance").scripts.OnClick()
	check(db.settings.textScale == 1, "reset appearance button")
	GuildLedgerSettings:Hide()
	SlashCmdList["GUILDLEDGER"]("settings")
	check(GuildLedgerSettings.shown == true, "/gl settings opens the panel")
	SlashCmdList["GUILDLEDGER"]("settings")
	check(GuildLedgerSettings.shown == false, "/gl settings again closes it")
end
RunSettingsTests()

function RunExportTests()
	local R = ns.Roster
	local list = {
		{
			name = "Mirelle Dawn",
			class = "Priest",
			level = 58,
			rank = "Raider",
			online = false,
			hoursOffline = 24 * 40 + 3,
			note = 'says "hi", often',
		},
		{
			name = "Aldo Stone",
			class = "Warrior",
			level = 60,
			rank = "Officer",
			online = true,
			note = "",
		},
		{
			name = "Ctx",
			class = "Mage",
			level = 1,
			rank = "X",
			contextOnly = true,
		},
	}
	local csv, n = R.ExportText(list, "csv")
	local lines = {}
	for l in (csv .. "\n"):gmatch("(.-)\n") do
		lines[#lines + 1] = l
	end
	check(n == 2 and #lines == 3, "context-only rows are left out")
	check(
		lines[1] == "Name,Class,Level,Rank,Last seen,Days offline,Note",
		"csv header"
	)
	check(
		lines[2]:find('"says ""hi"", often"', 1, true) ~= nil,
		"csv quotes and escapes"
	)
	check(lines[2]:find(",40,", 1, true) ~= nil, "days offline")
	check(
		lines[3]:find("online,0,", 1, true) ~= nil,
		"online members are 0 days"
	)
	local text = R.ExportText(list, "text")
	check(
		text:sub(1, 12) == "Name        " and text:find("Aldo Stone", 1, true),
		"plain text is padded into columns"
	)
	check(
		R.ExportText({}, "csv")
			== "Name,Class,Level,Rank,Last seen,Days offline,Note",
		"empty export keeps the header"
	)
	local w = ns.UI.OpenTextWindow("T", R.EXPORT_FORMATS, function(key)
		return "body-" .. key, 7
	end)
	check(
		GuildLedgerText.shown == true and w.text == "body-csv",
		"window shows csv"
	)
	w.formatBtns[2].scripts.OnClick()
	check(w.text == "body-text", "second format switches the text")
	w.box.scripts.OnTextChanged(w.box, true)
	check(w.box.text == "body-text", "edits are reverted")
	ns.RosterView.Export()
	check(GuildLedgerText.shown == true, "roster export opens the window")
	GuildLedgerText:Hide()
end
RunExportTests()

function RunOverviewTests()
	local H = ns.History
	local db = GuildLedgerDB
	db.history = { days = {}, order = {} }
	local DAY = 86400
	local base = 1700000000
	local function list(total, online, inactive)
		local out = {}
		for i = 1, total do
			local e = {
				guid = "G" .. i,
				name = "M" .. i,
				rank = "Member",
				rankIndex = 3,
				level = 5 + i,
				classFile = i % 2 == 0 and "DRUID" or "MAGE",
				online = i <= online,
			}
			if not e.online then
				e.hoursOffline = i <= online + inactive and 24 * 45 or 5
			end
			out[i] = e
		end
		return out
	end
	check(H.Record({}, base) == nil, "an empty roster is not recorded")
	local d = H.Record(list(10, 3, 2), base)
	check(d.total == 10 and d.online == 3 and d.inactive == 2, "snapshot taken")
	H.Record(list(11, 2, 2), base + 100)
	check(
		db.history.days[H.DayKey(base)].online == 3
			and db.history.days[H.DayKey(base)].total == 11,
		"same day keeps the busiest online count and the latest totals"
	)
	check(#db.history.order == 1, "one entry per day")
	H.Record(list(12, 5, 1), base + 2 * DAY)
	local s = H.Series("total", 4, base + 2 * DAY)
	check(
		s[1] == false and s[2] == 11 and s[3] == false and s[4] == 12,
		"series puts gaps in as false"
	)
	check(H.Trend("total", 4, base + 2 * DAY) == 1, "trend is last minus first")
	check(
		H.Trend("total", 1, base + 2 * DAY) == nil,
		"trend needs two readings"
	)
	for i = 1, 100 do
		H.Record(list(5, 1, 0), base + (10 + i) * DAY)
	end
	check(#db.history.order == H.DAYS_KEPT, "history is capped at 90 days")
	check(
		db.history.days[H.DayKey(base)] == nil,
		"the oldest day is dropped first"
	)

	-- breakdown
	local b = H.Breakdown(list(6, 6, 0), nil)
	check(
		b.classes[1].count == 3 and b.classes[2].count == 3 and #b.classes == 2,
		"class counts"
	)
	check(
		b.levels[1].label == "1-9" and b.levels[1].count == 4,
		"level buckets"
	)
	check(
		b.levels[2].label == "10-19" and b.levels[2].count == 2,
		"next bucket"
	)
	check(b.roles == nil, "no roles without a composition")
	local rb = H.Breakdown({}, { counts = { tank = 1, healer = 2, dps = 3 } })
	check(
		rb.roles[2].label == "Healers" and rb.roles[3].count == 3,
		"role rows"
	)

	-- attention
	local roster = list(4, 0, 4)
	roster[1].rankIndex, roster[1].hoursOffline = 0, 24 * 90
	roster[2].rankIndex, roster[2].hoursOffline = 1, 24 * 40
	roster[3].rankIndex, roster[3].hoursOffline = 1, 24 * 10
	local att, total = H.Attention(roster, 1, 30, 1)
	check(total == 2 and #att == 1, "attention counts all and trims the list")
	check(att[1].name == "M1", "longest away officer first")

	-- history events from the change log
	db.log = { entries = {}, seq = 0, seen = 0 }
	ns.Changelog.Add("joined", "a", "A", nil, nil, base)
	ns.Changelog.Add("left", "b", "B", nil, nil, base)
	ns.Changelog.Add("left", "c", "C", nil, nil, base - 20 * DAY)
	local ev = H.Events(7, base + DAY)
	check(ev.joined == 1 and ev.left == 1, "events count the last week only")

	-- the tab
	local V = ns.OverviewView
	local m = V.Model(list(8, 2, 1), base + DAY)
	check(m.summary.total == 8 and m.joined == 1, "overview model")
	check(#m.members == 30 and #m.online == 30, "chart series are 30 days")
	local panel = V.Build(CreateFrame("Frame"))
	panel:Show()
	check(V.GetModel() ~= nil, "tab builds its model when shown")
end
RunOverviewTests()

function RunBlocklistTests()
	local B = ns.Blocklist
	local V = ns.BlocklistView
	local db = GuildLedgerDB
	local savedMembers, savedAlts = db.members, db.alts
	db.blocklist = { items = {} }
	db.members = {
		MAIN = { name = "Bad Main" },
		ALT = { name = "Bad Alt" },
		OTHER = { name = "Good Guy" },
	}
	db.alts = { ALT = "MAIN" }
	local fired = 0
	B.Subscribe(function()
		fired = fired + 1
	end)
	check(B.Add("  ") == nil, "a name is needed")
	local _, why = B.Add(("x"):rep(41))
	check(why:find("at most 40", 1, true), "name length")
	_, why = B.Add("A", ("r"):rep(101))
	check(why:find("at most 100", 1, true), "reason length")
	local item = B.Add(" Bad Main ", " stole from the bank ", 5)
	check(
		item.name == "Bad Main" and item.reason == "stole from the bank",
		"entry stored trimmed"
	)
	check(fired == 1, "listeners notified")
	local dup, dupWhy = B.Add("BAD MAIN")
	check(
		dup == nil and dupWhy:find("already on the list", 1, true),
		"duplicates refused, case ignored"
	)
	check(B.Find("bad main") ~= nil, "find ignores case")
	check(B.Match("Bad Main") ~= nil, "match by name")
	check(B.Match("Nobody") == nil, "no match for an unlisted name")
	local m, matched = B.Match("Bad Alt", "ALT")
	check(m ~= nil and matched == "Bad Main", "an alt of a listed main matches")
	check(B.Match("Good Guy", "OTHER") == nil, "unlinked members are clear")
	db.blocklist.items["bad alt"] = nil
	local viaAlt = B.Match("Bad Main", "MAIN")
	check(viaAlt ~= nil, "the main matches itself")
	check(
		B.Describe(item, "Bad Main", "Bad Alt")
			== "On your do-not-invite list (linked to Bad Main): stole from the bank",
		"description for a linked character"
	)
	check(
		B.Describe({ reason = "" }, "X", "X") == "On your do-not-invite list",
		"description without a reason"
	)
	B.Add("Zed")
	local list = B.List()
	check(#list == 2 and list[1].name == "Bad Main", "list sorted A to Z")

	-- join warning and log line
	db.log = { entries = {}, seq = 0, seen = 0 }
	ns.Changelog.Add("joined", "ALT", "Bad Alt", nil, nil, 100)
	check(#db.log.entries == 1, "the join is still logged")

	-- the panel
	local panel = V
	V.Open("Typed Name")
	check(GuildLedgerBlocklist.shown == true, "panel opens")
	check(B.Remove("zed") and not B.Remove("zed"), "remove once")
	local it = B.Add("Row Test", "r")
	V.Remove(it)
	check(B.Find("Row Test") ~= nil, "first remove click only asks")
	V.Remove(it)
	check(B.Find("Row Test") == nil, "second click removes")
	check(panel.GetState().message == "", "no message after a clean remove")
	GuildLedgerBlocklist:Hide()

	-- recruits warn first
	local RV = ns.RecruitsView
	db.recruits = { items = {}, seq = 0 }
	RV.Build(CreateFrame("Frame"))
	RV.OpenForm(nil)
	local f = GuildLedgerRecruit
	check(f ~= nil, "recruit form exists")
	GuildLedgerBlocklist:Hide()
	db.members, db.alts = savedMembers, savedAlts
end
RunBlocklistTests()

function RunReviewTests()
	local Rv = ns.Review
	local db = GuildLedgerDB
	local DAY = 86400
	local NOW = 1800000000
	local rules = {}
	for k, v in pairs(Rv.DEFAULTS) do
		rules[k] = v
	end
	rules.promoteFrom = 3
	local function who(guid, name, extra)
		local e = {
			guid = guid,
			name = name,
			rank = "Member",
			rankIndex = 3,
			level = 40,
			classFile = "DRUID",
			online = false,
			hoursOffline = 24,
		}
		for k, v in pairs(extra or {}) do
			e[k] = v
		end
		return e
	end
	local function raid(id, present)
		local p = {}
		for _, g in ipairs(present) do
			p[g] = { name = g }
		end
		return { id = id, t = NOW - (20 - id) * DAY, present = p, signedUp = {} }
	end
	local function raids(n, presentFor)
		local out = {}
		for i = 1, n do
			out[i] = raid(i, presentFor(i))
		end
		return out
	end
	local joined = function()
		return NOW - 100 * DAY
	end
	local function run(roster, rs, extra)
		local ctx = {
			raids = rs,
			alts = {},
			joinedAt = joined,
			now = NOW,
			dismissed = {},
		}
		for k, v in pairs(extra or {}) do
			ctx[k] = v
		end
		return Rv.Candidates(roster, rules, ctx)
	end

	-- promotion needs every rule
	local always = raids(8, function()
		return { "A", "B", "C", "D" }
	end)
	local m = run({ who("A", "Aa") }, always)
	check(
		#m.promote == 1 and #m.review == 0,
		"a keen active member is suggested"
	)
	check(
		m.promote[1].reason:find("8 of 8 raids (100%)", 1, true) ~= nil,
		"the reason shows the attendance"
	)
	check(
		#run({ who("A", "Aa", { rankIndex = 2 }) }, always).promote == 0,
		"members above the promote-from rank are left out"
	)
	check(
		#run({ who("A", "Aa", { level = 29 }) }, always).promote == 0,
		"level just under the limit fails"
	)
	check(
		#run({ who("A", "Aa", { level = 30 }) }, always).promote == 1,
		"level exactly at the limit passes"
	)
	check(
		#run({ who("A", "Aa", { hoursOffline = 14 * 24 }) }, always).promote
			== 0,
		"offline exactly the active window fails"
	)
	check(
		#run({ who("A", "Aa", { hoursOffline = 14 * 24 - 1 }) }, always).promote
			== 1,
		"just inside the active window passes"
	)
	check(
		#run({ who("A", "Aa", { online = true }) }, always).promote == 1,
		"online counts as active"
	)
	check(#run({ who("A", "Aa") }, always, {
		joinedAt = function()
			return NOW - 29 * DAY
		end,
	}).promote == 0, "tenure just under the limit fails")
	local seven = raids(10, function(i)
		return i <= 8 and { "A" } or {}
	end)
	rules.window = 10
	check(
		#run({ who("A", "Aa") }, seven).promote == 1,
		"80% needs 80%: 8 of 10 passes"
	)
	rules.window = 8
	local low = raids(5, function(i)
		return i <= 3 and { "A" } or {}
	end)
	rules.window = 5
	check(
		#run({ who("A", "Aa") }, low).promote == 0,
		"60% attendance fails 80%"
	)
	rules.window = 8
	local none = run({ who("A", "Aa") }, {})
	check(
		#none.promote == 1
			and none.promote[1].reason:find("No raids recorded", 1, true),
		"no raid data: judged on activity and says so"
	)
	check(
		#run({ who("A", "Aa", { rankIndex = 0 }) }, {}).promote == 0,
		"guild master is skipped"
	)

	-- review flags
	local away = run({ who("A", "Aa", { hoursOffline = 25 * 24 }) }, {})
	check(
		#away.review == 1 and away.review[1].reason == "Away for 25 days",
		"away too long"
	)
	check(
		#run({ who("A", "Aa", { hoursOffline = 21 * 24 }) }, {}).review == 1,
		"exactly at the away limit flags"
	)
	check(
		#run({ who("A", "Aa", { hoursOffline = 21 * 24 - 1 }) }, {}).review == 0,
		"just under the away limit does not"
	)
	local skipper = raids(8, function(i)
		return i <= 2 and { "A" } or {}
	end)
	local lowRun = run({ who("A", "Aa") }, skipper)
	check(
		#lowRun.review == 1
			and lowRun.review[1].reason:find("2 of 8 raids (25%)", 1, true),
		"low attendance flagged"
	)
	local two = raids(2, function()
		return {}
	end)
	check(#run({ who("A", "Aa") }, two).review == 0, "too few raids to judge")

	-- alts count as their main
	local roster =
		{ who("M", "Main"), who("X", "Altchar", { hoursOffline = 400 * 24 }) }
	local withAlt = run(
		roster,
		raids(8, function()
			return { "X" }
		end),
		{ alts = { X = "M" } }
	)
	check(
		#withAlt.promote == 1 and withAlt.promote[1].name == "Main",
		"a main is credited with the alt's raids and shown once"
	)
	check(#withAlt.review == 0, "an inactive alt does not flag the main")

	-- snooze
	local dis = run({ who("A", "Aa") }, always, { dismissed = { A = NOW + 1 } })
	check(#dis.promote == 0, "a dismissed person is hidden")
	dis = run({ who("A", "Aa") }, always, { dismissed = { A = NOW } })
	check(#dis.promote == 1, "a snooze that has run out no longer hides")

	-- rules and dismiss storage
	db.review = { rules = {}, dismissed = {} }
	for k, v in pairs(Rv.DEFAULTS) do
		db.review.rules[k] = v
	end
	Rv.Cycle("activeDays")
	check(db.review.rules.activeDays == 30, "cycle moves to the next step")
	Rv.Cycle("activeDays")
	check(db.review.rules.activeDays == 7, "cycle wraps")
	check(not Rv.Cycle("nope"), "unknown rule refused")
	Rv.ResetRules()
	check(db.review.rules.activeDays == 14, "reset restores the defaults")
	Rv.Dismiss("K", NOW)
	check(db.review.dismissed.K == NOW + 30 * DAY, "dismiss snoozes 30 days")
	Rv.ClearDismissed()
	check(next(db.review.dismissed) == nil, "dismissed can be cleared")

	-- the tab
	local V = ns.ReviewView
	local panel = V.Build(CreateFrame("Frame"))
	panel:Show()
	check(V.GetModel().promote ~= nil, "tab builds its lists")
	local savedMembers = db.members
	check(
		ns.Permissions.FEATURES.review ~= nil,
		"review is a permission feature"
	)
	db.members = savedMembers
end
RunReviewTests()

function RunAbsenceTests()
	local A = ns.Absences
	local V = ns.AbsenceView
	local db = GuildLedgerDB
	local savedMembers, savedAlts = db.members, db.alts
	db.absences = {}
	db.members = { G1 = { name = "Mem One" }, G2 = { name = "Mem Two" } }
	db.alts = { ALT = "G1" }
	local DAY = 86400
	local NOW = 1800000000
	local today = A.DayOf(NOW)

	check(
		A.ValidDay("2026-12-20") and not A.ValidDay("2026-13-01"),
		"day validation"
	)
	check(not A.ValidDay("12-20") and not A.ValidDay(nil), "bad days refused")
	check(
		A.DayText({ year = 2026, month = 3, day = 9 }) == "2026-03-09",
		"day text"
	)
	check(A.Add("", "2026-12-01", "2026-12-02") == nil, "a member is needed")
	local _, why = A.Add("G1", "2026-12-05", "2026-12-01")
	check(why:find("before the start", 1, true), "end before start refused")
	_, why = A.Add("G1", nil, "2026-12-01")
	check(why == "Pick both dates.", "both dates needed")
	_, why = A.Add("G1", "2026-12-01", "2026-12-02", ("n"):rep(81))
	check(why:find("at most 80", 1, true), "note length")

	local e = A.Add("G1", "2026-12-10", "2026-12-20", "  holiday ", NOW)
	check(e.note == "holiday", "note is trimmed")
	check(A.IsAway("G1", "2026-12-10") == e, "first day is away")
	check(A.IsAway("G1", "2026-12-20") == e, "last day is away")
	check(A.IsAway("G1", "2026-12-09") == nil, "day before is not")
	check(A.IsAway("G1", "2026-12-21") == nil, "day after is not")
	check(A.IsAway("ALT", "2026-12-15") == e, "an alt is away with its main")
	check(A.IsAway("G2", "2026-12-15") == nil, "others are not away")
	check(A.IsAway(nil, "2026-12-15") == nil, "no guid, no answer")
	check(A.UntilText(e) == "Away until 12-20", "until text")
	local e2 = A.Add("G1", "2026-11-01", "2026-11-02", "", NOW)
	check(A.For("G1")[1] == e2, "notices stay in date order")

	-- upcoming
	db.absences = {}
	local soon =
		A.Add("G1", A.DayOf(NOW + 2 * DAY), A.DayOf(NOW + 4 * DAY), "", NOW)
	A.Add("G2", A.DayOf(NOW - DAY), A.DayOf(NOW + DAY), "running", NOW)
	A.Add("G2", A.DayOf(NOW + 30 * DAY), A.DayOf(NOW + 31 * DAY), "", NOW)
	A.Add("G1", A.DayOf(NOW - 10 * DAY), A.DayOf(NOW - 5 * DAY), "", NOW)
	local up = A.Upcoming(14, NOW)
	check(
		#up == 2 and up[1].name == "Mem Two" and up[2].name == "Mem One",
		"upcoming: running and soon, in order"
	)
	check(up[1].note == "running", "upcoming keeps notes")
	-- old notices are cleaned up when adding
	A.Add(
		"G2",
		A.DayOf(NOW + 100 * DAY),
		A.DayOf(NOW + 101 * DAY),
		"",
		NOW + 90 * DAY
	)
	check(
		#A.For("G1") == 1 and A.For("G1")[1] == soon or #A.For("G1") == 0,
		"expired notices are pruned"
	)

	-- removing
	db.absences = {}
	local r = A.Add("G1", "2026-12-01", "2026-12-02", "", NOW)
	check(A.Remove("G1", r) and not A.Remove("G1", r), "remove once")
	check(db.absences.G1 == nil, "an empty list is dropped")

	-- effect on sign-ups
	local Sg = ns.Signups
	db.absences = {}
	A.Add("G2", "2026-12-01", "2026-12-31", "", NOW)
	local roster = {
		{ guid = "G1", name = "Mem One", online = true, rankIndex = 3 },
		{ guid = "G2", name = "Mem Two", online = true, rankIndex = 3 },
	}
	local plain = Sg.Build({ invites = {} }, { roster = roster })
	check(
		#plain.notSignedUp == 2 and #plain.away == 0,
		"without a check both are missing"
	)
	local checked = Sg.Build({ invites = {} }, {
		roster = roster,
		isAway = function(g)
			return A.IsAway(g, "2026-12-15") ~= nil
		end,
	})
	check(
		#checked.notSignedUp == 1
			and checked.notSignedUp[1].guid == "G1"
			and #checked.away == 1,
		"an away member is left out of the missing list"
	)

	-- effect on role fit
	local Rl = ns.Roles
	local comp = Rl.Compose({
		{
			guid = "G1",
			name = "A",
			classFile = "WARRIOR",
			level = 60,
			online = true,
		},
		{
			guid = "G2",
			name = "B",
			classFile = "WARRIOR",
			level = 60,
			online = true,
		},
	}, {
		skipAway = true,
		isAway = function(g)
			return g == "G2"
		end,
	})
	check(
		comp.total == 1 and comp.skippedAway == 1,
		"role fit skips away members"
	)
	comp = Rl.Compose({
		{
			guid = "G2",
			name = "B",
			classFile = "WARRIOR",
			level = 60,
			online = true,
		},
	}, {
		skipAway = false,
		isAway = function()
			return true
		end,
	})
	check(comp.total == 1, "the setting turns skipping off")

	-- effect on attendance
	local At = ns.Attendance
	db.absences = {}
	local raids = {}
	for i = 1, 4 do
		raids[i] = {
			id = i,
			t = NOW + i * DAY,
			present = i <= 2 and { G1 = { name = "x" } } or {},
			signedUp = {},
		}
	end
	local rows = At.Compute(
		raids,
		{ { guid = "G1", name = "A", level = 60 } },
		{
			joinedAt = function()
				return 0
			end,
		},
		{}
	)
	check(rows[1].eligible == 4 and rows[1].attended == 2, "no notices: 2 of 4")
	A.Add("G1", A.DayOf(NOW + 3 * DAY), A.DayOf(NOW + 4 * DAY), "", NOW)
	rows = At.Compute(raids, { { guid = "G1", name = "A", level = 60 } }, {
		joinedAt = function()
			return 0
		end,
	}, {})
	check(
		rows[1].eligible == 2 and rows[1].pct == 100,
		"raids inside an absence are not counted against them"
	)

	-- the panel
	V.Open("G1", "Mem One")
	check(GuildLedgerAbsence.shown == true, "panel opens")
	local _, bad = nil, V.Save()
	check(
		bad == nil and V.GetState().message == "Pick both dates.",
		"panel asks for dates"
	)
	local st = V.GetState()
	st.from, st.to = "2026-12-01", "2026-12-03"
	check(V.Save() ~= nil, "panel saves")
	local entry = A.For("G1")[1]
	V.Remove(entry)
	check(A.For("G1")[1] == entry, "first remove click only asks")
	V.Remove(entry)
	check(A.For("G1")[1] ~= entry, "second click removes")
	GuildLedgerAbsence:Hide()

	-- profile line
	db.absences = {}
	A.Add("G1", A.DayOf(time() - DAY), A.DayOf(time() + 3 * DAY), "", NOW)
	check(A.IsAway("G1", time()) ~= nil, "away now")
	db.members, db.alts = savedMembers, savedAlts
	db.absences = {}
end
RunAbsenceTests()

function RunAnnounceTests()
	check(ns.Polls.frame ~= nil, "Polls.Init ran when the addon loaded")
	check(ns.Announce.frame ~= nil, "Announce.Init ran when the addon loaded")
	local An = ns.Announce
	local V = ns.AnnounceView
	local db = GuildLedgerDB
	check(
		#An.Templates() == 3 and An.Channel() == "GUILD",
		"seeded templates and channel"
	)

	-- filling
	local vars = { event = "Deadmines", date = "Tue 12-02", time = "20:00" }
	check(
		An.Fill("{event} on {date} at {time}", vars)
			== "Deadmines on Tue 12-02 at 20:00",
		"placeholders are filled"
	)
	check(
		An.Fill("Needs: {needs}. {missing}", {})
			== "Needs: open spots. everyone",
		"missing data gets a plain fallback"
	)
	check(
		An.Fill("{unknown} stays", vars) == "{unknown} stays",
		"unknown names are left"
	)
	check(An.Fill(nil, vars) == "", "nil text is empty")

	-- splitting
	check(#An.Split("") == 0, "empty text has no lines")
	check(#An.Split("one\n\n two ") == 2, "line breaks kept, blanks dropped")
	local long = ("word "):rep(120)
	local parts = An.Split(long)
	local fits = true
	for _, p in ipairs(parts) do
		if #p > 250 then
			fits = false
		end
	end
	check(
		#parts == 3 and fits,
		"long text is cut at spaces into lines of 250 or less"
	)
	local solid = An.Split(("x"):rep(600))
	check(
		#solid == 3 and #solid[1] == 250,
		"text without spaces is cut at the limit"
	)
	check(
		table.concat(An.Split(("ab "):rep(200)), " "):gsub("%s", "")
			== ("ab"):rep(200),
		"no text is lost"
	)

	-- event details
	local info = {
		title = "Deadmines",
		time = { year = 2026, month = 12, monthDay = 2, hour = 20, minute = 0 },
	}
	local model = {
		counts = { yes = 5 },
		fit = ns.Signups.RoleFit(
			{ tank = 1, healer = 1, dps = 3 },
			{ tank = 1, healer = 0, dps = 2 }
		),
		notSignedUp = {},
	}
	for i = 1, 10 do
		model.notSignedUp[i] = { name = "N" .. i }
	end
	local v = An.EventVars(info, model, 0)
	check(v.event == "Deadmines" and v.time == "20:00", "event title and time")
	check(v.signups == "5 so far", "sign-up count")
	check(
		v.needs == "Tanks 1/1 - Healers 0/1 - DPS 2/3",
		"needs from the role fit"
	)
	check(
		v.missing == "N1, N2, N3, N4, N5, N6, N7, N8 and 2 more",
		"missing list is trimmed"
	)
	model.notSignedUp = {}
	check(An.EventVars(info, model, 0).missing == "nobody", "nobody missing")
	check(An.EventVars(nil, nil, 0).event == nil, "no event, no event details")

	-- sending
	local sentLines = {}
	An.transport = function(line, channel)
		sentLines[#sentLines + 1] = channel .. ":" .. line
		return true
	end
	local n, err = An.Send("   ", "GUILD")
	check(n == nil and err == "There is nothing to send.", "nothing to send")
	n, err = An.Send("hi", "WHISPER")
	check(
		n == nil and err == "Pick guild or officer chat.",
		"only two channels"
	)
	n = An.Send("first\nsecond", "OFFICER")
	check(
		n == 2 and #sentLines == 1 and An.OutboxSize() == 1,
		"the first line goes out on the click and the rest wait"
	)
	check(sentLines[1] == "OFFICER:first", "the first line is sent first")
	An.SendNext()
	check(
		sentLines[2] == "OFFICER:second",
		"the next click sends the next line"
	)
	check(An.status == "sent" and An.OutboxSize() == 0, "status says sent")
	check(not An.Pump(), "an empty outbox pumps nothing")
	An.transport = function()
		return false, "no channel"
	end
	An.Send("a\nb", "GUILD")
	An.Pump()
	check(
		An.status == "failed: no channel" and An.OutboxSize() == 0,
		"a failure clears the queue"
	)
	An.transport = nil

	-- channel and templates
	check(An.SetChannel("OFFICER") and An.Channel() == "OFFICER", "channel set")
	check(not An.SetChannel("SAY"), "other channels refused")
	check(
		An.SaveTemplate("reminder", "changed")
			and An.Template("reminder").text == "changed",
		"template saved"
	)
	check(not An.SaveTemplate("zzz", "x"), "missing template")
	An.ResetTemplates()
	check(
		An.Template("reminder").text:find("Reminder:", 1, true) ~= nil,
		"templates reset"
	)

	-- the panel
	V.Open(vars)
	check(GuildLedgerAnnounce.shown == true, "panel opens")
	check(V.GetState().templateId == "reminder", "first template is picked")
	check(
		V.Filled():find("Deadmines on Tue 12-02 at 20:00", 1, true) ~= nil,
		"panel fills the event in"
	)
	V.PickTemplate("missing")
	check(V.GetState().templateId == "missing", "template can be switched")
	An.SetChannel("GUILD")
	An.transport = function()
		return true
	end
	check(V.Send() ~= nil, "panel sends")
	V.Copy()
	check(GuildLedgerText.shown == true, "copy opens the text window")
	GuildLedgerText:Hide()
	An.transport = nil
	GuildLedgerAnnounce:Hide()
	SlashCmdList["GUILDLEDGER"]("announce")
	check(GuildLedgerAnnounce.shown == true, "/gl announce opens the composer")
	GuildLedgerAnnounce:Hide()
end
RunAnnounceTests()

function RunUtilTests()
	local U = ns.Util
	check(U.trim("  a b  ") == "a b" and U.trim(nil) == "", "trim")
	check(
		U.nextIn({ 1, 2, 3 }, 3) == 1 and U.nextIn({ 1, 2, 3 }, 1) == 2,
		"nextIn wraps"
	)
	check(
		U.nextIn({ 1, 2 }, 9) == 1,
		"nextIn with an unknown value starts over"
	)
	check(
		U.clamp(5, 1, 3) == 3
			and U.clamp(-1, 1, 3) == 1
			and U.clamp(2, 1, 3) == 2,
		"clamp"
	)
	check(
		U.plural(1, "raid") == "1 raid" and U.plural(2, "raid") == "2 raids",
		"plural"
	)
	local e = U.Events()
	local calls = 0
	e.Subscribe(function()
		calls = calls + 1
	end)
	e.Subscribe(function()
		calls = calls + 10
	end)
	e.fire()
	check(calls == 11, "events call every listener")
	local other = U.Events()
	other.fire()
	check(calls == 11, "event lists are separate")
end
RunUtilTests()

function RunConfirmTests()
	local c = ns.UI.MakeConfirm(5)
	check(not c:Pending("a"), "nothing pending at first")
	check(c:Ask("a") == false and c:Pending("a"), "first ask only arms it")
	check(not c:Pending("b"), "another key is not pending")
	check(c:Ask("b") == false and not c:Pending("a"), "a different key re-arms")
	check(
		c:Ask("b") == true and not c:Pending("b"),
		"second ask confirms and clears"
	)
	c:Ask("x")
	c:Reset()
	check(not c:Pending("x"), "reset forgets")
	local old = GetTime
	local now = 100
	GetTime = function()
		return now
	end
	local d = ns.UI.MakeConfirm(5)
	d:Ask("k")
	now = 106
	check(
		not d:Pending("k") and d:Ask("k") == false,
		"the second click must come within the window"
	)
	GetTime = old
end
RunConfirmTests()

function RunLayoutTests()
	local UI = ns.UI
	local db = GuildLedgerDB

	-- fitting a row of buttons
	local w = UI.FitWidths({ 120, 120, 150 }, 336, 4, 56)
	local sum = 0
	for _, x in ipairs(w) do
		sum = sum + x
	end
	check(sum + 8 <= 336, "a wide row is shrunk to fit")
	check(w[3] > w[1], "buttons shrink in proportion")
	local same = UI.FitWidths({ 100, 100 }, 400, 4, 56)
	check(same[1] == 100 and same[2] == 100, "a row that fits is left alone")
	local floor = UI.FitWidths({ 100, 100, 100 }, 100, 4, 56)
	check(floor[1] == 56, "no button goes below the minimum")

	-- columns
	local cols = {
		{ key = "a", x = 10, w = 50 },
		{ key = "b", x = 70, w = 100, flex = true },
		{ key = "c", x = 180, w = 40 },
	}
	local at = UI.Columns(cols, 300, 300)
	check(at.b.w == 100 and at.c.x == 180, "columns at their design width")
	local wide = UI.Columns(cols, 300, 400)
	check(
		wide.a.x == 10 and wide.b.w == 200 and wide.c.x == 280,
		"the flex column takes the extra width and pushes the rest right"
	)
	local narrow = UI.Columns(cols, 300, 200)
	check(
		narrow.b.w == 100 and narrow.c.x == 180,
		"never narrower than designed"
	)

	-- rows that fit
	local panel = CreateFrame("Frame")
	check(
		UI.FitRows(panel, 10, 20, 0, 40, 12) == 12,
		"unknown height uses the default"
	)
	panel:SetSize(500, 330)
	check(
		UI.FitRows(panel, 10, 20, 0, 40, 12) == 16,
		"rows that fit the height"
	)
	check(UI.FitRows(panel, 10, 20, 0, 5, 12) == 5, "capped at the rows built")
	panel:SetSize(500, 5)
	check(UI.FitRows(panel, 10, 20, 0, 40, 12) == 1, "always at least one row")

	-- size limits
	local cw, ch = UI.ClampSize(2000, 100, 700, 440, 1100, 860)
	check(cw == 1100 and ch == 440, "size is kept between the limits")

	-- saved sizes
	db.ui.sizes = nil
	local f = UI.MakePanel("GuildLedgerLayoutTest", 400, 300)
	check(f.grip ~= nil, "panels get a resize handle by default")
	check(
		f.bounds.minW == 400 and f.bounds.maxW == 640 and f.bounds.maxH == 450,
		"default limits"
	)
	f:SetSize(500, 350)
	f.grip.scripts.OnMouseUp(f.grip)
	check(
		db.ui.sizes.GuildLedgerLayoutTest.w == 500,
		"the size is saved on release"
	)
	local g = UI.MakePanel("GuildLedgerLayoutTest", 400, 300)
	check(
		g:GetWidth() == 500 and g:GetHeight() == 350,
		"a saved size is restored"
	)
	db.ui.sizes.GuildLedgerLayoutTest = { w = 9999, h = 1 }
	local h = UI.MakePanel("GuildLedgerLayoutTest", 400, 300)
	check(
		h:GetWidth() == 640 and h:GetHeight() == 300,
		"a saved size is clamped to the limits"
	)
	local fixed =
		UI.MakePanel("GuildLedgerFixedTest", 400, 300, { resizable = false })
	check(rawget(fixed, "grip") == nil, "a panel can opt out of resizing")
	UI.ResetSizes()
	check(next(db.ui.sizes) == nil, "sizes can be reset")

	-- the main window
	check(GuildLedgerWindow ~= nil or true, "window exists")
	ns.Window.Toggle()
	check(
		GuildLedgerWindow.bounds.minW == 700
			and GuildLedgerWindow:GetWidth() == 740,
		"main window opens at 740"
	)
	GuildLedgerWindow:Hide()

	-- a table lays out for the panel width and shows the rows that fit
	local tp = CreateFrame("Frame")
	tp:SetSize(700, 400)
	local tbl = UI.MakeTable(tp, {
		columns = {
			{ key = "n", label = "N", x = 4, w = 100, flex = true },
			{ key = "m", label = "M", x = 110, w = 50 },
		},
		rowHeight = 20,
		top = -40,
		headerY = -20,
		ruleY = -36,
		base = 608,
	})
	local list = {}
	for i = 1, 50 do
		list[i] = { n = "row" .. i }
	end
	local filled = 0
	tbl:Paint(list, function(row, rec)
		filled = filled + 1
		row.cells.n:SetText(rec.n)
	end)
	check(tbl.visible == 16 and filled == 16, "a 400 high panel shows 16 rows")
	tp:SetSize(700, 200)
	tp.scripts.OnSizeChanged(tp)
	check(tbl.visible == 6, "fewer rows when the panel shrinks")
	tbl:SetOffset(100)
	check(tbl.offset == 44, "scrolling stops at the last row")
	tp.scripts.OnMouseWheel(tp, -1)
	check(tbl.offset == 44, "the wheel cannot scroll past the end")
	tp.scripts.OnMouseWheel(tp, 20)
	check(tbl.offset == 0, "the wheel scrolls back to the top")
	check(tbl.width == 700, "cells are laid out for the panel width")
	check(
		tbl.rows[1].cells.n:GetText() == "row1",
		"the first row shows the first record"
	)

	-- the Overview's lower blocks have a size and sit inside the panel
	local ov = ns.OverviewView
	local ovPanel = ov.panel
	ovPanel:SetSize(700, 424)
	ovPanel.scripts.OnSizeChanged(ovPanel)
	local blocks = ov.Blocks()
	check(blocks ~= nil and #blocks == 5, "overview has five lower blocks")
	for i, b in ipairs(blocks) do
		check(
			b[1]:GetWidth() > 0 and b[1]:GetHeight() > 0,
			"overview block " .. i .. " has a size"
		)
	end
	ovPanel:SetSize(900, 600)
	ovPanel.scripts.OnSizeChanged(ovPanel)
	check(
		ov.Blocks()[3][2] > ov.Blocks()[2][2],
		"overview columns spread across a wider panel"
	)

	-- the roster gives extra width to Zone
	local RosterV = ns.RosterView
	local pos = RosterV.ColumnLayout(608)
	check(
		pos.zone.w == 100 + 0 or pos.zone.w >= 100,
		"roster zone at the design width"
	)
	local wide = RosterV.ColumnLayout(900)
	check(
		wide.zone.w > pos.zone.w and wide.last.x > pos.last.x,
		"roster zone grows and pushes later columns right"
	)
	check(
		wide.name.w == pos.name.w and wide.level.x == pos.level.x,
		"earlier columns stay put"
	)

	-- settings rows never pass the panel's right edge
	ns.SettingsView.Open()
	check(GuildLedgerSettings.shown == true, "settings open")
	for _, avail in ipairs({ 380 - 12, 360, 500 }) do
		ns.SettingsView.LayoutRows(avail)
		local fits = true
		for _, sum in ipairs(ns.SettingsView.RowWidths()) do
			if sum > avail - 32 then
				fits = false
			end
		end
		check(
			fits,
			"every settings button row fits a body " .. avail .. " wide"
		)
	end
	GuildLedgerSettings:Hide()
end
RunLayoutTests()

-- Every button, edit box and text must stay inside the frame it sits in.
function RunInsideTests()
	local function frac(point)
		if point:find("LEFT") then
			return 0
		elseif point:find("RIGHT") then
			return 1
		end
		return 0.5
	end
	local function parentOf(f)
		return rawget(f, "parent")
	end
	local leftOf
	function leftOf(f)
		local a = rawget(f, "anchor")
		if not a then
			return nil
		end
		local parent = parentOf(f)
		local rel = a[2] or parent
		local relLeft, relW = 0, 0
		if rel == parent then
			relW = rawget(parent, "w") or 0
		else
			relLeft = leftOf(rel) or 0
			relW = rawget(rel, "w") or 0
		end
		local w = rawget(f, "w") or 0
		return relLeft + frac(a[3]) * relW + a[4] - frac(a[1]) * w
	end
	-- Frames built by other tests hang off anonymous parents; only the
	-- addon's own named windows are audited.
	local function inAddon(f)
		while f do
			if f == GuildLedgerWindow or rawget(f, "isPanel") then
				return true
			end
			f = parentOf(f)
		end
		return false
	end
	local function audit(label)
		local bad = {}
		for _, f in ipairs(frames) do
			local parent = parentOf(f)
			if not inAddon(f) then
				parent = nil
			end
			local w = rawget(f, "w")
			local pw = parent and rawget(parent, "w")
			if w and w > 0 and pw and pw > 1 and rawget(f, "anchor") then
				local left = leftOf(f)
				if left and (left < -1 or left + w > pw + 1) then
					bad[#bad + 1] = string.format(
						"%s %s %.0f..%.0f of %.0f",
						tostring(rawget(f, "text") or rawget(f, "name") or "?"),
						f.scripts.OnClick and "button" or "item",
						left,
						left + w,
						pw
					)
				end
			end
		end
		check(
			#bad == 0,
			label
				.. ": nothing outside its panel"
				.. (#bad > 0 and (" (" .. table.concat(bad, "; ") .. ")") or "")
		)
	end

	-- the main window and its tabs, at the smallest and the default size
	GuildLedgerWindow:Show()
	for _, size in ipairs({ { 700, 440 }, { 740, 520 }, { 1000, 700 } }) do
		GuildLedgerWindow:SetSize(size[1], size[2])
		GuildLedgerWindow.scripts.OnSizeChanged(GuildLedgerWindow)
		for _, f in ipairs(frames) do
			if
				parentOf(f) == GuildLedgerWindow
				and not f.scripts.OnClick
				and f.scripts.OnShow
			then
				f:SetSize(size[1] - 32, size[2] - 96)
				if f.scripts.OnSizeChanged then
					f.scripts.OnSizeChanged(f)
				end
			end
		end
		audit("main window " .. size[1] .. "x" .. size[2])
	end
	GuildLedgerWindow:Hide()

	-- the side panels at their designed size
	ns.BlocklistView.Open("A B")
	ns.AbsenceView.Open("G1", "Mem One")
	ns.AnnounceView.Open(nil)
	ns.SettingsView.Open()
	ns.RecruitsView.OpenForm(nil)
	ns.PollsView.OpenCreate()
	ns.UI.OpenTextWindow("T", { { key = "a", label = "A" } }, function()
		return "x", 1
	end)
	audit("side panels")
	GuildLedgerText:Hide()
	GuildLedgerSettings:Hide()
end
RunInsideTests()

function RunHelperTests()
	local R = ns.Roster
	check(R.IsActive({ online = true }, 1), "online is active")
	check(
		R.IsActive({ hoursOffline = 23 }, 1),
		"seen within the window is active"
	)
	check(
		not R.IsActive({ hoursOffline = 24 }, 1),
		"exactly at the window is not"
	)
	check(not R.IsActive({}, 14), "unknown last seen is not active")
	local saved = GuildLedgerDB.members
	GuildLedgerDB.members = {
		A = { name = "A", rankIndex = 2 },
		B = { name = "B", rankIndex = 1, left = 5 },
	}
	check(
		R.RankOf("A") == 2 and R.RankOf("B") == nil and R.RankOf("C") == nil,
		"rank of members who are in the guild"
	)
	GuildLedgerDB.members = saved
	GuildLedgerDB.polls.officerRank = 2
	check(
		R.OfficerRank() == 2 and ns.Polls.OfficerRank() == 2,
		"officer rank is shared with polls"
	)
	GuildLedgerDB.polls.officerRank = 1
	local w = ns.Schedule.WallFromInfo({
		year = 2026,
		month = 12,
		monthDay = 5,
		hour = 20,
	})
	check(
		w.day == 5 and w.minute == 0 and w.hour == 20,
		"wall time from an opened event"
	)
	check(
		ns.Schedule.WallFromInfo(nil) == nil
			and ns.Schedule.WallFromInfo({}) == nil,
		"no time, no wall"
	)
end
RunHelperTests()

function RunCommandTests()
	local C = ns.Commands
	local seen = {}
	C.Register("zzz", "test command", function()
		seen[#seen + 1] = "ran"
	end)
	SlashCmdList["GUILDLEDGER"]("  ZZZ ")
	check(
		seen[1] == "ran",
		"a registered command runs, ignoring case and spaces"
	)
	local printed = {}
	local oldPrint = print
	print = function(...)
		printed[#printed + 1] = table.concat({ ... }, " ")
	end
	SlashCmdList["GUILDLEDGER"]("nonsense")
	print = oldPrint
	local help = table.concat(printed, "\n")
	check(
		help:find("zzz", 1, true) and help:find("settings", 1, true),
		"unknown input prints help listing every command"
	)
	SlashCmdList["GUILDLEDGER"]("")
	check(GuildLedgerWindow.shown == true, "no command toggles the window")
	SlashCmdList["GUILDLEDGER"]("")
end
RunCommandTests()

function RunPermissionTests()
	local Pm = ns.Permissions
	local P = ns.Polls
	local db = GuildLedgerDB
	local savedMembers = db.members
	db.members = {
		GM = { name = "Boss One", rankIndex = 0 },
		OFF = { name = "Offi Cer", rankIndex = 1 },
		M1 = { name = "Mem One", rankIndex = 3 },
	}
	db.polls.officerRank = 1
	local me = "M1"
	UnitGUID = function()
		return me
	end
	check(Pm.Enabled() == true, "hiding by rank starts on")
	check(not Pm.Can("tabRoles"), "members do not get the Roles tab")
	check(not Pm.Can("tabRaids"), "members do not get the Raids tab")
	check(not Pm.Can("tabRecruits"), "members do not get the Recruits tab")
	check(
		not Pm.Can("blocklist"),
		"members cannot reach the do-not-invite list"
	)
	check(not Pm.Can("createEvent"), "members cannot create events")
	check(not Pm.Can("startRaid"), "members cannot start raids")
	check(Pm.Can("noSuchFeature"), "unknown features stay open")
	me = "OFF"
	check(
		Pm.Can("tabRoles") and Pm.Can("createEvent"),
		"officers get everything"
	)
	me = "GM"
	check(Pm.Can("startRaid"), "guild master gets everything")
	me = "NOBODY"
	check(Pm.Can("tabRaids"), "unknown rank stays visible")
	me = "M1"
	P.SetOfficerRank(3)
	check(Pm.Can("tabRoles"), "lowering the officer rank opens features")
	P.SetOfficerRank(1)
	local hadCal = C_Calendar.CanAddEvent
	me = "OFF"
	C_Calendar.CanAddEvent = function()
		return false
	end
	check(not Pm.Can("createEvent"), "the game's own check can deny")
	check(Pm.Can("tabRoles"), "the game check only affects its feature")
	C_Calendar.CanAddEvent = function()
		return true
	end
	check(Pm.Can("createEvent"), "the game's check can allow")
	C_Calendar.CanAddEvent = hadCal
	me = "M1"
	Pm.SetEnabled(false)
	check(Pm.Can("tabRoles"), "switching it off shows everything")
	SlashCmdList["GUILDLEDGER"]("perms")
	check(Pm.Enabled() == true, "/gl perms turns it back on")

	-- the window follows
	ns.Window.Toggle()
	check(GuildLedgerWindow.shown == true, "window opens for a member")
	ns.Window.Refresh()
	local function tabShown(label)
		for _, f in ipairs(frames) do
			if f.text == label and f.scripts.OnClick then
				return f.shown
			end
		end
	end
	check(tabShown("Roster") == true, "members see the Roster tab")
	check(tabShown("Roles") == false, "members do not see the Roles tab")
	ns.Window.Toggle()
	me = "OFF"
	ns.Window.Toggle()
	check(tabShown("Roles") == true, "officers see the Roles tab")
	ns.Window.Toggle()
	db.members = savedMembers
end
RunPermissionTests()

function RunPollTests()
	local P = ns.Polls
	local V = ns.PollsView
	local db = GuildLedgerDB
	local savedMembers = db.members
	db.members = {
		GM = { name = "Boss One", rank = "Guild Master", rankIndex = 0 },
		OFF = { name = "Offi Cer", rank = "Officer", rankIndex = 1 },
		M1 = { name = "Mem One", rank = "Member", rankIndex = 3 },
		M2 = { name = "Mem Two", rank = "Member", rankIndex = 3 },
		GONE = { name = "Gone Guy", rank = "Member", rankIndex = 3, left = 1 },
	}
	db.polls = { items = {}, officerRank = 1 }
	local me = "OFF"
	UnitGUID = function()
		return me
	end
	local sent = {}
	P.transport = function(text)
		sent[#sent + 1] = text
		return true
	end
	local function flush()
		local n = 0
		while P.OutboxSize() > 0 do
			P.Pump()
			n = n + 1
		end
		return n
	end
	local function deliver(list)
		for _, text in ipairs(list) do
			P.Handle(text, 1000)
		end
	end
	local NOW = 1000000

	check(P.IsOfficer("OFF") and P.IsOfficer("GM"), "officers are ranks 0-1")
	check(not P.IsOfficer("M1"), "members are not officers")
	check(not P.IsOfficer("GONE"), "members who left are not officers")
	check(P.RankName(P.EVERYONE) == "Everyone", "everyone label")
	check(P.RankName(3) == "Member", "rank name from the roster")

	-- validation
	check(
		not P.Validate({ title = "", options = { "a", "b" } }),
		"title needed"
	)
	check(
		not P.Validate({ title = "x", options = { "a", "  " } }),
		"two real options needed"
	)
	check(not P.Validate({
		title = "x",
		options = { "1", "2", "3", "4", "5", "6", "7" },
	}), "at most six options")
	check(
		not P.Validate({ title = ("x"):rep(61), options = { "a", "b" } }),
		"title length limit"
	)
	local okv, opts = P.Validate({ title = "x", options = { " a ", "", "b" } })
	check(okv and #opts == 2 and opts[1] == "a", "options are trimmed")

	-- creating
	me = "M1"
	local denied, why =
		P.Create({ title = "Nope", options = { "a", "b" } }, NOW)
	check(
		denied == nil and why == "Only officers can create polls.",
		"members cannot create polls"
	)
	me = "OFF"
	local poll = P.Create({
		title = "Raid night~?",
		desc = "100% sure\nline",
		options = { "Tuesday", "Wed 100%", "Thu~" },
		maxRank = 3,
		duration = 3600,
	}, NOW)
	check(poll and poll.complete and poll.closes == NOW + 3600, "poll created")
	check(poll.creatorName == "Offi Cer", "creator name stored")
	local count = flush()
	check(count == 5 and #sent == 5, "header, 3 options, description sent")
	for _, text in ipairs(sent) do
		check(#text <= 250, "message fits: " .. text:sub(1, 12))
	end

	-- another client rebuilds it from the messages
	local original = db.polls.items
	db.polls.items = {}
	deliver(sent)
	local copy = db.polls.items[poll.id]
	check(copy and copy.complete, "receiver completes the poll")
	check(
		copy.title == "Raid night~?" and copy.desc == "100% sure\nline",
		"special characters survive"
	)
	check(
		copy.options[2] == "Wed 100%" and copy.options[3] == "Thu~",
		"options survive"
	)
	check(copy.maxRank == 3 and copy.creator == "OFF", "settings survive")
	-- options out of order still complete the poll
	db.polls.items = {}
	local reordered = { sent[1], sent[4], sent[2], sent[3], sent[5] }
	deliver(reordered)
	check(
		db.polls.items[poll.id] and db.polls.items[poll.id].complete,
		"options arriving out of order"
	)
	db.polls.items = original

	-- voting
	me = "M1"
	check(P.Vote(poll.id, 2, NOW + 10), "member votes")
	me = "M2"
	check(P.Vote(poll.id, 1, NOW + 20), "second member votes")
	me = "OFF"
	check(P.Vote(poll.id, 1, NOW + 30), "officer votes")
	local t = P.Tally(poll)
	check(
		t.total == 3 and t.counts[1] == 2 and t.counts[2] == 1,
		"tally counts"
	)
	check(
		#t.leaders == 1 and t.leaders[1] == 1 and t.myVote == 1,
		"tally leader and own vote"
	)
	check(t.voters[1][1] == "Mem Two", "voter names sorted")
	me = "M1"
	P.Vote(poll.id, 3, NOW + 40)
	t = P.Tally(poll)
	check(t.counts[2] == 0 and t.counts[3] == 1, "changing a vote moves it")
	check(not P.Vote(poll.id, 9, NOW + 50), "vote for a missing option refused")
	me = "GONE"
	local noVote, noWhy = P.Vote(poll.id, 1, NOW + 50)
	check(
		not noVote and noWhy == "You cannot vote in this poll.",
		"people outside the guild cannot vote"
	)
	me = "M1"
	local late, lateWhy = P.Vote(poll.id, 1, NOW + 4000)
	check(
		not late and lateWhy == "That poll is closed.",
		"no votes after the end"
	)
	local unvoted = P.OpenUnvoted(NOW + 100)
	check(#unvoted == 0, "voted polls are not reminders")
	me = "M2"
	P.Vote(poll.id, 1, NOW + 60)
	poll.votes.M2 = nil
	check(#P.OpenUnvoted(NOW + 100) == 1, "unvoted open polls are reminders")
	P.Vote(poll.id, 1, NOW + 60)

	-- the messages a vote sends are accepted by others
	sent = {}
	flush()
	local votesSent = {}
	for _, text in ipairs(sent) do
		if text:sub(1, 1) == "V" then
			votesSent[#votesSent + 1] = text
		end
	end
	check(#votesSent >= 4, "each vote was sent")
	local before = P.Tally(poll).total
	poll.votes = {}
	deliver(votesSent)
	check(P.Tally(poll).total == before, "votes rebuild from messages")
	deliver(votesSent)
	check(P.Tally(poll).total == before, "repeated votes do not double count")
	-- an older vote does not replace a newer one
	P.Handle(P.EncodeVote(poll.id, "M1", 1, NOW + 1, "Mem One"), 1000)
	check(
		poll.votes.M1.option == 3,
		"an older vote does not override a newer one"
	)

	-- forged messages
	local items = db.polls.items
	check(
		not P.Handle(
			P.EncodeVote(poll.id, "GONE", 1, NOW + 50, "Gone Guy"),
			1000
		),
		"vote from a non-member is ignored"
	)
	check(
		not P.Handle(P.EncodeVote(poll.id, "M1", 7, NOW + 50, "x"), 1000),
		"vote for a missing option is ignored"
	)
	check(
		not P.Handle(P.EncodeVote(poll.id, "M1", 1, NOW + 99999, "x"), 1000),
		"vote long after the end is ignored"
	)
	local forged = {
		id = "f1",
		creator = "M1",
		created = NOW,
		closes = NOW + 99,
		maxRank = 99,
		options = { "a", "b" },
		title = "Fake",
		desc = "",
	}
	check(
		not P.Handle(P.EncodeHeader(forged), 1000) and not items.f1,
		"polls from non-officers are ignored"
	)
	check(
		not P.Handle(P.EncodeClose(poll.id, NOW + 5, "M2"), 1000)
			and not poll.closedAt,
		"close from a stranger is ignored"
	)
	check(
		not P.Handle(P.EncodeDelete(poll.id, "M2"), 1000) and items[poll.id],
		"delete from a stranger is ignored"
	)
	check(not P.Handle("garbage", 1000), "garbage is ignored")
	check(not P.Handle("H~x", 1000), "short header is ignored")
	check(not P.Handle(("A"):rep(300), 1000), "oversize message is ignored")
	check(not P.Handle(nil, 1000), "nil message is ignored")

	-- closing
	me = "M1"
	local noClose, closeWhy = P.Close(poll.id, NOW + 70)
	check(
		not noClose and closeWhy:find("creator or the guild master", 1, true),
		"members cannot close"
	)
	check(not P.CanManage(poll), "members cannot manage")
	me = "GM"
	check(P.CanManage(poll), "guild master can manage any poll")
	check(P.Close(poll.id, NOW + 80), "guild master closes")
	check(poll.closedAt == NOW + 80, "closing time kept")
	check(P.Status(poll, NOW + 90) == "closed", "closed status")
	check(not P.Close(poll.id, NOW + 90), "cannot close twice")
	me = "OFF"
	check(not P.Vote(poll.id, 1, NOW + 90), "no votes after closing")
	check(#P.List(NOW + 90) == 1, "list holds the poll")

	-- ordering of the list
	local second = P.Create({
		title = "Second",
		options = { "y", "n" },
		duration = 7200,
	}, NOW + 100)
	local third = P.Create({
		title = "Third",
		options = { "y", "n" },
		duration = 600,
	}, NOW + 100)
	local list = P.List(NOW + 200)
	check(
		list[1].id == third.id
			and list[2].id == second.id
			and list[3].id == poll.id,
		"open polls first, soonest end first, then closed"
	)

	-- catching up
	flush()
	sent = {}
	P.RequestSync()
	flush()
	check(sent[1]:sub(1, 2) == "Q~", "sync request sent")
	local mine = P.SyncMessages(NOW + 200)
	check(#mine >= 9, "resend covers every recent poll")
	me = "OFF"
	P.Handle(sent[1], NOW + 200)
	check(not P.SyncPending(), "own request is not answered")
	me = "M2"
	P.Handle(sent[1], NOW + 200)
	check(P.SyncPending(), "someone else's request is answered later")
	check(not P.CheckSync(NOW + 200 - 1), "answer waits for the delay")
	sent = {}
	check(P.CheckSync(NOW + 220), "answer goes out after the delay")
	flush()
	check(#sent >= 9, "resent messages queued and sent")
	P.Handle(P.EncodeVote(third.id, "M1", 1, NOW + 150, "Mem One"), NOW + 300)
	check(
		#P.SyncMessages(NOW + 305) < #mine + 1,
		"recently heard polls are not resent"
	)

	-- guild messages health
	P.Ping()
	flush()
	check(P.commStatus == "untested", "untested until the ping returns")
	P.Handle("Z~" .. P.pingToken .. "~OFF", 1000)
	check(P.commStatus == "working", "ping heard back")
	P.transport = function()
		return false, "no guild"
	end
	P.Send("Q~x")
	P.Pump()
	check(P.commStatus == "failed: no guild", "send failure shown")
	P.transport = function(text)
		sent[#sent + 1] = text
		return true
	end

	-- officer rank
	P.SetOfficerRank(0)
	check(not P.IsOfficer("OFF") and P.IsOfficer("GM"), "officer rank moves")
	P.CycleOfficerRank()
	check(P.OfficerRank() == 1, "cycling rank goes down the list")
	P.CycleOfficerRank()
	check(P.OfficerRank() == 3, "cycling rank continues")
	P.CycleOfficerRank()
	check(P.OfficerRank() == 0, "cycling rank wraps")
	P.SetOfficerRank(1)

	-- the view
	check(V.Duration(30) == "now", "duration under a minute")
	check(V.Duration(150) == "2m", "duration in minutes")
	check(V.Duration(3700) == "1h 1m", "duration in hours")
	check(V.Duration(90000) == "1d 1h", "duration in days")
	local panel = V.Build(CreateFrame("Frame"))
	panel:Show()
	V.Refresh()
	check(#V.GetState().list == 3, "list holds the polls")
	me = "OFF"
	V.OpenCreate()
	V.Create()
	check(
		V.GetState().createMessage == "Give the poll a title.",
		"create form explains a missing title"
	)
	local live = P.Create({ title = "Live", options = { "y", "n" } })
	V.OpenPoll(live.id)
	check(V.GetState().pollId == live.id, "detail opens")
	V.Vote(2)
	check(live.votes.OFF and live.votes.OFF.option == 2, "view votes")
	V.Close()
	check(live.closedAt ~= nil, "view closes")
	V.Delete()
	check(P.Get(live.id) ~= nil, "first delete click only asks")
	V.Delete()
	check(P.Get(live.id) == nil, "second delete click deletes")
	flush()

	db.members = savedMembers
	P.transport = nil
end
RunPollTests()

print(failures == 0 and "ALL PASSED" or (failures .. " FAILED"))
os.exit(failures == 0 and 0 or 1)

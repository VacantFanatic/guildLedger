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
end
function Frame:ClearAllPoints()
	self.pt = nil
end
function Frame:GetPoint()
	local p = self.pt
	return p[1], p[2], p[3], p[4], p[5]
end
function Frame:CreateTexture()
	return setmetatable({ scripts = {}, events = {} }, Frame)
end
function Frame:SetText(t)
	self.text = t
end
function Frame:GetText()
	return self.text or ""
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
	local f = setmetatable({ scripts = {}, events = {} }, Frame)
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

function CreateFrame(_, name)
	local f = setmetatable({ scripts = {}, events = {}, shown = true }, Frame)
	if name then
		_G[name] = f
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
	"UI.lua",
	"Alts.lua",
	"Roster.lua",
	"Changelog.lua",
	"Profile.lua",
	"Launcher.lua",
	"RosterView.lua",
	"AltsView.lua",
	"LogView.lua",
	"ProfileView.lua",
	"Window.lua",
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
	model[3].kind == "header" and model[4].kind == "note",
	"AltsView model ends with an empty links section"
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
	#V.MenuItems(main1) == 2 and #V.MenuItems(alt2) == 3,
	"row menu offers unlink only for alts"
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
	if rawget(f, "time") and rawget(f, "entry") and f.scripts.OnMouseUp then
		logRow = f
	end
end
check(logRow ~= nil, "a log row is painted")
logRow.scripts.OnMouseUp(logRow)
check(
	PV.Current() == logRow.entry.guid,
	"clicking a log entry opens that member's profile"
)

print(failures == 0 and "ALL PASSED" or (failures .. " FAILED"))
os.exit(failures == 0 and 0 or 1)

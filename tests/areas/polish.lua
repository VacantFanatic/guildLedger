-- Window placement, row highlight, event permissions and list reporting.
local ns, check = ...

local UI = ns.UI
local S = ns.Schedule
local SV = ns.ScheduleView
local db = GuildLedgerDB

-- which side a docked panel goes on
check(
	UI.SidecarSide(100, 900, 400, 1920) == "right",
	"a docked panel goes right of the window when it fits"
)
check(
	UI.SidecarSide(900, 1700, 400, 1920) == "left",
	"it goes left when the right side is too tight"
)
check(
	UI.SidecarSide(100, 1700, 400, 1920) == "over",
	"it overlaps only when neither side has room"
)

-- row highlight
local row = CreateFrame("Frame")
UI.RowSelect(row, true)
check(
	row.selection.fill.shown ~= false and row.selection.edge.shown ~= false,
	"a selected row shows its highlight"
)
UI.RowSelect(row, false)
check(
	row.selection.fill.shown == false and row.selection.edge.shown == false,
	"an unselected row hides it"
)

-- listeners hear about docked panels opening
local heard = 0
UI.OnSidecarChange(function()
	heard = heard + 1
end)
local panel = UI.MakePanel("GuildLedgerPolishTest", 200, 100)
UI.OpenSidecar(panel)
check(heard >= 1, "opening a docked panel tells the lists to repaint")
check(
	panel.border and #panel.border == 12,
	"every window has its boundary rings (three layers of four edge strips)"
)
panel:Hide()

-- who may edit an open event
local function invite(mine, mod, name)
	return { inviteIsMine = mine, modStatus = mod, name = name }
end
local ok, why = S.CanEditOpen({ canEdit = true, info = {}, invites = {} })
check(ok == true and why == nil, "the game's own answer is trusted")
ok = S.CanEditOpen({
	canEdit = false,
	info = {},
	invites = { invite(true, "CREATOR", "Me") },
})
check(ok == true, "being the creator on the invite list is enough")
ok = S.CanEditOpen({
	canEdit = false,
	info = {},
	invites = { invite(true, "MODERATOR", "Me") },
})
check(ok == true, "so is being a moderator")
ok, why = S.CanEditOpen({
	canEdit = false,
	info = { invitedBy = "Cailas Sorrowfield" },
	invites = { invite(true, nil, "Me") },
})
check(
	ok == false and why:find("Cailas Sorrowfield", 1, true),
	"the reason names the creator"
)
ok, why = S.CanEditOpen({ canEdit = false, info = {}, invites = {} })
check(
	ok == false and why:find("creator", 1, true),
	"a reason is given even without a creator name"
)

-- list reporting
S.CacheSignups(9001, { yes = 1, maybe = 2, no = 0 }, nil, 1000)
check(
	S.SignupSummary(9001) == "1 yes \194\183 2 maybe",
	"the list shows confirmed and tentative counts"
)
S.CacheSignups(9002, { yes = 0, maybe = 0, no = 3 }, nil, 1000)
check(S.SignupSummary(9002) == "none yet", "declines alone read as none yet")
check(S.SignupAge(9001) == 1000, "the read time is kept")
check(S.SignupSummary(9003) == nil, "unread events have no counts")
S.CacheSignups(9004, { yes = 0, maybe = 0, no = 0 }, {
	tank = 2,
	healer = 3,
	dps = 5,
}, 1000)
check(
	S.NeedsFor(9004) and S.NeedsFor(9004).healer == 3,
	"needs read from the description are remembered"
)
local rows = SV.BuildRows({
	{
		id = 9004,
		title = "A",
		type = 2,
		wall = { year = 2026, month = 12, day = 7, hour = 18, minute = 0 },
	},
	{
		id = 9005,
		title = "B",
		type = 2,
		wall = { year = 2026, month = 12, day = 8, hour = 18, minute = 0 },
	},
}, 3600)
check(rows[1].cells.needs == "T2 H3 D5", "known needs are listed")
check(rows[2].cells.needs == "", "unknown needs stay empty (shown as a dash)")
check(
	not rows[1].cells.when:find("local", 1, true),
	"the When cell no longer carries the local-time suffix"
)

-- the dungeon list includes the WoW: Forever dungeons
local have = {}
for _, inst in ipairs(ns.Instances.For(1)) do
	check(not have[inst.name], "no dungeon is listed twice: " .. inst.name)
	have[inst.name] = inst.size
end
for _, name in ipairs({
	"Hall of Thanes",
	"Ruins of Lordaeron",
	"Excavation Site: Wetlands",
	"City of Dalaran",
	"Krol'dok Stronghold",
	"The Drowned City",
	"Alcaz Prison",
	"Blackmaw Hold",
	"Shaper's Terrace",
	"Scarlet Monastery",
}) do
	check(have[name] == 5, name .. " is a five-player dungeon in the list")
end

-- dungeons carry level ranges and are sorted by them
local dungeons = ns.Instances.For(1)
local sorted = true
for i = 2, #dungeons do
	local a, b = dungeons[i - 1], dungeons[i]
	if
		a.min > b.min
		or (a.min == b.min and a.max > b.max)
		or (a.min == b.min and a.max == b.max and a.name > b.name)
	then
		sorted = false
	end
end
check(sorted, "dungeons are sorted by level range, then name")
for _, inst in ipairs(dungeons) do
	check(
		inst.min and inst.max and inst.min <= inst.max and inst.max <= 60,
		inst.name .. " has a level range"
	)
end
check(
	ns.Instances.Label(dungeons[1]) == "Hall of Thanes (13-18)",
	"the label shows the level range"
)
check(
	ns.Instances.Label({ name = "X", min = 60, max = 60 }) == "X (60)",
	"a single level shows as one number"
)
SV.OpenDialog()
check(
	SV.InstanceItems()[1].text == "Raid"
		or SV.InstanceItems()[1].text:find("(60)", 1, true),
	"raids show level 60"
)
GuildLedgerEventDialog:Hide()

-- the New event dialog shows real values and its time boxes fit them
SV.OpenDialog()
local f = SV.DialogFields()
check(
	f.hour:GetText() == "20" and f.minute:GetText() == "00",
	"the default time is shown"
)
check(
	f.hour:GetWidth() >= 44 and f.minute:GetWidth() >= 44,
	"the time boxes are wide enough for two digits"
)
check(
	f.size:GetWidth() >= 44 and f.tank:GetWidth() >= 44,
	"the number boxes are wide enough"
)
local spec = SV.ReadSpec()
check(
	spec.size == 40 and spec.needs.tank == 4 and spec.needs.healer == 10,
	"a raid starts with a 40-player group and default role needs"
)
check(
	f.size:GetText() == "40" and f.tank:GetText() == "4",
	"and the boxes show them"
)
SV.SelectType(2)
check(
	f.size:GetText() == "5"
		and f.tank:GetText() == "1"
		and f.healer:GetText() == "1"
		and f.dps:GetText() == "3",
	"switching to dungeon shows a 5-player group"
)
GuildLedgerEventDialog:Hide()

-- the announcement for a new event tells people how to sign up
local Ann = ns.Announce
local fresh
for _, t in ipairs(Ann.DEFAULT_TEMPLATES) do
	if t.id == "recruiting" then
		fresh = t
	end
end
check(fresh and fresh.name == "New event", "the call is named New event")
check(
	fresh.text:find("calendar", 1, true) and fresh.text:find("Sign Up", 1, true),
	"it says how to register on the calendar"
)
check(
	not fresh.text:find("recruiting", 1, true)
		and not fresh.text:find("Whisper", 1, true),
	"it no longer reads as a recruiting call"
)
local filled = Ann.Fill(fresh.text, {
	event = "Ruins of Lordaeron",
	date = "Tue 12-08",
	time = "18:00",
	needs = "Tanks 0/1 - Healers 1/1 - DPS 0/3",
})
check(#filled <= 255, "a filled message fits one chat line")
-- a saved copy of the old default is replaced, a customised one is kept
local savedTemplates = db.announce.templates
db.announce.templates = {
	{
		id = "recruiting",
		name = "Recruiting call",
		text = "{guild} is recruiting. We run {event} on {date}. "
			.. "Looking for: {needs}. Whisper an officer if you are interested.",
	},
	{ id = "mine", name = "Mine", text = "custom" },
}
Ann.Init()
check(
	db.announce.templates[1].text == fresh.text
		and db.announce.templates[1].name == "New event",
	"an unchanged saved recruiting call is upgraded"
)
check(
	db.announce.templates[2].text == "custom",
	"other templates are untouched"
)
db.announce.templates[1].text = "my own words"
Ann.Init()
check(
	db.announce.templates[1].text == "my own words",
	"an edited version is kept"
)
db.announce.templates = savedTemplates

-- the addon compartment entry (the game's addon menu)
check(
	type(GuildLedger_OnAddonCompartmentClick) == "function"
		and type(GuildLedger_OnAddonCompartmentEnter) == "function"
		and type(GuildLedger_OnAddonCompartmentLeave) == "function",
	"the addon compartment handlers exist"
)
GuildLedgerWindow:Hide()
GuildLedger_OnAddonCompartmentClick(nil, "LeftButton")
check(
	GuildLedgerWindow.shown,
	"clicking the compartment entry opens the window"
)
GuildLedger_OnAddonCompartmentClick(nil, "LeftButton")
check(not GuildLedgerWindow.shown, "clicking again closes it")

-- the settings gear is a flat bundled glyph, tinted, not a painted item icon
do
	local gear = GuildLedgerWindow.gear
	check(gear ~= nil and gear.icon ~= nil, "the window has a settings gear")
	local path = gear.icon.texPath or ""
	check(
		path:find("AddOns\\GuildLedger\\Media\\ui-gear.tga", 1, true),
		"the gear uses the bundled Media glyph, not an item icon"
	)
	check(not path:find("Interface\\Icons", 1, true), "no painted item icon")
	local muted, accent = ns.UI.TOKENS.textMuted, ns.UI.TOKENS.accent
	gear.scripts.OnLeave(gear) -- repaints from the current look
	check(
		gear.icon.tint
			and gear.icon.tint[1] == muted[1]
			and gear.icon.tint[3] == muted[3],
		"the gear rests in the muted text colour"
	)
	gear.scripts.OnEnter(gear)
	check(
		gear.icon.tint[1] == accent[1] and gear.icon.tint[3] == accent[3],
		"the gear turns accent on hover"
	)
	gear.scripts.OnLeave(gear)
	check(
		gear.icon.tint[1] == muted[1],
		"and back to muted when the pointer leaves"
	)
end

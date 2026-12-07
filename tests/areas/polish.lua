-- Window placement, row highlight, event permissions and list reporting.
local ns, check = ...

local UI = ns.UI
local S = ns.Schedule
local SV = ns.ScheduleView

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
	panel.border and #panel.border == 3,
	"every window has its boundary rings"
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
	"Excavation Site",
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

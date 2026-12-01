-- Raid panel: one recorded raid. Who was there, who signed up but did not
-- show, who came as a guest, with fixes for a snapshot that got it wrong.
local _, GL = ...

local Attendance = GL.Attendance
local Roster = GL.Roster
local UI = GL.UI
local T = UI.TOKENS

local RaidView = {}
GL.RaidView = RaidView

local WIDTH, HEIGHT = 380, 540
local INNER = 340
local VISIBLE, ROW_H = 10, 24
local WHEEL_STEP = 3
local CONFIRM_SECONDS = 5
local TAB_W, TAB_H, TAB_GAP = 110, 44, 5

local TABS = {
	{ key = "guild", label = "Present", colour = T.success },
	{ key = "absent", label = "No-show", colour = T.warning },
	{ key = "guests", label = "Guests", colour = T.textMuted },
}

local frame
local ui = { rows = {}, tabs = {} }
local state = {
	raidId = nil,
	filter = 1,
	offset = 0,
	lists = { guild = {}, absent = {}, guests = {} },
	message = "",
	deleteAsked = nil,
}

local function classColor(classFile)
	local colors = RAID_CLASS_COLORS
	local c = colors and classFile and colors[classFile]
	if c then
		return c.r, c.g, c.b
	end
	return T.text[1], T.text[2], T.text[3]
end

------------------------------------------------------------------------
-- Model
------------------------------------------------------------------------

-- Details for a guid: the roster entry, else what we remembered about them.
local function whoIs(guid, rosterByGuid)
	local e = rosterByGuid[guid]
	if e then
		return { name = e.name, classFile = e.classFile, level = e.level }
	end
	local m = GL.db.members[guid]
	if m then
		return {
			name = m.name,
			classFile = m.classFile or m.class,
			level = m.level,
		}
	end
	return { name = "?" }
end

-- Splits a raid into the three lists. Rows: { guid, name, classFile, level,
-- note, action = "remove" | "add" }, each sorted by name.
function RaidView.BuildLists(raid, rosterByGuid)
	local lists = { guild = {}, absent = {}, guests = {} }
	for guid, who in pairs(raid.present) do
		local inGuild = rosterByGuid[guid] ~= nil
		local row = {
			guid = guid,
			name = who.name or "?",
			classFile = who.classFile,
			level = who.level,
			action = "remove",
			note = inGuild
					and (raid.signedUp[guid] and "signed up" or "no sign-up")
				or "not in guild",
		}
		table.insert(inGuild and lists.guild or lists.guests, row)
	end
	for guid in pairs(raid.signedUp) do
		if not raid.present[guid] then
			local who = whoIs(guid, rosterByGuid)
			lists.absent[#lists.absent + 1] = {
				guid = guid,
				name = who.name,
				classFile = who.classFile,
				level = who.level,
				action = "add",
				note = "signed up",
			}
		end
	end
	for _, list in pairs(lists) do
		table.sort(list, function(a, b)
			return a.name:lower() < b.name:lower()
		end)
	end
	return lists
end

local function rosterByGuid()
	local out = {}
	for _, e in ipairs(Roster.Scan()) do
		out[e.guid] = e
	end
	return out
end

function RaidView.GetState()
	return state
end

local function rebuild()
	local raid = Attendance.Get(state.raidId)
	if not raid then
		state.lists = { guild = {}, absent = {}, guests = {} }
		return nil
	end
	state.lists = RaidView.BuildLists(raid, rosterByGuid())
	return raid
end

local function currentList()
	return state.lists[TABS[state.filter].key]
end

------------------------------------------------------------------------
-- Painting
------------------------------------------------------------------------

local function maxOffset()
	return math.max(0, #currentList() - VISIBLE)
end

local function paint()
	local raid = Attendance.Get(state.raidId)
	if not raid then
		return
	end
	ui.title:SetText(raid.title)
	ui.when:SetText(
		date("%a %m-%d %H:%M", raid.t)
			.. "  -  "
			.. (
				raid.source == "auto" and "recorded automatically"
				or "recorded by hand"
			)
	)
	for i, tab in ipairs(ui.tabs) do
		tab.number:SetText(tostring(#state.lists[TABS[i].key]))
		UI.SetButtonActive(tab, i == state.filter)
	end
	local list = currentList()
	for i, row in ipairs(ui.rows) do
		local r = list[state.offset + i]
		if r then
			row.model = r
			row.name:SetText(r.name)
			row.name:SetTextColor(classColor(r.classFile))
			row.note:SetText(r.note)
			row.button:SetText(r.action == "add" and "Add" or "Remove")
			row:Show()
		else
			row.model = nil
			row:Hide()
		end
	end
	ui.empty:SetShown(#list == 0)
	local asked = state.deleteAsked
		and (GetTime() - state.deleteAsked) <= CONFIRM_SECONDS
	ui.deleteBtn:SetText(asked and "Click again to delete" or "Delete raid")
	UI.SetButtonStyle(ui.deleteBtn, asked and "danger" or nil)
	ui.message:SetText(state.message)
end

local function update()
	rebuild()
	state.offset = math.min(state.offset, maxOffset())
	paint()
end

------------------------------------------------------------------------
-- Actions
------------------------------------------------------------------------

function RaidView.SetFilter(index)
	if TABS[index] then
		state.filter, state.offset = index, 0
		paint()
	end
end

-- Remove a member from the record, or add a no-show to it.
function RaidView.Toggle(row)
	if row.action == "remove" then
		Attendance.SetPresent(state.raidId, row.guid, false)
	else
		Attendance.SetPresent(state.raidId, row.guid, true, {
			name = row.name,
			classFile = row.classFile,
			level = row.level,
		})
	end
end

-- Two clicks, like deleting an event: the first asks, the second deletes.
function RaidView.Delete()
	local raid = Attendance.Get(state.raidId)
	if not raid then
		return
	end
	local now = GetTime()
	if state.deleteAsked and now - state.deleteAsked <= CONFIRM_SECONDS then
		state.deleteAsked = nil
		Attendance.Delete(state.raidId)
		GL.Print("Deleted the raid record for " .. raid.title .. ".")
		frame:Hide()
		return
	end
	state.deleteAsked = now
	state.message = string.format(
		'Delete "%s"? Click the red button again within %d seconds.',
		raid.title,
		CONFIRM_SECONDS
	)
	paint()
end

------------------------------------------------------------------------
-- Building the frame
------------------------------------------------------------------------

local function buildRow(parent, index)
	local row = CreateFrame("Frame", nil, parent)
	row:SetSize(INNER, ROW_H)
	row:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -(index - 1) * ROW_H)
	if index % 2 == 0 then
		local stripe = row:CreateTexture(nil, "BACKGROUND")
		stripe:SetAllPoints()
		stripe:SetColorTexture(1, 1, 1, 0.04)
	end
	row.name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	row.name:SetPoint("LEFT", 4, 0)
	row.name:SetWidth(150)
	row.name:SetJustifyH("LEFT")
	row.name:SetWordWrap(false)
	row.note = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	row.note:SetPoint("LEFT", 158, 0)
	row.note:SetWidth(100)
	row.note:SetJustifyH("LEFT")
	UI.SetColor(row.note, T.textFaint)
	row.button = UI.MakeButton(row, 70, function()
		if row.model then
			RaidView.Toggle(row.model)
		end
	end, 20)
	row.button:SetPoint("RIGHT", row, "RIGHT", 0, 0)
	row:Hide()
	return row
end

local function build()
	frame = UI.MakePanel("GuildLedgerRaid", WIDTH, HEIGHT)
	frame:SetScript("OnHide", function()
		state.raidId, state.deleteAsked = nil, nil
	end)
	frame:EnableMouseWheel(true)
	frame:SetScript("OnMouseWheel", function(_, delta)
		state.offset = math.max(
			0,
			math.min(maxOffset(), state.offset - delta * WHEEL_STEP)
		)
		paint()
	end)

	ui.title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	ui.title:SetPoint("TOPLEFT", 16, -16)
	ui.title:SetWidth(INNER - 24)
	ui.title:SetJustifyH("LEFT")
	ui.when = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	ui.when:SetPoint("TOPLEFT", ui.title, "BOTTOMLEFT", 0, -4)
	UI.SetColor(ui.when, T.textMuted)

	local tabRow = CreateFrame("Frame", nil, frame)
	tabRow:SetSize(INNER, TAB_H)
	tabRow:SetPoint("TOPLEFT", ui.when, "BOTTOMLEFT", 0, -16)
	for i, tab in ipairs(TABS) do
		local t = UI.MakeStatTab(
			tabRow,
			TAB_W,
			TAB_H,
			tab.label,
			tab.colour,
			function()
				RaidView.SetFilter(i)
			end
		)
		t:SetPoint("TOPLEFT", tabRow, "TOPLEFT", (i - 1) * (TAB_W + TAB_GAP), 0)
		ui.tabs[i] = t
	end

	local rows = CreateFrame("Frame", nil, frame)
	rows:SetPoint("TOPLEFT", tabRow, "BOTTOMLEFT", 0, -8)
	rows:SetSize(INNER, VISIBLE * ROW_H)
	for i = 1, VISIBLE do
		ui.rows[i] = buildRow(rows, i)
	end
	ui.empty = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	ui.empty:SetPoint("TOPLEFT", rows, "TOPLEFT", 4, -6)
	ui.empty:SetText("Nobody here.")
	UI.SetColor(ui.empty, T.textFaint)

	ui.message =
		frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	ui.message:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 16, 52)
	ui.message:SetWidth(INNER)
	ui.message:SetJustifyH("LEFT")
	UI.SetColor(ui.message, T.warning)

	ui.deleteBtn = UI.MakeButton(frame, 170, RaidView.Delete, 26)
	ui.deleteBtn:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 16, 16)

	Attendance.Subscribe(function()
		if frame:IsShown() and state.raidId then
			if Attendance.Get(state.raidId) then
				update()
			else
				frame:Hide()
			end
		end
	end)
end

-- Opens a recorded raid beside the main window.
function RaidView.Open(raidId)
	if not frame then
		build()
	end
	state.raidId, state.filter, state.offset = raidId, 1, 0
	state.message, state.deleteAsked = "", nil
	UI.OpenSidecar(frame)
	update()
end

function RaidView.Current()
	if frame and frame:IsShown() then
		return state.raidId
	end
	return nil
end

-- Raids tab: attendance rates per member, and the list of recorded raids.
-- Record your group with the button here, with Start raid in an event's
-- sign-ups, or let it record by itself ten minutes after an event starts.
local _, GL = ...

local Attendance = GL.Attendance
local Roster = GL.Roster
local UI = GL.UI
local T = UI.TOKENS

local AttendanceView = {}
GL.AttendanceView = AttendanceView

local MAX_ROWS, DEFAULT_ROWS, ROW_H = 40, 13, 24
local visible = DEFAULT_ROWS
local PANEL_WIDTH = UI.CONTENT_W
local WHEEL_STEP = 3
local STRIP_CELLS, CELL_W, CELL_GAP = 8, 12, 3

local MEMBER_COLS = {
	{ x = 4, w = 170, label = "Name" },
	{ x = 178, w = 64, label = "Attended", center = true },
	{ x = 246, w = 50, label = "Rate", center = true },
	{ x = 304, w = STRIP_CELLS * (CELL_W + CELL_GAP), label = "Last 8 raids" },
	{ x = 440, w = 80, label = "Last raid" },
}
local RAID_COLS = {
	{ x = 4, w = 120, label = "Date" },
	{ x = 128, w = 220, label = "Raid" },
	{ x = 352, w = 80, label = "Present", center = true },
	{ x = 436, w = 90, label = "Signed up", center = true },
	{ x = 530, w = 70, label = "Recorded" },
}

local state = {
	members = {},
	raids = {},
	offset = 0,
	message = "",
	focus = nil,
}
local ui = { memberRows = {}, raidRows = {}, headers = {} }

local classColor = UI.ClassColor

local function rateColour(pct)
	if pct >= Attendance.GOOD_PCT then
		return T.success
	elseif pct >= Attendance.OK_PCT then
		return T.warning
	end
	return T.danger
end

local function view()
	return Attendance.Settings().view
end

local function activeList()
	return view() == "raids" and state.raids or state.members
end

------------------------------------------------------------------------
-- Model
------------------------------------------------------------------------

local function compute()
	local s = Attendance.Settings()
	local roster = Roster.Scan()
	local raids = Attendance.Raids()
	state.members = Attendance.Compute(
		raids,
		roster,
		{ alts = GL.db.alts },
		{ window = s.window, groupAlts = true }
	)
	state.raids = {}
	for i = #raids, 1, -1 do
		state.raids[#state.raids + 1] = raids[i]
	end
end

function AttendanceView.GetMembers()
	return state.members
end

function AttendanceView.GetRaids()
	return state.raids
end

-- Records your group now. Returns true, or false and a message.
function AttendanceView.RecordNow()
	local now = time()
	local ev = Attendance.NearestEvent(now)
	local info = { source = "manual" }
	if ev then
		info.eventId, info.title, info.t = ev.id, ev.title, ev.ts
	else
		info.title = "Raid " .. date("%m-%d", now)
	end
	local raid, err, updated = Attendance.RecordGroup(info, now)
	if not raid then
		state.message = err
		return false, err
	end
	local count = 0
	for _ in pairs(raid.present) do
		count = count + 1
	end
	state.message = string.format(
		"%s %s: %d in the group.",
		updated and "Updated" or "Recorded",
		raid.title,
		count
	)
	return true
end

------------------------------------------------------------------------
-- Painting
------------------------------------------------------------------------

local function maxOffset()
	return math.max(0, #activeList() - visible)
end

local function paintHeaders(cols)
	for i, h in ipairs(ui.headers) do
		local col = cols[i]
		if col then
			h:ClearAllPoints()
			h:SetPoint("TOPLEFT", ui.table, "TOPLEFT", col.x, 0)
			h:SetWidth(col.w)
			h:SetJustifyH(col.center and "CENTER" or "LEFT")
			h:SetText(col.label)
			h:Show()
		else
			h:Hide()
		end
	end
end

local function paintMemberRow(row, r)
	UI.RowSelect(row, state.focus ~= nil and r.key == state.focus)
	row.name:SetText(r.name)
	row.name:SetTextColor(classColor(r.classFile))
	row.attended:SetText(string.format("%d/%d", r.attended, r.eligible))
	row.pct:SetText(r.pct .. "%")
	UI.SetColor(row.pct, rateColour(r.pct))
	local first = math.max(1, #r.recent - STRIP_CELLS + 1)
	for i = 1, STRIP_CELLS do
		local cell = row.cells[i]
		local st = r.recent[first + i - 1]
		if st == "yes" then
			UI.Fill(cell, T.success)
			cell:Show()
		elseif st == "no" then
			UI.Fill(cell, UI.TW.gray600)
			cell:Show()
		elseif st == "na" then
			UI.Fill(cell, UI.Alpha(UI.TW.gray700, 0.4))
			cell:Show()
		else
			cell:Hide()
		end
	end
	row.last:SetText(r.last and date("%m-%d", r.last) or "-")
end

local function paintRaidRow(row, raid)
	local present, signed = 0, 0
	for _ in pairs(raid.present) do
		present = present + 1
	end
	for _ in pairs(raid.signedUp) do
		signed = signed + 1
	end
	UI.RowSelect(row, GL.RaidView.Current() == raid.id)
	row.date:SetText(date("%m-%d %H:%M", raid.t))
	row.title:SetText(raid.title)
	row.present:SetText(tostring(present))
	row.signed:SetText(signed > 0 and tostring(signed) or "-")
	row.source:SetText(raid.source)
end

local function paint()
	local s = Attendance.Settings()
	local members = view() == "members"
	UI.SetButtonActive(ui.membersBtn, members)
	UI.SetButtonActive(ui.raidsBtn, not members)
	ui.windowBtn:SetText(
		s.window == 0 and "Window: all raids"
			or string.format("Window: last %d", s.window)
	)
	ui.autoBtn:SetText(s.auto and "Auto-record: on" or "Auto-record: off")
	UI.SetButtonActive(ui.autoBtn, s.auto)
	ui.hint:SetText(
		members
				and "Counts raids since each member joined. Alts count toward their main."
			or "Click a raid to see who was there and to fix mistakes."
	)

	paintHeaders(members and MEMBER_COLS or RAID_COLS)
	local list = activeList()
	for i = 1, MAX_ROWS do
		local m, r = ui.memberRows[i], ui.raidRows[i]
		local item = i <= visible and list[state.offset + i]
		if members then
			r:Hide()
			if item then
				m.model = item
				paintMemberRow(m, item)
				m:Show()
			else
				m:Hide()
			end
		else
			m:Hide()
			if item then
				r.model = item
				paintRaidRow(r, item)
				r:Show()
			else
				r:Hide()
			end
		end
	end
	ui.empty:SetShown(#list == 0)
	ui.status:SetText(state.message)
end

function AttendanceView.Reload()
	compute()
	state.offset = math.min(state.offset, maxOffset())
	paint()
end

-- Opens the member list scrolled to (and marking) one member; an alt shows
-- as their main. Used by the roster profile's "Attendance" link.
function AttendanceView.FocusMember(guid)
	state.focus = GL.db.alts[guid] or guid
	Attendance.SetView("members")
	compute()
	state.offset = 0
	for i, m in ipairs(state.members) do
		if m.key == state.focus then
			state.offset = i - 1
		end
	end
	state.offset = math.min(state.offset, maxOffset())
	paint()
end

function AttendanceView.FocusedGuid()
	return state.focus
end

function AttendanceView.SetView(name)
	state.offset = 0
	Attendance.SetView(name)
end

------------------------------------------------------------------------
-- Building the tab
------------------------------------------------------------------------

local function textCell(row, key, x, w, center, font)
	local fs =
		row:CreateFontString(nil, "OVERLAY", font or "GameFontHighlightSmall")
	fs:SetPoint("LEFT", row, "LEFT", x, 0)
	fs:SetWidth(w)
	fs:SetJustifyH(center and "CENTER" or "LEFT")
	fs:SetWordWrap(false)
	row[key] = fs
	return fs
end

local function stripe(row, index)
	UI.Stripe(row, index)
end

local function buildMemberRow(parent, index)
	local row = CreateFrame("Frame", nil, parent)
	row:SetSize(PANEL_WIDTH, ROW_H)
	row:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -(index - 1) * ROW_H)
	stripe(row, index)
	textCell(row, "name", MEMBER_COLS[1].x, MEMBER_COLS[1].w)
	textCell(row, "attended", MEMBER_COLS[2].x, MEMBER_COLS[2].w, true)
	textCell(row, "pct", MEMBER_COLS[3].x, MEMBER_COLS[3].w, true)
	textCell(row, "last", MEMBER_COLS[5].x, MEMBER_COLS[5].w)
	UI.SetColor(row.attended, T.textMuted)
	UI.SetColor(row.last, T.textMuted)
	row.cells = {}
	for i = 1, STRIP_CELLS do
		local cell = row:CreateTexture(nil, "ARTWORK")
		cell:SetSize(CELL_W, 10)
		cell:SetPoint(
			"LEFT",
			row,
			"LEFT",
			MEMBER_COLS[4].x + (i - 1) * (CELL_W + CELL_GAP),
			0
		)
		row.cells[i] = cell
	end
	row:Hide()
	return row
end

local function buildRaidRow(parent, index)
	local row = CreateFrame("Frame", nil, parent)
	row:SetSize(PANEL_WIDTH, ROW_H)
	row:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -(index - 1) * ROW_H)
	row:EnableMouse(true)
	stripe(row, index)
	local hover = row:CreateTexture(nil, "HIGHLIGHT")
	hover:SetAllPoints()
	UI.Fill(hover, T.hover)
	textCell(row, "date", RAID_COLS[1].x, RAID_COLS[1].w)
	textCell(row, "title", RAID_COLS[2].x, RAID_COLS[2].w)
	textCell(row, "present", RAID_COLS[3].x, RAID_COLS[3].w, true)
	textCell(row, "signed", RAID_COLS[4].x, RAID_COLS[4].w, true)
	textCell(row, "source", RAID_COLS[5].x, RAID_COLS[5].w)
	UI.SetColor(row.date, T.textMuted)
	UI.SetColor(row.source, T.textHint)
	row:SetScript("OnMouseUp", function(self)
		if self.model then
			GL.RaidView.Open(self.model.id)
		end
	end)
	row:Hide()
	return row
end

function AttendanceView.Build(parent)
	local panel = UI.ContentPanel(parent)
	UI.OnSidecarChange(function()
		if ui.empty and panel:IsShown() then
			paint()
		end
	end)
	panel:EnableMouseWheel(true)
	panel:SetScript("OnMouseWheel", function(_, delta)
		state.offset = math.max(
			0,
			math.min(maxOffset(), state.offset - delta * WHEEL_STEP)
		)
		paint()
	end)

	-- Row 1: which list, what to count, record
	ui.membersBtn = UI.MakeButton(panel, 100, function()
		AttendanceView.SetView("members")
	end, UI.BTN_H)
	ui.membersBtn:SetText("Members")
	ui.membersBtn:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, 0)
	ui.raidsBtn = UI.MakeButton(panel, 100, function()
		AttendanceView.SetView("raids")
	end, UI.BTN_H)
	ui.raidsBtn:SetText("Raids")
	ui.raidsBtn:SetPoint("LEFT", ui.membersBtn, "RIGHT", 4, 0)

	ui.recordBtn = UI.MakeButton(panel, 120, function()
		AttendanceView.RecordNow()
		AttendanceView.Reload()
	end, 24, "primary")
	ui.recordBtn:SetText("Record now")
	ui.recordBtn:SetPoint("TOPRIGHT", panel, "TOPRIGHT", 0, 0)
	ui.autoBtn = UI.MakeButton(panel, 130, Attendance.ToggleAuto, UI.BTN_H)
	ui.autoBtn:SetPoint("RIGHT", ui.recordBtn, "LEFT", -6, 0)
	ui.windowBtn = UI.MakeButton(panel, 130, Attendance.CycleWindow, UI.BTN_H)
	ui.windowBtn:SetPoint("RIGHT", ui.autoBtn, "LEFT", -6, 0)

	ui.hint = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	ui.hint:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, -36)
	UI.SetColor(ui.hint, T.textMuted)

	-- Table
	ui.table = CreateFrame("Frame", nil, panel)
	ui.table:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, -60)
	ui.table:SetSize(PANEL_WIDTH, 20)
	for i = 1, 5 do
		local h =
			ui.table:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
		ui.headers[i] = h
	end
	local rows = CreateFrame("Frame", nil, panel)
	rows:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, -82)
	rows:SetSize(PANEL_WIDTH, visible * ROW_H)
	UI.BoxAround(panel, rows, 1)
	for i = 1, MAX_ROWS do
		ui.memberRows[i] = buildMemberRow(rows, i)
		ui.raidRows[i] = buildRaidRow(rows, i)
	end

	ui.empty = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	ui.empty:SetPoint("TOPLEFT", panel, "TOPLEFT", 4, -100)
	ui.empty:SetWidth(540)
	ui.empty:SetJustifyH("LEFT")
	ui.empty:SetText(
		"No raids recorded yet. Join your raid group and press Record now, "
			.. "or open an event's sign-ups and press Start raid."
	)
	UI.SetColor(ui.empty, T.textHint)

	ui.status = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	ui.status:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 0, 0)
	UI.SetColor(ui.status, T.success)

	panel:SetScript("OnSizeChanged", function()
		visible = UI.FitRows(panel, 82, ROW_H, 24, MAX_ROWS, DEFAULT_ROWS)
		rows:SetHeight(visible * ROW_H)
		paint()
	end)
	panel:SetScript("OnShow", AttendanceView.Reload)
	Attendance.Subscribe(function()
		if panel:IsShown() then
			AttendanceView.Reload()
		end
	end)
	ui.panel = panel
	return panel
end

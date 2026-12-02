-- Sign-ups panel: who is coming to an event, role fit, who has not signed
-- up, your own answer and (for officers) deleting the event. Opens beside
-- the main window when you click an event on the Schedule tab.
--
-- Layout, top to bottom: title and time, role bars, your answer, four stat
-- tabs (they also pick which list is shown), the list.
local _, GL = ...

local Schedule = GL.Schedule
local Signups = GL.Signups
local Roster = GL.Roster
local Attendance = GL.Attendance
local UI = GL.UI
local T = UI.TOKENS

local SignupView = {}
GL.SignupView = SignupView

local WIDTH, HEIGHT = 380, 590
local INNER = 340
local VISIBLE, ROW_H = 10, 20
local WHEEL_STEP = 3
local CONFIRM_SECONDS = 5
local BAR_W = 180
local TAB_W, TAB_H, TAB_GAP = 82, 44, 4

-- The four tabs: which list, its caption and the colour of its number.
local FILTERS = {
	{ key = "yes", label = "Signed up", colour = T.success },
	{ key = "maybe", label = "Tentative", colour = T.warning },
	{ key = "no", label = "Declined", colour = T.danger },
	{ key = "missing", label = "No reply", colour = T.textMuted },
}

local ANSWERS = {
	{ kind = "signup", label = "Sign up", group = "yes" },
	{ kind = "tentative", label = "Tentative", group = "maybe" },
	{ kind = "decline", label = "Decline", group = "no" },
}

local frame
local ui = { rows = {}, answerBtns = {}, tabs = {} }
local state = {
	eventId = nil,
	data = nil,
	model = nil,
	filter = 1,
	offset = 0,
	rows = {},
	loading = false,
	message = "",
	deleteAsked = nil,
	removing = false,
	removeMethod = 1,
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
-- Model and rows
------------------------------------------------------------------------

local function rosterNow()
	local list = GL.RosterView and GL.RosterView.GetAll() or {}
	if #list == 0 then
		list = Roster.Scan()
	end
	return list
end

local function rebuild()
	local t = state.data.info and state.data.info.time
	local when = (t and t.year and Schedule.WallToLocal(t)) or time()
	state.model = Signups.Build(state.data, {
		isAway = function(guid)
			return GL.Absences.IsAway(guid, when) ~= nil
		end,
		roster = rosterNow(),
		alts = GL.db.alts,
		profiles = GL.db.profiles,
	})
	Schedule.CacheSignups(state.eventId, state.model.counts)
end

-- The rows for one filter: { name, classFile, level, col3, col4, tooltip }.
function SignupView.RowsFor(model, key)
	local rows = {}
	if key == "missing" then
		for _, e in ipairs(model.notSignedUp) do
			rows[#rows + 1] = {
				name = e.name,
				classFile = e.classFile,
				level = e.level,
				col3 = e.rank,
				col4 = (Roster.LastSeen(e)),
				tooltip = { "Has not answered" },
			}
		end
		return rows
	end
	for _, r in ipairs(model.rows) do
		if r.group == key then
			local tooltip = {
				string.format("%s (code %s)", r.statusText, tostring(r.status)),
			}
			if r.role then
				tooltip[#tooltip + 1] = string.format(
					"Role: %s (from %s)",
					r.role,
					r.roleSource == "class" and "class, a guess"
						or ("your " .. r.roleSource)
				)
			else
				tooltip[#tooltip + 1] =
					"Role unknown. Tag them tank, healer or dps in their profile."
			end
			if r.notes ~= "" then
				tooltip[#tooltip + 1] = "Note: " .. r.notes
			end
			rows[#rows + 1] = {
				name = r.name,
				classFile = r.classFile,
				level = r.level,
				col3 = r.role or "?",
				col4 = r.statusText,
				tooltip = tooltip,
			}
		end
	end
	return rows
end

-- The description without the "Needs:" line (the bars already show it).
function SignupView.DescriptionText(description)
	local text = (description or ""):gsub("\n?[Nn]eeds:[^\n]*", "")
	return (text:gsub("^\n+", ""):gsub("\n", "  "))
end

-- The line under the role bars: what is missing or unknown.
function SignupView.FitNote(model)
	if not model.fit then
		return "No role needs are set on this event."
	end
	if model.roles.unassigned > 0 then
		return string.format(
			"%d without a known role. Tag them tank, healer or dps in their profile.",
			model.roles.unassigned
		)
	end
	return ""
end

function SignupView.GetState()
	return state
end

------------------------------------------------------------------------
-- Painting
------------------------------------------------------------------------

local function maxOffset()
	return math.max(0, #state.rows - VISIBLE)
end

local function paintFit(model)
	ui.fitBox:SetFit(model and model.fit)
end

local function paintTabs(model)
	local counts = model
			and {
				model.counts.yes,
				model.counts.maybe,
				model.counts.no,
				#model.notSignedUp,
			}
		or { 0, 0, 0, 0 }
	for i, tab in ipairs(ui.tabs) do
		tab.number:SetText(model and tostring(counts[i]) or "-")
		UI.SetButtonActive(tab, i == state.filter)
	end
end

local function paintDelete(data)
	if not data.canEdit then
		ui.deleteBtn:Hide()
		return
	end
	ui.deleteBtn:Show()
	local asked = state.deleteAsked
		and (GetTime() - state.deleteAsked) <= CONFIRM_SECONDS
	if state.removing then
		ui.deleteBtn:SetText("Deleting...")
		ui.deleteBtn:Disable()
	else
		ui.deleteBtn:Enable()
		ui.deleteBtn:SetText(
			asked and "Click again to delete" or "Delete event"
		)
	end
	UI.SetButtonStyle(ui.deleteBtn, asked and "danger" or nil)
end

local function paint()
	local model, data = state.model, state.data
	paintTabs(model)
	if not model then
		ui.title:SetText("Sign-ups")
		ui.when:SetText(state.loading and "Loading sign-ups..." or "")
		ui.desc:SetText("")
		ui.fit:SetText("")
		paintFit(nil)
		ui.mine:SetText("")
		for _, b in pairs(ui.answerBtns) do
			b:Disable()
			UI.SetButtonActive(b, false)
		end
		ui.deleteBtn:Hide()
		for _, row in ipairs(ui.rows) do
			row:Hide()
		end
		ui.empty:SetText("")
		ui.message:SetText(state.message)
		return
	end

	local info = data.info
	local offset = Schedule.CalendarOffset()
	ui.title:SetText(info.title or "Event")
	local t = info.time
	ui.when:SetText(
		t and (Schedule.DateText(t) .. "  " .. Schedule.TimeText(t, offset))
			or ""
	)
	ui.desc:SetText(SignupView.DescriptionText(info.description))
	paintFit(model)
	ui.fit:SetText(SignupView.FitNote(model))

	local mine = model.mine
	if mine then
		ui.mine:SetText("You: " .. mine.statusText)
	else
		ui.mine:SetText("You have not answered yet.")
	end
	for _, answer in ipairs(ANSWERS) do
		local b = ui.answerBtns[answer.kind]
		b:Enable()
		UI.SetButtonActive(b, mine ~= nil and mine.group == answer.group)
	end

	for i, row in ipairs(ui.rows) do
		local r = state.rows[state.offset + i]
		if r then
			row.model = r
			row.cells.name:SetText(r.name)
			row.cells.name:SetTextColor(classColor(r.classFile))
			row.cells.level:SetText(tostring(r.level or ""))
			row.cells.col3:SetText(r.col3 or "")
			row.cells.col4:SetText(r.col4 or "")
			row:Show()
		else
			row.model = nil
			row:Hide()
		end
	end
	local emptyText = #state.rows == 0
			and ("Nobody in " .. FILTERS[state.filter].label:lower() .. ".")
		or ""
	if
		emptyText ~= ""
		and FILTERS[state.filter].key == "missing"
		and state.model
		and #state.model.away > 0
	then
		emptyText = emptyText
			.. string.format(" %d away and left out.", #state.model.away)
	end
	ui.empty:SetText(emptyText)

	paintDelete(data)
	ui.message:SetText(state.message)
end

local function refreshRows()
	state.rows = state.model
			and SignupView.RowsFor(state.model, FILTERS[state.filter].key)
		or {}
	state.offset = math.min(state.offset, maxOffset())
end

local function update()
	refreshRows()
	paint()
end

------------------------------------------------------------------------
-- Actions
------------------------------------------------------------------------

-- Reads the open event again (after someone signed up or you answered).
local function reread()
	if not (frame and frame:IsShown() and state.data) then
		return
	end
	local data = Schedule.ReadOpenEvent()
	if data then
		data.event = state.data.event
		state.data = data
		rebuild()
		update()
	end
end

local function respond(kind)
	local ok, err = Schedule.Respond(kind)
	state.message = ok and "Answer sent. Waiting for the game..." or err
	paint()
end

function SignupView.Respond(kind)
	respond(kind)
end

-- Records the people in your group as this event's attendance, keeping who
-- had signed up so the raid record can show no-shows.
-- Hides Start raid for ranks that may not record raids.
function SignupView.ApplyPermissions()
	if ui.announceBtn then
		ui.announceBtn:SetShown(GL.Permissions.Can("announce"))
	end
	if ui.startBtn then
		ui.startBtn:SetShown(GL.Permissions.Can("startRaid"))
	end
end

-- Opens the composer filled in for this event.
function SignupView.Announce()
	if not (state.data and state.data.info) then
		return
	end
	local offset = Schedule.CalendarOffset()
	GL.AnnounceView.Open(
		GL.Announce.EventVars(state.data.info, state.model, offset)
	)
end

function SignupView.StartRaid()
	if not (state.data and state.model) then
		return
	end
	local signedUp = {}
	for _, r in ipairs(state.model.rows) do
		if (r.group == "yes" or r.group == "maybe") and r.guid then
			signedUp[r.guid] = true
		end
	end
	local event = state.data.event
	local title = state.data.info.title or "Raid"
	local raid, err, updated = Attendance.RecordGroup({
		eventId = state.eventId,
		title = title,
		t = event and event.ts,
		signedUp = signedUp,
		source = "manual",
	})
	if raid then
		local count = 0
		for _ in pairs(raid.present) do
			count = count + 1
		end
		state.message = string.format(
			"%s attendance for %s: %d in the group.",
			updated and "Updated" or "Recorded",
			title,
			count
		)
	else
		state.message = err
	end
	paint()
end

function SignupView.SetFilter(index)
	if FILTERS[index] then
		state.filter = index
		state.offset = 0
		update()
	end
end

function SignupView.CycleFilter()
	SignupView.SetFilter(state.filter % #FILTERS + 1)
end

-- Two clicks: the first asks (the button turns red and says so), the second
-- sends the delete and then checks that the game really removed the event.
-- If it did not, the next attempt uses the other delete method.
function SignupView.Delete()
	if state.removing or not (state.data and state.data.canEdit) then
		return
	end
	local title = state.data.info.title or "this event"
	local now = GetTime()
	if state.deleteAsked and now - state.deleteAsked <= CONFIRM_SECONDS then
		state.deleteAsked = nil
		local method = state.removeMethod
		local ok, err = Schedule.RemoveOpenEvent(method, state.data.event.ref)
		if not ok then
			state.message = err
			paint()
			return
		end
		state.removing = true
		state.message = "Delete sent. Waiting for the game to confirm..."
		local eventId = state.eventId
		Schedule.WatchRemoval(eventId, function(gone)
			state.removing = false
			if gone then
				Schedule.SetStatus("Deleted " .. title .. ".")
				Schedule.RequestData()
				frame:Hide()
				return
			end
			state.removeMethod = method % 2 + 1
			state.message =
				"The game did not remove the event. Delete again to try another way, or delete it in the game calendar."
			paint()
		end)
	else
		state.deleteAsked = now
		state.message = string.format(
			'Delete "%s"? Click the red button again within %d seconds to confirm.',
			title,
			CONFIRM_SECONDS
		)
	end
	paint()
end

------------------------------------------------------------------------
-- Building the frame
------------------------------------------------------------------------

local function showRowTooltip(row)
	local r = row.model
	if not r then
		return
	end
	GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
	GameTooltip:AddLine(r.name, classColor(r.classFile))
	for _, line in ipairs(r.tooltip or {}) do
		GameTooltip:AddLine(line, 0.8, 0.8, 0.8, true)
	end
	GameTooltip:Show()
end

local function buildRow(parent, index)
	local row = CreateFrame("Frame", nil, parent)
	row:SetSize(INNER, ROW_H)
	row:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -(index - 1) * ROW_H)
	row:EnableMouse(true)
	if index % 2 == 0 then
		local stripe = row:CreateTexture(nil, "BACKGROUND")
		stripe:SetAllPoints()
		stripe:SetColorTexture(1, 1, 1, 0.04)
	end
	row.cells = {}
	local x = 4
	for _, col in ipairs({
		{ key = "name", width = 150 },
		{ key = "level", width = 28, center = true },
		{ key = "col3", width = 70 },
		{ key = "col4", width = 80 },
	}) do
		local fs =
			row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		fs:SetPoint("LEFT", row, "LEFT", x, 0)
		fs:SetWidth(col.width)
		fs:SetJustifyH(col.center and "CENTER" or "LEFT")
		fs:SetWordWrap(false)
		row.cells[col.key] = fs
		x = x + col.width + 4
	end
	row:SetScript("OnEnter", showRowTooltip)
	row:SetScript("OnLeave", function()
		GameTooltip:Hide()
	end)
	row:Hide()
	return row
end

local function buildTab(parent, index, filter)
	local tab = UI.MakeStatTab(
		parent,
		TAB_W,
		TAB_H,
		filter.label,
		filter.colour,
		function()
			SignupView.SetFilter(index)
		end
	)
	tab:SetPoint(
		"TOPLEFT",
		parent,
		"TOPLEFT",
		(index - 1) * (TAB_W + TAB_GAP),
		0
	)
	return tab
end

local function build()
	frame = UI.MakePanel("GuildLedgerSignups", WIDTH, HEIGHT)
	frame:SetScript("OnHide", function()
		Schedule.CloseOpenEvent()
		state.eventId, state.data, state.model = nil, nil, nil
		state.loading, state.deleteAsked, state.removing = false, nil, false
	end)
	frame:EnableMouseWheel(true)
	frame:SetScript("OnMouseWheel", function(_, delta)
		state.offset = math.max(
			0,
			math.min(maxOffset(), state.offset - delta * WHEEL_STEP)
		)
		paint()
	end)

	local last
	local function text(font, gap, width, rgb)
		local fs = frame:CreateFontString(nil, "OVERLAY", font)
		if last then
			fs:SetPoint("TOPLEFT", last, "BOTTOMLEFT", 0, -(gap or 8))
		else
			fs:SetPoint("TOPLEFT", frame, "TOPLEFT", 16, -16)
		end
		fs:SetWidth(width or INNER)
		fs:SetJustifyH("LEFT")
		if rgb then
			UI.SetColor(fs, rgb)
		end
		last = fs
		return fs
	end

	ui.title = text("GameFontNormalLarge", 0, INNER - 24)
	ui.when = text("GameFontHighlight", 4)
	ui.desc = text("GameFontHighlightSmall", 4, INNER, T.textMuted)

	-- Role bars
	ui.fitBox = UI.MakeFitBars(frame, BAR_W)
	ui.fitBox:SetPoint("TOPLEFT", last, "BOTTOMLEFT", 0, -12)
	last = ui.fitBox
	ui.fit = text("GameFontHighlightSmall", 4, INNER, T.textMuted)

	-- Your answer
	ui.mine = text("GameFontHighlight", 12)
	for i, answer in ipairs(ANSWERS) do
		local b = UI.MakeButton(frame, 108, function()
			respond(answer.kind)
		end, 24)
		b:SetText(answer.label)
		if i == 1 then
			b:SetPoint("TOPLEFT", ui.mine, "BOTTOMLEFT", 0, -8)
		else
			b:SetPoint(
				"LEFT",
				ui.answerBtns[ANSWERS[i - 1].kind],
				"RIGHT",
				8,
				0
			)
		end
		ui.answerBtns[answer.kind] = b
	end

	-- Stat tabs, then the list they filter
	local tabRow = CreateFrame("Frame", nil, frame)
	tabRow:SetSize(INNER, TAB_H)
	tabRow:SetPoint(
		"TOPLEFT",
		ui.answerBtns[ANSWERS[1].kind],
		"BOTTOMLEFT",
		0,
		-16
	)
	for i, filter in ipairs(FILTERS) do
		ui.tabs[i] = buildTab(tabRow, i, filter)
	end

	local rows = CreateFrame("Frame", nil, frame)
	rows:SetPoint("TOPLEFT", tabRow, "BOTTOMLEFT", 0, -8)
	rows:SetSize(INNER, VISIBLE * ROW_H)
	for i = 1, VISIBLE do
		ui.rows[i] = buildRow(rows, i)
	end
	ui.empty = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	ui.empty:SetPoint("TOPLEFT", rows, "TOPLEFT", 4, -6)
	UI.SetColor(ui.empty, T.textFaint)

	ui.message =
		frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	ui.message:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 16, 52)
	ui.message:SetWidth(INNER)
	ui.message:SetJustifyH("LEFT")
	UI.SetColor(ui.message, T.warning)

	ui.deleteBtn = UI.MakeButton(frame, 150, SignupView.Delete, 26)
	ui.deleteBtn:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 16, 16)
	local startBtn =
		UI.MakeButton(frame, 100, SignupView.StartRaid, 26, "primary")
	startBtn:SetText("Start raid")
	startBtn:SetPoint("LEFT", ui.deleteBtn, "RIGHT", 8, 0)
	ui.startBtn = startBtn
	ui.announceBtn = UI.MakeButton(frame, 84, SignupView.Announce, 22)
	ui.announceBtn:SetText("Announce")
	ui.announceBtn:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -34, -12)
	local refresh = UI.MakeButton(frame, 70, function()
		reread()
	end, 26)
	refresh:SetText("Refresh")
	refresh:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -16, 16)

	Schedule.SubscribeInvites(reread)
end

-- Opens the sign-ups of an event beside the main window.
function SignupView.Open(eventId)
	if not frame then
		build()
	end
	SignupView.ApplyPermissions()
	state.eventId, state.data, state.model = eventId, nil, nil
	state.loading, state.message, state.deleteAsked = true, "", nil
	state.removing, state.removeMethod = false, 1
	state.filter, state.offset, state.rows = 1, 0, {}
	UI.OpenSidecar(frame)
	paint()
	Schedule.LoadEvent(eventId, function(data, err)
		state.loading = false
		if data then
			state.data = data
			state.message = ""
			rebuild()
		else
			state.message = err or "Could not load the event."
		end
		update()
	end)
end

function SignupView.Current()
	if frame and frame:IsShown() then
		return state.eventId
	end
	return nil
end

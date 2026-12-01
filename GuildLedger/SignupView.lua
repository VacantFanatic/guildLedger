-- Sign-ups panel: who is coming to an event, role fit, who has not signed
-- up, your own answer and (for officers) deleting the event. Opens beside
-- the main window when you click an event on the Schedule tab.
local _, GL = ...

local Schedule = GL.Schedule
local Signups = GL.Signups
local Roster = GL.Roster
local UI = GL.UI
local T = UI.TOKENS

local SignupView = {}
GL.SignupView = SignupView

local WIDTH, HEIGHT = 380, 610
local INNER = 340
local VISIBLE, ROW_H = 11, 20
local WHEEL_STEP = 3
local CONFIRM_SECONDS = 5

local FILTERS = {
	{ key = "yes", label = "Signed up" },
	{ key = "maybe", label = "Tentative" },
	{ key = "no", label = "Declined" },
	{ key = "missing", label = "Not signed up" },
}

local ANSWERS = {
	{ kind = "signup", label = "Sign up", group = "yes" },
	{ kind = "tentative", label = "Tentative", group = "maybe" },
	{ kind = "decline", label = "Decline", group = "no" },
}

local BAR_W, BAR_H, BAR_ROW = 180, 8, 18
local FIT_H = 3 * BAR_ROW

local frame
local ui = { rows = {}, answerBtns = {} }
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
	state.model = Signups.Build(state.data, {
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

function SignupView.GetState()
	return state
end

------------------------------------------------------------------------
-- Painting
------------------------------------------------------------------------

local function maxOffset()
	return math.max(0, #state.rows - VISIBLE)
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

local function paintFit(model)
	if not (model and model.fit) then
		ui.fitBox:Hide()
		ui.fitBox:SetHeight(1)
		return
	end
	ui.fitBox:Show()
	ui.fitBox:SetHeight(FIT_H)
	for i, r in ipairs(model.fit) do
		local w = ui.fitRows[i]
		local colour = r.short == 0 and T.success or T.warning
		w.label:SetText(r.label)
		w.count:SetText(string.format("%d/%d", r.have, r.need))
		UI.SetColor(w.count, colour)
		UI.Fill(w.fill, colour)
		if r.fraction > 0 then
			w.fill:SetWidth(math.max(1, BAR_W * r.fraction))
			w.fill:Show()
		else
			w.fill:Hide()
		end
	end
end

local function paint()
	local model, data = state.model, state.data
	if not model then
		ui.title:SetText("Sign-ups")
		ui.when:SetText("")
		ui.desc:SetText("")
		ui.counts:SetText(state.loading and "Loading sign-ups..." or "")
		ui.fit:SetText("")
		paintFit(nil)
		ui.mine:SetText("")
		for _, b in pairs(ui.answerBtns) do
			b:Disable()
			UI.SetButtonActive(b, false)
		end
		ui.filterBtn:SetText(FILTERS[state.filter].label)
		ui.deleteBtn:Hide()
		for _, row in ipairs(ui.rows) do
			row:Hide()
		end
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
	ui.desc:SetText(((info.description or ""):gsub("\n", "  ")))
	ui.counts:SetText(
		string.format(
			"Signed up %d   Tentative %d   Declined %d   Not signed up %d",
			model.counts.yes,
			model.counts.maybe,
			model.counts.no,
			#model.notSignedUp
		)
	)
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

	ui.filterBtn:SetText(
		string.format("%s (%d)", FILTERS[state.filter].label, #state.rows)
	)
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

	if data.canEdit then
		ui.deleteBtn:Show()
		local asked = state.deleteAsked
			and (GetTime() - state.deleteAsked) <= CONFIRM_SECONDS
		ui.deleteBtn:SetText(
			asked and "Click again to delete" or "Delete event"
		)
		UI.SetButtonActive(ui.deleteBtn, asked and true or false)
	else
		ui.deleteBtn:Hide()
	end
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

function SignupView.CycleFilter()
	state.filter = state.filter % #FILTERS + 1
	state.offset = 0
	update()
end

function SignupView.Delete()
	if not (state.data and state.data.canEdit) then
		return
	end
	local now = GetTime()
	if state.deleteAsked and now - state.deleteAsked <= CONFIRM_SECONDS then
		state.deleteAsked = nil
		local title = state.data.info.title or "event"
		local ok, err = Schedule.RemoveOpenEvent()
		if ok then
			Schedule.SetStatus("Deleted " .. title .. ".")
			Schedule.RequestData()
			frame:Hide()
			return
		end
		state.message = err
	else
		state.deleteAsked = now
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

local function build()
	frame = UI.MakePanel("GuildLedgerSignups", WIDTH, HEIGHT)
	frame:SetScript("OnHide", function()
		Schedule.CloseOpenEvent()
		state.eventId, state.data, state.model = nil, nil, nil
		state.loading, state.deleteAsked = false, nil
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
			fs:SetPoint("TOPLEFT", last, "BOTTOMLEFT", 0, -(gap or 6))
		else
			fs:SetPoint("TOPLEFT", frame, "TOPLEFT", 14, -14)
		end
		fs:SetWidth(width or INNER)
		fs:SetJustifyH("LEFT")
		if rgb then
			fs:SetTextColor(rgb[1], rgb[2], rgb[3])
		end
		last = fs
		return fs
	end

	ui.title = text("GameFontNormalLarge", 0, INNER - 24)
	ui.when = text("GameFontHighlight", 2)
	ui.desc = text("GameFontHighlightSmall", 4, INNER, T.textMuted)
	ui.counts = text("GameFontHighlight", 10, INNER, T.accent)
	ui.fitBox = CreateFrame("Frame", nil, frame)
	ui.fitBox:SetSize(INNER, FIT_H)
	ui.fitBox:SetPoint("TOPLEFT", last, "BOTTOMLEFT", 0, -8)
	last = ui.fitBox
	ui.fitRows = {}
	for i = 1, 3 do
		local y = -(i - 1) * BAR_ROW
		local w = {}
		w.label =
			ui.fitBox:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		w.label:SetPoint("TOPLEFT", 0, y - 2)
		w.label:SetWidth(56)
		w.label:SetJustifyH("LEFT")
		UI.SetColor(w.label, T.textMuted)
		w.track = ui.fitBox:CreateTexture(nil, "BACKGROUND")
		w.track:SetPoint("TOPLEFT", 60, y - 4)
		w.track:SetSize(BAR_W, BAR_H)
		UI.Fill(w.track, UI.Alpha(UI.TW.gray700, 0.8))
		w.fill = ui.fitBox:CreateTexture(nil, "ARTWORK")
		w.fill:SetPoint("TOPLEFT", w.track, "TOPLEFT", 0, 0)
		w.fill:SetSize(1, BAR_H)
		w.count =
			ui.fitBox:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		w.count:SetPoint("TOPLEFT", 60 + BAR_W + 8, y - 2)
		w.count:SetWidth(60)
		w.count:SetJustifyH("LEFT")
		ui.fitRows[i] = w
	end
	ui.fit = text("GameFontHighlightSmall", 4, INNER, T.textMuted)
	ui.mine = text("GameFontHighlight", 10)

	local anchor = ui.mine
	for i, answer in ipairs(ANSWERS) do
		local b = UI.MakeButton(frame, 108, function()
			respond(answer.kind)
		end, 24)
		b:SetText(answer.label)
		if i == 1 then
			b:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -6)
		else
			b:SetPoint(
				"LEFT",
				ui.answerBtns[ANSWERS[i - 1].kind],
				"RIGHT",
				6,
				0
			)
		end
		ui.answerBtns[answer.kind] = b
	end

	ui.filterBtn = UI.MakeButton(frame, 200, SignupView.CycleFilter, 24)
	ui.filterBtn:SetPoint(
		"TOPLEFT",
		ui.answerBtns[ANSWERS[1].kind],
		"BOTTOMLEFT",
		0,
		-12
	)

	local rows = CreateFrame("Frame", nil, frame)
	rows:SetPoint("TOPLEFT", ui.filterBtn, "BOTTOMLEFT", 0, -6)
	rows:SetSize(INNER, VISIBLE * ROW_H)
	for i = 1, VISIBLE do
		ui.rows[i] = buildRow(rows, i)
	end

	ui.message =
		frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	ui.message:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 14, 48)
	ui.message:SetWidth(INNER)
	ui.message:SetJustifyH("LEFT")
	UI.SetColor(ui.message, T.warning)

	ui.deleteBtn = UI.MakeButton(frame, 150, SignupView.Delete, 26)
	ui.deleteBtn:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 14, 12)
	local refresh = UI.MakeButton(frame, 90, function()
		reread()
	end, 26)
	refresh:SetText("Refresh")
	refresh:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -14, 12)

	Schedule.SubscribeInvites(reread)
end

-- Opens the sign-ups of an event beside the main window.
function SignupView.Open(eventId)
	if not frame then
		build()
	end
	state.eventId, state.data, state.model = eventId, nil, nil
	state.loading, state.message, state.deleteAsked = true, "", nil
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

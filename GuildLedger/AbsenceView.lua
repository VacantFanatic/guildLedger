-- Away panel: one member's notices, and a form to add one.
local _, GL = ...

local Absences = GL.Absences
local UI = GL.UI
local T = UI.TOKENS

local AbsenceView = {}
GL.AbsenceView = AbsenceView

local WIDTH, HEIGHT, INNER = 380, 460, 340
local VISIBLE, ROW_H = 6, 24
local CONFIRM_SECONDS = 5

local frame
local ui = { rows = {} }
local state = {
	guid = nil,
	name = "",
	from = nil,
	to = nil,
	message = "",
	askedEntry = nil,
}

function AbsenceView.GetState()
	return state
end

local function today()
	return Absences.DayText(GL.Schedule.Today())
end

local function paint()
	ui.head:SetText("Away: " .. (state.name ~= "" and state.name or "?"))
	ui.fromBtn:SetText(state.from or "Pick a date")
	ui.toBtn:SetText(state.to or "Pick a date")
	local list = state.guid and Absences.For(state.guid) or {}
	for i, row in ipairs(ui.rows) do
		local e = list[i]
		if e then
			row.entry = e
			row.range:SetText(e.from:sub(6) .. " to " .. e.to:sub(6))
			row.note:SetText(e.note)
			local asked = state.askedEntry == e
				and (GetTime() - state.askedAt) <= CONFIRM_SECONDS
			row.button:SetText(asked and "Sure?" or "Remove")
			UI.SetButtonStyle(row.button, asked and "danger" or nil)
			row:Show()
		else
			row.entry = nil
			row:Hide()
		end
	end
	ui.empty:SetShown(#list == 0)
	ui.message:SetText(state.message)
end

local function pick(which)
	local btn = which == "from" and ui.fromBtn or ui.toBtn
	local current = state[which] or today()
	local y, m, d = current:match("^(%d+)%-(%d+)%-(%d+)$")
	UI.OpenDatePicker(
		btn,
		{ year = tonumber(y), month = tonumber(m), day = tonumber(d) },
		GL.Schedule.Today(),
		function(year, month, day)
			state[which] =
				Absences.DayText({ year = year, month = month, day = day })
			if which == "from" and (not state.to or state.to < state.from) then
				state.to = state.from
			end
			paint()
		end
	)
end

function AbsenceView.Save()
	local entry, err =
		Absences.Add(state.guid, state.from, state.to, ui.note:GetText())
	if not entry then
		state.message = err
	else
		state.message = ""
		state.from, state.to = nil, nil
		ui.note:SetText("")
	end
	paint()
	return entry
end

-- Two clicks, like the other deletes.
function AbsenceView.Remove(entry)
	local now = GetTime()
	if
		state.askedEntry == entry
		and state.askedAt
		and now - state.askedAt <= CONFIRM_SECONDS
	then
		state.askedEntry = nil
		Absences.Remove(state.guid, entry)
		return true
	end
	state.askedEntry, state.askedAt = entry, now
	paint()
	return false
end

local function buildRow(parent, index)
	local row = CreateFrame("Frame", nil, parent)
	row:SetSize(INNER, ROW_H)
	row:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -(index - 1) * ROW_H)
	if index % 2 == 0 then
		local stripe = row:CreateTexture(nil, "BACKGROUND")
		stripe:SetAllPoints()
		stripe:SetColorTexture(1, 1, 1, 0.04)
	end
	row.range = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	row.range:SetPoint("LEFT", 4, 0)
	row.range:SetWidth(100)
	row.range:SetJustifyH("LEFT")
	row.note = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	row.note:SetPoint("LEFT", 108, 0)
	row.note:SetWidth(160)
	row.note:SetJustifyH("LEFT")
	row.note:SetWordWrap(false)
	UI.SetColor(row.note, T.textMuted)
	row.button = UI.MakeButton(row, 64, function()
		if row.entry then
			AbsenceView.Remove(row.entry)
		end
	end, 20)
	row.button:SetPoint("RIGHT", row, "RIGHT", 0, 0)
	row:Hide()
	return row
end

local function build()
	frame = UI.MakePanel("GuildLedgerAbsence", WIDTH, HEIGHT)
	frame:SetScript("OnHide", function()
		state.message, state.askedEntry = "", nil
	end)
	ui.head = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	ui.head:SetPoint("TOPLEFT", 16, -16)

	local function label(text, x, y)
		local fs =
			frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		fs:SetPoint("TOPLEFT", x, y)
		fs:SetText(text)
		UI.SetColor(fs, T.textMuted)
	end
	label("From", 16, -52)
	ui.fromBtn = UI.MakeDropdown(frame, 160, nil, nil)
	ui.fromBtn:SetPoint("TOPLEFT", 16, -68)
	ui.fromBtn:SetScript("OnClick", function()
		pick("from")
	end)
	label("To", 196, -52)
	ui.toBtn = UI.MakeDropdown(frame, 160, nil, nil)
	ui.toBtn:SetPoint("TOPLEFT", 196, -68)
	ui.toBtn:SetScript("OnClick", function()
		pick("to")
	end)
	label("Note (optional)", 16, -104)
	ui.note = UI.MakeEditBox(frame, 250)
	ui.note:SetMaxLetters(Absences.NOTE_MAX)
	ui.note:SetPoint("TOPLEFT", 16, -120)
	local add = UI.MakeButton(frame, 80, AbsenceView.Save, 24, "primary")
	add:SetText("Add")
	add:SetPoint("LEFT", ui.note, "RIGHT", 10, 0)

	label("Notices for this member", 16, -160)
	local rows = CreateFrame("Frame", nil, frame)
	rows:SetPoint("TOPLEFT", frame, "TOPLEFT", 16, -178)
	rows:SetSize(INNER, VISIBLE * ROW_H)
	for i = 1, VISIBLE do
		ui.rows[i] = buildRow(rows, i)
	end
	ui.empty = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	ui.empty:SetPoint("TOPLEFT", rows, "TOPLEFT", 4, -6)
	ui.empty:SetText("No notices yet.")
	UI.SetColor(ui.empty, T.textFaint)

	ui.message =
		frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	ui.message:SetPoint("BOTTOMLEFT", 16, 16)
	ui.message:SetWidth(INNER)
	ui.message:SetJustifyH("LEFT")
	UI.SetColor(ui.message, T.warning)

	Absences.Subscribe(function()
		if frame:IsShown() then
			paint()
		end
	end)
end

-- Opens the panel for one member.
function AbsenceView.Open(guid, name)
	if not frame then
		build()
	end
	state.guid, state.name = guid, name or "?"
	state.from, state.to = nil, nil
	state.message, state.askedEntry = "", nil
	ui.note:SetText("")
	UI.OpenSidecar(frame)
	paint()
end

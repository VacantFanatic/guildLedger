-- Schedule tab: upcoming guild events and the "New event" dialog.
local _, GL = ...

local Schedule = GL.Schedule
local Instances = GL.Instances
local UI = GL.UI

local ScheduleView = {}
GL.ScheduleView = ScheduleView

local DAY = 86400
local VISIBLE = 11
local ROW_H = 20
local PANEL_WIDTH = 612 -- window width 640 minus the panel margins
local WHEEL_STEP = 3
local DEFAULT_HOUR, DEFAULT_MINUTE = 20, 0

local state =
	{ offset = 0, rows = {}, events = {}, calOffset = 0, calKnown = false }
local ui = { rows = {} }

------------------------------------------------------------------------
-- Rows
------------------------------------------------------------------------

-- One display row per upcoming event: { event = ..., text = ... }.
function ScheduleView.BuildRows(events, offset)
	local rows = {}
	for _, ev in ipairs(events) do
		local text = string.format(
			"%s  %s   %s   [%s]",
			Schedule.DateText(ev.wall),
			Schedule.TimeText(ev.wall, offset),
			ev.title,
			Instances.TypeName(ev.type)
		)
		local meta = Schedule.Meta(ev.id)
		if meta and meta.needs then
			text = text
				.. string.format(
					"   T%d H%d D%d",
					meta.needs.tank or 0,
					meta.needs.healer or 0,
					meta.needs.dps or 0
				)
		end
		rows[#rows + 1] = { event = ev, text = text }
	end
	return rows
end

function ScheduleView.GetRows()
	return state.rows
end

local function calendarInfo()
	if state.calKnown then
		return Schedule.FormatOffset(state.calOffset)
	end
	return "Could not detect the calendar's time zone; times are calendar times."
end

local function maxOffset()
	return math.max(0, #state.rows - VISIBLE)
end

local function paint()
	for i, row in ipairs(ui.rows) do
		local r = state.rows[state.offset + i]
		if r then
			row.model = r
			row.text:SetText(r.text)
			row:Show()
		else
			row.model = nil
			row:Hide()
		end
	end
	ui.empty:SetShown(#state.rows == 0)
	ui.info:SetText(calendarInfo())
	for _, r in ipairs(Schedule.REMINDERS) do
		ui.reminderBtns[r.key]:SetText(
			r.label
				.. ": "
				.. (Schedule.ReminderEnabled(r.key) and "on" or "off")
		)
	end
	local pending = Schedule.PendingCount()
	ui.pendingText:SetText(
		pending > 0
				and string.format(
					"%d event%s waiting. Each click creates one.",
					pending,
					pending == 1 and "" or "s"
				)
			or ""
	)
	ui.nextBtn:SetShown(pending > 0)
	ui.clearBtn:SetShown(pending > 0)
	ui.status:SetText(Schedule.status)
end

function ScheduleView.Reload()
	state.calOffset, state.calKnown = Schedule.CalendarOffset()
	state.events = Schedule.Native.Upcoming(30, time(), state.calOffset)
	state.rows = ScheduleView.BuildRows(state.events, state.calOffset)
	state.offset = math.min(state.offset, maxOffset())
	paint()
end

------------------------------------------------------------------------
-- New event dialog
------------------------------------------------------------------------

local dlg = { typeIdx = 1, repeatIdx = 1, instance = nil, autoTitle = nil }
local dialog

local function types()
	return Instances.TYPES
end

local function weekdayText()
	local y, m, d =
		tonumber(dialog.year:GetText()),
		tonumber(dialog.month:GetText()),
		tonumber(dialog.day:GetText())
	if y and m and d and m >= 1 and m <= 12 then
		local t = date("*t", time({ year = y, month = m, day = d, hour = 12 }))
		if t.year == y and t.month == m and t.day == d then
			return date("%A", time({ year = y, month = m, day = d, hour = 12 }))
		end
	end
	return ""
end

local function refreshDialog()
	local t = types()[dlg.typeIdx]
	dialog.typeBtn:SetText(t.name)
	if t.hasInstances then
		dialog.instanceBtn:Enable()
		dialog.instanceBtn:SetText(dlg.instance or "Choose an instance...")
	else
		dialog.instanceBtn:Disable()
		dialog.instanceBtn:SetText("(none for this type)")
	end
	dialog.repeatBtn:SetText(Schedule.REPEATS[dlg.repeatIdx].label)
	dialog.weekday:SetText(weekdayText())
end

local function setNeeds(size)
	local needs = Instances.DefaultNeeds(size)
	dialog.tank:SetText(tostring(needs.tank))
	dialog.healer:SetText(tostring(needs.healer))
	dialog.dps:SetText(tostring(needs.dps))
end

local function chooseInstance(item)
	local previousAuto = dlg.autoTitle
	dlg.instance = item.value.name
	local title = dialog.title:GetText()
	if title == "" or title == previousAuto then
		dialog.title:SetText(item.value.name:sub(1, Schedule.TITLE_MAX))
	end
	dlg.autoTitle = item.value.name:sub(1, Schedule.TITLE_MAX)
	dialog.size:SetText(tostring(item.value.size))
	setNeeds(item.value.size)
	refreshDialog()
end

local function onTypeClick()
	dlg.typeIdx = dlg.typeIdx % #types() + 1
	dlg.instance = nil
	refreshDialog()
end

local function onInstanceClick()
	local items = {}
	for _, inst in ipairs(Instances.For(types()[dlg.typeIdx].value)) do
		items[#items + 1] = {
			text = inst.name .. " (" .. inst.size .. ")",
			value = inst,
		}
	end
	UI.OpenListPicker("Choose an instance", items, chooseInstance)
end

local function onRepeatClick()
	dlg.repeatIdx = dlg.repeatIdx % #Schedule.REPEATS + 1
	refreshDialog()
end

-- The dialog's current values as a spec (strings are converted to numbers).
function ScheduleView.ReadSpec()
	local function num(box)
		return tonumber(box:GetText()) or 0
	end
	return {
		type = types()[dlg.typeIdx].value,
		instance = dlg.instance,
		title = dialog.title:GetText(),
		year = tonumber(dialog.year:GetText()),
		month = tonumber(dialog.month:GetText()),
		day = tonumber(dialog.day:GetText()),
		hour = tonumber(dialog.hour:GetText()),
		minute = tonumber(dialog.minute:GetText()),
		size = num(dialog.size),
		needs = {
			tank = num(dialog.tank),
			healer = num(dialog.healer),
			dps = num(dialog.dps),
		},
		description = dialog.description:GetText(),
	}
end

-- Validates the dialog, queues the event (and its repeats) and creates the
-- first one. Must run inside a click handler. Returns true or false, message.
function ScheduleView.Submit()
	local spec = ScheduleView.ReadSpec()
	local ok, message = Schedule.Validate(spec, time(), state.calOffset)
	if not ok then
		dialog.error:SetText(message)
		return false, message
	end
	dialog.error:SetText("")
	local occurrences =
		Schedule.Expand(spec, Schedule.REPEATS[dlg.repeatIdx].key)
	Schedule.Enqueue(spec, occurrences)
	local created, err = Schedule.CreateNext()
	dialog.frame:Hide()
	ScheduleView.Reload()
	return created, err
end

local function labelAt(parent, text, x, y)
	local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	fs:SetPoint("TOPLEFT", x, y)
	fs:SetText(text)
	return fs
end

local function fieldAt(parent, width, x, y, numeric)
	local box = UI.MakeEditBox(parent, width)
	box:SetPoint("TOPLEFT", x, y)
	if numeric then
		box:SetNumeric(true)
	end
	box:SetScript("OnEscapePressed", function(self)
		self:ClearFocus()
	end)
	return box
end

local function buildDialog()
	local frame = CreateFrame("Frame", "GuildLedgerEventDialog", UIParent)
	frame:SetSize(380, 480)
	frame:SetPoint("CENTER")
	frame:SetFrameStrata("FULLSCREEN_DIALOG")
	frame:SetClampedToScreen(true)
	frame:SetMovable(true)
	frame:EnableMouse(true)
	frame:RegisterForDrag("LeftButton")
	frame:SetScript("OnDragStart", frame.StartMoving)
	frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
	local bg = frame:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints()
	bg:SetColorTexture(0.05, 0.05, 0.08, 0.97)

	local heading =
		frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	heading:SetPoint("TOPLEFT", 14, -14)
	heading:SetText("New event")
	local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
	close:SetPoint("TOPRIGHT", -2, -2)

	dialog = { frame = frame }

	labelAt(frame, "Type", 14, -52)
	dialog.typeBtn = UI.MakeButton(frame, 140, onTypeClick)
	dialog.typeBtn:SetPoint("TOPLEFT", 100, -48)

	labelAt(frame, "Instance", 14, -84)
	dialog.instanceBtn = UI.MakeButton(frame, 260, onInstanceClick)
	dialog.instanceBtn:SetPoint("TOPLEFT", 100, -80)

	labelAt(frame, "Title", 14, -116)
	dialog.title = fieldAt(frame, 260, 100, -112)
	dialog.title:SetMaxLetters(Schedule.TITLE_MAX)

	labelAt(frame, "Date", 14, -148)
	dialog.month = fieldAt(frame, 36, 100, -144, true)
	dialog.day = fieldAt(frame, 36, 142, -144, true)
	dialog.year = fieldAt(frame, 56, 184, -144, true)
	for _, box in ipairs({ dialog.month, dialog.day, dialog.year }) do
		box:SetMaxLetters(4)
		box:SetScript("OnTextChanged", function()
			dialog.weekday:SetText(weekdayText())
		end)
	end
	dialog.weekday =
		frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	dialog.weekday:SetPoint("TOPLEFT", 252, -150)
	local dateHint = labelAt(frame, "month   day   year", 100, -168)
	dateHint:SetTextColor(0.5, 0.5, 0.5)

	labelAt(frame, "Time", 14, -196)
	dialog.hour = fieldAt(frame, 36, 100, -192, true)
	dialog.minute = fieldAt(frame, 36, 150, -192, true)
	dialog.hour:SetMaxLetters(2)
	dialog.minute:SetMaxLetters(2)
	local colon = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	colon:SetPoint("TOPLEFT", 140, -198)
	colon:SetText(":")
	local timeHint = labelAt(frame, "calendar time, 24-hour", 196, -198)
	timeHint:SetTextColor(0.5, 0.5, 0.5)

	labelAt(frame, "Repeat", 14, -232)
	dialog.repeatBtn = UI.MakeButton(frame, 260, onRepeatClick)
	dialog.repeatBtn:SetPoint("TOPLEFT", 100, -228)

	labelAt(frame, "Size", 14, -268)
	dialog.size = fieldAt(frame, 40, 100, -264, true)
	dialog.size:SetMaxLetters(3)

	labelAt(frame, "Tanks", 14, -300)
	dialog.tank = fieldAt(frame, 36, 60, -296, true)
	labelAt(frame, "Healers", 112, -300)
	dialog.healer = fieldAt(frame, 36, 164, -296, true)
	labelAt(frame, "DPS", 216, -300)
	dialog.dps = fieldAt(frame, 36, 246, -296, true)
	for _, box in ipairs({ dialog.tank, dialog.healer, dialog.dps }) do
		box:SetMaxLetters(3)
	end

	labelAt(frame, "Notes", 14, -336)
	dialog.description = fieldAt(frame, 260, 100, -332)
	dialog.description:SetMaxLetters(100)

	dialog.info =
		frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	dialog.info:SetPoint("TOPLEFT", 14, -366)
	dialog.info:SetWidth(352)
	dialog.info:SetJustifyH("LEFT")
	dialog.info:SetTextColor(0.7, 0.7, 0.7)

	dialog.error = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	dialog.error:SetPoint("TOPLEFT", 14, -418)
	dialog.error:SetWidth(352)
	dialog.error:SetJustifyH("LEFT")
	dialog.error:SetTextColor(1, 0.35, 0.35)

	local create = UI.MakeButton(frame, 120, ScheduleView.Submit, 24)
	create:SetText("Create event")
	create:SetPoint("BOTTOMLEFT", 14, 12)
	local cancel = UI.MakeButton(frame, 90, function()
		frame:Hide()
	end, 24)
	cancel:SetText("Cancel")
	cancel:SetPoint("LEFT", create, "RIGHT", 8, 0)

	tinsert(UISpecialFrames, "GuildLedgerEventDialog")
	frame:Hide()
end

-- Opens the dialog with tomorrow's date and 20:00 (calendar time).
function ScheduleView.OpenDialog()
	if not dialog then
		buildDialog()
	end
	state.calOffset, state.calKnown = Schedule.CalendarOffset()
	dlg.typeIdx, dlg.repeatIdx, dlg.instance, dlg.autoTitle = 1, 1, nil, nil
	local tomorrow = date("*t", time() + state.calOffset + DAY)
	dialog.title:SetText("")
	dialog.month:SetText(tostring(tomorrow.month))
	dialog.day:SetText(tostring(tomorrow.day))
	dialog.year:SetText(tostring(tomorrow.year))
	dialog.hour:SetText(tostring(DEFAULT_HOUR))
	dialog.minute:SetText(string.format("%02d", DEFAULT_MINUTE))
	dialog.size:SetText("")
	dialog.tank:SetText("")
	dialog.healer:SetText("")
	dialog.dps:SetText("")
	dialog.description:SetText("")
	dialog.error:SetText("")
	dialog.info:SetText(
		calendarInfo()
			.. " The first event is created now; for a series, click Create next "
			.. "on the Schedule tab for each one after it."
	)
	refreshDialog()
	dialog.frame:Show()
end

-- For the tests: choose an instance by name for the current type.
function ScheduleView.PickInstance(name)
	for _, inst in ipairs(Instances.For(types()[dlg.typeIdx].value)) do
		if inst.name == name then
			chooseInstance({ value = inst })
			return true
		end
	end
	return false
end

function ScheduleView.CycleType()
	onTypeClick()
end

function ScheduleView.CycleRepeat()
	onRepeatClick()
end

function ScheduleView.SetField(name, text)
	dialog[name]:SetText(text)
end

------------------------------------------------------------------------
-- The tab
------------------------------------------------------------------------

local function showRowTooltip(row)
	local r = row.model
	if not r then
		return
	end
	local ev = r.event
	GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
	GameTooltip:AddLine(ev.title, 1, 0.82, 0)
	GameTooltip:AddLine(
		Schedule.DateText(ev.wall)
			.. "  "
			.. Schedule.TimeText(ev.wall, state.calOffset),
		1,
		1,
		1
	)
	if ev.by then
		GameTooltip:AddLine("Created by " .. ev.by, 0.7, 0.7, 0.7)
	end
	GameTooltip:AddLine(
		"Sign-ups are handled in the game's calendar for now.",
		0.5,
		0.5,
		0.5,
		true
	)
	GameTooltip:Show()
end

local function buildRow(parent, index)
	local row = CreateFrame("Frame", nil, parent)
	row:SetSize(PANEL_WIDTH, ROW_H)
	row:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -(index - 1) * ROW_H)
	row:EnableMouse(true)
	if index % 2 == 0 then
		local stripe = row:CreateTexture(nil, "BACKGROUND")
		stripe:SetAllPoints()
		stripe:SetColorTexture(1, 1, 1, 0.04)
	end
	row.text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	row.text:SetPoint("LEFT", 6, 0)
	row.text:SetWidth(PANEL_WIDTH - 12)
	row.text:SetJustifyH("LEFT")
	row.text:SetWordWrap(false)
	row:SetScript("OnEnter", showRowTooltip)
	row:SetScript("OnLeave", function()
		GameTooltip:Hide()
	end)
	row:Hide()
	return row
end

function ScheduleView.Build(parent)
	local panel = CreateFrame("Frame", nil, parent)
	panel:SetPoint("TOPLEFT", parent, "TOPLEFT", 14, -64)
	panel:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -14, 14)
	panel:EnableMouseWheel(true)
	panel:SetScript("OnMouseWheel", function(_, delta)
		state.offset = math.max(
			0,
			math.min(maxOffset(), state.offset - delta * WHEEL_STEP)
		)
		paint()
	end)

	local newBtn = UI.MakeButton(panel, 110, ScheduleView.OpenDialog)
	newBtn:SetText("+ New event")
	newBtn:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, 0)
	local calBtn = UI.MakeButton(panel, 130, function()
		if not Schedule.OpenBlizzardCalendar() then
			GL.Print("The game's calendar window could not be opened.")
		end
	end)
	calBtn:SetText("Open game calendar")
	calBtn:SetPoint("LEFT", newBtn, "RIGHT", 6, 0)
	local refreshBtn = UI.MakeButton(panel, 80, function()
		Schedule.RequestData()
		ScheduleView.Reload()
	end)
	refreshBtn:SetText("Refresh")
	refreshBtn:SetPoint("LEFT", calBtn, "RIGHT", 6, 0)

	-- Reminder switches, right-aligned
	ui.reminderBtns = {}
	local anchor
	for i = #Schedule.REMINDERS, 1, -1 do
		local r = Schedule.REMINDERS[i]
		local b = UI.MakeButton(panel, 70, function()
			Schedule.ToggleReminder(r.key)
		end)
		if anchor then
			b:SetPoint("RIGHT", anchor, "LEFT", -4, 0)
		else
			b:SetPoint("TOPRIGHT", panel, "TOPRIGHT", 0, 0)
		end
		ui.reminderBtns[r.key] = b
		anchor = b
	end
	local remLabel =
		panel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	remLabel:SetPoint("RIGHT", anchor, "LEFT", -6, 0)
	remLabel:SetText("Remind:")

	ui.info = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	ui.info:SetPoint("TOPLEFT", panel, "TOPLEFT", 4, -32)
	ui.info:SetTextColor(0.7, 0.7, 0.7)

	ui.pendingText = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	ui.pendingText:SetPoint("TOPLEFT", panel, "TOPLEFT", 4, -52)
	ui.pendingText:SetTextColor(1, 0.82, 0)
	ui.nextBtn = UI.MakeButton(panel, 110, function()
		Schedule.CreateNext()
	end)
	ui.nextBtn:SetText("Create next")
	ui.nextBtn:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -92, -46)
	ui.clearBtn = UI.MakeButton(panel, 86, Schedule.ClearPending)
	ui.clearBtn:SetText("Discard")
	ui.clearBtn:SetPoint("TOPRIGHT", panel, "TOPRIGHT", 0, -46)

	local rows = CreateFrame("Frame", nil, panel)
	rows:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, -80)
	rows:SetSize(PANEL_WIDTH, VISIBLE * ROW_H)
	for i = 1, VISIBLE do
		ui.rows[i] = buildRow(rows, i)
	end

	ui.empty = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	ui.empty:SetPoint("TOPLEFT", panel, "TOPLEFT", 8, -96)
	ui.empty:SetWidth(560)
	ui.empty:SetJustifyH("LEFT")
	ui.empty:SetTextColor(0.7, 0.7, 0.7)
	ui.empty:SetText(
		"No guild events in the next 30 days. Create one with + New event, "
			.. "or press Refresh if you just opened the game."
	)

	ui.status = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	ui.status:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 4, 2)
	ui.status:SetWidth(PANEL_WIDTH - 8)
	ui.status:SetJustifyH("LEFT")
	ui.status:SetTextColor(0.6, 0.9, 0.6)

	panel:SetScript("OnShow", function()
		Schedule.RequestData()
		ScheduleView.Reload()
	end)
	Schedule.Subscribe(function()
		if panel:IsShown() then
			ScheduleView.Reload()
		end
	end)
	ui.panel = panel
	return panel
end

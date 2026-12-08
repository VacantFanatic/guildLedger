-- Schedule tab: upcoming guild events and the "New event" side panel.
local _, GL = ...

local Schedule = GL.Schedule
local Instances = GL.Instances
local UI = GL.UI
local T = UI.TOKENS

local ScheduleView = {}
GL.ScheduleView = ScheduleView

local DAY = 86400
local DEFAULT_HOUR, DEFAULT_MINUTE = 20, 0

-- Columns: when, event (stretches), type, role needs, sign-ups.
local COLUMNS = {
	{ key = "when", label = "When", x = 12, w = 130, color = T.textMuted },
	{
		key = "title",
		label = "Event",
		x = 148,
		w = 180,
		font = "GameFontHighlight",
		flex = true,
	},
	{
		key = "kind",
		label = "Type",
		x = 334,
		w = 64,
		font = "GameFontNormalSmall",
		color = T.textMuted,
	},
	{ key = "needs", label = "Needs", x = 404, w = 100, color = T.textMuted },
	{
		key = "signups",
		label = "Sign-ups",
		x = 510,
		w = 94,
		color = T.textFaint,
	},
}
local TYPE_COLOURS = { Raid = T.info, Dungeon = T.accent }

local state = { rows = {}, events = {}, calOffset = 0, calKnown = false }
local ui = {}
local tbl

------------------------------------------------------------------------
-- Rows
------------------------------------------------------------------------

-- One display row per upcoming event: { event = ..., text = ... }.
function ScheduleView.BuildRows(events, offset)
	local rows = {}
	for _, ev in ipairs(events) do
		local cells = {
			when = Schedule.DateText(ev.wall) .. "  " .. Schedule.TimeText(
				ev.wall
			),
			title = ev.title,
			kind = Instances.TypeName(ev.type),
			needs = "",
			signups = "",
		}
		local text = string.format(
			"%s  %s   %s   [%s]",
			Schedule.DateText(ev.wall),
			Schedule.TimeText(ev.wall, offset),
			ev.title,
			Instances.TypeName(ev.type)
		)
		local needs = Schedule.NeedsFor(ev.id)
		if
			needs
			and ((needs.tank or 0) + (needs.healer or 0) + (needs.dps or 0))
				> 0
		then
			cells.needs = string.format(
				"T%d H%d D%d",
				needs.tank or 0,
				needs.healer or 0,
				needs.dps or 0
			)
			text = text .. "   " .. cells.needs
		end
		local summary = Schedule.SignupSummary(ev.id)
		if summary then
			cells.signups = summary
			text = text .. "   (" .. summary .. ")"
		end
		rows[#rows + 1] = { event = ev, text = text, cells = cells }
	end
	return rows
end

-- Hides the New event button for ranks that may not create events.
function ScheduleView.ApplyPermissions()
	if ui.newBtn then
		ui.newBtn:SetShown(GL.Permissions.Can("createEvent"))
	end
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

-- One table row for an upcoming event.
local function fill(row, r)
	local c = r.cells
	local colour = TYPE_COLOURS[c.kind] or T.textMuted
	row.cells.when:SetText(c.when)
	row.cells.title:SetText(c.title)
	row.cells.kind:SetText(c.kind)
	UI.SetColor(row.cells.kind, colour)
	UI.Fill(row.bar, colour)
	row.cells.needs:SetText(c.needs ~= "" and c.needs or "-")
	UI.SetColor(row.cells.needs, c.needs ~= "" and T.text or T.textFaint)
	local summary = c.signups ~= "" and c.signups or "-"
	row.cells.signups:SetText(summary)
	UI.SetColor(
		row.cells.signups,
		(c.signups == "" or c.signups == "none yet") and T.textFaint
			or T.success
	)
end

local function paint()
	ScheduleView.ApplyPermissions()
	tbl:Paint(state.rows, fill)
	ui.empty:SetShown(#state.rows == 0)
	ui.scan:SetShown(#state.rows == 0)
	ui.scan:SetText(Schedule.ScanText())
	ui.info:SetText(calendarInfo())
	for _, r in ipairs(Schedule.REMINDERS) do
		UI.SetButtonActive(
			ui.reminderBtns[r.key],
			Schedule.ReminderEnabled(r.key)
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
	paint()
end

------------------------------------------------------------------------
-- New event panel
------------------------------------------------------------------------

local dlg = {
	typeIdx = 1,
	repeatIdx = 1,
	instance = nil,
	autoTitle = nil,
	year = 0,
	month = 0,
	day = 0,
}
local dialog

local function types()
	return Instances.TYPES
end

local function dateLabel()
	return date(
		"%a %b %d, %Y",
		time({ year = dlg.year, month = dlg.month, day = dlg.day, hour = 12 })
	)
end

local function refreshDialog()
	local t = types()[dlg.typeIdx]
	dialog.typeBtn.selectedValue = dlg.typeIdx
	dialog.typeBtn:SetText(t.name)
	dialog.instanceBtn.selectedValue = dlg.instance
	if t.hasInstances then
		dialog.instanceBtn:Enable()
		dialog.instanceBtn:SetText(dlg.instance or "Choose an instance...")
	else
		dialog.instanceBtn:Disable()
		dialog.instanceBtn:SetText("(none for this type)")
	end
	dialog.repeatBtn.selectedValue = dlg.repeatIdx
	dialog.repeatBtn:SetText(Schedule.REPEATS[dlg.repeatIdx].label)
	dialog.dateBtn:SetText(dateLabel())
end

local function setNeeds(size)
	local needs = Instances.DefaultNeeds(size)
	dialog.tank:SetText(tostring(needs.tank))
	dialog.healer:SetText(tostring(needs.healer))
	dialog.dps:SetText(tostring(needs.dps))
end

local function chooseInstance(item)
	local previousAuto = dlg.autoTitle
	dlg.instance = item.value
	local title = dialog.title:GetText()
	local auto = item.value:sub(1, Schedule.TITLE_MAX)
	if title == "" or title == previousAuto then
		dialog.title:SetText(auto)
	end
	dlg.autoTitle = auto
	dialog.size:SetText(tostring(item.size))
	setNeeds(item.size)
	refreshDialog()
end

-- A group size to start from when no instance is picked yet.
local DEFAULT_SIZES = { [0] = 40, [1] = 5 }

local function seedGroup()
	local size = DEFAULT_SIZES[types()[dlg.typeIdx].value]
	if size then
		dialog.size:SetText(tostring(size))
		setNeeds(size)
	else
		dialog.size:SetText("")
		dialog.tank:SetText("")
		dialog.healer:SetText("")
		dialog.dps:SetText("")
	end
end

local function selectType(index)
	if dlg.typeIdx ~= index then
		dlg.instance = nil
		dlg.typeIdx = index
		seedGroup()
	end
	dlg.typeIdx = index
	refreshDialog()
end

local function typeItems()
	local items = {}
	for i, t in ipairs(types()) do
		items[i] = { text = t.name, value = i }
	end
	return items
end

local function instanceItems()
	local items = {}
	for _, inst in ipairs(Instances.For(types()[dlg.typeIdx].value)) do
		items[#items + 1] = {
			text = Instances.Label(inst),
			value = inst.name,
			size = inst.size,
		}
	end
	return items
end

local function repeatItems()
	local items = {}
	for i, r in ipairs(Schedule.REPEATS) do
		items[i] = { text = r.label, value = i }
	end
	return items
end

local function selectRepeat(index)
	dlg.repeatIdx = index
	refreshDialog()
end

local function setDate(year, month, day)
	dlg.year, dlg.month, dlg.day = year, month, day
	refreshDialog()
end

local function openDatePicker()
	UI.OpenDatePicker(
		dialog.dateBtn,
		{ year = dlg.year, month = dlg.month, day = dlg.day },
		Schedule.Today(),
		setDate
	)
end

-- The panel's current values as a spec (text boxes are read as numbers).
function ScheduleView.ReadSpec()
	local function num(box)
		return tonumber(box:GetText()) or 0
	end
	return {
		type = types()[dlg.typeIdx].value,
		instance = dlg.instance,
		title = dialog.title:GetText(),
		year = dlg.year,
		month = dlg.month,
		day = dlg.day,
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

-- Validates the panel, queues the event (and its repeats) and creates the
-- first one. Must run inside a click handler. Returns true or false, message.
function ScheduleView.Submit()
	if dlg.editing then
		return ScheduleView.SaveEdit()
	end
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

-- Saves the panel's values to the event being edited. Must run inside a
-- click handler. Returns true, or false and a message.
function ScheduleView.SaveEdit()
	local editing = dlg.editing
	if not editing then
		return false, "No event is being edited."
	end
	local spec = ScheduleView.ReadSpec()
	-- Time 0 so that an event that has already started can still be edited.
	local ok, message = Schedule.Validate(spec, 0, state.calOffset)
	if not ok then
		dialog.error:SetText(message)
		return false, message
	end
	local occ = {
		year = spec.year,
		month = spec.month,
		day = spec.day,
		hour = spec.hour,
		minute = spec.minute,
	}
	local saved, err = Schedule.UpdateOpenEvent(editing.eventId, spec, occ)
	if not saved then
		dialog.error:SetText(err)
		return false, err
	end
	dialog.error:SetText("")
	dialog.frame:Hide()
	Schedule.SetStatus("Saved changes to " .. spec.title .. ".")
	ScheduleView.Reload()
	if editing.onSaved then
		editing.onSaved(spec)
	end
	return true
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
		-- Short boxes: centred text and tight insets so two digits fit.
		box:SetTextInsets(2, 2, 0, 0)
		box:SetJustifyH("CENTER")
	end
	box:SetScript("OnEscapePressed", function(self)
		self:ClearFocus()
	end)
	return box
end

local function buildDialog()
	local frame = UI.MakePanel("GuildLedgerEventDialog", 380, 510)
	dialog = { frame = frame }

	local heading =
		frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	heading:SetPoint("TOPLEFT", 14, -14)
	heading:SetText("New event")
	dialog.heading = heading
	frame:SetScript("OnHide", function()
		dlg.editing = nil
	end)

	UI.Divider(frame, 0, -44, 380)
	labelAt(frame, "Type", 14, -62)
	dialog.typeBtn = UI.MakeDropdown(frame, 250, typeItems, function(item)
		selectType(item.value)
	end)
	dialog.typeBtn:SetPoint("TOPLEFT", 100, -58)

	labelAt(frame, "Instance", 14, -96)
	dialog.instanceBtn =
		UI.MakeDropdown(frame, 250, instanceItems, chooseInstance)
	dialog.instanceBtn:SetPoint("TOPLEFT", 100, -92)

	labelAt(frame, "Title", 14, -130)
	dialog.title = fieldAt(frame, 250, 100, -126)
	dialog.title:SetMaxLetters(Schedule.TITLE_MAX)

	UI.Divider(frame, 14, -160, 352)
	labelAt(frame, "Date", 14, -180)
	dialog.dateBtn = UI.MakeDropdown(frame, 250)
	dialog.dateBtn:SetScript("OnClick", openDatePicker)
	dialog.dateBtn:SetPoint("TOPLEFT", 100, -176)

	labelAt(frame, "Time", 14, -216)
	dialog.hour = fieldAt(frame, 46, 100, -212, true)
	dialog.minute = fieldAt(frame, 46, 158, -212, true)
	dialog.hour:SetMaxLetters(2)
	dialog.minute:SetMaxLetters(2)
	local colon = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	colon:SetPoint("TOPLEFT", 150, -218)
	colon:SetText(":")
	local timeHint = labelAt(frame, "24-hour, calendar time", 216, -218)
	UI.SetColor(timeHint, T.textFaint)

	dialog.repeatLabel = labelAt(frame, "Repeat", 14, -252)
	dialog.repeatBtn = UI.MakeDropdown(frame, 250, repeatItems, function(item)
		selectRepeat(item.value)
	end)
	dialog.repeatBtn:SetPoint("TOPLEFT", 100, -248)

	UI.Divider(frame, 14, -284, 352)
	labelAt(frame, "Size", 14, -304)
	dialog.size = fieldAt(frame, 46, 100, -300, true)
	dialog.size:SetMaxLetters(3)

	labelAt(frame, "Tanks", 14, -340)
	dialog.tank = fieldAt(frame, 46, 62, -336, true)
	labelAt(frame, "Healers", 120, -340)
	dialog.healer = fieldAt(frame, 46, 172, -336, true)
	labelAt(frame, "DPS", 230, -340)
	dialog.dps = fieldAt(frame, 46, 262, -336, true)
	for _, box in ipairs({ dialog.tank, dialog.healer, dialog.dps }) do
		box:SetMaxLetters(3)
	end

	labelAt(frame, "Notes", 14, -376)
	dialog.description = fieldAt(frame, 250, 100, -372)
	dialog.description:SetMaxLetters(100)

	dialog.info =
		frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	dialog.info:SetPoint("TOPLEFT", 14, -408)
	dialog.info:SetWidth(352)
	dialog.info:SetJustifyH("LEFT")
	UI.SetColor(dialog.info, T.textMuted)

	dialog.error = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	dialog.error:SetPoint("TOPLEFT", 14, -452)
	dialog.error:SetWidth(352)
	dialog.error:SetJustifyH("LEFT")
	UI.SetColor(dialog.error, T.danger)

	local create = UI.MakeButton(frame, 120, ScheduleView.Submit, 26, "primary")
	create:SetText("Create event")
	create:SetPoint("BOTTOMLEFT", 14, 12)
	dialog.create = create
	local cancel = UI.MakeButton(frame, 90, function()
		frame:Hide()
	end, 26)
	cancel:SetText("Cancel")
	cancel:SetPoint("LEFT", create, "RIGHT", 8, 0)
end

-- Opens the panel beside the main window with tomorrow's date at 20:00.
function ScheduleView.OpenDialog()
	if not dialog then
		buildDialog()
	end
	state.calOffset, state.calKnown = Schedule.CalendarOffset()
	local tomorrow = date("*t", time() + state.calOffset + DAY)
	dlg.typeIdx, dlg.repeatIdx, dlg.instance, dlg.autoTitle = 1, 1, nil, nil
	dlg.year, dlg.month, dlg.day = tomorrow.year, tomorrow.month, tomorrow.day
	dlg.editing = nil
	dialog.heading:SetText("New event")
	dialog.create:SetText("Create event")
	dialog.typeBtn:Enable()
	dialog.repeatLabel:Show()
	dialog.repeatBtn:Show()
	dialog.title:SetText("")
	dialog.hour:SetText(tostring(DEFAULT_HOUR))
	dialog.minute:SetText(string.format("%02d", DEFAULT_MINUTE))
	seedGroup()
	dialog.description:SetText("")
	dialog.error:SetText("")
	dialog.info:SetText(
		calendarInfo()
			.. " The first event is created now; for a series, click Create next "
			.. "on the Schedule tab for each one after it."
	)
	refreshDialog()
	UI.OpenSidecar(dialog.frame)
end

-- The notes part of an event description: what is left once the instance
-- and Needs lines that we write ourselves are taken away.
function ScheduleView.NotesFrom(description, meta)
	local out = {}
	for line in tostring(description or ""):gmatch("[^\n]+") do
		local generated =
			line:match("^Needs: %d+ tanks?, %d+ healers?, %d+ DPS$")
		if not generated and meta and meta.instance then
			generated = line:find(": " .. meta.instance, 1, true) ~= nil
				and line:find("^[^:]+: ") ~= nil
		end
		if not generated then
			out[#out + 1] = line
		end
	end
	return table.concat(out, "\n")
end

-- Opens the panel to change an event the game has open. `data` is what
-- Schedule.ReadOpenEvent returned, `anchor` the frame to sit beside. This
-- is not a sidecar, so the sign-up panel (and the open event) stay put.
function ScheduleView.OpenEdit(data, eventId, anchor, onSaved)
	if not dialog then
		buildDialog()
	end
	local info = data.info or {}
	local meta = Schedule.Meta(eventId)
	state.calOffset, state.calKnown = Schedule.CalendarOffset()
	local wall = Schedule.WallFromInfo(info.time) or Schedule.Today(time())
	dlg.typeIdx, dlg.repeatIdx, dlg.autoTitle = 1, 1, nil
	for i, t in ipairs(types()) do
		if t.value == info.eventType then
			dlg.typeIdx = i
		end
	end
	dlg.instance = meta and meta.instance or nil
	dlg.year, dlg.month, dlg.day = wall.year, wall.month, wall.day
	dlg.editing = { eventId = eventId, onSaved = onSaved }
	dialog.heading:SetText("Edit event")
	dialog.create:SetText("Save changes")
	dialog.typeBtn:Disable()
	dialog.repeatLabel:Hide()
	dialog.repeatBtn:Hide()
	dialog.title:SetText(info.title or "")
	dialog.hour:SetText(tostring(wall.hour or 0))
	dialog.minute:SetText(string.format("%02d", wall.minute or 0))
	local needs = meta and meta.needs or {}
	dialog.size:SetText(meta and meta.size and tostring(meta.size) or "")
	dialog.tank:SetText(needs.tank and tostring(needs.tank) or "")
	dialog.healer:SetText(needs.healer and tostring(needs.healer) or "")
	dialog.dps:SetText(needs.dps and tostring(needs.dps) or "")
	dialog.description:SetText(ScheduleView.NotesFrom(info.description, meta))
	dialog.error:SetText("")
	dialog.info:SetText(
		calendarInfo()
			.. " Sign-ups are kept. Changes go to the game calendar when you save."
	)
	refreshDialog()
	local f = dialog.frame
	if GL.Settings then
		GL.Settings.ApplyTo(f)
	end
	if anchor then
		UI.DockBeside(f, anchor)
	else
		f:ClearAllPoints()
		f:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
	end
	f:Show()
	f:Raise()
end

-- Closes the edit panel (when its event's panel goes away).
function ScheduleView.CloseEdit()
	if dialog and dlg.editing then
		dialog.frame:Hide()
	end
end

-- For the tests: the panel's choices without clicking through the popups.
function ScheduleView.PickInstance(name)
	for _, item in ipairs(instanceItems()) do
		if item.value == name then
			chooseInstance(item)
			return true
		end
	end
	return false
end

-- For the tests: the dialog's fields.
function ScheduleView.DialogFields()
	return dialog
end

function ScheduleView.SelectType(index)
	selectType(index)
end

function ScheduleView.SelectRepeat(index)
	selectRepeat(index)
end

function ScheduleView.SetDate(year, month, day)
	setDate(year, month, day)
end

function ScheduleView.SetField(name, text)
	dialog[name]:SetText(text)
end

function ScheduleView.InstanceItems()
	return instanceItems()
end

------------------------------------------------------------------------
-- The tab
------------------------------------------------------------------------

local function showRowTooltip(r, row)
	local ev = r.event
	local lines = {
		{ ev.title, UI.TIP.title },
		{
			Schedule.DateText(ev.wall)
				.. "  "
				.. Schedule.TimeText(ev.wall, state.calOffset),
		},
	}
	if ev.by then
		lines[#lines + 1] = { "Created by " .. ev.by, UI.TIP.muted }
	end
	local age = Schedule.SignupAge(ev.id)
	if age then
		lines[#lines + 1] = {
			"Sign-ups read "
				.. Schedule.FormatUntil(math.max(0, time() - age))
				.. " ago.",
			UI.TIP.muted,
		}
	end
	lines[#lines + 1] = { "Click for sign-ups.", UI.TIP.good }
	UI.ShowTooltip(row, "ANCHOR_RIGHT", lines)
end

local function showReminderTooltip(chip, reminder)
	UI.ShowTooltip(chip, "ANCHOR_TOP", {
		{ "Remind " .. reminder.label .. " before", UI.TIP.title },
		{ "Click to switch on or off.", UI.TIP.muted },
	})
end

function ScheduleView.Build(parent)
	local panel = UI.ContentPanel(parent)

	local newBtn =
		UI.MakeButton(panel, 104, ScheduleView.OpenDialog, 24, "primary")
	ui.newBtn = newBtn
	newBtn:SetText("+ New event")
	newBtn:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, 0)
	local calBtn = UI.MakeButton(panel, 150, function()
		if not Schedule.OpenBlizzardCalendar() then
			GL.Print("The game's calendar window could not be opened.")
		end
	end, 24)
	calBtn:SetText("Open game calendar")
	calBtn:SetPoint("LEFT", newBtn, "RIGHT", 6, 0)
	local refreshBtn = UI.MakeButton(panel, 76, function()
		Schedule.RequestData()
		ScheduleView.Reload()
		Schedule.RefreshSignups(nil, GL.SignupView.Current() ~= nil)
	end, 24)
	refreshBtn:SetText("Refresh")
	refreshBtn:SetPoint("LEFT", calBtn, "RIGHT", 6, 0)

	-- Reminder chips, right-aligned: lit when on
	ui.reminderBtns = {}
	local anchor
	for i = #Schedule.REMINDERS, 1, -1 do
		local r = Schedule.REMINDERS[i]
		local chip = UI.MakeButton(panel, 46, function()
			Schedule.ToggleReminder(r.key)
		end, 24)
		chip:SetText(r.label)
		chip:SetScript("OnEnter", function(self)
			showReminderTooltip(self, r)
		end)
		chip:SetScript("OnLeave", function()
			UI.HideTooltip()
		end)
		if anchor then
			chip:SetPoint("RIGHT", anchor, "LEFT", -4, 0)
		else
			chip:SetPoint("TOPRIGHT", panel, "TOPRIGHT", 0, 0)
		end
		ui.reminderBtns[r.key] = chip
		anchor = chip
	end
	local remLabel =
		panel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	remLabel:SetPoint("RIGHT", anchor, "LEFT", -8, 0)
	remLabel:SetText("Remind:")

	ui.info = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	ui.info:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, -36)
	UI.SetColor(ui.info, T.textMuted)

	ui.pendingText = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	ui.pendingText:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, -58)
	UI.SetColor(ui.pendingText, T.accent)
	ui.nextBtn = UI.MakeButton(panel, 100, function()
		Schedule.CreateNext()
	end, 24, "primary")
	ui.nextBtn:SetText("Create next")
	ui.nextBtn:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -84, -52)
	ui.clearBtn = UI.MakeButton(panel, 76, Schedule.ClearPending, 24)
	ui.clearBtn:SetText("Discard")
	ui.clearBtn:SetPoint("TOPRIGHT", panel, "TOPRIGHT", 0, -52)

	tbl = UI.MakeTable(panel, {
		columns = COLUMNS,
		rowHeight = 28,
		top = -96,
		headerY = -78,
		ruleY = -94,
		bar = true,
		onClick = function(r)
			if r.event.id then
				GL.SignupView.Open(r.event.id)
			end
		end,
		onEnter = showRowTooltip,
		isSelected = function(r)
			return r.event.id ~= nil and GL.SignupView.Current() == r.event.id
		end,
	})
	UI.OnSidecarChange(function()
		if tbl and tbl.fill then
			tbl:Paint()
		end
	end)
	tbl.onScroll = paint

	ui.empty = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	ui.empty:SetPoint("TOPLEFT", panel, "TOPLEFT", 4, -112)
	ui.empty:SetWidth(560)
	ui.empty:SetJustifyH("LEFT")
	UI.SetColor(ui.empty, T.textMuted)
	ui.empty:SetText(
		"No guild events in the next 30 days. Click + New event to create one, "
			.. "or Refresh if you just opened the game."
	)
	ui.scan = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	ui.scan:SetPoint("TOPLEFT", ui.empty, "BOTTOMLEFT", 0, -10)
	ui.scan:SetWidth(560)
	ui.scan:SetJustifyH("LEFT")
	UI.SetColor(ui.scan, T.textFaint)

	ui.status = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	ui.status:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 0, 0)
	ui.status:SetWidth(UI.CONTENT_W - 8)
	ui.status:SetJustifyH("LEFT")
	UI.SetColor(ui.status, T.success)

	panel:SetScript("OnShow", function()
		Schedule.RequestData()
		ScheduleView.Reload()
		Schedule.RefreshSignups(nil, GL.SignupView.Current() ~= nil)
	end)
	Schedule.Subscribe(function()
		if panel:IsShown() then
			ScheduleView.Reload()
		end
	end)
	ui.panel = panel
	return panel
end

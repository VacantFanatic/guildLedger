-- Settings panel: opened from the gear button. Every control calls the module
-- that owns the setting, so the tabs and this panel always agree.
local _, GL = ...

local Settings = GL.Settings
local UI = GL.UI
local T = UI.TOKENS

local SettingsView = {}
GL.SettingsView = SettingsView

local WIDTH, HEIGHT, INNER = 380, 560, 340
local ROW = 30

local frame
local ui = { toggles = {}, buttons = {} }

local function percent(value)
	return string.format("%d%%", math.floor(value * 100 + 0.5))
end

local function windowLabel(n)
	return n == 0 and "All raids" or ("Last " .. n .. " raids")
end

------------------------------------------------------------------------
-- Painting
------------------------------------------------------------------------

local function paint()
	local s = Settings.Get()
	ui.font:SetText(Settings.FontInfo(s.font).label)
	ui.font.selectedValue = s.font
	ui.file:SetText(s.customFont or "")
	ui.text:Set(s.textScale)
	ui.text.value:SetText(percent(s.textScale))
	ui.heading:Set(s.headingScale)
	ui.heading.value:SetText(percent(s.headingScale))
	ui.window:Set(s.windowScale)
	ui.window.value:SetText(percent(s.windowScale))
	ui.opacity:Set(Settings.Opacity())
	ui.opacity.value:SetText(percent(Settings.Opacity()))
	UI.SetButtonActive(ui.toggles.shiftMove, s.shiftToMove)
	UI.SetButtonActive(ui.toggles.reduceMotion, s.reduceMotion)
	ui.buttons.look:SetText("Look: " .. Settings.LookLabel(s.look))

	local launcher = GL.db.launcher
	UI.SetButtonActive(ui.toggles.shown, not launcher.hidden)
	UI.SetButtonActive(ui.toggles.locked, launcher.locked)
	UI.SetButtonActive(ui.toggles.perms, GL.Permissions.Enabled())
	ui.buttons.rank:SetText(
		"Officers: " .. GL.Polls.RankName(GL.Roster.OfficerRank()) .. "+"
	)
	for _, r in ipairs(GL.Schedule.REMINDERS) do
		UI.SetButtonActive(
			ui.toggles["rem" .. r.key],
			GL.Schedule.ReminderEnabled(r.key)
		)
	end
	local at = GL.Attendance.Settings()
	UI.SetButtonActive(ui.toggles.auto, at.auto)
	ui.buttons.window:SetText(windowLabel(at.window))
	local roles = GL.Roles.Settings()
	ui.buttons.size:SetText("Group of " .. roles.size)
	ui.buttons.active:SetText("Active in " .. roles.activeDays .. " days")
	ui.buttons.level:SetText(
		roles.minLevel > 0 and ("Level " .. roles.minLevel .. "+")
			or "Any level"
	)
	UI.SetButtonActive(ui.toggles.alts, roles.includeAlts)
	UI.SetButtonActive(ui.toggles.skipAway, roles.skipAway)
	local rv = GL.Review.Rules()
	ui.buttons.rvFrom:SetText(
		"Promote from " .. GL.Polls.RankName(rv.promoteFrom)
	)
	ui.buttons.rvActive:SetText("Active in " .. rv.activeDays .. " days")
	ui.buttons.rvLevel:SetText("Level " .. rv.minLevel .. "+")
	ui.buttons.rvPct:SetText("Attend " .. rv.minPct .. "%+")
	ui.buttons.rvTenure:SetText("In guild " .. rv.minTenure .. "d+")
	ui.buttons.rvWindow:SetText(
		rv.window == 0 and "All raids" or ("Last " .. rv.window .. " raids")
	)
	ui.buttons.rvInactive:SetText("Away " .. rv.inactiveDays .. " days")
	ui.buttons.rvLow:SetText("Low under " .. rv.lowPct .. "%")
	ui.message:SetText(SettingsView.message or "")
end

function SettingsView.Refresh()
	if frame and frame:IsShown() then
		paint()
	end
end

------------------------------------------------------------------------
-- Building
------------------------------------------------------------------------

local y
local host -- the scrolling body that holds the controls
local rowDefs = {}

local function heading(text)
	y = y - 8
	local fs = host:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	fs:SetPoint("TOPLEFT", 16, y)
	fs:SetText(text)
	y = y - 20
end

-- A row of buttons: { key, text, width, onClick, toggle }. Toggles show
-- on or off with the active edge.
local function buttons(list)
	local def = { y = y, buttons = {}, widths = {} }
	for _, b in ipairs(list) do
		local btn = UI.MakeButton(host, b.width, b.onClick, 24)
		btn:SetText(b.text or "")
		ui[b.toggle and "toggles" or "buttons"][b.key] = btn
		def.buttons[#def.buttons + 1] = btn
		def.widths[#def.widths + 1] = b.width
	end
	rowDefs[#rowDefs + 1] = def
	y = y - ROW
end

-- Places every button row so it fits the body width (UI.FitWidths).
local function layoutRows(width)
	for _, def in ipairs(rowDefs) do
		local widths = UI.FitWidths(def.widths, width - 32, 4, 56)
		local x = 16
		for i, btn in ipairs(def.buttons) do
			btn:SetWidth(widths[i])
			btn:ClearAllPoints()
			btn:SetPoint("TOPLEFT", host, "TOPLEFT", x, def.y)
			x = x + widths[i] + 4
		end
	end
end
SettingsView.LayoutRows = layoutRows

-- Each button row's total width after layout (the tests check they fit).
function SettingsView.RowWidths()
	local out = {}
	for _, def in ipairs(rowDefs) do
		local sum = 4 * (#def.buttons - 1)
		for _, b in ipairs(def.buttons) do
			sum = sum + b:GetWidth()
		end
		out[#out + 1] = sum
	end
	return out
end

local function sliderRow(label, key, scaleKey)
	local fs = host:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	fs:SetPoint("TOPLEFT", 16, y - 4)
	fs:SetText(label)
	UI.SetColor(fs, T.textMuted)
	local s = UI.MakeSlider(
		host,
		170,
		Settings.MIN_SCALE,
		Settings.MAX_SCALE,
		Settings.STEP,
		function(value)
			Settings.SetScale(scaleKey, value)
		end
	)
	s:SetPoint("TOPLEFT", 130, y - 4)
	s.value = host:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	s.value:SetPoint("LEFT", s, "RIGHT", 8, 0)
	ui[key] = s
	y = y - ROW
end

-- Window opacity: 40% to 100%.
local function opacityRow()
	local fs = host:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	fs:SetPoint("TOPLEFT", 16, y - 4)
	fs:SetText("Window opacity")
	UI.SetColor(fs, T.textMuted)
	local s = UI.MakeSlider(
		host,
		170,
		Settings.MIN_OPACITY,
		1,
		0.05,
		Settings.SetOpacity
	)
	s:SetPoint("TOPLEFT", 130, y - 4)
	s.value = host:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	s.value:SetPoint("LEFT", s, "RIGHT", 8, 0)
	ui.opacity = s
	y = y - ROW
end

local function fontItems()
	local items = {}
	for i, f in ipairs(Settings.FONTS) do
		items[i] = { text = f.label, value = f.key }
	end
	return items
end

function SettingsView.PickFont(key)
	local ok, err = Settings.SetFont(key)
	SettingsView.message = ok and "" or err
	paint()
end

-- Loads the font file named in the box from GuildLedger\\Fonts.
function SettingsView.LoadFile()
	local ok, err = Settings.SetCustomFont(ui.file:GetText())
	SettingsView.message = ok and "" or err
	paint()
end

local function buildAppearance()
	heading("Appearance")
	local label =
		host:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	label:SetPoint("TOPLEFT", 16, y - 6)
	label:SetText("Font")
	UI.SetColor(label, T.textMuted)
	ui.font = UI.MakeDropdown(host, 210, fontItems, function(item)
		SettingsView.PickFont(item.value)
	end)
	ui.font:SetPoint("TOPLEFT", 130, y)
	y = y - ROW
	local fileLabel =
		host:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	fileLabel:SetPoint("TOPLEFT", 16, y - 6)
	fileLabel:SetText("Your font file")
	UI.SetColor(fileLabel, T.textMuted)
	ui.file = UI.MakeEditBox(host, 140)
	ui.file:SetMaxLetters(60)
	ui.file:SetPoint("TOPLEFT", 130, y)
	ui.file:SetScript("OnEnterPressed", function()
		SettingsView.LoadFile()
	end)
	local load = UI.MakeButton(host, 64, SettingsView.LoadFile, 24)
	load:SetText("Load")
	load:SetPoint("LEFT", ui.file, "RIGHT", 6, 0)
	y = y - ROW
	sliderRow("Text size", "text", "textScale")
	sliderRow("Heading size", "heading", "headingScale")
	sliderRow("Window size", "window", "windowScale")
	opacityRow()
	buttons({
		{
			key = "shiftMove",
			text = "Move windows with Shift",
			width = 190,
			toggle = true,
			onClick = function()
				Settings.SetShiftToMove(not Settings.Get().shiftToMove)
			end,
		},
	})
	buttons({
		{
			key = "reduceMotion",
			text = "Reduce motion",
			width = 120,
			toggle = true,
			onClick = function()
				Settings.SetReduceMotion(not Settings.Get().reduceMotion)
			end,
		},
		{
			key = "look",
			width = 190,
			onClick = function()
				Settings.CycleLook()
				SettingsView.message =
					"The new look reaches every window after /reload."
				paint()
			end,
		},
	})
	buttons({
		{
			key = "reset",
			text = "Reset appearance",
			width = 150,
			onClick = function()
				SettingsView.message = ""
				Settings.Reset()
			end,
		},
	})
end

local function buildFloating()
	heading("Floating button")
	buttons({
		{
			key = "shown",
			text = "Shown",
			width = 100,
			toggle = true,
			onClick = function()
				GL.Launcher.ToggleHidden()
				paint()
			end,
		},
		{
			key = "locked",
			text = "Locked",
			width = 100,
			toggle = true,
			onClick = function()
				GL.Launcher.SetLocked(not GL.db.launcher.locked)
				paint()
			end,
		},
		{
			key = "resetPos",
			text = "Reset position",
			width = 120,
			onClick = GL.Launcher.ResetPosition,
		},
	})
end

local function buildPermissions()
	heading("Who sees what")
	buttons({
		{
			key = "perms",
			text = "Hide by rank",
			width = 120,
			toggle = true,
			onClick = function()
				GL.Permissions.SetEnabled(not GL.Permissions.Enabled())
				GL.Window.Refresh()
				paint()
			end,
		},
		{
			key = "rank",
			width = 200,
			onClick = function()
				GL.Polls.CycleOfficerRank()
				GL.Window.Refresh()
			end,
		},
	})
end

local function buildReminders()
	heading("Schedule reminders")
	local chips = {}
	for _, r in ipairs(GL.Schedule.REMINDERS) do
		chips[#chips + 1] = {
			key = "rem" .. r.key,
			text = r.label .. " before",
			width = 100,
			toggle = true,
			onClick = function()
				GL.Schedule.ToggleReminder(r.key)
			end,
		}
	end
	buttons(chips)
end

local function buildAttendance()
	heading("Raid attendance")
	buttons({
		{
			key = "auto",
			text = "Record automatically",
			width = 170,
			toggle = true,
			onClick = GL.Attendance.ToggleAuto,
		},
		{
			key = "window",
			width = 150,
			onClick = GL.Attendance.CycleWindow,
		},
	})
end

local function buildRoleFit()
	heading("Role fit")
	buttons({
		{ key = "size", width = 120, onClick = GL.Roles.CycleSize },
		{ key = "active", width = 150, onClick = GL.Roles.CycleActive },
	})
	buttons({
		{ key = "level", width = 120, onClick = GL.Roles.CycleLevel },
		{
			key = "alts",
			text = "Count alts",
			width = 120,
			toggle = true,
			onClick = GL.Roles.ToggleAlts,
		},
		{
			key = "skipAway",
			text = "Skip away members",
			width = 150,
			toggle = true,
			onClick = GL.Roles.ToggleSkipAway,
		},
	})
end

local function buildReview()
	heading("Review rules")
	buttons({
		{
			key = "rvFrom",
			width = 180,
			onClick = GL.Review.CyclePromoteFrom,
		},
		{
			key = "rvActive",
			width = 150,
			onClick = function()
				GL.Review.Cycle("activeDays")
			end,
		},
	})
	buttons({
		{
			key = "rvLevel",
			width = 100,
			onClick = function()
				GL.Review.Cycle("minLevel")
			end,
		},
		{
			key = "rvPct",
			width = 120,
			onClick = function()
				GL.Review.Cycle("minPct")
			end,
		},
		{
			key = "rvTenure",
			width = 110,
			onClick = function()
				GL.Review.Cycle("minTenure")
			end,
		},
	})
	buttons({
		{
			key = "rvWindow",
			width = 100,
			onClick = function()
				GL.Review.Cycle("window")
			end,
		},
		{
			key = "rvInactive",
			width = 120,
			onClick = function()
				GL.Review.Cycle("inactiveDays")
			end,
		},
		{
			key = "rvLow",
			width = 110,
			onClick = function()
				GL.Review.Cycle("lowPct")
			end,
		},
	})
	buttons({
		{
			key = "rvReset",
			text = "Reset review rules",
			width = 160,
			onClick = GL.Review.ResetRules,
		},
		{
			key = "rvClear",
			text = "Show dismissed",
			width = 130,
			onClick = GL.Review.ClearDismissed,
		},
	})
end

local function subscribeAll()
	local function again()
		SettingsView.Refresh()
	end
	Settings.Subscribe(again)
	GL.Roles.Subscribe(again)
	GL.Attendance.Subscribe(again)
	GL.Schedule.Subscribe(again)
	GL.Polls.Subscribe(again)
	GL.Review.Subscribe(again)
	GL.Absences.Subscribe(again)
end

local function build()
	frame = UI.MakePanel("GuildLedgerSettings", WIDTH, HEIGHT, {
		minW = 380,
		minH = 420,
		maxH = 900,
	})
	UI.PanelTitle(frame, "Settings")
	local scroll
	scroll, host = UI.MakeScrollBody(frame, 44, 44)
	rowDefs = {}
	y = 0

	buildAppearance()
	buildFloating()
	buildPermissions()
	buildReminders()
	buildAttendance()
	buildRoleFit()
	buildReview()

	scroll:SetContentHeight(-y + 16)
	scroll.onResize = layoutRows
	layoutRows(WIDTH - 12)

	ui.message =
		frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	ui.message:SetPoint("BOTTOMLEFT", 16, 16)
	ui.message:SetWidth(INNER)
	ui.message:SetJustifyH("LEFT")
	UI.SetColor(ui.message, T.warning)

	frame:SetScript("OnShow", paint)
	subscribeAll()
end

function SettingsView.Open()
	if not frame then
		build()
	end
	SettingsView.message = ""
	UI.OpenSidecar(frame)
	paint()
end

function SettingsView.Toggle()
	if frame and frame:IsShown() then
		frame:Hide()
	else
		SettingsView.Open()
	end
end

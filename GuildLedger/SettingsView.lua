-- Settings panel: opened from the gear button. A list of sections on the
-- left, one section's controls on the right. Every control has a name and a
-- line saying what it does, and calls the module that owns the setting, so
-- the tabs and this panel always agree.
local _, GL = ...

local Settings = GL.Settings
local UI = GL.UI
local T = UI.TOKENS

local SettingsView = {}
GL.SettingsView = SettingsView

local WIDTH, HEIGHT = 540, 560
local NAV_W = 140
local BODY_W = WIDTH - NAV_W
local INNER = BODY_W - 40
SettingsView.WIDTH, SettingsView.HEIGHT = WIDTH, HEIGHT
SettingsView.NAV_W, SettingsView.BODY_W = NAV_W, BODY_W

local frame
local ui = { toggles = {}, buttons = {}, steppers = {}, nav = {}, panes = {} }

local function percent(value)
	return string.format("%d%%", math.floor(value * 100 + 0.5))
end

------------------------------------------------------------------------
-- Painting
------------------------------------------------------------------------

-- A toggle shows its state in words as well as by its edge.
local function setToggle(btn, on)
	UI.SetButtonActive(btn, on)
	btn:SetText(on and "On" or "Off")
end

local confirm = UI.MakeConfirm()

local controls = {} -- { section, key, kind, label, desc }
local toggleDefs = {} -- key -> { get }
local stepDefs = {} -- key -> { choices, get, set, fmt, desc }

-- The range a stepper covers, from its first to its last choice.
local function rangeText(def)
	local list = def.choices()
	if #list < 2 or def.unordered then
		return ""
	end
	return " From " .. def.fmt(list[1]) .. " to " .. def.fmt(list[#list]) .. "."
end

local function paintStepper(key, def)
	local st = ui.steppers[key]
	local list = def.choices()
	local v = def.get()
	st.value:SetText(def.fmt(v))
	st.hint:SetText(def.desc .. rangeText(def))
	st.atStart = #list == 0 or v == list[1]
	st.atEnd = #list == 0 or v == list[#list]
	st.prev:SetEnabled(not st.atStart)
	st.next:SetEnabled(not st.atEnd)
end

local PREVIEW_ORDER = { "panel", "bg", "border", "text", "accent", "primary" }

-- Paints the preview swatches from a look's own definition.
local function paintPreview(key)
	local colors = UI.LookColors(key)
	ui.preview.colors = colors
	for i, name in ipairs(PREVIEW_ORDER) do
		UI.Fill(ui.preview.swatches[i], colors[name])
	end
	UI.Fill(ui.preview.backdrop, colors.border)
end

local function paintAppearance(s)
	ui.font:SetText(Settings.FontInfo(s.font).label)
	ui.font.selectedValue = s.font
	ui.file:SetText(s.customFont or "")
	for _, k in ipairs({ "text", "heading", "window" }) do
		local v = s[k .. "Scale"]
		ui[k]:Set(v)
		ui[k].value:SetText(percent(v))
	end
	ui.opacity:Set(Settings.Opacity())
	ui.opacity.value:SetText(percent(Settings.Opacity()))
	ui.look:SetText(Settings.LookLabel(s.look))
	ui.look.selectedValue = s.look
	paintPreview(s.look)
	UI.PaintConfirmButton(
		ui.buttons.reset,
		confirm:Pending("reset"),
		"Reset",
		"Click again"
	)
end

local function paint()
	paintAppearance(Settings.Get())
	for key, def in pairs(toggleDefs) do
		setToggle(ui.toggles[key], def.get())
	end
	for key, def in pairs(stepDefs) do
		paintStepper(key, def)
	end
	ui.message:SetText(SettingsView.message or "")
end

function SettingsView.Refresh()
	if frame and frame:IsShown() then
		paint()
	end
end

------------------------------------------------------------------------
-- Rows
------------------------------------------------------------------------

local y
local host -- the scrolling body that holds the section panes
local pane -- the section being built
local scroll
local sections = {}

function SettingsView.Sections()
	return sections
end

function SettingsView.GetUI()
	return ui
end

-- Every control: { section, key, kind, label, desc }.
function SettingsView.Controls()
	return controls
end

local function muted(parent)
	local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	UI.SetColor(fs, T.textMuted)
	return fs
end

-- A section is its own pane; only the chosen one shows. Its title and one
-- line on what it covers come first.
local function heading(text, desc)
	if pane then
		pane.height = -y + 16
	end
	pane = CreateFrame("Frame", nil, host)
	pane:SetPoint("TOPLEFT", host, "TOPLEFT", 0, 0)
	pane:SetPoint("TOPRIGHT", host, "TOPRIGHT", 0, 0)
	ui.panes[#ui.panes + 1] = pane
	sections[#sections + 1] = { title = text, desc = desc }
	y = -10
	local fs = pane:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	fs:SetPoint("TOPLEFT", 16, y)
	fs:SetText(text)
	y = y - 18
	local d = muted(pane)
	d:SetPoint("TOPLEFT", 16, y)
	d:SetWidth(INNER)
	d:SetJustifyH("LEFT")
	d:SetText(desc)
	y = y - 28
end

-- Lines a description needs at the body width.
local function linesFor(text)
	return math.max(1, math.ceil(#text / 62))
end

-- One control: its name on the left, the control on the right (made by
-- place(pane, y)), and a line under them on what it does. Returns the
-- description text object so a stepper can add its range to it.
local function row(key, kind, label, desc, place)
	controls[#controls + 1] = {
		section = #sections,
		key = key,
		kind = kind,
		label = label,
		desc = desc,
	}
	local name = pane:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	name:SetPoint("TOPLEFT", 16, y - 7)
	name:SetText(label)
	place(pane, y)
	local d = muted(pane)
	d:SetPoint("TOPLEFT", 16, y - 28)
	d:SetWidth(INNER)
	d:SetJustifyH("LEFT")
	d:SetText(desc)
	local room = kind == "stepper" and " From 000 to 000." or ""
	y = y - 28 - linesFor(desc .. room) * 12 - 12
	return d
end

-- An On/Off button for a setting; get() reads it, set(on) writes it.
local function toggle(key, label, desc, get, set)
	toggleDefs[key] = { get = get }
	row(key, "toggle", label, desc, function(p, top)
		local b = UI.MakeButton(p, 60, function()
			set(not get())
			paint()
		end, UI.BTN_H)
		b:SetPoint("TOPRIGHT", p, "TOPRIGHT", -16, top)
		ui.toggles[key] = b
	end)
end

-- A button for an action (not a setting).
local function action(key, label, desc, text, onClick)
	row(key, "action", label, desc, function(p, top)
		local b = UI.MakeButton(p, 110, onClick, UI.BTN_H)
		b:SetText(text)
		b:SetPoint("TOPRIGHT", p, "TOPRIGHT", -16, top)
		ui.buttons[key] = b
	end)
end

-- Moves a stepper one choice in direction dir; it stops at either end.
function SettingsView.Step(key, dir)
	local def = stepDefs[key]
	if not def then
		return false
	end
	local list = def.choices()
	local v = #list > 0 and GL.Util.stepIn(list, def.get(), dir) or nil
	if v == nil or v == def.get() then
		return false
	end
	def.set(v)
	paint()
	return true
end

-- `< value >`: the value with its unit between two arrows. def: choices(),
-- get(), set(v), fmt(v); unordered lists show no "from .. to" range.
local function stepper(key, label, desc, def)
	def.desc = desc
	stepDefs[key] = def
	local d = row(key, "stepper", label, desc, function(p, top)
		local st = {}
		st.next = UI.MakeButton(p, 24, function()
			SettingsView.Step(key, 1)
		end, UI.BTN_H)
		st.next:SetText(">")
		st.next:SetPoint("TOPRIGHT", p, "TOPRIGHT", -16, top)
		st.value = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		st.value:SetWidth(112)
		st.value:SetJustifyH("CENTER")
		st.value:SetPoint("RIGHT", st.next, "LEFT", -4, 0)
		st.prev = UI.MakeButton(p, 24, function()
			SettingsView.Step(key, -1)
		end, UI.BTN_H)
		st.prev:SetText("<")
		st.prev:SetPoint("RIGHT", st.value, "LEFT", -4, 0)
		ui.steppers[key] = st
	end)
	ui.steppers[key].hint = d
end

-- A slider with its value beside it.
local function slider(key, label, desc, min, max, onChange)
	row(key, "slider", label, desc, function(p, top)
		local s = UI.MakeSlider(p, 150, min, max, Settings.STEP, onChange)
		s:SetPoint("TOPRIGHT", p, "TOPRIGHT", -60, top - 3)
		s.value = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		s.value:SetPoint("LEFT", s, "RIGHT", 8, 0)
		ui[key] = s
	end)
end

local function fontItems()
	local items = {}
	for i, f in ipairs(Settings.FONTS) do
		items[i] = { text = f.label, value = f.key }
	end
	return items
end

local function lookItems()
	local items = {}
	for i, l in ipairs(Settings.LOOKS) do
		items[i] = { text = l.label, value = l.key }
	end
	return items
end

function SettingsView.PickFont(key)
	local ok, err = Settings.SetFont(key)
	SettingsView.message = ok and "" or err
	paint()
end

function SettingsView.PickLook(key)
	Settings.SetLook(key)
	SettingsView.message =
		"Reload the UI to apply the new look to windows that are open."
	paint()
end

-- Reloads the interface so every window picks up the look. Not in combat.
function SettingsView.ReloadNow()
	if InCombatLockdown() then
		SettingsView.message = "Reload after combat ends."
		paint()
		return
	end
	ReloadUI()
end

-- Loads the font file named in the box from GuildLedger\\Fonts.
function SettingsView.LoadFile()
	local ok, err = Settings.SetCustomFont(ui.file:GetText())
	SettingsView.message = ok and "" or err
	paint()
end

-- Two clicks: the first asks, the second resets fonts, sizes and looks.
function SettingsView.ResetAppearance()
	SettingsView.message = ""
	if confirm:Ask("reset", paint) then
		Settings.Reset()
	end
	paint()
end

------------------------------------------------------------------------
-- Sections
------------------------------------------------------------------------

local function scaleSlider(key, label, desc, scaleKey)
	slider(key, label, desc, Settings.MIN_SCALE, Settings.MAX_SCALE, function(v)
		Settings.SetScale(scaleKey, v)
	end)
end

local function buildText()
	heading("Text and fonts", "Pick a font and how large text is.")
	row(
		"font",
		"dropdown",
		"Font",
		"The typeface used for all GuildLedger text.",
		function(p, top)
			ui.font = UI.MakeDropdown(p, 190, fontItems, function(item)
				SettingsView.PickFont(item.value)
			end)
			ui.font:SetPoint("TOPRIGHT", p, "TOPRIGHT", -16, top)
		end
	)
	row(
		"file",
		"text",
		"Your font file",
		"A font file you put in GuildLedger\\Fonts. Type its name, then Load.",
		function(p, top)
			local load = UI.MakeButton(p, 56, SettingsView.LoadFile, UI.BTN_H)
			load:SetText("Load")
			load:SetPoint("TOPRIGHT", p, "TOPRIGHT", -16, top)
			ui.file = UI.MakeEditBox(p, 126)
			ui.file:SetMaxLetters(60)
			ui.file:SetPoint("RIGHT", load, "LEFT", -6, 0)
			ui.file:SetScript("OnEnterPressed", SettingsView.LoadFile)
		end
	)
	scaleSlider(
		"text",
		"Text size",
		"How large text is in every window, from 80% to 130%.",
		"textScale"
	)
	scaleSlider(
		"heading",
		"Heading size",
		"How large titles and headings are, from 80% to 130%.",
		"headingScale"
	)
end

local function buildWindows()
	heading("Windows", "How windows look and move.")
	scaleSlider(
		"window",
		"Window size",
		"Scales every GuildLedger window, from 80% to 130%.",
		"windowScale"
	)
	slider(
		"opacity",
		"Window opacity",
		"How see-through windows are, from "
			.. percent(Settings.MIN_OPACITY)
			.. " to 100%.",
		Settings.MIN_OPACITY,
		1,
		Settings.SetOpacity
	)
	toggle(
		"shiftMove",
		"Move with Shift",
		"Windows only move while Shift is held, so a stray click never drags them.",
		function()
			return Settings.Get().shiftToMove
		end,
		Settings.SetShiftToMove
	)
	toggle(
		"reduceMotion",
		"Reduce motion",
		"Turns off fades and glows.",
		function()
			return Settings.Get().reduceMotion
		end,
		Settings.SetReduceMotion
	)
	row(
		"look",
		"dropdown",
		"Look",
		"The colours and frame art of every window.",
		function(p, top)
			ui.look = UI.MakeDropdown(p, 160, lookItems, function(item)
				SettingsView.PickLook(item.value)
			end)
			ui.look:SetPoint("TOPRIGHT", p, "TOPRIGHT", -16, top)
		end
	)
	row(
		"lookPreview",
		"preview",
		"Preview",
		"Panel, button, border, text and accent colours of the chosen look.",
		function(p, top)
			local box = CreateFrame("Frame", nil, p)
			box:SetSize(158, 24)
			box:SetPoint("TOPRIGHT", p, "TOPRIGHT", -16, top)
			local back = box:CreateTexture(nil, "BACKGROUND")
			back:SetAllPoints(box)
			ui.preview = { swatches = {}, backdrop = back }
			for i = 1, #PREVIEW_ORDER do
				local t = box:CreateTexture(nil, "ARTWORK")
				t:SetSize(22, 20)
				t:SetPoint("LEFT", box, "LEFT", 2 + (i - 1) * 26, 0)
				ui.preview.swatches[i] = t
			end
		end
	)
	action(
		"reloadNow",
		"Apply to open windows",
		"Reload the UI so open windows use the new look. Not possible in combat.",
		"Reload now",
		SettingsView.ReloadNow
	)
	action(
		"reset",
		"Reset appearance",
		"Puts fonts, sizes, opacity and look back to their defaults. Asks twice.",
		"Reset",
		SettingsView.ResetAppearance
	)
end

local function buildFloating()
	heading(
		"Floating button",
		"The buttons that open GuildLedger: floating and minimap."
	)
	toggle(
		"shown",
		"Floating button",
		"Show a button on the screen that opens GuildLedger.",
		function()
			return not GL.db.launcher.hidden
		end,
		function()
			GL.Launcher.ToggleHidden()
		end
	)
	toggle(
		"minimap",
		"Minimap button",
		"Show a button on the minimap. Drag it around the minimap edge.",
		function()
			return not GL.db.launcher.minimapHidden
		end,
		function()
			GL.Launcher.ToggleMinimap()
		end
	)
	toggle(
		"locked",
		"Lock floating button",
		"Stops the floating button being dragged by accident.",
		function()
			return GL.db.launcher.locked
		end,
		GL.Launcher.SetLocked
	)
	action(
		"resetPos",
		"Button position",
		"Puts the floating button back where it started.",
		"Reset",
		GL.Launcher.ResetPosition
	)
end

local function buildPermissions()
	heading("Who sees what", "Limit tabs and tools by guild rank.")
	toggle(
		"perms",
		"Hide by rank",
		"Hides officer tabs and tools from members below the officer rank.",
		GL.Permissions.Enabled,
		function(on)
			GL.Permissions.SetEnabled(on)
			GL.Window.Refresh()
		end
	)
	stepper(
		"rank",
		"Officer rank",
		"Members at this rank or higher count as officers.",
		{
			choices = GL.Polls.Ranks,
			get = function()
				return GL.Roster.OfficerRank()
			end,
			set = function(v)
				GL.Polls.SetOfficerRank(v)
				GL.Window.Refresh()
			end,
			fmt = function(v)
				return GL.Polls.RankName(v) .. " and up"
			end,
			unordered = true,
		}
	)
end

local function buildCrafting()
	heading("Crafting", "Which recipes you share with the guild.")
	toggle(
		"share",
		"Share my recipes",
		"Your professions and recipes are sent to guild members who run GuildLedger.",
		function()
			return Settings.Get().shareRecipes ~= false
		end,
		Settings.SetShareRecipes
	)
end

local function buildHistory()
	heading(
		"Guild history",
		"Trends and the join, leave and rank log, shared between members."
	)
	toggle(
		"shareHistory",
		"Share guild history",
		"Daily guild counts and joins, leaves and rank changes go to guild members "
			.. "who run GuildLedger, so newcomers get the history too. Notes are "
			.. "never shared. You still receive history when this is off.",
		function()
			return Settings.Get().shareHistory ~= false
		end,
		Settings.SetShareHistory
	)
end

local function buildLoot()
	heading("Loot and bank", "What the Loot tab records and when to beep.")
	toggle(
		"requestSound",
		"Bank request sound",
		"A sound when a request needs an officer, and when yours is decided.",
		function()
			return Settings.Get().requestSound ~= false
		end,
		Settings.SetRequestSound
	)
	stepper(
		"lootQuality",
		"Record drops",
		"Guild members' drops at or above this quality are kept for 90 days.",
		{
			choices = function()
				return { 2, 3, 4 }
			end,
			get = GL.Loot.MinQuality,
			set = GL.Loot.SetMinQuality,
			fmt = GL.Loot.QualityLabel,
			unordered = true,
		}
	)
end

local function buildReminders()
	heading("Reminders", "A chat reminder before events you signed up for.")
	for _, r in ipairs(GL.Schedule.REMINDERS) do
		toggle(
			"rem" .. r.key,
			r.label .. " before",
			"Remind you in chat "
				.. r.label
				.. " before a signed-up event starts.",
			function()
				return GL.Schedule.ReminderEnabled(r.key)
			end,
			function()
				GL.Schedule.ToggleReminder(r.key)
			end
		)
	end
end

local function raids(n)
	return n == 0 and "All raids" or ("Last " .. n .. " raids")
end

local function days(n)
	return n .. " days"
end

local function levelText(n)
	return n > 0 and (n .. "+") or "Any level"
end

local function buildAttendance()
	heading("Raid attendance", "How raids are recorded.")
	toggle(
		"auto",
		"Record automatically",
		"Records your group ten minutes after a scheduled event starts.",
		function()
			return GL.Attendance.Settings().auto
		end,
		GL.Attendance.SetAuto
	)
	stepper(
		"window",
		"Raids counted",
		"How many recent raids the attendance percentages cover.",
		{
			choices = function()
				return GL.Attendance.WINDOWS
			end,
			get = function()
				return GL.Attendance.Settings().window
			end,
			set = GL.Attendance.SetWindow,
			fmt = raids,
			unordered = true,
		}
	)
end

-- A Roles setting stepped through its list.
local function roleStepper(key, name, label, desc, list, set, fmt)
	stepper(key, label, desc, {
		choices = function()
			return list
		end,
		get = function()
			return GL.Roles.Settings()[name]
		end,
		set = set,
		fmt = fmt,
	})
end

local function buildRoleFit()
	heading("Role fit", "How the Role fit tab judges a group.")
	roleStepper(
		"size",
		"size",
		"Group size",
		"The group size the Role fit tab plans for.",
		GL.Roles.SIZES,
		GL.Roles.SetSize,
		function(n)
			return n .. " players"
		end
	)
	roleStepper(
		"active",
		"activeDays",
		"Active within",
		"Members seen this recently count as active.",
		GL.Roles.ACTIVE_STEPS,
		GL.Roles.SetActive,
		days
	)
	roleStepper(
		"level",
		"minLevel",
		"Lowest level",
		"Members below this level are left out.",
		GL.Roles.LEVEL_STEPS,
		GL.Roles.SetLevel,
		levelText
	)
	toggle(
		"alts",
		"Count alts",
		"Count alts as well as mains in the totals.",
		function()
			return GL.Roles.Settings().includeAlts
		end,
		function()
			GL.Roles.ToggleAlts()
		end
	)
	toggle(
		"skipAway",
		"Skip away members",
		"Leave out members who are marked as away.",
		function()
			return GL.Roles.Settings().skipAway
		end,
		function()
			GL.Roles.ToggleSkipAway()
		end
	)
end

-- A Review rule stepped through Review.STEPS.
local function ruleStepper(key, label, desc, fmt)
	local id = "rv" .. key:sub(1, 1):upper() .. key:sub(2)
	stepper(id, label, desc, {
		choices = function()
			return GL.Review.STEPS[key]
		end,
		get = function()
			return GL.Review.Rules()[key]
		end,
		set = function(v)
			GL.Review.SetRule(key, v)
		end,
		fmt = fmt,
		unordered = key == "window",
	})
end

local function buildReview()
	heading(
		"Review rules",
		"When the Member review tab suggests promotions or removals."
	)
	stepper(
		"rvFrom",
		"Promote from",
		"Members at this rank or lower are considered for promotion.",
		{
			choices = GL.Polls.Ranks,
			get = function()
				return GL.Review.Rules().promoteFrom
			end,
			set = GL.Review.SetPromoteFrom,
			fmt = GL.Polls.RankName,
			unordered = true,
		}
	)
	ruleStepper(
		"activeDays",
		"Active within",
		"Candidates must have been seen this recently.",
		days
	)
	ruleStepper(
		"minLevel",
		"Lowest level",
		"Candidates must be at least this level.",
		levelText
	)
	ruleStepper(
		"minPct",
		"Attendance needed",
		"The attendance a candidate must have.",
		function(n)
			return n .. "%"
		end
	)
	ruleStepper(
		"minTenure",
		"Time in guild",
		"How long a candidate must have been a member.",
		days
	)
	ruleStepper(
		"window",
		"Raids counted",
		"How many recent raids attendance is measured over.",
		raids
	)
	ruleStepper(
		"inactiveDays",
		"Away for",
		"Members away this long are flagged for a conversation.",
		days
	)
	ruleStepper(
		"lowPct",
		"Low attendance",
		"Members under this attendance are flagged.",
		function(n)
			return "under " .. n .. "%"
		end
	)
	action(
		"rvReset",
		"Reset review rules",
		"Puts every review rule back to its default.",
		"Reset",
		GL.Review.ResetRules
	)
	action(
		"rvClear",
		"Dismissed members",
		"Brings back members you dismissed from the Member review tab.",
		"Show again",
		GL.Review.ClearDismissed
	)
end

------------------------------------------------------------------------
-- Navigation
------------------------------------------------------------------------

local current = 1

local function buildHelp()
	heading(
		"Troubleshooting",
		"Something not working? Copy a report to share when you ask for help."
	)
	action(
		"report",
		"Troubleshooting report",
		"Opens a copyable report with no character, guild or member names.",
		"Open report",
		function()
			GL.Report.Open()
		end
	)
end

function SettingsView.CurrentSection()
	return current
end

-- Shows one section (clamped to the sections there are) from the top.
function SettingsView.ShowSection(i)
	current = math.max(1, math.min(#ui.panes, i or 1))
	for n, p in ipairs(ui.panes) do
		if n == current then
			p:Show()
		else
			p:Hide()
		end
		UI.SetButtonActive(ui.nav[n], n == current)
	end
	local p = ui.panes[current]
	p:SetHeight(p.height)
	scroll:SetContentHeight(p.height)
	scroll:SetOffset(0)
end

local function buildNav()
	for i, sec in ipairs(sections) do
		local b = UI.MakeButton(frame, NAV_W - 20, function()
			SettingsView.ShowSection(i)
		end, 26)
		b:SetText(sec.title)
		b:SetPoint("TOPLEFT", frame, "TOPLEFT", 10, -(44 + (i - 1) * 30))
		ui.nav[i] = b
	end
	local rule = frame:CreateTexture(nil, "ARTWORK")
	rule:SetWidth(1)
	rule:SetPoint("TOPLEFT", frame, "TOPLEFT", NAV_W - 4, -44)
	rule:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", NAV_W - 4, 44)
	UI.Fill(rule, UI.COLORS.border)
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
		minW = WIDTH,
		minH = 420,
		maxH = 900,
	})
	UI.PanelTitle(frame, "Settings")
	local holder = CreateFrame("Frame", nil, frame)
	holder:SetPoint("TOPLEFT", frame, "TOPLEFT", NAV_W, 0)
	holder:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)
	scroll, host = UI.MakeScrollBody(holder, 44, 44)
	pane, sections, y = nil, {}, 0

	buildText()
	buildWindows()
	buildFloating()
	buildPermissions()
	buildCrafting()
	buildHistory()
	buildLoot()
	buildReminders()
	buildAttendance()
	buildRoleFit()
	buildReview()
	buildHelp()
	pane.height = -y + 16

	buildNav()
	ui.message =
		frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	ui.message:SetPoint("BOTTOMLEFT", NAV_W + 16, 16)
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
	confirm:Reset()
	UI.OpenSidecar(frame)
	SettingsView.ShowSection(current)
	paint()
end

function SettingsView.Toggle()
	if frame and frame:IsShown() then
		frame:Hide()
	else
		SettingsView.Open()
	end
end

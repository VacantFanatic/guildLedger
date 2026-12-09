-- Roster tab: searchable, sortable, filterable member table with alt links.
local _, GL = ...

local Roster = GL.Roster
local Alts = GL.Alts
local UI = GL.UI
local T = UI.TOKENS
local Profile = GL.Profile
local View = {}
GL.RosterView = View

local ROW_H = 20
local MAX_ROWS, DEFAULT_ROWS = 40, 15
local visible = DEFAULT_ROWS
local COL_GAP = 6
local REQUEST_INTERVAL = 20
local INACTIVE_STEPS = { 14, 30, 60 }
local WHEEL_STEP = 3
local INDENT = 14
local DIM = 0.55

local COLUMNS = {
	{ key = "name", label = "Name", width = 146 },
	{ key = "level", label = "Lvl", width = 34, center = true },
	{ key = "rank", label = "Rank", width = 90 },
	{ key = "zone", label = "Zone", width = 100 },
	{ key = "last", label = "Last seen", width = 66 },
	{ key = "role", label = "Role", width = 52, center = true },
	{ key = "alts", label = "Alts", width = 60, center = true },
}

-- Role colours; a role guessed from the class is drawn dimmer.
local ROLE_COLORS = {
	tank = T.info,
	healer = T.success,
	dps = T.warning,
}
local GUESS_DIM = 0.7
local ROLE_STEPS = { "tank", "healer", "dps", "unknown" }
local ROLE_LABELS =
	{ tank = "Tank", healer = "Healer", dps = "DPS", unknown = "none" }

local LAST_COLORS = {
	online = T.success,
	warn = T.warning,
	bad = T.danger,
	default = T.textMuted,
}

local state = {
	sortKey = "name",
	asc = true,
	group = false,
	search = "",
	onlineOnly = false,
	rankIndex = nil,
	inactiveDays = nil,
	role = nil,
	offset = 0,
	all = {},
	shown = {},
	scannedAt = nil,
}
local FRESH_TICK = 15 -- seconds between freshness label updates
local ui = { rows = {}, headers = {} }

local function saveState()
	local saved = GL.db.ui.roster
	saved.sortKey = state.sortKey
	saved.asc = state.asc
	saved.group = state.group
	saved.onlineOnly = state.onlineOnly
	saved.inactiveDays = state.inactiveDays
	saved.role = state.role
end

local function loadState()
	GL.db.ui.roster = GL.db.ui.roster or {}
	local saved = GL.db.ui.roster
	state.sortKey = saved.sortKey or state.sortKey
	if saved.asc ~= nil then
		state.asc = saved.asc
	end
	state.group = saved.group or false
	state.onlineOnly = saved.onlineOnly or false
	state.inactiveDays = saved.inactiveDays
	state.role = saved.role
end

------------------------------------------------------------------------
-- Painting
------------------------------------------------------------------------

local function setColor(fontString, rgb, factor)
	factor = factor or 1
	fontString:SetTextColor(rgb[1] * factor, rgb[2] * factor, rgb[3] * factor)
end

local function classColor(e)
	return UI.ClassColorTable(e.classFile)
end

local function altsText(e)
	if e.mainName then
		return "alt"
	end
	if (e.altCount or 0) > 0 then
		return "+" .. e.altCount
	end
	return ""
end

local function paintRow(row, e)
	row.entry = e
	local cells = row.cells
	local factor = e.contextOnly and DIM or 1
	local indent = (e.depth or 0) * INDENT

	cells.name:ClearAllPoints()
	cells.name:SetPoint("LEFT", row, "LEFT", 4 + indent, 0)
	cells.name:SetWidth(COLUMNS[1].width - indent)
	cells.name:SetText(e.name)
	setColor(cells.name, classColor(e), factor)

	cells.level:SetText(tostring(e.level))
	cells.rank:SetText(e.rank)
	cells.zone:SetText(e.zone)
	setColor(cells.zone, e.online and T.text or T.textMuted, factor)
	local text, severity = Roster.LastSeen(e)
	if e.away then
		text = text .. " (away)"
	end
	cells.last:SetText(text)
	setColor(cells.last, LAST_COLORS[severity or "default"], factor)
	cells.role:SetText(e.role or "?")
	setColor(
		cells.role,
		ROLE_COLORS[e.role] or T.textHint,
		factor * (e.roleSource == "class" and GUESS_DIM or 1)
	)
	cells.alts:SetText(altsText(e))
	setColor(cells.alts, T.info, factor)
	UI.AddSelection(row)
	UI.RowSelect(row, GL.ProfileView.Current() == e.guid)
	row:Show()
end

local function maxOffset()
	return math.max(0, #state.shown - visible)
end

local function updateRows()
	for i, row in ipairs(ui.rows) do
		local e = i <= visible and state.shown[state.offset + i]
		if e then
			paintRow(row, e)
		else
			row.entry = nil
			row:Hide()
		end
	end
end

local function syncSlider()
	local max = maxOffset()
	ui.syncing = true
	ui.slider:SetMinMaxValues(0, max)
	ui.slider:SetValue(state.offset)
	ui.syncing = false
	ui.slider:SetShown(max > 0)
end

local function setOffset(value)
	state.offset = math.max(0, math.min(maxOffset(), math.floor(value + 0.5)))
	updateRows()
	syncSlider()
end

local function updateHeaders()
	for _, col in ipairs(COLUMNS) do
		local label = col.label
		if state.sortKey == col.key then
			label = label .. (state.asc and " ^" or " v")
		end
		ui.headers[col.key]:SetText(label)
	end
end

local function rankLabel()
	if state.rankIndex == nil then
		return "Rank: All"
	end
	for _, r in ipairs(Roster.Ranks(state.all)) do
		if r.index == state.rankIndex then
			return "Rank: " .. r.name
		end
	end
	state.rankIndex = nil
	return "Rank: All"
end

local function updateButtons()
	ui.onlineBtn:SetText(
		state.onlineOnly and "Online only: on" or "Online only: off"
	)
	ui.rankBtn:SetText(rankLabel())
	ui.inactiveBtn:SetText(
		state.inactiveDays and ("Inactive: " .. state.inactiveDays .. "d+")
			or "Inactive: any"
	)
	ui.groupBtn:SetText(state.group and "Group alts: on" or "Group alts: off")
	UI.SetButtonActive(ui.onlineBtn, state.onlineOnly)
	UI.SetButtonActive(ui.rankBtn, state.rankIndex ~= nil)
	UI.SetButtonActive(ui.inactiveBtn, state.inactiveDays ~= nil)
	UI.SetButtonActive(ui.groupBtn, state.group)
	ui.roleBtn:SetText(
		"Role: " .. (state.role and ROLE_LABELS[state.role] or "All")
	)
	UI.SetButtonActive(ui.roleBtn, state.role ~= nil)
end

local function updateFooter()
	local all = Roster.Summary(state.all)
	ui.footer:SetText(
		string.format(
			"%d shown of %d members  |  %d online  |  %d inactive %dd+",
			#state.shown,
			all.total,
			all.online,
			all.inactive,
			Roster.BAD_DAYS
		)
	)
end

local function refresh()
	local filtered = Roster.Filter(state.all, state)
	local function sortList(list)
		Roster.Sort(list, state.sortKey, state.asc)
	end
	if state.group then
		state.shown = Alts.GroupByMain(state.all, filtered, sortList)
	else
		for _, e in ipairs(state.all) do
			e.depth, e.contextOnly = 0, false
		end
		sortList(filtered)
		state.shown = filtered
	end
	updateHeaders()
	updateButtons()
	updateFooter()
	setOffset(state.offset)
end

------------------------------------------------------------------------
-- Public actions (also used by the tests)
------------------------------------------------------------------------

-- Opens the shown rows as text to copy (CSV or plain).
function View.Export()
	return UI.OpenTextWindow(
		"Export members",
		Roster.EXPORT_FORMATS,
		function(key)
			return Roster.ExportText(state.shown, key)
		end
	)
end

-- "Updated 5 min ago" for the last completed scan, or "Not scanned yet".
function View.FreshnessText(at, now)
	if not at then
		return "Not scanned yet"
	end
	return "Updated " .. GL.Util.Ago(math.max(0, (now or time()) - at))
end

function View.ScannedAt()
	return state.scannedAt
end

function View.UpdateFreshness()
	if ui.freshness then
		ui.freshness:SetText(View.FreshnessText(state.scannedAt))
	end
end

function View.Header()
	return ui
end

function View.Reload()
	state.all = Roster.Scan()
	state.scannedAt = time()
	View.UpdateFreshness()
	Alts.Annotate(state.all)
	Profile.Annotate(state.all)
	-- Drop a rank filter whose rank no longer exists in the guild.
	if state.rankIndex ~= nil then
		local found = false
		for _, r in ipairs(Roster.Ranks(state.all)) do
			if r.index == state.rankIndex then
				found = true
			end
		end
		if not found then
			state.rankIndex = nil
		end
	end
	refresh()
end

-- Local tags or notes changed: refresh what search matches against.
function View.Retag()
	Profile.Annotate(state.all)
	refresh()
end

function View.SetSearch(text)
	state.search = text or ""
	state.offset = 0
	refresh()
end

function View.SetSort(key)
	if state.sortKey == key then
		state.asc = not state.asc
	else
		state.sortKey = key
		state.asc = true
	end
	saveState()
	refresh()
end

function View.ToggleOnlineOnly()
	state.onlineOnly = not state.onlineOnly
	state.offset = 0
	saveState()
	refresh()
end

function View.CycleRole()
	local nextRole
	if state.role == nil then
		nextRole = ROLE_STEPS[1]
	else
		for i, r in ipairs(ROLE_STEPS) do
			if r == state.role then
				nextRole = ROLE_STEPS[i + 1]
			end
		end
	end
	state.role = nextRole
	state.offset = 0
	saveState()
	refresh()
end

-- Sets (or with nil clears) a member's role tag. Roster and sign-ups
-- refresh through the profile listeners.
function View.SetRole(e, role)
	Profile.SetRole(e.guid, role)
end

function View.ToggleGroup()
	state.group = not state.group
	state.offset = 0
	saveState()
	refresh()
end

function View.CycleRank()
	local ranks = Roster.Ranks(state.all)
	local nextIndex
	if state.rankIndex == nil then
		nextIndex = ranks[1] and ranks[1].index
	else
		for i, r in ipairs(ranks) do
			if r.index == state.rankIndex then
				nextIndex = ranks[i + 1] and ranks[i + 1].index
			end
		end
	end
	state.rankIndex = nextIndex
	state.offset = 0
	refresh()
end

function View.CycleInactive()
	local nextDays
	if state.inactiveDays == nil then
		nextDays = INACTIVE_STEPS[1]
	else
		for i, d in ipairs(INACTIVE_STEPS) do
			if d == state.inactiveDays then
				nextDays = INACTIVE_STEPS[i + 1]
			end
		end
	end
	state.inactiveDays = nextDays
	state.offset = 0
	saveState()
	refresh()
end

function View.GetShown()
	return state.shown
end

function View.GetAll()
	return state.all
end

-- Items for the right-click menu on a member.
function View.MenuItems(e)
	local items = {
		{
			text = "View profile",
			onClick = function()
				GL.ProfileView.Open(e.guid)
			end,
		},
		{
			text = "Link as alt of...",
			onClick = function()
				GL.AltsView.OpenPicker(e, state.all)
			end,
		},
	}
	if e.mainName then
		items[#items + 1] = {
			text = "Unlink from " .. e.mainName,
			onClick = function()
				Alts.Unlink(e.guid)
			end,
		}
	end
	if GL.Permissions.Can("absences") then
		items[#items + 1] = {
			text = "Away notice...",
			onClick = function()
				GL.AbsenceView.Open(e.guid, e.name)
			end,
		}
	end
	if GL.Permissions.Can("blocklist") then
		items[#items + 1] = {
			text = "Add to do-not-invite...",
			onClick = function()
				GL.BlocklistView.Open(e.name)
			end,
		}
	end
	if GL.Permissions.Can("tabRecruits") then
		items[#items + 1] = {
			text = "Add to prospects",
			onClick = function()
				GL.Recruits.AddQuick(e)
			end,
		}
	end
	for _, role in ipairs({ "tank", "healer", "dps" }) do
		items[#items + 1] = {
			text = "Set role: " .. ROLE_LABELS[role],
			onClick = function()
				View.SetRole(e, role)
			end,
		}
	end
	if Profile.RoleTag(e.guid) then
		items[#items + 1] = {
			text = "Clear role",
			onClick = function()
				View.SetRole(e, nil)
			end,
		}
	end
	return items
end

------------------------------------------------------------------------
-- Building the frames
------------------------------------------------------------------------

local function showMemberTooltip(row)
	local e = row.entry
	if not e then
		return
	end
	GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
	local c = classColor(e)
	GameTooltip:AddLine(e.name, c[1], c[2], c[3])
	GameTooltip:AddLine(
		string.format("Level %d %s - %s", e.level, e.class, e.rank),
		1,
		1,
		1
	)
	if e.zone ~= "" then
		GameTooltip:AddLine(e.zone, 0.7, 0.7, 0.7)
	end
	if e.mainName then
		GameTooltip:AddLine("Alt of " .. e.mainName, 0.6, 0.8, 1)
	elseif e.altNames and #e.altNames > 0 then
		GameTooltip:AddLine(
			"Alts: " .. table.concat(e.altNames, ", "),
			0.6,
			0.8,
			1,
			true
		)
	end
	if e.note ~= "" then
		GameTooltip:AddLine("Note: " .. e.note, 0.9, 0.9, 0.5, true)
	end
	if e.officerNote ~= "" then
		GameTooltip:AddLine("Officer: " .. e.officerNote, 0.5, 0.8, 1, true)
	end
	if (e.tagText or "") ~= "" then
		GameTooltip:AddLine("Tags: " .. e.tagText, 0.8, 0.6, 1, true)
	end
	if (e.localNote or "") ~= "" then
		GameTooltip:AddLine("My note: " .. e.localNote, 0.7, 1, 0.7, true)
	end
	GameTooltip:AddLine(
		"Click: profile   Right-click: more options",
		0.5,
		0.5,
		0.5
	)
	GameTooltip:Show()
end

-- The x and width of each column for a panel `width` wide. The Zone column
-- takes whatever the others leave over (room for the scrollbar kept).
local function columnLayout(width)
	local used = 4
	for _, col in ipairs(COLUMNS) do
		used = used + col.width + COL_GAP
	end
	local extra = math.max(0, (width or used) - used - 16)
	local pos, x = {}, 4
	for _, col in ipairs(COLUMNS) do
		local w = col.width + (col.key == "zone" and extra or 0)
		pos[col.key] = { x = x, w = w }
		x = x + w + COL_GAP
	end
	return pos, x
end
View.ColumnLayout = columnLayout

local function buildRow(parent, index, width)
	local row = CreateFrame("Button", nil, parent)
	row:SetSize(width, ROW_H)
	row:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -(index - 1) * ROW_H)
	row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
	row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	UI.Stripe(row, index)
	UI.AddSelection(row)
	row.cells = {}
	local x = 4
	for _, col in ipairs(COLUMNS) do
		local fs =
			row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		fs:SetPoint("LEFT", row, "LEFT", x, 0)
		fs:SetWidth(col.width)
		fs:SetJustifyH(col.center and "CENTER" or "LEFT")
		fs:SetWordWrap(false)
		row.cells[col.key] = fs
		x = x + col.width + COL_GAP
	end
	row:SetScript("OnEnter", showMemberTooltip)
	row:SetScript("OnLeave", function()
		UI.HideTooltip()
	end)
	row:SetScript("OnClick", function(self, button)
		if not self.entry then
			return
		end
		if button == "RightButton" then
			UI.HideTooltip()
			UI.OpenMenu(View.MenuItems(self.entry))
		else
			GL.ProfileView.Open(self.entry.guid)
		end
	end)
	row:Hide()
	return row
end

local function buildHeaders(panel, top)
	local x = 4
	for _, col in ipairs(COLUMNS) do
		local h = CreateFrame("Button", nil, panel)
		h:SetSize(col.width, 20)
		h:SetPoint("TOPLEFT", panel, "TOPLEFT", x, top)
		local fs = h:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
		fs:SetPoint("LEFT")
		fs:SetWidth(col.width)
		fs:SetJustifyH(col.center and "CENTER" or "LEFT")
		h:SetFontString(fs)
		h:SetScript("OnClick", function()
			View.SetSort(col.key)
		end)
		ui.headers[col.key] = h
		x = x + col.width + COL_GAP
	end
end

local function requestRoster()
	local now = GetTime()
	if ui.lastRequest and now - ui.lastRequest < REQUEST_INTERVAL then
		return
	end
	ui.lastRequest = now
	local request = (C_GuildInfo and C_GuildInfo.GuildRoster) or GuildRoster
	if request then
		pcall(request)
	end
end

local function buildSearchRow(panel)
	-- Row 1: search left; freshness, Refresh and Export right
	local searchLabel =
		panel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	searchLabel:SetPoint("TOPLEFT", 0, -7)
	searchLabel:SetText("Search")
	ui.search = UI.MakeEditBox(panel, 220)
	panel.searchBox = ui.search -- Ctrl+F target (Window.lua)
	ui.search:SetPoint("LEFT", searchLabel, "RIGHT", 10, 0)
	ui.search:SetScript("OnTextChanged", function(self)
		View.SetSearch(self:GetText())
	end)
	ui.search:SetScript("OnEscapePressed", function(self)
		self:ClearFocus()
	end)
	ui.search:SetScript("OnEnterPressed", function(self)
		self:ClearFocus()
	end)
	-- Right group, read right to left: Export, Refresh, freshness.
	ui.exportBtn = UI.MakeButton(panel, 80, View.Export, UI.BTN_H)
	ui.exportBtn:SetText("Export")
	ui.exportBtn:SetPoint("TOPRIGHT", panel, "TOPRIGHT", 0, 0)
	ui.refreshBtn = UI.MakeButton(panel, 80, function()
		ui.lastRequest = nil
		requestRoster()
		View.Reload()
	end, UI.BTN_H)
	ui.refreshBtn:SetText("Refresh")
	ui.refreshBtn:SetPoint("TOPRIGHT", ui.exportBtn, "TOPLEFT", -6, 0)
	ui.freshness =
		panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	ui.freshness:SetPoint("RIGHT", ui.refreshBtn, "LEFT", -8, 0)
	UI.SetColor(ui.freshness, T.textMuted)
	View.UpdateFreshness()
end

local function buildFilterRow(panel)
	-- Row 2: filters
	ui.onlineBtn = UI.MakeButton(panel, 112, View.ToggleOnlineOnly)
	ui.onlineBtn:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, -32)
	ui.rankBtn = UI.MakeButton(panel, 130, View.CycleRank)
	ui.rankBtn:SetPoint("LEFT", ui.onlineBtn, "RIGHT", 6, 0)
	ui.inactiveBtn = UI.MakeButton(panel, 112, View.CycleInactive)
	ui.inactiveBtn:SetPoint("LEFT", ui.rankBtn, "RIGHT", 6, 0)
	ui.groupBtn = UI.MakeButton(panel, 112, View.ToggleGroup)
	ui.groupBtn:SetPoint("LEFT", ui.inactiveBtn, "RIGHT", 6, 0)
	ui.roleBtn = UI.MakeButton(panel, 100, View.CycleRole)
	ui.roleBtn:SetPoint("LEFT", ui.groupBtn, "RIGHT", 6, 0)
end

local function buildScrollbar(panel, rows)
	-- Scrollbar
	local slider = CreateFrame("Slider", nil, panel)
	slider:SetOrientation("VERTICAL")
	slider:SetSize(10, visible * ROW_H)
	slider:SetPoint("TOPLEFT", rows, "TOPRIGHT", 6, 0)
	slider:SetValueStep(1)
	local track = slider:CreateTexture(nil, "BACKGROUND")
	track:SetAllPoints()
	UI.Fill(track, T.hover)
	local thumb = slider:CreateTexture(nil, "OVERLAY")
	thumb:SetSize(10, 28)
	thumb:SetColorTexture(T.accent[1], T.accent[2], T.accent[3], 0.8)
	slider:SetThumbTexture(thumb)
	slider:SetMinMaxValues(0, 0)
	slider:SetScript("OnValueChanged", function(_, value)
		if ui.syncing then
			return
		end
		state.offset = math.floor(value + 0.5)
		updateRows()
	end)
	ui.slider = slider
end

-- More or fewer rows as the window is resized.
local function watchResize(panel, rows, rowsWidth)
	panel:SetScript("OnSizeChanged", function()
		visible = UI.FitRows(panel, 90, ROW_H, 24, MAX_ROWS, DEFAULT_ROWS)
		local w = panel:GetWidth()
		if type(w) ~= "number" or w <= 0 then
			w = rowsWidth
		end
		local pos, right = columnLayout(w)
		rows:SetSize(math.max(right - COL_GAP, w - 16), visible * ROW_H)
		ui.slider:SetHeight(visible * ROW_H)
		for key, h in pairs(ui.headers) do
			h:SetWidth(pos[key].w)
			h:ClearAllPoints()
			h:SetPoint("TOPLEFT", panel, "TOPLEFT", pos[key].x, -68)
			h:GetFontString():SetWidth(pos[key].w)
		end
		for _, row in ipairs(ui.rows) do
			row:SetWidth(rows:GetWidth())
			for key, fs in pairs(row.cells) do
				if key ~= "name" then
					fs:ClearAllPoints()
					fs:SetPoint("LEFT", row, "LEFT", pos[key].x, 0)
				end
				fs:SetWidth(pos[key].w)
			end
		end
		ui.pos = pos
		setOffset(state.offset)
	end)
end

local function buildFooter(panel)
	ui.footer = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	ui.footer:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 4, 0)
	UI.SetColor(ui.footer, T.textMuted)
end

local function watchLive(panel)
	-- Live updates while the tab is open
	local events = CreateFrame("Frame")
	events:RegisterEvent("GUILD_ROSTER_UPDATE")
	events:SetScript("OnEvent", function()
		if panel:IsShown() and not ui.pending then
			ui.pending = true
			C_Timer.After(0.5, function()
				ui.pending = false
				if panel:IsShown() then
					View.Reload()
				end
			end)
		end
	end)
	Alts.Subscribe(function()
		if panel:IsShown() then
			View.Reload()
		end
	end)
	Profile.Subscribe(function()
		if panel:IsShown() then
			View.Retag()
		end
	end)
end

function View.Build(parent)
	loadState()
	local panel = UI.ContentPanel(parent)
	UI.OnSidecarChange(function()
		if ui.rows[1] and panel:IsShown() then
			updateRows()
		end
	end)
	panel:EnableMouseWheel(true)
	panel:SetScript("OnMouseWheel", function(_, delta)
		setOffset(state.offset - delta * WHEEL_STEP)
	end)
	buildSearchRow(panel)
	buildFilterRow(panel)

	-- Table
	buildHeaders(panel, -68)
	local rowsWidth = 0
	for _, col in ipairs(COLUMNS) do
		rowsWidth = rowsWidth + col.width + COL_GAP
	end
	local rows = CreateFrame("Frame", nil, panel)
	rows:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, -90)
	rows:SetSize(rowsWidth, visible * ROW_H)
	UI.BoxAround(panel, rows, 1)
	for i = 1, MAX_ROWS do
		ui.rows[i] = buildRow(rows, i, rowsWidth)
	end
	buildScrollbar(panel, rows)
	watchResize(panel, rows, rowsWidth)
	buildFooter(panel)
	watchLive(panel)

	panel:SetScript("OnShow", function()
		requestRoster()
		View.Reload()
	end)
	-- Keep "Updated N min ago" current while the tab is open.
	local waited = 0
	panel:SetScript("OnUpdate", function(_, elapsed)
		waited = waited + (elapsed or 0)
		if waited >= FRESH_TICK then
			waited = 0
			View.UpdateFreshness()
		end
	end)
	ui.panel = panel
	return panel
end

-- Roles tab: how your active members split into tanks, healers and DPS
-- against a target group, with one-click role tagging for the rest.
local _, GL = ...

local Roles = GL.Roles
local Roster = GL.Roster
local Profile = GL.Profile
local UI = GL.UI
local T = UI.TOKENS

local RolesView = {}
GL.RolesView = RolesView

local MAX_ROWS, DEFAULT_ROWS, ROW_H = 40, 8, 24
local visible = DEFAULT_ROWS
local PANEL_WIDTH = UI.CONTENT_W
local WHEEL_STEP = 3
local BAR_W = 300
local ROLE_BUTTONS = {
	{ role = "tank", label = "Tank" },
	{ role = "healer", label = "Healer" },
	{ role = "dps", label = "DPS" },
}

local state = { model = nil, rows = {}, offset = 0 }
local ui = { rows = {}, targets = {} }

local function levelText(n)
	return n == 0 and "any" or tostring(n)
end

local classColor = UI.ClassColor

------------------------------------------------------------------------
-- Model
------------------------------------------------------------------------

local function compose()
	local s = Roles.Settings()
	return Roles.Compose(Roster.Scan(), {
		activeDays = s.activeDays,
		minLevel = s.minLevel,
		includeAlts = s.includeAlts,
		skipAway = s.skipAway,
		isAway = function(guid)
			return GL.Absences.IsAway(guid, time()) ~= nil
		end,
		targets = s.targets,
		alts = GL.db.alts,
		profiles = GL.db.profiles,
	})
end

function RolesView.GetModel()
	return state.model
end

function RolesView.GetRows()
	return state.rows
end

-- Click a role button: set that role, or clear it if it was already set.
function RolesView.AssignRole(entry, role)
	if Profile.RoleTag(entry.guid) == role then
		Profile.SetRole(entry.guid, nil)
	else
		Profile.SetRole(entry.guid, role)
	end
end

------------------------------------------------------------------------
-- Painting
------------------------------------------------------------------------

local function maxOffset()
	return math.max(0, #state.rows - visible)
end

local function summaryText(model)
	local parts = { Roles.ShortText(model.fit) }
	parts[#parts + 1] = string.format(
		"%d active %s counted",
		model.total,
		model.total == 1 and "member" or "members"
	)
	if model.counts.unknown > 0 then
		parts[#parts + 1] = model.counts.unknown .. " without a role"
	end
	if model.skippedAlts > 0 then
		parts[#parts + 1] = string.format(
			"%d %s left out",
			model.skippedAlts,
			model.skippedAlts == 1 and "alt" or "alts"
		)
	end
	return table.concat(parts, "   |   ")
end

local function paint()
	local s = Roles.Settings()
	local model = state.model
	ui.sizeBtn:SetText(string.format("Group: %d-man", s.size))
	ui.activeBtn:SetText(string.format("Active: %dd", s.activeDays))
	ui.levelBtn:SetText("Min level: " .. levelText(s.minLevel))
	ui.altsBtn:SetText(s.includeAlts and "Alts: included" or "Alts: left out")
	UI.SetButtonActive(ui.altsBtn, s.includeAlts)
	UI.SetButtonActive(ui.levelBtn, s.minLevel > 0)
	ui.listBtn:SetText(
		string.format("%s (%d)", Roles.LISTS[s.list].label, #state.rows)
	)
	for _, role in ipairs(Roles.ORDER) do
		local box = ui.targets[role]
		if not box:HasFocus() then
			box:SetText(tostring(s.targets[role] or 0))
		end
	end
	if not model then
		return
	end
	ui.bars:SetFit(model.fit)
	ui.summary:SetText(summaryText(model))

	for i, row in ipairs(ui.rows) do
		local e = i <= visible and state.rows[state.offset + i]
		if e then
			row.entry = e
			row.name:SetText(e.name)
			row.name:SetTextColor(classColor(e.classFile))
			row.level:SetText(tostring(e.level))
			row.source:SetText(
				e.roleSource == "tag" and "your tag"
					or (e.roleSource == "class" and "class guess" or "")
			)
			local tag = Profile.RoleTag(e.guid)
			for _, def in ipairs(ROLE_BUTTONS) do
				UI.SetButtonActive(row.buttons[def.role], tag == def.role)
			end
			row:Show()
		else
			row.entry = nil
			row:Hide()
		end
	end
	ui.empty:SetShown(#state.rows == 0)
end

function RolesView.Reload()
	state.model = compose()
	local s = Roles.Settings()
	state.rows = state.model.members[Roles.LISTS[s.list].key]
	state.offset = math.min(state.offset, maxOffset())
	paint()
end

------------------------------------------------------------------------
-- Building the tab
------------------------------------------------------------------------

local function buildRow(parent, index)
	local row = CreateFrame("Frame", nil, parent)
	row:SetSize(PANEL_WIDTH, ROW_H)
	row:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -(index - 1) * ROW_H)
	if index % 2 == 0 then
		local stripe = row:CreateTexture(nil, "BACKGROUND")
		stripe:SetAllPoints()
		stripe:SetColorTexture(1, 1, 1, 0.04)
	end
	row.name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	row.name:SetPoint("LEFT", 6, 0)
	row.name:SetWidth(170)
	row.name:SetJustifyH("LEFT")
	row.name:SetWordWrap(false)
	row.level = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	row.level:SetPoint("LEFT", 182, 0)
	row.level:SetWidth(30)
	row.level:SetJustifyH("CENTER")
	UI.SetColor(row.level, T.textMuted)
	row.source = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	row.source:SetPoint("LEFT", 220, 0)
	row.source:SetWidth(90)
	row.source:SetJustifyH("LEFT")
	UI.SetColor(row.source, T.textFaint)

	row.buttons = {}
	local anchor
	for i = #ROLE_BUTTONS, 1, -1 do
		local def = ROLE_BUTTONS[i]
		local b = UI.MakeButton(row, 64, function()
			if row.entry then
				RolesView.AssignRole(row.entry, def.role)
			end
		end, 20)
		b:SetText(def.label)
		if anchor then
			b:SetPoint("RIGHT", anchor, "LEFT", -4, 0)
		else
			b:SetPoint("RIGHT", row, "RIGHT", -4, 0)
		end
		row.buttons[def.role] = b
		anchor = b
	end
	row:Hide()
	return row
end

function RolesView.Build(parent)
	local panel = UI.ContentPanel(parent)
	panel:EnableMouseWheel(true)
	panel:SetScript("OnMouseWheel", function(_, delta)
		state.offset = math.max(
			0,
			math.min(maxOffset(), state.offset - delta * WHEEL_STEP)
		)
		paint()
	end)

	-- Row 1: what to count
	ui.sizeBtn = UI.MakeButton(panel, 130, Roles.CycleSize, 24)
	ui.sizeBtn:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, 0)
	ui.activeBtn = UI.MakeButton(panel, 110, Roles.CycleActive, 24)
	ui.activeBtn:SetPoint("LEFT", ui.sizeBtn, "RIGHT", 6, 0)
	ui.levelBtn = UI.MakeButton(panel, 140, Roles.CycleLevel, 24)
	ui.levelBtn:SetPoint("LEFT", ui.activeBtn, "RIGHT", 6, 0)
	ui.altsBtn = UI.MakeButton(panel, 140, Roles.ToggleAlts, 24)
	ui.altsBtn:SetPoint("LEFT", ui.levelBtn, "RIGHT", 6, 0)

	-- Row 2: the target group
	local targetLabel =
		panel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	targetLabel:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, -43)
	targetLabel:SetText("Target")
	local x = 56
	for _, def in ipairs({
		{ role = "tank", label = "Tanks" },
		{ role = "healer", label = "Healers" },
		{ role = "dps", label = "DPS" },
	}) do
		local label =
			panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		label:SetPoint("TOPLEFT", panel, "TOPLEFT", x, -43)
		label:SetText(def.label)
		UI.SetColor(label, T.textMuted)
		local box = UI.MakeEditBox(panel, 40)
		box:SetPoint("TOPLEFT", panel, "TOPLEFT", x + 52, -36)
		box:SetNumeric(true)
		box:SetMaxLetters(2)
		box:SetScript("OnTextChanged", function(self, userInput)
			if userInput then
				Roles.SetTarget(def.role, tonumber(self:GetText()))
			end
		end)
		box:SetScript("OnEscapePressed", function(self)
			self:ClearFocus()
		end)
		ui.targets[def.role] = box
		x = x + 126
	end

	ui.bars = UI.MakeFitBars(panel, BAR_W)
	ui.bars:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, -76)
	ui.summary =
		panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	ui.summary:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, -138)
	ui.summary:SetWidth(PANEL_WIDTH)
	ui.summary:SetJustifyH("LEFT")
	UI.SetColor(ui.summary, T.textMuted)

	-- The list: who needs a role, or who fills each one
	ui.listBtn = UI.MakeButton(panel, 200, Roles.CycleList, 24)
	ui.listBtn:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, -166)
	local hint =
		panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	hint:SetPoint("LEFT", ui.listBtn, "RIGHT", 10, 0)
	hint:SetText("Click a role to tag a member. Click it again to clear.")
	UI.SetColor(hint, T.textFaint)

	local rows = CreateFrame("Frame", nil, panel)
	rows:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, -198)
	rows:SetSize(PANEL_WIDTH, visible * ROW_H)
	for i = 1, MAX_ROWS do
		ui.rows[i] = buildRow(rows, i)
	end
	ui.empty = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	ui.empty:SetPoint("TOPLEFT", panel, "TOPLEFT", 4, -210)
	ui.empty:SetText("Nobody here with the current settings.")
	UI.SetColor(ui.empty, T.textFaint)

	panel:SetScript("OnSizeChanged", function()
		visible = UI.FitRows(panel, 198, ROW_H, 4, MAX_ROWS, DEFAULT_ROWS)
		rows:SetHeight(visible * ROW_H)
		paint()
	end)
	panel:SetScript("OnShow", RolesView.Reload)
	local function refreshIfShown()
		if panel:IsShown() then
			RolesView.Reload()
		end
	end
	Roles.Subscribe(refreshIfShown)
	Profile.Subscribe(refreshIfShown)
	GL.Alts.Subscribe(refreshIfShown)
	ui.panel = panel
	return panel
end

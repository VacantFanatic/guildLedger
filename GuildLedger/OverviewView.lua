-- Overview tab: how the guild is doing. Numbers, a 30-day chart, who the
-- guild is made of, and who needs a look.
local _, GL = ...

local History = GL.History
local Roles = GL.Roles
local Roster = GL.Roster
local UI = GL.UI
local T = UI.TOKENS

local OverviewView = {}
GL.OverviewView = OverviewView

local CHART_DAYS, CHART_H = 30, 80
local chartH = CHART_H
local COL_W, ROW_H, BAR_MAX = 190, 16, 70
local STAT_W, STAT_H, STAT_GAP = 116, 44, 7

local ui = { stats = {}, bars = {}, cols = {} }
local state = {}

local function classColor(classFile)
	return UI.ClassColorTable(classFile, T.textMuted)
end

local function className(key)
	if key == "?" then
		return "Unknown"
	end
	local names = LOCALIZED_CLASS_NAMES_MALE
	if names and names[key] then
		return names[key]
	end
	return key:sub(1, 1) .. key:sub(2):lower()
end

------------------------------------------------------------------------
-- Model
------------------------------------------------------------------------

-- Everything the tab shows, from a roster list. Pure apart from reading
-- settings and the log, so the tests can call it.
function OverviewView.Model(list, now)
	local s = Roster.Summary(list)
	local weekly = History.Events(7, now)
	local roleSettings = Roles.Settings()
	local composed = Roles.Compose(list, {
		activeDays = roleSettings.activeDays,
		minLevel = roleSettings.minLevel,
		includeAlts = roleSettings.includeAlts,
		alts = GL.db.alts,
		profiles = GL.db.profiles,
	})
	local attention, attentionTotal =
		History.Attention(list, GL.Roster.OfficerRank(), Roster.BAD_DAYS, 3)
	return {
		summary = s,
		joined = weekly.joined,
		left = weekly.left,
		members = History.Series("total", CHART_DAYS, now),
		online = History.Series("online", CHART_DAYS, now),
		trend = History.Trend("total", CHART_DAYS, now),
		breakdown = History.Breakdown(list, composed),
		away = GL.Absences.Upcoming(14, now),
		attention = attention,
		attentionTotal = attentionTotal,
	}
end

-- The five lower blocks as { frame, x, y, height } (for the tests).
function OverviewView.Blocks()
	return ui.blocks
end

function OverviewView.GetModel()
	return state.model
end

------------------------------------------------------------------------
-- Painting
------------------------------------------------------------------------

local function paintChart(model)
	local top = 1
	for i = 1, CHART_DAYS do
		top = math.max(top, model.members[i] or 0, model.online[i] or 0)
	end
	for i, bar in ipairs(ui.bars) do
		local total, online = model.members[i], model.online[i]
		if total then
			bar.total:SetHeight(math.max(1, chartH * total / top))
			bar.total:Show()
		else
			bar.total:Hide()
		end
		if online then
			bar.online:SetHeight(math.max(1, chartH * online / top))
			bar.online:Show()
		else
			bar.online:Hide()
		end
	end
	local days = 0
	for i = 1, CHART_DAYS do
		if model.members[i] then
			days = days + 1
		end
	end
	local text
	if days < 2 then
		text = "The chart fills in as you log in: one reading per day."
	else
		local t = model.trend or 0
		text = string.format(
			"%d days recorded. Members %s%d over the period.",
			days,
			t >= 0 and "+" or "",
			t
		)
	end
	ui.chartNote:SetText(text)
	ui.chartTop:SetText(tostring(top))
end

local function fillColumn(col, rows, colourFor)
	local top = 1
	for _, r in ipairs(rows) do
		top = math.max(top, r.count)
	end
	for i, row in ipairs(col.rows) do
		local r = rows[i]
		if r then
			row.label:SetText(r.label)
			row.count:SetText(tostring(r.count))
			row.fill:SetWidth(math.max(1, BAR_MAX * r.count / top))
			UI.Fill(row.fill, colourFor and colourFor(r) or T.accent)
			row:Show()
		else
			row:Hide()
		end
	end
end

local function paint()
	local model = state.model
	if not model then
		return
	end
	local s = model.summary
	local values = {
		{ s.total, T.text },
		{ s.online, T.success },
		{ s.inactive, s.inactive > 0 and T.warning or T.textMuted },
		{ model.joined, T.info },
		{ model.left, model.left > 0 and T.danger or T.textMuted },
	}
	for i, v in ipairs(values) do
		ui.stats[i].number:SetText(tostring(v[1]))
		UI.SetColor(ui.stats[i].number, v[2])
	end
	paintChart(model)

	local classRows = {}
	for _, r in ipairs(model.breakdown.classes) do
		classRows[#classRows + 1] = {
			label = className(r.key),
			count = r.count,
			key = r.key,
		}
	end
	fillColumn(ui.cols.classes, classRows, function(r)
		return classColor(r.key)
	end)
	fillColumn(ui.cols.roles, model.breakdown.roles or {}, nil)
	fillColumn(ui.cols.levels, model.breakdown.levels, nil)

	local lines = {}
	if model.attentionTotal == 0 then
		lines[1] = "Nobody on the officer ranks has been away for "
			.. Roster.BAD_DAYS
			.. " days or more."
	else
		for _, e in ipairs(model.attention) do
			lines[#lines + 1] = string.format(
				"%s (%s) last seen %s ago",
				e.name,
				e.rank,
				(Roster.LastSeen(e))
			)
		end
		if model.attentionTotal > #model.attention then
			lines[#lines + 1] = string.format(
				"and %d more",
				model.attentionTotal - #model.attention
			)
		end
	end
	ui.attention:SetText(table.concat(lines, "\n"))

	local away = {}
	for i = 1, math.min(4, #model.away) do
		local a = model.away[i]
		away[i] =
			string.format("%s  %s to %s", a.name, a.from:sub(6), a.to:sub(6))
	end
	if #model.away > 4 then
		away[#away + 1] = string.format("and %d more", #model.away - 4)
	end
	ui.away:SetText(
		#away > 0 and table.concat(away, "\n")
			or "Nobody has told you they are away."
	)
end

function OverviewView.Reload()
	state.model = OverviewView.Model(Roster.Scan())
	paint()
end

------------------------------------------------------------------------
-- Building
------------------------------------------------------------------------

local function buildColumn(panel, title, x, y, maxRows)
	local col = { rows = {} }
	local head = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	head:SetPoint("TOPLEFT", panel, "TOPLEFT", x, y)
	head:SetText(title)
	UI.SetColor(head, T.textMuted)
	for i = 1, maxRows do
		local row = CreateFrame("Frame", nil, panel)
		row:SetSize(COL_W, ROW_H)
		row:SetPoint("TOPLEFT", panel, "TOPLEFT", x, y - 18 - (i - 1) * ROW_H)
		row.label =
			row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		row.label:SetPoint("LEFT", 0, 0)
		row.label:SetWidth(56)
		row.label:SetJustifyH("LEFT")
		row.label:SetWordWrap(false)
		row.bar = row:CreateTexture(nil, "BACKGROUND")
		row.bar:SetPoint("LEFT", 60, 0)
		row.bar:SetSize(BAR_MAX, 6)
		UI.Fill(row.bar, UI.Alpha(UI.TW.gray700, 0.8))
		row.fill = row:CreateTexture(nil, "ARTWORK")
		row.fill:SetPoint("LEFT", 60, 0)
		row.fill:SetSize(1, 6)
		row.count =
			row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		row.count:SetPoint("LEFT", 60 + BAR_MAX + 6, 0)
		row.count:SetWidth(40)
		row.count:SetJustifyH("LEFT")
		UI.SetColor(row.count, T.textMuted)
		col.rows[i] = row
	end
	return col
end

function OverviewView.Build(parent)
	local panel = UI.ContentPanel(parent)

	local captions = {
		"Members",
		"Online now",
		"Inactive 30d+",
		"Joined, 7 days",
		"Left, 7 days",
	}
	local defs = {}
	for i, caption in ipairs(captions) do
		defs[i] = { label = caption, colour = T.text }
	end
	ui.stats = UI.MakeStatRow(panel, defs, STAT_W, STAT_H, STAT_GAP, nil)

	local chartHead =
		panel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	chartHead:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, -58)
	chartHead:SetText("Members and online, last 30 days")
	UI.SetColor(chartHead, T.textMuted)
	ui.chartTop =
		panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	ui.chartTop:SetPoint("TOPRIGHT", panel, "TOPRIGHT", 0, -58)
	UI.SetColor(ui.chartTop, T.textFaint)

	local chart = CreateFrame("Frame", nil, panel)
	chart:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, -76)
	UI.BoxAround(panel, chart, 1)
	local base = chart:CreateTexture(nil, "BACKGROUND")
	base:SetPoint("BOTTOMLEFT", 0, 0)
	UI.Fill(base, T.border)
	for i = 1, CHART_DAYS do
		local bar = {}
		bar.total = chart:CreateTexture(nil, "ARTWORK")
		UI.Fill(bar.total, UI.Alpha(UI.TW.gray600, 0.9))
		bar.online = chart:CreateTexture(nil, "OVERLAY")
		UI.Fill(bar.online, T.accent)
		ui.bars[i] = bar
	end
	ui.chartNote =
		panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	ui.chartNote:SetPoint("TOPLEFT", chart, "BOTTOMLEFT", 0, -6)
	UI.SetColor(ui.chartNote, T.textMuted)

	-- The five lower blocks hang straight off the panel (no zero-size
	-- container), and Relayout moves them under the chart.
	local function slot()
		return CreateFrame("Frame", nil, panel)
	end
	local classesF, rolesF, levelsF = slot(), slot(), slot()
	local attF, awayF = slot(), slot()
	for _, f in ipairs({ classesF, rolesF, levelsF, attF, awayF }) do
		UI.BoxAround(panel, f, 6)
	end
	ui.cols.classes = buildColumn(classesF, "Classes", 0, 0, 9)
	ui.cols.roles = buildColumn(rolesF, "Roles (active)", 0, 0, 3)
	ui.cols.levels = buildColumn(levelsF, "Levels", 0, 0, 7)

	local attHead = attF:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	attHead:SetPoint("TOPLEFT", attF, "TOPLEFT", 0, 0)
	attHead:SetText("Needs a look")
	UI.SetColor(attHead, T.textMuted)
	ui.attention =
		attF:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	ui.attention:SetPoint("TOPLEFT", attF, "TOPLEFT", 0, -18)
	ui.attention:SetWidth(COL_W)
	ui.attention:SetJustifyH("LEFT")
	ui.attention:SetJustifyV("TOP")
	UI.SetColor(ui.attention, T.text)

	local awayHead =
		awayF:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	awayHead:SetPoint("TOPLEFT", awayF, "TOPLEFT", 0, 0)
	awayHead:SetText("Away, next 14 days")
	UI.SetColor(awayHead, T.textMuted)
	ui.away = awayF:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	ui.away:SetPoint("TOPLEFT", awayF, "TOPLEFT", 0, -18)
	ui.away:SetWidth(COL_W)
	ui.away:SetJustifyH("LEFT")
	ui.away:SetJustifyV("TOP")
	UI.SetColor(ui.away, T.text)

	-- Spreads everything over the panel's current size.
	function OverviewView.Relayout()
		local w, h = panel:GetWidth(), panel:GetHeight()
		if type(w) ~= "number" or w <= 0 then
			w = UI.CONTENT_W
		end
		if type(h) ~= "number" or h <= 0 then
			h = 424
		end
		local statW = math.floor((w - 4 * STAT_GAP) / 5)
		for i, t in ipairs(ui.stats) do
			t:SetWidth(statW)
			t:ClearAllPoints()
			t:SetPoint(
				"TOPLEFT",
				panel,
				"TOPLEFT",
				(i - 1) * (statW + STAT_GAP),
				0
			)
		end
		chartH = GL.Util.clamp(CHART_H + math.floor((h - 424) * 0.45), 60, 200)
		chart:SetSize(w, chartH)
		base:SetSize(w, 1)
		local step = math.floor(w / CHART_DAYS)
		local barW = math.max(4, step - 6)
		for i, bar in ipairs(ui.bars) do
			local x = (i - 1) * step + math.floor((step - barW) / 2)
			bar.total:ClearAllPoints()
			bar.total:SetPoint("BOTTOMLEFT", chart, "BOTTOMLEFT", x, 1)
			bar.total:SetWidth(barW)
			bar.online:ClearAllPoints()
			bar.online:SetPoint("BOTTOMLEFT", chart, "BOTTOMLEFT", x + 3, 1)
			bar.online:SetWidth(math.max(2, barW - 6))
		end
		local top = 106 + chartH
		local colX = math.floor(w / 3)
		local blocks = {
			{ classesF, 6, 0, 162 },
			{ rolesF, colX + 6, 0, 66 },
			{ levelsF, 2 * colX + 6, 0, 130 },
			{ attF, colX + 6, 90, 60 },
			{ awayF, 2 * colX + 6, 148, 60 },
		}
		for _, b in ipairs(blocks) do
			b[1]:ClearAllPoints()
			b[1]:SetPoint("TOPLEFT", panel, "TOPLEFT", b[2], -(top + b[3]))
			b[1]:SetSize(COL_W, b[4])
		end
		ui.blocks = blocks
		if state.model then
			paintChart(state.model)
		end
	end
	panel:SetScript(
		"OnSizeChanged",
		UI.Guard("Overview layout", OverviewView.Relayout)
	)
	OverviewView.Relayout()

	OverviewView.panel = panel
	panel:SetScript("OnShow", UI.Guard("Overview", OverviewView.Reload))
	panel:Hide()
	return panel
end

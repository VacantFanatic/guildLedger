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
local ROW_H = 16
local STAT_W, STAT_H, STAT_GAP = 116, 44, 7
local AXIS_W = 18 -- left gutter of the chart: the "0" label
local DAY = 86400
local colW = 190

local ui = { stats = {}, bars = {}, cols = {} }
local state = {}

-- Column geometry for a panel width and text scale. A column is a third of
-- the panel; the label keeps room for the longest class name at that text
-- size, the bar takes what is left (36 to 110), then the count.
function OverviewView.Metrics(w, scale)
	scale = scale or 1
	local col = math.floor(w / 3) - 12
	local need = math.floor(66 * scale)
	local count = math.floor(28 * scale) + 6
	local bar = GL.Util.clamp(col - need - count - 10, 36, 110)
	return {
		colW = col,
		count = count,
		bar = bar,
		label = col - bar - count - 10,
	}
end

local function textScale()
	local s = GL.Settings and GL.Settings.Get()
	return s and tonumber(s.textScale) or 1
end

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
	now = now or time()
	local members = History.Series("total", CHART_DAYS, now)
	local firstIdx
	for i = 1, CHART_DAYS do
		if members[i] then
			firstIdx = i
			break
		end
	end
	return {
		firstIdx = firstIdx,
		firstLabel = firstIdx
			and History.ShortDate(now - (CHART_DAYS - firstIdx) * DAY),
		summary = s,
		joined = weekly.joined,
		left = weekly.left,
		members = members,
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

-- The chart's legend, axis labels and line segments (for the tests).
function OverviewView.Chart()
	return ui.chart
end

function OverviewView.GetModel()
	return state.model
end

------------------------------------------------------------------------
-- Painting
------------------------------------------------------------------------

-- Members is a stepped line: a flat segment per day with a reading and a
-- riser to the previous reading; online is bars.
local function paintLine(model, top)
	local step, prev = state.step or 6, nil
	for i, seg in ipairs(ui.chart.line) do
		local total = model.members[i]
		if total then
			local y = math.max(1, math.floor(chartH * total / top))
			local x = AXIS_W + (i - 1) * step
			seg.h:ClearAllPoints()
			seg.h:SetPoint("BOTTOMLEFT", ui.chart.frame, "BOTTOMLEFT", x, y - 1)
			seg.h:SetSize(step, 2)
			seg.h:Show()
			if prev then
				local lo, hi = math.min(prev, y), math.max(prev, y)
				seg.v:ClearAllPoints()
				seg.v:SetPoint(
					"BOTTOMLEFT",
					ui.chart.frame,
					"BOTTOMLEFT",
					x,
					lo - 1
				)
				seg.v:SetSize(2, hi - lo + 2)
				seg.v:Show()
			else
				seg.v:Hide()
			end
			prev = y
		else
			seg.h:Hide()
			seg.v:Hide()
		end
	end
end

local function paintAxis(model, days, w)
	local c = ui.chart
	if days < 2 or not model.firstIdx then
		c.axisFirst:SetText("")
		c.axisLast:SetText("")
		return
	end
	local x = AXIS_W + (model.firstIdx - 1) * (state.step or 6)
	x = math.min(x, math.max(AXIS_W, (w or UI.CONTENT_W) - 90))
	c.axisFirst:ClearAllPoints()
	c.axisFirst:SetPoint("TOPLEFT", c.frame, "BOTTOMLEFT", x, -3)
	c.axisFirst:SetText(model.firstLabel)
	c.axisLast:SetText("today")
end

local function paintChart(model)
	local top = 1
	for i = 1, CHART_DAYS do
		top = math.max(top, model.members[i] or 0, model.online[i] or 0)
	end
	for i, bar in ipairs(ui.bars) do
		local online = model.online[i]
		if online then
			bar.online:SetHeight(math.max(1, chartH * online / top))
			bar.online:Show()
		else
			bar.online:Hide()
		end
	end
	paintLine(model, top)
	local days = 0
	for i = 1, CHART_DAYS do
		if model.members[i] then
			days = days + 1
		end
	end
	paintAxis(model, days, state.w)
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
	ui.chartTop:SetText("peak " .. top)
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
			row.fill:SetWidth(math.max(1, (col.barW or 70) * r.count / top))
			UI.Fill(row.fill, colourFor and colourFor(r) or T.accent)
			row:Show()
		else
			row:Hide()
		end
	end
end

local placeBlocks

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
	if placeBlocks then
		placeBlocks()
	end
end

-- Paints a model (the tab's own, or one a test hands in).
function OverviewView.Show(model)
	state.model = model
	paint()
end

function OverviewView.Reload()
	OverviewView.Show(OverviewView.Model(Roster.Scan()))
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
		row:SetSize(colW, ROW_H)
		row:SetPoint("TOPLEFT", panel, "TOPLEFT", x, y - 18 - (i - 1) * ROW_H)
		row.label =
			row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		row.label:SetPoint("LEFT", 0, 0)
		row.label:SetJustifyH("LEFT")
		row.label:SetWordWrap(false)
		row.bar = row:CreateTexture(nil, "BACKGROUND")
		row.bar:SetHeight(6)
		UI.Fill(row.bar, UI.Alpha(UI.TW.gray700, 0.8))
		row.fill = row:CreateTexture(nil, "ARTWORK")
		row.fill:SetSize(1, 6)
		row.count =
			row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		row.count:SetJustifyH("LEFT")
		UI.SetColor(row.count, T.textMuted)
		col.rows[i] = row
	end
	return col
end

-- Sizes a column's rows for the current geometry.
local function sizeColumn(col, m)
	col.barW = m.bar
	for _, row in ipairs(col.rows) do
		row:SetSize(m.colW, ROW_H)
		row.label:SetWidth(m.label)
		row.bar:ClearAllPoints()
		row.bar:SetPoint("LEFT", m.label + 4, 0)
		row.bar:SetWidth(m.bar)
		row.fill:ClearAllPoints()
		row.fill:SetPoint("LEFT", m.label + 4, 0)
		row.count:ClearAllPoints()
		row.count:SetPoint("LEFT", m.label + 4 + m.bar + 6, 0)
		row.count:SetWidth(m.count)
	end
end

-- A legend entry: a swatch shaped like the series, then its name.
local function legendEntry(panel, name, swatchW, swatchH, colour)
	local e = {}
	e.swatch = panel:CreateTexture(nil, "OVERLAY")
	e.swatch:SetSize(swatchW, swatchH)
	UI.Fill(e.swatch, colour)
	e.label = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	e.label:SetText(name)
	UI.SetColor(e.label, T.textMuted)
	return e
end

-- The chart's header (title, legend, peak) and the pieces under it.
local function buildChartHeader(panel)
	local head = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	head:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, -58)
	head:SetText("Members and online, last 30 days")
	UI.SetColor(head, T.textMuted)
	ui.chartTop =
		panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	ui.chartTop:SetPoint("TOPRIGHT", panel, "TOPRIGHT", 0, -58)
	UI.SetColor(ui.chartTop, T.textFaint)
	local lg = {
		members = legendEntry(panel, "Members", 12, 2, T.text),
		online = legendEntry(panel, "Online", 6, 10, T.accent),
	}
	lg.online.label:SetPoint("RIGHT", ui.chartTop, "LEFT", -14, 0)
	lg.online.swatch:SetPoint("RIGHT", lg.online.label, "LEFT", -4, 0)
	lg.members.label:SetPoint("RIGHT", lg.online.swatch, "LEFT", -14, 0)
	lg.members.swatch:SetPoint("RIGHT", lg.members.label, "LEFT", -4, 0)
	return lg
end

local function buildChart(panel)
	ui.chart = { line = {}, bars = ui.bars, legend = buildChartHeader(panel) }
	local c = ui.chart
	local chart = CreateFrame("Frame", nil, panel)
	chart:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, -76)
	UI.BoxAround(panel, chart, 1)
	c.frame = chart
	c.base = chart:CreateTexture(nil, "BACKGROUND")
	c.base:SetPoint("BOTTOMLEFT", 0, 0)
	UI.Fill(c.base, T.border)
	for i = 1, CHART_DAYS do
		ui.bars[i] = { online = chart:CreateTexture(nil, "ARTWORK") }
		UI.Fill(ui.bars[i].online, T.accent)
		c.line[i] = {
			h = chart:CreateTexture(nil, "OVERLAY"),
			v = chart:CreateTexture(nil, "OVERLAY"),
		}
		UI.Fill(c.line[i].h, T.text)
		UI.Fill(c.line[i].v, T.text)
	end
	local function small(point, to, x, y)
		local f =
			panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		f:SetPoint(point, chart, to, x, y)
		UI.SetColor(f, T.textFaint)
		return f
	end
	c.axisZero = small("BOTTOMLEFT", "BOTTOMLEFT", 3, 3)
	c.axisZero:SetText("0")
	c.axisFirst = small("TOPLEFT", "BOTTOMLEFT", AXIS_W, -3)
	c.axisLast = small("TOPRIGHT", "BOTTOMRIGHT", 0, -3)
	ui.chartNote =
		panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	ui.chartNote:SetPoint("TOPLEFT", chart, "BOTTOMLEFT", 0, -20)
	UI.SetColor(ui.chartNote, T.textMuted)
	return chart
end

local function buildTextBlock(frame, title)
	local head = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	head:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
	head:SetText(title)
	UI.SetColor(head, T.textMuted)
	local text =
		frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	text:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, -18)
	text:SetWidth(colW)
	text:SetJustifyH("LEFT")
	text:SetJustifyV("TOP")
	UI.SetColor(text, T.text)
	return text
end

-- Height of a text block: measured when the client can, else by lines.
local function textHeight(fs, scale)
	local h = fs.GetStringHeight and fs:GetStringHeight()
	if type(h) == "number" and h > 0 then
		return math.ceil(h)
	end
	local _, lines = (fs:GetText() or ""):gsub("\n", "\n")
	return math.ceil((lines + 1) * 12 * scale)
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
	local chart = buildChart(panel)
	local base = ui.chart.base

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
	ui.attention = buildTextBlock(attF, "Needs a look")
	ui.away = buildTextBlock(awayF, "Away, next 14 days")

	-- Moves the lower blocks: the text blocks sit under the column above
	-- them and are as tall as their text.
	function placeBlocks()
		local w = state.w or UI.CONTENT_W
		local scale = textScale()
		local m = OverviewView.Metrics(w, scale)
		colW = m.colW
		for _, col in pairs(ui.cols) do
			sizeColumn(col, m)
		end
		ui.attention:SetWidth(colW)
		ui.away:SetWidth(colW)
		local colX = math.floor(w / 3)
		local rolesH = 18 + 3 * ROW_H
		local levelsH = 18 + 7 * ROW_H
		local blocks = {
			{ classesF, 6, 0, 18 + 9 * ROW_H },
			{ rolesF, colX + 6, 0, rolesH },
			{ levelsF, 2 * colX + 6, 0, levelsH },
			{
				attF,
				colX + 6,
				rolesH + 12,
				18 + textHeight(ui.attention, scale),
			},
			{
				awayF,
				2 * colX + 6,
				levelsH + 12,
				18 + textHeight(ui.away, scale),
			},
		}
		for _, b in ipairs(blocks) do
			b[1]:ClearAllPoints()
			b[1]:SetPoint(
				"TOPLEFT",
				panel,
				"TOPLEFT",
				b[2],
				-(state.top + b[3])
			)
			b[1]:SetSize(colW, b[4])
		end
		ui.blocks = blocks
	end

	-- Spreads everything over the panel's current size.
	function OverviewView.Relayout()
		local w, h = panel:GetWidth(), panel:GetHeight()
		if type(w) ~= "number" or w <= 0 then
			w = UI.CONTENT_W
		end
		if type(h) ~= "number" or h <= 0 then
			h = 424
		end
		state.w = w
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
		local step = math.max(2, math.floor((w - AXIS_W) / CHART_DAYS))
		state.step = step
		local barW = math.max(4, step - 6)
		for i, bar in ipairs(ui.bars) do
			local x = AXIS_W + (i - 1) * step + math.floor((step - barW) / 2)
			bar.online:ClearAllPoints()
			bar.online:SetPoint("BOTTOMLEFT", chart, "BOTTOMLEFT", x, 1)
			bar.online:SetWidth(barW)
		end
		-- title row, chart, axis dates, note, then the blocks
		state.top = 76 + chartH + 38
		placeBlocks()
		if state.model then
			paintChart(state.model)
		end
	end
	panel:SetScript(
		"OnSizeChanged",
		UI.Guard("Overview layout", OverviewView.Relayout)
	)
	GL.Settings.Subscribe(UI.Guard("Overview text size", OverviewView.Relayout))
	OverviewView.Relayout()

	OverviewView.panel = panel
	panel:SetScript("OnShow", UI.Guard("Overview", OverviewView.Reload))
	panel:Hide()
	return panel
end

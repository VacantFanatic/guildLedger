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
local BAR_W, BAR_GAP = 14, 6
local COL_W, ROW_H, BAR_MAX = 190, 16, 70
local STAT_W, STAT_H, STAT_GAP = 116, 44, 7

local ui = { stats = {}, bars = {}, cols = {} }
local state = {}

local function classColor(classFile)
	local colors = RAID_CLASS_COLORS
	local c = colors and classFile and colors[classFile]
	if c then
		return { c.r, c.g, c.b }
	end
	return T.textMuted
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
		History.Attention(list, GL.Polls.OfficerRank(), Roster.BAD_DAYS, 3)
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
			bar.total:SetHeight(math.max(1, CHART_H * total / top))
			bar.total:Show()
		else
			bar.total:Hide()
		end
		if online then
			bar.online:SetHeight(math.max(1, CHART_H * online / top))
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
	for i, caption in ipairs(captions) do
		local t = UI.MakeStatTab(panel, STAT_W, STAT_H, caption, T.text, nil)
		t:SetPoint(
			"TOPLEFT",
			panel,
			"TOPLEFT",
			(i - 1) * (STAT_W + STAT_GAP),
			0
		)
		ui.stats[i] = t
	end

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
	chart:SetSize(UI.CONTENT_W, CHART_H)
	chart:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, -76)
	local base = chart:CreateTexture(nil, "BACKGROUND")
	base:SetPoint("BOTTOMLEFT", 0, 0)
	base:SetSize(UI.CONTENT_W, 1)
	UI.Fill(base, T.border)
	for i = 1, CHART_DAYS do
		local bar = {}
		local x = (i - 1) * (BAR_W + BAR_GAP) + BAR_GAP / 2
		bar.total = chart:CreateTexture(nil, "ARTWORK")
		bar.total:SetPoint("BOTTOMLEFT", x, 1)
		bar.total:SetSize(BAR_W, 1)
		UI.Fill(bar.total, UI.Alpha(UI.TW.gray600, 0.9))
		bar.online = chart:CreateTexture(nil, "OVERLAY")
		bar.online:SetPoint("BOTTOMLEFT", x + 3, 1)
		bar.online:SetSize(BAR_W - 6, 1)
		UI.Fill(bar.online, T.accent)
		ui.bars[i] = bar
	end
	ui.chartNote =
		panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	ui.chartNote:SetPoint("TOPLEFT", chart, "BOTTOMLEFT", 0, -6)
	UI.SetColor(ui.chartNote, T.textMuted)

	local y = -178
	ui.cols.classes = buildColumn(panel, "Classes", 0, y, 9)
	ui.cols.roles = buildColumn(panel, "Roles (active)", 204, y, 3)
	ui.cols.levels = buildColumn(panel, "Levels", 408, y, 7)

	local attHead =
		panel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	attHead:SetPoint("TOPLEFT", panel, "TOPLEFT", 204, y - 84)
	attHead:SetText("Needs a look")
	UI.SetColor(attHead, T.textMuted)
	ui.attention =
		panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	ui.attention:SetPoint("TOPLEFT", panel, "TOPLEFT", 204, y - 102)
	ui.attention:SetWidth(196)
	ui.attention:SetJustifyH("LEFT")
	ui.attention:SetJustifyV("TOP")
	UI.SetColor(ui.attention, T.text)

	local awayHead =
		panel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	awayHead:SetPoint("TOPLEFT", panel, "TOPLEFT", 408, y - 138)
	awayHead:SetText("Away, next 14 days")
	UI.SetColor(awayHead, T.textMuted)
	ui.away = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	ui.away:SetPoint("TOPLEFT", panel, "TOPLEFT", 408, y - 156)
	ui.away:SetWidth(196)
	ui.away:SetJustifyH("LEFT")
	ui.away:SetJustifyV("TOP")
	UI.SetColor(ui.away, T.text)

	panel:SetScript("OnShow", OverviewView.Reload)
	panel:Hide()
	return panel
end

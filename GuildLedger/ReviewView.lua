-- Review tab: two lists of suggestions, with Dismiss to hide someone for a
-- month and a click to open their profile.
local _, GL = ...

local Review = GL.Review
local Roster = GL.Roster
local UI = GL.UI
local T = UI.TOKENS

local ReviewView = {}
GL.ReviewView = ReviewView

local VISIBLE, ROW_H = 9, 38
local COL_W, COL_GAP = 296, 16
local WHEEL_STEP = 2

local ui = { cols = {} }
local state = { offset = 0, model = { promote = {}, review = {} } }

local function classColor(classFile)
	local colors = RAID_CLASS_COLORS
	local c = colors and classFile and colors[classFile]
	if c then
		return c.r, c.g, c.b
	end
	return T.text[1], T.text[2], T.text[3]
end

function ReviewView.GetModel()
	return state.model
end

local function maxOffset()
	return math.max(
		0,
		math.max(#state.model.promote, #state.model.review) - VISIBLE
	)
end

local function paintColumn(col, rows, emptyText)
	for i, row in ipairs(col.rows) do
		local r = rows[state.offset + i]
		if r then
			row.rec = r
			row.name:SetText(r.name .. "  " .. (r.rank or ""))
			row.name:SetTextColor(classColor(r.classFile))
			row.reason:SetText(r.reason or "")
			row:Show()
		else
			row.rec = nil
			row:Hide()
		end
	end
	col.empty:SetText(#rows == 0 and emptyText or "")
end

local function paint()
	local m = state.model
	ui.cols.promote.head:SetText(
		string.format("Consider promoting (%d)", #m.promote)
	)
	ui.cols.review.head:SetText(
		string.format("Needs a conversation (%d)", #m.review)
	)
	paintColumn(
		ui.cols.promote,
		m.promote,
		"Nobody meets the promotion rules yet."
	)
	paintColumn(ui.cols.review, m.review, "Nobody needs a conversation.")
end

function ReviewView.Reload()
	local roster = Roster.Scan()
	state.model = Review.Candidates(roster, Review.Rules(), {
		raids = GL.Attendance.Raids(),
		alts = GL.db.alts,
		dismissed = GL.db.review.dismissed,
	})
	state.offset = math.min(state.offset, maxOffset())
	paint()
end

function ReviewView.Dismiss(rec)
	Review.Dismiss(rec.key)
end

local function buildRow(parent, index)
	local row = CreateFrame("Button", nil, parent)
	row:SetSize(COL_W, ROW_H)
	row:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -(index - 1) * ROW_H)
	if index % 2 == 0 then
		local stripe = row:CreateTexture(nil, "BACKGROUND")
		stripe:SetAllPoints()
		stripe:SetColorTexture(1, 1, 1, 0.04)
	end
	row.hover = row:CreateTexture(nil, "BORDER")
	row.hover:SetAllPoints()
	row.hover:SetColorTexture(1, 1, 1, 0.07)
	row.hover:Hide()
	row.name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	row.name:SetPoint("TOPLEFT", 8, -5)
	row.name:SetWidth(COL_W - 90)
	row.name:SetJustifyH("LEFT")
	row.name:SetWordWrap(false)
	row.reason = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	row.reason:SetPoint("TOPLEFT", 8, -21)
	row.reason:SetWidth(COL_W - 90)
	row.reason:SetJustifyH("LEFT")
	row.reason:SetWordWrap(false)
	UI.SetColor(row.reason, T.textMuted)
	row.button = UI.MakeButton(row, 66, function()
		if row.rec then
			ReviewView.Dismiss(row.rec)
		end
	end, 20)
	row.button:SetText("Dismiss")
	row.button:SetPoint("RIGHT", row, "RIGHT", -4, 0)
	row:SetScript("OnEnter", function(self)
		self.hover:Show()
	end)
	row:SetScript("OnLeave", function(self)
		self.hover:Hide()
	end)
	row:SetScript("OnClick", function(self)
		if self.rec then
			GL.ProfileView.Open(self.rec.key)
		end
	end)
	row:Hide()
	return row
end

local function buildColumn(panel, x)
	local col = { rows = {} }
	col.head = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	col.head:SetPoint("TOPLEFT", panel, "TOPLEFT", x, 0)
	local rule = panel:CreateTexture(nil, "ARTWORK")
	rule:SetPoint("TOPLEFT", panel, "TOPLEFT", x, -22)
	rule:SetSize(COL_W, 1)
	UI.Fill(rule, T.border)
	local holder = CreateFrame("Frame", nil, panel)
	holder:SetPoint("TOPLEFT", panel, "TOPLEFT", x, -26)
	holder:SetSize(COL_W, VISIBLE * ROW_H)
	for i = 1, VISIBLE do
		col.rows[i] = buildRow(holder, i)
	end
	col.empty = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	col.empty:SetPoint("TOPLEFT", holder, "TOPLEFT", 8, -8)
	col.empty:SetWidth(COL_W - 16)
	col.empty:SetJustifyH("LEFT")
	UI.SetColor(col.empty, T.textFaint)
	return col
end

function ReviewView.Build(parent)
	local panel = UI.ContentPanel(parent)
	ui.cols.promote = buildColumn(panel, 0)
	ui.cols.review = buildColumn(panel, COL_W + COL_GAP)

	ui.note = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	ui.note:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 0, 0)
	ui.note:SetText(
		"Suggestions only. Change the rules in Settings. Dismiss hides a "
			.. "name for "
			.. Review.SNOOZE_DAYS
			.. " days."
	)
	UI.SetColor(ui.note, T.textFaint)

	panel:EnableMouseWheel(true)
	panel:SetScript("OnMouseWheel", function(_, delta)
		state.offset = math.max(
			0,
			math.min(maxOffset(), state.offset - delta * WHEEL_STEP)
		)
		paint()
	end)
	panel:SetScript("OnShow", ReviewView.Reload)
	Review.Subscribe(function()
		if panel:IsShown() then
			ReviewView.Reload()
		end
	end)
	panel:Hide()
	return panel
end

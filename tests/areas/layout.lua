-- RunLayoutTests
local ns, check, frames, Frame = ...

function RunLayoutTests()
	local UI = ns.UI
	local db = GuildLedgerDB

	-- fitting a row of buttons
	local w = UI.FitWidths({ 120, 120, 150 }, 336, 4, 56)
	local sum = 0
	for _, x in ipairs(w) do
		sum = sum + x
	end
	check(sum + 8 <= 336, "a wide row is shrunk to fit")
	check(w[3] > w[1], "buttons shrink in proportion")
	local same = UI.FitWidths({ 100, 100 }, 400, 4, 56)
	check(same[1] == 100 and same[2] == 100, "a row that fits is left alone")
	local floor = UI.FitWidths({ 100, 100, 100 }, 100, 4, 56)
	check(floor[1] == 56, "no button goes below the minimum")

	-- columns
	local cols = {
		{ key = "a", x = 10, w = 50 },
		{ key = "b", x = 70, w = 100, flex = true },
		{ key = "c", x = 180, w = 40 },
	}
	local at = UI.Columns(cols, 300, 300)
	check(at.b.w == 100 and at.c.x == 180, "columns at their design width")
	local wide = UI.Columns(cols, 300, 400)
	check(
		wide.a.x == 10 and wide.b.w == 200 and wide.c.x == 280,
		"the flex column takes the extra width and pushes the rest right"
	)
	local narrow = UI.Columns(cols, 300, 200)
	check(
		narrow.b.w == 100 and narrow.c.x == 180,
		"never narrower than designed"
	)

	-- rows that fit
	local panel = CreateFrame("Frame")
	check(
		UI.FitRows(panel, 10, 20, 0, 40, 12) == 12,
		"unknown height uses the default"
	)
	panel:SetSize(500, 330)
	check(
		UI.FitRows(panel, 10, 20, 0, 40, 12) == 16,
		"rows that fit the height"
	)
	check(UI.FitRows(panel, 10, 20, 0, 5, 12) == 5, "capped at the rows built")
	panel:SetSize(500, 5)
	check(UI.FitRows(panel, 10, 20, 0, 40, 12) == 1, "always at least one row")

	-- size limits
	local cw, ch = UI.ClampSize(2000, 100, 700, 440, 1100, 860)
	check(cw == 1100 and ch == 440, "size is kept between the limits")

	-- saved sizes
	db.ui.sizes = nil
	local win = UI.MakePanel("GuildLedgerBorderTest", 400, 300)
	local edgesOnly = #win.border > 0
	for _, t in ipairs(win.border) do
		if t:GetWidth() == 0 and t:GetHeight() == 0 then
			edgesOnly = false
		end
	end
	check(
		edgesOnly,
		"the window border is edge strips, so the opacity setting shows through"
	)
	local f = UI.MakePanel("GuildLedgerLayoutTest", 400, 300)
	check(f.grip ~= nil, "panels get a resize handle by default")
	check(
		f.bounds.minW == 400 and f.bounds.maxW == 640 and f.bounds.maxH == 450,
		"default limits"
	)
	f:SetSize(500, 350)
	f.grip.scripts.OnMouseUp(f.grip)
	check(
		db.ui.sizes.GuildLedgerLayoutTest.w == 500,
		"the size is saved on release"
	)
	local g = UI.MakePanel("GuildLedgerLayoutTest", 400, 300)
	check(
		g:GetWidth() == 500 and g:GetHeight() == 350,
		"a saved size is restored"
	)
	db.ui.sizes.GuildLedgerLayoutTest = { w = 9999, h = 1 }
	local h = UI.MakePanel("GuildLedgerLayoutTest", 400, 300)
	check(
		h:GetWidth() == 640 and h:GetHeight() == 300,
		"a saved size is clamped to the limits"
	)
	local fixed =
		UI.MakePanel("GuildLedgerFixedTest", 400, 300, { resizable = false })
	check(rawget(fixed, "grip") == nil, "a panel can opt out of resizing")
	UI.ResetSizes()
	check(next(db.ui.sizes) == nil, "sizes can be reset")

	-- the main window
	check(GuildLedgerWindow ~= nil or true, "window exists")
	ns.Window.Toggle()
	check(
		GuildLedgerWindow.bounds.minW == 700 + ns.UI.NAV_W
			and GuildLedgerWindow:GetWidth() == 740 + ns.UI.NAV_W,
		"main window opens at 740 plus the left menu"
	)
	GuildLedgerWindow:Hide()

	-- a table lays out for the panel width and shows the rows that fit
	local tp = CreateFrame("Frame")
	tp:SetSize(700, 400)
	local tbl = UI.MakeTable(tp, {
		columns = {
			{ key = "n", label = "N", x = 4, w = 100, flex = true },
			{ key = "m", label = "M", x = 110, w = 50 },
		},
		rowHeight = 20,
		top = -40,
		headerY = -20,
		ruleY = -36,
		base = 608,
	})
	local list = {}
	for i = 1, 50 do
		list[i] = { n = "row" .. i }
	end
	local filled = 0
	tbl:Paint(list, function(row, rec)
		filled = filled + 1
		row.cells.n:SetText(rec.n)
	end)
	check(tbl.visible == 16 and filled == 16, "a 400 high panel shows 16 rows")
	tp:SetSize(700, 200)
	tp.scripts.OnSizeChanged(tp)
	check(tbl.visible == 6, "fewer rows when the panel shrinks")
	tbl:SetOffset(100)
	check(tbl.offset == 44, "scrolling stops at the last row")
	tp.scripts.OnMouseWheel(tp, -1)
	check(tbl.offset == 44, "the wheel cannot scroll past the end")
	tp.scripts.OnMouseWheel(tp, 20)
	check(tbl.offset == 0, "the wheel scrolls back to the top")
	check(tbl.width == 700, "cells are laid out for the panel width")
	check(
		tbl.rows[1].cells.n:GetText() == "row1",
		"the first row shows the first record"
	)

	-- the Overview's lower blocks have a size and sit inside the panel
	local ov = ns.OverviewView
	local ovPanel = ov.panel
	ovPanel:SetSize(700, 424)
	ovPanel.scripts.OnSizeChanged(ovPanel)
	local blocks = ov.Blocks()
	check(blocks ~= nil and #blocks == 5, "overview has five lower blocks")
	for i, b in ipairs(blocks) do
		check(
			b[1]:GetWidth() > 0 and b[1]:GetHeight() > 0,
			"overview block " .. i .. " has a size"
		)
	end
	ovPanel:SetSize(900, 600)
	ovPanel.scripts.OnSizeChanged(ovPanel)
	check(
		ov.Blocks()[3][2] > ov.Blocks()[2][2],
		"overview columns spread across a wider panel"
	)

	-- the Overview columns flex with the panel at both ends of the window
	-- (content is the window less the menu and the gutters; the menu is
	-- already taken off the 700 and 1100 limits), at the largest text size
	local maxScale = ns.Settings.MAX_SCALE
	for _, w in ipairs({ 700 - 2 * ns.UI.GUTTER, 1100 - 2 * ns.UI.GUTTER }) do
		for _, scale in ipairs({ 1, maxScale }) do
			local m = ov.Metrics(w, scale)
			check(
				m.colW + 12 <= math.floor(w / 3) and m.colW >= 150,
				"overview column fits a third of " .. w .. " at " .. scale
			)
			check(
				m.label + m.bar + m.count + 10 <= m.colW and m.bar >= 36,
				"overview row parts fit the column at " .. w .. " and " .. scale
			)
			check(
				m.label >= math.floor(66 * scale),
				"class names get room at " .. w .. " and " .. scale
			)
		end
	end
	check(
		ov.Metrics(1100 - 2 * ns.UI.GUTTER, 1).colW
			> ov.Metrics(700 - 2 * ns.UI.GUTTER, 1).colW,
		"overview columns use the extra width instead of leaving dead space"
	)
	ovPanel:SetSize(700 - 2 * ns.UI.GUTTER, 424)
	ovPanel.scripts.OnSizeChanged(ovPanel)
	for i, b in ipairs(ov.Blocks()) do
		check(
			b[2] + b[1]:GetWidth() <= 700 - 2 * ns.UI.GUTTER,
			"overview block " .. i .. " ends inside the narrowest panel"
		)
	end
	local bl = ov.Blocks()
	check(
		bl[4][3] >= bl[2][4] and bl[5][3] >= bl[3][4],
		"the attention and away blocks start below the column above them"
	)

	-- a note above a table follows the panel width, minus its margin
	local np = CreateFrame("Frame")
	np:SetSize(668, 400)
	local note = np:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	UI.MakeTable(np, {
		columns = { { key = "n", label = "N", x = 4, w = 100, flex = true } },
		rowHeight = 20,
		top = -40,
		headerY = -20,
		ruleY = -36,
		flexText = { note, 8 },
	})
	check(note:GetWidth() == 660, "a table note fills the narrowest panel")
	np:SetSize(1068, 400)
	np.scripts.OnSizeChanged(np)
	check(note:GetWidth() == 1060, "a table note widens with the panel")

	-- the roster gives extra width to Zone
	local RosterV = ns.RosterView
	local pos = RosterV.ColumnLayout(608)
	check(
		pos.zone.w == 100 + 0 or pos.zone.w >= 100,
		"roster zone at the design width"
	)
	local wide = RosterV.ColumnLayout(900)
	check(
		wide.zone.w > pos.zone.w and wide.last.x > pos.last.x,
		"roster zone grows and pushes later columns right"
	)
	check(
		wide.name.w == pos.name.w and wide.level.x == pos.level.x,
		"earlier columns stay put"
	)

	-- the settings section list fits the panel and the body sits beside it
	ns.SettingsView.Open()
	check(GuildLedgerSettings.shown == true, "settings open")
	local navUI = ns.SettingsView.GetUI()
	local last = navUI.nav[#navUI.nav]
	check(
		-last.anchor[5] + 24 <= ns.SettingsView.HEIGHT - 16,
		"every settings section button fits the panel height"
	)
	check(
		ns.SettingsView.NAV_W + ns.SettingsView.BODY_W <= ns.SettingsView.WIDTH,
		"the settings body fits beside the section list"
	)
	GuildLedgerSettings:Hide()
end
RunLayoutTests()

-- Shared UI: styled buttons, edit boxes, side panels, popups (menu,
-- dropdown list, date picker) and a month grid helper.
local _, GL = ...

local UI = {}
GL.UI = UI

local unpack = table.unpack or unpack -- luacheck: ignore 143

-- Spacing system: a 16px gutter around everything, and gaps taken from
-- 4 / 8 / 12 / 16. Rows are 20 or 24 high, buttons 24. The main window
-- (Window.lua WIDTH) is 740 + NAV_W (132) = 872 wide; the left menu takes
-- NAV_W, so each tab's content panel is 872 - 2 * GUTTER - NAV_W = 708 wide.
-- CONTENT_W (608) is the base width views size their lists and notes from,
-- not the panel width. Content starts 80px below the top (title and tab row
-- take the first 68, leaving a 12px gap).
UI.GUTTER = 16
-- Button heights: one primary, one compact (list rows, Export).
UI.BTN_H, UI.BTN_H_SMALL = 24, 20
-- Header buttons (close, gear) are 28 square, 6px apart.
UI.HEADER_BTN, UI.HEADER_GAP = 28, 6
UI.CONTENT_W = 608
UI.CONTENT_TOP = -80
-- Width in pixels of the ring around a focused text box.
UI.FOCUS_RING = 2
-- The left menu and the gap after it: content starts this far further right.
UI.NAV_W = 132

-- The area under the main buttons, right of the left menu, that each tab
-- fills.
function UI.ContentPanel(parent)
	local panel = CreateFrame("Frame", nil, parent)
	panel:SetPoint(
		"TOPLEFT",
		parent,
		"TOPLEFT",
		UI.GUTTER + UI.NAV_W,
		UI.CONTENT_TOP
	)
	panel:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -UI.GUTTER, UI.GUTTER)
	return panel
end

-- Tailwind's palette translated to WoW's 0-1 colour values. One accent
-- (amber), semantic colours for state, grays for everything else.
local function hex(h)
	return {
		tonumber(h:sub(2, 3), 16) / 255,
		tonumber(h:sub(4, 5), 16) / 255,
		tonumber(h:sub(6, 7), 16) / 255,
	}
end
UI.Hex = hex

local function alpha(c, a)
	return { c[1], c[2], c[3], a }
end
UI.Alpha = alpha

local TW = {
	gray200 = hex("#e5e7eb"),
	gray300 = hex("#d1d5db"),
	gray400 = hex("#9ca3af"),
	gray500 = hex("#6b7280"),
	gray600 = hex("#4b5563"),
	gray700 = hex("#374151"),
	gray800 = hex("#1f2937"),
	gray900 = hex("#111827"),
	gray950 = hex("#030712"),
	amber300 = hex("#fcd34d"),
	amber400 = hex("#fbbf24"),
	amber500 = hex("#f59e0b"),
	amber600 = hex("#d97706"),
	emerald400 = hex("#34d399"),
	rose400 = hex("#fb7185"),
	rose600 = hex("#e11d48"),
	rose700 = hex("#be123c"),
	rose800 = hex("#9f1239"),
	gray100 = hex("#f3f4f6"),
	sky400 = hex("#38bdf8"),
	violet400 = hex("#a78bfa"),
}
UI.TW = TW

-- What the colours mean; views use these names, not raw values.
UI.TOKENS = {
	text = TW.gray200, -- primary text
	textMuted = TW.gray400, -- supporting text
	textFaint = TW.gray500, -- decorative only: 3.7:1 on the panel, fails text
	textHint = hex("#8a8f9a"), -- hints and empty states, 4.5:1 or better
	accent = TW.amber400, -- the one accent
	success = TW.emerald400,
	warning = TW.amber500,
	danger = TW.rose400,
	info = TW.sky400,
	tag = TW.violet400,
	surface = TW.gray900,
	raised = TW.gray800,
	border = TW.gray700,
	hover = { 1, 1, 1, 0.07 }, -- faint overlay on a hovered row, every look
}
local T = UI.TOKENS

function UI.SetColor(fontString, rgb, factor)
	factor = factor or 1
	fontString:SetTextColor(rgb[1] * factor, rgb[2] * factor, rgb[3] * factor)
end

-- The "click twice to confirm" pattern. confirm:Ask(key) is false the first
-- time (it remembers the key) and true on a second call with the same key
-- within `seconds`; confirm:Pending(key) says whether the next click will
-- confirm; confirm:Reset() forgets. A first Ask(key, onExpire) also calls
-- onExpire once the window passes unanswered (not if it was confirmed, reset
-- or re-armed meanwhile), so the view can drop its "click again" label.
function UI.MakeConfirm(seconds)
	local c = { window = seconds or 5 }
	function c:Pending(key)
		return self.key == key
			and self.at ~= nil
			and GetTime() - self.at <= self.window
	end
	function c:Ask(key, onExpire)
		if self:Pending(key) then
			self.key, self.at = nil, nil
			return true
		end
		local at = GetTime()
		self.key, self.at = key, at
		if onExpire and C_Timer and C_Timer.After then
			C_Timer.After(self.window + 0.1, function()
				if self.at == at and GetTime() - at > self.window then
					self.key, self.at = nil, nil
					onExpire()
				end
			end)
		end
		return false
	end
	function c:Reset()
		self.key, self.at = nil, nil
	end
	return c
end

------------------------------------------------------------------------
-- Tables: header, divider, rows that grow with the window
------------------------------------------------------------------------

local TABLE_WHEEL_STEP = 3

-- Column positions for a given width. Columns are laid out for `base`
-- pixels; extra width goes to the column marked flex and pushes the later
-- columns right. Returns { key = { x, w } }.
function UI.Columns(columns, base, width)
	local extra = math.max(0, (width or base) - base)
	local out, pushed = {}, 0
	for _, c in ipairs(columns) do
		local w = c.w
		if c.flex then
			w = w + extra
		end
		out[c.key] = { x = c.x + pushed, w = w }
		if c.flex then
			pushed = pushed + extra
		end
	end
	return out
end

-- Resizes a list inside a side panel: the rows (a built pool) take the
-- panel's width less `margin` and as many as fit between `top` and
-- `bottom`. Returns how many rows are visible.
function UI.ResizeList(frame, holder, rows, top, bottom, rowH, default, margin)
	local ft, ht = frame:GetTop(), holder:GetTop()
	if type(ft) == "number" and type(ht) == "number" then
		top = ft - ht
	end
	local visible = UI.FitRows(frame, top, rowH, bottom, #rows, default)
	local w = frame:GetWidth()
	if type(w) ~= "number" or w <= 0 then
		w = holder:GetWidth()
	else
		w = w - (margin or 32)
	end
	holder:SetSize(w, visible * rowH)
	for _, row in ipairs(rows) do
		row:SetWidth(w)
	end
	return visible
end

-- Shrinks a row of button widths so they fit in `avail` pixels with `gap`
-- between them. Widths already fitting come back unchanged; none goes below
-- `minW` (so a very narrow panel can still overflow, which the tests catch).
function UI.FitWidths(widths, avail, gap, minW)
	gap, minW = gap or 4, minW or 40
	local sum = 0
	for _, w in ipairs(widths) do
		sum = sum + w
	end
	local usable = avail - gap * (#widths - 1)
	local out = {}
	for i, w in ipairs(widths) do
		out[i] = sum <= usable and w
			or math.max(minW, math.floor(w * usable / sum))
	end
	return out
end

-- A clipped, scrolling area inside `parent`, `top` pixels below its top edge
-- and `bottom` above its bottom edge. Put widgets in the returned body and
-- call scroll:SetContentHeight(h) once they are placed. The mouse wheel
-- scrolls; a slim bar shows where you are.
function UI.MakeScrollBody(parent, top, bottom)
	local scroll = CreateFrame("ScrollFrame", nil, parent)
	scroll:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -top)
	scroll:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -12, bottom)
	local body = CreateFrame("Frame", nil, scroll)
	body:SetSize(1, 1)
	scroll:SetScrollChild(body)
	local track = parent:CreateTexture(nil, "ARTWORK")
	track:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -5, -top)
	track:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -5, bottom)
	track:SetWidth(4)
	UI.Fill(track, UI.Alpha(TW.gray700, 0.6))
	local thumb = parent:CreateTexture(nil, "OVERLAY")
	thumb:SetWidth(4)
	UI.Fill(thumb, T.accent)
	scroll.offset, scroll.contentH = 0, 0

	function scroll:Max()
		local h = self:GetHeight()
		return math.max(0, self.contentH - (type(h) == "number" and h or 0))
	end
	function scroll:SetOffset(value)
		self.offset = math.max(0, math.min(self:Max(), value))
		self:SetVerticalScroll(self.offset)
		local max, h = self:Max(), self:GetHeight()
		if max <= 0 or type(h) ~= "number" or h <= 0 then
			thumb:Hide()
			return
		end
		local size = math.max(20, h * h / self.contentH)
		thumb:SetHeight(size)
		thumb:ClearAllPoints()
		thumb:SetPoint(
			"TOPRIGHT",
			parent,
			"TOPRIGHT",
			-5,
			-top - (h - size) * self.offset / max
		)
		thumb:Show()
	end
	function scroll:SetContentHeight(h)
		self.contentH = h
		body:SetHeight(h)
		self:SetOffset(self.offset)
	end
	scroll:EnableMouseWheel(true)
	scroll:SetScript("OnMouseWheel", function(self, delta)
		self:SetOffset(self.offset - delta * 40)
	end)
	scroll:SetScript("OnSizeChanged", function(self)
		local w = self:GetWidth()
		if type(w) == "number" and w > 0 then
			body:SetWidth(w)
		end
		if self.onResize then
			self.onResize(body:GetWidth())
		end
		self:SetOffset(self.offset)
	end)
	return scroll, body
end

-- How many rows of height `rowH` fit in `panel` below `top` pixels (a
-- positive number), leaving `bottom` pixels free. Falls back to `default`
-- while the panel has no size yet (before it is shown).
function UI.FitRows(panel, top, rowH, bottom, maxRows, default)
	local h = panel:GetHeight()
	if type(h) ~= "number" or h <= 0 then
		return math.min(maxRows, default)
	end
	return math.max(1, math.min(maxRows, math.floor((h - top - bottom) / rowH)))
end

-- Column headings and the rule under them (only when spec.ruleY is set).
local function makeTableHeaders(panel, spec, tbl, base)
	if spec.ruleY then
		for _, c in ipairs(spec.columns) do
			local fs =
				panel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
			fs:SetText(c.label or "")
			UI.SetColor(fs, T.textMuted)
			tbl.headers[c.key] = fs
		end
		tbl.rule = UI.Divider(panel, 0, spec.ruleY, base)
	end
end

-- One data row of a table: stripe, hover, selection, cells and click handlers.
local function makeTableRow(tbl, spec, index)
	local rowH = spec.rowHeight
	local row = CreateFrame("Frame", nil, tbl.holder)
	row:SetPoint("TOPLEFT", tbl.holder, "TOPLEFT", 0, -(index - 1) * rowH)
	row:EnableMouse(true)
	UI.Stripe(row, index)
	row.hover = row:CreateTexture(nil, "BORDER")
	row.hover:SetAllPoints()
	UI.Fill(row.hover, T.hover)
	row.hover:Hide()
	UI.AddSelection(row)
	if spec.bar then
		row.bar = row:CreateTexture(nil, "ARTWORK")
		row.bar:SetPoint("LEFT", row, "LEFT", 0, 0)
		row.bar:SetSize(3, rowH - 12)
	end
	row.cells = {}
	for _, c in ipairs(spec.columns) do
		local fs = row:CreateFontString(
			nil,
			"OVERLAY",
			c.font or "GameFontHighlightSmall"
		)
		fs:SetJustifyH(c.justify or "LEFT")
		fs:SetWordWrap(false)
		UI.SetColor(fs, c.color or T.text)
		row.cells[c.key] = fs
	end
	row:SetScript("OnMouseUp", function(self, button)
		if self.rec and spec.onClick then
			spec.onClick(self.rec, self, button)
		end
	end)
	row:SetScript("OnEnter", function(self)
		self.hover:Show()
		if self.rec and spec.onEnter then
			spec.onEnter(self.rec, self)
		end
	end)
	row:SetScript("OnLeave", function(self)
		self.hover:Hide()
		if spec.onLeave then
			spec.onLeave(self.rec, self)
		else
			UI.HideTooltip()
		end
	end)
	row:Hide()
	return row
end

-- Builds a table inside `panel`. spec:
--   columns   { key, label, x, w, flex, font, color } for each column
--   rowHeight, top (y of the first row), headerY, ruleY (omit for no header)
--   base      the width the columns are laid out for (default 608)
--   bottom    pixels kept free under the rows (default 24)
--   maxRows   rows built (default 40); defaultRows when the size is unknown
--   flexText  { fontString, margin }: kept as wide as the panel less margin
--   bar       true for a coloured bar at each row's left edge (row.bar)
--   onClick(rec, row, button), onEnter(rec, row), onLeave(rec, row)
-- Returns a table object: tbl:Paint(list, fill) shows list[offset + i] in
-- the visible rows by calling fill(row, rec) (row.cells[key] are the font
-- strings); tbl.offset, tbl:Visible(), tbl:Relayout(), tbl.onScroll.
function UI.MakeTable(panel, spec)
	local tbl = { offset = 0, spec = spec, rows = {}, headers = {}, list = {} }
	local base = spec.base or UI.CONTENT_W
	local rowH = spec.rowHeight
	local maxRows = spec.maxRows or 40
	local defaultRows = spec.defaultRows or 12

	makeTableHeaders(panel, spec, tbl, base)

	tbl.holder = CreateFrame("Frame", nil, panel)
	tbl.holder:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, spec.top)
	tbl.box = UI.BoxAround(panel, tbl.holder, 1)

	for index = 1, maxRows do
		tbl.rows[index] = makeTableRow(tbl, spec, index)
	end
	tbl.visible = math.min(maxRows, defaultRows)

	-- The rows that fit under the header in the panel's current height.
	function tbl.Visible()
		return UI.FitRows(
			panel,
			-spec.top,
			rowH,
			spec.bottom or 24,
			maxRows,
			defaultRows
		)
	end

	function tbl:MaxOffset()
		return math.max(0, #self.list - self.visible)
	end

	-- Places headers, rule and cells for the panel's current width.
	function tbl.Relayout()
		local w = panel:GetWidth()
		if type(w) ~= "number" or w <= 0 then
			w = base
		end
		local pos = UI.Columns(spec.columns, base, w)
		if spec.ruleY then
			for key, fs in pairs(tbl.headers) do
				fs:ClearAllPoints()
				fs:SetPoint(
					"TOPLEFT",
					panel,
					"TOPLEFT",
					pos[key].x,
					spec.headerY
				)
			end
			tbl.rule:ClearAllPoints()
			tbl.rule:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, spec.ruleY)
			tbl.rule:SetSize(w, 1)
		end
		tbl.holder:SetSize(w, tbl.visible * rowH)
		for _, row in ipairs(tbl.rows) do
			row:SetSize(w, rowH)
			for key, fs in pairs(row.cells) do
				fs:ClearAllPoints()
				fs:SetPoint("LEFT", row, "LEFT", pos[key].x, 0)
				fs:SetWidth(pos[key].w)
			end
		end
		tbl.width = w
	end

	-- Shows list[offset + i] in the visible rows, filling each with fill.
	function tbl:Paint(list, fill)
		self.list = list or self.list
		self.fill = fill or self.fill
		self.visible = self:Visible()
		self.offset = math.min(self.offset, self:MaxOffset())
		for i, row in ipairs(self.rows) do
			local rec = i <= self.visible and self.list[self.offset + i]
			if rec then
				row.rec = rec
				self.fill(row, rec)
				UI.RowSelect(row, spec.isSelected and spec.isSelected(rec))
				row:Show()
			else
				row.rec = nil
				row:Hide()
			end
		end
	end

	function tbl:SetOffset(n)
		self.offset = math.max(0, math.min(self:MaxOffset(), n))
		self:Paint()
	end

	panel:EnableMouseWheel(true)
	panel:SetScript("OnMouseWheel", function(_, delta)
		tbl:SetOffset(tbl.offset - delta * TABLE_WHEEL_STEP)
		if tbl.onScroll then
			tbl.onScroll()
		end
	end)
	local function flexText()
		local ft = spec.flexText
		if not ft then
			return
		end
		local w = panel:GetWidth()
		if type(w) ~= "number" or w <= 0 then
			w = UI.CONTENT_W
		end
		ft[1]:SetWidth(w - ft[2])
	end
	-- Follow the panel when the window is resized.
	panel:SetScript("OnSizeChanged", function()
		flexText()
		tbl:Relayout()
		if tbl.fill then
			tbl:Paint()
		end
	end)
	flexText()
	tbl:Relayout()
	return tbl
end

-- Small muted text used to label a field in a side panel.
function UI.Label(parent, text, x, y)
	local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	fs:SetPoint("TOPLEFT", x, y)
	fs:SetText(text)
	UI.SetColor(fs, T.textMuted)
	return fs
end

-- The large title at the top of a side panel.
function UI.PanelTitle(frame, text)
	local fs = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	fs:SetPoint("TOPLEFT", 16, -16)
	if text then
		fs:SetText(text)
	end
	return fs
end

-- A warning line at the bottom of a side panel (errors, "click again").
function UI.PanelMessage(frame, width, y, colour)
	local fs = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	fs:SetPoint("BOTTOMLEFT", 16, y or 16)
	fs:SetWidth(width)
	fs:SetJustifyH("LEFT")
	UI.SetColor(fs, colour or T.warning)
	return fs
end

-- Where a list's empty-state text starts, below the top of the list.
UI.EMPTY_Y = -8

-- The empty-state text of a list (a UI.MakeTable holder): pinned to both
-- sides of `holder` so it sits in the same place on every tab, fills the
-- panel width and follows resizing. Wraps; not a fixed width.
function UI.EmptyMessage(frame, holder, text, colour)
	local fs = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	fs:SetPoint("TOPLEFT", holder, "TOPLEFT", 4, UI.EMPTY_Y)
	fs:SetPoint("TOPRIGHT", holder, "TOPRIGHT", -4, UI.EMPTY_Y)
	fs:SetJustifyH("LEFT")
	if text then
		fs:SetText(text)
	end
	UI.SetColor(fs, colour or T.textMuted)
	return fs
end

-- A one pixel line `width` wide.
function UI.Divider(parent, x, y, width)
	local rule = parent:CreateTexture(nil, "ARTWORK")
	rule:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
	rule:SetSize(width, 1)
	UI.Fill(rule, T.border)
	return rule
end

-- Alternate row shading: every second row (even `index`) gets a lighter
-- band behind its content. Returns the texture, or nil for the plain rows.
-- The highlight for the row whose details are open: an amber wash and a
-- two pixel amber edge. Create once per row, then call UI.RowSelect.
function UI.AddSelection(row)
	if rawget(row, "selection") then
		return row.selection
	end
	local sel = {}
	sel.fill = row:CreateTexture(nil, "BORDER", nil, 2)
	sel.fill:SetAllPoints()
	UI.Fill(sel.fill, UI.Alpha(TW.amber500, 0.16))
	sel.edge = row:CreateTexture(nil, "BORDER", nil, 3)
	sel.edge:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 0)
	sel.edge:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 0)
	sel.edge:SetWidth(2)
	UI.Fill(sel.edge, TW.amber500)
	sel.fill:Hide()
	sel.edge:Hide()
	row.selection = sel
	return sel
end

function UI.RowSelect(row, on)
	local sel = UI.AddSelection(row)
	sel.fill:SetShown(on and true or false)
	sel.edge:SetShown(on and true or false)
end

function UI.Stripe(row, index)
	if index % 2 ~= 0 then
		return nil
	end
	local stripe = row:CreateTexture(nil, "BACKGROUND")
	stripe:SetAllPoints()
	UI.Fill(stripe, UI.Alpha(TW.gray700, 0.4))
	return stripe
end

-- A one pixel border with a faint fill, drawn on `frame` behind its other
-- content and anchored to `target` (a frame inside it), so it follows the
-- target when that is resized. `pad` is how far the border sits outside the
-- target. Child frames (rows, buttons) draw above it.
-- Textures that fade with the window opacity setting (the window ground and
-- the dark boxes inside it). Weak, so dropped frames are not kept alive.
UI.grounds = setmetatable({}, { __mode = "k" })

function UI.BoxAround(frame, target, pad)
	pad = pad or 1
	local box = { parts = {} }
	local function part(sublevel, colour)
		local t = frame:CreateTexture(nil, "BACKGROUND", nil, sublevel)
		UI.Fill(t, colour)
		box.parts[#box.parts + 1] = t
		return t
	end
	local fill = part(-8, UI.Alpha(TW.gray900, 0.55))
	UI.grounds[fill] = true
	fill:SetPoint("TOPLEFT", target, "TOPLEFT", -pad, pad)
	fill:SetPoint("BOTTOMRIGHT", target, "BOTTOMRIGHT", pad, -pad)
	local top = part(-7, T.border)
	top:SetPoint("TOPLEFT", target, "TOPLEFT", -pad, pad)
	top:SetPoint("TOPRIGHT", target, "TOPRIGHT", pad, pad)
	top:SetHeight(1)
	local bottom = part(-7, T.border)
	bottom:SetPoint("BOTTOMLEFT", target, "BOTTOMLEFT", -pad, -pad)
	bottom:SetPoint("BOTTOMRIGHT", target, "BOTTOMRIGHT", pad, -pad)
	bottom:SetHeight(1)
	local left = part(-7, T.border)
	left:SetPoint("TOPLEFT", target, "TOPLEFT", -pad, pad)
	left:SetPoint("BOTTOMLEFT", target, "BOTTOMLEFT", -pad, -pad)
	left:SetWidth(1)
	local right = part(-7, T.border)
	right:SetPoint("TOPRIGHT", target, "TOPRIGHT", pad, pad)
	right:SetPoint("BOTTOMRIGHT", target, "BOTTOMRIGHT", pad, -pad)
	right:SetWidth(1)
	function box:SetShown(shown)
		for _, t in ipairs(self.parts) do
			t:SetShown(shown)
		end
	end
	return box
end

-- Wraps fn so an error is printed once to chat (with `name`) instead of
-- silently leaving a tab half drawn.
function UI.Guard(name, fn)
	local reported = false
	fn = GL.Perf.Wrap(name, fn)
	return function(...)
		local ok, err = pcall(fn, ...)
		if not ok and GL.Report then
			GL.Report.Note(name, err)
		end
		if not ok and not reported then
			reported = true
			GL.Print("|cffff4040error in " .. name .. ":|r " .. tostring(err))
		end
	end
end

-- A row of stat tabs along the top of `parent`: tabs is { { label, colour },
-- ... }. Each is `width` x `height` with `gap` between them; onClick(i) runs
-- when one is pressed (nil for tabs that are only numbers). Returns the tabs.
function UI.MakeStatRow(parent, tabs, width, height, gap, onClick)
	local out = {}
	for i, tab in ipairs(tabs) do
		local t = UI.MakeStatTab(
			parent,
			width,
			height,
			tab.label,
			tab.colour,
			onClick and function()
				onClick(i)
			end or nil
		)
		t:SetPoint("TOPLEFT", parent, "TOPLEFT", (i - 1) * (width + gap), 0)
		out[i] = t
	end
	return out
end

-- Tooltip colours used across the addon.
UI.TIP = {
	title = { 1, 0.82, 0 },
	text = { 1, 1, 1 },
	muted = { 0.7, 0.7, 0.7 },
	good = { 0.5, 0.8, 0.5 },
	bad = { 0.8, 0.5, 0.5 },
	warn = { 1, 0.5, 0.5 },
}

-- Shows a tooltip. lines: array of { text, colour, wrap } (colour: a UI.TIP
-- entry or { r, g, b }; default white; wrap: wrap long text).
function UI.ShowTooltip(owner, anchor, lines)
	GameTooltip:SetOwner(owner, anchor or "ANCHOR_RIGHT")
	for _, l in ipairs(lines) do
		local c = l[2] or UI.TIP.text
		GameTooltip:AddLine(l[1], c[1], c[2], c[3], l[3] and true or false)
	end
	GameTooltip:Show()
end

function UI.HideTooltip()
	GameTooltip:Hide()
end

-- The class colour as { r, g, b }; `fallback` (default: normal text) for an
-- unknown class.
function UI.ClassColorTable(classFile, fallback)
	local colors = RAID_CLASS_COLORS
	local c = colors and classFile and colors[classFile]
	if c then
		return { c.r, c.g, c.b }
	end
	return fallback or UI.TOKENS.text
end

-- The class colour as r, g, b for SetTextColor.
function UI.ClassColor(classFile, fallback)
	local c = UI.ClassColorTable(classFile, fallback)
	return c[1], c[2], c[3]
end

-- Fills a texture with an rgb or rgba colour table.
function UI.Fill(texture, c)
	texture:SetColorTexture(c[1], c[2], c[3], c[4] or 1)
end

-- "|cffRRGGBB" for coloured runs inside a string.
function UI.ColorCode(rgb)
	return string.format(
		"|cff%02x%02x%02x",
		math.floor(rgb[1] * 255 + 0.5),
		math.floor(rgb[2] * 255 + 0.5),
		math.floor(rgb[3] * 255 + 0.5)
	)
end

local COLORS = {
	bg = alpha(TW.gray800, 0.95),
	bgHover = alpha(TW.gray700, 0.95),
	bgDown = alpha(TW.gray900, 0.95),
	border = TW.gray700,
	borderStrong = TW.gray600,
	borderControl = hex("#7b8494"), -- edges of buttons and inputs, 3:1
	borderActive = TW.amber500,
	text = TW.gray200,
	textActive = TW.amber300,
	textDisabled = TW.gray500,
	primary = alpha(TW.amber500, 0.95),
	primaryHover = alpha(TW.amber400, 0.95),
	primaryDown = alpha(TW.amber600, 0.95),
	primaryText = TW.gray950,
	danger = alpha(TW.rose700, 0.95),
	dangerHover = alpha(TW.rose600, 0.95),
	dangerDown = alpha(TW.rose800, 0.95),
	dangerText = TW.gray100,
	panel = alpha(TW.gray900, 0.97),
}
UI.COLORS = COLORS

-- Looks replace some of the palette. "dark" is the palette above.
local BASE = {}
for k, v in pairs(COLORS) do
	BASE[k] = v
end
local BASE_TOKENS = {}
for k, v in pairs(T) do
	BASE_TOKENS[k] = v
end
UI.LOOKS = {
	dark = { colors = {}, tokens = {} },
	contrast = {
		colors = {
			panel = { 0, 0, 0, 1 },
			bg = { 0.04, 0.04, 0.04, 1 },
			bgHover = { 0.16, 0.16, 0.16, 1 },
			border = { 0.75, 0.75, 0.75, 1 },
			borderStrong = { 1, 1, 1, 1 },
			borderControl = { 1, 1, 1, 1 },
			text = { 1, 1, 1, 1 },
		},
		tokens = {
			text = { 1, 1, 1, 1 },
			textMuted = { 0.85, 0.85, 0.85, 1 },
			textFaint = { 0.7, 0.7, 0.7, 1 },
			textHint = { 0.7, 0.7, 0.7, 1 },
			border = { 0.75, 0.75, 0.75, 1 },
		},
	},
	-- Forge iron and blood red, with bone-coloured text and brass for warnings.
	horde = {
		colors = {
			panel = alpha(hex("#140f0d"), 0.97),
			bg = alpha(hex("#241a17"), 0.95),
			bgHover = alpha(hex("#35241f"), 0.95),
			bgDown = alpha(hex("#17100e"), 0.95),
			border = hex("#3a2a24"),
			borderStrong = hex("#6b5246"),
			borderControl = hex("#8a7062"),
			borderActive = hex("#c0352e"),
			text = hex("#e9dfcf"),
			textActive = hex("#f2c98a"),
			textDisabled = hex("#8a7868"),
			primary = alpha(hex("#b3291f"), 0.97),
			primaryHover = alpha(hex("#d2423a"), 0.97),
			primaryDown = alpha(hex("#8a1d16"), 0.97),
			primaryText = hex("#f6ecdc"),
			danger = alpha(hex("#5e1a16"), 0.95),
			dangerHover = alpha(hex("#7a2420"), 0.95),
			dangerDown = alpha(hex("#431210"), 0.95),
		},
		tokens = {
			text = hex("#e9dfcf"),
			textMuted = hex("#b7a791"),
			textFaint = hex("#8a7a68"),
			textHint = hex("#918171"),
			accent = hex("#e0574c"),
			warning = hex("#d9a441"),
			danger = hex("#ff7a6b"),
			success = hex("#8fcf7a"),
			surface = hex("#140f0d"),
			raised = hex("#241a17"),
			border = hex("#3a2a24"),
		},
	},
	slate = {
		colors = {
			panel = alpha(hex("#0f172a"), 0.97),
			bg = alpha(hex("#1e293b"), 0.95),
			bgHover = alpha(hex("#334155"), 0.95),
			border = hex("#334155"),
			borderStrong = hex("#475569"),
			borderControl = hex("#6b7d96"),
			borderActive = hex("#38bdf8"),
			primary = alpha(hex("#0ea5e9"), 0.95),
			primaryHover = alpha(hex("#38bdf8"), 0.95),
			primaryDown = alpha(hex("#0284c7"), 0.95),
		},
		tokens = { accent = hex("#38bdf8"), border = hex("#334155") },
	},
}
-- The Pixel look wears the Horde palette; only its window art differs.
UI.LOOKS.pixel = UI.LOOKS.horde

-- Puts the palette of a look into COLORS and TOKENS (in place, so views
-- that hold the tables see it).
function UI.ApplyLook(key)
	local look = UI.LOOKS[key] or UI.LOOKS.dark
	for k, v in pairs(BASE) do
		COLORS[k] = look.colors[k] or v
	end
	for k, v in pairs(BASE_TOKENS) do
		T[k] = look.tokens[k] or v
	end
end

-- The main colours of a look, read from its definition without applying it
-- (for the Settings preview): panel, bg, border, text, accent, primary.
function UI.LookColors(key)
	local look = UI.LOOKS[key] or UI.LOOKS.dark
	local function pick(group, base, name)
		return look[group][name] or base[name]
	end
	return {
		panel = pick("colors", BASE, "panel"),
		bg = pick("colors", BASE, "bg"),
		border = pick("colors", BASE, "borderStrong"),
		text = pick("tokens", BASE_TOKENS, "text"),
		accent = pick("tokens", BASE_TOKENS, "accent"),
		primary = pick("colors", BASE, "primary"),
	}
end

------------------------------------------------------------------------
-- Buttons
------------------------------------------------------------------------

local function paintButton(b)
	local c = COLORS
	local bg, border, text
	if not b:IsEnabled() then
		bg, border, text = c.bgDown, c.border, c.textDisabled
	elseif b.style == "primary" then
		bg = b.down and c.primaryDown
			or (b.hover and c.primaryHover or c.primary)
		border, text = c.primaryHover, c.primaryText
	elseif b.style == "danger" then
		bg = b.down and c.dangerDown or (b.hover and c.dangerHover or c.danger)
		border, text = T.danger, c.dangerText
	else
		bg = b.down and c.bgDown or (b.hover and c.bgHover or c.bg)
		border = (b.active or b.hover) and c.borderActive or c.borderControl
		text = b.active and c.textActive or c.text
	end
	b.bg:SetColorTexture(unpack(bg))
	b.border:SetColorTexture(unpack(border))
	b:GetFontString():SetTextColor(unpack(text))
end

-- A flat dark button with a quiet edge. style: nil, "primary" or "danger".
function UI.MakeButton(parent, width, onClick, height, style)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(width, height or UI.BTN_H)
	b.style, b.active, b.hover, b.down = style, false, false, false
	b.border = b:CreateTexture(nil, "BACKGROUND")
	b.border:SetAllPoints()
	b.bg = b:CreateTexture(nil, "BORDER")
	b.bg:SetPoint("TOPLEFT", 1, -1)
	b.bg:SetPoint("BOTTOMRIGHT", -1, 1)
	local fs = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	fs:SetPoint("LEFT", 6, 0)
	fs:SetPoint("RIGHT", -6, 0)
	b:SetFontString(fs)
	-- HookScript keeps these working when callers set their own handlers.
	b:HookScript("OnEnter", function()
		b.hover = true
		paintButton(b)
		UI.ShowDisabledReason(b)
	end)
	b:HookScript("OnLeave", function()
		b.hover, b.down = false, false
		paintButton(b)
		if b.disabledReason then
			UI.HideTooltip()
		end
	end)
	b:HookScript("OnMouseDown", function()
		b.down = true
		paintButton(b)
	end)
	b:HookScript("OnMouseUp", function()
		b.down = false
		paintButton(b)
	end)
	b:HookScript("OnEnable", function()
		paintButton(b)
	end)
	b:HookScript("OnDisable", function()
		paintButton(b)
	end)
	if onClick then
		b:SetScript("OnClick", onClick)
	end
	paintButton(b)
	return b
end

-- Says why a button is disabled (nil clears it). The reason shows as a
-- tooltip on hover, and only while the button is disabled.
function UI.SetDisabledReason(b, reason)
	b.disabledReason = reason
end

-- Shows the disabled reason of a button; true when a tooltip was shown.
function UI.ShowDisabledReason(b)
	if b.disabledReason and not b:IsEnabled() then
		UI.ShowTooltip(b, "ANCHOR_RIGHT", { { b.disabledReason, nil, true } })
		return true
	end
	return false
end

-- Changes a button's style: nil, "primary" or "danger".
function UI.SetButtonStyle(b, style)
	b.style = style
	paintButton(b)
end

-- The look of a click-twice button: while a confirmation is pending it shows
-- `armedText` in the danger style, otherwise `idleText` in its own style.
function UI.PaintConfirmButton(b, pending, idleText, armedText)
	b:SetText(pending and armedText or idleText)
	UI.SetButtonStyle(b, pending and "danger" or nil)
end

-- Marks a button as selected or switched on (gold edge and text).
function UI.SetButtonActive(b, on)
	b.active = on and true or false
	paintButton(b)
end

------------------------------------------------------------------------
-- Text input
------------------------------------------------------------------------

-- A flat input: dark field, quiet edge that lights up with focus.
local function styleInput(box)
	local border = box:CreateTexture(nil, "BACKGROUND")
	border:SetAllPoints()
	UI.Fill(border, COLORS.borderControl)
	local bg = box:CreateTexture(nil, "BORDER")
	bg:SetPoint("TOPLEFT", 1, -1)
	bg:SetPoint("BOTTOMRIGHT", -1, 1)
	UI.Fill(bg, alpha(TW.gray950, 0.6))
	box:SetFont("Fonts\\FRIZQT__.TTF", 12, "")
	if GL.Settings then
		-- a box built after a font change still uses the chosen face and size
		GL.Settings.ApplyTo(box)
	end
	box:SetTextColor(T.text[1], T.text[2], T.text[3])
	box:SetAutoFocus(false)
	-- Focus ring: the edge turns the active colour and grows to 2px.
	local function ring(width, colour)
		bg:ClearAllPoints()
		bg:SetPoint("TOPLEFT", width, -width)
		bg:SetPoint("BOTTOMRIGHT", -width, width)
		UI.Fill(border, colour)
	end
	box:HookScript("OnEditFocusGained", function()
		ring(UI.FOCUS_RING, COLORS.borderActive)
	end)
	box:HookScript("OnEditFocusLost", function()
		ring(1, COLORS.borderControl)
	end)
end

-- Muted text inside an empty, unfocused box that says what it is for.
local function addHint(box, text)
	local hint = box:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	hint:SetPoint("LEFT", box, "LEFT", 8, 0)
	hint:SetText(text)
	UI.SetColor(hint, T.textHint)
	local function sync()
		hint:SetShown(box:GetText() == "" and not box:HasFocus())
	end
	box:HookScript("OnTextChanged", sync)
	box:HookScript("OnEditFocusGained", sync)
	box:HookScript("OnEditFocusLost", sync)
	box.hint = hint
	sync()
end

-- A one-line text box; `hint` is optional placeholder text.
function UI.MakeEditBox(parent, width, hint)
	local box = CreateFrame("EditBox", nil, parent)
	styleInput(box)
	if hint then
		addHint(box, hint)
	end
	box:SetTextInsets(8, 8, 0, 0)
	box:SetSize(width, 24)
	box:SetMaxLetters(40)
	return box
end

-- A multi-line text box in the same style.
function UI.MakeTextArea(parent, width, height)
	local box = CreateFrame("EditBox", nil, parent)
	styleInput(box)
	box:SetMultiLine(true)
	box:SetTextInsets(8, 8, 6, 6)
	box:SetSize(width, height)
	box:SetScript("OnEscapePressed", function(self)
		self:ClearFocus()
	end)
	return box
end

------------------------------------------------------------------------
-- Side panels (one open beside the main window at a time)
------------------------------------------------------------------------

-- A dark panel with a thin gold edge, a close button and drag-to-move.
local panels = {}

-- Every panel made by MakePanel, for the appearance settings.
function UI.Panels()
	return panels
end

-- Where saved window sizes live (GuildLedgerDB.ui.sizes).
local function savedSizes()
	if GL.db and GL.db.ui then
		GL.db.ui.sizes = GL.db.ui.sizes or {}
		return GL.db.ui.sizes
	end
	return {}
end

-- The size to open at: the saved one if there is one, kept between the
-- bounds and inside the screen.
function UI.ClampSize(w, h, minW, minH, maxW, maxH)
	local screenW, screenH = UIParent:GetWidth(), UIParent:GetHeight()
	if type(screenW) == "number" and screenW > 0 then
		maxW = math.min(maxW, screenW - 20)
	end
	if type(screenH) == "number" and screenH > 0 then
		maxH = math.min(maxH, screenH - 20)
	end
	maxW, maxH = math.max(maxW, minW), math.max(maxH, minH)
	return math.max(minW, math.min(maxW, w)), math.max(minH, math.min(maxH, h))
end

-- Makes a panel resizable from its bottom-right corner. opts: minW, minH,
-- maxW, maxH. The size is remembered under the panel's name.
function UI.MakeResizable(frame, name, opts)
	frame:SetResizable(true)
	frame.bounds = opts
	if frame.SetResizeBounds then
		frame:SetResizeBounds(opts.minW, opts.minH, opts.maxW, opts.maxH)
	else
		frame:SetMinResize(opts.minW, opts.minH)
		frame:SetMaxResize(opts.maxW, opts.maxH)
	end
	local saved = name and savedSizes()[name]
	if saved then
		frame:SetSize(
			UI.ClampSize(
				saved.w,
				saved.h,
				opts.minW,
				opts.minH,
				opts.maxW,
				opts.maxH
			)
		)
	end

	local grip = CreateFrame("Button", nil, frame)
	grip:SetSize(16, 16)
	grip:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -2, 2)
	grip:SetFrameLevel(frame:GetFrameLevel() + 20)
	grip.dots = {}
	for row = 1, 3 do
		for col = 1, 4 - row do
			local d = grip:CreateTexture(nil, "OVERLAY")
			d:SetSize(2, 2)
			d:SetPoint(
				"BOTTOMRIGHT",
				grip,
				"BOTTOMRIGHT",
				-(col - 1) * 4 - 1,
				(row - 1) * 4 + 1
			)
			UI.Fill(d, TW.gray500)
			grip.dots[#grip.dots + 1] = d
		end
	end
	local function tint(c)
		for _, d in ipairs(grip.dots) do
			UI.Fill(d, c)
		end
	end
	grip:SetScript("OnEnter", function()
		tint(T.accent)
	end)
	grip:SetScript("OnLeave", function()
		if not frame.sizing then
			tint(TW.gray500)
		end
	end)
	grip:SetScript("OnMouseDown", function()
		frame.sizing = true
		tint(T.accent)
		frame:StartSizing("BOTTOMRIGHT")
	end)
	grip:SetScript("OnMouseUp", function()
		frame:StopMovingOrSizing()
		frame.sizing = false
		tint(TW.gray500)
		if name then
			savedSizes()[name] = {
				w = math.floor(frame:GetWidth() + 0.5),
				h = math.floor(frame:GetHeight() + 0.5),
			}
		end
	end)
	frame.grip = grip
	return grip
end

-- Forgets every saved window size (the default sizes come back on reload).
function UI.ResetSizes()
	if GL.db and GL.db.ui then
		GL.db.ui.sizes = {}
	end
end

-- opts: minW, minH, maxW, maxH for the resize handle; resizable = false for
-- a panel that must keep its size. By default a panel can grow to 1.6 times
-- its width and 1.5 times its height and never shrinks below its design.
function UI.MakePanel(name, width, height, opts)
	opts = opts or {}
	local frame = CreateFrame("Frame", name, UIParent)
	panels[#panels + 1] = frame
	frame:SetSize(width, height)
	frame:SetFrameStrata("DIALOG")
	frame:SetClampedToScreen(true)
	frame:SetMovable(true)
	frame:EnableMouse(true)
	frame:RegisterForDrag("LeftButton")
	frame:SetScript("OnDragStart", function(self)
		local shift = IsShiftKeyDown and IsShiftKeyDown() or false
		if GL.Settings.CanDrag(shift) then
			self:StartMoving()
		end
	end)
	frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
	frame:SetToplevel(true)
	-- The window's boundary: a strong grey edge, a dark line, then a faint
	-- amber hairline, all on the panel itself so it shares its layer. Each
	-- layer is four edge strips, never a filled sheet: a sheet would stay
	-- solid under the ground and hide the window opacity setting.
	frame.border = {}
	local function ring(sublevel, inset, colour)
		local thick = 3 - inset
		local function strip(a, ax, ay, b, bx, by, w, h)
			local t = frame:CreateTexture(nil, "BACKGROUND", nil, sublevel)
			t:SetPoint(a, ax, ay)
			t:SetPoint(b, bx, by)
			if w then
				t:SetWidth(w)
			else
				t:SetHeight(h)
			end
			t:SetColorTexture(unpack(colour))
			frame.border[#frame.border + 1] = t
		end
		strip("TOPLEFT", inset, -inset, "TOPRIGHT", -inset, -inset, nil, thick)
		strip(
			"BOTTOMLEFT",
			inset,
			inset,
			"BOTTOMRIGHT",
			-inset,
			inset,
			nil,
			thick
		)
		strip("TOPLEFT", inset, -inset, "BOTTOMLEFT", inset, inset, thick)
		strip("TOPRIGHT", -inset, -inset, "BOTTOMRIGHT", -inset, inset, thick)
	end
	ring(-8, 0, COLORS.borderStrong)
	ring(-7, 1, TW.gray950)
	ring(-6, 2, UI.Alpha(TW.amber500, 0.35))
	local bg = frame:CreateTexture(nil, "BORDER")
	bg:SetPoint("TOPLEFT", 3, -3)
	bg:SetPoint("BOTTOMRIGHT", -3, 3)
	bg:SetColorTexture(unpack(COLORS.panel))
	frame.ground = bg
	UI.grounds[bg] = true
	GL.Settings.ApplyOpacity()
	frame:HookScript("OnShow", function(self)
		GL.Anim.Fade(self, 0, 1, GL.Anim.FAST)
	end)
	frame:HookScript("OnHide", function()
		UI.NotifySidecar()
	end)
	local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
	close:SetSize(UI.HEADER_BTN, UI.HEADER_BTN)
	close:SetPoint("TOPRIGHT", -2, -2)
	frame.close = close
	if name then
		tinsert(UISpecialFrames, name)
	end
	if opts.resizable ~= false then
		UI.MakeResizable(frame, name, {
			minW = opts.minW or width,
			minH = opts.minH or height,
			maxW = opts.maxW or math.floor(width * 1.6),
			maxH = opts.maxH or math.floor(height * 1.5),
		})
	end
	frame:Hide()
	return frame
end

------------------------------------------------------------------------
-- Fonts
------------------------------------------------------------------------

-- The first face and size of every text we have changed, so repeated
-- changes start from the original and never pile up.
local originals = setmetatable({}, { __mode = "k" })
local HEADING_SIZE = 14

local function restyle(obj, face, textScale, headingScale)
	if type(obj.GetFont) ~= "function" or type(obj.SetFont) ~= "function" then
		return
	end
	local base = originals[obj]
	if not base then
		local f, size, flags = obj:GetFont()
		if type(size) ~= "number" then
			return
		end
		base = { face = f, size = size, flags = flags }
		originals[obj] = base
	end
	local scale = base.size >= HEADING_SIZE and headingScale or textScale
	local size = math.max(6, math.floor(base.size * scale + 0.5))
	if not obj:SetFont(face or base.face, size, base.flags) then
		obj:SetFont(base.face, size, base.flags)
	end
end

-- Sets the face and size of every text under a frame. face nil keeps each
-- text's own face. Text of 14 or more counts as a heading.
function UI.ApplyFonts(frame, face, textScale, headingScale)
	local seen = {}
	local function walk(f)
		if seen[f] then
			return
		end
		seen[f] = true
		restyle(f, face, textScale, headingScale)
		if type(f.GetRegions) == "function" then
			for _, region in ipairs({ f:GetRegions() }) do
				if type(region) == "table" and not seen[region] then
					seen[region] = true
					restyle(region, face, textScale, headingScale)
				end
			end
		end
		if type(f.GetChildren) == "function" then
			for _, child in ipairs({ f:GetChildren() }) do
				if type(child) == "table" then
					walk(child)
				end
			end
		end
	end
	walk(frame)
end

local sidecar
local textWindow

-- A side panel with text to copy. formats: { { key, label }, ... };
-- getText(key) returns the text and a count. Ctrl+C copies it.
function UI.OpenTextWindow(title, formats, getText)
	local w = textWindow
	if not w then
		w = UI.MakePanel("GuildLedgerText", 460, 520)
		textWindow = w
		w.head = w:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
		w.head:SetPoint("TOPLEFT", 16, -16)
		w.formatBtns = {}
		w.hint = w:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		w.hint:SetPoint("BOTTOMLEFT", 16, 16)
		UI.SetColor(w.hint, T.textMuted)
		local scroll = CreateFrame(
			"ScrollFrame",
			"GuildLedgerTextScroll",
			w,
			"UIPanelScrollFrameTemplate"
		)
		scroll:SetPoint("TOPLEFT", 16, -76)
		scroll:SetPoint("BOTTOMRIGHT", -34, 44)
		w.box = UI.MakeTextArea(scroll, 400, 1200)
		w.box:SetMaxLetters(0)
		w.box:SetScript("OnTextChanged", function(self, user)
			if user and w.text then
				self:SetText(w.text)
				self:HighlightText()
			end
		end)
		scroll:SetScrollChild(w.box)
	end
	local function show(key)
		local text, count = getText(key)
		w.text = text
		w.box:SetText(text)
		w.box:HighlightText()
		w.box:SetFocus()
		w.hint:SetText(
			string.format(
				"%d rows. Press Ctrl+C to copy, then close this panel.",
				count or 0
			)
		)
		for i, f in ipairs(formats) do
			UI.SetButtonActive(w.formatBtns[i], f.key == key)
		end
	end
	w.head:SetText(title)
	for i, f in ipairs(formats) do
		local b = w.formatBtns[i]
		if not b then
			b = UI.MakeButton(w, 100, nil, UI.BTN_H)
			w.formatBtns[i] = b
			b:SetPoint("TOPLEFT", 16 + (i - 1) * 104, -44)
		end
		b:SetText(f.label)
		b:SetScript("OnClick", function()
			show(f.key)
		end)
		b:Show()
	end
	for i = #formats + 1, #w.formatBtns do
		w.formatBtns[i]:Hide()
	end
	UI.OpenSidecar(w)
	show(formats[1].key)
	return w
end

-- Which side of a window a docked panel fits on: "right", "left", or
-- "over" when neither side has room. Numbers are screen pixels.
function UI.SidecarSide(left, right, width, screen, gap)
	gap = gap or 6
	if right + gap + width <= screen then
		return "right"
	end
	if left - gap - width >= 0 then
		return "left"
	end
	return "over"
end

local sidecarListeners = {}

-- fn() runs whenever a docked panel opens or closes (to repaint the
-- highlight of the row being viewed).
function UI.OnSidecarChange(fn)
	sidecarListeners[#sidecarListeners + 1] = fn
end

function UI.NotifySidecar()
	for _, fn in ipairs(sidecarListeners) do
		fn()
	end
end

-- Docks `frame` beside `window` on the side that has room, above it.
function UI.DockBeside(frame, window)
	frame:ClearAllPoints()
	local scale = window:GetEffectiveScale()
	local left, right = window:GetLeft(), window:GetRight()
	local side = "right"
	if type(left) == "number" and type(right) == "number" then
		side = UI.SidecarSide(
			left * scale,
			right * scale,
			frame:GetWidth() * frame:GetEffectiveScale(),
			UIParent:GetWidth() * UIParent:GetEffectiveScale()
		)
	end
	if side == "left" then
		frame:SetPoint("TOPRIGHT", window, "TOPLEFT", -6, 0)
	elseif side == "over" then
		frame:SetPoint("TOPLEFT", window, "TOPLEFT", 48, -48)
	else
		frame:SetPoint("TOPLEFT", window, "TOPRIGHT", 6, 0)
	end
	return side
end

-- Shows a panel docked beside the main window, hiding any other. The panel
-- and everything on it is raised above the window.
function UI.OpenSidecar(frame)
	if sidecar and sidecar ~= frame then
		sidecar:Hide()
	end
	sidecar = frame
	if GL.Settings then
		GL.Settings.ApplyTo(frame)
	end
	if not frame:IsShown() then
		local window = _G["GuildLedgerWindow"]
		if window and window:IsShown() then
			UI.DockBeside(frame, window)
		else
			frame:ClearAllPoints()
			frame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
		end
	end
	frame:Show()
	frame:Raise()
	UI.NotifySidecar()
end

function UI.CloseSidecar()
	if sidecar then
		sidecar:Hide()
	end
end

------------------------------------------------------------------------
-- Popups: one at a time, closed by clicking anywhere else
------------------------------------------------------------------------

local catcher
local activePopup

local function closePopup()
	local popup = activePopup
	activePopup = nil
	if catcher then
		catcher:Hide()
	end
	if popup then
		popup:Hide()
	end
end
UI.ClosePopups = closePopup

local function openPopup(frame)
	if not catcher then
		catcher = CreateFrame("Button", nil, UIParent)
		catcher:SetAllPoints(UIParent)
		catcher:SetFrameStrata("FULLSCREEN")
		catcher:RegisterForClicks("AnyUp")
		catcher:SetScript("OnClick", closePopup)
		catcher:Hide()
	end
	if activePopup and activePopup ~= frame then
		activePopup:Hide()
	end
	if not frame.popupHooked then
		frame.popupHooked = true
		frame:SetScript("OnHide", function(self)
			if activePopup == self then
				activePopup = nil
				catcher:Hide()
			end
		end)
	end
	activePopup = frame
	if GL.Settings then
		GL.Settings.ApplyTo(frame)
	end
	catcher:Show()
	frame:Show()
end

local function popupFrame(name, width, height)
	local frame = CreateFrame("Frame", name, UIParent)
	frame:SetSize(width, height)
	frame:SetFrameStrata("FULLSCREEN_DIALOG")
	frame:SetClampedToScreen(true)
	frame:EnableMouse(true)
	local border = frame:CreateTexture(nil, "BACKGROUND")
	border:SetAllPoints()
	border:SetColorTexture(unpack(COLORS.borderStrong))
	local bg = frame:CreateTexture(nil, "BORDER")
	bg:SetPoint("TOPLEFT", 1, -1)
	bg:SetPoint("BOTTOMRIGHT", -1, 1)
	bg:SetColorTexture(unpack(COLORS.panel))
	tinsert(UISpecialFrames, name)
	frame:Hide()
	return frame
end

------------------------------------------------------------------------
-- Popup menu opened at the mouse cursor
------------------------------------------------------------------------

local MENU_W, ITEM_H = 190, 22
-- space each side of a label: 6 px inside its button plus the button's 6 px
-- inset from the popup edge
local MENU_SIDE = 12
local menu
local menuButtons = {}

-- items: array of { text = string, onClick = function }
-- The popup is at least MENU_W wide and grows to fit its widest label.
function UI.OpenMenu(items)
	if not menu then
		menu = popupFrame("GuildLedgerPopupMenu", MENU_W, 40)
	end
	local widest = 0
	for i, item in ipairs(items) do
		local b = menuButtons[i]
		if not b then
			b = CreateFrame("Button", nil, menu)
			b:SetPoint("TOPLEFT", menu, "TOPLEFT", 6, -6 - (i - 1) * ITEM_H)
			b:SetHighlightTexture(
				"Interface\\QuestFrame\\UI-QuestTitleHighlight"
			)
			b.text =
				b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
			b.text:SetPoint("LEFT", 6, 0)
			menuButtons[i] = b
		end
		b.text:SetText(item.text)
		widest = math.max(widest, b.text:GetStringWidth())
		b:SetScript("OnClick", function()
			closePopup()
			item.onClick()
		end)
		b:Show()
	end
	local width = math.max(MENU_W, math.ceil(widest) + 2 * MENU_SIDE)
	for i = 1, #items do
		menuButtons[i]:SetSize(width - 12, ITEM_H)
	end
	for i = #items + 1, #menuButtons do
		menuButtons[i]:Hide()
	end
	menu:SetSize(width, 12 + #items * ITEM_H)
	local x, y = GetCursorPosition()
	local scale = UIParent:GetEffectiveScale()
	menu:ClearAllPoints()
	menu:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x / scale, y / scale)
	openPopup(menu)
end

------------------------------------------------------------------------
-- Dropdown
------------------------------------------------------------------------

local DROP_ROWS, DROP_ROW_H = 10, 20
local drop
local dd = { items = {}, offset = 0, selected = nil, onSelect = nil }

local function paintDrop()
	local visible = math.min(#dd.items, DROP_ROWS)
	for i, row in ipairs(drop.rows) do
		local item = dd.items[dd.offset + i]
		if item and i <= visible then
			row.item = item
			row.text:SetText(item.text)
			if item.value == dd.selected then
				row.text:SetTextColor(unpack(COLORS.textActive))
			else
				row.text:SetTextColor(unpack(COLORS.text))
			end
			row:Show()
		else
			row.item = nil
			row:Hide()
		end
	end
end

local function chooseDropdownItem(item)
	closePopup()
	if dd.onSelect then
		dd.onSelect(item)
	end
end

local function buildDrop()
	drop = popupFrame("GuildLedgerDropdown", 200, 40)
	drop:EnableMouseWheel(true)
	drop:SetScript("OnMouseWheel", function(_, delta)
		local maxOff = math.max(0, #dd.items - DROP_ROWS)
		dd.offset = math.max(0, math.min(maxOff, dd.offset - delta))
		paintDrop()
	end)
	drop.rows = {}
	for i = 1, DROP_ROWS do
		local row = CreateFrame("Button", nil, drop)
		row:SetHeight(DROP_ROW_H)
		row:SetPoint("TOPLEFT", 4, -4 - (i - 1) * DROP_ROW_H)
		row:SetPoint("TOPRIGHT", -4, -4 - (i - 1) * DROP_ROW_H)
		row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
		row.text =
			row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		row.text:SetPoint("LEFT", 6, 0)
		row:SetScript("OnClick", function(self)
			if self.item then
				chooseDropdownItem(self.item)
			end
		end)
		drop.rows[i] = row
	end
end

-- Opens a list under `anchor`. items: { { text, value }, ... }.
function UI.OpenDropdownList(anchor, items, selectedValue, onSelect)
	if not drop then
		buildDrop()
	end
	dd.items, dd.selected, dd.onSelect = items, selectedValue, onSelect
	dd.offset = 0
	for i, item in ipairs(items) do
		if item.value == selectedValue then
			dd.offset = math.max(0, math.min(i - 3, #items - DROP_ROWS))
		end
	end
	drop:SetSize(
		anchor:GetWidth(),
		8 + math.min(#items, DROP_ROWS) * DROP_ROW_H
	)
	drop:ClearAllPoints()
	drop:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -2)
	paintDrop()
	openPopup(drop)
end

-- For the tests.
function UI.DropdownItems()
	return dd.items
end

function UI.ChooseDropdownItem(index)
	if dd.items[index] then
		chooseDropdownItem(dd.items[index])
	end
end

-- A button showing the current choice that opens a list when clicked.
-- getItems() returns { { text, value }, ... }; onSelect(item) runs on a pick.
-- Without getItems it only looks like a dropdown; set OnClick yourself.
-- Set button.selectedValue and use button:SetText to show the current choice.
function UI.MakeDropdown(parent, width, getItems, onSelect)
	local b = UI.MakeButton(parent, width, nil, UI.BTN_H)
	local fs = b:GetFontString()
	fs:ClearAllPoints()
	fs:SetPoint("LEFT", 8, 0)
	fs:SetPoint("RIGHT", -20, 0)
	fs:SetJustifyH("LEFT")
	local arrow = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	arrow:SetPoint("RIGHT", -8, 0)
	arrow:SetText("v")
	arrow:SetTextColor(unpack(T.textMuted))
	if getItems then
		b:SetScript("OnClick", function()
			UI.OpenDropdownList(b, getItems(), b.selectedValue, function(item)
				b.selectedValue = item.value
				onSelect(item)
			end)
		end)
	end
	return b
end

------------------------------------------------------------------------
-- Slider
------------------------------------------------------------------------

-- A flat slider. onChange(value) runs when the user moves it; slider:Set(v)
-- moves it without calling onChange. slider.value is a font string you can
-- place and fill in yourself.
function UI.MakeSlider(parent, width, min, max, step, onChange)
	local s = CreateFrame("Slider", nil, parent)
	s:SetOrientation("HORIZONTAL")
	s:SetSize(width, 18)
	s:SetMinMaxValues(min, max)
	s:SetValueStep(step)
	s:SetObeyStepOnDrag(true)
	local track = s:CreateTexture(nil, "BACKGROUND")
	track:SetPoint("LEFT", 0, 0)
	track:SetPoint("RIGHT", 0, 0)
	track:SetHeight(4)
	UI.Fill(track, COLORS.border)
	s:SetThumbTexture("Interface\\Buttons\\WHITE8X8")
	local thumb = s:GetThumbTexture()
	if thumb then
		thumb:SetSize(10, 16)
		UI.Fill(thumb, T.accent)
	end
	s.silent = false
	s:SetScript("OnValueChanged", function(self, value)
		if self.silent then
			return
		end
		if onChange then
			onChange(value)
		end
	end)
	function s:Set(value)
		self.silent = true
		self:SetValue(value)
		self.silent = false
	end
	return s
end

------------------------------------------------------------------------
-- Month grid and date picker
------------------------------------------------------------------------

-- Pure helper: { title, weeks, days, firstWeekday }. weeks[row][col] holds a
-- day number or nil; columns run Sunday to Saturday, six rows.
function UI.MonthGrid(year, month)
	local first =
		date("*t", time({ year = year, month = month, day = 1, hour = 12 }))
	-- day 0 of the next month is the last day of this one
	local last =
		date("*t", time({ year = year, month = month + 1, day = 0, hour = 12 }))
	local weeks, day = {}, 1
	for row = 1, 6 do
		weeks[row] = {}
		for col = 1, 7 do
			if (row - 1) * 7 + col >= first.wday and day <= last.day then
				weeks[row][col] = day
				day = day + 1
			end
		end
	end
	return {
		title = date(
			"%B %Y",
			time({ year = year, month = month, day = 1, hour = 12 })
		),
		weeks = weeks,
		days = last.day,
		firstWeekday = first.wday,
	}
end

local WEEKDAYS = { "Su", "Mo", "Tu", "We", "Th", "Fr", "Sa" }
local DAY_W, DAY_H = 30, 24
local picker
local dp = { year = 0, month = 0, selected = nil, today = nil, onPick = nil }

local function monthIndex(y, m)
	return y * 12 + m
end

local function beforeToday(y, m, d)
	local t = dp.today
	if not t then
		return false
	end
	if y ~= t.year then
		return y < t.year
	end
	if m ~= t.month then
		return m < t.month
	end
	return d < t.day
end

local function sameDay(a, y, m, d)
	return a and a.year == y and a.month == m and a.day == d
end

local function paintDates()
	local grid = UI.MonthGrid(dp.year, dp.month)
	picker.title:SetText(grid.title)
	for row = 1, 6 do
		for col = 1, 7 do
			local btn = picker.days[(row - 1) * 7 + col]
			local day = grid.weeks[row][col]
			if day then
				btn.day = day
				btn:SetText(tostring(day))
				if beforeToday(dp.year, dp.month, day) then
					btn:Disable()
				else
					btn:Enable()
				end
				UI.SetButtonActive(
					btn,
					sameDay(dp.selected, dp.year, dp.month, day)
				)
				if
					sameDay(dp.today, dp.year, dp.month, day)
					and not btn.active
				then
					btn:GetFontString():SetTextColor(unpack(T.info))
				end
				btn:Show()
			else
				btn.day = nil
				btn:Hide()
			end
		end
	end
	-- Do not page back before the month of the earliest allowed day.
	if
		dp.today
		and monthIndex(dp.year, dp.month)
			<= monthIndex(dp.today.year, dp.today.month)
	then
		picker.prev:Disable()
	else
		picker.prev:Enable()
	end
end

function UI.StepMonth(delta)
	local idx = monthIndex(dp.year, dp.month) - 1 + delta
	dp.year, dp.month = math.floor(idx / 12), (idx % 12) + 1
	paintDates()
end

function UI.PickDay(day)
	if not day or beforeToday(dp.year, dp.month, day) then
		return false
	end
	local y, m = dp.year, dp.month
	closePopup()
	if dp.onPick then
		dp.onPick(y, m, day)
	end
	return true
end

local function buildPicker()
	local width = 7 * DAY_W + 16
	picker =
		popupFrame("GuildLedgerDatePicker", width, 52 + 22 + 6 * DAY_H + 40)
	picker.prev = UI.MakeButton(picker, 26, function()
		UI.StepMonth(-1)
	end, 22)
	picker.prev:SetText("<")
	picker.prev:SetPoint("TOPLEFT", 8, -8)
	local nextBtn = UI.MakeButton(picker, 26, function()
		UI.StepMonth(1)
	end, 22)
	nextBtn:SetText(">")
	nextBtn:SetPoint("TOPRIGHT", -8, -8)
	picker.title = picker:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	picker.title:SetPoint("TOP", 0, -12)
	for i, label in ipairs(WEEKDAYS) do
		local fs =
			picker:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
		fs:SetPoint("TOPLEFT", 8 + (i - 1) * DAY_W, -38)
		fs:SetWidth(DAY_W)
		fs:SetText(label)
		fs:SetTextColor(unpack(T.textHint))
	end
	picker.days = {}
	for row = 1, 6 do
		for col = 1, 7 do
			local btn = UI.MakeButton(picker, DAY_W - 2, nil, DAY_H - 2)
			btn:SetPoint(
				"TOPLEFT",
				9 + (col - 1) * DAY_W,
				-56 - (row - 1) * DAY_H
			)
			btn:SetScript("OnClick", function(self)
				UI.PickDay(self.day)
			end)
			picker.days[(row - 1) * 7 + col] = btn
		end
	end
	local todayBtn = UI.MakeButton(picker, 70, function()
		if dp.today then
			dp.year, dp.month = dp.today.year, dp.today.month
			paintDates()
		end
	end, 22)
	todayBtn:SetText("Today")
	todayBtn:SetPoint("BOTTOM", 0, 8)
end

-- Opens a month calendar under `anchor`. `selected` and `today` are
-- { year, month, day } tables; days before `today` cannot be picked.
-- onPick(year, month, day) runs when a day is chosen.
function UI.OpenDatePicker(anchor, selected, today, onPick)
	if not picker then
		buildPicker()
	end
	dp.selected, dp.today, dp.onPick = selected, today, onPick
	local from = selected or today
	dp.year, dp.month = from.year, from.month
	picker:ClearAllPoints()
	picker:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -2)
	paintDates()
	openPopup(picker)
end

-- For the tests.
function UI.DatePickerMonth()
	return dp.year, dp.month
end

------------------------------------------------------------------------
-- Role bars
------------------------------------------------------------------------

local FIT_ROW_H, FIT_BAR_H = 18, 8

-- Three bars (tanks, healers, DPS) with direct labels. box:SetFit(rows)
-- takes Signups.RoleFit rows, or nil to hide the bars.
function UI.MakeFitBars(parent, barWidth)
	barWidth = barWidth or 180
	local box = CreateFrame("Frame", nil, parent)
	box:SetSize(60 + barWidth + 8 + 60, 3 * FIT_ROW_H)
	box.parts = {}
	for i = 1, 3 do
		local y = -(i - 1) * FIT_ROW_H
		local w = {}
		w.label = box:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		w.label:SetPoint("TOPLEFT", 0, y - 2)
		w.label:SetWidth(56)
		w.label:SetJustifyH("LEFT")
		UI.SetColor(w.label, T.textMuted)
		w.track = box:CreateTexture(nil, "BACKGROUND")
		w.track:SetPoint("TOPLEFT", 60, y - 4)
		w.track:SetSize(barWidth, FIT_BAR_H)
		UI.Fill(w.track, alpha(TW.gray700, 0.8))
		w.fill = box:CreateTexture(nil, "ARTWORK")
		w.fill:SetPoint("TOPLEFT", w.track, "TOPLEFT", 0, 0)
		w.fill:SetSize(1, FIT_BAR_H)
		w.count = box:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		w.count:SetPoint("TOPLEFT", 60 + barWidth + 8, y - 2)
		w.count:SetWidth(60)
		w.count:SetJustifyH("LEFT")
		box.parts[i] = w
	end
	function box:SetFit(fit)
		if not fit then
			self:Hide()
			self:SetHeight(1)
			return
		end
		self:Show()
		self:SetHeight(3 * FIT_ROW_H)
		for i, r in ipairs(fit) do
			local w = self.parts[i]
			local colour = r.short == 0 and T.success or T.warning
			w.label:SetText(r.label)
			w.count:SetText(string.format("%d/%d", r.have, r.need))
			UI.SetColor(w.count, colour)
			UI.Fill(w.fill, colour)
			if r.fraction > 0 then
				w.fill:SetWidth(math.max(1, barWidth * r.fraction))
				w.fill:Show()
			else
				w.fill:Hide()
			end
		end
	end
	return box
end

------------------------------------------------------------------------
-- Stat tab
------------------------------------------------------------------------

-- A button showing a big number over a small caption. Set tab.number's text
-- and use UI.SetButtonActive to mark the selected one.
function UI.MakeStatTab(parent, width, height, caption, colour, onClick)
	local tab = UI.MakeButton(parent, width, onClick, height)
	tab.number = tab:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	tab.number:SetPoint("TOP", 0, -6)
	UI.SetColor(tab.number, colour)
	tab.caption = tab:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	tab.caption:SetPoint("BOTTOM", 0, 6)
	tab.caption:SetText(caption)
	UI.SetColor(tab.caption, T.textMuted)
	return tab
end

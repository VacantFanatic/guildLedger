-- Log tab: the change log, newest first, with a category filter.
local _, GL = ...

local Changelog = GL.Changelog
local UI = GL.UI
local T = UI.TOKENS

local LogView = {}
GL.LogView = LogView

local KIND_COLORS = {
	joined = T.success,
	rejoined = T.success,
	left = T.danger,
	promoted = T.info,
	demoted = T.warning,
	level = T.textMuted,
	renamed = UI.TW.amber300,
	note = UI.TW.gray300,
	officerNote = T.info,
}

-- Columns: when, what kind of change, who, details (details stretch).
local COLUMNS = {
	{ key = "time", label = "When", x = 12, w = 84, color = T.textFaint },
	{
		key = "kind",
		label = "Change",
		x = 104,
		w = 90,
		font = "GameFontNormalSmall",
	},
	{
		key = "who",
		label = "Member",
		x = 200,
		w = 150,
		font = "GameFontHighlight",
	},
	{
		key = "detail",
		label = "Details",
		x = 356,
		w = 244,
		flex = true,
		color = T.textMuted,
	},
}

local KIND_LABELS = {
	joined = "Joined",
	rejoined = "Back",
	left = "Left",
	promoted = "Promoted",
	demoted = "Demoted",
	level = "Level up",
	renamed = "Renamed",
	note = "Note",
	officerNote = "Officer note",
}

-- Splits an entry into the cells of a row: kind label, member, details.
function LogView.Cells(e)
	local kind = KIND_LABELS[e.kind] or tostring(e.kind)
	local who, detail = e.name or "?", ""
	if e.kind == "promoted" or e.kind == "demoted" then
		detail = string.format("%s -> %s", tostring(e.from), tostring(e.to))
	elseif e.kind == "level" then
		detail = string.format("%s -> %s", tostring(e.from), tostring(e.to))
	elseif e.kind == "renamed" then
		who, detail = tostring(e.from), "now " .. tostring(e.to)
	elseif e.kind == "note" or e.kind == "officerNote" then
		detail = string.format(
			'"%s" -> "%s"',
			tostring(e.from or ""),
			tostring(e.to or "")
		)
	end
	return kind, who, detail
end

local state = { category = 1, rows = {} }
local ui = {}
local tbl

local function category()
	return Changelog.CATEGORIES[state.category]
end

-- One table row for a change log entry.
local function fill(row, e)
	local kind, who, detail = LogView.Cells(e)
	local flagged
	if e.kind == "joined" or e.kind == "rejoined" then
		local item, matched = GL.Blocklist.Match(e.name, e.guid)
		if item then
			flagged = true
			detail = GL.Blocklist.Describe(item, matched, e.name)
		end
	end
	row.cells.time:SetText(date("%m-%d %H:%M", e.t))
	row.cells.kind:SetText(kind)
	row.cells.who:SetText(who)
	row.cells.detail:SetText(detail)
	local c = KIND_COLORS[e.kind] or T.text
	UI.SetColor(row.cells.detail, flagged and T.danger or T.textMuted)
	UI.SetColor(row.cells.kind, c)
	UI.Fill(row.bar, c)
end

local function paint()
	tbl:Paint(state.rows, fill)
	ui.footer:SetText(
		string.format(
			"%d shown of %d entries",
			#state.rows,
			#Changelog.Entries()
		)
	)
	ui.filterBtn:SetText(category().label)
	ui.empty:SetShown(#state.rows == 0)
end

function LogView.Reload()
	state.rows = Changelog.Filtered(category().key)
	paint()
end

function LogView.CycleCategory()
	state.category = state.category % #Changelog.CATEGORIES + 1
	tbl.offset = 0
	LogView.Reload()
end

function LogView.GetRows()
	return state.rows
end

local function showTooltip(e, row)
	local lines = {
		{ date("%Y-%m-%d %H:%M:%S", e.t), UI.TIP.muted },
		{ Changelog.Describe(e), UI.TIP.text, true },
	}
	if (e.kind == "note" or e.kind == "officerNote") and (e.from or e.to) then
		lines[#lines + 1] =
			{ "Before: " .. tostring(e.from or ""), UI.TIP.bad, true }
		lines[#lines + 1] =
			{ "After: " .. tostring(e.to or ""), UI.TIP.good, true }
	end
	UI.ShowTooltip(row, "ANCHOR_RIGHT", lines)
end

function LogView.Build(parent)
	local panel = UI.ContentPanel(parent)

	ui.filterBtn = UI.MakeButton(panel, 170, LogView.CycleCategory)
	ui.filterBtn:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, 0)

	local hint =
		panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	hint:SetPoint("LEFT", ui.filterBtn, "RIGHT", 10, 0)
	hint:SetText("Click an entry to open that member. Hover for details.")
	UI.SetColor(hint, T.textFaint)

	tbl = UI.MakeTable(panel, {
		columns = COLUMNS,
		rowHeight = 28,
		top = -56,
		headerY = -38,
		ruleY = -54,
		bar = true,
		onClick = function(e)
			if e.guid then
				GL.ProfileView.Open(e.guid)
			end
		end,
		onEnter = showTooltip,
	})
	tbl.onScroll = paint

	ui.empty = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	ui.empty:SetPoint("TOPLEFT", panel, "TOPLEFT", 4, -72)
	ui.empty:SetWidth(560)
	ui.empty:SetJustifyH("LEFT")
	ui.empty:SetText(
		"Nothing recorded yet. The first roster scan is only a baseline; "
			.. "joins, leaves, rank changes, level-ups and note edits are "
			.. "recorded from then on, even while this window is closed."
	)
	UI.SetColor(ui.empty, T.textMuted)

	ui.footer = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	ui.footer:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 4, 0)
	UI.SetColor(ui.footer, T.textMuted)

	panel:SetScript("OnShow", function()
		LogView.Reload()
		Changelog.MarkSeen()
	end)
	Changelog.Subscribe(function()
		if panel:IsShown() then
			LogView.Reload()
			Changelog.MarkSeen()
		end
	end)
	ui.panel = panel
	return panel
end

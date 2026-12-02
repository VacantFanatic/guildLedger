-- Recruits tab: prospects by status, what the guild is short of, and a side
-- panel to add or edit one.
local _, GL = ...

local Recruits = GL.Recruits
local Roles = GL.Roles
local Roster = GL.Roster
local UI = GL.UI
local T = UI.TOKENS

local RecruitsView = {}
GL.RecruitsView = RecruitsView

local FORM_W, FORM_H, INNER = 380, 500, 340
local TAB_W, TAB_H, TAB_GAP = 96, 44, 4

-- Columns: name, class, level, role, updated, notes (notes stretch).
local COLUMNS = {
	{
		key = "name",
		label = "Name",
		x = 12,
		w = 150,
		font = "GameFontHighlight",
	},
	{ key = "class", label = "Class", x = 168, w = 90, color = T.textMuted },
	{ key = "level", label = "Lvl", x = 262, w = 36, color = T.textMuted },
	{ key = "role", label = "Role", x = 302, w = 60, color = T.textMuted },
	{
		key = "updated",
		label = "Updated",
		x = 366,
		w = 70,
		color = T.textFaint,
	},
	{
		key = "notes",
		label = "Notes",
		x = 442,
		w = 160,
		flex = true,
		color = T.textMuted,
	},
}

local STATUS_COLOURS = {
	contacted = T.info,
	trial = T.warning,
	accepted = T.success,
	declined = T.textFaint,
}

-- Filter tabs: everything, then each status.
local TABS = { { key = nil, label = "All", colour = T.text } }
for _, s in ipairs(Recruits.STATUSES) do
	TABS[#TABS + 1] =
		{ key = s.key, label = s.label, colour = STATUS_COLOURS[s.key] }
end

local state = {
	filter = 1,
	list = {},
	editId = nil,
	confirm = UI.MakeConfirm(),
	message = "",
	draft = { status = "contacted" },
}
local ui = { tabs = {}, form = {} }
local form
local tbl

local classColor = UI.ClassColor

local function roleLabel(role)
	if role == "dps" then
		return "DPS"
	end
	return role and (role:sub(1, 1):upper() .. role:sub(2)) or ""
end

------------------------------------------------------------------------
-- The tab
------------------------------------------------------------------------

function RecruitsView.GetState()
	return state
end

local function needsText()
	local s = Roles.Settings()
	local model = Roles.Compose(Roster.Scan(), {
		activeDays = s.activeDays,
		minLevel = s.minLevel,
		includeAlts = s.includeAlts,
		targets = s.targets,
		alts = GL.db.alts,
		profiles = GL.db.profiles,
	})
	return Recruits.NeedsText(model.fit, Recruits.Pipeline())
end

-- One table row for a prospect.
local function fill(row, r)
	row.cells.name:SetText(r.name)
	row.cells.name:SetTextColor(classColor(r.class))
	row.cells.class:SetText(Recruits.ClassLabel(r.class))
	row.cells.level:SetText(r.level and tostring(r.level) or "")
	row.cells.role:SetText(roleLabel(r.role))
	row.cells.updated:SetText(date("%m-%d", r.updated))
	row.cells.notes:SetText(r.notes)
	UI.Fill(row.bar, STATUS_COLOURS[r.status] or T.textMuted)
end

local function paintList()
	local counts = Recruits.Counts()
	for i, tab in ipairs(ui.tabs) do
		local key = TABS[i].key
		tab.number:SetText(tostring(key and counts[key] or counts.total))
		UI.SetButtonActive(tab, i == state.filter)
	end
	tbl:Paint(state.list, fill)
	ui.empty:SetShown(#state.list == 0)
	ui.needs:SetText(needsText())
end

local function refresh()
	state.list = Recruits.List(TABS[state.filter].key)
	paintList()
end

function RecruitsView.SetFilter(index)
	if TABS[index] then
		state.filter = index
		tbl.offset = 0
		refresh()
	end
end

------------------------------------------------------------------------
-- The form
------------------------------------------------------------------------

local function classItems()
	local items = { { text = "Unknown", value = false } }
	for _, c in ipairs(Recruits.CLASSES) do
		items[#items + 1] = { text = Recruits.ClassLabel(c), value = c }
	end
	return items
end

local function roleItems()
	local items = { { text = "Unknown", value = false } }
	for _, r in ipairs(Recruits.ROLES) do
		items[#items + 1] = { text = roleLabel(r), value = r }
	end
	return items
end

local function statusItems()
	local items = {}
	for i, s in ipairs(Recruits.STATUSES) do
		items[i] = { text = s.label, value = s.key }
	end
	return items
end

local function paintForm()
	local f, d = ui.form, state.draft
	f.class:SetText(d.class and Recruits.ClassLabel(d.class) or "Unknown")
	f.class.selectedValue = d.class or false
	f.role:SetText(d.role and roleLabel(d.role) or "Unknown")
	f.role.selectedValue = d.role or false
	f.status:SetText(Recruits.StatusLabel(d.status))
	f.status.selectedValue = d.status
	f.head:SetText(state.editId and "Edit prospect" or "New prospect")
	f.message:SetText(state.message)
	local rec = state.editId and Recruits.Get(state.editId)
	local joined = rec and Recruits.RosterMatch(rec, Roster.Scan())
	f.profile:SetShown(joined and true or false)
	f.joined:SetText(joined and "Already in the guild." or "")
	f.delete:SetShown(state.editId ~= nil)
	local asked = state.confirm:Pending("delete")
	f.delete:SetText(asked and "Click again to delete" or "Delete")
	UI.SetButtonStyle(f.delete, asked and "danger" or nil)
end

-- Reads the form into a spec for Recruits.Add / Update.
function RecruitsView.ReadForm()
	local f, d = ui.form, state.draft
	return {
		name = f.name:GetText(),
		level = f.level:GetText(),
		notes = f.notes:GetText(),
		class = d.class,
		role = d.role,
		status = d.status,
	}
end

function RecruitsView.Save()
	local spec = RecruitsView.ReadForm()
	local item, matched = GL.Blocklist.Match(spec.name)
	if item and state.blockedOk ~= spec.name:lower() then
		state.blockedOk = spec.name:lower()
		state.message = GL.Blocklist.Describe(item, matched, spec.name)
			.. ". Press Save again to add anyway."
		paintForm()
		return nil
	end
	local rec, err
	if state.editId then
		rec, err = Recruits.Update(state.editId, spec)
	else
		rec, err = Recruits.Add(spec)
	end
	if not rec then
		state.message = err
		paintForm()
		return nil
	end
	form:Hide()
	return rec
end

-- Two clicks, like the other deletes.
function RecruitsView.Delete()
	local rec = state.editId and Recruits.Get(state.editId)
	if not rec then
		return
	end
	if state.confirm:Ask("delete") then
		Recruits.Delete(state.editId)
		form:Hide()
		return
	end
	state.message = string.format(
		'Delete "%s"? Click the red button again within %d seconds.',
		rec.name,
		state.confirm.window
	)
	paintForm()
end

function RecruitsView.OpenProfile()
	local rec = state.editId and Recruits.Get(state.editId)
	local e = rec and Recruits.RosterMatch(rec, Roster.Scan())
	if e then
		GL.ProfileView.Open(e.guid)
	end
end

local function field(parent, label, x, y)
	local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	fs:SetPoint("TOPLEFT", x, y)
	fs:SetText(label)
	UI.SetColor(fs, T.textMuted)
	return fs
end

local function buildForm()
	form = UI.MakePanel("GuildLedgerRecruit", FORM_W, FORM_H)
	form:SetScript("OnHide", function()
		state.editId, state.message = nil, ""
		state.confirm:Reset()
	end)
	local f = ui.form
	f.head = form:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	f.head:SetPoint("TOPLEFT", 16, -16)

	field(form, "Character name", 16, -52)
	f.name = UI.MakeEditBox(form, INNER)
	f.name:SetMaxLetters(Recruits.NAME_MAX)
	f.name:SetPoint("TOPLEFT", 16, -68)

	field(form, "Class", 16, -104)
	f.class = UI.MakeDropdown(form, 160, classItems, function(item)
		state.draft.class = item.value or nil
		paintForm()
	end)
	f.class:SetPoint("TOPLEFT", 16, -120)
	field(form, "Level", 192, -104)
	f.level = UI.MakeEditBox(form, 60)
	f.level:SetMaxLetters(3)
	f.level:SetPoint("TOPLEFT", 192, -120)

	field(form, "Role", 16, -156)
	f.role = UI.MakeDropdown(form, 160, roleItems, function(item)
		state.draft.role = item.value or nil
		paintForm()
	end)
	f.role:SetPoint("TOPLEFT", 16, -172)
	field(form, "Status", 192, -156)
	f.status = UI.MakeDropdown(form, 164, statusItems, function(item)
		state.draft.status = item.value
		paintForm()
	end)
	f.status:SetPoint("TOPLEFT", 192, -172)

	field(form, "Notes", 16, -208)
	f.notes = UI.MakeTextArea(form, INNER, 110)
	f.notes:SetMaxLetters(Recruits.NOTES_MAX)
	f.notes:SetPoint("TOPLEFT", 16, -224)

	f.joined = form:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	f.joined:SetPoint("TOPLEFT", 16, -346)
	UI.SetColor(f.joined, T.success)
	f.profile = UI.MakeButton(form, 120, RecruitsView.OpenProfile, 24)
	f.profile:SetText("Open profile")
	f.profile:SetPoint("TOPLEFT", 16, -366)

	f.message = form:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	f.message:SetPoint("BOTTOMLEFT", form, "BOTTOMLEFT", 16, 52)
	f.message:SetWidth(INNER)
	f.message:SetJustifyH("LEFT")
	UI.SetColor(f.message, T.warning)

	f.save = UI.MakeButton(form, 110, RecruitsView.Save, 26, "primary")
	f.save:SetText("Save")
	f.save:SetPoint("BOTTOMLEFT", form, "BOTTOMLEFT", 16, 16)
	f.delete = UI.MakeButton(form, 170, RecruitsView.Delete, 26)
	f.delete:SetPoint("BOTTOMRIGHT", form, "BOTTOMRIGHT", -16, 16)
end

-- Opens the form blank (no id) or filled in for one prospect.
function RecruitsView.OpenForm(id)
	if not form then
		buildForm()
	end
	local f = ui.form
	local rec = id and Recruits.Get(id)
	state.editId = rec and rec.id or nil
	state.message = ""
	state.confirm:Reset()
	state.blockedOk = nil
	if rec then
		state.draft =
			{ class = rec.class, role = rec.role, status = rec.status }
		f.name:SetText(rec.name)
		f.level:SetText(rec.level and tostring(rec.level) or "")
		f.notes:SetText(rec.notes)
	else
		state.draft = { status = "contacted" }
		f.name:SetText("")
		f.level:SetText("")
		f.notes:SetText("")
	end
	UI.OpenSidecar(form)
	paintForm()
end

------------------------------------------------------------------------
-- Building the tab
------------------------------------------------------------------------

function RecruitsView.Build(parent)
	local panel = UI.ContentPanel(parent)

	for i, tab in ipairs(TABS) do
		local t = UI.MakeStatTab(
			panel,
			TAB_W,
			TAB_H,
			tab.label,
			tab.colour,
			function()
				RecruitsView.SetFilter(i)
			end
		)
		t:SetPoint("TOPLEFT", panel, "TOPLEFT", (i - 1) * (TAB_W + TAB_GAP), 0)
		ui.tabs[i] = t
	end
	local add = UI.MakeButton(panel, 100, function()
		RecruitsView.OpenForm(nil)
	end, 24, "primary")
	add:SetText("Add prospect")
	add:SetPoint("TOPRIGHT", panel, "TOPRIGHT", 0, 0)

	ui.blockBtn = UI.MakeButton(panel, 130, function()
		GL.BlocklistView.Open(nil)
	end, 20)
	ui.blockBtn:SetText("Do not invite")
	ui.blockBtn:SetPoint("TOPRIGHT", panel, "TOPRIGHT", 0, -52)
	ui.needs = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	ui.needs:SetPoint("TOPLEFT", panel, "TOPLEFT", 4, -54)
	ui.needs:SetWidth(UI.CONTENT_W - 150)
	ui.needs:SetJustifyH("LEFT")
	UI.SetColor(ui.needs, T.textMuted)

	tbl = UI.MakeTable(panel, {
		columns = COLUMNS,
		rowHeight = 28,
		top = -96,
		headerY = -76,
		ruleY = -92,
		bar = true,
		onClick = function(r)
			RecruitsView.OpenForm(r.id)
		end,
	})
	tbl.onScroll = paintList

	ui.empty = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	ui.empty:SetPoint("TOPLEFT", tbl.holder, "TOPLEFT", 4, -8)
	ui.empty:SetWidth(560)
	ui.empty:SetJustifyH("LEFT")
	ui.empty:SetText(
		"Nobody here yet. Press Add prospect when you contact someone you "
			.. "might invite."
	)
	UI.SetColor(ui.empty, T.textMuted)

	panel:SetScript("OnShow", refresh)
	Recruits.Subscribe(function()
		if panel:IsShown() then
			refresh()
		end
		if form and form:IsShown() then
			paintForm()
		end
	end)
	panel:Hide()
	return panel
end

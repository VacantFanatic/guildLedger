-- Do-not-invite panel: the list, an add form, and two-click remove.
local _, GL = ...

local Blocklist = GL.Blocklist
local UI = GL.UI
local T = UI.TOKENS

local BlocklistView = {}
GL.BlocklistView = BlocklistView

local WIDTH, HEIGHT, INNER = 380, 500, 340
local VISIBLE, ROW_H = 10, 24
local CONFIRM_SECONDS = 5

local frame
local ui = { rows = {} }
local state = { offset = 0, list = {}, message = "", askedKey = nil }

function BlocklistView.GetState()
	return state
end

local function paint()
	state.list = Blocklist.List()
	state.offset = math.min(state.offset, math.max(0, #state.list - VISIBLE))
	for i, row in ipairs(ui.rows) do
		local item = state.list[state.offset + i]
		if item then
			row.item = item
			row.name:SetText(item.name)
			row.reason:SetText(item.reason)
			local asked = state.askedKey == item.name:lower()
				and (GetTime() - state.askedAt) <= CONFIRM_SECONDS
			row.button:SetText(asked and "Sure?" or "Remove")
			UI.SetButtonStyle(row.button, asked and "danger" or nil)
			row:Show()
		else
			row.item = nil
			row:Hide()
		end
	end
	ui.empty:SetShown(#state.list == 0)
	ui.message:SetText(state.message)
end

function BlocklistView.Add()
	local item, err = Blocklist.Add(ui.name:GetText(), ui.reason:GetText())
	if not item then
		state.message = err
	else
		state.message = ""
		ui.name:SetText("")
		ui.reason:SetText("")
	end
	paint()
	return item
end

-- Two clicks: the first asks, the second removes.
function BlocklistView.Remove(item)
	local key = item.name:lower()
	local now = GetTime()
	if
		state.askedKey == key
		and state.askedAt
		and now - state.askedAt <= CONFIRM_SECONDS
	then
		state.askedKey = nil
		Blocklist.Remove(item.name)
		return true
	end
	state.askedKey, state.askedAt = key, now
	paint()
	return false
end

local function buildRow(parent, index)
	local row = CreateFrame("Frame", nil, parent)
	row:SetSize(INNER, ROW_H)
	row:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -(index - 1) * ROW_H)
	if index % 2 == 0 then
		local stripe = row:CreateTexture(nil, "BACKGROUND")
		stripe:SetAllPoints()
		stripe:SetColorTexture(1, 1, 1, 0.04)
	end
	row.name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	row.name:SetPoint("LEFT", 4, 0)
	row.name:SetWidth(110)
	row.name:SetJustifyH("LEFT")
	row.name:SetWordWrap(false)
	row.reason = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	row.reason:SetPoint("LEFT", 120, 0)
	row.reason:SetWidth(150)
	row.reason:SetJustifyH("LEFT")
	row.reason:SetWordWrap(false)
	UI.SetColor(row.reason, T.textMuted)
	row.button = UI.MakeButton(row, 64, function()
		if row.item then
			BlocklistView.Remove(row.item)
		end
	end, 20)
	row.button:SetPoint("RIGHT", row, "RIGHT", 0, 0)
	row:Hide()
	return row
end

local function build()
	frame = UI.MakePanel("GuildLedgerBlocklist", WIDTH, HEIGHT)
	frame:SetScript("OnHide", function()
		state.message, state.askedKey = "", nil
	end)
	local head = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	head:SetPoint("TOPLEFT", 16, -16)
	head:SetText("Do not invite")

	local function label(text, y)
		local fs =
			frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		fs:SetPoint("TOPLEFT", 16, y)
		fs:SetText(text)
		UI.SetColor(fs, T.textMuted)
	end
	label("Character name", -52)
	ui.name = UI.MakeEditBox(frame, INNER)
	ui.name:SetMaxLetters(Blocklist.NAME_MAX)
	ui.name:SetPoint("TOPLEFT", 16, -68)
	label("Reason (optional)", -100)
	ui.reason = UI.MakeEditBox(frame, 250)
	ui.reason:SetMaxLetters(Blocklist.REASON_MAX)
	ui.reason:SetPoint("TOPLEFT", 16, -116)
	local add = UI.MakeButton(frame, 80, BlocklistView.Add, 24, "primary")
	add:SetText("Add")
	add:SetPoint("LEFT", ui.reason, "RIGHT", 10, 0)

	local rows = CreateFrame("Frame", nil, frame)
	rows:SetPoint("TOPLEFT", frame, "TOPLEFT", 16, -156)
	rows:SetSize(INNER, VISIBLE * ROW_H)
	for i = 1, VISIBLE do
		ui.rows[i] = buildRow(rows, i)
	end
	ui.empty = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	ui.empty:SetPoint("TOPLEFT", rows, "TOPLEFT", 4, -6)
	ui.empty:SetWidth(INNER - 8)
	ui.empty:SetJustifyH("LEFT")
	ui.empty:SetText("Nobody listed. Add a name above.")
	UI.SetColor(ui.empty, T.textFaint)

	ui.message =
		frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	ui.message:SetPoint("BOTTOMLEFT", 16, 16)
	ui.message:SetWidth(INNER)
	ui.message:SetJustifyH("LEFT")
	UI.SetColor(ui.message, T.warning)

	frame:EnableMouseWheel(true)
	frame:SetScript("OnMouseWheel", function(_, delta)
		state.offset = math.max(
			0,
			math.min(
				math.max(0, #state.list - VISIBLE),
				state.offset - delta * 3
			)
		)
		paint()
	end)
	Blocklist.Subscribe(function()
		if frame:IsShown() then
			paint()
		end
	end)
end

-- Opens the panel; name prefills the form.
function BlocklistView.Open(name)
	if not frame then
		build()
	end
	state.message, state.askedKey = "", nil
	UI.OpenSidecar(frame)
	ui.name:SetText(name or "")
	ui.reason:SetText("")
	paint()
end

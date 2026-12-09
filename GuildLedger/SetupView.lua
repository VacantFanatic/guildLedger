-- The setup window: role, options, finish. Back and Next move between pages;
-- Skip setup keeps every setting as it is.
local _, GL = ...

local Setup = GL.Setup
local UI = GL.UI
local T = UI.TOKENS
local L = GL.L

local SetupView = {}
GL.SetupView = SetupView
Setup.View = SetupView

local WIDTH, HEIGHT, INNER = 440, 330, 400
local PAGES = 3

local frame
local ui = { pages = {}, toggles = {} }
local state = { page = 1, choices = Setup.Suggest("member") }

local OPTIONS = {
	{
		key = "reminders",
		text = L["Event reminders"],
		hint = "A chat line before an event you signed up for starts.",
	},
	{
		key = "auto",
		text = "Record raid attendance",
		hint = "Saves who was in the group when a raid event starts.",
	},
	{
		key = "hideByRank",
		text = "Hide officer tabs from lower ranks",
		hint = "Members only see the tabs their rank can use.",
	},
}

function SetupView.GetState()
	return state
end

-- A toggle shows its state in words as well as by its edge.
local function setToggle(btn, on)
	UI.SetButtonActive(btn, on)
	btn:SetText(btn.baseText .. (on and ": On" or ": Off"))
end

local function paint()
	for i, page in ipairs(ui.pages) do
		page:SetShown(i == state.page)
	end
	for _, o in ipairs(OPTIONS) do
		setToggle(ui.toggles[o.key], state.choices[o.key])
	end
	ui.step:SetText(string.format("Step %d of %d", state.page, PAGES))
	ui.back:SetShown(state.page > 1)
	ui.next:SetText(state.page == PAGES and L["Finish"] or L["Next"])
	ui.next:SetShown(state.page > 1)
end

function SetupView.Next()
	if state.page >= PAGES then
		return SetupView.Finish()
	end
	state.page = state.page + 1
	paint()
end

function SetupView.Back()
	state.page = math.max(1, state.page - 1)
	paint()
end

-- Page 1: who are you?
function SetupView.Pick(role)
	state.choices = Setup.Suggest(role)
	SetupView.Next()
end

function SetupView.Toggle(key)
	state.choices[key] = not state.choices[key]
	paint()
end

function SetupView.Finish()
	Setup.Finish(state.choices)
	frame:Hide()
	GL.Print("setup saved. Change it any time in Settings or with /gl setup.")
end

function SetupView.Skip()
	Setup.Skip()
	frame:Hide()
end

local function text(parent, template, x, y, width, colour)
	local fs = parent:CreateFontString(nil, "OVERLAY", template)
	fs:SetPoint("TOPLEFT", x, y)
	fs:SetWidth(width)
	fs:SetJustifyH("LEFT")
	if colour then
		UI.SetColor(fs, colour)
	end
	return fs
end

local function buildRolePage(page)
	text(page, "GameFontNormalLarge", 0, 0, INNER):SetText(L["Welcome"])
	text(page, "GameFontHighlight", 0, -30, INNER, T.textMuted):SetText(
		"GuildLedger keeps your guild's events, roster and raids in one "
			.. "place. What best describes you?"
	)
	local officer = UI.MakeButton(page, INNER, function()
		SetupView.Pick("officer")
	end, 44, "primary")
	officer:SetText(L["I help run the guild"])
	officer:SetPoint("TOPLEFT", 0, -92)
	local member = UI.MakeButton(page, INNER, function()
		SetupView.Pick("member")
	end, 44)
	member:SetText(L["I'm a member"])
	member:SetPoint("TOPLEFT", 0, -144)
end

local function buildOptionsPage(page)
	text(page, "GameFontNormalLarge", 0, 0, INNER):SetText(
		"Turn on what you want"
	)
	for i, o in ipairs(OPTIONS) do
		local y = -40 - (i - 1) * 56
		local b = UI.MakeButton(page, INNER, function()
			SetupView.Toggle(o.key)
		end, UI.BTN_H)
		b.baseText = o.text
		b:SetText(o.text)
		b:SetPoint("TOPLEFT", 0, y)
		ui.toggles[o.key] = b
		text(page, "GameFontHighlightSmall", 4, y - 28, INNER - 8, T.textMuted):SetText(
			o.hint
		)
	end
end

local function buildDonePage(page)
	text(page, "GameFontNormalLarge", 0, 0, INNER):SetText(L["You're set"])
	text(page, "GameFontHighlight", 0, -34, INNER, T.textMuted):SetText(
		"Press Finish to save these choices. Change any of them later in "
			.. "Settings (the gear button), or run /gl setup again."
	)
end

local function build()
	frame =
		UI.MakePanel("GuildLedgerSetup", WIDTH, HEIGHT, { resizable = false })
	UI.PanelTitle(frame, L["Set up GuildLedger"])
	local builders = { buildRolePage, buildOptionsPage, buildDonePage }
	for i, builder in ipairs(builders) do
		local page = CreateFrame("Frame", nil, frame)
		page:SetPoint("TOPLEFT", frame, "TOPLEFT", 20, -56)
		page:SetSize(INNER, HEIGHT - 120)
		builder(page)
		ui.pages[i] = page
	end
	ui.skip = UI.MakeButton(frame, 90, SetupView.Skip, 22)
	ui.skip:SetText(L["Skip setup"])
	ui.skip:SetPoint("BOTTOMLEFT", 20, 16)
	ui.step = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	ui.step:SetPoint("BOTTOM", 0, 20)
	UI.SetColor(ui.step, T.textMuted)
	ui.next = UI.MakeButton(frame, 80, SetupView.Next, 22, "primary")
	ui.next:SetPoint("BOTTOMRIGHT", -20, 16)
	ui.back = UI.MakeButton(frame, 70, SetupView.Back, 22)
	ui.back:SetText(L["Back"])
	ui.back:SetPoint("RIGHT", ui.next, "LEFT", -6, 0)
end

function SetupView.Open()
	if not frame then
		build()
	end
	state.page = 1
	local officer = GL.Permissions.Can("tabRoles")
	state.choices = Setup.Suggest(officer and "officer" or "member")
	UI.OpenSidecar(frame)
	paint()
end

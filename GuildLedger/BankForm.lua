-- The small form behind "New goal" and "New request" in the Bank and gold tab.
local _, GL = ...

local Goals = GL.Goals
local UI = GL.UI
local T = UI.TOKENS

local BankForm = {}
GL.BankForm = BankForm

local state = { kind = "request" }
local frame
local ui = {}

local TEXT = {
	goal = {
		title = "New goal",
		first = "What is the gold for?",
		second = "Target (gold)",
		button = "Create goal",
	},
	watch = {
		title = "Watch an item",
		first = "Item ID or item link",
		button = "Add to watchlist",
	},
	wish = {
		title = "Wish for an item",
		first = "Item ID or item link",
		button = "Add to my wishlist",
	},
	request = {
		title = "Ask the bank",
		first = "What do you need?",
		second = "Gold wanted (optional)",
		button = "Send request",
	},
}

function BankForm.SetFields(first, second)
	ui.first:SetText(first or "")
	ui.second:SetText(second or "")
end

local function show(message)
	ui.message:SetText(message or "")
end

-- Makes the goal or request. Returns it, or nil and what to fix.
function BankForm.Submit()
	local first = ui.first:GetText()
	if state.kind == "watch" then
		return BankForm.SubmitWatch(first)
	elseif state.kind == "wish" then
		return BankForm.SubmitWish(first)
	end
	local copper = math.floor((tonumber(ui.second:GetText()) or 0) * 10000)
	local made
	if state.kind == "goal" then
		made = Goals.CreateGoal(first, copper)
		if not made then
			local why = GL.Util.trim(first) == "" and "Give the goal a name."
				or "Enter a target of at least 1 gold."
			show(why)
			return nil, why
		end
	else
		made = Goals.CreateRequest(first, copper)
		if not made then
			show("Say what you need.")
			return nil, "Say what you need."
		end
	end
	frame:Hide()
	return made
end

-- Adds an item to the watchlist from an ID or a pasted link.
function BankForm.SubmitWatch(text)
	if not GL.Watch.Add(text) then
		local why =
			"Enter an item ID or paste an item link. The list holds 100."
		show(why)
		return nil, why
	end
	frame:Hide()
	return true
end

-- Adds an item to my own wishlist from an ID or a pasted link.
function BankForm.SubmitWish(text)
	if not GL.Loot.WishAdd(text) then
		local why = "Enter an item ID or paste an item link. A list holds 20."
		show(why)
		return nil, why
	end
	frame:Hide()
	return true
end

local function build()
	frame = UI.MakePanel("GuildLedgerBankForm", 340, 240, { resizable = false })
	ui.head = UI.PanelTitle(frame, "")
	ui.firstLabel = UI.Label(frame, "", 16, -52)
	ui.first = UI.MakeEditBox(frame, 300)
	ui.first:SetMaxLetters(200)
	ui.first:SetPoint("TOPLEFT", 16, -70)
	ui.secondLabel = UI.Label(frame, "", 16, -104)
	ui.second = UI.MakeEditBox(frame, 120)
	ui.second:SetMaxLetters(8)
	ui.second:SetPoint("TOPLEFT", 16, -122)
	ui.message = UI.PanelMessage(frame, 300, 16, T.warning)
	ui.submit = UI.MakeButton(frame, 130, BankForm.Submit, UI.BTN_H, "primary")
	ui.submit:SetPoint("BOTTOMRIGHT", -16, 16)
end

function BankForm.Open(kind)
	if not frame then
		build()
	end
	state.kind = kind
	local t = TEXT[kind]
	ui.head:SetText(t.title)
	ui.firstLabel:SetText(t.first)
	ui.secondLabel:SetText(t.second or "")
	ui.second:SetShown(t.second ~= nil)
	ui.submit:SetText(t.button)
	BankForm.SetFields("", "")
	show("")
	UI.OpenSidecar(frame)
end

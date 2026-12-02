-- Announce panel: pick a template, edit the text, see what will be sent,
-- then send it to guild or officer chat or copy it.
local _, GL = ...

local Announce = GL.Announce
local UI = GL.UI
local T = UI.TOKENS

local AnnounceView = {}
GL.AnnounceView = AnnounceView

local WIDTH, HEIGHT, INNER = 440, 560, 400

local frame
local ui = {}
local state = { templateId = nil, vars = {}, message = "" }

function AnnounceView.GetState()
	return state
end

-- The text that would be sent now.
function AnnounceView.Filled()
	return Announce.Fill(ui.text:GetText(), state.vars)
end

local function paint()
	local template = Announce.Template(state.templateId)
	ui.template:SetText(template and template.name or "Pick a template")
	ui.template.selectedValue = state.templateId
	local channel = Announce.Channel()
	UI.SetButtonActive(ui.guildBtn, channel == "GUILD")
	UI.SetButtonActive(ui.officerBtn, channel == "OFFICER")
	local filled = AnnounceView.Filled()
	local lines = Announce.Split(filled)
	ui.preview:SetText(filled)
	ui.count:SetText(
		string.format(
			"%d characters, %d chat line%s",
			#filled,
			#lines,
			#lines == 1 and "" or "s"
		)
	)
	local waiting = Announce.OutboxSize()
	ui.send:SetText(
		waiting > 0 and ("Send next (" .. waiting .. " left)") or "Send"
	)
	local status = Announce.status
	ui.status:SetText(
		state.message ~= "" and state.message
			or (
				status == "sent" and "Sent."
				or (status:find("^failed") and status or "")
			)
	)
	UI.SetColor(
		ui.status,
		(state.message ~= "" or status:find("^failed")) and T.warning
			or T.success
	)
end

local function templateItems()
	local items = {}
	for i, t in ipairs(Announce.Templates()) do
		items[i] = { text = t.name, value = t.id }
	end
	return items
end

function AnnounceView.PickTemplate(id)
	local t = Announce.Template(id)
	if not t then
		return
	end
	state.templateId, state.message = id, ""
	ui.text:SetText(t.text)
	paint()
end

function AnnounceView.Send()
	if Announce.OutboxSize() > 0 then
		Announce.SendNext()
		paint()
		return Announce.OutboxSize()
	end
	local n, err = Announce.Send(AnnounceView.Filled(), Announce.Channel())
	state.message = n and "" or err
	paint()
	return n
end

function AnnounceView.Copy()
	local filled = AnnounceView.Filled()
	UI.OpenTextWindow(
		"Announcement",
		{ { key = "text", label = "Text" } },
		function()
			return filled, #Announce.Split(filled)
		end
	)
end

function AnnounceView.SaveTemplate()
	if state.templateId then
		Announce.SaveTemplate(state.templateId, ui.text:GetText())
		state.message = "Template saved."
	else
		state.message = "Pick a template to save into."
	end
	paint()
end

local function build()
	frame = UI.MakePanel("GuildLedgerAnnounce", WIDTH, HEIGHT)
	local head = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	head:SetPoint("TOPLEFT", 16, -16)
	head:SetText("Announce")

	local function label(text, y)
		local fs =
			frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		fs:SetPoint("TOPLEFT", 16, y)
		fs:SetText(text)
		UI.SetColor(fs, T.textMuted)
	end

	label("Template", -52)
	ui.template = UI.MakeDropdown(frame, 220, templateItems, function(item)
		AnnounceView.PickTemplate(item.value)
	end)
	ui.template:SetPoint("TOPLEFT", 16, -68)
	local save = UI.MakeButton(frame, 110, AnnounceView.SaveTemplate, 24)
	save:SetText("Save template")
	save:SetPoint("LEFT", ui.template, "RIGHT", 8, 0)

	label(
		"Message (you can use {event} {date} {time} {needs} {signups} {missing} {guild})",
		-104
	)
	ui.text = UI.MakeTextArea(frame, INNER, 110)
	ui.text:SetMaxLetters(600)
	ui.text:SetPoint("TOPLEFT", 16, -120)
	ui.text:SetScript("OnTextChanged", function()
		if frame:IsShown() then
			state.message = ""
			paint()
		end
	end)

	label("What will be sent", -244)
	ui.preview = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	ui.preview:SetPoint("TOPLEFT", 16, -262)
	ui.preview:SetWidth(INNER)
	ui.preview:SetJustifyH("LEFT")
	ui.preview:SetJustifyV("TOP")
	ui.count = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	ui.count:SetPoint("BOTTOMLEFT", 16, 96)
	UI.SetColor(ui.count, T.textMuted)

	label("Send to", -0)
	ui.guildBtn = UI.MakeButton(frame, 90, function()
		Announce.SetChannel("GUILD")
		paint()
	end, 24)
	ui.guildBtn:SetText("Guild")
	ui.guildBtn:SetPoint("BOTTOMLEFT", 16, 64)
	ui.officerBtn = UI.MakeButton(frame, 90, function()
		Announce.SetChannel("OFFICER")
		paint()
	end, 24)
	ui.officerBtn:SetText("Officers")
	ui.officerBtn:SetPoint("LEFT", ui.guildBtn, "RIGHT", 4, 0)

	ui.status = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	ui.status:SetPoint("BOTTOMLEFT", 16, 44)
	ui.status:SetWidth(INNER)
	ui.status:SetJustifyH("LEFT")

	local send = UI.MakeButton(frame, 110, AnnounceView.Send, 26, "primary")
	send:SetText("Send")
	send:SetPoint("BOTTOMLEFT", 16, 14)
	ui.send = send
	local copy = UI.MakeButton(frame, 110, AnnounceView.Copy, 26)
	copy:SetText("Copy text")
	copy:SetPoint("LEFT", send, "RIGHT", 8, 0)

	Announce.Subscribe(function()
		if frame:IsShown() then
			paint()
		end
	end)
end

-- Opens the composer. vars: Announce.EventVars result (nil: no event).
function AnnounceView.Open(vars, templateId)
	if not frame then
		build()
	end
	state.vars = vars or Announce.EventVars(nil, nil, 0)
	state.message = ""
	Announce.Clear()
	UI.OpenSidecar(frame)
	local first = Announce.Templates()[1]
	AnnounceView.PickTemplate(templateId or (first and first.id))
end

-- Polls tab: the list of polls, a side panel to vote and see results, and a
-- side panel officers use to create one.
local _, GL = ...

local Polls = GL.Polls
local UI = GL.UI
local T = UI.TOKENS

local PollsView = {}
GL.PollsView = PollsView

local VISIBLE, ROW_H = 13, 24
local WHEEL_STEP = 3
local CONFIRM_SECONDS = 5
local DETAIL_W, DETAIL_H, INNER = 380, 500, 340
local BAR_W = 90

local COLS = {
	{ x = 4, w = 280, label = "Poll" },
	{ x = 288, w = 130, label = "Started by" },
	{ x = 422, w = 100, label = "Ends" },
	{ x = 526, w = 76, label = "You" },
}

local state = {
	list = {},
	offset = 0,
	pollId = nil,
	deleteAsked = nil,
	message = "",
	draft = { duration = 3, maxRank = Polls.EVERYONE },
	createMessage = "",
}
local ui = { rows = {}, option = {}, create = { options = {} } }
local detail, create

------------------------------------------------------------------------
-- Text helpers
------------------------------------------------------------------------

-- "2d 4h", "3h 10m", "12m", "now".
function PollsView.Duration(secs)
	secs = math.max(0, math.floor(secs))
	if secs >= 86400 then
		return string.format(
			"%dd %dh",
			math.floor(secs / 86400),
			math.floor((secs % 86400) / 3600)
		)
	elseif secs >= 3600 then
		return string.format(
			"%dh %dm",
			math.floor(secs / 3600),
			math.floor((secs % 3600) / 60)
		)
	elseif secs >= 60 then
		return string.format("%dm", math.floor(secs / 60))
	end
	return "now"
end

local function endsText(poll, now)
	local status, left = Polls.Status(poll, now)
	if status == "open" then
		return PollsView.Duration(left), T.success
	end
	return "closed", T.textFaint
end

local function youText(poll, now)
	local me = Polls.MyGuid()
	local status = Polls.Status(poll, now)
	if me and poll.votes[me] then
		return "voted", T.success
	elseif status == "open" and me and Polls.CanVote(poll, me) then
		return "vote now", T.warning
	end
	return "-", T.textFaint
end

local function commText()
	local s = Polls.commStatus
	if s == "working" then
		return "Guild messages: working", T.success
	elseif s == "untested" then
		return "Guild messages: not tested yet", T.textFaint
	end
	return "Guild messages: " .. s, T.danger
end

------------------------------------------------------------------------
-- List
------------------------------------------------------------------------

function PollsView.GetState()
	return state
end

local function maxOffset()
	return math.max(0, #state.list - VISIBLE)
end

local function paintList()
	local now = Polls.Now()
	for i, row in ipairs(ui.rows) do
		local poll = state.list[state.offset + i]
		if poll then
			row.poll = poll
			row.title:SetText(poll.title)
			row.by:SetText(poll.creatorName or "?")
			local ends, endsColour = endsText(poll, now)
			row.ends:SetText(ends)
			UI.SetColor(row.ends, endsColour)
			local you, youColour = youText(poll, now)
			row.you:SetText(you)
			UI.SetColor(row.you, youColour)
			row:Show()
		else
			row.poll = nil
			row:Hide()
		end
	end
	ui.empty:SetShown(#state.list == 0)
	local open = 0
	for _, poll in ipairs(state.list) do
		if Polls.Status(poll, now) == "open" then
			open = open + 1
		end
	end
	ui.summary:SetText(
		string.format("%d open, %d closed", open, #state.list - open)
	)
	local text, colour = commText()
	ui.comm:SetText(text)
	UI.SetColor(ui.comm, colour)
	local me = Polls.MyGuid()
	local officer = me and Polls.IsOfficer(me)
	if officer then
		ui.newBtn:Enable()
	else
		ui.newBtn:Disable()
	end
	ui.rankBtn:SetText(
		"Officers: " .. Polls.RankName(Polls.OfficerRank()) .. "+"
	)
	ui.hint:SetText(
		officer and "" or "Only officers can create polls. Everyone can vote."
	)
end

local function refresh()
	state.list = Polls.List()
	state.offset = math.min(state.offset, maxOffset())
	paintList()
	if detail and detail:IsShown() then
		PollsView.PaintDetail()
	end
end

------------------------------------------------------------------------
-- Detail panel
------------------------------------------------------------------------

local function currentPoll()
	return state.pollId and Polls.Get(state.pollId) or nil
end

function PollsView.PaintDetail()
	local poll = currentPoll()
	if not poll then
		return
	end
	local now = Polls.Now()
	local tally = Polls.Tally(poll)
	local status, left = Polls.Status(poll, now)
	ui.dTitle:SetText(poll.title)
	ui.dDesc:SetText(poll.desc)
	local audience = poll.maxRank == Polls.EVERYONE and "everyone"
		or (Polls.RankName(poll.maxRank) .. " and above")
	ui.dMeta:SetText(
		string.format(
			"Started by %s - open to %s - %s",
			poll.creatorName or "?",
			audience,
			status == "open" and (PollsView.Duration(left) .. " left")
				or "closed"
		)
	)
	local me = Polls.MyGuid()
	local canVote = status == "open" and me and Polls.CanVote(poll, me)
	for i, row in ipairs(ui.option) do
		local text = poll.options[i]
		if text then
			row.button:SetText(text)
			if canVote then
				row.button:Enable()
			else
				row.button:Disable()
			end
			UI.SetButtonActive(row.button, tally.myVote == i)
			local fraction = tally.total > 0 and tally.counts[i] / tally.total
				or 0
			row.count:SetText(
				string.format(
					"%d (%d%%)",
					tally.counts[i],
					math.floor(fraction * 100 + 0.5)
				)
			)
			if fraction > 0 then
				row.fill:SetWidth(math.max(1, BAR_W * fraction))
				row.fill:Show()
			else
				row.fill:Hide()
			end
			local leader = status ~= "open"
				and #tally.leaders == 1
				and tally.leaders[1] == i
			UI.Fill(row.fill, leader and T.success or T.accent)
			row:Show()
		else
			row:Hide()
		end
	end
	local lines = {}
	for i, text in ipairs(poll.options) do
		if #tally.voters[i] > 0 then
			lines[#lines + 1] = string.format(
				"%s: %s",
				text,
				table.concat(tally.voters[i], ", ")
			)
		end
	end
	ui.dVoters:SetText(
		#lines > 0 and table.concat(lines, "\n") or "No votes yet."
	)
	ui.dTotal:SetText(
		string.format(
			"%d vote%s%s",
			tally.total,
			tally.total == 1 and "" or "s",
			status == "open"
					and not (me and poll.votes[me])
					and canVote
					and " - you have not voted"
				or ""
		)
	)
	local manage = Polls.CanManage(poll)
	ui.closeBtn:SetShown(manage and status == "open")
	ui.deleteBtn:SetShown(manage)
	local asked = state.deleteAsked
		and (GetTime() - state.deleteAsked) <= CONFIRM_SECONDS
	ui.deleteBtn:SetText(asked and "Click again to delete" or "Delete poll")
	UI.SetButtonStyle(ui.deleteBtn, asked and "danger" or nil)
	ui.dMessage:SetText(state.message)
end

function PollsView.Vote(option)
	local ok, err = Polls.Vote(state.pollId, option)
	state.message = ok and "" or err
	PollsView.PaintDetail()
end

function PollsView.Close()
	local ok, err = Polls.Close(state.pollId)
	state.message = ok and "" or err
	PollsView.PaintDetail()
end

-- Two clicks, like deleting an event.
function PollsView.Delete()
	local poll = currentPoll()
	if not poll then
		return
	end
	local now = GetTime()
	if state.deleteAsked and now - state.deleteAsked <= CONFIRM_SECONDS then
		state.deleteAsked = nil
		local ok, err = Polls.Delete(state.pollId)
		if ok then
			detail:Hide()
		else
			state.message = err
			PollsView.PaintDetail()
		end
		return
	end
	state.deleteAsked = now
	state.message = string.format(
		'Delete "%s" for everyone? Click the red button again within %d seconds.',
		poll.title,
		CONFIRM_SECONDS
	)
	PollsView.PaintDetail()
end

local function buildOption(parent, index)
	local row = CreateFrame("Frame", nil, parent)
	row:SetSize(INNER, 28)
	row:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -(index - 1) * 32)
	row.button = UI.MakeButton(row, 190, function()
		PollsView.Vote(index)
	end, 28)
	row.button:SetPoint("LEFT", row, "LEFT", 0, 0)
	local track = row:CreateTexture(nil, "BACKGROUND")
	track:SetPoint("LEFT", row.button, "RIGHT", 8, 0)
	track:SetSize(BAR_W, 8)
	UI.Fill(track, UI.Alpha(UI.TW.gray700, 0.8))
	row.fill = row:CreateTexture(nil, "ARTWORK")
	row.fill:SetPoint("LEFT", track, "LEFT", 0, 0)
	row.fill:SetSize(1, 8)
	row.count = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	row.count:SetPoint("LEFT", track, "RIGHT", 6, 0)
	row.count:SetWidth(46)
	row.count:SetJustifyH("LEFT")
	return row
end

local function buildDetail()
	detail = UI.MakePanel("GuildLedgerPoll", DETAIL_W, DETAIL_H)
	detail:SetScript("OnHide", function()
		state.pollId, state.deleteAsked, state.message = nil, nil, ""
	end)

	ui.dTitle = detail:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	ui.dTitle:SetPoint("TOPLEFT", 16, -16)
	ui.dTitle:SetWidth(INNER - 24)
	ui.dTitle:SetJustifyH("LEFT")
	ui.dMeta = detail:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	ui.dMeta:SetPoint("TOPLEFT", ui.dTitle, "BOTTOMLEFT", 0, -4)
	ui.dMeta:SetWidth(INNER)
	ui.dMeta:SetJustifyH("LEFT")
	UI.SetColor(ui.dMeta, T.textMuted)
	ui.dDesc = detail:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	ui.dDesc:SetPoint("TOPLEFT", ui.dMeta, "BOTTOMLEFT", 0, -8)
	ui.dDesc:SetWidth(INNER)
	ui.dDesc:SetJustifyH("LEFT")

	local options = CreateFrame("Frame", nil, detail)
	options:SetSize(INNER, Polls.MAX_OPTIONS * 32)
	options:SetPoint("TOPLEFT", detail, "TOPLEFT", 16, -112)
	for i = 1, Polls.MAX_OPTIONS do
		ui.option[i] = buildOption(options, i)
	end

	ui.dTotal =
		detail:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	ui.dTotal:SetPoint("TOPLEFT", options, "BOTTOMLEFT", 0, -8)
	UI.SetColor(ui.dTotal, T.textMuted)
	ui.dVoters =
		detail:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	ui.dVoters:SetPoint("TOPLEFT", ui.dTotal, "BOTTOMLEFT", 0, -8)
	ui.dVoters:SetWidth(INNER)
	ui.dVoters:SetJustifyH("LEFT")
	ui.dVoters:SetJustifyV("TOP")
	UI.SetColor(ui.dVoters, T.textFaint)

	ui.dMessage =
		detail:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	ui.dMessage:SetPoint("BOTTOMLEFT", detail, "BOTTOMLEFT", 16, 52)
	ui.dMessage:SetWidth(INNER)
	ui.dMessage:SetJustifyH("LEFT")
	UI.SetColor(ui.dMessage, T.warning)

	ui.closeBtn = UI.MakeButton(detail, 110, PollsView.Close, 26)
	ui.closeBtn:SetPoint("BOTTOMLEFT", detail, "BOTTOMLEFT", 16, 16)
	ui.closeBtn:SetText("Close poll")
	ui.deleteBtn = UI.MakeButton(detail, 170, PollsView.Delete, 26)
	ui.deleteBtn:SetPoint("BOTTOMRIGHT", detail, "BOTTOMRIGHT", -16, 16)
end

function PollsView.OpenPoll(id)
	if not detail then
		buildDetail()
	end
	state.pollId, state.deleteAsked, state.message = id, nil, ""
	UI.OpenSidecar(detail)
	PollsView.PaintDetail()
end

------------------------------------------------------------------------
-- Create panel
------------------------------------------------------------------------

local function audienceItems()
	local items = { { text = "Everyone", value = Polls.EVERYONE } }
	for _, rank in ipairs(Polls.Ranks()) do
		items[#items + 1] = {
			text = Polls.RankName(rank) .. " and above",
			value = rank,
		}
	end
	return items
end

local function durationItems()
	local items = {}
	for i, d in ipairs(Polls.DURATIONS) do
		items[i] = { text = d.label, value = i }
	end
	return items
end

local function audienceLabel()
	for _, item in ipairs(audienceItems()) do
		if item.value == state.draft.maxRank then
			return item.text
		end
	end
	return "Everyone"
end

local function paintCreate()
	ui.create.duration:SetText(Polls.DURATIONS[state.draft.duration].label)
	ui.create.duration.selectedValue = state.draft.duration
	ui.create.audience:SetText(audienceLabel())
	ui.create.audience.selectedValue = state.draft.maxRank
	ui.create.message:SetText(state.createMessage)
end

-- Reads the form into a spec for Polls.Create.
function PollsView.ReadForm()
	local options = {}
	for i, box in ipairs(ui.create.options) do
		options[i] = box:GetText()
	end
	return {
		title = ui.create.title:GetText(),
		desc = ui.create.desc:GetText(),
		options = options,
		maxRank = state.draft.maxRank,
		duration = Polls.DURATIONS[state.draft.duration].secs,
	}
end

function PollsView.Create()
	local poll, err = Polls.Create(PollsView.ReadForm())
	if not poll then
		state.createMessage = err
		paintCreate()
		return nil
	end
	create:Hide()
	GL.Print("Poll sent to the guild: " .. poll.title)
	PollsView.OpenPoll(poll.id)
	return poll
end

local function field(parent, label, y)
	local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	fs:SetPoint("TOPLEFT", 16, y)
	fs:SetText(label)
	UI.SetColor(fs, T.textMuted)
	return fs
end

local function buildCreate()
	create = UI.MakePanel("GuildLedgerNewPoll", DETAIL_W, DETAIL_H)
	local c = ui.create
	local y = -16
	local head = create:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	head:SetPoint("TOPLEFT", 16, y)
	head:SetText("New poll")

	y = -52
	field(create, "Question", y)
	c.title = UI.MakeEditBox(create, INNER)
	c.title:SetMaxLetters(Polls.TITLE_MAX)
	c.title:SetPoint("TOPLEFT", 16, y - 16)

	y = -100
	field(create, "Details (optional)", y)
	c.desc = UI.MakeEditBox(create, INNER)
	c.desc:SetMaxLetters(Polls.DESC_MAX)
	c.desc:SetPoint("TOPLEFT", 16, y - 16)

	y = -148
	field(create, "Options (at least 2)", y)
	for i = 1, Polls.MAX_OPTIONS do
		local box = UI.MakeEditBox(create, INNER)
		box:SetMaxLetters(Polls.OPTION_MAX)
		box:SetPoint("TOPLEFT", 16, y - 16 - (i - 1) * 28)
		c.options[i] = box
	end

	y = -348
	field(create, "Open for", y)
	c.duration = UI.MakeDropdown(create, 150, durationItems, function(item)
		state.draft.duration = item.value
		paintCreate()
	end)
	c.duration:SetPoint("TOPLEFT", 16, y - 16)
	field(create, "Who can vote", y):SetPoint("TOPLEFT", 182, y)
	c.audience = UI.MakeDropdown(create, 174, audienceItems, function(item)
		state.draft.maxRank = item.value
		paintCreate()
	end)
	c.audience:SetPoint("TOPLEFT", 182, y - 16)

	c.message =
		create:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	c.message:SetPoint("BOTTOMLEFT", create, "BOTTOMLEFT", 16, 52)
	c.message:SetWidth(INNER)
	c.message:SetJustifyH("LEFT")
	UI.SetColor(c.message, T.warning)

	c.send = UI.MakeButton(create, 140, PollsView.Create, 26, "primary")
	c.send:SetPoint("BOTTOMLEFT", create, "BOTTOMLEFT", 16, 16)
	c.send:SetText("Send to guild")
end

function PollsView.OpenCreate()
	if not create then
		buildCreate()
	end
	local c = ui.create
	c.title:SetText("")
	c.desc:SetText("")
	for _, box in ipairs(c.options) do
		box:SetText("")
	end
	state.draft = { duration = 3, maxRank = Polls.EVERYONE }
	state.createMessage = ""
	UI.OpenSidecar(create)
	paintCreate()
end

------------------------------------------------------------------------
-- The tab
------------------------------------------------------------------------

local function buildRow(parent, index)
	local row = CreateFrame("Button", nil, parent)
	row:SetSize(UI.CONTENT_W, ROW_H)
	row:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -(index - 1) * ROW_H)
	if index % 2 == 0 then
		local stripe = row:CreateTexture(nil, "BACKGROUND")
		stripe:SetAllPoints()
		stripe:SetColorTexture(1, 1, 1, 0.04)
	end
	local function cell(col)
		local fs =
			row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		fs:SetPoint("LEFT", col.x, 0)
		fs:SetWidth(col.w)
		fs:SetJustifyH("LEFT")
		fs:SetWordWrap(false)
		return fs
	end
	row.title = cell(COLS[1])
	row.by = cell(COLS[2])
	row.ends = cell(COLS[3])
	row.you = cell(COLS[4])
	UI.SetColor(row.by, T.textMuted)
	row:SetScript("OnClick", function()
		if row.poll then
			PollsView.OpenPoll(row.poll.id)
		end
	end)
	row:Hide()
	return row
end

function PollsView.Build(parent)
	local panel = UI.ContentPanel(parent)

	ui.summary = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	ui.summary:SetPoint("TOPLEFT", panel, "TOPLEFT", 4, -4)
	ui.comm = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	ui.comm:SetPoint("TOPLEFT", ui.summary, "BOTTOMLEFT", 0, -4)

	ui.newBtn = UI.MakeButton(panel, 100, function()
		PollsView.OpenCreate()
	end, 24, "primary")
	ui.newBtn:SetPoint("TOPRIGHT", panel, "TOPRIGHT", 0, 0)
	ui.newBtn:SetText("New poll")
	ui.rankBtn = UI.MakeButton(panel, 150, function()
		Polls.CycleOfficerRank()
	end, 24)
	ui.rankBtn:SetPoint("RIGHT", ui.newBtn, "LEFT", -8, 0)

	for _, col in ipairs(COLS) do
		local h = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
		h:SetPoint("TOPLEFT", panel, "TOPLEFT", col.x, -44)
		h:SetText(col.label)
		UI.SetColor(h, T.textMuted)
	end

	local rows = CreateFrame("Frame", nil, panel)
	rows:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, -60)
	rows:SetSize(UI.CONTENT_W, VISIBLE * ROW_H)
	for i = 1, VISIBLE do
		ui.rows[i] = buildRow(rows, i)
	end
	ui.empty = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	ui.empty:SetPoint("TOPLEFT", rows, "TOPLEFT", 4, -6)
	ui.empty:SetText("No polls yet. Officers can start one with New poll.")
	UI.SetColor(ui.empty, T.textFaint)
	ui.hint = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	ui.hint:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 4, 0)
	UI.SetColor(ui.hint, T.textFaint)

	panel:EnableMouseWheel(true)
	panel:SetScript("OnMouseWheel", function(_, delta)
		state.offset = math.max(
			0,
			math.min(maxOffset(), state.offset - delta * WHEEL_STEP)
		)
		paintList()
	end)
	panel:SetScript("OnShow", refresh)

	Polls.Subscribe(function()
		if panel:IsShown() or (detail and detail:IsShown()) then
			refresh()
		end
	end)
	panel:Hide()
	return panel
end

function PollsView.Refresh()
	refresh()
end

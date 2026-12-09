-- Member profile panel: a floating panel beside the main window.
local _, GL = ...

local Profile = GL.Profile
local Alts = GL.Alts
local Changelog = GL.Changelog
local UI = GL.UI
local T = UI.TOKENS

local ProfileView = {}
GL.ProfileView = ProfileView

local WIDTH, HEIGHT = 300, 560
local INNER = 272
local TAG_COLS, TAG_W, TAG_H = 4, 66, 20

local frame
local current
local ui = { tagButtons = {} }
local rankConfirm = UI.MakeConfirm()
local rankMessage = ""
local CHANGE = { promote = "Promote", demote = "Demote" }

local function roster()
	return GL.RosterView and GL.RosterView.GetAll() or {}
end

local classColor = UI.ClassColor

------------------------------------------------------------------------
-- Painting
------------------------------------------------------------------------

local function paintTags(tags)
	for i = 1, Profile.MAX_TAGS do
		local b = ui.tagButtons[i]
		if tags[i] then
			b:SetText(tags[i])
			b.tag = tags[i]
			b:Show()
		else
			b.tag = nil
			b:Hide()
		end
	end
	ui.noTags:SetShown(#tags == 0)
end

-- What the Promote and Demote buttons may do for the open member:
-- { canPromote, canDemote, promoteTo, demoteTo, reason }.
function ProfileView.RankState()
	local state = { canPromote = false, canDemote = false }
	local entry = current and GL.db.members[current]
	if not entry or entry.left then
		state.reason = "This member is not in the guild."
		return state
	end
	if current == (UnitGUID and UnitGUID("player")) then
		state.reason = "You cannot change your own rank."
		return state
	end
	local list = roster()
	local mine = GL.Roster.RankOf(GL.Polls.MyGuid())
	local max = GL.Roster.MaxRankIndex(list)
	local up, upWhy =
		GL.Roster.RankChange(entry.rankIndex, mine, max, "promote")
	local down, downWhy =
		GL.Roster.RankChange(entry.rankIndex, mine, max, "demote")
	if up then
		state.canPromote, state.promoteTo = true, GL.Roster.RankName(up, list)
	end
	if down then
		state.canDemote, state.demoteTo = true, GL.Roster.RankName(down, list)
	end
	state.reason = (not up and upWhy) or (not down and downWhy) or nil
	if up and down then
		state.reason = nil
	end
	return state
end

function ProfileView.RankMessage()
	return rankMessage
end

-- The pending ask ran out: drop the prompt and the red buttons.
local function expireRank()
	rankMessage = ""
	if frame and frame:IsShown() then
		ProfileView.Refresh()
	end
end

function ProfileView.RankButtons()
	return ui.promoteBtn, ui.demoteBtn
end

-- Two clicks: the first asks, the second sends the change to the game.
function ProfileView.ChangeRank(direction)
	local state = ProfileView.RankState()
	local target = direction == "promote" and state.promoteTo or state.demoteTo
	local allowed = direction == "promote" and state.canPromote
		or state.canDemote
	local entry = current and GL.db.members[current]
	if not (entry and allowed) then
		rankMessage = state.reason or "That change is not possible."
	elseif rankConfirm:Ask(direction .. current, expireRank) then
		local ok, err = GL.Roster.ChangeRank(entry.name, direction)
		if ok then
			rankMessage = string.format(
				"%s sent: %s to %s. The roster updates in a moment.",
				CHANGE[direction],
				entry.name,
				target
			)
			if C_GuildInfo and C_GuildInfo.GuildRoster then
				pcall(C_GuildInfo.GuildRoster)
			elseif GuildRoster then
				pcall(GuildRoster)
			end
		else
			rankMessage = err
		end
	else
		rankMessage = string.format(
			"%s %s to %s? Click again within %d seconds to confirm.",
			CHANGE[direction],
			entry.name,
			target,
			rankConfirm.window
		)
	end
	if frame and frame:IsShown() then
		ProfileView.Refresh()
	end
end

local function paintRank()
	local state = ProfileView.RankState()
	local pending = current and rankConfirm:Pending("promote" .. current)
	UI.PaintConfirmButton(
		ui.promoteBtn,
		pending,
		state.promoteTo and ("Promote: " .. state.promoteTo) or "Promote",
		"Confirm: " .. tostring(state.promoteTo)
	)
	pending = current and rankConfirm:Pending("demote" .. current)
	UI.PaintConfirmButton(
		ui.demoteBtn,
		pending,
		state.demoteTo and ("Demote: " .. state.demoteTo) or "Demote",
		"Confirm: " .. tostring(state.demoteTo)
	)
	UI.SetDisabledReason(ui.promoteBtn, state.reason)
	UI.SetDisabledReason(ui.demoteBtn, state.reason)
	if state.canPromote then
		ui.promoteBtn:Enable()
	else
		ui.promoteBtn:Disable()
	end
	if state.canDemote then
		ui.demoteBtn:Enable()
	else
		ui.demoteBtn:Disable()
	end
	ui.rankMsg:SetText(
		rankMessage ~= "" and rankMessage or (state.reason or "")
	)
end

local function refresh()
	if not (frame and current) then
		return
	end
	local model = Profile.Build(current, roster())
	if not model then
		frame:Hide()
		return
	end
	local lines = Profile.Lines(model)
	ui.title:SetText(model.name)
	ui.title:SetTextColor(classColor(model.classFile))
	ui.subtitle:SetText(lines.subtitle)
	ui.status:SetText(lines.status)
	ui.joined:SetText(lines.joined)
	ui.away:SetText(lines.away)
	ui.alts:SetText(lines.alts)
	ui.history:SetText(table.concat(lines.history, "\n"))
	ui.notes:SetText(table.concat(lines.notes, "\n"))
	paintTags(model.tags)
	-- Do not overwrite what is being typed.
	if not ui.noteBox:HasFocus() then
		ui.noteBox:SetText(model.localNote)
	end
	paintRank()
	ui.unlinkBtn:SetShown(model.mainName ~= nil)
	UI.SetDisabledReason(ui.linkBtn, "This member is not in the roster.")
	if model.inRoster then
		ui.linkBtn:Enable()
	else
		ui.linkBtn:Disable()
	end
end

function ProfileView.Refresh()
	if frame and frame:IsShown() then
		refresh()
	end
end

------------------------------------------------------------------------
-- Building the frame
------------------------------------------------------------------------

local function addTagFromBox()
	local ok, result = Profile.AddTag(current, ui.tagBox:GetText())
	if ok then
		ui.tagBox:SetText("")
	elseif result == "limit" then
		GL.Print("a member can have at most " .. Profile.MAX_TAGS .. " tags.")
	elseif result == "duplicate" then
		GL.Print("that tag is already on this member.")
	end
	ui.tagBox:ClearFocus()
end

local function build()
	frame = UI.MakePanel("GuildLedgerProfile", WIDTH, HEIGHT)

	local last
	local function stack(fs, gap)
		if last then
			fs:SetPoint("TOPLEFT", last, "BOTTOMLEFT", 0, -(gap or 6))
		else
			fs:SetPoint("TOPLEFT", frame, "TOPLEFT", 14, -14)
		end
		fs:SetWidth(INNER)
		fs:SetJustifyH("LEFT")
		last = fs
		return fs
	end
	local function text(font, gap, rgb)
		local fs = frame:CreateFontString(nil, "OVERLAY", font)
		stack(fs, gap)
		if rgb then
			fs:SetTextColor(rgb[1], rgb[2], rgb[3])
		end
		return fs
	end

	ui.title = text("GameFontNormalLarge")
	ui.subtitle = text("GameFontHighlight", 2)
	ui.status = text("GameFontHighlightSmall", 6, T.success)
	ui.joined = text("GameFontHighlightSmall", 2, T.textMuted)
	ui.away = text("GameFontHighlightSmall", 2, T.warning)
	ui.alts = text("GameFontHighlight", 10, T.info)

	local function heading(label, gap)
		text("GameFontNormalSmall", gap):SetText(label)
	end

	heading("Rank history", 12)
	ui.history = text("GameFontHighlightSmall", 4)

	heading("Guild notes", 10)
	ui.notes = text("GameFontHighlightSmall", 4, T.text)

	heading("Tags (click a tag to remove it)", 10)
	local tagArea = CreateFrame("Frame", nil, frame)
	tagArea:SetSize(INNER, TAG_H * 2 + 2)
	tagArea:SetPoint("TOPLEFT", last, "BOTTOMLEFT", 0, -4)
	for i = 1, Profile.MAX_TAGS do
		local b = UI.MakeButton(tagArea, TAG_W, function(self)
			if self.tag then
				Profile.RemoveTag(current, self.tag)
			end
		end, TAG_H)
		local col, row = (i - 1) % TAG_COLS, math.floor((i - 1) / TAG_COLS)
		b:SetPoint(
			"TOPLEFT",
			tagArea,
			"TOPLEFT",
			col * (TAG_W + 2),
			-row * (TAG_H + 2)
		)
		b:Hide()
		ui.tagButtons[i] = b
	end
	ui.noTags =
		tagArea:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	ui.noTags:SetPoint("TOPLEFT", 2, -4)
	ui.noTags:SetText("No tags yet")
	UI.SetColor(ui.noTags, T.textHint)

	ui.tagBox = UI.MakeEditBox(frame, 180)
	ui.tagBox:SetPoint("TOPLEFT", tagArea, "BOTTOMLEFT", 0, -6)
	ui.tagBox:SetMaxLetters(Profile.MAX_TAG_LEN)
	ui.tagBox:SetScript("OnEnterPressed", addTagFromBox)
	ui.tagBox:SetScript("OnEscapePressed", function(self)
		self:ClearFocus()
	end)
	local addBtn = UI.MakeButton(frame, 80, addTagFromBox)
	addBtn:SetText("Add tag")
	addBtn:SetPoint("LEFT", ui.tagBox, "RIGHT", 8, 0)

	local noteLabel =
		frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	noteLabel:SetPoint("TOPLEFT", ui.tagBox, "BOTTOMLEFT", 0, -12)
	noteLabel:SetText("My notes (saved in this addon only)")
	ui.noteBox = UI.MakeTextArea(frame, INNER, 80)
	ui.noteBox:SetPoint("TOPLEFT", noteLabel, "BOTTOMLEFT", 0, -4)
	ui.noteBox:SetMaxLetters(Profile.MAX_NOTE)
	ui.noteBox:SetScript("OnTextChanged", function(self, userInput)
		if userInput and current then
			Profile.SetNote(current, self:GetText())
		end
	end)

	ui.linkBtn = UI.MakeButton(frame, 130, function()
		local model = Profile.Build(current, roster())
		if model then
			GL.AltsView.OpenPicker(
				{ guid = model.guid, name = model.name },
				roster()
			)
		end
	end)
	ui.linkBtn:SetText("Link as alt of...")
	ui.linkBtn:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 14, 14)
	ui.promoteBtn = UI.MakeButton(frame, 134, function()
		ProfileView.ChangeRank("promote")
	end)
	ui.promoteBtn:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 14, 74)
	ui.demoteBtn = UI.MakeButton(frame, 134, function()
		ProfileView.ChangeRank("demote")
	end)
	ui.demoteBtn:SetPoint("LEFT", ui.promoteBtn, "RIGHT", 4, 0)
	ui.rankMsg =
		frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	ui.rankMsg:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 14, 102)
	ui.rankMsg:SetWidth(INNER)
	ui.rankMsg:SetJustifyH("LEFT")
	ui.rankMsg:SetJustifyV("BOTTOM")
	UI.SetColor(ui.rankMsg, T.textMuted)
	ui.awayBtn = UI.MakeButton(frame, 80, function()
		local model = Profile.Build(current, roster())
		if model then
			GL.AbsenceView.Open(model.guid, model.name)
		end
	end)
	ui.awayBtn:SetText("Away...")
	ui.awayBtn:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 14, 44)
	ui.attendBtn = UI.MakeButton(frame, 90, ProfileView.ShowAttendance)
	ui.attendBtn:SetText("Attendance")
	ui.attendBtn:SetPoint("LEFT", ui.awayBtn, "RIGHT", 6, 0)
	ui.altsBtn = UI.MakeButton(frame, 54, ProfileView.ShowAlts)
	ui.altsBtn:SetText("Alts")
	ui.altsBtn:SetPoint("LEFT", ui.attendBtn, "RIGHT", 6, 0)
	ui.unlinkBtn = UI.MakeButton(frame, 110, function()
		Alts.Unlink(current)
	end)
	ui.unlinkBtn:SetText("Unlink alt")
	ui.unlinkBtn:SetPoint("LEFT", ui.linkBtn, "RIGHT", 6, 0)

	-- Stay in step with the data behind it.
	Alts.Subscribe(ProfileView.Refresh)
	Changelog.Subscribe(ProfileView.Refresh)
	Profile.Subscribe(ProfileView.Refresh)
end

------------------------------------------------------------------------
-- Public actions
------------------------------------------------------------------------

-- Cross-links: open the Attendance or Alts tab on the open member.
function ProfileView.ShowAttendance()
	if current then
		GL.Window.OpenTab("raids")
		GL.AttendanceView.FocusMember(current)
	end
end

function ProfileView.ShowAlts()
	if current then
		GL.Window.OpenTab("alts")
		GL.AltsView.FocusMember(current)
	end
end

function ProfileView.Open(guid)
	if not frame then
		build()
	end
	if guid ~= current then
		rankMessage = ""
		rankConfirm:Reset()
	end
	current = guid
	UI.OpenSidecar(frame)
	refresh()
end

function ProfileView.Close()
	if frame then
		frame:Hide()
	end
end

function ProfileView.Current()
	if frame and frame:IsShown() then
		return current
	end
	return nil
end

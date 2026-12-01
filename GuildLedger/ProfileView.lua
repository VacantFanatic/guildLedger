-- Member profile panel: a floating panel beside the main window.
local _, GL = ...

local Profile = GL.Profile
local Alts = GL.Alts
local Changelog = GL.Changelog
local UI = GL.UI

local ProfileView = {}
GL.ProfileView = ProfileView

local WIDTH, HEIGHT = 300, 560
local INNER = 272
local TAG_COLS, TAG_W, TAG_H = 4, 66, 20

local frame
local current
local ui = { tagButtons = {} }

local function roster()
	return GL.RosterView and GL.RosterView.GetAll() or {}
end

local function classColor(classFile)
	local colors = RAID_CLASS_COLORS
	local c = colors and classFile and colors[classFile]
	if c then
		return c.r, c.g, c.b
	end
	return 1, 1, 1
end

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
	ui.alts:SetText(lines.alts)
	ui.history:SetText(table.concat(lines.history, "\n"))
	ui.notes:SetText(table.concat(lines.notes, "\n"))
	paintTags(model.tags)
	-- Do not overwrite what is being typed.
	if not ui.noteBox:HasFocus() then
		ui.noteBox:SetText(model.localNote)
	end
	ui.unlinkBtn:SetShown(model.mainName ~= nil)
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
	frame = CreateFrame("Frame", "GuildLedgerProfile", UIParent)
	frame:SetSize(WIDTH, HEIGHT)
	frame:SetFrameStrata("DIALOG")
	frame:SetClampedToScreen(true)
	frame:SetMovable(true)
	frame:EnableMouse(true)
	frame:RegisterForDrag("LeftButton")
	frame:SetScript("OnDragStart", frame.StartMoving)
	frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
	local bg = frame:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints()
	bg:SetColorTexture(0.05, 0.05, 0.08, 0.96)

	local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
	close:SetPoint("TOPRIGHT", -2, -2)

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
	ui.status = text("GameFontHighlightSmall", 6, { 0.7, 0.9, 0.7 })
	ui.joined = text("GameFontHighlightSmall", 2, { 0.7, 0.7, 0.7 })
	ui.alts = text("GameFontHighlight", 10, { 0.6, 0.8, 1 })

	local function heading(label, gap)
		text("GameFontNormalSmall", gap):SetText(label)
	end

	heading("Rank history", 12)
	ui.history = text("GameFontHighlightSmall", 4)

	heading("Guild notes", 10)
	ui.notes = text("GameFontHighlightSmall", 4, { 0.9, 0.9, 0.6 })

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
	ui.noTags:SetTextColor(0.5, 0.5, 0.5)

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
	ui.unlinkBtn = UI.MakeButton(frame, 110, function()
		Alts.Unlink(current)
	end)
	ui.unlinkBtn:SetText("Unlink alt")
	ui.unlinkBtn:SetPoint("LEFT", ui.linkBtn, "RIGHT", 6, 0)

	tinsert(UISpecialFrames, "GuildLedgerProfile")
	frame:Hide()

	-- Stay in step with the data behind it.
	Alts.Subscribe(ProfileView.Refresh)
	Changelog.Subscribe(ProfileView.Refresh)
	Profile.Subscribe(ProfileView.Refresh)
end

------------------------------------------------------------------------
-- Public actions
------------------------------------------------------------------------

function ProfileView.Open(guid)
	if not frame then
		build()
	end
	current = guid
	if not frame:IsShown() then
		frame:ClearAllPoints()
		local window = _G["GuildLedgerWindow"]
		if window and window:IsShown() then
			frame:SetPoint("TOPLEFT", window, "TOPRIGHT", 6, 0)
		else
			frame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
		end
	end
	frame:Show()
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

-- RunSettingsTests
local ns, check, frames, Frame = ...

function RunSettingsTests()
	local St = ns.Settings
	local sv = ns.SettingsView
	local db = GuildLedgerDB
	check(
		db.settings.textScale == 1 and db.settings.font == "default",
		"defaults"
	)

	-- a fake text object and a small frame tree
	local function text(size, face)
		local o = { face = face or "A.ttf", size = size, flags = "" }
		function o:GetFont()
			return self.face, self.size, self.flags
		end
		function o:SetFont(f, sz, fl)
			if f == "bad.ttf" then
				return false
			end
			self.face, self.size, self.flags = f, sz, fl
			return true
		end
		return o
	end
	local function node(regions, children)
		local n = { regions = regions, children = children }
		function n:GetRegions()
			return table.unpack(self.regions)
		end
		function n:GetChildren()
			return table.unpack(self.children)
		end
		return n
	end
	local body, head, inner = text(12), text(16), text(10)
	local box = text(12)
	local childNode = node({ inner }, {})
	childNode.GetFont, childNode.SetFont = box.GetFont, box.SetFont
	childNode.face, childNode.size, childNode.flags = "A.ttf", 12, ""
	local root = node({ body, head }, { childNode })
	root.children[2] = root -- a loop must not hang the walk
	ns.UI.ApplyFonts(root, nil, 1.5, 1)
	check(
		body.size == 18 and inner.size == 15,
		"text scales by the text factor"
	)
	check(head.size == 16, "headings use the heading factor")
	check(childNode.size == 18, "an edit box itself is scaled too")
	ns.UI.ApplyFonts(root, nil, 1.5, 1)
	check(body.size == 18, "applying twice does not compound")
	ns.UI.ApplyFonts(root, nil, 1, 1.25)
	check(body.size == 12 and head.size == 20, "scales start from the original")
	ns.UI.ApplyFonts(root, "B.ttf", 1, 1)
	check(body.face == "B.ttf" and inner.face == "B.ttf", "face changes")
	ns.UI.ApplyFonts(root, "bad.ttf", 2, 1)
	check(
		body.face == "A.ttf" and body.size == 24,
		"a face the game rejects falls back to the original"
	)
	ns.UI.ApplyFonts(root, nil, 1, 1)

	-- clamping and storing
	check(St.Clamp(5) == 1.3, "scale upper limit")
	check(St.Clamp(0.1) == 0.8, "scale lower limit")
	check(St.Clamp("x") == 1, "scale falls back to 1")
	check(math.abs(St.Clamp(1.12) - 1.1) < 1e-9, "scale snaps to steps")
	local notified = 0
	St.Subscribe(function()
		notified = notified + 1
	end)
	check(St.SetScale("textScale", 1.2), "scale set")
	check(
		math.abs(db.settings.textScale - 1.2) < 1e-9 and notified == 1,
		"scale stored and announced"
	)
	check(not St.SetScale("font", 1), "font is not a scale")
	check(not St.SetScale("nope", 1), "unknown setting refused")
	St.SetScale("windowScale", 1.1)
	local scaled
	for _, p in ipairs(ns.UI.Panels()) do
		scaled = scaled or p.scale
	end
	check(scaled ~= nil or #ns.UI.Panels() == 0, "panels are scaled")

	-- fonts
	local accept = function(path)
		return path ~= "Fonts\\skurri.ttf"
	end
	UIParent.CreateFontString = function()
		return {
			SetFont = function(_, path)
				return accept(path)
			end,
		}
	end
	check(St.SetFont("arial") and db.settings.font == "arial", "font set")
	local ok, err = St.SetFont("skurri")
	check(
		not ok
			and err:find("not available", 1, true)
			and db.settings.font == "arial",
		"a font the game cannot load is refused"
	)
	check(not St.SetFont("nope"), "unknown font refused")
	check(
		St.SetFont("default") and db.settings.font == "default",
		"default font"
	)
	check(St.ValidFileName("My Font-2.ttf"), "plain file name is valid")
	check(St.ValidFileName("a.OTF"), "otf is valid")
	check(not St.ValidFileName("..\\x.ttf"), "folders are refused")
	check(not St.ValidFileName("a/b.ttf"), "slashes are refused")
	check(not St.ValidFileName("font.exe"), "other types are refused")
	check(not St.ValidFileName(""), "empty name is refused")
	local cok, cerr = St.SetCustomFont("nope.exe")
	check(
		not cok and cerr:find("file name", 1, true),
		"bad custom name explained"
	)
	check(St.SetFont("custom") == false, "custom font needs a file first")
	accept = function(path)
		return path == St.ADDON_FONTS .. "mine.ttf"
	end
	local missing = St.SetCustomFont("absent.ttf")
	check(not missing and db.settings.customFont == "", "missing file not kept")
	check(St.SetCustomFont(" mine.ttf "), "custom font loads")
	check(
		db.settings.font == "custom" and db.settings.customFont == "mine.ttf",
		"custom font stored"
	)
	check(
		St.FontInfo("custom").path == St.ADDON_FONTS .. "mine.ttf",
		"custom font path"
	)
	check(St.SetFont("default"), "back to default")
	UIParent.CreateFontString = nil

	-- edit boxes follow the chosen face and size (issue 33)
	local eb = ns.UI.MakeEditBox(UIParent, 100)
	check(
		eb:GetFont() == "Fonts\\FRIZQT__.TTF",
		"edit box starts on the default face"
	)
	accept = function()
		return true
	end
	UIParent.CreateFontString = function()
		return {
			SetFont = function()
				return true
			end,
		}
	end
	St.SetFont("arial")
	St.SetScale("textScale", 1.2)
	St.ApplyTo(eb)
	local face, size = eb:GetFont()
	check(face == "Fonts\\ARIALN.TTF", "edit box changes face with the setting")
	check(size == 14, "edit box scales with the text size")
	local late = ns.UI.MakeTextArea(UIParent, 100, 100)
	face, size = late:GetFont()
	check(
		face == "Fonts\\ARIALN.TTF" and size == 14,
		"an edit box made after the change uses the chosen font"
	)
	St.SetFont("default")
	St.SetScale("textScale", 1)
	St.ApplyTo(eb)
	check(
		eb:GetFont() == "Fonts\\FRIZQT__.TTF",
		"default keeps the original face"
	)
	UIParent.CreateFontString = nil

	St.Reset()
	check(
		db.settings.textScale == 1 and db.settings.windowScale == 1,
		"reset restores the defaults"
	)

	-- the panel
	sv.Open()
	check(GuildLedgerSettings.shown == true, "panel opens")
	local function button(label)
		for _, f in ipairs(frames) do
			local text = tostring(f.text)
			if
				(text == label or text:sub(1, #label + 2) == label .. ": ")
				and f.scripts.OnClick
			then
				return f
			end
		end
	end
	local rem = ns.Schedule.ReminderEnabled("h1")
	button("1h before").scripts.OnClick(button("1h before"))
	check(ns.Schedule.ReminderEnabled("h1") ~= rem, "reminder chip toggles")
	local auto = ns.Attendance.Settings().auto
	button("Record automatically").scripts.OnClick()
	check(ns.Attendance.Settings().auto ~= auto, "auto-record toggles")
	local locked = db.launcher.locked
	button("Locked").scripts.OnClick()
	check(db.launcher.locked ~= locked, "lock toggles")
	local size = ns.Roles.Settings().size
	for _, f in ipairs(frames) do
		if f.text and tostring(f.text):find("^Group of") then
			f.scripts.OnClick()
		end
	end
	check(ns.Roles.Settings().size ~= size, "group size cycles")
	button("Reset appearance").scripts.OnClick()
	check(db.settings.textScale == 1, "reset appearance button")
	GuildLedgerSettings:Hide()
	SlashCmdList["GUILDLEDGER"]("settings")
	check(GuildLedgerSettings.shown == true, "/gl settings opens the panel")
	SlashCmdList["GUILDLEDGER"]("settings")
	check(GuildLedgerSettings.shown == false, "/gl settings again closes it")
end
RunSettingsTests()

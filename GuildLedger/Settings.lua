-- Appearance settings: the font and the sizes. Everything else the settings
-- panel shows belongs to its own module. Stored in GuildLedgerDB.settings.
local _, GL = ...

local UI = GL.UI
local Settings = {}
GL.Settings = Settings

-- The game cannot read fonts installed on the computer, only files inside
-- its own folders. These ship with the addon; "Your own file" loads any
-- .ttf you drop into GuildLedger\\Fonts.
local ADDON_FONTS = "Interface\\AddOns\\GuildLedger\\Fonts\\"
Settings.ADDON_FONTS = ADDON_FONTS

Settings.MIN_SCALE, Settings.MAX_SCALE, Settings.STEP = 0.8, 1.3, 0.05

Settings.DEFAULTS = {
	font = "default",
	textScale = 1,
	headingScale = 1,
	windowScale = 1,
	customFont = "",
	opacity = 1,
	shiftToMove = false,
	reduceMotion = false,
	shareRecipes = true,
	shareHistory = true,
	requestSound = true,
	look = "horde",
}

-- path nil keeps the face each text already has.
Settings.FONTS = {
	{ key = "default", label = "Game default" },
	{ key = "friz", label = "Friz Quadrata", path = "Fonts\\FRIZQT__.TTF" },
	{ key = "arial", label = "Arial Narrow", path = "Fonts\\ARIALN.TTF" },
	{ key = "skurri", label = "Skurri", path = "Fonts\\skurri.ttf" },
	{ key = "morpheus", label = "Morpheus", path = "Fonts\\MORPHEUS.ttf" },
	{
		key = "fira",
		label = "Fira Sans (bundled)",
		path = ADDON_FONTS .. "FiraSans-Regular.ttf",
	},
	{
		key = "lato",
		label = "Lato (bundled)",
		path = ADDON_FONTS .. "Lato-Regular.ttf",
	},
	{
		key = "ptsans",
		label = "PT Sans (bundled)",
		path = ADDON_FONTS .. "PTSans-Regular.ttf",
	},
	{
		key = "mono",
		label = "DejaVu Sans Mono (bundled)",
		path = ADDON_FONTS .. "DejaVuSansMono.ttf",
	},
	{ key = "custom", label = "Your own file", custom = true },
}

local events = GL.Util.Events()
local probe

local function store()
	return GL.db.settings
end

local fire = events.fire

-- Register a function that runs when a setting changes.
Settings.Subscribe = events.Subscribe

function Settings.Get()
	return store()
end

local function clamp(value)
	value = tonumber(value) or 1
	value = math.max(Settings.MIN_SCALE, math.min(Settings.MAX_SCALE, value))
	return math.floor(value / Settings.STEP + 0.5) * Settings.STEP
end
Settings.Clamp = clamp

-- A bare file name ending in .ttf or .otf; no folders.
function Settings.ValidFileName(name)
	name = tostring(name or "")
	return #name <= 60
		and name:match("^[%w][%w%._%- ]*%.[tToO][tTfF][fF]$") ~= nil
end

function Settings.FontInfo(key)
	for _, f in ipairs(Settings.FONTS) do
		if f.key == key then
			if f.custom then
				local name = store().customFont
				local path = Settings.ValidFileName(name)
						and (ADDON_FONTS .. name)
					or nil
				return {
					key = f.key,
					label = f.label,
					path = path,
					custom = true,
				}
			end
			return f
		end
	end
	return Settings.FONTS[1]
end

-- Makes every window and panel match the settings.
function Settings.ApplyTo(frame)
	local s = store()
	UI.ApplyFonts(
		frame,
		Settings.FontInfo(s.font).path,
		s.textScale,
		s.headingScale
	)
end

function Settings.Apply()
	local s = store()
	for _, panel in ipairs(UI.Panels()) do
		Settings.ApplyTo(panel)
		panel:SetScale(s.windowScale)
	end
	Settings.ApplyOpacity()
end

Settings.MIN_OPACITY = 0.15

-- The window ground's opacity; text and borders stay solid.
function Settings.Opacity()
	return (GL.db and GL.db.settings and GL.db.settings.opacity) or 1
end

function Settings.ApplyOpacity()
	local a = Settings.Opacity()
	for texture in pairs(UI.grounds) do
		texture:SetAlpha(a)
	end
end

-- 15% to 100% in 5% steps.
function Settings.SetOpacity(value)
	value = tonumber(value) or 1
	value = math.max(Settings.MIN_OPACITY, math.min(1, value))
	store().opacity = math.floor(value * 20 + 0.5) / 20
	Settings.Apply()
	fire()
	return true
end

function Settings.SetShiftToMove(on)
	store().shiftToMove = on and true or false
	fire()
end

-- May a drag start? Always, unless windows move only with Shift held.
function Settings.CanDrag(shiftDown)
	return not store().shiftToMove or shiftDown == true
end

-- Sets one of textScale, headingScale or windowScale.
function Settings.SetScale(key, value)
	if Settings.DEFAULTS[key] == nil or key == "font" then
		return false
	end
	store()[key] = clamp(value)
	Settings.Apply()
	fire()
	return true
end

-- Picks a font by key. A face the game cannot load is refused.
function Settings.SetFont(key)
	local info = Settings.FontInfo(key)
	if info.key ~= key then
		return false, "Unknown font."
	end
	if info.custom and not info.path then
		return false, "Type the name of a .ttf file in GuildLedger\\Fonts."
	end
	if info.path then
		probe = probe or UIParent:CreateFontString()
		if not probe:SetFont(info.path, 12, "") then
			return false, info.label .. " is not available in this game."
		end
	end
	store().font = key
	Settings.Apply()
	fire()
	return true
end

-- Remembers the file name and switches to it when it loads.
function Settings.SetCustomFont(name)
	name = tostring(name or ""):match("^%s*(.-)%s*$")
	if not Settings.ValidFileName(name) then
		return false, "Use just a file name ending in .ttf, with no folders."
	end
	local previous = store().customFont
	store().customFont = name
	local ok = Settings.SetFont("custom")
	if not ok then
		store().customFont = previous
		return false, name .. " was not found in GuildLedger\\Fonts."
	end
	return true
end

function Settings.Reset()
	local s = store()
	for k, v in pairs(Settings.DEFAULTS) do
		s[k] = v
	end
	Settings.Apply()
	fire()
end

function Settings.SetRequestSound(on)
	store().requestSound = on and true or false
	fire()
end

function Settings.SetShareRecipes(on)
	store().shareRecipes = on and true or false
	fire()
end

function Settings.SetShareHistory(on)
	store().shareHistory = on and true or false
	fire()
end

function Settings.SetReduceMotion(on)
	store().reduceMotion = on and true or false
	fire()
end

-- The colour looks (UI.LOOKS). A new look reaches windows built after it is
-- chosen; open windows change at the next /reload.
Settings.LOOKS = {
	{ key = "horde", label = "Horde" },
	{ key = "pixel", label = "Pixel" },
	{ key = "dark", label = "Dark" },
	{ key = "contrast", label = "High contrast" },
	{ key = "slate", label = "Slate" },
}

function Settings.SetLook(key)
	for _, look in ipairs(Settings.LOOKS) do
		if look.key == key then
			store().look = key
			UI.ApplyLook(key)
			fire()
			return true
		end
	end
	return false
end

function Settings.CycleLook()
	local current = store().look
	for i, look in ipairs(Settings.LOOKS) do
		if look.key == current then
			return Settings.SetLook(Settings.LOOKS[i % #Settings.LOOKS + 1].key)
		end
	end
	return Settings.SetLook(Settings.LOOKS[1].key)
end

function Settings.LookLabel(key)
	for _, look in ipairs(Settings.LOOKS) do
		if look.key == key then
			return look.label
		end
	end
	return Settings.LOOKS[1].label
end

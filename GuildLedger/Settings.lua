-- Appearance settings: the font and the sizes. Everything else the settings
-- panel shows belongs to its own module. Stored in GuildLedgerDB.settings.
local _, GL = ...

local UI = GL.UI
local Settings = {}
GL.Settings = Settings

Settings.MIN_SCALE, Settings.MAX_SCALE, Settings.STEP = 0.8, 1.3, 0.05

Settings.DEFAULTS = {
	font = "default",
	textScale = 1,
	headingScale = 1,
	windowScale = 1,
}

-- path nil keeps the face each text already has.
Settings.FONTS = {
	{ key = "default", label = "Game default" },
	{ key = "friz", label = "Friz Quadrata", path = "Fonts\\FRIZQT__.TTF" },
	{ key = "arial", label = "Arial Narrow", path = "Fonts\\ARIALN.TTF" },
	{ key = "skurri", label = "Skurri", path = "Fonts\\skurri.ttf" },
	{ key = "morpheus", label = "Morpheus", path = "Fonts\\MORPHEUS.ttf" },
}

local listeners = {}
local probe

local function store()
	return GL.db.settings
end

local function fire()
	for _, fn in ipairs(listeners) do
		fn()
	end
end

-- Register a function that runs when a setting changes.
function Settings.Subscribe(fn)
	listeners[#listeners + 1] = fn
end

function Settings.Get()
	return store()
end

local function clamp(value)
	value = tonumber(value) or 1
	value = math.max(Settings.MIN_SCALE, math.min(Settings.MAX_SCALE, value))
	return math.floor(value / Settings.STEP + 0.5) * Settings.STEP
end
Settings.Clamp = clamp

function Settings.FontInfo(key)
	for _, f in ipairs(Settings.FONTS) do
		if f.key == key then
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
	if info.path then
		probe = probe or UIParent:CreateFontString()
		if probe:SetFont(info.path, 12, "") == false then
			return false, info.label .. " is not available in this game."
		end
	end
	store().font = key
	Settings.Apply()
	fire()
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

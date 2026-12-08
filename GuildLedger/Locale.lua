-- Interface strings. Views read L["English text"]; a string with no
-- translation reads as itself. A language is a table registered under the
-- game's locale code (Locale.Register("deDE", { Welcome = "Willkommen" })).
local _, GL = ...

local Locale = {}
GL.Locale = Locale

local L = setmetatable({}, {
	__index = function(_, key)
		return key
	end,
})
GL.L = L

local languages = {}

function Locale.Register(code, strings)
	languages[code] = strings
end

-- Loads the strings of `code` into L; an unknown code leaves English.
function Locale.Use(code)
	for key in pairs(L) do
		rawset(L, key, nil)
	end
	for key, value in pairs(languages[code] or {}) do
		rawset(L, key, value)
	end
end

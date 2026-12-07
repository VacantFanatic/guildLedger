-- Small helpers shared by every module. No game calls in here, so the
-- tests can run them directly.
local _, GL = ...

local Util = {}
GL.Util = Util

-- The text without leading and trailing spaces; nil becomes "".
function Util.trim(text)
	return (tostring(text or ""):gsub("^%s+", ""):gsub("%s+$", ""))
end

-- The value after `value` in a list, wrapping to the first; the first
-- when `value` is not in the list.
function Util.nextIn(list, value)
	for i, v in ipairs(list) do
		if v == value then
			return list[i % #list + 1]
		end
	end
	return list[1]
end

function Util.clamp(value, low, high)
	return math.max(low, math.min(high, value))
end

-- "1 raid", "2 raids".
function Util.plural(n, word)
	return n .. " " .. word .. (n == 1 and "" or "s")
end

-- A listener list: events.Subscribe(fn) adds one, events.fire() calls them.
-- A module keeps `events` private and exposes Subscribe.
-- "just now", "5 min ago", "3 h ago", "2 d ago" for an age in seconds.
function Util.Ago(seconds)
	if seconds < 60 then
		return "just now"
	elseif seconds < 3600 then
		return math.floor(seconds / 60) .. " min ago"
	elseif seconds < 86400 then
		return math.floor(seconds / 3600) .. " h ago"
	end
	return math.floor(seconds / 86400) .. " d ago"
end

function Util.Events()
	local listeners = {}
	return {
		Subscribe = function(fn)
			listeners[#listeners + 1] = fn
		end,
		fire = function()
			for _, fn in ipairs(listeners) do
				fn()
			end
		end,
	}
end

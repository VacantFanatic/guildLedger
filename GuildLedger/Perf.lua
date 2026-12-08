-- Performance probe: /gl perf on, play a while, /gl perf to read it. While
-- it is off a wrapped function costs one check and nothing is recorded.
local _, GL = ...

local Perf = {}
GL.Perf = Perf

local on = false
local records = {}
local clock = function()
	return debugprofilestop and debugprofilestop() or GetTime() * 1000
end

function Perf.SetClock(fn)
	clock = fn
end

function Perf.Enable(value)
	on = value and true or false
end

function Perf.Enabled()
	return on
end

function Perf.Reset()
	records = {}
end

-- Returns a function that behaves like fn and, while the probe is on,
-- records how long each call took under `name`.
function Perf.Wrap(name, fn)
	return function(...)
		if not on then
			return fn(...)
		end
		local start = clock()
		local function done(...)
			local ms = clock() - start
			local r = records[name] or { calls = 0, total = 0, max = 0 }
			records[name] = r
			r.calls = r.calls + 1
			r.total = r.total + ms
			r.max = math.max(r.max, ms)
			return ...
		end
		return done(fn(...))
	end
end

-- A header line, then one line per function, slowest total first.
function Perf.Lines()
	local names = {}
	for name in pairs(records) do
		names[#names + 1] = name
	end
	table.sort(names, function(a, b)
		return records[a].total > records[b].total
	end)
	local out = { on and "Performance probe: on" or "Performance probe: off" }
	for _, name in ipairs(names) do
		local r = records[name]
		out[#out + 1] = string.format(
			"%s: %d calls, %.1f ms total, max %.1f ms",
			name,
			r.calls,
			r.total,
			r.max
		)
	end
	return out
end

-- Short opacity fades. One hidden frame runs the only OnUpdate, and only
-- while a fade is moving. With "Reduce motion" on, a fade jumps to its end.
local _, GL = ...

local Anim = {}
GL.Anim = Anim

Anim.FAST = 0.12

local running = {}
local count = 0
local driver

local function reduced()
	return GL.db and GL.db.settings and GL.db.settings.reduceMotion
end

function Anim.Active()
	return count
end

local function stop(obj)
	if running[obj] then
		running[obj] = nil
		count = count - 1
	end
end

-- Moves every fade forward by dt seconds.
function Anim.Update(dt)
	for obj, f in pairs(running) do
		f.t = f.t + dt
		local p = math.min(1, f.t / f.dur)
		-- ease out: quick to start, soft to land
		local eased = 1 - (1 - p) * (1 - p) * (1 - p)
		obj:SetAlpha(f.from + (f.to - f.from) * eased)
		if p >= 1 then
			stop(obj)
		end
	end
	if count == 0 and driver then
		driver:SetScript("OnUpdate", nil)
	end
end

-- Fades obj's opacity from `from` to `to` over `dur` seconds, replacing any
-- fade it already has.
function Anim.Fade(obj, from, to, dur)
	stop(obj)
	if reduced() or not dur or dur <= 0 then
		obj:SetAlpha(to)
		return
	end
	obj:SetAlpha(from)
	running[obj] = { from = from, to = to, dur = dur, t = 0 }
	count = count + 1
	driver = driver or CreateFrame("Frame")
	driver:SetScript("OnUpdate", function(_, elapsed)
		Anim.Update(elapsed)
	end)
end

-- Guild addon messages for the crafting and bank features: packing, a
-- throttled outbox and kind-letter dispatch. One channel per prefix; each
-- module registers the message kinds it handles with ch.On(kind, fn).
local _, GL = ...

local Comm = {}
GL.Comm = Comm

Comm.MAX = 250
Comm.SEP = "~"
local OUTBOX_INTERVAL = 0.3
local COMBAT_INTERVAL = 1.2
local WARMUP = 5

-- Seconds between sends, or nil to hold off. Sending slows in combat and
-- waits a few seconds after a loading screen, when the client is busy.
function Comm.Interval(inCombat, sinceWorld)
	if sinceWorld < WARMUP then
		return nil
	end
	return inCombat and COMBAT_INTERVAL or OUTBOX_INTERVAL
end

local function esc(value)
	return (
		tostring(value or ""):gsub("[%%~%c]", function(c)
			return string.format("%%%02X", c:byte())
		end)
	)
end

local function unesc(text)
	return (
		text:gsub("%%(%x%x)", function(h)
			return string.char(tonumber(h, 16))
		end)
	)
end

-- "kind~field~field": every field escaped.
function Comm.Pack(kind, ...)
	local parts = { kind }
	for i = 1, select("#", ...) do
		parts[#parts + 1] = esc((select(i, ...)))
	end
	return table.concat(parts, Comm.SEP)
end

function Comm.Unpack(text)
	local fields = {}
	for field in (text .. Comm.SEP):gmatch("(.-)" .. Comm.SEP) do
		fields[#fields + 1] = unesc(field)
	end
	return fields
end

-- Cuts a packed message to the limit without splitting an escape.
function Comm.Fit(text)
	if #text <= Comm.MAX then
		return text
	end
	local cut = text:sub(1, Comm.MAX)
	return (cut:gsub("%%%x?$", ""))
end

function Comm.New(prefix)
	local ch = { prefix = prefix }
	local handlers = {}
	local outbox = {}
	local status = "ready"
	local peers = {}

	function ch.On(kind, fn)
		handlers[kind] = fn
	end

	function ch.Handle(text, sender, now)
		if type(text) ~= "string" or #text > Comm.MAX + 5 then
			return
		end
		local fields = Comm.Unpack(text)
		if type(sender) == "string" then
			local who = sender:match("^[^-]+")
			if who and who ~= UnitName("player") then
				peers[who] = math.max(peers[who] or 0, time())
			end
		end
		local fn = handlers[fields[1]]
		if fn then
			fn(fields, sender, now)
		end
	end

	-- How many other players sent something in the last `seconds`.
	function ch.Peers(seconds)
		local n = 0
		for _, seen in pairs(peers) do
			if time() - seen <= seconds then
				n = n + 1
			end
		end
		return n
	end

	function ch.Pending()
		return #outbox
	end

	function ch.Status()
		return status
	end

	-- Queues a message; identical queued messages are sent once.
	function ch.Send(text)
		text = Comm.Fit(text)
		for _, queued in ipairs(outbox) do
			if queued == text then
				return
			end
		end
		outbox[#outbox + 1] = text
	end

	function ch.transport(text)
		local send = (C_ChatInfo and C_ChatInfo.SendAddonMessage)
			or SendAddonMessage
		if not send then
			return false, "addon messages are not available"
		end
		if not (IsInGuild and IsInGuild()) then
			return false, "you are not in a guild"
		end
		local ok, result = pcall(send, prefix, text, "GUILD")
		if not ok then
			return false, tostring(result)
		end
		if result ~= nil and result ~= 0 and result ~= true then
			return false, "result " .. tostring(result)
		end
		return true
	end

	-- Sends the oldest queued message. A failed one is dropped; the next
	-- sync round offers its data again.
	function ch.Pump()
		local text = table.remove(outbox, 1)
		if not text then
			return
		end
		local ok, err = ch.transport(text)
		status = ok and "ready" or ("failed: " .. tostring(err))
	end

	function ch.Init()
		if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
			pcall(C_ChatInfo.RegisterAddonMessagePrefix, prefix)
		elseif RegisterAddonMessagePrefix then
			pcall(RegisterAddonMessagePrefix, prefix)
		end
		local frame = CreateFrame("Frame")
		local since, world = 0, 99
		frame:RegisterEvent("CHAT_MSG_ADDON")
		frame:RegisterEvent("PLAYER_ENTERING_WORLD")
		frame:SetScript("OnEvent", function(_, event, p, text, channel, sender)
			if event == "PLAYER_ENTERING_WORLD" then
				world = 0
			elseif p == prefix and channel == "GUILD" then
				ch.Handle(text, sender)
			end
		end)
		frame:SetScript(
			"OnUpdate",
			GL.Perf.Wrap(prefix .. " tick", function(_, elapsed)
				since, world = since + elapsed, world + elapsed
				local wait = Comm.Interval(
					InCombatLockdown and InCombatLockdown() or false,
					world
				)
				if wait and since >= wait then
					since = 0
					ch.Pump()
				end
			end)
		)
		ch.frame = frame
	end

	return ch
end

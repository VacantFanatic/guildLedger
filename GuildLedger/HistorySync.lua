-- Guild history shared between members running GuildLedger, so a newcomer
-- fills the gaps in the trends and the log from whoever is online. This is
-- the only way history can leave one client: the game gives addons no way to
-- reach an outside server (see docs/dev/EXTERNAL-DATA.md).
--
-- Messages (fields joined with "~", at most 250 bytes each, one channel):
--   D first until k1,k2,...   "I hold exactly these days from `first` up to
--                             but not including `until`" (YYYY-MM-DD keys,
--                             16 per message; the first message starts at
--                             0000-00-00 and the last ends at 9999-99-99)
--   H k:total:online:inactive ...   up to 7 days, sent for days a digest lacks
--   K newest count            "my newest shareable log entry and how many"
--   L t kind guid name from to ...  log entries (2 per message), those newer
--                             than a K's newest, oldest first, 20 per answer
--
-- Every hour (and a little after login) each client broadcasts D and K. A
-- client that sees a day or newer entries the sender lacks answers after a
-- random delay and stays quiet if someone else answers first. Merges are
-- order-free and safe to repeat (History.Merge, Changelog.Merge), and every
-- field is validated there. After something new arrives we announce again, so
-- a newcomer is filled in a few rounds. Notes and officer notes never leave
-- this client, and with "Share guild history" off we send nothing (but still
-- receive).
local _, GL = ...

local Comm = GL.Comm
local unpack = unpack or table.unpack -- luacheck: ignore 143

local HistorySync = {}
GL.HistorySync = HistorySync

HistorySync.PREFIX = "GuildLedgerHist"
HistorySync.SYNC_INTERVAL = 3600
local LOGIN_DELAY = 15
local DIGEST_DAYS = 16
local DAYS_PER_MESSAGE = 7
local MAX_DAYS_PER_ROUND = 21
local ENTRIES_PER_MESSAGE = 2
local MAX_ENTRIES_PER_ROUND = 20
local FIELDS_PER_ENTRY = 6
local RESEND_HOLD = 120
local FOLLOW_UP = 30
local MAX_DATA_PER_MINUTE = 40

local ch = Comm.New(HistorySync.PREFIX)
local jitter = function()
	return math.random() * 8
end
local pendingDays, pendingLog, pendingLogAt = {}, nil, 0
local heardDay, sentDay = {}, {}
local heardLogAt, sentLog = 0, {}
local budget = { minute = 0, used = 0 }
local followUp = false

function HistorySync.Channel()
	return ch
end

function HistorySync.SetJitter(fn)
	jitter = fn
end

function HistorySync.Now()
	return time()
end

function HistorySync.Enabled()
	return GL.db.settings.shareHistory ~= false
end

function HistorySync.ResetSync()
	pendingDays, pendingLog, pendingLogAt = {}, nil, 0
	heardDay, sentDay = {}, {}
	heardLogAt, sentLog = 0, {}
	budget = { minute = 0, used = 0 }
	followUp = false
end

local function isMe(sender)
	local who = type(sender) == "string" and sender:match("^[^-]+")
	return who and who == UnitName("player")
end

-- At most MAX_DATA_PER_MINUTE data messages are taken per minute, so a
-- flood cannot make us rewrite the log.
local function allow(now)
	local minute = math.floor(now / 60)
	if budget.minute ~= minute then
		budget = { minute = minute, used = 0 }
	end
	budget.used = budget.used + 1
	return budget.used <= MAX_DATA_PER_MINUTE
end

------------------------------------------------------------------------
-- Announcing what we hold
------------------------------------------------------------------------

function HistorySync.Announce()
	if not HistorySync.Enabled() then
		return
	end
	local keys = GL.History.Keys()
	local chunks = math.max(1, math.ceil(#keys / DIGEST_DAYS))
	for i = 1, chunks do
		local from, to = (i - 1) * DIGEST_DAYS + 1, i * DIGEST_DAYS
		local first = i == 1 and "0000-00-00" or keys[from]
		local upTo = i == chunks and "9999-99-99" or keys[to + 1]
		local list = {}
		for j = from, math.min(to, #keys) do
			list[#list + 1] = keys[j]
		end
		ch.Send(Comm.Pack("D", first, upTo, table.concat(list, ",")))
	end
	local shared = GL.Changelog.Shareable()
	local newest = shared[#shared]
	ch.Send(Comm.Pack("K", newest and newest.t or 0, #shared))
end

-- After new history arrived: say what we hold now, once in a while, so the
-- next peer can send what is still missing.
local function followUpSoon()
	if followUp then
		return
	end
	followUp = true
	C_Timer.After(FOLLOW_UP, function()
		followUp = false
		HistorySync.Announce()
	end)
end

------------------------------------------------------------------------
-- Answering a digest
------------------------------------------------------------------------

local function sendDays(now)
	local keys = {}
	for key in pairs(pendingDays) do
		if not (heardDay[key] and now - heardDay[key] < RESEND_HOLD) then
			keys[#keys + 1] = key
		end
	end
	pendingDays = {}
	table.sort(keys, function(a, b)
		return a > b
	end)
	local days, group = GL.db.history.days, {}
	local function flush()
		if #group > 0 then
			ch.Send(Comm.Pack("H", unpack(group)))
			group = {}
		end
	end
	for i = 1, math.min(#keys, MAX_DAYS_PER_ROUND) do
		local d = days[keys[i]]
		if d then
			sentDay[keys[i]] = now
			group[#group + 1] = string.format(
				"%s:%d:%d:%d",
				keys[i],
				d.total,
				d.online,
				d.inactive
			)
			if #group == DAYS_PER_MESSAGE then
				flush()
			end
		end
	end
	flush()
end

-- A range bound is a day key (YYYY-MM-DD) or one of the open ends Announce
-- sends ("0000-00-00", "9999-99-99"): ten digits and dashes, nothing else.
local function isBound(v)
	return type(v) == "string" and v:match("^%d%d%d%d%-%d%d%-%d%d$") ~= nil
end

local function onDigest(f, sender)
	if isMe(sender) or not HistorySync.Enabled() then
		return
	end
	local first, upTo = f[2], f[3]
	if not isBound(first) or not isBound(upTo) or first >= upTo then
		return
	end
	-- digests share the data budget: a flood cannot queue endless sends
	if not allow(HistorySync.Now()) then
		return
	end
	local has = {}
	for key in (f[4] or ""):gmatch("[^,]+") do
		has[key] = true
	end
	local now, any = HistorySync.Now(), false
	for _, key in ipairs(GL.History.Keys()) do
		local recent = sentDay[key] and now - sentDay[key] < RESEND_HOLD
		if key >= first and key < upTo and not has[key] and not recent then
			pendingDays[key] = true
			any = true
		end
	end
	if any then
		C_Timer.After(jitter(), function()
			sendDays(HistorySync.Now())
		end)
	end
end

ch.On("D", onDigest)

local function logKey(e)
	return e.t .. ":" .. tostring(e.guid) .. ":" .. tostring(e.kind)
end

local function logRecent(e, now)
	local at = sentLog[logKey(e)]
	return at and now - at < RESEND_HOLD
end

local function sendLog(now)
	local from = pendingLog
	pendingLog = nil
	if not from then
		return
	end
	local group, count, entries = {}, 0, 0
	local function flush()
		if #group > 0 then
			ch.Send(Comm.Pack("L", unpack(group)))
		end
		group, entries = {}, 0
	end
	for _, e in ipairs(GL.Changelog.Shareable()) do
		if
			e.t >= from
			and count < MAX_ENTRIES_PER_ROUND
			and not logRecent(e, now)
		then
			local vals =
				{ e.t, e.kind, e.guid, e.name, e.from or "", e.to or "" }
			local joined = { unpack(group) }
			for _, v in ipairs(vals) do
				joined[#joined + 1] = v
			end
			-- an entry too long on its own would be cut by Comm.Fit: skip it
			if #Comm.Pack("L", unpack(vals)) <= Comm.MAX then
				local full = entries >= ENTRIES_PER_MESSAGE
				local size = #Comm.Pack("L", unpack(joined))
				if entries > 0 and (full or size > Comm.MAX) then
					flush()
					joined = vals
				end
				count = count + 1
				entries = entries + 1
				sentLog[logKey(e)] = now
				group = joined
			end
		end
	end
	flush()
end

local function onLogDigest(f, sender)
	if isMe(sender) or not HistorySync.Enabled() then
		return
	end
	local newest = tonumber(f[2])
	if not newest or not allow(HistorySync.Now()) then
		return
	end
	local shared = GL.Changelog.Shareable()
	local last = shared[#shared]
	local now = HistorySync.Now()
	local theirs = tonumber(f[3]) or 0
	local more = last and last.t == newest and #shared > theirs
	local fresh = false
	for _, e in ipairs(shared) do
		if
			(e.t > newest or (more and e.t == newest)) and not logRecent(e, now)
		then
			fresh = true
			break
		end
	end
	if last and fresh then
		pendingLog = math.min(pendingLog or newest, newest)
		pendingLogAt = now
		local asked = now
		C_Timer.After(jitter(), function()
			if heardLogAt > asked then
				-- someone answered; keep a request that came in after it
				if heardLogAt > pendingLogAt then
					pendingLog = nil
				end
				return
			end
			sendLog(HistorySync.Now())
		end)
	end
end

ch.On("K", onLogDigest)

------------------------------------------------------------------------
-- Receiving
------------------------------------------------------------------------

local function onDays(f, sender)
	local now = HistorySync.Now()
	if isMe(sender) or not allow(now) then
		return
	end
	local days = {}
	for i = 2, math.min(#f, DAYS_PER_MESSAGE + 1) do
		local key, total, online, inactive =
			f[i]:match("^([%d%-]+):(%d+):(%d+):(%d+)$")
		if key then
			days[key] = {
				total = tonumber(total),
				online = tonumber(online),
				inactive = tonumber(inactive),
			}
			heardDay[key] = now
		end
	end
	if GL.History.Merge(days, now) > 0 then
		followUpSoon()
	end
end

ch.On("H", onDays)

local function onEntries(f, sender)
	local now = HistorySync.Now()
	if isMe(sender) or not allow(now) then
		return
	end
	heardLogAt = now
	local entries = {}
	local i = 2
	while i + FIELDS_PER_ENTRY - 1 <= #f and #entries < ENTRIES_PER_MESSAGE do
		entries[#entries + 1] = {
			t = tonumber(f[i]),
			kind = f[i + 1],
			guid = f[i + 2],
			name = f[i + 3],
			from = f[i + 4],
			to = f[i + 5],
		}
		i = i + FIELDS_PER_ENTRY
	end
	if GL.Changelog.Merge(entries, now) > 0 then
		followUpSoon()
	end
end

ch.On("L", onEntries)

------------------------------------------------------------------------
-- Wiring
------------------------------------------------------------------------

function HistorySync.Init()
	ch.Init()
	local frame = CreateFrame("Frame")
	frame:RegisterEvent("PLAYER_ENTERING_WORLD")
	frame:SetScript("OnEvent", function()
		C_Timer.After(LOGIN_DELAY + jitter(), function()
			HistorySync.Announce()
		end)
	end)
	local since = math.random() * 300
	frame:SetScript(
		"OnUpdate",
		GL.Perf.Wrap("HistorySync tick", function(_, elapsed)
			since = since + elapsed
			if since >= HistorySync.SYNC_INTERVAL then
				since = 0
				HistorySync.Announce()
			end
		end)
	)
end

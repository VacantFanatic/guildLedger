-- When the guild is online: one peak online count per hour, shared between
-- everyone running GuildLedger through guild addon messages.
--
-- Hours are UTC slots (floor(server time / 3600)), so every client files the
-- same hour under the same key whatever its timezone. Each client turns the
-- slots into its own local day and time of day only when it draws the grid.
-- Two copies merge by keeping the larger value per slot, which is order-free
-- and safe to repeat, so clients converge without any conflict handling.
--
-- Messages (fields joined with "~", at most 255 bytes each):
--   S token first v1,v2,...   live update: values for consecutive slots
--   T token first v1,v2,...   one day's hours sent in answer to a mismatch
--   D token first e1,e2,...   per-day summaries, one per UTC day from `first`:
--                             "hash/sum" in hex, or 0 for a day with no data
--   N token day1,day2,...     "I am missing these days, please send them"
--   Z token                   sync check ping (see /glprobe4)
--   A token sum count mine    answer to a Z: our checksum and slot count
-- A value of 0 inside a run means "no data for that hour".
--
-- Syncing sends summaries, not data. Every hour each client broadcasts a
-- short summary of every day (a hash and the sum of its completed hours, 85
-- days in four messages). A client that hears a summary differing from its
-- own for a day either asks for that day (N, when the other side has more) or
-- sends it (T, when it has the same or more), after a random delay, and drops
-- the reply when someone else answers first. So matching days cost nothing
-- and a mismatch costs one short message.
local _, GL = ...

local Activity = {}
GL.Activity = Activity

Activity.PREFIX = "GuildLedgerAct"
Activity.SLOTS_KEPT = 12 * 7 * 24
Activity.MAX_ONLINE = 999
Activity.DAYPARTS = {
	{ name = "Morning", from = 6, to = 12 },
	{ name = "Afternoon", from = 12, to = 17 },
	{ name = "Evening", from = 17, to = 22 },
	{ name = "Late evening", from = 22, to = 6 },
}
Activity.DAYS = { "Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun" }

local SEP = "~"
local HOUR = 3600
local MAX_MESSAGE = 255
local MAX_RUN = 40
local MAX_GAP = 4
local LOGIN_DELAY = 12
local OUTBOX_INTERVAL = 0.3
local DAY_JITTER = 8
local RESEND_HOLD = 120
local ASK_HOLD = 300
local MAX_DAYS = 22
local MAX_NEED = 30
local LOGIN_JITTER = 5
local ACK_JITTER = 3
local CHECK_DAYS = 7
local SYNC_INTERVAL = 3600
local PUSH_JITTER = 300

local events = GL.Util.Events()
local outbox = {}
local pendingDays = {}
local recentSent = {}
local asked = {}
local pendingAcks = {}
local lastPrune

-- Register a function that runs when the data or the sync status changes.
Activity.Subscribe = events.Subscribe

-- "untested", "working" or "failed: reason".
Activity.commStatus = "untested"
-- function(text) -> ok, err. Replaced in the tests.
Activity.transport = nil
Activity.prefixOk = nil
Activity.stats = { merged = 0, received = 0, lastSync = nil, peers = {} }
Activity.token = string.format("%x", math.random(0, 0xFFFFFF))
Activity.check = nil
-- The automatic hourly sync: when the next one is due, when the data push
-- of the current round starts, and when we last pushed.
Activity.sync = { next = nil, pushAt = nil, last = nil }
Activity.SYNC_INTERVAL = SYNC_INTERVAL

local function store()
	return GL.db.activity
end

function Activity.Now()
	return (GetServerTime and GetServerTime()) or time()
end

function Activity.SlotOf(t)
	return math.floor(t / HOUR)
end

------------------------------------------------------------------------
-- Time of day
------------------------------------------------------------------------

-- 1 to 4 for an hour (0-23) of the local day.
function Activity.Daypart(hour)
	if hour >= 6 and hour < 12 then
		return 1
	elseif hour >= 12 and hour < 17 then
		return 2
	elseif hour >= 17 and hour < 22 then
		return 3
	end
	return 4
end

local function localFields(t)
	return date("*t", t)
end

-- The grid cell an hour slot falls in: day 1 (Mon) to 7 (Sun), daypart 1 to
-- 4. The small hours of the late evening belong to the day before. `fields`
-- turns a timestamp into date fields (the local clock unless a test says
-- otherwise).
function Activity.Cell(slot, fields)
	local d = (fields or localFields)(slot * HOUR)
	local day = (d.wday + 5) % 7 + 1
	local part = Activity.Daypart(d.hour)
	if part == 4 and d.hour < 6 then
		day = (day + 5) % 7 + 1
	end
	return day, part
end

------------------------------------------------------------------------
-- Data
------------------------------------------------------------------------

local function cleanValue(v)
	v = tonumber(v)
	if not v or v ~= math.floor(v) or v < 0 then
		return nil
	end
	return math.min(v, Activity.MAX_ONLINE)
end

-- Drops hours older than the history we keep.
function Activity.Prune(now)
	local oldest = Activity.SlotOf(now or Activity.Now()) - Activity.SLOTS_KEPT
	local slots = store().slots
	for slot in pairs(slots) do
		if slot < oldest then
			slots[slot] = nil
		end
	end
end

-- Merges { [slot] = value } into the store, keeping the larger value per
-- slot and ignoring slots outside the kept window. Returns how many slots
-- changed.
function Activity.Merge(incoming, now)
	local nowSlot = Activity.SlotOf(now or Activity.Now())
	local slots = store().slots
	local changed = 0
	for slot, raw in pairs(incoming) do
		local v = cleanValue(raw)
		if
			v
			and v > 0
			and type(slot) == "number"
			and slot == math.floor(slot)
			and slot >= nowSlot - Activity.SLOTS_KEPT
			and slot <= nowSlot + 1
			and v > (slots[slot] or 0)
		then
			slots[slot] = v
			changed = changed + 1
		end
	end
	return changed
end

-- Notes the online count from a roster list for the current hour. Returns
-- the slot, the value now stored and whether it went up.
function Activity.Record(list, now)
	now = now or Activity.Now()
	if #list == 0 then
		return nil
	end
	local online = GL.Roster.Summary(list).online
	local slot = Activity.SlotOf(now)
	if lastPrune ~= slot then
		lastPrune = slot
		Activity.Prune(now)
	end
	local changed = Activity.Merge({ [slot] = online }, now)
	if changed > 0 then
		Activity.Broadcast(slot, slot)
		events.fire()
	end
	return slot, store().slots[slot], changed > 0
end

-- The average and busiest online count for each day and time of day, from
-- every hour with data. cells[day][part] = { avg, peak, hours } or nil.
-- Also returns the highest average (for colouring) and the weeks covered.
function Activity.Grid(fields)
	local sums = {}
	local oldest, newest
	for slot, v in pairs(store().slots) do
		local day, part = Activity.Cell(slot, fields)
		sums[day] = sums[day] or {}
		local c = sums[day][part]
		if not c then
			c = { sum = 0, peak = 0, hours = 0 }
			sums[day][part] = c
		end
		c.sum = c.sum + v
		c.hours = c.hours + 1
		c.peak = math.max(c.peak, v)
		oldest = math.min(oldest or slot, slot)
		newest = math.max(newest or slot, slot)
	end
	local cells, top = {}, 0
	for day = 1, 7 do
		cells[day] = {}
		for part = 1, 4 do
			local c = sums[day] and sums[day][part]
			if c then
				cells[day][part] =
					{ avg = c.sum / c.hours, peak = c.peak, hours = c.hours }
				top = math.max(top, c.sum / c.hours)
			end
		end
	end
	local weeks = 0
	if oldest then
		weeks = math.max(1, math.floor((newest - oldest) / 168 + 0.5))
	end
	return cells, top, weeks
end

function Activity.SlotCount()
	local n = 0
	for _ in pairs(store().slots) do
		n = n + 1
	end
	return n
end

-- A short number that two clients with the same data share: the sum of the
-- values and the number of hours with data over the last week, leaving out
-- the current and the previous hour, which are still changing.
function Activity.Checksum(now)
	local nowSlot = Activity.SlotOf(now or Activity.Now())
	local from = nowSlot - CHECK_DAYS * 24
	local sum, count = 0, 0
	for slot, v in pairs(store().slots) do
		if slot >= from and slot <= nowSlot - 2 then
			sum = sum + v
			count = count + 1
		end
	end
	return sum % 65536, count
end

------------------------------------------------------------------------
-- Messages
------------------------------------------------------------------------

local function pack(kind, ...)
	local parts = { kind }
	for i = 1, select("#", ...) do
		parts[#parts + 1] = tostring((select(i, ...)))
	end
	return table.concat(parts, SEP)
end

local function unpackMessage(text)
	local fields = {}
	for field in (text .. SEP):gmatch("(.-)" .. SEP) do
		fields[#fields + 1] = field
	end
	return fields
end

-- Messages carrying the hours from slot `from` to `to`, as runs of at most
-- MAX_RUN values. Hours without data are left out.
function Activity.Encode(kind, from, to)
	local slots = store().slots
	local out = {}
	local start, vals = nil, {}
	local function flush()
		if start then
			out[#out + 1] =
				pack(kind, Activity.token, start, table.concat(vals, ","))
		end
		start, vals = nil, {}
	end
	for slot = from, to do
		local v = slots[slot]
		if v and v > 0 then
			if start then
				local gap = slot - (start + #vals)
				if gap > MAX_GAP or #vals + gap >= MAX_RUN then
					flush()
				end
			end
			if start then
				for _ = 1, slot - (start + #vals) do
					vals[#vals + 1] = 0
				end
			else
				start = slot
			end
			vals[#vals + 1] = v
		end
	end
	flush()
	return out
end

-- Parses an S or T message into { [slot] = value }, or nil if malformed.
local function decodeRun(fields)
	local first = tonumber(fields[3])
	if not first or first ~= math.floor(first) or not fields[4] then
		return nil
	end
	local out, n = {}, 0
	for v in (fields[4] .. ","):gmatch("(.-),") do
		n = n + 1
		local value = cleanValue(v)
		if not value or n > MAX_RUN then
			return nil
		end
		out[first + n - 1] = value
	end
	return out
end
Activity.DecodeRun = function(text)
	return decodeRun(unpackMessage(text))
end

------------------------------------------------------------------------
-- Sending
------------------------------------------------------------------------

local function defaultTransport(text)
	local send = (C_ChatInfo and C_ChatInfo.SendAddonMessage)
		or SendAddonMessage
	if not send then
		return false, "addon messages are not available"
	end
	if not (IsInGuild and IsInGuild()) then
		return false, "you are not in a guild"
	end
	local ok, result = pcall(send, Activity.PREFIX, text, "GUILD")
	if not ok then
		return false, tostring(result)
	end
	if result ~= nil and result ~= 0 and result ~= true then
		return false, "result " .. tostring(result)
	end
	return true
end

-- Queues a message unless the same one is already waiting.
function Activity.Send(text)
	for _, queued in ipairs(outbox) do
		if queued == text then
			return
		end
	end
	outbox[#outbox + 1] = text
end

function Activity.OutboxSize()
	return #outbox
end

-- Sends the next queued message. Called on a timer.
function Activity.Pump()
	local text = table.remove(outbox, 1)
	if not text then
		return false
	end
	local ok, err = (Activity.transport or defaultTransport)(text)
	if not ok then
		Activity.commStatus = "failed: " .. tostring(err)
		events.fire()
	end
	return ok
end

-- Tells the guild what we know about hours `from` to `to`.
function Activity.Broadcast(from, to)
	for _, message in ipairs(Activity.Encode("S", from, to)) do
		Activity.Send(message)
	end
end

------------------------------------------------------------------------
-- Day summaries
------------------------------------------------------------------------

function Activity.DayOf(slot)
	return math.floor(slot / 24)
end

-- The hash and the sum of a UTC day's completed hours (those before slot
-- `limit`), or nil for a day with no data. The hash depends on which hours
-- have data and their values, so two copies differing anywhere differ here.
function Activity.DayDigest(day, limit)
	local slots = store().slots
	local hash, sum, any = 1, 0, false
	for i = 0, 23 do
		local slot = day * 24 + i
		local v = slots[slot]
		if v and v > 0 and slot < limit then
			any = true
			hash = (hash * 257 + (i + 1) * 1000 + v) % 65521
			sum = sum + v
		end
	end
	if not any then
		return nil
	end
	return hash == 0 and 1 or hash, sum
end

-- The first and last UTC day we keep and exchange summaries for.
local function dayWindow(now)
	local nowSlot = Activity.SlotOf(now)
	return Activity.DayOf(nowSlot - Activity.SLOTS_KEPT),
		Activity.DayOf(nowSlot)
end

-- Summary messages (D) for every kept day.
function Activity.EncodeDigest(now)
	now = now or Activity.Now()
	local nowSlot = Activity.SlotOf(now)
	local first, last = dayWindow(now)
	local out, run, start = {}, {}, first
	for day = first, last do
		local hash, sum = Activity.DayDigest(day, nowSlot)
		run[#run + 1] = hash and string.format("%x/%x", hash, sum) or "0"
		if #run == MAX_DAYS or day == last then
			out[#out + 1] =
				pack("D", Activity.token, start, table.concat(run, ","))
			run, start = {}, day + 1
		end
	end
	return out
end

-- Queues our summaries for the guild.
function Activity.SendDigest(now)
	now = now or Activity.Now()
	for _, message in ipairs(Activity.EncodeDigest(now)) do
		Activity.Send(message)
	end
	Activity.sync.last = now
end

-- Plans sending our data for a day after a short random delay, unless we
-- just did or someone answers first.
local function planSend(day, now)
	if pendingDays[day] then
		return
	end
	if recentSent[day] and now - recentSent[day] < RESEND_HOLD then
		return
	end
	pendingDays[day] = now + math.random() * DAY_JITTER
end

-- Forgets planned answers and hold timers (for the tests).
function Activity.ResetSync()
	pendingDays, recentSent, asked = {}, {}, {}
end

-- Swaps the planned answers and hold timers for another client's (tests
-- run several clients in one process); returns the ones that were in use.
function Activity.SwapSync(state)
	local old = { pendingDays, recentSent, asked }
	state = state or {}
	pendingDays, recentSent, asked =
		state[1] or {}, state[2] or {}, state[3] or {}
	return old
end

-- How many days we are about to send (for the tests).
function Activity.PendingDays()
	local n = 0
	for _ in pairs(pendingDays) do
		n = n + 1
	end
	return n
end

-- The newest hour we have data for, or nil.
function Activity.Newest()
	local newest
	for slot in pairs(store().slots) do
		newest = math.max(newest or slot, slot)
	end
	return newest
end

------------------------------------------------------------------------
-- Receiving
------------------------------------------------------------------------

local handlers = {}

local function heardFrom(token, sender, now)
	if sender then
		Activity.stats.peers[token] = { name = sender, at = now }
	elseif not Activity.stats.peers[token] then
		Activity.stats.peers[token] = { name = "?", at = now }
	else
		Activity.stats.peers[token].at = now
	end
end

local function receiveRun(fields, now, sender, isReply)
	local incoming = decodeRun(fields)
	if not incoming then
		return false
	end
	heardFrom(fields[2], sender, now)
	Activity.commStatus = "working"
	local covered = {}
	if isReply then
		-- Before merging: which planned days does this answer fully cover?
		local slots = store().slots
		for slot in pairs(incoming) do
			local day = Activity.DayOf(slot)
			if pendingDays[day] and covered[day] == nil then
				covered[day] = true
				for i = 0, 23 do
					local v = slots[day * 24 + i]
					if v and v > 0 and (incoming[day * 24 + i] or 0) < v then
						covered[day] = false
						break
					end
				end
			end
		end
	end
	local changed = Activity.Merge(incoming, now)
	local stats = Activity.stats
	stats.received = stats.received + 1
	stats.merged = stats.merged + changed
	stats.lastSync = now
	-- Someone else already answered with everything we would have sent.
	for day, whole in pairs(covered) do
		if whole then
			pendingDays[day] = nil
		end
	end
	return true
end

handlers.S = function(fields, now, sender)
	return receiveRun(fields, now, sender, false)
end

handlers.T = function(fields, now, sender)
	return receiveRun(fields, now, sender, true)
end

-- A day summary from someone else. A day that differs from ours is sent
-- (we may hold hours they lack) and asked for when they have more.
handlers.D = function(fields, now, sender)
	local first = tonumber(fields[3])
	if not first or first ~= math.floor(first) or not fields[4] then
		return false
	end
	local entries, n = {}, 0
	for entry in (fields[4] .. ","):gmatch("(.-),") do
		n = n + 1
		if n > MAX_DAYS then
			return false
		end
		if entry == "0" then
			entries[n] = false
		else
			local h, sum = entry:match("^(%x+)/(%x+)$")
			if not h or #h > 4 or #sum > 5 then
				return false
			end
			entries[n] = { hash = tonumber(h, 16), sum = tonumber(sum, 16) }
		end
	end
	heardFrom(fields[2], sender, now)
	local nowSlot = Activity.SlotOf(now)
	local low, high = dayWindow(now)
	local need = {}
	for i, theirs in ipairs(entries) do
		local day = first + i - 1
		if day >= low and day <= high then
			local hash, sum = Activity.DayDigest(day, nowSlot)
			if hash ~= (theirs and theirs.hash or nil) then
				-- Both sides may hold hours the other lacks, so we send ours
				-- (unless an answer covering it comes first) and ask for
				-- theirs when they have more.
				if hash then
					planSend(day, now)
				end
				if (sum or 0) < (theirs and theirs.sum or 0) then
					if not (asked[day] and now - asked[day] < ASK_HOLD) then
						asked[day] = now
						need[#need + 1] = day
					end
				end
			end
		end
	end
	for i = 1, #need, MAX_NEED do
		Activity.Send(
			pack(
				"N",
				Activity.token,
				table.concat(need, ",", i, math.min(#need, i + MAX_NEED - 1))
			)
		)
	end
	return true
end

-- "Please send these days": answer for the ones we have data for.
handlers.N = function(fields, now, sender)
	if not fields[2] or fields[2] == "" or not fields[3] then
		return false
	end
	local days, n = {}, 0
	for d in (fields[3] .. ","):gmatch("(.-),") do
		n = n + 1
		local day = tonumber(d)
		if n > MAX_NEED or not day or day ~= math.floor(day) then
			return false
		end
		days[n] = day
	end
	heardFrom(fields[2], sender, now)
	local nowSlot = Activity.SlotOf(now)
	local low, high = dayWindow(now)
	for _, day in ipairs(days) do
		if
			day >= low
			and day <= high
			and Activity.DayDigest(day, nowSlot + 1)
		then
			planSend(day, now)
		end
	end
	return true
end

handlers.Z = function(fields, now, sender)
	local token = fields[2]
	if not token or token == "" then
		return false
	end
	local check = Activity.check
	if check and check.token == token then
		check.loopback = true
		Activity.commStatus = "working"
		return true
	end
	heardFrom(token, sender, now)
	local sum, count = Activity.Checksum(now)
	pendingAcks[#pendingAcks + 1] = {
		at = now + math.random() * ACK_JITTER,
		text = pack("A", token, sum, count, Activity.token),
	}
	return true
end

handlers.A = function(fields, now, sender)
	local check = Activity.check
	if not check or fields[2] ~= check.token then
		return true
	end
	local mine = fields[5]
	local sum, count = tonumber(fields[3]), tonumber(fields[4])
	if not mine or mine == Activity.token or not sum or not count then
		return false
	end
	check.acks[mine] = { name = sender or "?", sum = sum, count = count }
	heardFrom(mine, sender, now)
	Activity.commStatus = "working"
	return true
end

-- Applies one received message. Returns true if it was understood and
-- accepted. Our own echoes, unknown and malformed messages are ignored.
function Activity.Handle(text, now, sender)
	now = now or Activity.Now()
	if type(text) ~= "string" or #text > MAX_MESSAGE then
		return false
	end
	local fields = unpackMessage(text)
	local handler = handlers[fields[1]]
	if not handler then
		return false
	end
	if fields[2] == Activity.token and fields[1] ~= "Z" then
		return false
	end
	local ok, accepted = pcall(handler, fields, now, sender)
	if ok and accepted then
		events.fire()
		return true
	end
	return false
end

-- What happens at login: announce our day summaries (peers answer where
-- they differ), and start the hourly rounds.
function Activity.StartSync(now)
	now = now or Activity.Now()
	Activity.sync.next = now + SYNC_INTERVAL
	Activity.sync.pushAt = now + math.random() * LOGIN_JITTER
end

-- Whole minutes (at least 1) in a number of seconds, for "next in 23 min".
function Activity.MinutesLeft(seconds)
	return math.max(1, math.ceil(seconds / 60))
end

-- Runs what is due: the hourly summary broadcast, delayed answers for days
-- that differ, and check acknowledgements. Called on a timer.
function Activity.CheckPending(now)
	now = now or Activity.Now()
	local did = false
	local sync = Activity.sync
	if sync.next and now >= sync.next then
		sync.next = now + SYNC_INTERVAL
		sync.pushAt = now + math.random() * PUSH_JITTER
	end
	if sync.pushAt and now >= sync.pushAt then
		sync.pushAt = nil
		Activity.SendDigest(now)
		did = true
	end
	for day, at in pairs(pendingDays) do
		if now >= at then
			pendingDays[day] = nil
			recentSent[day] = now
			for _, message in
				ipairs(Activity.Encode("T", day * 24, day * 24 + 23))
			do
				Activity.Send(message)
			end
			did = true
		end
	end
	for i = #pendingAcks, 1, -1 do
		if now >= pendingAcks[i].at then
			Activity.Send(table.remove(pendingAcks, i).text)
			did = true
		end
	end
	return did
end

------------------------------------------------------------------------
-- Sync check (used by /glprobe4)
------------------------------------------------------------------------

-- Starts a check: pings the guild and sends our day summaries, so peers
-- with different days send them.
-- Peers answer the ping with their checksum.
function Activity.StartCheck(now)
	now = now or Activity.Now()
	local check = {
		token = string.format("%x", math.random(0, 0xFFFFFF)),
		startedAt = now,
		loopback = false,
		acks = {},
		mergedAtStart = Activity.stats.merged,
	}
	Activity.check = check
	Activity.Send(pack("Z", check.token))
	Activity.SendDigest(now)
	return check
end

local LOOPBACK_WAIT, PEER_WAIT = 5, 10

-- The result lines for a check as { status, text }, status being PASS, FAIL,
-- WAIT or WARN, judged at time `now`.
function Activity.Verdict(check, now)
	now = now or Activity.Now()
	local age = now - check.startedAt
	local lines = {}
	local function add(status, text)
		lines[#lines + 1] = { status, text }
	end
	if Activity.prefixOk then
		add("PASS", "Prefix " .. Activity.PREFIX .. " registered")
	else
		add("FAIL", "Prefix " .. Activity.PREFIX .. " was not registered")
	end
	if Activity.commStatus:sub(1, 6) == "failed" then
		add("FAIL", "Sending " .. Activity.commStatus)
	end
	if check.loopback then
		add("PASS", "Our own guild message came back")
	elseif age < LOOPBACK_WAIT then
		add("WAIT", "Waiting for our own message to come back")
	else
		add("FAIL", "Our own guild message never came back")
	end
	local peers = 0
	for _ in pairs(check.acks) do
		peers = peers + 1
	end
	if peers > 0 then
		add("PASS", string.format("%d other client(s) answered", peers))
	elseif age < PEER_WAIT then
		add("WAIT", "Waiting for other clients to answer")
	else
		add(
			"WARN",
			"Nobody answered: no one else is online with GuildLedger, "
				.. "or messages do not reach other clients"
		)
	end
	if Activity.sync.next then
		add(
			"PASS",
			string.format(
				"Automatic sync every hour, next in %d min",
				Activity.MinutesLeft(Activity.sync.next - now)
			)
		)
	else
		add(
			"WARN",
			"Automatic sync has not started (it starts shortly after login)"
		)
	end
	local sum, count = Activity.Checksum(now)
	for _, ack in pairs(check.acks) do
		if ack.sum == sum and ack.count == count then
			add(
				"PASS",
				string.format(
					"%s has the same data (%d hours)",
					ack.name,
					count
				)
			)
		else
			add(
				"WARN",
				string.format(
					"%s differs: %d hours, sum %d (ours %d hours, sum %d). "
						.. "Run the check again once the catch-up has arrived",
					ack.name,
					ack.count,
					ack.sum,
					count,
					sum
				)
			)
		end
	end
	local got = Activity.stats.merged - check.mergedAtStart
	add(
		got > 0 and "PASS" or "WARN",
		string.format("%d hour(s) of new data merged from other clients", got)
	)
	return lines
end

------------------------------------------------------------------------
-- Status
------------------------------------------------------------------------

function Activity.PeerCount(now, within)
	now = now or Activity.Now()
	local n = 0
	for _, p in pairs(Activity.stats.peers) do
		if now - p.at <= (within or 86400) then
			n = n + 1
		end
	end
	return n
end

------------------------------------------------------------------------
-- Wiring
------------------------------------------------------------------------

function Activity.Init()
	local registered = false
	if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
		local ok, result =
			pcall(C_ChatInfo.RegisterAddonMessagePrefix, Activity.PREFIX)
		registered = ok and result ~= false
	elseif RegisterAddonMessagePrefix then
		local ok, result = pcall(RegisterAddonMessagePrefix, Activity.PREFIX)
		registered = ok and result ~= false
	end
	Activity.prefixOk = registered

	local loggedIn = false
	local frame = CreateFrame("Frame")
	frame:RegisterEvent("CHAT_MSG_ADDON")
	frame:RegisterEvent("PLAYER_ENTERING_WORLD")
	frame:SetScript("OnEvent", function(_, event, prefix, text, channel, sender)
		if event == "PLAYER_ENTERING_WORLD" then
			-- Fires on every loading screen; only the first is the login.
			if not loggedIn then
				loggedIn = true
				C_Timer.After(LOGIN_DELAY, function()
					Activity.StartSync()
				end)
			end
		elseif prefix == Activity.PREFIX and channel == "GUILD" then
			Activity.Handle(text, nil, sender)
		end
	end)

	local since = 0
	frame:SetScript(
		"OnUpdate",
		GL.Perf.Wrap("Activity tick", function(_, elapsed)
			since = since + elapsed
			if since >= OUTBOX_INTERVAL then
				since = 0
				Activity.CheckPending()
				Activity.Pump()
			end
		end)
	)
	Activity.frame = frame
end

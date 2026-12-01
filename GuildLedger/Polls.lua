-- Officer polls over guild addon messages.
--
-- Everyone running GuildLedger keeps their own copy of each poll. A poll is
-- sent as small messages (limit 255 bytes each) through a throttled outbox;
-- votes are broadcast and every client tallies by voter id (the latest vote
-- wins). Messages carry the actor's character id, which receivers check
-- against the guild roster (GuildLedgerDB.members): only members at or above
-- the officer rank create polls, only the poll's audience votes, and only the
-- creator or the guild master closes or deletes. That is trust-based, not
-- cryptographic, which is fine inside a guild.
--
-- Messages (fields joined with "~", fields escaped as %XX):
--   H id creator created closes maxRank optionCount title
--   O id index text            D id description
--   V id voter option at name  C id at actor      X id actor
--   Q requester                Z token requester  (resend request, ping)
local _, GL = ...

local Polls = {}
GL.Polls = Polls

Polls.PREFIX = "GuildLedgerPoll"
Polls.TITLE_MAX = 60
Polls.DESC_MAX = 120
Polls.OPTION_MAX = 40
Polls.MIN_OPTIONS = 2
Polls.MAX_OPTIONS = 6
Polls.EVERYONE = 99
Polls.DURATIONS = {
	{ label = "1 hour", secs = 3600 },
	{ label = "6 hours", secs = 6 * 3600 },
	{ label = "1 day", secs = 86400 },
	{ label = "3 days", secs = 3 * 86400 },
	{ label = "7 days", secs = 7 * 86400 },
}

local unpack = unpack or table.unpack
local MAX_MESSAGE = 250
local SEP = "~"
local SYNC_DAYS = 7
local MAX_SYNC_POLLS = 20
local OUTBOX_INTERVAL = 0.3
local SYNC_JITTER = 5
local HEARD_SUPPRESS = 10
local VOTE_SLACK = 60
local LOGIN_DELAY = 10
local REMIND_DELAY = 25

local listeners = {}
local outbox = {}
local heard = {}
local pendingSync

-- "untested", "working" or "failed: reason". The Polls tab shows it.
Polls.commStatus = "untested"
-- function(text) -> ok, err. Replaced in the tests.
Polls.transport = nil
Polls.pingToken = nil

local function store()
	return GL.db.polls
end

local function items()
	return store().items
end

local function fire()
	for _, fn in ipairs(listeners) do
		fn()
	end
end

-- Register a function that runs when polls, votes or settings change.
function Polls.Subscribe(fn)
	listeners[#listeners + 1] = fn
end

-- Server time when the game gives it, so clients agree on when a poll ends.
function Polls.Now()
	return (GetServerTime and GetServerTime()) or time()
end

function Polls.MyGuid()
	return UnitGUID and UnitGUID("player") or nil
end

------------------------------------------------------------------------
-- Who is who
------------------------------------------------------------------------

function Polls.RankOf(guid)
	local m = GL.db.members[guid]
	if m and not m.left then
		return m.rankIndex
	end
	return nil
end

function Polls.NameOf(guid)
	local m = GL.db.members[guid]
	return m and m.name or "?"
end

function Polls.RankName(index)
	if index == Polls.EVERYONE then
		return "Everyone"
	end
	for _, m in pairs(GL.db.members) do
		if m.rankIndex == index and m.rank then
			return m.rank
		end
	end
	return "Rank " .. tostring(index)
end

-- Rank indexes seen in the guild, best rank first.
function Polls.Ranks()
	local seen, out = {}, {}
	for _, m in pairs(GL.db.members) do
		if m.rankIndex and not seen[m.rankIndex] then
			seen[m.rankIndex] = true
			out[#out + 1] = m.rankIndex
		end
	end
	table.sort(out)
	return out
end

function Polls.IsOfficer(guid)
	local rank = Polls.RankOf(guid)
	return rank ~= nil and rank <= store().officerRank
end

function Polls.OfficerRank()
	return store().officerRank
end

-- Everyone at or above this rank can create polls and is "Officers".
function Polls.SetOfficerRank(index)
	store().officerRank = index
	fire()
end

function Polls.CycleOfficerRank()
	local ranks = Polls.Ranks()
	local current = store().officerRank
	local nextRank = ranks[1]
	for i, r in ipairs(ranks) do
		if r == current then
			nextRank = ranks[i % #ranks + 1]
		end
	end
	Polls.SetOfficerRank(nextRank or 1)
end

-- Can this member vote in the poll (right rank)?
function Polls.CanVote(poll, guid)
	local rank = Polls.RankOf(guid)
	return rank ~= nil and rank <= poll.maxRank
end

------------------------------------------------------------------------
-- Messages
------------------------------------------------------------------------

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

local function pack(kind, ...)
	local parts = { kind }
	for i = 1, select("#", ...) do
		parts[#parts + 1] = esc((select(i, ...)))
	end
	return table.concat(parts, SEP)
end

local function unpackMessage(text)
	local fields = {}
	for field in (text .. SEP):gmatch("(.-)" .. SEP) do
		fields[#fields + 1] = unesc(field)
	end
	return fields
end

-- Shortens the last field until the whole message fits in one message.
local function fit(kind, ...)
	local args = { ... }
	local last = #args
	local msg = pack(kind, unpack(args))
	while #msg > MAX_MESSAGE and #tostring(args[last]) > 1 do
		args[last] = tostring(args[last]):sub(1, #tostring(args[last]) - 1)
		msg = pack(kind, unpack(args))
	end
	return msg
end

function Polls.EncodeHeader(p)
	return fit(
		"H",
		p.id,
		p.creator,
		p.created,
		p.closes,
		p.maxRank,
		#p.options,
		p.title
	)
end

function Polls.EncodeOption(p, index)
	return fit("O", p.id, index, p.options[index])
end

function Polls.EncodeDescription(p)
	return fit("D", p.id, p.desc)
end

function Polls.EncodeVote(id, voter, option, at, name)
	return fit("V", id, voter, option, at, name)
end

function Polls.EncodeClose(id, at, actor)
	return pack("C", id, at, actor)
end

function Polls.EncodeDelete(id, actor)
	return pack("X", id, actor)
end

-- Every message that describes one poll, its votes and whether it closed.
function Polls.EncodePoll(p)
	local out = { Polls.EncodeHeader(p) }
	for i = 1, #p.options do
		out[#out + 1] = Polls.EncodeOption(p, i)
	end
	if p.desc ~= "" then
		out[#out + 1] = Polls.EncodeDescription(p)
	end
	local voters = {}
	for guid in pairs(p.votes) do
		voters[#voters + 1] = guid
	end
	table.sort(voters)
	for _, guid in ipairs(voters) do
		local v = p.votes[guid]
		out[#out + 1] = Polls.EncodeVote(p.id, guid, v.option, v.at, v.name)
	end
	if p.closedAt then
		out[#out + 1] = Polls.EncodeClose(p.id, p.closedAt, p.creator)
	end
	return out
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
	local ok, result = pcall(send, Polls.PREFIX, text, "GUILD")
	if not ok then
		return false, tostring(result)
	end
	if result ~= nil and result ~= 0 and result ~= true then
		return false, "result " .. tostring(result)
	end
	return true
end

-- Queues a message; the outbox sends them a few at a time.
function Polls.Send(text)
	outbox[#outbox + 1] = text
end

function Polls.OutboxSize()
	return #outbox
end

-- Sends the next queued message. Called on a timer.
function Polls.Pump()
	local text = table.remove(outbox, 1)
	if not text then
		return false
	end
	local ok, err = (Polls.transport or defaultTransport)(text)
	if not ok then
		Polls.commStatus = "failed: " .. tostring(err)
		fire()
	end
	return ok
end

------------------------------------------------------------------------
-- Polls
------------------------------------------------------------------------

local function trim(text)
	return (tostring(text or ""):gsub("^%s+", ""):gsub("%s+$", ""))
end

-- spec: title, desc, options (array of text), maxRank, duration (seconds).
function Polls.Validate(spec)
	local title = trim(spec.title)
	if title == "" then
		return false, "Give the poll a title."
	end
	if #title > Polls.TITLE_MAX then
		return false,
			"Titles can be at most " .. Polls.TITLE_MAX .. " characters."
	end
	if #trim(spec.desc) > Polls.DESC_MAX then
		return false,
			"Descriptions can be at most " .. Polls.DESC_MAX .. " characters."
	end
	local options = {}
	for _, text in ipairs(spec.options or {}) do
		local t = trim(text)
		if t ~= "" then
			if #t > Polls.OPTION_MAX then
				return false,
					"Options can be at most "
						.. Polls.OPTION_MAX
						.. " characters."
			end
			options[#options + 1] = t
		end
	end
	if #options < Polls.MIN_OPTIONS then
		return false, "Give at least " .. Polls.MIN_OPTIONS .. " options."
	end
	if #options > Polls.MAX_OPTIONS then
		return false, "Use at most " .. Polls.MAX_OPTIONS .. " options."
	end
	return true, options
end

local function newId(now)
	local id
	repeat
		id = string.format("%x%02x", now % 0xFFFFFF, math.random(0, 255))
	until not items()[id]
	return id
end

-- Creates a poll, keeps it and sends it to the guild. Officers only.
function Polls.Create(spec, now)
	now = now or Polls.Now()
	local me = Polls.MyGuid()
	if not me then
		return nil, "Your character could not be identified."
	end
	if not Polls.IsOfficer(me) then
		return nil, "Only officers can create polls."
	end
	local ok, options = Polls.Validate(spec)
	if not ok then
		return nil, options
	end
	local poll = {
		id = newId(now),
		creator = me,
		creatorName = Polls.NameOf(me),
		created = now,
		closes = now + (spec.duration or 86400),
		maxRank = spec.maxRank or store().officerRank,
		title = trim(spec.title),
		desc = trim(spec.desc),
		options = options,
		expected = #options,
		votes = {},
		complete = true,
	}
	items()[poll.id] = poll
	for _, message in ipairs(Polls.EncodePoll(poll)) do
		Polls.Send(message)
	end
	fire()
	return poll
end

function Polls.Get(id)
	return items()[id]
end

-- "open" or "closed", and seconds left when open.
function Polls.Status(poll, now)
	now = now or Polls.Now()
	if poll.closedAt or now >= poll.closes then
		return "closed", 0
	end
	return "open", poll.closes - now
end

local function lastWord(poll)
	return poll.closedAt or poll.closes
end

-- Casts (or changes) your vote. Returns true, or false and a message.
function Polls.Vote(id, option, now)
	now = now or Polls.Now()
	local poll = items()[id]
	if not poll or not poll.complete then
		return false, "That poll is not available."
	end
	if Polls.Status(poll, now) ~= "open" then
		return false, "That poll is closed."
	end
	local me = Polls.MyGuid()
	if not (me and Polls.CanVote(poll, me)) then
		return false, "You cannot vote in this poll."
	end
	if not (option and poll.options[option]) then
		return false, "Pick one of the options."
	end
	local name = Polls.NameOf(me)
	poll.votes[me] = { option = option, at = now, name = name }
	Polls.Send(Polls.EncodeVote(id, me, option, now, name))
	fire()
	return true
end

-- The creator or the guild master (rank 0) may close or delete.
local function canManage(poll, guid)
	return guid ~= nil and (guid == poll.creator or Polls.RankOf(guid) == 0)
end

function Polls.CanManage(poll)
	return canManage(poll, Polls.MyGuid())
end

function Polls.Close(id, now)
	now = now or Polls.Now()
	local poll = items()[id]
	local me = Polls.MyGuid()
	if not poll then
		return false, "That poll is not available."
	end
	if not canManage(poll, me) then
		return false, "Only the creator or the guild master can close a poll."
	end
	if poll.closedAt then
		return false, "That poll is already closed."
	end
	poll.closedAt = now
	Polls.Send(Polls.EncodeClose(id, now, me))
	fire()
	return true
end

function Polls.Delete(id)
	local poll = items()[id]
	local me = Polls.MyGuid()
	if not poll then
		return false, "That poll is not available."
	end
	if not canManage(poll, me) then
		return false, "Only the creator or the guild master can delete a poll."
	end
	items()[id] = nil
	Polls.Send(Polls.EncodeDelete(id, me))
	fire()
	return true
end

-- counts and voters per option, the total, your vote and the leading
-- option(s). voters[i] holds names, sorted.
function Polls.Tally(poll)
	local t = { counts = {}, voters = {}, total = 0, leaders = {} }
	for i = 1, #poll.options do
		t.counts[i], t.voters[i] = 0, {}
	end
	local me = Polls.MyGuid()
	for guid, v in pairs(poll.votes) do
		if poll.options[v.option] then
			t.counts[v.option] = t.counts[v.option] + 1
			table.insert(t.voters[v.option], v.name or Polls.NameOf(guid))
			t.total = t.total + 1
			if guid == me then
				t.myVote = v.option
			end
		end
	end
	local best = 0
	for i = 1, #poll.options do
		table.sort(t.voters[i])
		best = math.max(best, t.counts[i])
	end
	if best > 0 then
		for i = 1, #poll.options do
			if t.counts[i] == best then
				t.leaders[#t.leaders + 1] = i
			end
		end
	end
	return t
end

-- Polls you can see: open ones first (closing soonest first), then closed
-- ones, newest first.
function Polls.List(now)
	now = now or Polls.Now()
	local out = {}
	for _, poll in pairs(items()) do
		if poll.complete then
			out[#out + 1] = poll
		end
	end
	table.sort(out, function(a, b)
		local sa, sb = Polls.Status(a, now), Polls.Status(b, now)
		if sa ~= sb then
			return sa == "open"
		end
		if sa == "open" then
			return a.closes < b.closes
		end
		return lastWord(a) > lastWord(b)
	end)
	return out
end

-- Open polls you may vote in and have not voted in.
function Polls.OpenUnvoted(now)
	local me = Polls.MyGuid()
	local out = {}
	for _, poll in ipairs(Polls.List(now)) do
		if
			Polls.Status(poll, now) == "open"
			and me
			and Polls.CanVote(poll, me)
			and not poll.votes[me]
		then
			out[#out + 1] = poll
		end
	end
	return out
end

------------------------------------------------------------------------
-- Receiving
------------------------------------------------------------------------

local handlers = {}

local function number(text)
	return tonumber(text)
end

handlers.H = function(f, now)
	local id, creator = f[2], f[3]
	local created, closes, maxRank, n =
		number(f[4]), number(f[5]), number(f[6]), number(f[7])
	local title = f[8]
	if not (id and id ~= "" and creator and created and closes and maxRank) then
		return false
	end
	if not (n and n >= Polls.MIN_OPTIONS and n <= Polls.MAX_OPTIONS) then
		return false
	end
	if not (title and trim(title) ~= "") then
		return false
	end
	heard[id] = now
	if items()[id] then
		return true
	end
	if not Polls.IsOfficer(creator) then
		return false
	end
	items()[id] = {
		id = id,
		creator = creator,
		creatorName = Polls.NameOf(creator),
		created = created,
		closes = closes,
		maxRank = maxRank,
		title = title:sub(1, Polls.TITLE_MAX),
		desc = "",
		options = {},
		expected = n,
		votes = {},
		complete = false,
	}
	return true
end

handlers.O = function(f)
	local poll, index = items()[f[2]], number(f[3])
	if not poll or poll.complete or not index then
		return false
	end
	if index < 1 or index > poll.expected or poll.options[index] then
		return false
	end
	poll.options[index] = (f[4] or ""):sub(1, Polls.OPTION_MAX)
	local count = 0
	for i = 1, poll.expected do
		if poll.options[i] then
			count = count + 1
		end
	end
	if count == poll.expected then
		poll.complete = true
		if poll.creator ~= Polls.MyGuid() then
			GL.Print(
				string.format(
					"New poll from %s: %s (open the Polls tab to vote)",
					poll.creatorName,
					poll.title
				)
			)
		end
	end
	return true
end

handlers.D = function(f)
	local poll = items()[f[2]]
	if not poll or poll.desc ~= "" then
		return false
	end
	poll.desc = (f[3] or ""):sub(1, Polls.DESC_MAX)
	return true
end

handlers.V = function(f, now)
	local poll, voter = items()[f[2]], f[3]
	local option, at = number(f[4]), number(f[5])
	if not poll or not poll.complete or not (voter and option and at) then
		return false
	end
	heard[poll.id] = now
	if not poll.options[option] or not Polls.CanVote(poll, voter) then
		return false
	end
	if at > lastWord(poll) + VOTE_SLACK then
		return false
	end
	local existing = poll.votes[voter]
	if existing and existing.at >= at then
		return true
	end
	poll.votes[voter] = {
		option = option,
		at = at,
		name = f[6] ~= "" and f[6] or Polls.NameOf(voter),
	}
	return true
end

handlers.C = function(f, now)
	local poll, at, actor = items()[f[2]], number(f[3]), f[4]
	if not poll or not at or not canManage(poll, actor) then
		return false
	end
	heard[poll.id] = now
	poll.closedAt = math.min(poll.closedAt or at, at)
	return true
end

handlers.X = function(f)
	local poll = items()[f[2]]
	if not poll or not canManage(poll, f[3]) then
		return false
	end
	items()[poll.id] = nil
	return true
end

handlers.Q = function(f, now)
	if f[2] == Polls.MyGuid() then
		return false
	end
	pendingSync = pendingSync or (now + math.random() * SYNC_JITTER)
	return true
end

handlers.Z = function(f)
	if Polls.pingToken and f[2] == Polls.pingToken then
		Polls.commStatus = "working"
	end
	return true
end

-- Applies one received message. Returns true if it was understood and
-- accepted. Unknown or malformed messages are ignored.
function Polls.Handle(text, now)
	now = now or Polls.Now()
	if type(text) ~= "string" or #text > 255 then
		return false
	end
	local fields = unpackMessage(text)
	local handler = handlers[fields[1]]
	if not handler then
		return false
	end
	local ok, accepted = pcall(handler, fields, now)
	if ok and accepted then
		fire()
		return true
	end
	return false
end

------------------------------------------------------------------------
-- Catching up
------------------------------------------------------------------------

-- Asks the guild to resend recent polls and votes.
function Polls.RequestSync()
	Polls.Send(pack("Q", Polls.MyGuid() or ""))
end

-- A ping we expect to see come back, which proves guild messages work.
function Polls.Ping()
	Polls.pingToken = string.format("%x", math.random(0, 0xFFFFFF))
	Polls.Send(pack("Z", Polls.pingToken, Polls.MyGuid() or ""))
end

-- Messages for the polls worth resending (open, or closed within a week),
-- skipping any we just heard someone else send.
function Polls.SyncMessages(now)
	now = now or Polls.Now()
	local out, count = {}, 0
	for _, poll in ipairs(Polls.List(now)) do
		local recent = Polls.Status(poll, now) == "open"
			or lastWord(poll) >= now - SYNC_DAYS * 86400
		local quiet = not heard[poll.id]
			or now - heard[poll.id] > HEARD_SUPPRESS
		if recent and quiet and count < MAX_SYNC_POLLS then
			count = count + 1
			for _, message in ipairs(Polls.EncodePoll(poll)) do
				out[#out + 1] = message
			end
		end
	end
	return out
end

-- Runs the delayed answer to someone's resend request.
function Polls.CheckSync(now)
	now = now or Polls.Now()
	if pendingSync and now >= pendingSync then
		pendingSync = nil
		for _, message in ipairs(Polls.SyncMessages(now)) do
			Polls.Send(message)
		end
		return true
	end
	return false
end

function Polls.SyncPending()
	return pendingSync ~= nil
end

------------------------------------------------------------------------
-- Wiring
------------------------------------------------------------------------

function Polls.Init()
	if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
		pcall(C_ChatInfo.RegisterAddonMessagePrefix, Polls.PREFIX)
	elseif RegisterAddonMessagePrefix then
		pcall(RegisterAddonMessagePrefix, Polls.PREFIX)
	end

	local frame = CreateFrame("Frame")
	frame:RegisterEvent("CHAT_MSG_ADDON")
	frame:RegisterEvent("PLAYER_ENTERING_WORLD")
	frame:SetScript("OnEvent", function(_, event, prefix, text, channel)
		if event == "PLAYER_ENTERING_WORLD" then
			C_Timer.After(LOGIN_DELAY, function()
				Polls.Ping()
				Polls.RequestSync()
			end)
			C_Timer.After(LOGIN_DELAY + REMIND_DELAY, function()
				local n = #Polls.OpenUnvoted()
				if n > 0 then
					GL.Print(
						string.format(
							"You have %d open poll%s to vote on (Polls tab).",
							n,
							n == 1 and "" or "s"
						)
					)
				end
			end)
		elseif prefix == Polls.PREFIX and channel == "GUILD" then
			Polls.Handle(text)
		end
	end)

	local since = 0
	frame:SetScript("OnUpdate", function(_, elapsed)
		since = since + elapsed
		if since >= OUTBOX_INTERVAL then
			since = 0
			Polls.CheckSync()
			Polls.Pump()
		end
	end)
	Polls.frame = frame
end

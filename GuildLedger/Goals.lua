-- Bank goals (officers set a gold target; progress is the balance gained
-- since) and bank requests (members ask for gold or items; officers decide).
-- Stored in GuildLedgerDB.goals: items[id], requests[id], seq, reqSeq.
-- Messages (prefix GuildLedgerEco):
--   G id title target startMoney startAt status by at
--   B id by note gold status handledBy at
-- Newest `at` wins; goals and decisions are trusted only from officers, and
-- a request is opened only by the member it names.
local _, GL = ...

local Comm = GL.Comm
local Craft = GL.Craft
local Prices = GL.Prices

local Goals = {}
GL.Goals = Goals

local ch = Craft.Channel()
local DAY = 86400
local LOGIN_DELAY = 16
local GOAL_STATUS = { active = true, done = true, cancelled = true }
local REQ_STATUS = {
	open = true,
	approved = true,
	denied = true,
	fulfilled = true,
	cancelled = true,
}

local events = GL.Util.Events()
Goals.Subscribe = events.Subscribe

function Goals.Reset() end

local function store()
	local g = GL.db.goals or {}
	GL.db.goals = g
	g.items = g.items or {}
	g.requests = g.requests or {}
	g.seq = g.seq or 0
	g.reqSeq = g.reqSeq or 0
	return g
end

local function me()
	return UnitGUID and UnitGUID("player") or nil
end

local function now()
	return time()
end

local function officer(guid)
	return guid ~= nil and GL.Polls.IsOfficer(guid) or false
end

local function nameOf(guid)
	local m = GL.db.members[guid]
	return m and m.name or "?"
end

local function clean(text, max)
	text = GL.Util.trim(tostring(text or ""))
	return text:sub(1, max)
end

------------------------------------------------------------------------
-- Goals
------------------------------------------------------------------------

local function sendGoal(g)
	ch.Send(
		Comm.Pack(
			"G",
			g.id,
			g.title,
			g.target,
			g.startMoney,
			g.startAt,
			g.status,
			g.by,
			g.at
		)
	)
end

function Goals.CreateGoal(title, target, at)
	local who = me()
	title = clean(title, 60)
	target = math.floor(tonumber(target) or 0)
	if not officer(who) or title == "" or target <= 0 then
		return nil
	end
	local s = store()
	s.seq = s.seq + 1
	at = at or now()
	local g = {
		id = s.seq .. "@" .. who,
		title = title,
		target = target,
		startMoney = GL.Bank.Balance(),
		startAt = at,
		status = "active",
		by = who,
		at = at,
	}
	s.items[g.id] = g
	sendGoal(g)
	events.fire()
	return g
end

function Goals.EndGoal(id, status, at)
	local g = store().items[id]
	if not (g and g.status == "active" and officer(me())) then
		return false
	end
	if status ~= "done" and status ~= "cancelled" then
		return false
	end
	g.status = status
	g.at = math.max(at or now(), g.at + 1)
	sendGoal(g)
	events.fire()
	return true
end

ch.On("G", function(f, sender)
	local id, title = f[2], f[3]
	local target, startMoney = tonumber(f[4]), tonumber(f[5])
	local startAt, status, by = tonumber(f[6]), f[7], f[8]
	local stamp = tonumber(f[9])
	if
		not (
			id
			and title
			and target
			and startMoney
			and startAt
			and by
			and stamp
		)
	then
		return
	end
	if title == "" or target <= 0 or not GOAL_STATUS[status] then
		return
	end
	if stamp > now() + 300 or not officer(Craft.GuidOf(sender)) then
		return
	end
	local old = store().items[id]
	if old and old.at >= stamp then
		return
	end
	store().items[id] = {
		id = id,
		title = title:sub(1, 60),
		target = target,
		startMoney = startMoney,
		startAt = startAt,
		status = status,
		by = by,
		at = stamp,
	}
	events.fire()
end)

-- Active goals first, then finished ones, each newest first.
function Goals.Goals()
	local balance = GL.Bank.Balance()
	local out = {}
	for _, g in pairs(store().items) do
		local progress = math.max(0, balance - g.startMoney)
		out[#out + 1] = {
			id = g.id,
			title = g.title,
			target = g.target,
			status = g.status,
			by = g.by,
			at = g.at,
			progress = progress,
			pct = math.min(100, math.floor(progress * 100 / g.target)),
			reached = progress >= g.target,
		}
	end
	table.sort(out, function(a, b)
		if (a.status == "active") ~= (b.status == "active") then
			return a.status == "active"
		end
		return a.at > b.at
	end)
	return out
end

function Goals.ActiveGoals()
	local n = 0
	for _, g in pairs(store().items) do
		if g.status == "active" then
			n = n + 1
		end
	end
	return n
end

------------------------------------------------------------------------
-- Requests
------------------------------------------------------------------------

local function sendRequest(r)
	ch.Send(
		Comm.Pack(
			"B",
			r.id,
			r.by,
			r.note,
			r.gold,
			r.status,
			r.handledBy or "",
			r.at
		)
	)
end

function Goals.CreateRequest(note, gold, at)
	local who = me()
	note = clean(note, 60)
	if not who or note == "" then
		return nil
	end
	local s = store()
	s.reqSeq = s.reqSeq + 1
	local r = {
		id = s.reqSeq .. "@" .. who,
		by = who,
		note = note,
		gold = math.max(0, math.floor(tonumber(gold) or 0)),
		status = "open",
		handledBy = "",
		at = at or now(),
	}
	s.requests[r.id] = r
	sendRequest(r)
	events.fire()
	return r
end

local function move(id, status, at, allowed)
	local r = store().requests[id]
	if not (r and allowed(r)) then
		return false
	end
	r.status = status
	r.handledBy = (status == "cancelled") and r.handledBy or (me() or "")
	r.at = math.max(at or now(), r.at + 1)
	sendRequest(r)
	events.fire()
	return true
end

-- status: approved, denied or fulfilled (officers).
function Goals.Decide(id, status, at)
	return move(id, status, at, function(r)
		if not officer(me()) then
			return false
		end
		return r.status == "open"
			or (r.status == "approved" and status == "fulfilled")
	end)
end

function Goals.CancelRequest(id, at)
	return move(id, "cancelled", at, function(r)
		return (r.status == "open" and r.by == me())
			or (
				(r.status == "open" or r.status == "approved") and officer(me())
			)
	end)
end

local function authorised(r, old, sender)
	if r.status == "open" then
		return old == nil and sender == r.by
	elseif r.status == "cancelled" then
		return old ~= nil
			and (old.status == "open" or old.status == "approved")
			and (sender == r.by or officer(sender))
	end
	return officer(sender)
end

local function beep()
	local kit = SOUNDKIT
	local sound = kit and (kit.READY_CHECK or kit.RAID_WARNING)
	if PlaySound and sound and GL.db.settings.requestSound ~= false then
		pcall(PlaySound, sound)
	end
end

local function announce(r)
	local who = me()
	if r.status == "open" and r.by ~= who and officer(who) then
		beep()
		GL.Print(
			string.format(
				"%s asked the bank for %s: %s.",
				nameOf(r.by),
				r.gold > 0 and Prices.Money(r.gold) or "help",
				r.note
			)
		)
	elseif r.by == who and r.status ~= "open" and r.status ~= "cancelled" then
		beep()
		GL.Print(
			string.format("Your bank request was %s: %s.", r.status, r.note)
		)
	end
end

ch.On("B", function(f, sender)
	local id, by, note = f[2], f[3], f[4]
	local gold, status, handled = tonumber(f[5]), f[6], f[7] or ""
	local stamp = tonumber(f[8])
	if not (id and by and note and gold and stamp and REQ_STATUS[status]) then
		return
	end
	if note == "" or not GL.db.members[by] or stamp > now() + 300 then
		return
	end
	local old = store().requests[id]
	if old and old.at >= stamp then
		return
	end
	local r = {
		id = id,
		by = by,
		note = note:sub(1, 60),
		gold = math.max(0, gold),
		status = status,
		handledBy = handled,
		at = stamp,
	}
	if not authorised(r, old, Craft.GuidOf(sender)) then
		return
	end
	store().requests[id] = r
	announce(r)
	events.fire()
end)

-- Open ones first (oldest first, so they are answered in order).
function Goals.Requests()
	local who = me()
	local rank =
		{ open = 1, approved = 2, denied = 3, fulfilled = 3, cancelled = 3 }
	local out = {}
	for _, r in pairs(store().requests) do
		out[#out + 1] = {
			id = r.id,
			by = r.by,
			requesterName = nameOf(r.by),
			note = r.note,
			gold = r.gold,
			status = r.status,
			at = r.at,
			mine = r.by == who,
		}
	end
	table.sort(out, function(a, b)
		if rank[a.status] ~= rank[b.status] then
			return rank[a.status] < rank[b.status]
		end
		if a.status == "open" then
			return a.at < b.at
		end
		return a.at > b.at
	end)
	return out
end

-- Open or approved but not yet handed over.
function Goals.OpenRequests()
	local n = 0
	for _, r in pairs(store().requests) do
		if r.status == "open" or r.status == "approved" then
			n = n + 1
		end
	end
	return n
end

function Goals.Prune(at)
	at = at or now()
	local s = store()
	for id, r in pairs(s.requests) do
		local age = at - r.at
		local finished = r.status ~= "open" and r.status ~= "approved"
		if age > 30 * DAY or (finished and age > 7 * DAY) then
			s.requests[id] = nil
		end
	end
	for id, g in pairs(s.items) do
		local age = at - g.at
		if age > 60 * DAY or (g.status ~= "active" and age > 7 * DAY) then
			s.items[id] = nil
		end
	end
end

-- My own active goals and open requests again, for members who missed them.
function Goals.Announce()
	Goals.Prune()
	local who, n = me(), 0
	for _, g in pairs(store().items) do
		if g.status == "active" and g.by == who then
			sendGoal(g)
		end
	end
	for _, r in pairs(store().requests) do
		if r.by == who and r.status == "open" and n < 10 then
			sendRequest(r)
			n = n + 1
		end
	end
end

function Goals.Init()
	local frame = CreateFrame("Frame")
	frame:RegisterEvent("PLAYER_ENTERING_WORLD")
	frame:SetScript("OnEvent", function()
		C_Timer.After(LOGIN_DELAY, Goals.Announce)
	end)
	Goals.frame = frame
end

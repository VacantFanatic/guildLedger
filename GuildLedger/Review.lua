-- Review suggestions: who might deserve a promotion, and who might need a
-- conversation. The addon only suggests; it never promotes or removes anyone.
local _, GL = ...

local Review = {}
GL.Review = Review

local DAY = 86400
local HOURS_PER_DAY = 24
Review.SNOOZE_DAYS = 30
Review.MIN_RAIDS_FOR_LOW = 3

Review.DEFAULTS = {
	promoteFrom = 3, -- rank index and below (higher numbers) are candidates
	activeDays = 14,
	minLevel = 30,
	minPct = 80,
	minTenure = 30,
	window = 8,
	inactiveDays = 21,
	lowPct = 40,
}

Review.STEPS = {
	activeDays = { 7, 14, 30 },
	minLevel = { 0, 20, 30, 40, 50, 60 },
	minPct = { 50, 60, 70, 80, 90 },
	minTenure = { 0, 14, 30, 60, 90 },
	window = { 4, 8, 20, 0 },
	inactiveDays = { 14, 21, 30, 60 },
	lowPct = { 25, 40, 50 },
}

local events = GL.Util.Events()

local function store()
	return GL.db.review
end

local fire = events.fire

-- Register a function that runs when rules or snoozes change.
Review.Subscribe = events.Subscribe

function Review.Rules()
	return store().rules
end

local nextIn = GL.Util.nextIn

-- Moves a numeric rule to the next value in its list.
function Review.Cycle(key)
	local steps = Review.STEPS[key]
	if not steps then
		return false
	end
	store().rules[key] = nextIn(steps, store().rules[key])
	fire()
	return true
end

-- Sets a numeric rule to one of its steps.
function Review.SetRule(key, value)
	local steps = Review.STEPS[key]
	if not steps then
		return false
	end
	for _, v in ipairs(steps) do
		if v == value then
			store().rules[key] = value
			fire()
			return true
		end
	end
	return false
end

-- Sets the "promote from" rank.
function Review.SetPromoteFrom(rank)
	store().rules.promoteFrom = rank
	fire()
end

-- Moves the "promote from" rank through the ranks the guild has.
function Review.CyclePromoteFrom()
	local ranks = GL.Polls.Ranks()
	if #ranks == 0 then
		return false
	end
	store().rules.promoteFrom = nextIn(ranks, store().rules.promoteFrom)
	fire()
	return true
end

function Review.ResetRules()
	for k, v in pairs(Review.DEFAULTS) do
		store().rules[k] = v
	end
	fire()
end

-- Hides someone from the lists for SNOOZE_DAYS.
function Review.Dismiss(key, now)
	store().dismissed[key] = (now or time()) + Review.SNOOZE_DAYS * DAY
	fire()
end

function Review.ClearDismissed()
	store().dismissed = {}
	fire()
end

local function hoursAway(e)
	if e.online then
		return 0
	end
	return e.hoursOffline
end

-- roster: entries (guid, name, classFile, rank, rankIndex, level, online,
-- hoursOffline). ctx: raids, alts ({alt = main}), joinedAt (function),
-- dismissed ({key = untilTime}), now. Returns { promote = {...}, review =
-- {...} }; each row has key, name, classFile, rank, level and reason.
function Review.Candidates(roster, rules, ctx)
	rules = rules or Review.DEFAULTS
	ctx = ctx or {}
	local now = ctx.now or time()
	local alts = ctx.alts or {}
	local raids = ctx.raids or {}
	local dismissed = ctx.dismissed or {}
	local joinedAt = ctx.joinedAt or GL.Attendance.JoinedAt

	-- one person per main
	local persons = {}
	for _, e in ipairs(roster) do
		local key = alts[e.guid] or e.guid
		local p = persons[key]
		if not p then
			p = { key = key, rep = e, away = nil }
			persons[key] = p
		end
		if e.guid == key then
			p.rep = e
		end
		local h = hoursAway(e)
		if h ~= nil and (p.away == nil or h < p.away) then
			p.away = h
		end
	end

	local attendance = {}
	if #raids > 0 then
		local rows = GL.Attendance.Compute(
			raids,
			roster,
			{ alts = alts, joinedAt = ctx.joinedAt },
			{ window = rules.window }
		)
		for _, r in ipairs(rows) do
			attendance[r.key] = r
		end
	end

	local promote, review = {}, {}
	for key, p in pairs(persons) do
		local e = p.rep
		if (dismissed[key] or 0) <= now and e.rankIndex ~= 0 then
			local row = {
				key = key,
				name = e.name,
				classFile = e.classFile,
				rank = e.rank,
				level = e.level,
			}
			local att = attendance[key]
			local active = p.away ~= nil
				and p.away < rules.activeDays * HOURS_PER_DAY
			local tenureDays = (now - joinedAt(key)) / DAY

			if
				e.rankIndex >= rules.promoteFrom
				and active
				and (e.level or 0) >= rules.minLevel
				and tenureDays >= rules.minTenure
				and (#raids == 0 or (att and att.pct >= rules.minPct))
			then
				if att then
					row.reason = string.format(
						"Attended %d of %d raids (%d%%), level %d",
						att.attended,
						att.eligible,
						att.pct,
						e.level
					)
				else
					row.reason = string.format(
						"Active, level %d. No raids recorded yet",
						e.level
					)
				end
				promote[#promote + 1] = row
			elseif
				p.away ~= nil
				and p.away >= rules.inactiveDays * HOURS_PER_DAY
			then
				row.reason = string.format(
					"Away for %d days",
					math.floor(p.away / HOURS_PER_DAY)
				)
				review[#review + 1] = row
			elseif
				att
				and att.eligible >= Review.MIN_RAIDS_FOR_LOW
				and att.pct < rules.lowPct
			then
				row.reason = string.format(
					"Attended %d of %d raids (%d%%)",
					att.attended,
					att.eligible,
					att.pct
				)
				review[#review + 1] = row
			end
		end
	end
	local function byName(a, b)
		return a.name:lower() < b.name:lower()
	end
	table.sort(promote, byName)
	table.sort(review, byName)
	return { promote = promote, review = review }
end

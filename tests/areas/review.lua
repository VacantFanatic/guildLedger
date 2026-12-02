-- RunReviewTests
local ns, check, frames, Frame = ...

function RunReviewTests()
	local Rv = ns.Review
	local db = GuildLedgerDB
	local DAY = 86400
	local NOW = 1800000000
	local rules = {}
	for k, v in pairs(Rv.DEFAULTS) do
		rules[k] = v
	end
	rules.promoteFrom = 3
	local function who(guid, name, extra)
		local e = {
			guid = guid,
			name = name,
			rank = "Member",
			rankIndex = 3,
			level = 40,
			classFile = "DRUID",
			online = false,
			hoursOffline = 24,
		}
		for k, v in pairs(extra or {}) do
			e[k] = v
		end
		return e
	end
	local function raid(id, present)
		local p = {}
		for _, g in ipairs(present) do
			p[g] = { name = g }
		end
		return { id = id, t = NOW - (20 - id) * DAY, present = p, signedUp = {} }
	end
	local function raids(n, presentFor)
		local out = {}
		for i = 1, n do
			out[i] = raid(i, presentFor(i))
		end
		return out
	end
	local joined = function()
		return NOW - 100 * DAY
	end
	local function run(roster, rs, extra)
		local ctx = {
			raids = rs,
			alts = {},
			joinedAt = joined,
			now = NOW,
			dismissed = {},
		}
		for k, v in pairs(extra or {}) do
			ctx[k] = v
		end
		return Rv.Candidates(roster, rules, ctx)
	end

	-- promotion needs every rule
	local always = raids(8, function()
		return { "A", "B", "C", "D" }
	end)
	local m = run({ who("A", "Aa") }, always)
	check(
		#m.promote == 1 and #m.review == 0,
		"a keen active member is suggested"
	)
	check(
		m.promote[1].reason:find("8 of 8 raids (100%)", 1, true) ~= nil,
		"the reason shows the attendance"
	)
	check(
		#run({ who("A", "Aa", { rankIndex = 2 }) }, always).promote == 0,
		"members above the promote-from rank are left out"
	)
	check(
		#run({ who("A", "Aa", { level = 29 }) }, always).promote == 0,
		"level just under the limit fails"
	)
	check(
		#run({ who("A", "Aa", { level = 30 }) }, always).promote == 1,
		"level exactly at the limit passes"
	)
	check(
		#run({ who("A", "Aa", { hoursOffline = 14 * 24 }) }, always).promote
			== 0,
		"offline exactly the active window fails"
	)
	check(
		#run({ who("A", "Aa", { hoursOffline = 14 * 24 - 1 }) }, always).promote
			== 1,
		"just inside the active window passes"
	)
	check(
		#run({ who("A", "Aa", { online = true }) }, always).promote == 1,
		"online counts as active"
	)
	check(#run({ who("A", "Aa") }, always, {
		joinedAt = function()
			return NOW - 29 * DAY
		end,
	}).promote == 0, "tenure just under the limit fails")
	local seven = raids(10, function(i)
		return i <= 8 and { "A" } or {}
	end)
	rules.window = 10
	check(
		#run({ who("A", "Aa") }, seven).promote == 1,
		"80% needs 80%: 8 of 10 passes"
	)
	rules.window = 8
	local low = raids(5, function(i)
		return i <= 3 and { "A" } or {}
	end)
	rules.window = 5
	check(
		#run({ who("A", "Aa") }, low).promote == 0,
		"60% attendance fails 80%"
	)
	rules.window = 8
	local none = run({ who("A", "Aa") }, {})
	check(
		#none.promote == 1
			and none.promote[1].reason:find("No raids recorded", 1, true),
		"no raid data: judged on activity and says so"
	)
	check(
		#run({ who("A", "Aa", { rankIndex = 0 }) }, {}).promote == 0,
		"guild master is skipped"
	)

	-- review flags
	local away = run({ who("A", "Aa", { hoursOffline = 25 * 24 }) }, {})
	check(
		#away.review == 1 and away.review[1].reason == "Away for 25 days",
		"away too long"
	)
	check(
		#run({ who("A", "Aa", { hoursOffline = 21 * 24 }) }, {}).review == 1,
		"exactly at the away limit flags"
	)
	check(
		#run({ who("A", "Aa", { hoursOffline = 21 * 24 - 1 }) }, {}).review == 0,
		"just under the away limit does not"
	)
	local skipper = raids(8, function(i)
		return i <= 2 and { "A" } or {}
	end)
	local lowRun = run({ who("A", "Aa") }, skipper)
	check(
		#lowRun.review == 1
			and lowRun.review[1].reason:find("2 of 8 raids (25%)", 1, true),
		"low attendance flagged"
	)
	local two = raids(2, function()
		return {}
	end)
	check(#run({ who("A", "Aa") }, two).review == 0, "too few raids to judge")

	-- alts count as their main
	local roster =
		{ who("M", "Main"), who("X", "Altchar", { hoursOffline = 400 * 24 }) }
	local withAlt = run(
		roster,
		raids(8, function()
			return { "X" }
		end),
		{ alts = { X = "M" } }
	)
	check(
		#withAlt.promote == 1 and withAlt.promote[1].name == "Main",
		"a main is credited with the alt's raids and shown once"
	)
	check(#withAlt.review == 0, "an inactive alt does not flag the main")

	-- snooze
	local dis = run({ who("A", "Aa") }, always, { dismissed = { A = NOW + 1 } })
	check(#dis.promote == 0, "a dismissed person is hidden")
	dis = run({ who("A", "Aa") }, always, { dismissed = { A = NOW } })
	check(#dis.promote == 1, "a snooze that has run out no longer hides")

	-- rules and dismiss storage
	db.review = { rules = {}, dismissed = {} }
	for k, v in pairs(Rv.DEFAULTS) do
		db.review.rules[k] = v
	end
	Rv.Cycle("activeDays")
	check(db.review.rules.activeDays == 30, "cycle moves to the next step")
	Rv.Cycle("activeDays")
	check(db.review.rules.activeDays == 7, "cycle wraps")
	check(not Rv.Cycle("nope"), "unknown rule refused")
	Rv.ResetRules()
	check(db.review.rules.activeDays == 14, "reset restores the defaults")
	Rv.Dismiss("K", NOW)
	check(db.review.dismissed.K == NOW + 30 * DAY, "dismiss snoozes 30 days")
	Rv.ClearDismissed()
	check(next(db.review.dismissed) == nil, "dismissed can be cleared")

	-- the tab
	local V = ns.ReviewView
	local panel = V.Build(CreateFrame("Frame"))
	panel:Show()
	check(V.GetModel().promote ~= nil, "tab builds its lists")
	local savedMembers = db.members
	check(
		ns.Permissions.FEATURES.review ~= nil,
		"review is a permission feature"
	)
	db.members = savedMembers
end
RunReviewTests()

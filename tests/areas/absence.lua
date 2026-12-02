-- RunAbsenceTests
local ns, check, frames, Frame = ...

function RunAbsenceTests()
	local A = ns.Absences
	local V = ns.AbsenceView
	local db = GuildLedgerDB
	local savedMembers, savedAlts = db.members, db.alts
	db.absences = {}
	db.members = { G1 = { name = "Mem One" }, G2 = { name = "Mem Two" } }
	db.alts = { ALT = "G1" }
	local DAY = 86400
	local NOW = 1800000000
	local today = A.DayOf(NOW)

	check(
		A.ValidDay("2026-12-20") and not A.ValidDay("2026-13-01"),
		"day validation"
	)
	check(not A.ValidDay("12-20") and not A.ValidDay(nil), "bad days refused")
	check(
		A.DayText({ year = 2026, month = 3, day = 9 }) == "2026-03-09",
		"day text"
	)
	check(A.Add("", "2026-12-01", "2026-12-02") == nil, "a member is needed")
	local _, why = A.Add("G1", "2026-12-05", "2026-12-01")
	check(why:find("before the start", 1, true), "end before start refused")
	_, why = A.Add("G1", nil, "2026-12-01")
	check(why == "Pick both dates.", "both dates needed")
	_, why = A.Add("G1", "2026-12-01", "2026-12-02", ("n"):rep(81))
	check(why:find("at most 80", 1, true), "note length")

	local e = A.Add("G1", "2026-12-10", "2026-12-20", "  holiday ", NOW)
	check(e.note == "holiday", "note is trimmed")
	check(A.IsAway("G1", "2026-12-10") == e, "first day is away")
	check(A.IsAway("G1", "2026-12-20") == e, "last day is away")
	check(A.IsAway("G1", "2026-12-09") == nil, "day before is not")
	check(A.IsAway("G1", "2026-12-21") == nil, "day after is not")
	check(A.IsAway("ALT", "2026-12-15") == e, "an alt is away with its main")
	check(A.IsAway("G2", "2026-12-15") == nil, "others are not away")
	check(A.IsAway(nil, "2026-12-15") == nil, "no guid, no answer")
	check(A.UntilText(e) == "Away until 12-20", "until text")
	local e2 = A.Add("G1", "2026-11-01", "2026-11-02", "", NOW)
	check(A.For("G1")[1] == e2, "notices stay in date order")

	-- upcoming
	db.absences = {}
	local soon =
		A.Add("G1", A.DayOf(NOW + 2 * DAY), A.DayOf(NOW + 4 * DAY), "", NOW)
	A.Add("G2", A.DayOf(NOW - DAY), A.DayOf(NOW + DAY), "running", NOW)
	A.Add("G2", A.DayOf(NOW + 30 * DAY), A.DayOf(NOW + 31 * DAY), "", NOW)
	A.Add("G1", A.DayOf(NOW - 10 * DAY), A.DayOf(NOW - 5 * DAY), "", NOW)
	local up = A.Upcoming(14, NOW)
	check(
		#up == 2 and up[1].name == "Mem Two" and up[2].name == "Mem One",
		"upcoming: running and soon, in order"
	)
	check(up[1].note == "running", "upcoming keeps notes")
	-- old notices are cleaned up when adding
	A.Add(
		"G2",
		A.DayOf(NOW + 100 * DAY),
		A.DayOf(NOW + 101 * DAY),
		"",
		NOW + 90 * DAY
	)
	check(
		#A.For("G1") == 1 and A.For("G1")[1] == soon or #A.For("G1") == 0,
		"expired notices are pruned"
	)

	-- removing
	db.absences = {}
	local r = A.Add("G1", "2026-12-01", "2026-12-02", "", NOW)
	check(A.Remove("G1", r) and not A.Remove("G1", r), "remove once")
	check(db.absences.G1 == nil, "an empty list is dropped")

	-- effect on sign-ups
	local Sg = ns.Signups
	db.absences = {}
	A.Add("G2", "2026-12-01", "2026-12-31", "", NOW)
	local roster = {
		{ guid = "G1", name = "Mem One", online = true, rankIndex = 3 },
		{ guid = "G2", name = "Mem Two", online = true, rankIndex = 3 },
	}
	local plain = Sg.Build({ invites = {} }, { roster = roster })
	check(
		#plain.notSignedUp == 2 and #plain.away == 0,
		"without a check both are missing"
	)
	local checked = Sg.Build({ invites = {} }, {
		roster = roster,
		isAway = function(g)
			return A.IsAway(g, "2026-12-15") ~= nil
		end,
	})
	check(
		#checked.notSignedUp == 1
			and checked.notSignedUp[1].guid == "G1"
			and #checked.away == 1,
		"an away member is left out of the missing list"
	)

	-- effect on role fit
	local Rl = ns.Roles
	local comp = Rl.Compose({
		{
			guid = "G1",
			name = "A",
			classFile = "WARRIOR",
			level = 60,
			online = true,
		},
		{
			guid = "G2",
			name = "B",
			classFile = "WARRIOR",
			level = 60,
			online = true,
		},
	}, {
		skipAway = true,
		isAway = function(g)
			return g == "G2"
		end,
	})
	check(
		comp.total == 1 and comp.skippedAway == 1,
		"role fit skips away members"
	)
	comp = Rl.Compose({
		{
			guid = "G2",
			name = "B",
			classFile = "WARRIOR",
			level = 60,
			online = true,
		},
	}, {
		skipAway = false,
		isAway = function()
			return true
		end,
	})
	check(comp.total == 1, "the setting turns skipping off")

	-- effect on attendance
	local At = ns.Attendance
	db.absences = {}
	local raids = {}
	for i = 1, 4 do
		raids[i] = {
			id = i,
			t = NOW + i * DAY,
			present = i <= 2 and { G1 = { name = "x" } } or {},
			signedUp = {},
		}
	end
	local rows = At.Compute(
		raids,
		{ { guid = "G1", name = "A", level = 60 } },
		{
			joinedAt = function()
				return 0
			end,
		},
		{}
	)
	check(rows[1].eligible == 4 and rows[1].attended == 2, "no notices: 2 of 4")
	A.Add("G1", A.DayOf(NOW + 3 * DAY), A.DayOf(NOW + 4 * DAY), "", NOW)
	rows = At.Compute(raids, { { guid = "G1", name = "A", level = 60 } }, {
		joinedAt = function()
			return 0
		end,
	}, {})
	check(
		rows[1].eligible == 2 and rows[1].pct == 100,
		"raids inside an absence are not counted against them"
	)

	-- the panel
	V.Open("G1", "Mem One")
	check(GuildLedgerAbsence.shown == true, "panel opens")
	local _, bad = nil, V.Save()
	check(
		bad == nil and V.GetState().message == "Pick both dates.",
		"panel asks for dates"
	)
	local st = V.GetState()
	st.from, st.to = "2026-12-01", "2026-12-03"
	check(V.Save() ~= nil, "panel saves")
	local entry = A.For("G1")[1]
	V.Remove(entry)
	check(A.For("G1")[1] == entry, "first remove click only asks")
	V.Remove(entry)
	check(A.For("G1")[1] ~= entry, "second click removes")
	GuildLedgerAbsence:Hide()

	-- profile line
	db.absences = {}
	A.Add("G1", A.DayOf(time() - DAY), A.DayOf(time() + 3 * DAY), "", NOW)
	check(A.IsAway("G1", time()) ~= nil, "away now")
	db.members, db.alts = savedMembers, savedAlts
	db.absences = {}
end
RunAbsenceTests()

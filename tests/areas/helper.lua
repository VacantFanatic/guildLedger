-- RunHelperTests
local ns, check, frames, Frame = ...

function RunHelperTests()
	local R = ns.Roster
	check(R.IsActive({ online = true }, 1), "online is active")
	check(
		R.IsActive({ hoursOffline = 23 }, 1),
		"seen within the window is active"
	)
	check(
		not R.IsActive({ hoursOffline = 24 }, 1),
		"exactly at the window is not"
	)
	check(not R.IsActive({}, 14), "unknown last seen is not active")
	local saved = GuildLedgerDB.members
	GuildLedgerDB.members = {
		A = { name = "A", rankIndex = 2 },
		B = { name = "B", rankIndex = 1, left = 5 },
	}
	check(
		R.RankOf("A") == 2 and R.RankOf("B") == nil and R.RankOf("C") == nil,
		"rank of members who are in the guild"
	)
	GuildLedgerDB.members = saved
	GuildLedgerDB.polls.officerRank = 2
	check(
		R.OfficerRank() == 2 and ns.Polls.OfficerRank() == 2,
		"officer rank is shared with polls"
	)
	GuildLedgerDB.polls.officerRank = 1
	local w = ns.Schedule.WallFromInfo({
		year = 2026,
		month = 12,
		monthDay = 5,
		hour = 20,
	})
	check(
		w.day == 5 and w.minute == 0 and w.hour == 20,
		"wall time from an opened event"
	)
	check(
		ns.Schedule.WallFromInfo(nil) == nil
			and ns.Schedule.WallFromInfo({}) == nil,
		"no time, no wall"
	)
end
RunHelperTests()

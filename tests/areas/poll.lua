-- RunPollTests
local ns, check, frames, Frame = ...

function RunPollTests()
	local P = ns.Polls
	local V = ns.PollsView
	local db = GuildLedgerDB
	local savedMembers = db.members
	db.members = {
		GM = { name = "Boss One", rank = "Guild Master", rankIndex = 0 },
		OFF = { name = "Offi Cer", rank = "Officer", rankIndex = 1 },
		M1 = { name = "Mem One", rank = "Member", rankIndex = 3 },
		M2 = { name = "Mem Two", rank = "Member", rankIndex = 3 },
		GONE = { name = "Gone Guy", rank = "Member", rankIndex = 3, left = 1 },
	}
	db.polls = { items = {}, officerRank = 1 }
	local me = "OFF"
	UnitGUID = function()
		return me
	end
	local sent = {}
	P.transport = function(text)
		sent[#sent + 1] = text
		return true
	end
	local function flush()
		local n = 0
		while P.OutboxSize() > 0 do
			P.Pump()
			n = n + 1
		end
		return n
	end
	local function deliver(list)
		for _, text in ipairs(list) do
			P.Handle(text, 1000)
		end
	end
	local NOW = 1000000

	check(P.IsOfficer("OFF") and P.IsOfficer("GM"), "officers are ranks 0-1")
	check(not P.IsOfficer("M1"), "members are not officers")
	check(not P.IsOfficer("GONE"), "members who left are not officers")
	check(P.RankName(P.EVERYONE) == "Everyone", "everyone label")
	check(P.RankName(3) == "Member", "rank name from the roster")

	-- validation
	check(
		not P.Validate({ title = "", options = { "a", "b" } }),
		"title needed"
	)
	check(
		not P.Validate({ title = "x", options = { "a", "  " } }),
		"two real options needed"
	)
	check(not P.Validate({
		title = "x",
		options = { "1", "2", "3", "4", "5", "6", "7" },
	}), "at most six options")
	check(
		not P.Validate({ title = ("x"):rep(61), options = { "a", "b" } }),
		"title length limit"
	)
	local okv, opts = P.Validate({ title = "x", options = { " a ", "", "b" } })
	check(okv and #opts == 2 and opts[1] == "a", "options are trimmed")

	-- creating
	me = "M1"
	local denied, why =
		P.Create({ title = "Nope", options = { "a", "b" } }, NOW)
	check(
		denied == nil
			and why
				== "Only Officer and above can create polls. Ask an officer.",
		"members cannot create polls"
	)
	me = "OFF"
	local poll = P.Create({
		title = "Raid night~?",
		desc = "100% sure\nline",
		options = { "Tuesday", "Wed 100%", "Thu~" },
		maxRank = 3,
		duration = 3600,
	}, NOW)
	check(poll and poll.complete and poll.closes == NOW + 3600, "poll created")
	check(poll.creatorName == "Offi Cer", "creator name stored")
	local count = flush()
	check(count == 5 and #sent == 5, "header, 3 options, description sent")
	for _, text in ipairs(sent) do
		check(#text <= 250, "message fits: " .. text:sub(1, 12))
	end

	-- another client rebuilds it from the messages
	local original = db.polls.items
	db.polls.items = {}
	deliver(sent)
	local copy = db.polls.items[poll.id]
	check(copy and copy.complete, "receiver completes the poll")
	check(
		copy.title == "Raid night~?" and copy.desc == "100% sure\nline",
		"special characters survive"
	)
	check(
		copy.options[2] == "Wed 100%" and copy.options[3] == "Thu~",
		"options survive"
	)
	check(copy.maxRank == 3 and copy.creator == "OFF", "settings survive")
	-- options out of order still complete the poll
	db.polls.items = {}
	local reordered = { sent[1], sent[4], sent[2], sent[3], sent[5] }
	deliver(reordered)
	check(
		db.polls.items[poll.id] and db.polls.items[poll.id].complete,
		"options arriving out of order"
	)
	db.polls.items = original

	-- voting
	me = "M1"
	check(P.Vote(poll.id, 2, NOW + 10), "member votes")
	me = "M2"
	check(P.Vote(poll.id, 1, NOW + 20), "second member votes")
	me = "OFF"
	check(P.Vote(poll.id, 1, NOW + 30), "officer votes")
	local t = P.Tally(poll)
	check(
		t.total == 3 and t.counts[1] == 2 and t.counts[2] == 1,
		"tally counts"
	)
	check(
		#t.leaders == 1 and t.leaders[1] == 1 and t.myVote == 1,
		"tally leader and own vote"
	)
	check(t.voters[1][1] == "Mem Two", "voter names sorted")
	me = "M1"
	P.Vote(poll.id, 3, NOW + 40)
	t = P.Tally(poll)
	check(t.counts[2] == 0 and t.counts[3] == 1, "changing a vote moves it")
	check(not P.Vote(poll.id, 9, NOW + 50), "vote for a missing option refused")
	me = "GONE"
	local noVote, noWhy = P.Vote(poll.id, 1, NOW + 50)
	check(
		not noVote and noWhy == "You cannot vote in this poll.",
		"people outside the guild cannot vote"
	)
	me = "M1"
	local late, lateWhy = P.Vote(poll.id, 1, NOW + 4000)
	check(
		not late and lateWhy == "That poll is closed.",
		"no votes after the end"
	)
	local unvoted = P.OpenUnvoted(NOW + 100)
	check(#unvoted == 0, "voted polls are not reminders")
	me = "M2"
	P.Vote(poll.id, 1, NOW + 60)
	poll.votes.M2 = nil
	check(#P.OpenUnvoted(NOW + 100) == 1, "unvoted open polls are reminders")
	P.Vote(poll.id, 1, NOW + 60)

	-- the messages a vote sends are accepted by others
	sent = {}
	flush()
	local votesSent = {}
	for _, text in ipairs(sent) do
		if text:sub(1, 1) == "V" then
			votesSent[#votesSent + 1] = text
		end
	end
	check(#votesSent >= 4, "each vote was sent")
	local before = P.Tally(poll).total
	poll.votes = {}
	deliver(votesSent)
	check(P.Tally(poll).total == before, "votes rebuild from messages")
	deliver(votesSent)
	check(P.Tally(poll).total == before, "repeated votes do not double count")
	-- an older vote does not replace a newer one
	P.Handle(P.EncodeVote(poll.id, "M1", 1, NOW + 1, "Mem One"), 1000)
	check(
		poll.votes.M1.option == 3,
		"an older vote does not override a newer one"
	)

	-- forged messages
	local items = db.polls.items
	check(
		not P.Handle(
			P.EncodeVote(poll.id, "GONE", 1, NOW + 50, "Gone Guy"),
			1000
		),
		"vote from a non-member is ignored"
	)
	check(
		not P.Handle(P.EncodeVote(poll.id, "M1", 7, NOW + 50, "x"), 1000),
		"vote for a missing option is ignored"
	)
	check(
		not P.Handle(P.EncodeVote(poll.id, "M1", 1, NOW + 99999, "x"), 1000),
		"vote long after the end is ignored"
	)
	local forged = {
		id = "f1",
		creator = "M1",
		created = NOW,
		closes = NOW + 99,
		maxRank = 99,
		options = { "a", "b" },
		title = "Fake",
		desc = "",
	}
	check(
		not P.Handle(P.EncodeHeader(forged), 1000) and not items.f1,
		"polls from non-officers are ignored"
	)
	check(
		not P.Handle(P.EncodeClose(poll.id, NOW + 5, "M2"), 1000)
			and not poll.closedAt,
		"close from a stranger is ignored"
	)
	check(
		not P.Handle(P.EncodeDelete(poll.id, "M2"), 1000) and items[poll.id],
		"delete from a stranger is ignored"
	)
	check(not P.Handle("garbage", 1000), "garbage is ignored")
	check(not P.Handle("H~x", 1000), "short header is ignored")
	check(not P.Handle(("A"):rep(300), 1000), "oversize message is ignored")
	check(not P.Handle(nil, 1000), "nil message is ignored")

	-- closing
	me = "M1"
	local noClose, closeWhy = P.Close(poll.id, NOW + 70)
	check(
		not noClose and closeWhy:find("creator or the guild master", 1, true),
		"members cannot close"
	)
	check(not P.CanManage(poll), "members cannot manage")
	me = "GM"
	check(P.CanManage(poll), "guild master can manage any poll")
	check(P.Close(poll.id, NOW + 80), "guild master closes")
	check(poll.closedAt == NOW + 80, "closing time kept")
	check(P.Status(poll, NOW + 90) == "closed", "closed status")
	check(not P.Close(poll.id, NOW + 90), "cannot close twice")
	me = "OFF"
	check(not P.Vote(poll.id, 1, NOW + 90), "no votes after closing")
	check(#P.List(NOW + 90) == 1, "list holds the poll")

	-- ordering of the list
	local second = P.Create({
		title = "Second",
		options = { "y", "n" },
		duration = 7200,
	}, NOW + 100)
	local third = P.Create({
		title = "Third",
		options = { "y", "n" },
		duration = 600,
	}, NOW + 100)
	local list = P.List(NOW + 200)
	check(
		list[1].id == third.id
			and list[2].id == second.id
			and list[3].id == poll.id,
		"open polls first, soonest end first, then closed"
	)

	-- catching up
	flush()
	sent = {}
	P.RequestSync()
	flush()
	check(sent[1]:sub(1, 2) == "Q~", "sync request sent")
	local mine = P.SyncMessages(NOW + 200)
	check(#mine >= 9, "resend covers every recent poll")
	me = "OFF"
	P.Handle(sent[1], NOW + 200)
	check(not P.SyncPending(), "own request is not answered")
	me = "M2"
	P.Handle(sent[1], NOW + 200)
	check(P.SyncPending(), "someone else's request is answered later")
	check(not P.CheckSync(NOW + 200 - 1), "answer waits for the delay")
	sent = {}
	check(P.CheckSync(NOW + 220), "answer goes out after the delay")
	flush()
	check(#sent >= 9, "resent messages queued and sent")
	P.Handle(P.EncodeVote(third.id, "M1", 1, NOW + 150, "Mem One"), NOW + 300)
	check(
		#P.SyncMessages(NOW + 305) < #mine + 1,
		"recently heard polls are not resent"
	)

	-- guild messages health
	P.Ping()
	flush()
	check(P.commStatus == "untested", "untested until the ping returns")
	P.Handle("Z~" .. P.pingToken .. "~OFF", 1000)
	check(P.commStatus == "working", "ping heard back")
	P.transport = function()
		return false, "no guild"
	end
	P.Send("Q~x")
	P.Pump()
	check(P.commStatus == "failed: no guild", "send failure shown")
	P.transport = function(text)
		sent[#sent + 1] = text
		return true
	end

	-- officer rank
	P.SetOfficerRank(0)
	check(not P.IsOfficer("OFF") and P.IsOfficer("GM"), "officer rank moves")
	P.CycleOfficerRank()
	check(P.OfficerRank() == 1, "cycling rank goes down the list")
	P.CycleOfficerRank()
	check(P.OfficerRank() == 3, "cycling rank continues")
	P.CycleOfficerRank()
	check(P.OfficerRank() == 0, "cycling rank wraps")
	P.SetOfficerRank(1)

	-- the view
	check(V.Duration(30) == "now", "duration under a minute")
	check(V.Duration(150) == "2m", "duration in minutes")
	check(V.Duration(3700) == "1h 1m", "duration in hours")
	check(V.Duration(90000) == "1d 1h", "duration in days")
	local panel = V.Build(CreateFrame("Frame"))
	panel:Show()
	V.Refresh()
	check(#V.GetState().list == 3, "list holds the polls")
	me = "OFF"
	V.OpenCreate()
	V.Create()
	check(
		V.GetState().createMessage == "Give the poll a title.",
		"create form explains a missing title"
	)
	local live = P.Create({ title = "Live", options = { "y", "n" } })
	V.OpenPoll(live.id)
	check(V.GetState().pollId == live.id, "detail opens")
	V.Vote(2)
	check(live.votes.OFF and live.votes.OFF.option == 2, "view votes")
	V.Close()
	check(live.closedAt ~= nil, "view closes")
	V.Delete()
	check(P.Get(live.id) ~= nil, "first delete click only asks")
	V.Delete()
	check(P.Get(live.id) == nil, "second delete click deletes")
	flush()

	db.members = savedMembers
	P.transport = nil
end
RunPollTests()

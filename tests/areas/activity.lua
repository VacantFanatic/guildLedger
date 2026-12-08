-- RunActivityTests
local ns, check, frames, Frame = ...

function RunActivityTests()
	local A = ns.Activity
	local V = ns.ActivityView
	local db = GuildLedgerDB
	db.activity = { slots = {} }
	A.stats = { merged = 0, received = 0, lastSync = nil, peers = {} }
	A.check = nil
	local HOUR = 3600
	-- Monday 2023-11-13 00:00 UTC, so the weekdays below are known.
	local MON = 1699833600
	local NOW = MON + 3 * 86400 + 10 * HOUR
	local function utc(t)
		return os.date("!*t", t)
	end
	local function slotAt(day, hour)
		return A.SlotOf(MON + (day - 1) * 86400 + hour * HOUR)
	end
	local function list(total, online)
		local out = {}
		for i = 1, total do
			out[i] = {
				guid = "G" .. i,
				name = "M" .. i,
				rank = "Member",
				rankIndex = 3,
				level = 20,
				online = i <= online,
				hoursOffline = i > online and 5 or nil,
			}
		end
		return out
	end

	-- time of day
	check(
		A.Daypart(5) == 4
			and A.Daypart(6) == 1
			and A.Daypart(11) == 1
			and A.Daypart(12) == 2
			and A.Daypart(16) == 2
			and A.Daypart(17) == 3
			and A.Daypart(21) == 3
			and A.Daypart(22) == 4
			and A.Daypart(23) == 4
			and A.Daypart(0) == 4,
		"dayparts: morning 6-12, afternoon 12-17, evening 17-22, late 22-6"
	)
	local function cell(day, hour)
		local d, p = A.Cell(slotAt(day, hour), utc)
		return d * 10 + p
	end
	check(cell(1, 9) == 11, "Monday 09:00 is Monday morning")
	check(cell(1, 23) == 14, "Monday 23:00 is Monday late evening")
	check(
		cell(2, 3) == 14,
		"Tuesday 03:00 still belongs to Monday's late evening"
	)
	check(cell(1, 3) == 74, "Monday 03:00 belongs to Sunday's late evening")
	check(cell(7, 12) == 72, "Sunday 12:00 is Sunday afternoon")
	check(cell(5, 18) == 53, "Friday 18:00 is Friday evening")

	-- recording
	check(A.Record({}, NOW) == nil, "an empty roster is not recorded")
	local slot, value, rose = A.Record(list(10, 4), NOW)
	check(
		slot == A.SlotOf(NOW) and value == 4 and rose,
		"the online count is stored for the current hour"
	)
	check(A.OutboxSize() > 0, "a new reading is queued to share")
	_, value, rose = A.Record(list(10, 2), NOW + 60)
	check(value == 4 and not rose, "a lower count in the same hour is ignored")
	_, value, rose = A.Record(list(10, 7), NOW + 120)
	check(value == 7 and rose, "a higher count raises the hour's peak")
	_, _, rose = A.Record(list(10, 3), NOW + HOUR)
	check(
		db.activity.slots[A.SlotOf(NOW) + 1] == 3 and rose,
		"the next hour gets its own slot"
	)

	-- merging
	local s = A.SlotOf(NOW)
	db.activity = { slots = {} }
	check(A.Merge({ [s] = 5, [s - 1] = 8 }, NOW) == 2, "merge adds new hours")
	check(A.Merge({ [s] = 5, [s - 1] = 8 }, NOW) == 0, "merge is idempotent")
	check(A.Merge({ [s] = 4 }, NOW) == 0, "merge never lowers a value")
	check(
		A.Merge({ [s] = 9 }, NOW) == 1 and db.activity.slots[s] == 9,
		"merge keeps the larger value"
	)
	check(
		A.Merge(
			{ [s - 3] = 0, [s - 4] = -2, [s - 5] = 2.5, [s - 6] = "x" },
			NOW
		) == 0,
		"zero, negative, fractional and non-numeric values are ignored"
	)
	check(
		A.Merge({ [s - A.SLOTS_KEPT - 5] = 3, [s + 50] = 3 }, NOW) == 0,
		"hours outside the kept window are ignored"
	)
	A.Merge({ [s - 10] = 5000 }, NOW)
	check(db.activity.slots[s - 10] == A.MAX_ONLINE, "absurd counts are capped")
	db.activity.slots[s - A.SLOTS_KEPT - 20] = 3
	A.Prune(NOW)
	check(
		db.activity.slots[s - A.SLOTS_KEPT - 20] == nil
			and db.activity.slots[s] == 9,
		"prune drops hours older than 12 weeks and keeps the rest"
	)

	-- the grid: Monday mornings of two weeks, averaged
	db.activity = { slots = {} }
	A.Merge({
		[slotAt(1, 8)] = 10,
		[slotAt(1, 9)] = 20,
		[slotAt(1, 8) - 168] = 3,
		[slotAt(3, 18)] = 6,
	}, NOW)
	local cells, top, weeks = A.Grid(utc)
	check(
		cells[1][1]
			and cells[1][1].avg == 11
			and cells[1][1].peak == 20
			and cells[1][1].hours == 3,
		"a cell averages the hours with data and keeps the peak"
	)
	check(
		cells[3][3] and cells[3][3].avg == 6 and cells[2][1] == nil,
		"cells without data stay empty"
	)
	check(top == 11 and weeks == 1, "top average and weeks covered")

	-- encoding
	local function same(a, b)
		for k, v in pairs(a) do
			if b[k] ~= v then
				return false
			end
		end
		for k in pairs(b) do
			if a[k] == nil then
				return false
			end
		end
		return true
	end
	db.activity = { slots = {} }
	local want = {}
	for i = 0, 99 do
		if i % 7 ~= 3 then
			want[s - 300 + i] = 1 + i % 40
		end
	end
	want[s - 20] = 12
	want[s - 18] = 999
	A.Merge(want, NOW)
	local messages = A.Encode("S", s - 400, s)
	local got, long = {}, false
	for _, text in ipairs(messages) do
		long = long or #text > 255
		for k, v in pairs(A.DecodeRun(text)) do
			if v > 0 then
				got[k] = v
			end
		end
	end
	check(#messages > 1 and not long, "a long range is split to fit the limit")
	check(same(got, want), "encoding then decoding returns the same hours")
	check(#A.Encode("S", s + 5, s + 9) == 0, "an empty range sends nothing")
	check(
		A.DecodeRun("S~abc~100~1,x,3") == nil
			and A.DecodeRun("S~abc~zz~1,2") == nil
			and A.DecodeRun("S~abc~100~-4") == nil
			and A.DecodeRun("S~abc") == nil,
		"malformed runs do not decode"
	)

	-- receiving
	local sent = {}
	A.transport = function(text)
		sent[#sent + 1] = text
		return true
	end
	local function flush()
		local n = 0
		while A.OutboxSize() > 0 do
			A.Pump()
			n = n + 1
		end
		local out = sent
		sent = {}
		return out, n
	end
	flush()
	local function as(c, fn)
		local savedDb, savedToken, savedCheck = db.activity, A.token, A.check
		db.activity, A.token, A.check = { slots = c.slots }, c.token, c.check
		local savedSync = A.SwapSync(c.sync)
		fn()
		c.sync = A.SwapSync(savedSync)
		c.slots, c.check = db.activity.slots, A.check
		db.activity, A.token, A.check = savedDb, savedToken, savedCheck
	end
	local alice = { slots = {}, token = "aaa" }
	local bob = { slots = {}, token = "bbb" }
	local carol = { slots = {}, token = "ccc" }
	as(alice, function()
		A.Merge(want, NOW)
	end)
	as(bob, function()
		check(not A.Handle("nonsense", NOW), "unknown messages are ignored")
		check(not A.Handle(nil, NOW), "non-text is ignored")
		check(
			not A.Handle(
				"S~ccc~" .. (s - 1) .. "~" .. string.rep("1,", 200),
				NOW
			),
			"oversized messages are ignored"
		)
		check(
			not A.Handle("S~ccc~" .. (s - 1) .. "~4,x", NOW),
			"a malformed update is ignored"
		)
		check(
			not A.Handle("S~bbb~" .. (s - 1) .. "~4", NOW),
			"our own echo is ignored"
		)
		check(
			next(db.activity.slots) == nil,
			"nothing was merged from bad input"
		)
		check(
			A.Handle("S~ccc~" .. (s - 1) .. "~4,6", NOW, "Carol-Smith")
				and db.activity.slots[s - 1] == 4
				and db.activity.slots[s] == 6,
			"a good update is merged"
		)
		check(
			A.stats.peers.ccc and A.stats.peers.ccc.name == "Carol-Smith",
			"the sender is remembered"
		)
		check(A.commStatus == "working", "receiving marks sharing as working")
	end)

	-- catching up by day summaries: bob is new, alice has data
	local function copy(t)
		local out = {}
		for k, v in pairs(t) do
			out[k] = v
		end
		return out
	end
	local function deliver(messages, to, now, from)
		as(to, function()
			for _, text in ipairs(messages) do
				A.Handle(text, now, from)
			end
		end)
	end
	local function runPending(who, now)
		as(who, function()
			A.CheckPending(now)
		end)
	end
	bob.slots = {}
	flush()
	as(alice, function()
		A.SendDigest(NOW)
	end)
	local digest = flush()
	check(
		#digest >= 4 and digest[1]:match("^D~aaa~%d+~") ~= nil,
		"a summary covers every kept day in a few messages"
	)
	for _, text in ipairs(digest) do
		check(#text <= 255, "summary messages fit the limit")
	end
	deliver(digest, bob, NOW, "Alice")
	local asks = flush()
	check(
		#asks >= 1 and asks[1]:match("^N~bbb~[%d,]+$") ~= nil,
		"bob asks for the days he lacks"
	)
	deliver(asks, alice, NOW + 1, "Bob")
	as(alice, function()
		check(A.PendingDays() > 0, "alice will send the asked days")
	end)
	runPending(alice, NOW + 100)
	local reply = flush()
	check(#reply >= 1, "the reply carries the data")
	deliver(reply, bob, NOW + 100, "Alice")
	check(
		same(copy(alice.slots), bob.slots),
		"after the exchange bob has exactly alice's hours"
	)
	local sumA, countA, sumB, countB
	as(alice, function()
		sumA, countA = A.Checksum(NOW)
	end)
	as(bob, function()
		sumB, countB = A.Checksum(NOW)
	end)
	check(
		sumA == sumB and countA == countB and countA > 0,
		"both clients agree on the checksum"
	)

	-- matching days cost nothing
	as(alice, function()
		A.SendDigest(NOW + 200)
	end)
	deliver(flush(), bob, NOW + 200, "Alice")
	check(A.OutboxSize() == 0, "identical days trigger no asks")
	as(bob, function()
		check(A.PendingDays() == 0, "and no answers")
	end)

	-- a day only one side has: the side with data sends it
	bob.slots[s - 3] = 5
	as(bob, function()
		A.SendDigest(NOW + 300)
	end)
	deliver(flush(), alice, NOW + 300, "Bob")
	as(alice, function()
		check(A.PendingDays() == 0, "alice has more, so she does not ask")
	end)
	check(A.OutboxSize() > 0, "alice asks for the day bob has more of")
	deliver(flush(), bob, NOW + 301, "Alice")
	runPending(bob, NOW + 500)
	deliver(flush(), alice, NOW + 500, "Bob")
	check(alice.slots[s - 3] == 5, "alice received the missing hour")

	-- a day we hold more of is offered, then everything converges
	alice.slots[s - 4] = 9
	as(alice, function()
		A.SendDigest(NOW + 900)
	end)
	deliver(flush(), bob, NOW + 900, "Alice")
	deliver(flush(), alice, NOW + 901, "Bob")
	runPending(alice, NOW + 1000)
	deliver(flush(), bob, NOW + 1000, "Alice")
	check(bob.slots[s - 4] == 9, "bob received what only alice had")

	-- an answer that covers ours cancels ours; one that lacks hours does not
	A.ResetSync()
	as(carol, function()
		A.Merge(want, NOW)
		local day = A.DayOf(s - 20)
		A.Handle("N~bbb~" .. day, NOW)
		check(A.PendingDays() == 1, "carol will answer for the day")
		A.Handle("T~aaa~" .. (s - 20) .. "~1", NOW)
		check(
			A.PendingDays() == 1,
			"an answer lacking her hours does not cancel"
		)
		local full = {}
		for i = 0, 23 do
			local v = carol.slots[day * 24 + i]
			full[#full + 1] = tostring(v or 0)
		end
		A.Handle("T~aaa~" .. day * 24 .. "~" .. table.concat(full, ","), NOW)
		check(A.PendingDays() == 0, "an answer covering her hours cancels hers")
	end)
	flush()
	A.ResetSync()

	-- bad summaries
	as(alice, function()
		check(not A.Handle("D~zzz~x~1/1", NOW), "a bad first day is rejected")
		check(not A.Handle("D~zzz~5~", NOW + 1), "an empty summary is rejected")
		check(
			not A.Handle("D~zzz~5~gg/1", NOW + 1),
			"a malformed entry is rejected"
		)
		check(not A.Handle("N~zzz~a", NOW + 1), "a malformed ask is rejected")
		check(not A.Handle("N~zzz~", NOW + 1), "an empty ask is rejected")
	end)
	flush()

	-- the sync check
	local verdictOf
	local function line(lines, status, text)
		for _, l in ipairs(lines) do
			if l[1] == status and l[2]:find(text, 1, true) then
				return true
			end
		end
		return false
	end
	A.prefixOk = true
	A.commStatus = "untested"
	local checkA
	as(alice, function()
		checkA = A.StartCheck(NOW)
	end)
	local pings = flush()
	local zText
	for _, text in ipairs(pings) do
		if text:sub(1, 2) == "Z~" then
			zText = text
		end
	end
	check(zText ~= nil, "the check sends a ping")
	as(alice, function()
		verdictOf = A.Verdict(A.check, NOW + 1)
		check(
			line(verdictOf, "WAIT", "our own message"),
			"right after sending, the loopback is still awaited"
		)
		verdictOf = A.Verdict(A.check, NOW + 6)
		check(
			line(verdictOf, "FAIL", "never came back"),
			"no echo after a few seconds fails the loopback"
		)
		check(A.Handle(zText, NOW + 1), "our own ping coming back is accepted")
		verdictOf = A.Verdict(A.check, NOW + 6)
		check(
			line(verdictOf, "PASS", "came back"),
			"the echo passes the loopback"
		)
		check(
			line(verdictOf, "WAIT", "other clients"),
			"before the wait is up the check still hopes for answers"
		)
		verdictOf = A.Verdict(A.check, NOW + 12)
		check(
			line(verdictOf, "WARN", "Nobody answered"),
			"with nobody answering after a while the check warns"
		)
	end)
	as(bob, function()
		check(A.Handle(zText, NOW + 1, "Alice"), "bob accepts the ping")
		A.CheckPending(NOW + 100)
	end)
	local acks = flush()
	check(
		#acks == 1 and acks[1]:match("^A~%x+~%d+~%d+~bbb$") ~= nil,
		"bob answers with his checksum"
	)
	as(alice, function()
		check(A.Handle(acks[1], NOW + 2, "Bob-Jones"), "alice takes the answer")
		verdictOf = A.Verdict(A.check, NOW + 12)
		check(
			line(verdictOf, "PASS", "1 other client"),
			"an answering client passes the peer check"
		)
		check(
			line(verdictOf, "PASS", "Bob-Jones has the same data"),
			"identical data passes the checksum check"
		)
		check(A.commStatus == "working", "the check marks sharing as working")
	end)
	bob.slots[s - 50] = 77
	as(bob, function()
		A.Handle(zText, NOW + 1, "Alice")
		A.CheckPending(NOW + 100)
	end)
	acks = flush()
	as(alice, function()
		A.Handle(acks[1], NOW + 2, "Bob-Jones")
		verdictOf = A.Verdict(A.check, NOW + 12)
		check(
			line(verdictOf, "WARN", "Bob-Jones differs"),
			"different data is flagged"
		)
	end)
	A.prefixOk = false
	as(alice, function()
		check(
			line(A.Verdict(A.check, NOW + 12), "FAIL", "not registered"),
			"an unregistered prefix fails the check"
		)
	end)
	A.prefixOk = true
	A.transport = function()
		return false, "boom"
	end
	A.Send("S~aaa~1~1")
	A.Pump()
	check(
		A.commStatus == "failed: boom",
		"a failing transport is reported as failed"
	)
	as(alice, function()
		check(
			line(A.Verdict(A.check, NOW + 12), "FAIL", "failed: boom"),
			"the check reports the failed send"
		)
	end)
	A.transport = nil
	A.commStatus = "untested"

	-- automatic sync: announce at login, summaries every hour
	A.transport = function(text)
		sent[#sent + 1] = text
		return true
	end
	flush()
	local T0 = NOW
	local HOURLY = A.SYNC_INTERVAL
	local mine = { slots = {}, token = "mmm" }
	A.sync = { next = nil, pushAt = nil, last = nil }
	as(mine, function()
		A.Merge({ [s - 5] = 4, [s - 9] = 7, [s - 400] = 2 }, T0)
		A.StartSync(T0)
	end)
	check(A.OutboxSize() == 0, "login waits a few seconds before announcing")
	check(A.sync.next == T0 + HOURLY, "the next sync is an hour after login")
	as(mine, function()
		A.CheckPending(T0 + 10)
	end)
	local login = flush()
	check(
		#login >= 1 and login[1]:match("^D~mmm~") ~= nil,
		"after login the client sends its day summaries"
	)
	for _, text in ipairs(login) do
		check(text:sub(1, 2) == "D~", "login sends only summaries, no data")
	end
	as(mine, function()
		check(not A.CheckPending(T0 + HOURLY / 2), "nothing happens mid-hour")
		A.CheckPending(T0 + HOURLY)
	end)
	check(A.OutboxSize() == 0, "the hourly summary waits for its random delay")
	check(A.sync.next == T0 + 2 * HOURLY, "the following sync is an hour later")
	as(mine, function()
		A.CheckPending(T0 + HOURLY + 301)
	end)
	check(
		#flush() >= 1,
		"after an hour the client broadcasts its summaries again"
	)
	as(mine, function()
		A.CheckPending(T0 + 2 * HOURLY)
		A.CheckPending(T0 + 2 * HOURLY + 301)
	end)
	check(
		#flush() >= 1 and A.sync.next == T0 + 3 * HOURLY,
		"and again the hour after, without anyone asking"
	)
	check(A.sync.last == T0 + 2 * HOURLY + 301, "the last summary time is kept")

	-- two clients, each with hours the other lacks: one round merges both
	A.ResetSync()
	local x = { slots = {}, token = "xxx" }
	local y = { slots = {}, token = "yyy" }
	as(x, function()
		A.Merge({ [s - 5] = 4, [s - 6] = 9 }, T0)
		A.SendDigest(T0)
	end)
	local fromX = flush()
	as(y, function()
		A.Merge({ [s - 5] = 6, [s - 7] = 3 }, T0)
		A.SendDigest(T0)
	end)
	local fromY = flush()
	deliver(fromY, x, T0, "Y")
	deliver(fromX, y, T0, "X")
	local msgsX, msgsY
	runPending(x, T0 + 20)
	msgsX = flush()
	runPending(y, T0 + 20)
	msgsY = flush()
	deliver(msgsY, x, T0 + 21, "Y")
	deliver(msgsX, y, T0 + 21, "X")
	runPending(x, T0 + 60)
	msgsX = flush()
	runPending(y, T0 + 60)
	msgsY = flush()
	deliver(msgsY, x, T0 + 61, "Y")
	deliver(msgsX, y, T0 + 61, "X")
	check(
		same(x.slots, y.slots)
			and x.slots[s - 5] == 6
			and x.slots[s - 6] == 9
			and x.slots[s - 7] == 3,
		"after the exchange both clients hold the union of everyone's hours"
	)

	-- only the first loading screen counts as the login
	A.sync = { next = nil, pushAt = nil, last = nil }
	db.activity = { slots = {} }
	local frame = A.frame
	frame.scripts.OnEvent(frame, "PLAYER_ENTERING_WORLD")
	local afterLogin = flush()
	frame.scripts.OnEvent(frame, "PLAYER_ENTERING_WORLD")
	frame.scripts.OnEvent(frame, "PLAYER_ENTERING_WORLD")
	check(
		#afterLogin == 0,
		"the first loading screen only schedules the login sync"
	)
	check(
		A.OutboxSize() == 0,
		"later loading screens (zoning, instances) do not ask again"
	)
	A.transport = nil
	flush()

	-- /glprobe4 runs end to end
	A.transport = function(text)
		sent[#sent + 1] = text
		return true
	end
	db.activity = { slots = {} }
	SlashCmdList.GLPROBE4()
	check(
		db.probe4 and db.probe4.lines and #db.probe4.lines > 0,
		"/glprobe4 saves its result lines"
	)
	A.transport = nil
	flush()

	-- the tab
	db.activity = { slots = {} }
	A.stats = { merged = 0, received = 0, lastSync = nil, peers = {} }
	A.commStatus = "untested"
	local m = V.Model(NOW, utc)
	check(
		m.hours == 0 and V.StatusText(m):find("No data yet", 1, true),
		"an empty tab says so"
	)
	A.Merge({ [slotAt(2, 19)] = 8, [slotAt(2, 20)] = 12 }, NOW)
	m = V.Model(NOW, utc)
	check(
		m.cells[2][3] and m.cells[2][3].avg == 10 and m.top == 10,
		"the model has the grid"
	)
	check(
		V.StatusText(m):find("test sharing", 1, true),
		"before anything arrives the tab points at /glprobe4"
	)
	A.stats.lastSync = NOW - 600
	A.stats.peers = { x = { name = "X", at = NOW } }
	m = V.Model(NOW, utc)
	check(
		V.StatusText(m):find("1 other member", 1, true)
			and V.StatusText(m):find("10 min ago", 1, true),
		"the status line counts members and shows when data last arrived"
	)
	A.sync.next = NOW + 23 * 60
	check(
		V.StatusText(V.Model(NOW, utc)):find("next in 23 min", 1, true),
		"the status line says when the next automatic sync is"
	)
	check(
		line(
			A.Verdict({ startedAt = NOW, acks = {}, mergedAtStart = 0 }, NOW),
			"PASS",
			"Automatic sync every hour, next in 23 min"
		),
		"the sync check shows the automatic schedule"
	)
	A.sync.next = nil
	check(
		line(
			A.Verdict({ startedAt = NOW, acks = {}, mergedAtStart = 0 }, NOW),
			"WARN",
			"has not started"
		),
		"the sync check warns when the automatic sync has not started"
	)
	local hasButton = false
	for _, f in ipairs(frames) do
		if f.text == "Sync now" then
			hasButton = true
		end
	end
	check(not hasButton, "there is no manual Sync now button")
	A.commStatus = "failed: nope"
	check(
		V.StatusText(V.Model(NOW, utc)):find("Sharing failed", 1, true),
		"the status line shows a failure"
	)
	A.commStatus = "untested"
	local lines = V.CellLines(2, 3, m.cells[2][3])
	check(
		lines[1][1] == "Tue evening (17-22)" and #lines == 4,
		"tooltip lines name the day and time of day"
	)
	check(
		V.CellLines(1, 1, nil)[2][1] == "No data yet.",
		"an empty cell's tooltip"
	)
	local quiet, busy = V.Shade(0), V.Shade(1)
	check(
		math.abs(quiet[1] - ns.UI.TW.gray700[1]) < 1e-9
			and math.abs(busy[1] - ns.UI.TOKENS.accent[1]) < 1e-9,
		"the colour runs from gray to the accent"
	)
	ns.Window.Toggle()
	ns.Window.Toggle()
	V.Reload()
	check(V.GetModel() ~= nil, "the tab loads its model")
	SlashCmdList.GUILDLEDGER("activity")
	check(
		GuildLedgerWindow.shown == true and db.ui.tab == "activity",
		"/gl activity opens the Activity tab"
	)
	GuildLedgerWindow:Hide()
	db.activity = { slots = {} }
end
RunActivityTests()

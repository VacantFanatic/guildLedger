-- Guild history sync: daily counts and the join/leave/rank log, shared
-- between clients so a newcomer fills the gaps from whoever is online.
local ns, check = ...

local H, C, S, Comm = ns.History, ns.Changelog, ns.HistorySync, ns.Comm
local db = GuildLedgerDB
local DAY = 86400
local NOW = 1700000000 -- 2023-11-14
S.Now = function()
	return NOW
end
local function key(daysAgo)
	return H.DayKey(NOW - daysAgo * DAY)
end
local function reset()
	db.history = { days = {}, order = {} }
	db.log = { entries = {}, seq = 0, seen = 0 }
	db.settings.shareHistory = nil
	S.ResetSync()
end
local function day(total, online, inactive)
	return { total = total, online = online, inactive = inactive }
end

-- merging days
reset()
local n = H.Merge({ [key(1)] = day(50, 8, 3), [key(2)] = day(49, 6, 3) }, NOW)
check(n == 2 and #db.history.order == 2, "history: new days are added")
check(db.history.order[1] == key(2), "history: days stay in date order")
n = H.Merge({ [key(1)] = day(50, 8, 3) }, NOW)
check(n == 0, "history: merging the same day again changes nothing")
H.Merge({ [key(1)] = day(99, 12, 9) }, NOW)
local d = db.history.days[key(1)]
check(
	d.total == 50 and d.inactive == 3 and d.online == 12,
	"history: a known day keeps our totals and takes the larger online"
)
n = H.Merge({
	[key(200)] = day(10, 1, 1),
	["junk"] = day(1, 1, 1),
	[key(3)] = day(-5, 1, 1),
	[key(4)] = day(10, 1.5, 1),
	[key(5)] = { total = 10 },
	[H.DayKey(NOW + 10 * DAY)] = day(10, 1, 1),
}, NOW)
check(n == 0, "history: old, future, malformed and bad values are rejected")
check(H.Merge("nope", NOW) == 0, "history: a non-table is ignored")
local keys = H.Keys()
check(#keys == 2 and keys[1] < keys[2], "history: Keys lists days oldest first")

-- merging the log
reset()
local function entry(t, kind, guid, name, from, to)
	return {
		t = t,
		kind = kind,
		guid = guid,
		name = name,
		from = from,
		to = to,
	}
end
C.Add("joined", "G1", "Ann", nil, nil, NOW - 500)
C.Add("note", "G1", "Ann", "a", "b", NOW - 400)
C.Add("officerNote", "G1", "Ann", "a", "b", NOW - 300)
C.Add("level", "G1", "Ann", 10, 11, NOW - 200)
C.Add("promoted", "G1", "Ann", "Member", "Officer", NOW - 100)
local shared = C.Shareable()
check(
	#shared == 2 and shared[1].kind == "joined" and shared[2].kind == "promoted",
	"log: only joins, leaves and rank changes are shareable"
)
local seq, seen = db.log.seq, db.log.seen
n = C.Merge({
	entry(NOW - 900, "left", "G2", "Bob"),
	entry(NOW - 500, "joined", "G1", "Ann"),
	entry(NOW - 800, "note", "G2", "Bob", "x", "y"),
	entry(NOW - 700, "joined", "G3", string.rep("n", 80)),
	entry(NOW - 600, "joined", "bad guid!", "Cy"),
	entry(NOW + 5 * DAY, "joined", "G4", "Di"),
	entry(NOW - 900 * DAY, "joined", "G5", "Ed"),
	"nope",
}, NOW)
check(n == 1, "log: only the new, valid, shareable entry is added")
check(
	db.log.entries[1].guid == "G2" and db.log.entries[1].kind == "left",
	"log: merged entries keep the time order"
)
check(
	db.log.seq - seq == db.log.seen - seen,
	"log: merged history does not count as unseen"
)
check(
	C.Merge({ entry(NOW - 900, "left", "G2", "Bob") }, NOW) == 0,
	"log: merging twice adds nothing"
)
local before = #db.log.entries
for i = 1, C.CAP + 5 do
	C.Merge({ entry(NOW - 2000 - i, "joined", "GX" .. i, "X") }, NOW)
end
check(#db.log.entries <= C.CAP, "log: merging respects the cap")
check(before <= C.CAP, "log: starts within the cap")

-- digests: which days a client holds, in ranges
reset()
local sent = {}
local ch = S.Channel()
ch.transport = function(text)
	sent[#sent + 1] = text
	return true
end
local function drain()
	local out = sent
	sent = {}
	while ch.Pending() > 0 do
		ch.Pump()
	end
	out, sent = sent, {}
	return out
end
S.SetJitter(function()
	return 0
end)
S.Announce(NOW)
local msgs = drain()
check(#msgs >= 1, "announce: an empty client still says what it holds")
check(msgs[1]:sub(1, 1) == "D", "announce: the digest starts with D")
for i = 1, 40 do
	H.Merge({ [key(i)] = day(50, i, 1) }, NOW)
end
S.Announce(NOW)
msgs = drain()
local digests = 0
for _, m in ipairs(msgs) do
	check(#m <= Comm.MAX, "announce: every message fits the limit")
	if m:sub(1, 1) == "D" then
		digests = digests + 1
	end
end
check(digests >= 3, "announce: 40 days take several digest chunks")

-- answering a digest
reset()
for i = 1, 6 do
	H.Merge({ [key(i)] = day(50, i, 1) }, NOW)
end
drain()
-- a peer with an empty history announces itself: we send them our days
ch.Handle(Comm.Pack("D", "0000-00-00", "9999-99-99", ""), "Peer-Realm")
msgs = drain()
local got = 0
for _, m in ipairs(msgs) do
	if m:sub(1, 1) == "H" then
		local f = Comm.Unpack(m)
		got = got + #f - 1
	end
end
check(got == 6, "answer: an empty peer is sent every day we hold")
ch.Handle(Comm.Pack("D", "0000-00-00", "9999-99-99", ""), "Peer-Realm")
check(#drain() == 0, "answer: the same days are not sent again at once")
S.ResetSync()
local have = table.concat({ key(1), key(2), key(3), key(4), key(5) }, ",")
ch.Handle(Comm.Pack("D", "0000-00-00", "9999-99-99", have), "Peer-Realm")
msgs = drain()
check(
	#msgs == 1 and Comm.Unpack(msgs[1])[2]:sub(1, 10) == key(6),
	"answer: only the days the peer lacks are sent"
)

-- receiving days
reset()
local f = {
	"H",
	key(2) .. ":50:6:3",
	key(1) .. ":50:8:3",
	"garbage",
	key(3) .. ":50:x:3",
}
ch.Handle(table.concat(f, "~"), "Peer-Realm")
check(
	#db.history.order == 2 and db.history.days[key(1)].online == 8,
	"receive: valid days are stored, junk is skipped"
)
S.ResetSync()
drain()
db.settings.shareHistory = false
sent = {}
S.Announce(NOW)
check(#drain() == 0, "off: nothing is sent when sharing is off")
ch.Handle(Comm.Pack("D", "0000-00-00", "9999-99-99", ""), "Peer-Realm")
check(#drain() == 0, "off: digests are not answered when sharing is off")
ch.Handle(Comm.Pack("H", key(9) .. ":50:6:3"), "Peer-Realm")
check(db.history.days[key(9)] ~= nil, "off: we still receive history")
db.settings.shareHistory = nil

-- digest bounds are validated and digests are rate-limited (#58)
reset()
for i = 1, 6 do
	H.Merge({ [key(i)] = day(50, i, 1) }, NOW)
end
drain()
for _, bad in ipairs({
	{ "abc", "9999-99-99" },
	{ "0000-00-00", "zz" },
	{ "0000-00-00", "9999-99-99x" },
	{ "2026-1-1", "9999-99-99" },
	{ "9999-99-99", "0000-00-00" },
	{ "2026-05-05", "2026-05-05" },
}) do
	S.ResetSync()
	ch.Handle(Comm.Pack("D", bad[1], bad[2], ""), "Peer-Realm")
	check(
		#drain() == 0,
		"digest bounds: rejects " .. bad[1] .. " .. " .. bad[2]
	)
end
S.ResetSync()
ch.Handle(Comm.Pack("D", "0000-00-00", "9999-99-99", ""), "Peer-Realm")
check(#drain() > 0, "digest bounds: the open-ended range is accepted")
S.ResetSync()
S.ResetSync()
for _ = 1, 40 do
	ch.Handle(Comm.Pack("K", NOW, 0), "Peer-Realm")
end
drain()
ch.Handle(Comm.Pack("H", key(20) .. ":50:6:3"), "Peer-Realm")
check(
	db.history.days[key(20)] == nil,
	"digest flood: D and K use the same budget as data messages"
)

-- the log
reset()
C.Add("joined", "G1", "Ann", nil, nil, NOW - 300)
C.Add("left", "G2", "Bob", nil, nil, NOW - 200)
C.Add("note", "G1", "Ann", "a", "b", NOW - 100)
drain()
S.Announce(NOW)
local k
for _, m in ipairs(drain()) do
	if m:sub(1, 1) == "K" then
		k = Comm.Unpack(m)
	end
end
check(
	k and tonumber(k[2]) == NOW - 200 and tonumber(k[3]) == 2,
	"log digest: newest shareable time and count"
)
ch.Handle(Comm.Pack("K", 0, 0), "Peer-Realm")
local lm = {}
for _, m in ipairs(drain()) do
	if m:sub(1, 1) == "L" then
		lm[#lm + 1] = Comm.Unpack(m)
	end
end
check(
	#lm == 1 and #lm[1] == 1 + 6 * 2 and lm[1][2] == tostring(NOW - 300),
	"log answer: entries newer than the peer's newest, oldest first"
)
S.ResetSync()
ch.Handle(Comm.Pack("K", NOW - 200, 2), "Peer-Realm")
check(#drain() == 0, "log answer: a peer who is up to date gets nothing")
-- long names ("%" escapes to three bytes): flush early, skip oversize
reset()
local long = string.rep("%", 30)
C.Add("joined", "G1", long .. "a", nil, nil, NOW - 300)
C.Add("joined", "G2", long .. "b", nil, nil, NOW - 200)
C.Add("joined", "G3", string.rep("%", 100), nil, nil, NOW - 150)
C.Add("joined", "G4", "Cy", nil, nil, NOW - 100)
drain()
ch.Handle(Comm.Pack("K", 0, 0), "Peer-Realm")
local names, fit = {}, true
for _, m in ipairs(drain()) do
	if m:sub(1, 1) == "L" then
		fit = fit and #m <= Comm.MAX
		local u = Comm.Unpack(m)
		for i = 2, #u, 6 do
			names[#names + 1] = u[i + 3]
		end
	end
end
check(fit, "log answer: every message fits the limit")
check(
	#names == 3
		and names[1] == long .. "a"
		and names[2] == long .. "b"
		and names[3] == "Cy",
	"log answer: names arrive whole; an entry too long on its own is skipped"
)

-- entries sharing the peer's newest second are still sent
reset()
C.Add("joined", "G1", "Ann", nil, nil, NOW - 100)
C.Add("joined", "G2", "Bob", nil, nil, NOW - 100)
C.Add("joined", "G3", "Cid", nil, nil, NOW - 100)
drain()
ch.Handle(Comm.Pack("K", NOW - 100, 1), "Peer-Realm")
local same = {}
for _, m in ipairs(drain()) do
	if m:sub(1, 1) == "L" then
		same[#same + 1] = Comm.Unpack(m)
	end
end
check(
	#same == 2 and #same[1] + #same[2] == 2 + 6 * 3,
	"log answer: entries sharing the peer's newest time are sent"
)
S.ResetSync()
ch.Handle(Comm.Pack("K", NOW - 100, 3), "Peer-Realm")
check(#drain() == 0, "log answer: same newest time and count gets nothing")

-- overlapping log digests inside the jitter window
reset()
C.Add("joined", "G1", "Ann", nil, nil, NOW - 300)
C.Add("left", "G2", "Bob", nil, nil, NOW - 200)
C.Add("note", "G1", "Ann", "a", "b", NOW - 100)
drain()
local realAfter, queued, clock = C_Timer.After, {}, NOW
C_Timer.After = function(_, fn)
	queued[#queued + 1] = fn
end
S.Now = function()
	return clock
end
local function flush()
	local q = queued
	queued = {}
	for _, fn in ipairs(q) do
		fn()
	end
end
local function entriesSent()
	local n = 0
	for _, m in ipairs(drain()) do
		if m:sub(1, 1) == "L" then
			n = n + (#Comm.Unpack(m) - 1) / 6
		end
	end
	return n
end
ch.Handle(Comm.Pack("K", 0, 0), "Peer-A")
ch.Handle(Comm.Pack("K", NOW - 250, 1), "Peer-B")
flush()
check(
	entriesSent() == 2,
	"log overlap: two digests in one window are answered once, from the oldest"
)
ch.Handle(Comm.Pack("K", NOW - 250, 1), "Peer-C")
flush()
check(
	entriesSent() == 0,
	"log answer: entries just sent are held per entry, not per request"
)
-- a request that arrives after someone else's answer is not dropped by it
reset()
C.Add("joined", "G1", "Ann", nil, nil, NOW - 300)
drain()
clock = NOW
ch.Handle(Comm.Pack("K", 0, 0), "Peer-A")
clock = NOW + 1
ch.Handle(Comm.Pack("L", NOW - 300, "joined", "G1", "Ann", "", ""), "Peer-X")
clock = NOW + 2
ch.Handle(Comm.Pack("K", NOW - 400, 0), "Peer-B")
clock = NOW + 3
flush()
check(
	entriesSent() == 1,
	"log overlap: a later request survives an earlier one's cancel"
)
C_Timer.After = realAfter
S.Now = function()
	return NOW
end

reset()
local packed = Comm.Pack(
	"L",
	NOW - 50,
	"joined",
	"G7",
	"Zed",
	"",
	"",
	NOW - 40,
	"bogus",
	"G8",
	"Yan",
	"",
	"",
	NOW - 30,
	"left"
)
ch.Handle(packed, "Peer-Realm")
check(
	#db.log.entries == 1 and db.log.entries[1].name == "Zed",
	"log receive: valid entries stored; bad kind and cut-off entries skipped"
)
check(
	db.log.entries[1].from == nil and db.log.entries[1].to == nil,
	"log receive: empty rank fields come back as nil"
)

-- the setting
check(S.Enabled() == true, "setting: sharing is on by default")
ns.Settings.SetShareHistory(false)
check(S.Enabled() == false, "setting: it can be turned off")
ns.Settings.SetShareHistory(true)
check(db.settings.shareHistory == true, "setting: and on again")
check(
	ns.Settings.DEFAULTS.shareHistory == true,
	"setting: Reset restores sharing on"
)
reset()

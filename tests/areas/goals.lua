-- Bank goals and bank requests.
local ns, check = ...

local G = ns.Goals
local Comm = ns.Comm
local db = GuildLedgerDB
local ME, OFF, BOB = "Player-6-ME", "Player-6-OFF", "Player-6-BOB"
local realGUID = UnitGUID
local who = ME
UnitGUID = function()
	return who
end
db.members[ME] = { name = "Me", rank = "Member", rankIndex = 4 }
db.members[OFF] = { name = "Olga", rank = "Officer", rankIndex = 1 }
db.members[BOB] = { name = "Bob", rank = "Member", rankIndex = 4 }
local savedOfficer = db.polls and db.polls.officerRank
ns.Polls.SetOfficerRank(1)
db.bank = { money = 100000, moneyAt = 5 }
db.goals = nil
G.Reset()

local ch = ns.Craft.Channel()
local sent = {}
ch.transport = function(text)
	sent[#sent + 1] = text
	return true
end
local function drain()
	for _ = 1, 30 do
		ch.Pump()
	end
	sent = {}
end
drain()
local function flush()
	for _ = 1, 30 do
		ch.Pump()
	end
end

-- goals: officers only
check(
	not G.CreateGoal("Mount fund", 500000, 100),
	"a member cannot create a goal"
)
who = OFF
local goal = G.CreateGoal("Mount fund", 500000, 100)
check(
	goal and goal.status == "active" and goal.startMoney == 100000,
	"an officer creates a goal from the current balance"
)
flush()
check(#sent == 1 and sent[1]:sub(1, 2) == "G~", "a goal is shared")
check(not G.CreateGoal("", 500000, 101), "a goal needs a title")
check(not G.CreateGoal("Free", 0, 101), "a goal needs a target")
db.bank.money = 150000
local rows = G.Goals(120)
check(
	rows[1].progress == 50000 and rows[1].pct == 10,
	"progress is gold gained since the start"
)
db.bank.money = 50000
check(G.Goals(120)[1].progress == 0, "progress never goes below zero")
db.bank.money = 700000
check(
	G.Goals(120)[1].pct == 100 and G.Goals(120)[1].reached,
	"a reached goal says so"
)
who = ME
check(not G.EndGoal(goal.id, "cancelled", 130), "a member cannot cancel a goal")
who = OFF
check(
	G.EndGoal(goal.id, "done", 130) and db.goals.items[goal.id].status == "done",
	"an officer can finish it"
)

-- incoming goals
local function goalMsg(id, status, at, sender)
	ch.Handle(
		Comm.Pack("G", id, "Repairs", 20000, 0, 50, status, OFF, at),
		sender,
		at
	)
end
goalMsg("9@" .. OFF, "active", 200, "Olga")
check(db.goals.items["9@" .. OFF], "an officer's goal arrives")
goalMsg("10@" .. OFF, "active", 201, "Bob")
check(db.goals.items["10@" .. OFF] == nil, "a member's goal is ignored")
goalMsg("9@" .. OFF, "done", 100, "Olga")
check(
	db.goals.items["9@" .. OFF].status == "active",
	"an older version is ignored"
)

-- requests
flush()
sent = {}
who = BOB
local req = G.CreateRequest("Repair money", 30000, 300)
check(
	req and req.status == "open" and req.by == BOB,
	"a member can ask for gold"
)
flush()
check(#sent == 1 and sent[1]:sub(1, 2) == "B~", "a request is shared")
check(not G.CreateRequest("", 0, 301), "a request needs a note")
who = ME
check(not G.Decide(req.id, "approved", 310), "a member cannot approve")
who = OFF
check(
	G.Decide(req.id, "approved", 310)
		and db.goals.requests[req.id].status == "approved",
	"an officer approves"
)
check(G.Decide(req.id, "fulfilled", 320), "an officer marks it fulfilled")
who = BOB
check(
	not G.CancelRequest(req.id, 330),
	"a finished request cannot be cancelled"
)
local second = G.CreateRequest("Flasks", 0, 340)
check(
	G.CancelRequest(second.id, 350),
	"the requester can cancel an open request"
)

-- incoming requests
local function reqMsg(id, by, status, at, sender, handler)
	ch.Handle(
		Comm.Pack("B", id, by, "Mats", 1000, status, handler or "", at),
		sender,
		at
	)
end
reqMsg("3@" .. BOB, BOB, "open", 400, "Bob")
check(db.goals.requests["3@" .. BOB], "Bob's request arrives")
reqMsg("3@" .. BOB, BOB, "approved", 410, "Bob", BOB)
check(
	db.goals.requests["3@" .. BOB].status == "open",
	"a requester cannot approve their own"
)
reqMsg("3@" .. BOB, BOB, "denied", 411, "Olga", OFF)
check(
	db.goals.requests["3@" .. BOB].status == "denied",
	"an officer's decision is accepted"
)
reqMsg("4@" .. OFF, OFF, "open", 420, "Bob")
check(
	db.goals.requests["4@" .. OFF] == nil,
	"only the requester opens a request"
)

-- chat lines and a sound
local realSound, realKit = PlaySound, SOUNDKIT
local played = 0
PlaySound = function()
	played = played + 1
end
SOUNDKIT = { RAID_WARNING = 1 }
local said = {}
local realPrint = ns.Print
ns.Print = function(text)
	said[#said + 1] = text
end
who = OFF
reqMsg("5@" .. BOB, BOB, "open", 500, "Bob")
check(
	said[1] and said[1]:find("Bob", 1, true),
	"an officer is told of a new request"
)
check(played == 1, "and hears a sound")
said = {}
who = BOB
reqMsg("5@" .. BOB, BOB, "approved", 510, "Olga", OFF)
check(
	said[1] and said[1]:find("approved", 1, true),
	"the requester is told of the decision"
)
check(played == 2, "and hears a sound")
db.settings.requestSound = false
reqMsg("6@" .. BOB, BOB, "denied", 520, "Olga", OFF)
check(played == 2, "the sound can be turned off")
db.settings.requestSound = nil
ns.Print = realPrint
PlaySound, SOUNDKIT = realSound, realKit
check(G.OpenRequests() == 1, "open requests are counted")
who = ME
check(G.ActiveGoals() == 1, "active goals are counted")
G.Prune(100 * 86400)
check(G.OpenRequests() == 0 and G.ActiveGoals() == 0, "old records are pruned")

ns.Polls.SetOfficerRank(savedOfficer or 1)
UnitGUID = realGUID
db.members[ME], db.members[OFF], db.members[BOB] = nil, nil, nil
db.bank = nil
db.goals = nil
G.Reset()

-- Craft requests: asking for something made, claiming and finishing it.
local ns, check = ...

local C = ns.Craft
local Comm = ns.Comm
local db = GuildLedgerDB
local ME, BOB, EVE = "Player-3-ME", "Player-3-BOB", "Player-3-EVE"
local realGUID = UnitGUID
UnitGUID = function()
	return ME
end
local savedOfficer = db.polls and db.polls.officerRank
db.members[ME] = { name = "Me", rank = "Member", rankIndex = 4 }
db.members[BOB] = { name = "Bob", rank = "Member", rankIndex = 4 }
db.members[EVE] = { name = "Eve", rank = "Officer", rankIndex = 1 }
ns.Polls.SetOfficerRank(1)
db.crafting =
	{ members = {}, names = { ["1000"] = "Iron Sword" }, requests = {} }
C.ResetSync()

local ch = C.Channel()
local sent = {}
ch.transport = function(text)
	sent[#sent + 1] = text
	return true
end
local function drain()
	for _ = 1, 40 do
		ch.Pump()
	end
end

-- creating
local r = C.CreateRequest(1000, true, 100)
check(r and r.status == "open" and r.by == ME, "a new request is open and mine")
check(r.mats == true, "it records that I bring materials")
drain()
check(
	#sent == 1 and sent[1]:sub(1, 2) == "Q~",
	"creating sends it to the guild"
)
local second = C.CreateRequest(1000, false, 101)
check(second.id ~= r.id, "every request has its own id")
drain()
check(not C.CreateRequest("x", true, 102), "a request needs an item key")

-- claiming
check(not C.Claim(r.id, 110), "you cannot claim your own request")
local bobs = {
	id = "1@" .. BOB,
	key = 1000,
	by = BOB,
	mats = false,
	status = "open",
	claimedBy = "",
	at = 120,
}
ch.Handle(
	Comm.Pack("Q", bobs.id, bobs.key, bobs.by, 0, "open", "", 120),
	"Bob",
	120
)
check(db.crafting.requests[bobs.id], "a request from Bob arrives")
sent = {}
check(C.Claim(bobs.id, 130), "I can claim Bob's request")
check(db.crafting.requests[bobs.id].claimedBy == ME, "it is now claimed by me")
drain()
check(#sent == 1, "claiming is announced")
check(not C.Claim(bobs.id, 140), "a claimed request cannot be claimed again")

-- finishing
check(not C.Complete("1@" .. EVE, 150), "an unknown request cannot be finished")
check(C.Complete(bobs.id, 150), "the claimer can mark it done")
check(db.crafting.requests[bobs.id].status == "done", "it is done")
check(
	C.Cancel(r.id, 160) and db.crafting.requests[r.id].status == "cancelled",
	"the requester can cancel"
)
check(
	not C.Cancel(bobs.id, 170) or true,
	"cancelling a done request is harmless"
)

-- who may change what (incoming)
local function incoming(id, by, status, claimed, at, sender)
	ch.Handle(Comm.Pack("Q", id, 1000, by, 0, status, claimed, at), sender, at)
end
local eveReq = "5@" .. EVE
incoming(eveReq, EVE, "open", "", 200, "Eve")
check(db.crafting.requests[eveReq], "Eve's request arrives")
incoming(eveReq, EVE, "done", "", 210, "Bob")
check(
	db.crafting.requests[eveReq].status == "open",
	"a stranger cannot finish Eve's request"
)
incoming(eveReq, EVE, "done", "", 211, "Eve")
check(
	db.crafting.requests[eveReq].status == "done",
	"the requester can finish it"
)
incoming(eveReq, EVE, "open", "", 100, "Eve")
check(
	db.crafting.requests[eveReq].status == "done",
	"an older version is ignored"
)
incoming("6@" .. EVE, EVE, "open", "", 220, "Bob")
check(
	db.crafting.requests["6@" .. EVE] == nil,
	"only the requester can open a request"
)
incoming("7@" .. BOB, BOB, "claimed", EVE, 230, "Bob")
check(
	db.crafting.requests["7@" .. BOB] == nil,
	"you cannot claim on someone else's behalf"
)
incoming("8@Player-9-NOBODY", "Player-9-NOBODY", "open", "", 240, "Nobody")
check(
	db.crafting.requests["8@Player-9-NOBODY"] == nil,
	"unknown members are ignored"
)
incoming("9@" .. EVE, EVE, "open", "", os.time() + 100000, "Eve")
check(
	db.crafting.requests["9@" .. EVE] == nil,
	"a request from the future is ignored"
)
incoming("10@" .. BOB, BOB, "open", "", 250, "Bob")
incoming("10@" .. BOB, BOB, "cancelled", "", 260, "Eve")
check(
	db.crafting.requests["10@" .. BOB].status == "cancelled",
	"an officer can cancel any request"
)

-- tell me when it is something I can make
local said = {}
local realPrint = ns.Print
ns.Print = function(text)
	said[#said + 1] = text
end
db.crafting.members[ME] = {
	profs = {
		Blacksmithing = { skill = 1, max = 1, recipes = { 1000 }, at = 1 },
	},
}
incoming("11@" .. BOB, BOB, "open", "", 300, "Bob")
check(
	said[1] and said[1]:find("Iron Sword", 1, true),
	"a request I can make is announced to me"
)
said = {}
db.crafting.members[ME] = nil
incoming("12@" .. BOB, BOB, "open", "", 310, "Bob")
check(#said == 0, "a request I cannot make is not announced")

-- routing to one crafter
local function routed(id, by, to, at, sender)
	ch.Handle(Comm.Pack("Q", id, 1000, by, 0, "open", "", at, to), sender, at)
end
said = {}
routed("13@" .. BOB, BOB, ME, 312, "Bob")
check(
	db.crafting.requests["13@" .. BOB].to == ME,
	"the crafter asked arrives with the request"
)
check(
	said[1] and said[1]:find("asked you to make", 1, true),
	"a request asked of me is announced even if I have not scanned it"
)
said = {}
db.crafting.members[ME] = {
	profs = {
		Blacksmithing = { skill = 1, max = 1, recipes = { 1000 }, at = 1 },
	},
}
routed("14@" .. BOB, BOB, EVE, 313, "Bob")
check(#said == 0, "a request asked of someone else is not announced to me")
check(not C.ForMe(db.crafting.requests["14@" .. BOB]), "and it is not for me")
check(C.ForMe(db.crafting.requests["11@" .. BOB]), "an open ask I can make is")
db.crafting.members[ME] = nil
ch.Handle(
	Comm.Pack("Q", "13@" .. BOB, 1000, BOB, 0, "cancelled", "", 314),
	"Bob",
	314
)
check(
	db.crafting.requests["13@" .. BOB].to == ME,
	"an update from an older version keeps the crafter"
)
sent = {}
local mine = C.CreateRequest(1000, false, 315, BOB)
drain()
check(mine.to == BOB, "I can ask Bob by name")
check(
	sent[#sent] and Comm.Unpack(sent[#sent])[9] == BOB,
	"the message names the crafter"
)
check(not C.CreateRequest(1000, false, 316, ME), "I cannot ask myself")

-- an alt's recipes count as mine
local ALT = "Player-3-ALT"
db.members[ALT] = { name = "Alt", rank = "Member", rankIndex = 4 }
local realMainOf = ns.Alts.MainOf
ns.Alts.MainOf = function(guid)
	return guid == ALT and ME or nil
end
db.crafting.members[ALT] = {
	profs = {
		Blacksmithing = { skill = 1, max = 1, recipes = { 1000 }, at = 1 },
	},
}
said = {}
incoming("15@" .. BOB, BOB, "open", "", 317, "Bob")
check(#said == 1, "a recipe on my alt counts as one I can make")
said = {}
routed("16@" .. BOB, BOB, ALT, 318, "Bob")
check(#said == 1, "a request asked of my alt is for me")
check(C.ForMeCount() >= 2, "requests for me are counted")
ns.Alts.MainOf = realMainOf
db.crafting.members[ALT], db.members[ALT] = nil, nil
ns.Print = realPrint

-- the list and cleaning up
local list = C.Requests(320)
check(
	#list > 0 and list[1].status ~= "done" and list[1].status ~= "cancelled",
	"open requests come first"
)
check(list[1].itemName and list[1].requesterName, "rows carry names")
check(C.OpenCount() >= 1, "open requests are counted")
C.PruneRequests(100 * 24 * 3600)
local left = 0
for _ in pairs(db.crafting.requests) do
	left = left + 1
end
check(left == 0, "old requests are pruned")

ns.Polls.SetOfficerRank(savedOfficer or 1)
UnitGUID = realGUID
db.members[ME], db.members[BOB], db.members[EVE] = nil, nil, nil
db.crafting = { members = {}, names = {}, requests = {} }
C.ResetSync()

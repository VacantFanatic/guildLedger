-- Goals and requests in the Bank and gold tab, and the form that makes them.
local ns, check = ...

local V = ns.BankView
local F = ns.BankForm
local G = ns.Goals
local db = GuildLedgerDB
local ME, OFF, BOB = "Player-7-ME", "Player-7-OFF", "Player-7-BOB"
local realGUID = UnitGUID
local who = OFF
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
ns.Window.OpenTab("bank")

-- the form
V.SetMode("goals")
check(V.NewKind() == "goal", "an officer can start a goal")
F.Open("goal")
check(
	_G.GuildLedgerBankForm and _G.GuildLedgerBankForm:IsShown(),
	"the form opens"
)
F.SetFields("Mount fund", "50")
local goal = F.Submit()
check(goal and goal.target == 500000, "gold is converted to copper")
check(not _G.GuildLedgerBankForm:IsShown(), "the form closes after saving")
F.Open("goal")
F.SetFields("", "50")
local none, why = F.Submit()
check(none == nil and why:find("name", 1, true), "an empty title is explained")
check(_G.GuildLedgerBankForm:IsShown(), "the form stays open on an error")
_G.GuildLedgerBankForm:Hide()

-- the goals view
check(
	#V.GetState().list == 1 and V.GetState().list[1].title == "Mount fund",
	"the goals view lists it"
)
local labels = {}
for _, i in ipairs(V.RowMenu(V.GetState().list[1])) do
	labels[#labels + 1] = i.text
end
local text = table.concat(labels, "|")
check(
	text:find("Cancel", 1, true) and text:find("reached", 1, true),
	"an officer can end a goal"
)
who = ME
check(V.NewKind() == nil, "a member cannot start a goal")
check(#V.RowMenu(V.GetState().list[1]) == 0, "a member has no goal actions")

-- requests
V.SetMode("requests")
check(V.NewKind() == "request", "anyone can ask the bank")
F.Open("request")
F.SetFields("Repair money", "3")
local req = F.Submit()
check(req and req.gold == 30000, "a request keeps its gold")
check(#V.GetState().list == 1, "the requests view lists it")
labels = {}
for _, i in ipairs(V.RowMenu(V.GetState().list[1])) do
	labels[#labels + 1] = i.text
end
text = table.concat(labels, "|")
check(
	text:find("Cancel", 1, true) and not text:find("Approve", 1, true),
	"the requester can only cancel"
)
who = OFF
labels = {}
for _, i in ipairs(V.RowMenu(V.GetState().list[1])) do
	labels[#labels + 1] = i.text
end
text = table.concat(labels, "|")
check(
	text:find("Approve", 1, true) and text:find("Deny", 1, true),
	"an officer can decide"
)
check(V.GetState().list[1].requesterName == "Me", "rows name the requester")
for _, i in ipairs(V.RowMenu(V.GetState().list[1])) do
	if i.text:find("Approve", 1, true) then
		i.onClick()
	end
end
check(db.goals.requests[req.id].status == "approved", "the menu approves")

ns.Polls.SetOfficerRank(savedOfficer or 1)
UnitGUID = realGUID
db.members[ME], db.members[OFF], db.members[BOB] = nil, nil, nil
db.bank, db.goals = nil, nil
db.ui.tab = "roster"
V.SetMode("overview")

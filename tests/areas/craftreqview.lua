-- The Requests view of the Crafting tab.
local ns, check = ...

local V = ns.CraftView
local C = ns.Craft
local db = GuildLedgerDB
local ME, BOB = "Player-4-ME", "Player-4-BOB"
local realGUID = UnitGUID
UnitGUID = function()
	return ME
end
db.members[ME] = { name = "Me", rank = "Member", rankIndex = 4 }
db.members[BOB] = { name = "Bob", rank = "Member", rankIndex = 4 }
db.crafting = {
	members = {
		[BOB] = {
			profs = {
				Mining = { skill = 100, max = 300, recipes = { 1000 }, at = 1 },
			},
		},
	},
	names = { ["1000"] = "Iron Bar" },
	requests = {},
}
ns.Window.OpenTab("crafting")

-- asking from a recipe
local menu
local realMenu = ns.UI.OpenMenu
ns.UI.OpenMenu = function(items)
	menu = items
end
V.SetMode("recipes")
V.SetProfession(nil)
V.OpenCrafters(V.GetState().list[1])
check(
	menu[1].text:find("Ask anyone", 1, true),
	"a recipe menu offers to request it"
)
check(
	menu[2].text:find("Ask anyone", 1, true),
	"it offers both kinds of request"
)
menu[1].onClick()
local reqs = C.Requests()
check(#reqs == 1 and reqs[1].mats == true, "the first option brings materials")
menu[2].onClick()
check(C.OpenCount() == 2, "the second option adds another request")

-- the view
V.SetMode("requests")
check(
	V.GetState().mode == "requests" and #V.GetState().list == 2,
	"the requests view lists them"
)

-- the menu depends on who you are
local mineOpen = V.RequestMenu(V.GetState().list[1])
local labels = {}
for _, i in ipairs(mineOpen) do
	labels[#labels + 1] = i.text
end
local text = table.concat(labels, "|")
check(text:find("Cancel", 1, true), "my request can be cancelled")
check(text:find("Done", 1, true), "my request can be marked done")
check(not text:find("Claim", 1, true), "I cannot claim my own request")
local bobsReq = {
	id = "1@" .. BOB,
	key = 1000,
	by = BOB,
	mats = false,
	status = "open",
	claimedBy = "",
	at = 5,
}
db.crafting.requests[bobsReq.id] = bobsReq
V.SetMode("requests")
local row
for _, r in ipairs(V.GetState().list) do
	if r.id == bobsReq.id then
		row = r
	end
end
labels = {}
for _, i in ipairs(V.RequestMenu(row)) do
	labels[#labels + 1] = i.text
end
text = table.concat(labels, "|")
check(text:find("Claim", 1, true), "I can claim Bob's request")
check(text:find("Whisper Bob", 1, true), "I can whisper the requester")
check(not text:find("Cancel", 1, true), "I cannot cancel Bob's request")
for _, i in ipairs(V.RequestMenu(row)) do
	if i.text:find("Claim", 1, true) then
		i.onClick()
	end
end
check(db.crafting.requests[bobsReq.id].claimedBy == ME, "the menu claims it")
ns.UI.OpenMenu = realMenu

-- asking one crafter by name
V.SetMode("recipes")
local recipe = V.GetState().list[1]
local bob
for _, who in ipairs(recipe.crafters) do
	if who.guid == BOB then
		bob = who
	end
end
local crafterMenu = V.CrafterMenu(recipe, bob)
check(
	crafterMenu[1].text == "Ask Bob: I bring materials"
		and crafterMenu[2].text == "Ask Bob: I need materials",
	"a crafter's menu asks them by name"
)
crafterMenu[2].onClick()
local asked
for _, req in pairs(db.crafting.requests) do
	if req.to == BOB then
		asked = req
	end
end
check(
	asked and asked.by == ME and asked.mats == false,
	"asking Bob routes the request to him"
)
V.SetMode("requests")
for _, r in ipairs(V.GetState().list) do
	if r.id == asked.id then
		check(
			V.RequestStatus(r) == "For Bob",
			"the requester sees who it was asked of"
		)
	end
end
local myOwn = V.CrafterMenu(recipe, { guid = ME, name = "Me", skill = 1 })
check(not myOwn[1].text:find("Ask", 1, true), "I am not offered to ask myself")

-- a request asked of me shows as for me
local forMe = {
	id = "2@" .. BOB,
	key = 1000,
	by = BOB,
	mats = true,
	status = "open",
	claimedBy = "",
	at = 50,
	to = ME,
}
db.crafting.requests[forMe.id] = forMe
V.SetMode("requests")
local top = V.GetState().list[1]
check(top.id == forMe.id, "requests for me come first")
check(V.RequestStatus(top) == "For you", "and say they are for me")
check(V.RequestsLabel() == "For you 1", "the button counts what waits on me")
check(
	V.Summary():find("1 for you", 1, true),
	"the summary says how many are for me"
)

UnitGUID = realGUID
db.members[ME], db.members[BOB] = nil, nil
db.crafting = { members = {}, names = {}, requests = {} }
db.ui.tab = "roster"
V.SetMode("recipes")

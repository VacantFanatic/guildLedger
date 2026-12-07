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
	menu[1].text:find("Request", 1, true),
	"a recipe menu offers to request it"
)
check(menu[2].text:find("Request", 1, true), "it offers both kinds of request")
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

UnitGUID = realGUID
db.members[ME], db.members[BOB] = nil, nil
db.crafting = { members = {}, names = {}, requests = {} }
db.ui.tab = "roster"
V.SetMode("recipes")

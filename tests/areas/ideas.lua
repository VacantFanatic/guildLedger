-- Ideas taken from other guild addons: whispers that work on Forever, trade
-- links, recipe filters, shared materials, member bank history, peers, send
-- pacing and the addon list entry.
local ns, check = ...

local db = GuildLedgerDB
local C = ns.Craft
local V = ns.CraftView
local U = ns.Util
local Comm = ns.Comm
local ME, BOB = "Player-3-ME", "Player-3-BOB"
local realGUID = UnitGUID
UnitGUID = function()
	return ME
end
db.members[ME] = { name = "Me", rank = "Member", rankIndex = 4 }
db.members[BOB] = { name = "Bob", rank = "Member", rankIndex = 4 }
local oldCrafting = db.crafting

-- whispering: Forever blocks addons that open the chat box
local opened, said = {}, {}
local realOpen, realPrint = ChatFrame_OpenChat, ns.Print
ChatFrame_OpenChat = function(text)
	opened[#opened + 1] = text
end
ns.Print = function(text)
	said[#said + 1] = text
end
check(
	U.OpenWhisper("Bob") == true and opened[1] == "/w Bob ",
	"a whisper opens the chat box"
)
ChatFrameUtil = {}
opened, said = {}, {}
check(
	U.OpenWhisper("Bob") == "link",
	"on Forever a whisper is offered as a link"
)
check(#opened == 0, "the chat box is left alone there")
check(
	said[1] and said[1]:find("|Hplayer:Bob", 1, true),
	"the link names the player"
)
ChatFrameUtil = nil
ChatFrame_OpenChat = nil
check(U.OpenWhisper("Bob") == false, "no chat call, no whisper")
ChatFrame_OpenChat = realOpen
ns.Print = realPrint

-- real profession window of a guildmate
check(
	C.TradeLink(BOB, "Alchemy") == "trade:" .. BOB .. ":2259:171",
	"a trade link names the member, spell and skill"
)
check(
	C.TradeLink(BOB, "Basket Weaving") == nil,
	"an unknown profession has no link"
)
local linked
local realRef = SetItemRef
SetItemRef = function(payload)
	linked = payload
end
check(
	C.ViewProfession(BOB, "Alchemy") == true,
	"the profession window is requested"
)
check(
	linked == "trade:" .. BOB .. ":2259:171",
	"through the game's link handler"
)
SetItemRef = nil
check(
	C.ViewProfession(BOB, "Alchemy") == false,
	"without a link handler it says no"
)
SetItemRef = realRef

-- binding and quality
local info = {
	[1000] = { quality = 3, bind = 1 },
	[1001] = { quality = 2, bind = 2 },
	[1002] = { quality = 1, bind = 0 },
}
local realItem = C_Item
C_Item = {
	GetItemInfo = function(id)
		local i = info[id]
		if not i then
			return nil
		end
		return "Name",
			"link",
			i.quality,
			0,
			0,
			"",
			"",
			1,
			"",
			0,
			0,
			0,
			0,
			i.bind
	end,
	GetItemNameByID = function()
		return nil
	end,
	GetItemCount = function(id)
		return id == 2000 and 6 or 0
	end,
}
db.crafting = {
	members = {
		[BOB] = {
			profs = {
				Blacksmithing = {
					skill = 300,
					max = 300,
					recipes = { 1000, 1001, 1002, -9 },
					at = 1,
				},
			},
		},
	},
	names = {
		["1000"] = "Epic Sword",
		["1001"] = "Blue Helm",
		["1002"] = "Cloth Cap",
	},
	mats = {},
}
local function names(list)
	local out = {}
	for _, r in ipairs(list) do
		out[#out + 1] = r.name
	end
	table.sort(out)
	return table.concat(out, ",")
end
check(
	names(C.RecipeRows({}, "", nil, { binding = "hidebop" }))
		== "Blue Helm,Cloth Cap,Recipe #9",
	"the default hides bind on pickup"
)
check(
	#C.RecipeRows({}, "", nil, { binding = "all" }) == 4,
	"all bindings shows everything"
)
check(
	names(C.RecipeRows({}, "", nil, { binding = "boe" })) == "Blue Helm",
	"bind on equip only"
)
check(
	names(C.RecipeRows({}, "", nil, { binding = "bop" })) == "Epic Sword",
	"bind on pickup only"
)
check(
	names(C.RecipeRows({}, "", nil, { binding = "unknown" })) == "Recipe #9",
	"unknown binding only"
)
check(
	names(C.RecipeRows({}, "", nil, { binding = "all", rarity = 2 }))
		== "Blue Helm,Epic Sword,Recipe #9",
	"a minimum quality hides the rest, and keeps what is not cached"
)
check(#C.RecipeRows({}, "", nil) == 4, "no options means no filtering")
local _, hidden = C.RecipeRows({}, "", nil, { binding = "all", rarity = 2 })
check(hidden == 1, "the rows hidden by the filters are counted")
_, hidden = C.RecipeRows({}, "cap", nil)
check(hidden == 0, "with no options nothing is hidden")
_, hidden = C.RecipeRows({}, "sword", nil, { binding = "all", rarity = 2 })
check(hidden == 0, "a search miss is not counted as hidden")

-- the Crafting tab keeps and applies them
ns.Window.OpenTab("crafting")
V.SetProfession(nil)
check(
	V.GetState().binding == "hidebop",
	"the tab starts by hiding bind on pickup"
)
check(#V.GetState().list == 3, "so the list is shorter")
V.Cycle("binding")
check(
	V.GetState().binding == "all" and #V.GetState().list == 4,
	"the binding filter steps"
)
V.Cycle("rarity")
check(V.GetState().rarity == 2, "the quality filter steps")
check(db.ui.craft.rarity == 2, "the choice is remembered")
-- an empty list says why (common foods under Quality: uncommon+, #89)
V.SetSearch("cap")
check(
	#V.GetState().list == 0 and V.GetState().hidden == 1,
	"a common recipe is hidden by uncommon+"
)
check(
	V.EmptyText():find("1 recipe hidden by the filters", 1, true)
		and V.EmptyText():find("Quality: any", 1, true),
	"the empty list says the filters hid it and how to show it"
)
check(
	not V.EmptyText():find("Nothing here yet", 1, true),
	"and does not claim nothing was scanned"
)
V.SetSearch("zzz")
check(
	V.EmptyText():find("No recipes match", 1, true),
	"a search that finds nothing says so"
)
V.SetSearch("")
V.SetMode("requests")
check(
	V.EmptyText():find("No craft requests", 1, true),
	"the requests view has its own empty text"
)
V.SetMode("recipes")
V.ResetFilters()
check(
	V.GetState().binding == "hidebop" and V.GetState().rarity == nil,
	"reset restores the defaults"
)

-- materials shared between members
local ch = C.Channel()
local sent = {}
ch.transport = function(text)
	sent[#sent + 1] = text
	return true
end
for _ = 1, 400 do
	ch.Pump()
end
sent = {}
C_TradeSkillUI = {
	GetRecipeSchematic = function()
		return {
			reagentSlotSchematics = {
				{ quantityRequired = 4, reagents = { { itemID = 2000 } } },
			},
		}
	end,
}
ns.Market.ReadMats(5, 1001)
for _ = 1, 40 do
	ch.Pump()
end
check(#sent == 1 and sent[1]:sub(1, 2) == "T~", "reagents found are shared")
sent = {}
ns.Market.ReadMats(5, 1001)
for _ = 1, 40 do
	ch.Pump()
end
check(#sent == 0, "unchanged reagents are not sent again")
C_TradeSkillUI = nil
local function matsMsg(key, list, sender)
	ch.Handle(Comm.Pack("T", key, list), sender or "Bob", 100)
end
matsMsg(1002, "2001:2,2002:1")
check(
	db.crafting.mats["1002"] and #db.crafting.mats["1002"] == 2,
	"a guildmate's reagents are kept"
)
matsMsg(1002, "2001:9")
check(db.crafting.mats["1002"][1].n == 2, "they do not replace what is held")
matsMsg(777, "2001:2")
check(
	db.crafting.mats["777"] == nil,
	"reagents for a recipe nobody has are ignored"
)
matsMsg(1000, "2001:0")
check(db.crafting.mats["1000"] == nil, "a bad quantity is ignored")
matsMsg(1000, "2001:2", "Stranger")
check(db.crafting.mats["1000"] == nil, "a non-member's reagents are ignored")
local lines = V.MaterialLines({ key = 1001 })
check(
	#lines == 1 and lines[1]:find("4", 1, true) and lines[1]:find("6", 1, true),
	"materials show how many you carry"
)
check(V.MaterialLines({ key = 424242 }) == nil, "unknown materials say so")

-- a member's bank history
db.bank = {
	money = 0,
	moneyAt = 1,
	log = {
		{
			key = "a",
			at = 5,
			kind = "deposit",
			name = "Alice",
			amount = 500,
			money = true,
		},
	},
	logKeys = { a = true },
	tabs = {},
	snaps = {},
}
ns.Window.OpenTab("bank")
ns.BankView.ShowMember("Alice")
check(ns.BankView.GetState().mode == "log", "a member's name opens the log")
check(#ns.BankView.GetState().list == 1, "filtered to that member")
ns.BankView.SetSearch("")
ns.BankView.SetMode("overview")
db.bank = nil

-- peers
check(Comm.Interval(false, 99) == 0.3, "the normal pace is every 0.3 seconds")
check(Comm.Interval(true, 99) > 0.3, "combat slows sending")
check(
	Comm.Interval(false, 1) == nil,
	"sending waits just after a loading screen"
)
local before = ch.Peers(600)
ch.Handle(Comm.Pack("H", "0.26.0"), "Zed", time())
ch.Handle(Comm.Pack("H", "0.26.0"), "Zed-Realm", time())
check(ch.Peers(600) == before + 1, "a peer is counted once")
check(
	C.PeerText():find("guildmate", 1, true)
		and not C.PeerText():find("peer", 1, true),
	"the header chip speaks of guildmates, not peers"
)
check(
	C.PeerText():match("^%d+ guildmates? synced$")
		or C.PeerText() == "No guildmates online",
	"the chip label is N guildmates synced"
)
check(
	C.PeerText() == "1 guildmate synced" or ch.Peers(600) ~= 1,
	"one guildmate reads in the singular"
)
local tip = table.concat(C.PeerTip(), " ")
check(
	tip:find("running GuildLedger", 1, true)
		and tip:find("Settings", 1, true)
		and not tip:find("Click", 1, true),
	"the chip tooltip says what it counts and where the report moved"
)
check(#C.PeerText() <= 24, "the chip label is short enough for its width")
ch.Handle(Comm.Pack("H", "0.26.0"), "Zed", time() - 5000)
check(ch.Peers(60) >= 1, "a late old beacon does not age the peer")

-- addon list entry
check(
	type(GuildLedger_OnAddonCompartmentClick) == "function",
	"the addon list has a click entry"
)
local was = ns.Window.IsShown()
GuildLedger_OnAddonCompartmentClick()
check(ns.Window.IsShown() == not was, "clicking it toggles the window")
GuildLedger_OnAddonCompartmentClick()
check(ns.Window.IsShown() == was, "and again toggles it back")

C_Item = realItem
db.crafting = oldCrafting
UnitGUID = realGUID
db.members[ME], db.members[BOB] = nil, nil
db.ui.tab = "roster"

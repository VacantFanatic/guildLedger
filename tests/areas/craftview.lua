-- The Crafting tab: window placement, the two views, whisper menu.
local ns, check, frames = ...

local V = ns.CraftView
local db = GuildLedgerDB
local C = ns.Craft

local ME, BOB = "Player-2-ME", "Player-2-BOB"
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
				Blacksmithing = {
					skill = 300,
					max = 300,
					recipes = { 1000, 1001 },
					at = 1,
				},
			},
		},
	},
	names = { ["1000"] = "Iron Sword", ["1001"] = "Iron Helm" },
}

ns.Window.OpenTab("crafting")
check(db.ui.tab == "crafting", "the window opens on the crafting tab")
check(V.GetState().mode == "recipes", "crafting starts on recipes")
check(#V.GetState().list == 2, "the recipe list holds both recipes")
V.SetSearch("helm")
check(#V.GetState().list == 1, "searching narrows the list")
V.SetSearch("")
check(V.GetState().prof == nil, "the list starts on all professions")
local chips = V.GetState().chips
check(chips[1].prof == nil and chips[1].label == "All", "the first chip is All")
check(
	#chips == 2 and chips[2].prof == "Blacksmithing",
	"a chip for each profession"
)
check(chips[2].status == "only", "a profession with one crafter is flagged")
V.SetProfession("Blacksmithing")
check(
	V.GetState().prof == "Blacksmithing" and #V.GetState().list == 2,
	"a profession narrows the list"
)
check(
	V.Summary():find("Blacksmithing", 1, true)
		and V.Summary():find("1 crafter", 1, true),
	"the summary names the profession and its crafters"
)
V.SetProfession("Mining")
check(#V.GetState().list == 0, "a profession nobody has is empty")
V.SetProfession(nil)
check(#V.GetState().list == 2, "All shows every recipe again")
check(V.Summary():find("2 recipes", 1, true), "the summary counts recipes")
V.SetProfession("Blacksmithing")
V.SetSearch("helm")
check(#V.GetState().list == 1, "search works inside a profession")
V.SetSearch("")
V.SetProfession(nil)

-- clicking a recipe offers a whisper to each crafter
local menu
local realMenu = ns.UI.OpenMenu
ns.UI.OpenMenu = function(items)
	menu = items
end
V.OpenCrafters(V.GetState().list[1])
check(
	menu and #menu == 3 and menu[3].text:find("Bob", 1, true),
	"the menu lists the crafter"
)
local opened
ChatFrame_OpenChat = function(text)
	opened = text
end
menu[3].onClick()
check(opened == "/w Bob ", "the menu opens a whisper")
ChatFrame_OpenChat = nil
ns.UI.OpenMenu = realMenu

check(
	ns.Commands.Run("crafting") == nil and db.ui.tab == "crafting",
	"/gl crafting opens the tab"
)
ns.Settings.SetShareRecipes(false)
check(db.settings.shareRecipes == false, "sharing can be turned off")
ns.Settings.SetShareRecipes(true)
check(
	ns.SettingsView.GetUI().toggles.share ~= nil,
	"settings has a share toggle"
)

UnitGUID = realGUID
db.members[ME], db.members[BOB] = nil, nil
db.crafting = { members = {}, names = {} }
db.ui.tab = "roster"

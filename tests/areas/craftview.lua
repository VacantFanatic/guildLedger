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
	cats = { ["1000"] = "Weapons", ["1001"] = "Helms" },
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

-- grouping under the profession-window headings
local disp = V.GetState().display
check(
	#disp == 4 and disp[1].header and disp[3].header,
	"each heading gets a header row"
)
check(
	disp[1].label == "Blacksmithing - Helms" and disp[2].key == 1001,
	"headers sort first and name the profession when All is shown"
)
V.SetProfession("Blacksmithing")
check(
	V.GetState().display[1].label == "Helms",
	"one profession drops the prefix"
)
V.ToggleHeading(V.GetState().display[1])
check(#V.GetState().display == 3, "collapsing a heading hides its recipes")
check(V.GetState().display[1].collapsed, "the header shows it is collapsed")
V.ToggleHeading(V.GetState().display[1])
check(#V.GetState().display == 4, "expanding shows them again")
V.SetSearch("helm")
check(#V.GetState().display == 2, "search leaves no empty heading")
V.SetSearch("")
V.SetProfession(nil)
V.ResetFilters()

-- quality colors
local realInfo = C_Item
C_Item = {
	GetItemInfo = function(key)
		if key == 1000 then
			return "x", "l", 4, 1, 1, "t", "s", 1, "e", 1, 1, 2, 1, 2
		end
	end,
}
ITEM_QUALITY_COLORS = { [4] = { r = 0.64, g = 0.21, b = 0.93 } }
local epic = V.NameColor({ key = 1000 })
check(epic and epic[1] > 0.5 and epic[2] < 0.5, "an epic recipe is purple")
check(V.NameColor({ key = 1001 }) == nil, "an uncached item keeps the default")
check(
	V.NameColor({ key = -5 }) == nil,
	"a recipe with no item keeps the default"
)
C_Item = realInfo

-- hover tooltip at the cursor
local owner, anchor, shown
GameTooltip = {
	SetOwner = function(_, o, a)
		owner, anchor = o, a
	end,
	SetItemByID = function(_, id)
		shown = id
	end,
	AddLine = function() end,
	Show = function() end,
	Hide = function() end,
}
local rowFrame = {}
V.RowTooltip({ key = 1000, name = "Iron Sword", heading = "Weapons" }, rowFrame)
check(
	owner == rowFrame and anchor == "ANCHOR_CURSOR",
	"the tooltip sits at the cursor"
)
check(shown == 1000, "the tooltip shows the item")
shown = nil
V.RowTooltip({ header = true, label = "Helms" }, rowFrame)
check(shown == nil, "a heading row has no tooltip")

-- right click
local rc
local savedMenu = ns.UI.OpenMenu
ns.UI.OpenMenu = function(items)
	rc = items
end
local realMats = ns.Market.Mats
ns.Market.Mats = function(key)
	return key == 1000 and { { id = 2589, n = 2 } } or nil
end
V.OpenCrafters(V.GetState().list[2], nil, "RightButton")
check(
	rc and #rc == 1 and rc[1].text:find("materials", 1, true),
	"right click offers the materials"
)
rc = nil
V.OpenCrafters(V.GetState().list[1], nil, "RightButton")
check(rc and #rc == 1, "right click on an unknown recipe still answers")
rc = nil
V.OpenCrafters(V.GetState().display[1], nil, "LeftButton")
check(rc == nil, "clicking a heading opens no menu")
ns.UI.OpenMenu = savedMenu
ns.Market.Mats = realMats
ITEM_QUALITY_COLORS = nil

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
check(
	menu[1].text:find("Ask Bob", 1, true),
	"a crafter opens their own menu, asking them first"
)
for _, item in ipairs(menu) do
	if item.text == "Whisper Bob" then
		item.onClick()
	end
end
check(opened == "/w Bob ", "the crafter menu opens a whisper")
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

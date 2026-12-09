-- Guild crafting: the scan of my professions, sharing, and the queries.
local ns, check = ...

local C = ns.Craft
local db = GuildLedgerDB
local ME, BOB = "Player-1-ME", "Player-1-BOB"
local realGUID = UnitGUID
UnitGUID = function()
	return ME
end
db.members = db.members or {}
db.members[ME] = { name = "Me", rank = "Member", rankIndex = 4 }
db.members[BOB] = { name = "Bob", rank = "Member", rankIndex = 4 }
db.crafting = { members = {}, names = {} }
C.ResetSync()

-- the scan
local profession = "Blacksmithing"
C_TradeSkillUI = {
	IsTradeSkillReady = function()
		return true
	end,
	IsTradeSkillLinked = function()
		return false
	end,
	GetBaseProfessionInfo = function()
		return {
			professionName = profession,
			skillLevel = 150,
			maxSkillLevel = 300,
		}
	end,
	GetAllRecipeIDs = function()
		return { 10, 11, 12 }
	end,
	GetRecipeInfo = function(id)
		return {
			recipeID = id,
			name = "Recipe " .. id,
			learned = id ~= 12,
			categoryID = id == 10 and 500 or nil,
		}
	end,
	GetCategoryInfo = function(id)
		return id == 500 and { name = "Legs" } or nil
	end,
	GetRecipeItemLink = function(id)
		if id == 11 then
			return nil
		end
		return "|cffffffff|Hitem:" .. (id * 100) .. ":0:0|h[Thing]|h|r"
	end,
}
check(
	C.ParseItemID("|Hitem:2589:0|h[Linen]|h") == 2589,
	"an item id is read from a link"
)
check(C.ParseItemID(nil) == nil, "no link, no id")
local rec = C.ScanOwn()
check(rec and rec.prof == "Blacksmithing", "the scan names the profession")
check(rec.skill == 150 and rec.max == 300, "the scan reads the skill")
table.sort(rec.recipes)
check(#rec.recipes == 2, "only learned recipes are kept")
check(
	rec.recipes[1] == -11 and rec.recipes[2] == 1000,
	"a recipe with no item is its negative id"
)
check(
	db.crafting.members[ME].profs.Blacksmithing.at ~= nil,
	"the scan is stored under my guid"
)
check(C.RecipeName(1000) == "Recipe 10", "the scan remembers recipe names")
check(C.RecipeHeading(1000) == "Legs", "the scan remembers the heading")
check(C.RecipeHeading(-11) == "Other", "no category falls under Other")
check(C.RecipeHeading(99999) == "Other", "an unscanned recipe is Other")
C_TradeSkillUI.IsTradeSkillReady = function()
	return false
end
check(C.ScanOwn() == nil, "no scan while the game is still loading")
C_TradeSkillUI.IsTradeSkillReady = function()
	return true
end
C_TradeSkillUI.IsTradeSkillLinked = function()
	return true
end
check(C.ScanOwn() == nil, "someone else's linked profession is not mine")
C_TradeSkillUI.IsTradeSkillLinked = function()
	return false
end

-- merging: newest scan wins
check(
	C.Merge(BOB, "Tailoring", 100, 300, { 5, 6 }, 1000),
	"a new record is kept"
)
check(
	not C.Merge(BOB, "Tailoring", 90, 300, { 5 }, 900),
	"an older record is refused"
)
check(
	C.Merge(BOB, "Tailoring", 110, 300, { 5, 6, 7 }, 2000),
	"a newer record replaces it"
)
check(
	#db.crafting.members[BOB].profs.Tailoring.recipes == 3,
	"the newer list is the one kept"
)
check(
	not C.Merge("Player-9-NOBODY", "Tailoring", 1, 1, { 1 }, 5),
	"an unknown member is refused"
)

-- sharing
local sent = {}
local ch = C.Channel()
ch.transport = function(text)
	sent[#sent + 1] = text
	return true
end
local function drain()
	for _ = 1, 40 do
		ch.Pump()
	end
end
db.settings.shareRecipes = true
C.Announce()
drain()
check(
	#sent == 1 and sent[1]:sub(1, 2) == "V~",
	"announcing sends one version line per profession"
)
check(sent[1]:find(ME, 1, true), "the announcement names my guid")
sent = {}
db.settings.shareRecipes = false
C.Announce()
drain()
check(#sent == 0, "nothing is announced when sharing is off")
db.settings.shareRecipes = true

-- hearing a newer version asks once
sent = {}
local Comm = ns.Comm
ch.Handle(Comm.Pack("V", BOB, "Tailoring", 5000), "Bob")
ch.Handle(Comm.Pack("V", BOB, "Tailoring", 5000), "Bob")
drain()
check(
	#sent == 1 and sent[1]:sub(1, 2) == "N~",
	"a newer version is asked for, once"
)
sent = {}
ch.Handle(Comm.Pack("V", BOB, "Tailoring", 100), "Bob")
drain()
check(#sent == 0, "an older version is not asked for")

-- being asked: data goes out in short chunks after a delay
local many = {}
for i = 1, 120 do
	many[i] = 20000 + i
end
C.Merge(BOB, "Mining", 200, 300, many, 7000)
sent = {}
C.SetJitter(function()
	return 2
end)
ch.Handle(Comm.Pack("N", BOB, "Mining", 7000), "Eve", 100)
C.Tick(101)
drain()
check(#sent == 0, "the answer waits for its delay")
C.Tick(103)
drain()
check(#sent > 1, "a long list goes out in several chunks")
for _, m in ipairs(sent) do
	check(
		#m <= Comm.MAX and m:sub(1, 2) == "R~",
		"every chunk is a short R message"
	)
end
local chunks = sent

-- someone else answering first cancels ours
sent = {}
ch.Handle(Comm.Pack("N", BOB, "Mining", 7000), "Eve", 500)
ch.Handle(chunks[1], "Dan", 501)
C.Tick(510)
drain()
check(#sent == 0, "an answer heard first cancels ours")

-- receiving: chunks in any order assemble and merge
db.crafting.members[BOB].profs.Mining = nil
C.ResetSync()
for i = #chunks, 1, -1 do
	ch.Handle(chunks[i], "Dan", 300)
end
local got = db.crafting.members[BOB].profs.Mining
check(
	got and #got.recipes == 120,
	"chunks received out of order assemble the list"
)
check(
	got.skill == 200 and got.at == 7000,
	"the assembled record keeps its skill and time"
)
sent = {}
ch.Handle(
	Comm.Pack("R", "Player-9-NOBODY", "Mining", 1, 1, 9000, 1, 1, "5"),
	"Dan",
	400
)
check(
	db.crafting.members["Player-9-NOBODY"] == nil,
	"data for an unknown member is dropped"
)

-- queries
db.crafting.members = {
	[ME] = {
		profs = {
			Blacksmithing = {
				skill = 150,
				max = 300,
				recipes = { 1000, -11 },
				at = 1,
			},
		},
	},
	[BOB] = {
		profs = {
			Blacksmithing = {
				skill = 300,
				max = 300,
				recipes = { 1000 },
				at = 1,
			},
			Mining = { skill = 100, max = 300, recipes = { 20001 }, at = 1 },
		},
	},
}
local rows = C.RecipeRows({ [BOB] = true })
check(#rows == 3, "one row per recipe")
local thing
for _, r in ipairs(rows) do
	if r.key == 1000 then
		thing = r
	end
end
check(thing and thing.count == 2, "a recipe counts its crafters")
check(thing.online == 1, "online crafters are counted")
check(thing.crafters[1].guid == BOB, "online crafters come first")
check(thing.prof == "Blacksmithing", "a recipe knows its profession")
check(#C.RecipeRows({}, "recipe 10") == 1, "search narrows recipes by name")
local cov = C.Coverage()
local byProf = {}
for _, c in ipairs(cov) do
	byProf[c.prof] = c
end
check(
	byProf.Blacksmithing.crafters == 2 and byProf.Blacksmithing.highest == 300,
	"coverage counts crafters and top skill"
)
check(byProf.Mining.status == "only", "one crafter is flagged as the only one")
check(byProf.Blacksmithing.status == "ok", "two crafters are fine")
local counts = C.Counts()
check(
	counts.crafters == 2 and counts.recipes == 3,
	"stat counts: crafters and distinct recipes"
)
db.alts[ME] = BOB
cov = C.Coverage()
byProf = {}
for _, c in ipairs(cov) do
	byProf[c.prof] = c
end
check(
	byProf.Blacksmithing.crafters == 1,
	"an alt and its main count as one crafter"
)
db.alts[ME] = nil
C_TradeSkillUI = nil

-- leave the shared state as found
UnitGUID = realGUID
db.members[ME], db.members[BOB] = nil, nil
db.crafting = { members = {}, names = {} }
C.ResetSync()
C.SetJitter(function()
	return math.random() * 5
end)

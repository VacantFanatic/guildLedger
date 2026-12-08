-- The profession probe describes the shape of what the game returns.
local ns, check = ...

local P = ns.Probe
check(P.Shape(5) == "number", "a number is named by its type")
check(P.Shape("x") == "string", "so is a string")
check(P.Shape({}) == "{}", "an empty table is braces")
check(
	P.Shape({ b = 1, a = "x" }) == "{a=string,b=number}",
	"keys are sorted and typed"
)
check(
	P.Shape({ 1, 2, 3 }) == "[3]number",
	"a plain list shows its length and element type"
)
local schematic = {
	reagentSlotSchematics = {
		{ quantityRequired = 2, reagents = { { itemID = 1 } } },
	},
	recipeID = 9,
}
check(
	P.Shape(schematic)
		== "{reagentSlotSchematics=[1]{quantityRequired=number,reagents=[1]{itemID=number}},recipeID=number}",
	"a schematic shows its reagent slots"
)
check(
	P.Shape({ a = { b = { c = { d = 1 } } } }, 3) == "{a={b={c=...}}}",
	"depth is limited"
)
local wide = {}
for i = 1, 20 do
	wide["k" .. string.char(96 + i)] = i
end
check(P.Shape(wide):find("%.%.%.}$") ~= nil, "wide tables are cut short")

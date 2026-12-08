-- The Horde look: palette, and the iron crown, sigil and banner on the window.
local ns, check = ...

local St = ns.Settings
local C = ns.UI.COLORS
local Chrome = ns.Chrome
local db = GuildLedgerDB
local savedLook = db.settings.look

check(St.DEFAULTS.look == "horde", "new installs start with the Horde look")
local found = false
for _, look in ipairs(St.LOOKS) do
	found = found or look.key == "horde"
end
check(found, "the Horde look can be chosen")

St.SetLook("dark")
local darkPrimary = C.primary[1]
check(St.SetLook("horde"), "the Horde look is accepted")
check(C.primary[1] > C.primary[2] * 2, "primary buttons are blood red")
check(C.primary[1] ~= darkPrimary, "it changes the colours")
check(C.primaryText[1] > 0.8, "button text is bone, not black")
check(ns.UI.TOKENS.accent[1] > ns.UI.TOKENS.accent[3], "the accent is warm")
check(
	C.panel[1] < 0.15 and C.panel[1] > C.panel[3],
	"panels are warm forge iron"
)

-- the window dressing
local function fakeWindow()
	local f = CreateFrame("Frame", nil, UIParent)
	f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	local nav = CreateFrame("Frame", nil, f)
	return f, nav
end

St.SetLook("dark")
local plain, plainNav = fakeWindow()
check(Chrome.Dress(plain, plainNav) == false, "other looks get no dressing")
check(Chrome.Pieces(plain) == nil, "and no art")

St.SetLook("horde")
local f, nav = fakeWindow()
check(Chrome.Dress(f, nav) == true, "the Horde look dresses the window")
local art = Chrome.Pieces(f)
check(art.spikes and art.sigil and art.banner, "crown, sigil and banner exist")
check(#art.corners == 2, "two iron brackets sit at the bottom corners")
check(
	Chrome.Dress(f, nav) == true and #art.corners == 2,
	"dressing twice adds nothing"
)
for _, path in ipairs(Chrome.Paths()) do
	check(path:find("Media\\hd-", 1, true), "art is kept in the Media folder")
end
check(#Chrome.Paths() == 4, "four pieces of art are used")
Chrome.SetShown(f, false)
check(not art.spikes:IsShown(), "the dressing can be hidden")
Chrome.SetShown(f, true)
check(art.spikes:IsShown(), "and shown again")

-- the pixel look: same palette, pixel-art dressing
found = false
for _, look in ipairs(St.LOOKS) do
	found = found or look.key == "pixel"
end
check(found, "the Pixel look can be chosen")
check(St.SetLook("pixel"), "the Pixel look is accepted")
check(C.primary[1] > C.primary[2] * 2, "it keeps the blood red palette")
check(Chrome.Active(), "the Pixel look is dressed too")
local pf, pnav = fakeWindow()
check(Chrome.Dress(pf, pnav) == true, "the Pixel look dresses the window")
local part = Chrome.Pieces(pf)
check(part.spikes and part.sigil and part.banner, "it has the same pieces")
check(#part.corners == 2, "and two corner brackets")
for _, path in ipairs(Chrome.Paths()) do
	check(path:find("Media\\px-", 1, true), "pixel art is kept in Media")
end
check(#Chrome.Paths() == 4, "four pixel pieces are used")
St.SetLook("horde")
check(Chrome.Paths()[1]:find("hd-", 1, true), "Horde keeps its own art")

St.SetLook(savedLook or "dark")

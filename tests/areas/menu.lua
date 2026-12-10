-- UI.OpenMenu: the popup grows to fit its widest label.
local ns, check, frames = ...

local UI = ns.UI
local menu = function()
	return GuildLedgerPopupMenu
end
local noop = function() end

-- the visible item buttons of the popup
local function shownButtons()
	local out = {}
	for _, f in ipairs(frames) do
		if rawget(f, "parent") == menu() and f.shown then
			out[#out + 1] = f
		end
	end
	return out
end

UI.OpenMenu({ { text = "Short", onClick = noop } })
check(menu():GetWidth() == 190, "a short menu keeps the minimum width")

local long = "Ask Thiaha Eaglechaser: I bring materials"
UI.OpenMenu({
	{ text = "Short", onClick = noop },
	{ text = long, onClick = noop },
})
local labelW = #long * 6
check(
	menu():GetWidth() >= labelW + 24,
	"the popup is wide enough for its widest label"
)
local buttons = shownButtons()
check(#buttons == 2, "one button per item")
local allSized = true
for _, b in ipairs(buttons) do
	if b:GetWidth() ~= menu():GetWidth() - 12 then
		allSized = false
	end
end
check(allSized, "every item button is as wide as the popup allows")
check(
	buttons[2]:GetWidth() - 12 >= labelW,
	"the long label fits inside its button"
)

UI.OpenMenu({ { text = "Short", onClick = noop } })
check(menu():GetWidth() == 190, "the popup shrinks back for a short menu")

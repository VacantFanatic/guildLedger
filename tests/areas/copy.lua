-- UI copy: choosers look like choosers, no jargon, messages say what to do.
local ns, check, frames = ...

local db = GuildLedgerDB

-- chooser buttons end in an arrow; nothing tells a player to type /reload
ns.SettingsView.Open()
local function find(prefix)
	for _, f in ipairs(frames) do
		local text = f.text and tostring(f.text)
		if text and text:sub(1, #prefix) == prefix and f.scripts.OnClick then
			return text
		end
	end
end
check(
	(find("Look: ") or ""):find(" >$"),
	"the look button shows a chooser arrow"
)
check(
	(find("Group of ") or ""):find(" >$"),
	"the group size button shows a chooser arrow"
)
check(
	(find("Record automatically") or ""):find(" >$") == nil,
	"toggles do not get the chooser arrow"
)
for _, f in ipairs(frames) do
	local text = f.text and tostring(f.text)
	check(
		not (text and text:find("/reload", 1, true)),
		"no /reload in the panel text: " .. tostring(text)
	)
end
ns.SettingsView.GetUI().buttons.look.scripts.OnClick()
check(
	not ns.SettingsView.message:find("/reload", 1, true)
		and ns.SettingsView.message:find("Reload the UI", 1, true),
	"the look message says to reload the interface in words"
)

-- the prospect list names the rank that is needed
db.members = {
	ME = { name = "Mem Ber", rank = "Member", rankIndex = 3 },
	OFF = { name = "Offi Cer", rank = "Officer", rankIndex = 1 },
}
db.polls.officerRank = 1
UnitGUID = function()
	return "ME"
end
local printed
local savedPrint = ns.Print
ns.Print = function(msg)
	printed = msg
end
ns.Recruits.AddFromUnit("target")
ns.Print = savedPrint
check(
	printed and printed:find("Officer", 1, true),
	"the prospect list refusal names the rank needed"
)

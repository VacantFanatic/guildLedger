-- Minimal WoW API stubs to smoke-test GuildLedger logic outside the game.
local ROOT = (os.getenv("GL_ROOT") or "GuildLedger") .. "/"
local failures = 0
local function check(cond, msg)
	if cond then
		print("ok   " .. msg)
	else
		print("FAIL " .. msg)
		failures = failures + 1
	end
end

local frames = {}
local Frame = {}
Frame.__index = function(t, k)
	if Frame[k] then
		return Frame[k]
	end
	-- unknown widget methods are no-ops returning self
	return function(self)
		return self
	end
end
function Frame:SetScript(ev, fn)
	self.scripts[ev] = fn
end
function Frame:RegisterEvent(ev)
	self.events[ev] = true
end
function Frame:Show()
	self.shown = true
	if self.scripts.OnShow then
		self.scripts.OnShow(self)
	end
end
function Frame:Hide()
	self.shown = false
	if self.scripts.OnHide then
		self.scripts.OnHide(self)
	end
end
function Frame:IsShown()
	return self.shown
end
function Frame:SetShown(v)
	if v then
		self:Show()
	else
		self:Hide()
	end
end
function Frame:SetPoint(p, rel, rp, x, y)
	self.pt = { p, rel, rp, x, y }
end
function Frame:ClearAllPoints()
	self.pt = nil
end
function Frame:GetPoint()
	local p = self.pt
	return p[1], p[2], p[3], p[4], p[5]
end
function Frame:CreateTexture()
	return setmetatable({ scripts = {}, events = {} }, Frame)
end
function Frame:CreateFontString()
	local f = setmetatable({ scripts = {}, events = {} }, Frame)
	f.SetText = function(self, t)
		self.text = t
	end
	return f
end
function Frame:StartMoving()
	self.moving = true
end
function Frame:StopMovingOrSizing()
	self.moving = false
	self.pt = { "BOTTOMLEFT", nil, "BOTTOMLEFT", 321, 123 }
end

function CreateFrame(_, name)
	local f = setmetatable({ scripts = {}, events = {}, shown = true }, Frame)
	if name then
		_G[name] = f
	end
	table.insert(frames, f)
	return f
end

UIParent = CreateFrame("Frame", "UIParent")
UISpecialFrames = {}
tinsert = table.insert
GameTooltip = setmetatable({}, {
	__index = function()
		return function() end
	end,
})
InCombatLockdown = function()
	return false
end
IsInGuild = function()
	return true
end
GetNumGuildMembers = function()
	return 14, 3, 3
end
GetGuildRosterInfo = function(i)
	return "Member" .. i, "Initiate", 4, 20, "Druid"
end
GetGuildRosterLastOnline = function()
	return 0, 0, 3, 5
end
GetBuildInfo = function()
	return "1.60.1", "71139", "Nov 24 2026", 16001
end
GetTime = os.clock
date = os.date
time = os.time
print = print
SlashCmdList = {}
C_Timer = {
	After = function(_, fn)
		fn()
	end,
}
C_GuildInfo = {
	GuildRoster = function() end,
	CanEditPublicNote = function()
		return true
	end,
}
local created = {}
C_Calendar = {
	OpenCalendar = function() end,
	CreateGuildSignUpEvent = function()
		created.type = "signup"
	end,
	EventSetTitle = function(t)
		created.title = t
	end,
	EventSetDate = function(m, d, y)
		created.date = { m, d, y }
	end,
	EventSetTime = function(h, m)
		created.time = { h, m }
	end,
	AddEvent = function()
		created.added = true
	end,
	GetNumGuildEvents = function()
		return 1
	end,
	GetDayEvent = function()
		return { title = "GuildLedger test" }
	end,
	GetNumDayEvents = function()
		return 1
	end,
	EventGetTypes = function()
		return {
			{ displayName = "Raid", eventType = 0 },
			{ displayName = "Dungeon", eventType = 1 },
			{ displayName = "Meeting", eventType = 3 },
		}
	end,
	EventGetTextures = function(t)
		if t == 0 then
			return { { title = "Molten Core" }, { title = "Onyxia's Lair" } }
		elseif t == 1 then
			return { { title = "Deadmines" } }
		end
		return {}
	end,
	EventSetType = function(t)
		created.eventType = t
	end,
	EventSetTextureID = function(i)
		created.texture = i
	end,
}
local calendarToggled = false
ToggleCalendar = function()
	calendarToggled = true
end
ReloadUI = function() end
UnitClass = function()
	return "Druid", "DRUID"
end
GetGuildInfo = function()
	return "Test Guild", "Officer", 1
end
GetGuildRosterMOTD = function()
	return "hi"
end

local function load(file, ns)
	local chunk = assert(loadfile(ROOT .. file))
	return chunk("GuildLedger", ns)
end

local ns = {}
for _, f in ipairs({ "Core.lua", "Launcher.lua", "Window.lua", "Probe.lua" }) do
	load(f, ns)
end

-- Fire ADDON_LOADED
local core
for _, f in ipairs(frames) do
	if f.events.ADDON_LOADED then
		core = f
	end
end
check(core ~= nil, "Core registers ADDON_LOADED")
core.scripts.OnEvent(core, "ADDON_LOADED", "GuildLedger")
check(GuildLedgerDB and GuildLedgerDB.launcher.x == 0, "DB defaults created")
check(ns.Launcher.button ~= nil, "Launcher button created")
local b = ns.Launcher.button
check(b.pt[1] == "CENTER" and b.pt[5] == 150, "default position applied")

-- drag and save
b.scripts.OnDragStart(b)
check(b.moving == true, "drag starts when unlocked")
b.scripts.OnDragStop(b)
check(
	GuildLedgerDB.launcher.x == 321 and GuildLedgerDB.launcher.y == 123,
	"position saved after drag"
)

-- lock blocks drag
SlashCmdList.GUILDLEDGER("lock")
check(GuildLedgerDB.launcher.locked == true, "/gl lock locks")
b.moving = false
b.scripts.OnDragStart(b)
check(b.moving == false, "drag blocked when locked")

-- reset
SlashCmdList.GUILDLEDGER("reset")
check(
	GuildLedgerDB.launcher.x == 0 and GuildLedgerDB.launcher.y == 150,
	"/gl reset restores default"
)

-- hide / show
SlashCmdList.GUILDLEDGER("button")
check(
	GuildLedgerDB.launcher.hidden == true and b.shown == false,
	"/gl button hides"
)
SlashCmdList.GUILDLEDGER("button")
check(
	GuildLedgerDB.launcher.hidden == false and b.shown == true,
	"/gl button shows"
)

-- click opens window, right-click opens menu
b.scripts.OnClick(b, "LeftButton")
check(
	GuildLedgerWindow ~= nil and GuildLedgerWindow.shown == true,
	"left click opens window"
)
b.scripts.OnClick(b, "LeftButton")
check(GuildLedgerWindow.shown == false, "second click closes window")
b.scripts.OnClick(b, "RightButton")
check(
	GuildLedgerLauncherMenu ~= nil and GuildLedgerLauncherMenu.shown == true,
	"right click opens menu"
)
b.scripts.OnClick(b, "RightButton")
check(GuildLedgerLauncherMenu.shown == false, "right click again closes menu")

-- tooltip does not error
b.scripts.OnEnter(b)
b.scripts.OnLeave(b)
check(true, "tooltip handlers run")

-- attention dot
ns.Launcher.SetAttention(true)
check(b.dot.shown == true, "attention dot shows")

-- probe v2
ns.Probe.RunV2()
local p2 = GuildLedgerDB.probe2
check(p2 and #p2.lastOnline == 5, "probe v2 records last-online for 5 members")
check(
	p2.permissions.CanEditPublicNote.result[1] == true,
	"probe v2 calls permission functions"
)
check(
	p2.permissions.CanGuildInvite.type == "nil",
	"missing permission functions are reported"
)
check(
	p2.roles.exists.UnitGroupRolesAssigned == "nil",
	"role API absence reported"
)

-- calendar test
ns.Probe.OpenCalendar()
check(
	calendarToggled == true,
	"Open calendar shows the Blizzard calendar window"
)

-- creating without an instance is refused
ns.Probe.CreateTestEvent()
check(created.added == nil, "test event refused until an instance is picked")

ns.Probe.LoadInstances()
local cat = GuildLedgerDB.probe2.calendarCatalog
check(
	#cat.types == 3 and cat.types[1].textureCount == 2,
	"catalog records types and instance counts"
)
ns.Probe.StepInstance(1)
ns.Probe.CreateTestEvent()
check(
	created.added == true and created.title == "Onyxia's Lair",
	"test event uses the picked instance"
)
check(
	created.eventType == 0 and created.texture == 2,
	"event type and texture id are set"
)
ns.Probe.StepType(1)
ns.Probe.CreateTestEvent()
check(
	created.eventType == 1 and created.title == "Deadmines",
	"switching type picks that type's instances"
)
check(
	GuildLedgerDB.probe2.calendarCreate ~= nil
		and GuildLedgerDB.probe2.calendarReadback ~= nil,
	"calendar create and read-back recorded"
)

-- calendar error path is captured, not thrown
C_Calendar.AddEvent = function()
	error("blocked")
end
ns.Probe.CreateTestEvent()
local steps = GuildLedgerDB.probe2.calendarCreate.steps
check(steps[#steps].result.error ~= nil, "AddEvent failure is recorded")

print(failures == 0 and "ALL PASSED" or (failures .. " FAILED"))
os.exit(failures == 0 and 0 or 1)

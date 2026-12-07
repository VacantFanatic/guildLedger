-- First-run setup: three short pages that turn on the features a player
-- wants. Each choice is applied when setup finishes; skipping changes nothing.
-- Stored in GuildLedgerDB.setup.
local _, GL = ...

local Setup = {}
GL.Setup = Setup

local LOGIN_DELAY = 8

local function store()
	GL.db.setup = GL.db.setup or {}
	return GL.db.setup
end

function Setup.NeedsRun()
	return not store().seen
end

-- What each kind of player usually wants.
function Setup.Suggest(role)
	return {
		reminders = true,
		auto = role == "officer",
		hideByRank = true,
	}
end

function Setup.Skip()
	store().seen = true
end

function Setup.Finish(choices)
	for _, r in ipairs(GL.Schedule.REMINDERS) do
		GL.Schedule.SetReminder(r.key, choices.reminders)
	end
	GL.Attendance.SetAuto(choices.auto)
	GL.Permissions.SetEnabled(choices.hideByRank)
	store().seen = true
end

function Setup.Open()
	GL.SetupView.Open()
end

-- Offers setup once, a few seconds after login, to players in a guild.
function Setup.Init()
	local frame = CreateFrame("Frame")
	frame:RegisterEvent("PLAYER_ENTERING_WORLD")
	frame:SetScript("OnEvent", function()
		C_Timer.After(LOGIN_DELAY, function()
			if Setup.NeedsRun() and IsInGuild() then
				Setup.Open()
			end
		end)
	end)
end

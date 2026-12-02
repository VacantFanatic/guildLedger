-- Who sees what. A feature is open to officers (the rank set on the Polls
-- tab) and above, and, where the game has its own check, only when the game
-- allows it too. This only hides buttons and tabs for convenience; it is
-- not security. If your rank is not known yet everything stays visible, and
-- /gl perms switches the hiding off.
local _, GL = ...

local Permissions = {}
GL.Permissions = Permissions

local function canAddEvent()
	if C_Calendar and type(C_Calendar.CanAddEvent) == "function" then
		local ok, result = pcall(C_Calendar.CanAddEvent)
		if ok then
			return result
		end
	end
	return nil
end

-- rank: needs officer rank. game: optional function; only false denies.
Permissions.FEATURES = {
	tabRoles = { label = "Roles tab", rank = true },
	tabRaids = { label = "Raids tab", rank = true },
	tabRecruits = { label = "Recruits tab", rank = true },
	review = { label = "Review tab", rank = true },
	announce = { label = "Announcements", rank = true },
	absences = { label = "Away notices", rank = true },
	blocklist = { label = "Do-not-invite list", rank = true },
	createEvent = { label = "Create events", rank = true, game = canAddEvent },
	startRaid = { label = "Start raid", rank = true },
}

local function settings()
	return GL.db.permissions
end

function Permissions.Enabled()
	return settings().enabled
end

function Permissions.SetEnabled(on)
	settings().enabled = on and true or false
end

-- Can the current character use this feature?
function Permissions.Can(feature)
	local f = Permissions.FEATURES[feature]
	if not f or not Permissions.Enabled() then
		return true
	end
	if f.rank then
		local rank = GL.Roster.RankOf(GL.Polls.MyGuid())
		if rank ~= nil and rank > GL.Roster.OfficerRank() then
			return false
		end
	end
	if f.game and f.game() == false then
		return false
	end
	return true
end

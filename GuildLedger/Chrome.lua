-- The Horde look's window dressing: a crown of iron spikes along the top
-- edge, a spiked medallion beside the title, brackets on the bottom corners
-- and a red war banner at the foot of the left menu. The art is in Media\
-- (hd-*.tga, drawn for this addon). Only the Horde look uses it; the rest
-- of the window stays flat so numbers and text keep the stage.
local _, GL = ...

local Chrome = {}
GL.Chrome = Chrome

local MEDIA = "Interface\\AddOns\\GuildLedger\\Media\\"
local ART = {
	spikes = MEDIA .. "hd-spikes.tga",
	corner = MEDIA .. "hd-corner.tga",
	sigil = MEDIA .. "hd-sigil.tga",
	banner = MEDIA .. "hd-banner.tga",
}

-- The art added to each window (a plain table, so it works on any frame).
local pieces = setmetatable({}, { __mode = "k" })

function Chrome.Pieces(frame)
	return pieces[frame]
end

function Chrome.Paths()
	return { ART.spikes, ART.corner, ART.sigil, ART.banner }
end

function Chrome.Active()
	return GL.db.settings.look == "horde"
end

local function texture(frame, path, layer)
	local t = frame:CreateTexture(nil, layer or "OVERLAY")
	t:SetTexture(path)
	return t
end

local function crown(frame)
	local t = texture(frame, ART.spikes, "ARTWORK")
	t:SetHeight(32)
	t:SetPoint("BOTTOMLEFT", frame, "TOPLEFT", 12, -3)
	t:SetPoint("BOTTOMRIGHT", frame, "TOPRIGHT", -12, -3)
	-- 128 px of art shows at 64: the spikes repeat along the edge
	t:SetHorizTile(true)
	return t
end

local function corners(frame)
	local list = {}
	for i, side in ipairs({ "BOTTOMLEFT", "BOTTOMRIGHT" }) do
		local t = texture(frame, ART.corner)
		t:SetSize(36, 36)
		t:SetPoint(side, frame, side, i == 1 and -4 or 4, -4)
		if i == 2 then
			t:SetTexCoord(1, 0, 0, 1)
		end
		list[i] = t
	end
	return list
end

local function sigil(frame)
	local t = texture(frame, ART.sigil)
	t:SetSize(44, 44)
	t:SetPoint("TOPLEFT", frame, "TOPLEFT", 10, -6)
	if frame.title then
		frame.title:ClearAllPoints()
		frame.title:SetPoint("LEFT", t, "RIGHT", 8, 0)
	end
	return t
end

local function banner(frame, nav)
	local t = texture(frame, ART.banner)
	t:SetSize(84, 168)
	t:SetPoint("BOTTOM", nav or frame, "BOTTOM", 0, 14)
	return t
end

-- Adds the art once; false when this look has none.
function Chrome.Dress(frame, nav)
	if not Chrome.Active() then
		return false
	end
	if not pieces[frame] then
		pieces[frame] = {
			spikes = crown(frame),
			corners = corners(frame),
			sigil = sigil(frame),
			banner = banner(frame, nav),
		}
	end
	return true
end

function Chrome.SetShown(frame, shown)
	local c = pieces[frame]
	if not c then
		return
	end
	for _, key in ipairs({ "spikes", "sigil", "banner" }) do
		c[key]:SetShown(shown)
	end
	for _, t in ipairs(c.corners) do
		t:SetShown(shown)
	end
end

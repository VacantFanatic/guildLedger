-- The Horde and Pixel looks' window dressing: a crown of iron spikes along
-- the top edge, a spiked medallion beside the title, brackets on the bottom
-- corners and a red war banner at the foot of the left menu. The art is in
-- Media\ (hd-*.tga smooth, px-*.tga pixel art). Other looks stay flat so
-- numbers and text keep the stage.
local _, GL = ...

local Chrome = {}
GL.Chrome = Chrome

local MEDIA = "Interface\\AddOns\\GuildLedger\\Media\\"

-- Per look: file prefix, sizes, and whether to keep texels sharp.
local STYLES = {
	horde = {
		prefix = "hd-",
		crown = 50,
		corner = 36,
		sigil = 44,
		banner = { 84, 168 },
	},
	pixel = {
		prefix = "px-",
		crown = 45,
		corner = 40,
		sigil = 48,
		banner = { 92, 123 },
		sharp = true,
	},
}
local NAMES = { "spikes", "corner", "sigil", "banner" }

local function style()
	return STYLES[GL.db.settings.look]
end

local function path(st, name)
	return MEDIA .. st.prefix .. name .. ".tga"
end

-- The art added to each window (a plain table, so it works on any frame).
local pieces = setmetatable({}, { __mode = "k" })

function Chrome.Pieces(frame)
	return pieces[frame]
end

function Chrome.Paths()
	local st, out = style() or STYLES.horde, {}
	for i, name in ipairs(NAMES) do
		out[i] = path(st, name)
	end
	return out
end

function Chrome.Active()
	return style() ~= nil
end

local function texture(frame, st, name, layer)
	local t = frame:CreateTexture(nil, layer or "OVERLAY")
	if st.sharp then
		pcall(t.SetTexture, t, path(st, name), nil, nil, "NEAREST")
	else
		t:SetTexture(path(st, name))
	end
	return t
end

local function crown(frame, st)
	local t = texture(frame, st, "spikes", "ARTWORK")
	t:SetHeight(st.crown)
	t:SetPoint("BOTTOMLEFT", frame, "TOPLEFT", 12, -3)
	t:SetPoint("BOTTOMRIGHT", frame, "TOPRIGHT", -12, -3)
	-- the tile repeats along the edge
	t:SetHorizTile(true)
	return t
end

local function corners(frame, st)
	local list = {}
	for i, side in ipairs({ "BOTTOMLEFT", "BOTTOMRIGHT" }) do
		local t = texture(frame, st, "corner")
		t:SetSize(st.corner, st.corner)
		t:SetPoint(side, frame, side, i == 1 and -4 or 4, -4)
		if i == 2 then
			t:SetTexCoord(1, 0, 0, 1)
		end
		list[i] = t
	end
	return list
end

local function sigil(frame, st)
	local t = texture(frame, st, "sigil")
	t:SetSize(st.sigil, st.sigil)
	t:SetPoint("TOPLEFT", frame, "TOPLEFT", 10, -6)
	if frame.title then
		frame.title:ClearAllPoints()
		frame.title:SetPoint("LEFT", t, "RIGHT", 8, 0)
	end
	return t
end

local function banner(frame, nav, st)
	local t = texture(frame, st, "banner")
	t:SetSize(st.banner[1], st.banner[2])
	t:SetPoint("BOTTOM", nav or frame, "BOTTOM", 0, 14)
	return t
end

-- Adds the art once; false when this look has none.
function Chrome.Dress(frame, nav)
	local st = style()
	if not st then
		return false
	end
	if not pieces[frame] then
		pieces[frame] = {
			spikes = crown(frame, st),
			corners = corners(frame, st),
			sigil = sigil(frame, st),
			banner = banner(frame, nav, st),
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

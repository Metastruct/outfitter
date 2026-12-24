-- outfitter_status: per-player outfit state, in both realms.
-- Server: what each player has networked, players with an outfit first, then by userid.
-- Client: what this client did with it, visible (non-dormant) players first, then by distance.

local Tag = 'outfitter'
local NTag = 'OF'

module(Tag, package.seeall)

local COL_HEAD = Color(130, 200, 255)
local COL_DIM = Color(140, 140, 140)
local COL_TEXT = Color(220, 220, 220)
local COL_OK = Color(120, 230, 120)
local COL_BUSY = Color(240, 200, 80)
local COL_BAD = Color(240, 110, 90)

-- pads to n columns, always leaving at least one space before the next column
local function Fit(s, n)
	s = tostring(s or "")
	local len = utf8.len(s) or #s
	if len > n - 1 then
		return utf8.sub(s, 1, n - 2) .. "~ "
	end
	return s .. string.rep(" ", n - len)
end

-- column width that fits the longest value (plus a gap), within limits
local function Width(rows, key, title, min, max)
	local w = #title
	for _, r in ipairs(rows) do
		local v = r[key]
		if v then w = math.max(w, utf8.len(v) or #v) end
	end
	return math.Clamp(w + 2, min, max)
end

local function Networked(pl)
	local encoded = pl:GetNetData(NTag)
	if not encoded then return end
	local mdl, download_info, dependency_manifest = DecodeOutfitterPayload(encoded)
	if not mdl then return end
	local deps = istable(dependency_manifest) and istable(dependency_manifest.dependencies) and #dependency_manifest.dependencies or 0
	return mdl, download_info, deps
end

local function Source(download_info, deps)
	local s = tostring(download_info or "-")
	if deps > 0 then s = s .. (" +%d dep%s"):format(deps, deps == 1 and "" or "s") end
	return s
end

if SERVER then
	concommand.Add(Tag .. "_status", function(pl)
		if IsValid(pl) and not pl:IsAdmin() then return end

		local rows = {}
		for _, p in ipairs(player.GetAll()) do
			local mdl, download_info, deps = Networked(p)
			rows[#rows + 1] = { pl = p, mdl = mdl, download_info = download_info, deps = deps or 0 }
			rows[#rows].source = mdl and Source(download_info, deps or 0)
		end
		table.sort(rows, function(a, b)
			if (a.mdl ~= nil) ~= (b.mdl ~= nil) then return a.mdl ~= nil end
			return a.pl:UserID() < b.pl:UserID()
		end)

		local worn = 0
		for _, r in ipairs(rows) do if r.mdl then worn = worn + 1 end end

		local wm = Width(rows, "mdl", "networked model", 18, 90)
		local ws = Width(rows, "source", "source", 8, 70)
		MsgC(COL_HEAD, ("\n=== Outfitter status (server) - %d players, %d with an outfit ===\n"):format(#rows, worn))
		MsgC(COL_DIM, Fit("uid", 6), Fit("player", 22), Fit("networked model", wm), Fit("source", ws), "server model\n")
		for _, r in ipairs(rows) do
			local p = r.pl
			MsgC(COL_TEXT, Fit(p:UserID(), 6), Fit(p:Nick(), 22))
			if r.mdl then
				MsgC(COL_OK, Fit(r.mdl, wm))
				MsgC(COL_TEXT, Fit(r.source, ws))
			else
				MsgC(COL_DIM, Fit("-", wm), Fit("", ws))
			end
			MsgC(COL_DIM, p:GetModel(), "\n")
		end
	end, nil, "(Admin) List each player's networked outfit")

	return
end

-- client --

-- state (short, for the column), its colour, and an optional longer explanation
local function ClientState(pl, me, mdl, download_info)
	if not mdl then
		return "none", COL_DIM
	end

	local rej = GetRejectedRequest(download_info, mdl)
	local rejnote
	if rej ~= nil then
		rejnote = rej and "rejected: " .. table.concat(UIGetRejectReasons(rej), "; ") or "rejected: model is not in the addon"
	end

	if pl:GetModel() == mdl then
		return rejnote and "worn (rejected model)" or "worn", rejnote and COL_BUSY or COL_OK, rejnote
	end
	if pl ~= me and not IsEnabled() then
		return "off (outfitter_enabled 0)", COL_DIM
	end
	if pl.outfitter_changing then
		return "loading", COL_BUSY
	end
	local err = api.describe_outfit_error(pl)
	if err then
		return "error", COL_BAD, err .. (rejnote and " / " .. rejnote or "")
	end
	if rejnote then
		return "rejected", COL_BAD, rejnote
	end
	if pl:IsDormant() then
		return "dormant", COL_DIM, "applies when the player is visible to you"
	end
	if pl ~= me and VisibleFilter(me, pl) then
		return "too far", COL_DIM, "beyond outfitter_distance"
	end
	local hist = download_info and _load_info_history[download_info]
	if hist and hist.state then
		return "pending (" .. tostring(hist.state) .. ")", COL_BUSY
	end
	return "not applied", COL_BUSY
end

-- Prints every player, visible (non-dormant) ones first, then by distance.
-- verbose adds original model, skin/bodygroups and load history per player.
function PrintPlayerStatus(verbose)
	local me = LocalPlayer()
	if not IsValid(me) then return end
	local mypos = me:GetPos()

	local rows = {}
	for _, p in ipairs(player.GetAll()) do
		local mdl, download_info, deps = Networked(p)
		local state, col, detail = ClientState(p, me, mdl, download_info)
		rows[#rows + 1] = {
			pl = p, mdl = mdl, download_info = download_info, deps = deps or 0,
			dist = p:GetPos():Distance(mypos), dormant = p ~= me and p:IsDormant(),
			state = state, col = col, detail = detail,
		}
	end
	table.sort(rows, function(a, b)
		if a.dormant ~= b.dormant then return not a.dormant end
		return a.dist < b.dist
	end)

	local counts = {}
	for _, r in ipairs(rows) do
		local k = r.state:match("^(%a+)")
		counts[k] = (counts[k] or 0) + 1
	end
	local summary = {}
	for k, n in SortedPairs(counts) do summary[#summary + 1] = ("%s %d"):format(k, n) end

	MsgC(COL_HEAD, ("\n=== Outfitter status (client) - %d players: %s ===\n"):format(#rows, table.concat(summary, ", ")))
	MsgC(COL_DIM, ("enabled=%s  maxsize=%s  distance=%s\n"):format(
		tostring(IsEnabled()), NiceLimitSize(OutfitMaxSize()),
		GetDistance() and tostring(math.floor(GetDistance())) or "off"))
	local wm = Width(rows, "mdl", "model", 10, 90)
	MsgC(COL_DIM, Fit("uid", 6), Fit("player", 22), Fit("dist", 7), Fit("state", 24), Fit("model", wm), "source\n")
	for _, r in ipairs(rows) do
		local p = r.pl
		local dist = p == me and "you" or r.dormant and "dorm." or tostring(math.floor(r.dist))
		MsgC(COL_TEXT, Fit(p:UserID(), 6), Fit(p:Nick(), 22))
		MsgC(r.dormant and COL_DIM or COL_TEXT, Fit(dist, 7))
		MsgC(r.col, Fit(r.state, 24))
		if r.mdl then
			MsgC(COL_TEXT, Fit(r.mdl, wm), Source(r.download_info, r.deps), "\n")
		else
			MsgC(COL_DIM, "-\n")
		end
		if r.detail then
			MsgC(r.col, "      -> ", r.detail, "\n")
		end
		if verbose then
			local _, _, skin, bodygroups = p:OutfitInfo()
			local hist = r.download_info and _load_info_history[r.download_info]
			MsgC(COL_DIM, ("      current=%s original=%s skin=%s bodygroups=%s load=%s\n"):format(
				p:GetModel(), tostring(p.original_model), tostring(skin),
				istable(bodygroups) and util.TableToJSON(bodygroups) or tostring(bodygroups),
				hist and tostring(hist.state) .. (hist.error and " (" .. tostring(hist.error) .. ")" or "") or "-"))
		end
	end
end

concommand.Add(Tag .. "_status", function()
	PrintPlayerStatus(false)
end, nil, "List each player's outfit and what this client did with it")

local Tag = 'outfitter'
local NTag = 'OF'

require 'mdlinspect'
require 'gmaparse'

module(Tag, package.seeall)

_M._load_info_history = _M._load_info_history or {}
local _load_info_history = _M._load_info_history

local SAVE = true --TODO: make save after end of debugging

--- Localized phrase for `key` (leading '#' optional), formatted with any extra args.
--- Use this instead of concatenating "#key" with text: GMod only resolves a
--- string that is exactly "#key", so "#key" .. x shows the raw key.
function L(key, ...)
	key = key:gsub("^#", "")
	local phrase = language.GetPhrase(key)
	local n = select('#', ...)
	if n == 0 then return phrase end

	local args = { ... }
	for i = 1, n do
		local v = args[i]
		args[i] = type(v) == "number" and v or tostring(v)
	end

	if phrase ~= key then
		local ok, str = pcall(string.format, phrase, unpack(args, 1, n))
		if ok then return str end
	end

	-- missing/broken phrase (e.g. outdated localization files): still show the data
	for i = 1, n do args[i] = tostring(args[i]) end
	return phrase .. " " .. table.concat(args, " ", 1, n)
end

local Player = FindMetaTable "Player"

function TranslateError(err, ...)
	if err == 'maxverts' then
		err = L"outfitter_err_maxverts"
	elseif err == 'nobones' then
		err = L"outfitter_err_nobones"
	elseif err == 'noattachments' then
		err = L"outfitter_err_noattachments"
	end
	return err
end

function Fullupdate()
	timer.Create(Tag .. 'fullupdate', .2, 1, function()
		UIFullupdate()
		LocalPlayer():ConCommand("record removeme", true)
		RunConsoleCommand 'stop'
	end)
end

--TODO: Make outfitter mount all after enabling?
outfitter_enabled = CreateClientConVar("outfitter_enabled", "1", true, true, "Toggle outfitter outfits on/off")
cvars.AddChangeCallback("outfitter_enabled", function(cvar, old, new)
	if new == '0' then
		DisableEverything()
	elseif new == '1' then
		EnableEverything()
	end
end)

do
	local outfitter_enabled = outfitter_enabled
	function IsEnabled()
		return outfitter_enabled:GetBool()
	end
end

do
	local outfitter_download_notifications = CreateClientConVar("outfitter_download_notifications", "0", true, false, "Show download progress notifications")
	function CanDownloadNotification()
		return outfitter_download_notifications:GetBool()
	end
end


--TODO: Make outfitter mount all after enabling?
outfitter_fix_error_players = CreateClientConVar("outfitter_fix_error_players", "1", true, true, "Fix error player models")
cvars.AddChangeCallback("outfitter_fix_error_players", function(cvar, old, new)

end)

do
	local outfitter_fix_error_players = outfitter_fix_error_players
	function ShouldFixErrorPlayers()
		return outfitter_fix_error_players:GetBool()
	end
end


local function AutoWearTimer()
	if co.make() then return end
	if OUTFITTER_NO_UI then return end
	local _ = coDoAutowear and coDoAutowear()
end

local timestarted = math.huge
local function InitPostEntity()
	timestarted = RealTime()
	timer.Simple(0.5, function()
		timer.Simple(0.5, function()
			timestarted = RealTime()
			AutoWearTimer()
		end)
	end)
end
hook.Add("InitPostEntity", Tag, InitPostEntity)

do
	local outfitter_sounds = CreateClientConVar("outfitter_sounds", "1", true, false, "Play informational sounds")
	function CanPlaySounds()
		local ok = outfitter_sounds:GetBool()
		if not ok then return ok end

		if GetElapsedInteractive() < 30 then return false end

		return ok
	end
end

do
	local outfitter_hands = CreateClientConVar("outfitter_hands", "1", true, false, "Guess hands for playermodels")
	function ShouldHands()
		return outfitter_hands:GetBool()
	end
end

do
	local outfitter_animfix_oldmethod = CreateClientConVar("outfitter_animfix_oldmethod", "0", true, false, "Use fullupdate for local player animations (legacy fix)")
	function UseOldAnimFixMethod()
		return outfitter_animfix_oldmethod:GetBool()
	end

	function FixLocalPlayerAnimations(allow_old)
		if allow_old and UseOldAnimFixMethod() then
			return Fullupdate()
		end
		dbgn(8, "FixLocalPlayerAnimations()", allow_old and "allow_old" or "")
		-- credits to Henke for finding a possible "fix"
		local state = LocalPlayer():GetPredictable()
		LocalPlayer():SetPredictable(not state)
		LocalPlayer():SetPredictable(state)
	end
end

do
	-- -1: server preference
	-- 0: force disable distance check
	-- 1: force enable distance check
	local outfitter_distance_mode = CreateClientConVar("outfitter_distance_mode", "-1", true, false, "Distance mode: -1=server pref, 0=disable, 1=enable")
	local outfitter_distance = CreateClientConVar("outfitter_distance", "2047", true, false, "Max distance in units for outfit downloads")
	function ShouldDistance()
		local mode = outfitter_distance_mode:GetInt()
		if mode == 0 then
			return false
		elseif mode == 1 then
			return true
		end
		return ServerSuggestDistance()
	end

	function GetDistance()
		local d = outfitter_distance:GetFloat()
		if ShouldDistance() then return d > 0 and d end
	end

	function VisibleFilter(pl1, pl2)
		local pos1, pos2 = pl1:GetPos(), pl2:GetPos()
		local dist = GetDistance()
		if not dist then return false end
		return pos1:DistToSqr(pos2) > (dist * dist)
	end
end

do
	local outfitter_nohighperf = CreateClientConVar("outfitter_nohighperf", "0", false, false, "Disable high performance mode")
	local highperf = 0
	local prehighperf = true
	function IsHighPerf()
		return prehighperf or (not outfitter_nohighperf:GetBool() and highperf > 0)
	end

	function SetHighPerf(mode, refresh_all)
		local washigh = highperf > 0
		highperf = highperf + (mode and 1 or -1)
		highperf = highperf < 0 and 0 or highperf
		assert(highperf < 12, "HIGHPERF FAIL")
		local ishigh = highperf > 0

		if ishigh ~= washigh and refresh_all then
			RefreshPlayers()
		end
	end

	hook.Add("RenderScene", Tag .. '_highperf', function()
		prehighperf = false
		hook.Remove("RenderScene", Tag .. '_highperf')
		dbgn(2, 'Stopping forced highperf mode', IsHighPerf())
	end)

	function coMinimizeGarbage()
		for i = 1, 2048 do
			if collectgarbage('step', math.ceil(i ^ 2)) then
				local steps_done = (i + 1) ^ 2 - 1
				return steps_done
			end
			co.waittick()
		end
		return 2049 ^ 2 - 1
	end
end

--TODO
do
	local outfitter_use_autoblacklist = CreateClientConVar("outfitter_use_autoblacklist", "0", true, false, "Auto-blacklist outfits that crash you")
	function AutoblacklistEnabled()
		return outfitter_use_autoblacklist:GetBool()
	end
end

local function refresh_dependencies()
	timer.Create(Tag .. "_dependency_refresh", .5, 1, function()
		if RefreshDependencies then RefreshDependencies() end
	end)
end

do
	local outfitter_allow_dependencies = CreateClientConVar("outfitter_allow_dependencies", "1", true, false, "Mount selected workshop dependencies with outfits")

	cvars.AddChangeCallback("outfitter_allow_dependencies", function(cvar, old, new)
		if tonumber(old) == 0 and tonumber(new) ~= 0 then
			refresh_dependencies()
		end
	end)

	function ShouldMountChildren()
		return outfitter_allow_dependencies:GetBool()
	end

	function OutfitMaxSize()
		return outfitter_maxsize:GetFloat() * 1000 * 1000
	end

	-- what players who never changed outfitter_maxsize download at most
	function OutfitDefaultMaxSize()
		return (tonumber(outfitter_maxsize:GetDefault()) or 0) * 1000 * 1000
	end

	-- size limits are whole megabytes (outfitter_maxsize), decimals only add noise
	function NiceLimitSize(bytes)
		return ("%d MB"):format(math.Round(bytes / 1000 / 1000))
	end

	-- rounded up, so something just over a limit never reads as equal to it
	function NiceSizeMB(bytes)
		return ("%d MB"):format(math.ceil(bytes / 1000 / 1000))
	end

	function OutfitDefaultMaxSizeText()
		return L("outfitter_maxdlsizedefault", NiceLimitSize(OutfitDefaultMaxSize()))
	end
end

--TODO
do
	local function proc(data)
		if istable(data) then data = table.concat(data, "\n") end

		local t = {}
		for l in data:gmatch '[^\r\n]+' do
			if #string.Trim(l) > 0 then
				table.insert(t, string.Trim(l):lower())
			end
		end
		return t, table.concat(t, "\n")
	end
	local blocklist = proc(file.Read("outfitter_blocklist.txt") or "") or {}
	function SetTitleBlocklist(str)
		local thelist, data = proc(str)
		blocklist = thelist
		file.Write("outfitter_blocklist.txt", data)
		ClearTemporaryAllows()
	end

	function GetTitleBlocklist()
		return blocklist
	end

	-- Session-only bypasses for specific workshop items ("temporarily unblock").
	-- These skip the local title blocklist and the outfitter_maxsize limit; the NSFW/content rating filter still applies.
	local temporary_allows = {}

	function TemporarilyAllowWS(wsid)
		if not wsid then return end
		temporary_allows[tostring(wsid)] = true
	end

	function ClearTemporaryAllows()
		temporary_allows = {}
	end

	function IsTemporarilyAllowed(wsid)
		if not wsid then return false end
		return temporary_allows[tostring(wsid)] == true
	end

	function IsTitleNSFW(title)
		if not AllowNSFW() and (title:lower():find "nsfw" or title:find " 18%+ " or title:find "18%+$") then
			return true
		end
		return false
	end

	-- Returns false when not blocked, or a human-readable reason when blocked.
	-- wsid, when given, is honoured by the temporary-unblock feature (session-only).
	function IsTitleBlocked(title, content_descriptors, wsid)
		if not AllowNSFW() then
			if content_descriptors then
				for _, desc in ipairs(content_descriptors) do
					if desc ~= "gore" and (desc == "adult_only" or desc == "general_mature" or desc == "suggestive" or desc == "nudity") then
						return L("outfitter_err_rating", desc)
					end
				end
			end
			if IsTitleNSFW(title) then
				return L"outfitter_err_rating_title"
			end
		end

		if not IsTemporarilyAllowed(wsid) then
			local t = title and title:lower()
			for _, l in pairs(blocklist) do
				if t and t:find(l, 1, true) then
					return L("outfitter_err_titlefilter_term", l)
				end
			end
		end

		return false
	end

	function IsAddonNSFWBlocked(fileinfo, wsid)
		return IsTitleBlocked(fileinfo.title, fileinfo.content_descriptors, wsid)
	end

	-- Turns raw outfitter error codes/strings (e.g. "blocked title") into something
	-- descriptive enough to show in the hover HUD and context menu.
	function ExplainErrorCode(err, download_path)
		if err == 'blocked title' then
			if download_path then
				local cached = _ws_cache and _ws_cache[download_path]
				if istable(cached) then
					local fileinfo = cached[1]
					if istable(fileinfo) and isstring(fileinfo.title) then
						local reason = IsTitleBlocked(fileinfo.title, fileinfo.content_descriptors, download_path)
						if reason then
							return reason
						end
					end
				end
			end
			return L"outfitter_err_titlefilter"
		end
		if err == 'oversize' then
			return L"outfitter_err_oversize"
		end
		if err == 'mdl' or err == 'invalid' then
			return L"outfitter_err_mdl"
		end
		if err == 'download' then
			return L"outfitter_err_download"
		end
		if err == 'file-corrupt' then
			return L"outfitter_err_file_corrupt"
		end
		if err == 'file-missing' then
			return L"outfitter_err_file_missing"
		end
		if err == 'file' then
			return L"outfitter_err_file"
		end
		if err == 'notgma' then
			return L"outfitter_err_notgma"
		end
		if err == 'decompress' then
			return L"outfitter_err_decompress"
		end
		if err == 'lzma-nosize' then
			return L"outfitter_err_lzma_nosize"
		end
		if err == 'gma-parse' then
			return L"outfitter_err_gma_parse"
		end
		if err == 'mount' then
			return L"outfitter_err_mount"
		end
		if err == 'gmarebuild' then
			return L"outfitter_err_gmarebuild"
		end
		if err == 'new_addon' then
			return L"outfitter_err_new_addon"
		end
		if err == 'banned' then
			return L"outfitter_err_banned"
		end
		if err == 'undownloadable' then
			return L"outfitter_err_undownloadable"
		end
		if err == 'noplayer' then
			return L"outfitter_err_noplayer"
		end
		if err == 'outdated' then
			return L"outfitter_err_outdated"
		end
		if err == 'canoutfit' then
			return L"outfitter_err_canoutfit"
		end
		if err == 'disabled' then
			return L"outfitter_err_disabled"
		end
		if err == 'http-manual' or err == 'http-warning' then
			return L"outfitter_err_http_manual"
		end
		if err == 'http-friends' then
			return L"outfitter_err_http_friends"
		end
		if err == 'http-untrusted' then
			return L("outfitter_err_http_untrusted", URLDomain(tostring(download_path)))
		end
		return err
	end
end


do
	local outfitter_extra_safe_downloading = CreateClientConVar("outfitter_extra_safe_downloading", "0", true, false, "Extra safe / paranoid download mode")
	function IsParanoidMode()
		return outfitter_extra_safe_downloading:GetBool()
	end
end

do
	-- Censorship depends on steam language
	-- shortest racial slur from every language from steam api in 2021
	local racial_slur_testers = util.Base64Decode(
	"bmlnZ2VyCmhvbW8KYmliYQpwaWNoa3UKbmVncgpsZXNiYQpwZApqaWQKz4DOv8+Nz4PPhM63CmphcMOzCmNoZWNjCuyVoOyekAptYXJpY2EKY2lwCmZ1ZmEKbXVpc3QKZmF4YQpvw6cK0LPQtdC5CsSRxKk=")
	:Split("\n")
	local is_steam_filtering_chat = nil

	function IsSteamFilteringChat()
		if is_steam_filtering_chat ~= nil then return is_steam_filtering_chat end

		-- we can only loosen restrictions so this should catch most cases
		-- BUG: We cannot catch custom filtered words, but the player then likely has filtering on regardless
		for filter_mode = TEXT_FILTER_UNKNOWN, TEXT_FILTER_NAME do
			for _, racial_slur_test in pairs(racial_slur_testers) do
				local filtered = util.FilterText(racial_slur_test, filter_mode)

				if filtered ~= racial_slur_test then
					is_steam_filtering_chat = true

					return true
				end
			end
		end

		is_steam_filtering_chat = false

		return false
	end

	--global nsfw?
	local nsfw = CreateClientConVar("nsfw", "1", true, true,
		"Allow NSFW content (Steam can still block with text filter)")
	function AllowNSFW()
		return not IsSteamFilteringChat() and nsfw:GetBool()
	end
end

do
	local outfitter_download_strip_lua = CreateClientConVar("outfitter_download_strip_lua", "1", true, false, "Strip Lua files from downloaded GMAs (exploit protection)")
	function ShouldStripLuaFromDownloads()
		return outfitter_download_strip_lua:GetBool()
	end
end

do
	-- Whose outfits may be downloaded from HTTP URLs without asking.
	-- Manual: only when picked from the player's right-click menu (api.retry_outfit).
	local MANUAL, EVERYONE, FRIENDS = 0, 1, 2
	local outfitter_allow_http = CreateClientConVar("outfitter_allow_http", tostring(EVERYONE), true, false,
		"Download outfits from outside the Workshop: 0 = manually (right-click a player), 1 = everyone's, 2 = friends' only", 0, 2)
	local outfitter_allow_unsafe_http = CreateClientConVar("outfitter_allow_unsafe_http", "0", true, false, "Load outfits from untrusted URLs (may leak IP)")

	-- The first automatic HTTP download ever waits for ShowHTTPWarning (cl_hud.lua)
	local warned_key = Tag .. '_http_warned'
	local warned = util.GetPData("0", warned_key) == "1"

	function HTTPWarningShown()
		return warned
	end

	function SetHTTPWarningShown(shown)
		warned = shown ~= false
		if warned then
			util.SetPData("0", warned_key, "1")
		else
			util.RemovePData("0", warned_key)
		end
	end

	function SetHTTPManual()
		outfitter_allow_http:SetInt(MANUAL)
	end

	function AllowsUntrustedURLs()
		return outfitter_allow_unsafe_http:GetBool()
	end

	cvars.AddChangeCallback("outfitter_allow_http", function()
		-- whoever changes this knows what it does
		SetHTTPWarningShown()
		RetryHTTPPlayers()
	end, Tag)

	cvars.AddChangeCallback("outfitter_allow_unsafe_http", function(_, _, new)
		if tobool(new) then RetryHTTPPlayers() end
	end, Tag)

	-- Fills a DComboBox with the outfitter_allow_http choices
	function SetupHTTPModeCombo(combo)
		combo:SetSortItems(false)
		combo:SetTooltip("#outfitter_http_modetip")
		combo.OnSelect = function(_, _, _, data)
			outfitter_allow_http:SetInt(tonumber(data))
			-- picking the current value again is an answer to the first download warning, too
			if not warned then
				SetHTTPWarningShown()
				RetryHTTPPlayers()
			end
		end
		combo:AddChoice("#outfitter_http_everyone", tostring(EVERYONE), nil, "icon16/world.png")
		combo:AddChoice("#outfitter_http_friends", tostring(FRIENDS), nil, "icon16/group.png")
		combo:AddChoice("#outfitter_http_manual", tostring(MANUAL), nil, "icon16/mouse.png")
		combo:SetConVar("outfitter_allow_http")
	end

	function URLDomain(url)
		return (url:match("^%w-://(.+)") or url):match("^([^/]+)") or url
	end

	-- Is the URL on a trusted download site (or are untrusted ones allowed)?
	function AllowedHTTPURL(url)
		if outfitter_allow_unsafe_http:GetBool() then return true end
		if _G.gurl and _G.gurl.check_url then
			return _G.gurl.check_url(url)
		end
		return false, "gurl addon missing"
	end

	-- URLs the user typed in themselves this session: they may wear these even when
	-- the URL is not on the allowed list (other players will still refuse them).
	local own_urls = {}
	function AllowHTTPURLForSelf(url)
		own_urls[url] = true
	end

	-- URLs picked from a player's right-click menu this session. Still have to be on a trusted site.
	local manual_urls = {}
	function AllowHTTPURLManually(url)
		manual_urls[url] = true
	end

	-- Returns true, or false and an error code for ExplainErrorCode
	function AllowedHTTPURLFor(url, pl)
		local is_me = pl == LocalPlayer()
		if is_me and own_urls[url] then return true end

		if not AllowedHTTPURL(url) then return false, "http-untrusted" end
		if manual_urls[url] then return true end

		local mode = outfitter_allow_http:GetInt()
		if mode == MANUAL then return false, "http-manual" end
		if mode == FRIENDS and not is_me and not IsFriend(pl) then return false, "http-friends" end

		if not warned then
			ShowHTTPWarning()
			return false, "http-warning"
		end

		return true
	end

	-- Would downloading it manually help?
	function IsHTTPManualError(err)
		return err == "http-manual" or err == "http-friends" or err == "http-warning"
	end

	-- The settings changed: try the outfits they were blocking again
	function RetryHTTPPlayers()
		for _, pl in player.Iterator() do
			local last = pl.outfitter_last_error
			if last and (IsHTTPManualError(last.error) or last.error == "http-untrusted") then
				if pl == LocalPlayer() then
					local mdl, download_info, skin, bodygroups = pl:OutfitInfo()
					if mdl then
						OnChangeOutfit(pl, mdl, download_info, skin, bodygroups, pl:OutfitDependencyManifest())
					end
				else
					pl.outfitter_nvar = nil
					OnPlayerVisible(pl)
				end
			end
		end
	end

	-- Called when the user enters a URL in the GUI. Returns whether to go ahead and wear it.
	-- Their own choice, so this works no matter whose outfits outfitter_allow_http lets through.
	function CheckOwnHTTPURL(url)
		if not AllowedHTTPURL(url) then
			chat.AddText(Color(255, 100, 0), "[Outfitter] ", Color(255, 255, 255), L("outfitter_warnlist_others", URLDomain(url), "https://github.com/Metastruct/outfitter/#http-url-feature"))
		end
		AllowHTTPURLForSelf(url)
		return true
	end

	function AddHTTPWhitelist(str, strtype)
		if not strtype or strtype == "url" then
			if not str:find "^https?://" then
				error("Invalid URL: " .. str)
			end
		elseif strtype == "pattern" then
			-- TODO
		else
			error("Invalid type: " .. tostring(strtype))
		end
	end
end

-- never save because of malicious servers?
do
	local outfitter_unsafe = CreateClientConVar("outfitter_unsafe", "0", false, false, "Remove some outfit checks (for self only). Create cfg/outfitter_force_unsafe.cfg to force enable (will print a warning).")

	if file.Exists("cfg/outfitter_force_unsafe.cfg", "GAME") then
		outfitter_unsafe:SetInt(1)
	end

	local warned = false

	function IsUnsafe()
		return outfitter_unsafe:GetBool()
	end

	local function UnsafeSpawnWarn(ent)
		local me = LocalPlayer()
		if ent ~= me then return end
		if warned then return end
		if not outfitter_unsafe:GetBool() then return end
		if not file.Exists("cfg/outfitter_force_unsafe.cfg", "GAME") then return end

		warned = true

		MsgC(Color(255, 100, 0), "[Outfitter] WARNING: Unsafe mode force-enabled by cfg/outfitter_force_unsafe.cfg\n")
		chat.AddText(Color(255, 100, 0), "[Outfitter] ", Color(255, 255, 255), "WARNING: Unsafe mode force-enabled by cfg/outfitter_force_unsafe.cfg")
	end

	hook.Add("OnEntityCreated", Tag, UnsafeSpawnWarn)
end

do
	-- TODO: OnPlayerVisible calling

	local outfitter_friendsonly = CreateClientConVar("outfitter_friendsonly", "0", true, false, "Block outfits from non-friends")

	cvars.AddChangeCallback("outfitter_friendsonly", function(cvar, old, new)
		if new == '1' then
			EnableEverything()
		end
	end)


	function IsFriend(pl)
		if pl.IsFriend then
			return LocalPlayer():IsFriend(pl)
		end

		return pl:GetFriendStatus() == "friend"
	end

	function IsFriendly(pl)
		return not outfitter_friendsonly:GetBool() or IsFriend(pl)
	end
end

--TODO
local outfitter_failsafe = CreateClientConVar("outfitter_failsafe", "0", true, false, "Ticked automatically after crash detected from outfit apply")
function IsFailsafe()
	return outfitter_failsafe:GetBool()
end

function SetFailsafe()
	if not outfitter_failsafe.Set then return end
	outfitter_failsafe:Set '1'
end

--TODO
outfitter_maxsize = CreateClientConVar("outfitter_maxsize", "70", true, false, "Max download size (MB) for an outfit + dependencies")

if outfitter_maxsize:GetFloat()==60 then
	-- Override old default 
	outfitter_maxsize:SetInt(70)
end

cvars.AddChangeCallback("outfitter_maxsize", function(cvar, old, new)
	old = tonumber(old) or 0
	new = tonumber(new) or 0

	if ShouldMountChildren and ShouldMountChildren() and old > 0 and (new <= 0 or new > old) then
		refresh_dependencies()
	end
end)

-- Model enforcing

-- ragdoll model

local function Enforce(rag)
	local mdl = rag.enforce_model
	if mdl then
		--TODO: not having this causes crashes?
		rag:InvalidateBoneCache()

		rag:SetModel(mdl)
		rag:InvalidateBoneCache()
	end
end

local enforce_models = {}
function ThinkEnforce_DeathRagdoll()
	for rag, count in next, enforce_models do
		if rag:IsValid() and count > 0 then
			enforce_models[rag] = count - 1
			Enforce(rag)
		else
			enforce_models[rag] = nil
		end
	end
end

function DeathRagdoll_RenderOverride(rag)
	if rag.enforce_model then
		rag:SetModel(rag.enforce_model)
		if enforce_models[rag] then
			rag:InvalidateBoneCache()
		end
	end
	rag:DrawModel()
end

local cache = {}
local function BadRagdoll(mdl)
	local cached = cache[mdl]
	if cached ~= nil then return cached end
	cache[mdl] = false

	local sz = file.Size(mdl:gsub("%.mdl$", '.phy'), 'GAME')

	if sz and sz > 100 * 1000 then
		cached = true
	end
	cache[mdl] = cached

	return cached
end

function OnDeathRagdollCreated(rag, pl)
	local mdl = pl:GetEnforceModel()
	if not mdl then return end

	if BadRagdoll(mdl) then
		dbgn(2, 'Bad ragdoll', mdl)
		if not IsUnsafe() then
			return
		end
	end

	local mdlr          = rag:GetModel()
	local mdlp          = pl:GetModel()

	local hasenforced   = mdlr == mdl
	local isplyenforced = mdlp == mdl
	dbgn(2, "DeathRagdollEnforce", pl, rag, mdl, hasenforced and ("ENFORCED RAG: " .. tostring(mdlr)) or "",
		isplyenforced and "" or ("NOT ENFORCED PLY: " .. tostring(mdlp)))

	rag.enforce_model = mdl
	enforce_models[rag] = 8
	Enforce(rag)

	rag.RenderOverride = DeathRagdoll_RenderOverride
end

-- player model
-- TODO: ResetHull()
local function Enforce(pl)
	if pl.enforce_model then
		pl:SetModel(pl.enforce_model)
		pl:ResetHull() -- sorry PAC
	end
end

local enforce_models = {}
function ThinkEnforce()
	for pl, count in next, enforce_models do
		if pl:IsValid() and count > 0 then
			enforce_models[pl] = count - 1
			Enforce(pl)
		else
			enforce_models[pl] = nil
		end
	end
end

-- Set model and start setting it for next 3 ticks while some other forces fight us
--TODO: what forces
function StartEnforcing(pl)
	enforce_models[pl] = 34
	Enforce(pl)
end

-- Set or unset actual model to be enforced clientside
--TODO: Check if loaded, if not: Refine so that the model is parsed for materials, load materials and then enforce model. less lag!
function Player.EnforceModel(pl, mdl, nocheck)
	dbg("EnforceModel", pl, mdl or "UNENFORCE")

	if not mdl then
		if pl.original_model then
			pl:SetModel(pl.original_model)
			pl.original_model = nil
		end
		pl.enforce_model = nil

		-- need to fullupdate or it doesn't reset either
		if pl == LocalPlayer() then
			FixLocalPlayerAnimations(true)
		end

		return true
	end

	if not nocheck then
		local exists = HasMDL(mdl)
		if not exists then return false, "invalid" end
	end

	local curmdl = pl:GetModel()
	local curenforce = pl.enforce_model
	local origmdl = pl.original_model

	if not origmdl then
		if not curmdl or curmdl == "" or curmdl == "models/error.mdl" or curmdl == "models/player.mdl" then
			dbg("EnforceModel", "invalid GetModel", curmdl)
			curmdl = nil
		end
		pl.original_model = curmdl
	
	elseif curmdl and curmdl ~= origmdl and curmdl ~= curenforce then
		--NOTE: WARNING: This is a fix attempt at finding original_model when it changes serverside while forcing outfitter playermodel
		local valid = curmdl ~= "" and curmdl ~= "models/error.mdl" and curmdl ~= "models/player.mdl"
		if valid then
			pl.original_model = curmdl
		end
	end

	pl.enforce_model = mdl

	StartEnforcing(pl)

	if pl == LocalPlayer() and curmdl ~= mdl then
		LazyFullupdate(mdl)
		if pl:GetNWBool("IsListenServerHost", false) or not mdl then
			FixLocalPlayerAnimations(true)
		end
	end

	return true
end

function Player.GetEnforceModel(pl, mdl)
	return pl.enforce_model
end

function OnPlayerInPVS(pl)
	if not pl.enforce_model then return end

	local neworig = pl:GetModel()
	if neworig and neworig ~= "" and neworig ~= "models/error.mdl" and neworig ~= "models/player.mdl" then
				--NOTE: WARNING: This is a fix attempt at finding original_model when it changes serverside while forcing outfitter playermodel
		pl.original_model = neworig
	end
	dbgn(2, "OnPlayerInPVS", "enforce", pl, pl.enforce_model, "orig", pl.original_model, "new", neworig)
	StartEnforcing(pl)
end

--TODO: REVISIT (Single frame spazzing on local player wear)
local recursing
local localpl
hook.Add("PlayerPostThink", Tag, function(p)
	localpl = localpl or LocalPlayer()
	if p ~= localpl then
		return
	end

	if recursing then return end
	recursing = true

	Enforce(p)
	--p:DrawModel()

	recursing = false
	--return true
end)

-- Between Think and This is where the player gets reset to original model for some reason, every think
local recursing
hook.Add("PlayerTick", Tag, function(p)
	localpl = localpl or LocalPlayer()
	if p ~= localpl then
		return
	end

	if recursing then return end
	recursing = true

	Enforce(p)

	recursing = false
end)

local MAX_LZMA_SIZE = 1024 * 1024 * 512

-- Unpacked size of an LZMA file (what util.Compress makes), or nil and an error code
function LZMASize(fpath)
	-- if IsUGCFilePath(fpath) -- TODO

	local f = file.Open(fpath, 'rb', 'MOD')

	if not f then
		return nil, "file"
	end

	local dat = f:Read(14)
	f:Close()

	if not dat or #dat < 14 then return nil, 'notlzma' end

	-- Tools that stream their output (xz, 7-Zip with stdin) leave the size out, but util.Decompress needs it
	if dat:sub(6, 13) == ("\255"):rep(8) and dat:byte(1) < 225 then
		return nil, 'lzma-nosize'
	end

	local decompressed_size = util.DecompressInfo(dat)
	if not decompressed_size or decompressed_size <= 0 then return nil, 'notlzma' end
	if decompressed_size > MAX_LZMA_SIZE then
		return nil, 'oversize'
	end

	--TODO: Check 2^n and 2^n + 2^(n-1)
	-- https://svn.python.org/projects/external/xz-5.0.3/doc/lzma-file-format.txt

	return decompressed_size
end

function TestLZMA(fpath)
	local size, err = LZMASize(fpath)
	if not size then return false, err end
	return true
end

function GMABlacklist(fpath, wsid)
	assert(fpath)

	local f = file.Open(fpath, 'rb', 'MOD')
	dbg("GMABlacklist", fpath, f and "" or (IsUGCFilePath(fpath) and "UGC, SKIP" or "INVALIDFILE"))

	if not f then
		if IsUGCFilePath(fpath) then return true, 'file' end -- Can no longer access gma data
		return nil, "file"
	end

	local gma, err = gmaparse.Parser(f)
	if not gma then return nil, err end

	local ok, err = gma:ParseHeader()
	if not ok then return nil, err end


	local paths = {}
	local check_vtfs = {}
	for i = 1, 8192 * 2 do
		local entry, err = gma:EnumFiles()
		if not entry then
			if err then dbge("GMABlacklist", "enumfiles", wsid, err) end
			break
		end
		local path = entry.Name
		assert(path)

		paths[#paths + 1] = path:lower()
		if path:Trim():sub(-4):lower() == '.vtf' then
			--print(path,entry.Offset)
			assert(not check_vtfs[entry.Offset])
			check_vtfs[entry.Offset] = path
		end
	end

	local endheader = f:Tell()

	if not next(check_vtfs) then dbgn(3, "CheckVTF", "none found??") end

	for offset, path in next, check_vtfs do
		dbgn(2, "CheckVTF", path)

		if not gma:SeekToFileOffset(offset) then return nil, 'seekfail' end

		local dat, err = file.ParseVTF(f)
		if not dat then
			dbge("GMABlacklist", "ParseVTF", path, wsid, "could not parse", err)
		elseif dat.width > 4096 or dat.height > 4096 then
			dbge("GMABlacklist", "ParseVTF", wsid, "oversize")
			return nil, 'oversize vtf'
		end
	end

	for i = 1, #paths do
		local path = paths[i]

		--Check 1: modules
		if path:find("includes", 4, true) and path:gsub("\\", "/"):gsub("/./", "/"):gsub("/./", "/"):gsub("/+", "/"):find("lua/includes/", 1, true) then
			return nil, "includes"
		end

		--Check 2
		-- Model overrides / script overrides / config overrides / etc
	end

	return true
end

function GMAParseModels(gma)
	assert(gma)
	local mdls, vvds, mdlfiles, phys = {}, {}, {}, {}
	for i = 1, 32000 do
		local entry, err = gma:EnumFiles()
		if not entry then
			if err then
				dbge("GMAParseModels", err)
				return nil, err
			end
			break
		end
		local path = entry.Name
		local ext = path:sub(-4):lower()
		local path_extless = path:sub(1, -5):lower()

		if ext == '.mdl' then
			mdls[#mdls + 1] = table.Copy(entry)
		elseif ext == '.vvd' then
			mdlfiles[path_extless] = true
			vvds[path:lower()] = entry.Offset
		elseif ext == '.vtx' then
			--mdlfiles[path:gsub("%.[^%.]+%.vtx$",""):lower()] = true
			mdlfiles[path_extless] = true
		elseif ext == '.phy' then
			phys[path_extless] = { entry.Offset, entry.Size }
		end
	end
	return mdls, vvds, mdlfiles, phys
end

function FileListParseModels(files)
	local mdls, vvds, mdlfiles, phys = {}, {}, {}, {}
	for _, path in pairs(files) do
		local ext = path:sub(-4):lower()
		local path_extless = path:sub(1, -5):lower()

		if ext == '.mdl' then
			mdls[#mdls + 1] = { Name = path, path = path, nogma = true }
		elseif ext == '.vvd' then
			mdlfiles[path_extless] = true
			vvds[path:lower()] = true
		elseif ext == '.vtx' then
			--mdlfiles[path:gsub("%.[^%.]+%.vtx$",""):lower()] = true
			mdlfiles[path_extless] = true
		elseif ext == '.phy' then
			phys[path_extless] = true
		end
	end
	return mdls, vvds, mdlfiles, phys
end

-- purge {false,false,good,false}
function RemoveListVals(t, val)
	for i = #t, 1, -1 do
		if t[i] == val then
			table.remove(t, i)
		end
	end
end

function CategorizeBadModelPath(n)
	if n:find("/c_arms", 1, true) then return "arms" end
	if n:find("/c_hands", 1, true) then return "arms" end
	if n:find("arms.", 1, true) then return "arms" end
	if n:find("hands.", 1, true) then return "arms" end
	if n:find("/c_", 1, true) then return "viewmodel" end
	if n:find("/w_", 1, true) then return "worldmodel" end
	--if n:find("_animations.mdl",1,true) 	then return "animation" end
	if n:find("_animation", 1, true) then return "animation" end
	if n:find("_anims_", 1, true) then return "animation" end
	if n:find("/weapons/.", 1, true) then return "prop" end
	if n:find("/prop_", 1, true) then return "prop" end
	if n:find("/props_", 1, true) then return "prop" end
end

function CheckPHY(gma, phys, path_extless)
	local data = phys[path_extless]
	if not istable(data) then return true end

	--if phy_size then
	--	if not IsUnsafe() and phy_size>128*1000 then
	--		return false,'filesize'
	--	end
	--end
	local phy_offset = data[1]
	if phy_offset then
		if not gma:SeekToFileOffset(phy_offset) then return nil, "seekfail" end
	end
	return true
end

function CheckVVD(gma, vvds, path_extless, path_fd)
	-- validate VVD vertex count
	local vvd_offset = vvds[path_extless .. '.vvd'] or vvds[path_extless .. '.VVD']
	if vvd_offset then
		if gma and not gma:SeekToFileOffset(vvd_offset) then return nil, "seekfail" end
		local ok, in_err, verts = ValidateVVDVerts(not gma and path_extless .. '.vvd' or gma:GetFile())
		if not ok and in_err == 'file missing' then
			dbgn("CheckVVD", "ValidateVVDVerts", path_extless, in_err, verts)
			return true
		end
		if not ok then
			dbg("CheckVVD", "ValidateVVDVerts", path_extless, in_err, verts)
			if not IsUnsafe() then
				if DrawingDecals() then
					return false, in_err
				end
			end
		end
		return true
	else
		dbg("CheckVVD", "vvd not found?", path_extless .. '.vvd')
	end
end

function GetGMAFiles(fpath)
	local ok, files = MountWS(fpath)
	if ok and files then
		return files
	end
	return nil, files
end

-- helper function that probably should not exist
local function GMAORFILE(a, gma, ...)
	if gma then return gma, ... end
	if isstring(a) then return a end
	a:Seek(0)
	return a
end



function GMAPlayerModels(fpath)
	assert(fpath)
	local f = file.Open(fpath, 'rb', 'MOD')
	dbgn(2, "GMAPlayerModels pre", fpath, f and "" or (IsUGCFilePath(fpath) and "UGC, SKIP" or "INVALIDFILE"))

	local gma, files, err
	if f then
		gma, err = gmaparse.Parser(f)
		if not gma then return nil, err end
	else
		files, err = GetGMAFiles(fpath)
		if not files then
			return nil, err
		end
	end

	if gma then
		local ok, err = gma:ParseHeader()
		if not ok then return nil, err end
	end

	local modellist, vvds, mdlfiles, phys
	if gma then
		modellist, vvds, mdlfiles, phys = GMAParseModels(gma)
	else
		modellist, vvds, mdlfiles, phys = FileListParseModels(files)
	end

	if not modellist then return nil, vvds end


	local playermodels = {}
	local hands = {}
	local potential = {}
	local discards = {}
	local extra = {
		playermodels = playermodels,
		hands = hands,
		potential = potential,
		discards = discards
	}

	--TODO: Check CRC?
	--TODO: Check other files exist for mdl (otherwise might be anim for example)

	-- go through all model entries found from the gma


	for k, entry in next, modellist do
		local path = entry.Name
		local path_extless = entry.Name:sub(1, -5)

		local cat = CategorizeBadModelPath(path)
		entry.category = cat

		if gma and not gma:SeekToFileOffset(entry) then return nil, "seekfail" end
		local path_fd = not gma and file.Open(path, 'rb', 'GAME')
		if not path_fd and not gma then
			dbge("GMAParseModels", "file should exist but doesn't", path_fd, path, fpath)
			continue
		end

		local can = mdlfiles[path_extless]
		local discard
		local isplr, err, err2 = MDLIsPlayermodel(GMAORFILE(path_fd, gma and gma:GetFile(), entry.Size))
		local hasAnims = err
		local plerr
		if isplr == nil then
			dbge("MDLIsPlayermodel", path_extless, err, err2)
			discard = "MDLIsPlayermodel"
		elseif not isplr then
			plerr = err
			entry.error_player = plerr
		elseif not phys[path_extless] and not hasAnims then
			isplr = false
			plerr = 'physics'
			entry.error_player = plerr
		end

		if gma and not gma:SeekToFileOffset(entry) then return nil, "seekfail" end
		local ishands, err, err2 = MDLIsHands(GMAORFILE(path_fd, gma and gma:GetFile(), entry.Size))
		local handserr
		if ishands == nil then
			dbge("MDLIsHands", path_extless, err, err2)
		elseif not isplr then
			handserr = err
			entry.error_hands = handserr
		elseif phys[path_extless] then
			ishands = false
			handserr = 'physics'
			entry.error_hands = handserr
		end

		-- TODO: fix non gma
		if phys[path_extless] and gma then
			local phy_ok, err = CheckPHY(gma, phys, path_extless)
			entry.phy_ok = phy_ok
			if not phy_ok then
				discard = "phy"
			end
		end

		local vvd_ok, err = CheckVVD(gma, vvds, path_extless)
		entry.vvd_ok = vvd_ok
		entry.error_vvd = err

		if not vvd_ok then
			discard = "vvd"
			ishands = false
			isplr = false
		end
		if not ((ishands and not isplr) or (isplr and not ishands) or (not ishands and not isplr)) then
			dbg("GMAPlayerModels", "unable to categorize", fpath, path, "isHands=", ishands, "isPlayer=", isplr)
			ishands = false
			isplr = false
		end
		dbgn(2, "CategorizeModel", cat, isplr and "player" or ishands and "hands" or "unkn", path)

		discard = discard
			or plerr == 'nobones'

			or cat == 'arms'
			or cat == 'prop'
			or cat == 'animation'
			or cat == 'viewmodel'
			or cat == 'worldmodel'

		entry.discard = discard

		if isplr then
			playermodels[path] = entry
		elseif ishands then
			hands[path] = entry
		elseif not discard then
			potential[path] = entry
		else
			discards[path] = entry
		end
	end

	dbg("GMAPlayerModels", fpath, table.Count(playermodels), table.Count(potential), table.Count(hands))
	if IsUnsafe() then
		for k, v in next, potential do
			playermodels[k] = v
		end
	end


	local mdl_list = {}
	for path, entry in next, playermodels do
		mdl_list[#mdl_list + 1] = entry -- entry.Name
	end
	return mdl_list, extra
end

--outfitter.EnforceHands("models/weapons/c_arms_timeshiftsoldier.mdl")

local needmdl, omdl
local _twhen = 0
function ThinkFullupdate()
	if needmdl then
		if util.IsValidModel(needmdl) then
			dbg("Fullupdate", "Became valid", needmdl, CurTime() - _twhen)
			needmdl = nil

			FixLocalPlayerAnimations(true)
		end
	end

	local mdl = LocalPlayer():GetModel()
	if mdl ~= omdl then
		omdl = mdl
		if not util.IsValidModel(mdl) then
			dbg("Requesting fullupdate for", mdl)
			_twhen = CurTime()
			needmdl = mdl
		else
			dbg("Fullupdate", "not needed", mdl)
		end
	end
end

local function OnEntityCreated(ent)
	local me = LocalPlayer()
	if ent ~= me then return end
	dbgn(2, 'LocalPlayer (re)created')
end

hook.Add("OnEntityCreated", Tag, OnEntityCreated)

function LazyFullupdate(mdl)
	needmdl = mdl
end

-------------------
local elapsed = 0
function GetElapsedInteractive()
	return elapsed
end

local function ElapsedThink()
	local ft = FrameTime()
	ft = ft > 0.3 and 0.3 or ft
	elapsed = elapsed + ft
end

local function Think()
	ThinkEnforce()
	ThinkEnforce_DeathRagdoll()
	ThinkFullupdate()
	ElapsedThink()
end
hook.Add("Think", Tag, Think)




do
    local outfitter_player_menu = CreateClientConVar("outfitter_player_menu", "1", true, false, "Show a menu item on each player to open their outfit workshop page")
    function CanPlayerMenu()
        return outfitter_player_menu:GetBool()
    end
end



---------------
local viewing
local view = {}
local lastt
function CalcView(pl, pos, oang, fov)
	local speedup = 20
	local off = GetGUIInteractionOffset()
	off = off and -off * speedup * math.pi * 8

	local speedytime = RealTime() * speedup

	local t = (off and lastt or speedytime) + (off or 0)
	lastt = off and lastt or speedytime

	t = (t) % 360
	local slowdown = math.sin(t / 360 * math.pi * 2 + math.pi + math.pi * .1) * speedup * .80

	local ang = Angle(15, ((t - slowdown) + LocalPlayer():GetAngles().y) % 360, 0)
	view.origin = pl:GetPos() + Vector(0, 0, pl:OBBMaxs().z * .5) - ang:Forward() * 65 - ang:Right() * 20
	view.fov = fov
	view.angles = ang
	return view
end

function ShouldDrawLocalPlayer()
	return viewing
end

function InThirdperson()
	return viewing
end

local off
function ToggleThirdperson(want)
	if want == false or (viewing and want == nil) then
		hook.Remove("CalcView", Tag)
		hook.Remove("ShouldDrawLocalPlayer", Tag)
		viewing = false
	elseif not viewing and want ~= false then
		viewing = true
		off = nil
		hook.Add("CalcView", Tag, CalcView)
		hook.Add("ShouldDrawLocalPlayer", Tag, ShouldDrawLocalPlayer)
	end
end

function GetGUIInteractionOffset()
	return off
end

local mlastx
local function GUIMousePressed()
	mlastx = input.GetCursorPos()
end
hook.Add("GUIMousePressed", Tag, GUIMousePressed)

local function GUIMousePressedThink()
	if not mlastx then return end
	local x = input.GetCursorPos()
	off = (off or 0) + (x - mlastx) / ScrW()
	mlastx = x
end
hook.Add("Think", Tag .. 'mintoff', GUIMousePressedThink)

local function GUIMouseReleased()
	if false --[[todo]] then
		off = nil
	end
	mlastx = nil
end

hook.Add("GUIMouseReleased", Tag, GUIMouseReleased)




concommand.Add("outfitter_camera_toggle",
	function(a, b, c) if c[1] then ToggleThirdperson(tonumber(c[1])) else ToggleThirdperson() end end,
	nil, "Toggle thirdperson camera")

concommand.Add("outfitter_dump", function()
	local COL_INFO = Color(180, 180, 180)
	local COL_SECTION = Color(130, 200, 255)
	local COL_VALUE = Color(200, 255, 200)
	local COL_NONE = Color(140, 140, 140)
	local COL_KEY = Color(200, 200, 200)

	if PrintPlayerStatus then
		PrintPlayerStatus(true)
	end

	MsgC(COL_SECTION, "\n=== Crash blacklist ===\n")
	local crashlist = GetCrashList and GetCrashList()
	if crashlist and next(crashlist) then
		for key, vals in pairs(crashlist) do
			for val in pairs(istable(vals) and vals or {}) do
				MsgC(COL_INFO, tostring(key), " ", tostring(val), "\n")
			end
		end
	else
		MsgC(COL_NONE, "none\n")
	end

	MsgC(COL_SECTION, "\n=== Autoload ===\n")
	local autoload = util.GetPData("0", Tag .. '_autowear')
	if autoload and autoload ~= "" and autoload ~= "nil" then
		MsgC(COL_VALUE, autoload .. "\n")
	else
		MsgC(COL_NONE, "none\n")
	end

	MsgC(COL_SECTION, "\n=== Blocklist ===\n")
	local blocklist = api.get_blocklist()
	if blocklist and next(blocklist) then
		for mdl in pairs(blocklist) do
			MsgC(COL_INFO, mdl .. "\n")
		end
	else
		MsgC(COL_NONE, "none\n")
	end

	MsgC(COL_SECTION, "\n=== History (played models) ===\n")
	local hist = UIGetHistory()
	if hist and next(hist) then
		for i, v in ipairs(hist) do
			MsgC(COL_INFO, string.format("[%d] %s\n", i, tostring(v[3])))
			MsgC(COL_KEY, "  wsid = ")
			MsgC(COL_INFO, tostring(v[1]) .. "\n")
			MsgC(COL_KEY, "  mdl  = ")
			MsgC(COL_INFO, tostring(v[2]) .. "\n")
		end
	else
		MsgC(COL_NONE, "none\n")
	end
end, nil, "Dump players, autoload config, blocklist, and played models history")

------------




local MAX_NUM_LODS = 8
function ParseVVD(f)
	local dat = {}
	dat.id    = f:Read(4)
	if dat.id ~= 'IDSV' then return nil, 'not vvd' end
	dat.version = f:ReadLong()
	if (dat.version or 9999) > 10 then return nil, 'invalid vvd' end
	dat.checksum = f:ReadLong()
	dat.numLODs  = f:ReadLong()
	if (dat.numLODs or 9999) > MAX_NUM_LODS then return nil, 'invalid vvd' end

	local t = {}
	for i = 1, MAX_NUM_LODS do
		t[i] = f:ReadLong()
	end

	dat.numLODVertexes   = t
	dat.numFixups        = f:ReadLong()
	dat.fixupTableStart  = f:ReadLong()
	dat.vertexDataStart  = f:ReadLong()
	dat.tangentDataStart = f:ReadLong()
	return dat
end

function ValidateVVDVerts(f)
	local do_close
	if isstring(f) then
		f = file.Open(f, 'rb', 'GAME')
		if not f then return nil, 'file missing' end
		do_close = true
	end
	local function RETURN(...)
		if do_close then f:Close() end
		return ...
	end

	local dat, err = ParseVVD(f)

	if not dat then return RETURN(nil, err) end

	local num = dat.numLODVertexes[1]

	if jit.arch ~= "x64" then
		if num > 64534 --[[magic]] then return RETURN(false, 'maxverts', num) end
		return RETURN(true, num)
	else
		-- dmx models can easily exceed 64K but we're not sure of the impact of increasing limits on 32-bit
		-- so for now expanded limits are 64-bit only
		if num > 131072 then return RETURN(false, 'maxverts', num) end
		return RETURN(true, num)
	end
end

local r_drawdecals = GetConVar "r_drawdecals"
function DrawingDecals()
	return r_drawdecals:GetBool()
end

do
	--TODO: skin, bodygroup, etc??
	local HACKT = Tag .. "_handshack"
	local function hackt()
		local h = LocalPlayer():GetHands()
		if not h or not h:IsValid() then return end
		local m = h:GetModel()
		if not m then return end
		h:SetModel(m)
	end

	local oldmodel
	local enforce, skin, bodygroup
	local function PreDrawPlayerHands(ent)
		local old = ent:GetModel()
		if old ~= enforce then
			dbgn(3, 'EnforceHands', oldmodel, old, enforce)
			if enforce == nil then
				dbgn(3, "EnforceHands", "oldmodel", oldmodel)
				local _ = oldmodel and ent:SetModel(oldmodel)
				oldmodel = nil
				hook.Remove("PreDrawPlayerHands", Tag)
				timer.Destroy(HACKT)
			else
				dbgn(3, "EnforceHands", "enforce", enforce)
				local _ = enforce and ent:SetModel(enforce)
			end
			oldmodel = old
		end
	end

	function EnforceHands(mdl, _skin, _bodygroup)
		enforce = mdl

		local t = { mdl = mdl, skin = skin, bodygroup = bodygroup }
		LocalPlayer().outfitter_hands = t

		if enforce then
			if not timer.Exists(HACKT) then
				timer.Create(HACKT, 5, 0, hackt)
			end
			hook.Add("PreDrawPlayerHands", Tag, PreDrawPlayerHands)
		else
			timer.Destroy(HACKT)
		end
		_skin, _bodygroup = skin, bodygroup
	end
end



function MDLToUI(s)
	if not s then return s end
	if #s == 0 then return s end
	s = s:gsub("^models/player/", "")
	s = s:gsub("^models/", "")

	s = s:gsub("_([a-z])", function(a) return ' ' .. a:upper() end)
	s = s:gsub("_", " ")

	s = s:gsub("%.mdl", "")

	s = s:gsub("/([a-z])", function(a) return '/' .. a:upper() end)

	local a, b = s:match '^(.+)/(.-)$'
	if b then
		s = ('%s ( %s )'):format(b, a)
	end

	s = s:gsub("/", ", ")

	return s
end

require 'gmaparse'
local cache = {}
function AlreadyMounted(fpath, fd)
	local cached = cache[fpath]
	if cached ~= nil then return cached end

	if not fpath then return nil, 'no filepath' end
	local f = fd or file.Open(fpath, 'rb', 'MOD')
	assert(not fd or f == fd)
	if not f then
		if IsUGCFilePath(fpath) then
			return nil, 'ugc'
		end
		return nil, "file"
	end
	local gma, err = gmaparse.Parser(f)
	if not gma then return nil, err end
	local ok, err = gma:ParseHeader()
	if not ok then return nil, err end
	local paths = {}


	for i = 1, 2 ^ 14 do
		local entry, err = gma:EnumFiles(i == 1)

		if not entry then
			if err then return nil, err end
			break
		end

		local path = entry.Name
		assert(path)
		paths[#paths + 1] = path
	end
	if not fd then
		gma:Close()
	end
	if #paths >= 2 ^ 16 then
		return nil, 'Over 2^16 files???'
	end
	if #paths == 0 then
		return nil, 'No files??'
	end

	for i = 1, #paths do
		local path = paths[i]
		if not file.Exists(path, 'workshop') then
			return false, path
		end
	end
	cache[fpath] = paths or true --  we had to check all the files in the gma, let's not check them again
	return paths or true
end

hook.Add("OutfitterDownloadUGCResult", Tag .. '_alreadymounter', function(fileid, path, fd)
	if not fileid or not path or not fd then return end
	local pos = fd:Tell()
	local sz = fd:Size()
	fd:Seek(pos)
	dbg("Preload AlreadyMounted", fileid, path, fd, fd and string.NiceSize(sz), "ret=", pcall(AlreadyMounted, path, fd))
	fd:Seek(pos)
end)

function GMAFiles(fpath)
	if not fpath then return nil, 'no filepath' end
	local f = file.Open(fpath, 'rb', 'MOD')
	if not f then return nil, "file" end
	local gma, err = gmaparse.Parser(f)
	if not gma then return nil, err end
	local ok, err = gma:ParseHeader()
	if not ok then return nil, err end
	local paths = {}
	for i = 1, 2 ^ 14 do
		local entry, err = gma:EnumFiles(i == 1)

		if not entry then
			if err then return nil, err end
			break
		end

		local path = entry.Name
		assert(path)
		paths[#paths + 1] = path
	end
	gma:Close()
	return paths
end

local game_MountGMA = game.MountGMA
function MountGMA(fpath, opt)
	if opt ~= 'force' then
		local ok, res, err = pcall(AlreadyMounted, fpath)
		if not ok then
			res, err = nil, res
		end

		if res then
			dbg("MountGMA", "Not remounting", fpath)
			return true, res
		else
			if err then
				if res ~= false then
					dbg("MountGMA",
						(("AlreadyMounted(%q) returning error, mounting anyway, info: %s\n"):format(fpath, err)))
				end
			else
				-- not mounted, all ok
			end
		end
	end
	dbg("Running game.MountGMA", fpath)
	local files, err = game_MountGMA(fpath, opt)
	dbg("Finished game.MountGMA:", istable(files) and table.Count(files) or files, err)
	if cache[fpath] ~= nil then
		dbg("Stuffing AlreadyMounted cache with", fpath, files, err)
		cache[fpath] = files or err
	end
	return files, err
end


---------------

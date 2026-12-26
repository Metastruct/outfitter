local Tag = 'outfitter'
local NTag = 'OF'

module(Tag, package.seeall)

local GENERIC = "ui/buttonclick.wav"

local NOUI = OUTFITTER_NO_UI

-- ui.lua is the headless layer (selection state, history, commands, chat feedback,
-- autowear). GUIs register with UIRegisterGUI and refresh on the OutfitterUIState
-- hook; nothing here may assume a GUI is loaded.
local outfitter_gui_legacy = CreateClientConVar("outfitter_gui_legacy", "0", true, false, "Open the old Outfitter window instead of the new one")

-- kept on the module so a Lua refresh of ui.lua keeps registered GUIs
local guis = rawget(_M, 'ui_guis') or {}
_M.ui_guis = guis
-- t = { open = function(trychoose_mdl) end, close = function() return was_open end }
function UIRegisterGUI(name, t)
	guis[name] = t
end

function UIGetGUI()
	return guis[outfitter_gui_legacy:GetBool() and "legacy" or "new"] or guis.new
end

function UIOpenGUI(trychoose_mdl)
	local gui = UIGetGUI()
	if gui then return gui.open(trychoose_mdl) end
end

-- switching GUIs closes the open one and opens the newly selected one in its place
cvars.AddChangeCallback("outfitter_gui_legacy", function()
	local was_open
	for _, gui in pairs(guis) do
		if gui.close and gui.close() then was_open = true end
	end
	if was_open then
		timer.Simple(0, function() UIOpenGUI() end)
	end
end, Tag)

function UIStateChanged()
	hook.Run("OutfitterUIState")
end

-- history of outfits sent, shared by all GUIs --

local function SaveHistory(t)
	util.SetPData("0", Tag, json.encode(t))
end

local function LoadHistory()
	local s = util.GetPData("0", Tag, false)
	if not s or s == "" or s == "nil" then return {} end
	return json.decode(s) or {}
end

local history
function UIGetHistory()
	if not history then history = LoadHistory() end
	return history
end

function UIAddHistory(wsid, title, mdl)
	if not title or not mdl or not wsid then return end
	local hist = UIGetHistory()
	for k, v in next, hist do
		if tostring(v[1]) == tostring(wsid) and v[2] == mdl then
			table.remove(hist, k)
			break
		end
	end

	local t = { wsid, mdl, title }
	table.insert(hist, t)
	SaveHistory(hist)
	UIStateChanged()

	return t
end

function UIDelHistory(n)
	local hist = UIGetHistory()
	local ret
	if n < 0 then
		table.Empty(hist)
	else
		ret = table.remove(hist, n)
	end
	SaveHistory(hist)
	UIStateChanged()

	return ret
end

function UIClearHistory()
	UIDelHistory(-1)
end

function SOUND(s, force)
	if NOUI or (not force and not CanPlaySounds()) then return end
	surface.PlaySound(s)
end

local mounting
local _mounting
hook.Add('DrawOverlay', Tag, function()
	if not _mounting and not mounting then return end

	if _mounting == true or mounting then
		_mounting = RealTime() + .5
		return
	end
	if _mounting < RealTime() then _mounting = false end

	local sw, sh = ScrW(), ScrH()
	surface.SetTextColor(255, 255, 255, 255)
	surface.SetFont "closecaption_normal"
	surface.SetDrawColor(90, 90, 90, 200)
	local txt = "#dupes.loading"
	local tw, th = surface.GetTextSize(txt)
	local bw, bh = tw + 24 * 2,
		th + 8 * 2
	local bx, by = sw * .5 - bw * .5,
		sh * .2 - bh * .9
	local tx, ty = bx + bw * .5 - tw * .5,
		by + bh * .5 - th * .5

	surface.DrawRect(bx, by, bw, bh)
	surface.SetDrawColor(255, 120, 120, 200)
	surface.DrawOutlinedRect(bx, by, bw, bh)
	surface.SetDrawColor(255, 0, 0, 200)
	surface.DrawOutlinedRect(bx - 1, by - 1, bw + 2, bh + 2)
	surface.DrawOutlinedRect(bx - 3, by - 3, bw + 6, bh + 6)
	surface.SetTextPos(tx, ty)
	surface.DrawText(txt)
end)


function UIMounting(yes)
	dbg("UIMounting", yes)

	if yes then
		_mounting = true
		if mounting then return end
		notification.AddProgress(Tag,
			L"outfitter_lagwarn")
		SOUND(GENERIC)
	else
		if not mounting then return end
		timer.Simple(1, function()
			if mounting then return end

			notification.Kill(Tag)
		end)
		notification.AddProgress(Tag, L"outfitter_mounted")
		SOUND "garrysmod/content_downloaded.wav"
	end
	mounting = yes
end

function UIFullupdate()
	notification.AddLegacy(L"outfitter_refplystate", NOTIFY_ERROR, 4)
	SOUND 'items/cart_explode_trigger.wav'
end

function UIOnEnforce(pl)
	--TODO: exists check. alt: ambient/alarms/warningbell1.wav
	if CanPlaySounds() then
		pl:EmitSound 'items/powerup_pickup_agility.wav'
	end
end

local fstatus = {}
function SetUIFetching(wsid, is, FR, force)
	local ID = Tag .. wsid
	local canDlNotify = force or CanDownloadNotification()

	if is then
		local title = fstatus[wsid]
		if title then return end
		title = true
		fstatus[wsid] = title
		if canDlNotify then
			notification.AddProgress(ID, L("outfitter_downloadingnotif", wsid))
		end
		SOUND('ui/hint.wav')

		co(function()
			local fileinfo = co_steamworks_FileInfo(wsid)

			if not fileinfo then return end
			local name = fileinfo.title
			if not name then return end

			co.waittick()
			co.waittick()
			local title2 = fstatus[wsid]

			if not title2 or title2 ~= title then return end
			fstatus[wsid] = name
			if canDlNotify then
				notification.AddProgress(ID, L("outfitter_downloadbrack", name))
			end
			--TODO: Timeout?
		end)
	else
		local title = fstatus[wsid]
		fstatus[wsid] = false
		if not title then return end
		local _title = title
		title = title ~= true and title or wsid
		if canDlNotify then
			notification.AddProgress(ID, title .. " (" .. (FR and tostring(FR) or L"outfitter_finished") .. ")")
		end
		co(function()
			co.sleep(FR and 4 or 1.5)

			local status = fstatus[wsid]

			if status then return end

			notification.Kill(ID)
		end)
	end
end

local function Command(com, v1)
	com = com:lower()

	if NOUI then return end

	if com == "outfit" or com == "otufit" or com == "oufit" or com == "fouti" then
		local n = v1 and tonumber(v1:Trim())
		v1 = v1 and v1:lower():Trim()

		if not n and v1 then
			n = UrlToWorkshopID(tostring(v1))
			if n then
				n = tonumber(n)
			end
		end

		dbg("outfitcmd", v1, n)
		if n then
			UIChangeModelToID(n)
		elseif v1 == "apply" or v1 == 'aply' or v1 == 'a' or v1 == "send" or v1 == 'snd' or v1 == 's' then
			UIBroadcastMyOutfit()
		elseif v1 == "cancel" or v1 == 'c' or v1 == 'canecl' or v1 == 'd' or v1 == 'del' or v1 == 'delete' or v1 == 'remove' then
			UICancelAll()
		elseif v1 == "autowear" or v1 == "save" then
			SetAutowear()
		elseif v1 == "fixanims" then
			FixLocalPlayerAnimations(true)
		elseif v1 == "fullupdate" then
			Fullupdate()
		else
			UIOpenGUI()
			--UIError"Invalid command"
		end
		return true
	elseif com == Tag or com == 'outfiter' or com == 'oufiter' or com == 'oufitr' or com == 'utfitter' or com == 'utfiter' then
		local n = v1 and tonumber(v1)
		if not n and v1 then
			n = UrlToWorkshopID(tostring(v1))
			if n then
				n = tonumber(n)
			end
		end
		if n then
			UIChoseWorkshop(n, false, true)
		elseif v1 == "fixanims" then
			FixLocalPlayerAnimations(true)
		elseif v1 == "fullupdate" then
			Fullupdate()
		elseif v1 and v1:len() > 0 and GUIWantChangeModel then
			GUIWantChangeModel(v1)
		else
			UIOpenGUI()
		end
		return true
	end
end


concommand.Add(Tag .. '_cmd', function(_, _, args, line)
	if not line then
		chat.AddText(L"outfitter_warnoutdatedaddon")
		line = args[1]
	end
	if line:find "https?:$" then
		MsgC(Color(255, 155, 111, 255), 'Invalid usage! ', Color(255, 240, 240, 255),
			L"outfitter_quoteurl", "\n")
		return
	end
	if args and args[1] then
		local n = UrlToWorkshopID(line)
		if n then
			args = { n }
		end
	end
	Command('outfit', unpack(args))
end, nil, "Outfitter command: accepts workshop IDs, URLs, or subcommands (apply, cancel, autowear, etc.)")

concommand.Add(Tag .. '_cancel', function()
	UICancelAll()
end, nil, "Cancel current outfit and reset to default")

concommand.Add(Tag .. '_reset', function()
	UICancelAll()
end, nil, "Reset outfit to default player model")

concommand.Add(Tag .. '_clear', function()
	UICancelAll()
end, nil, "Remove your outfit, the same as outfitter_reset")

concommand.Add(Tag, function(_, _, args, line)
	if not line then
		chat.AddText(L"outfitter_warnoutdatedaddon")
		line = args[1]
	end
	if line:find "https?:$" then
		MsgC(Color(255, 155, 111, 255), 'Invalid usage! ', Color(255, 240, 240, 255),
			L"outfitter_quoteurl", "\n")
		return
	end
	if args and args[1] then
		local n = UrlToWorkshopID(line)
		if n then
			args = { n }
		end
	end

	Command(Tag, unpack(args))
end, nil, "Open outfitter GUI or apply an outfit by ID/URL")

hook.Add("ChatCommand", Tag, function(com, v1)
	return Command(com, v1)
end)

concommand.Add("outfitter_bodygroups_list", function(_, _, _, mdl)
	if not mdl or mdl:Trim() == "" then
		mdl = LocalPlayer():GetModel()
	end

	MsgN("Listing bodygroups of ", mdl)
	local ok, mdl = pcall(mdlinspect.Open, mdl)
	if not ok then
		print(mdl)
		return
	end

	local t = mdl:BodyParts()
	MsgN "================"
	local found
	for i, dat in next, t do
		found = true
		if dat.nummodels and dat.nummodels > 1 then
			Msg(' ' .. tostring(dat.nummodels) .. ' groups  |  ')
			print(dat.name)
		else
			Msg(' No groups |  ')
			print(dat.name)
		end
	end
	if not found then print "No bodygroups??" end
	MsgN "================"
end, nil, "List bodygroups of current or specified model")

concommand.Add("outfitter_skin_set", function(pl, cmd, args, line)
	local n = tonumber(args[1] or 0) or 0
	RequestSkin(n)
	LocalPlayer().outfitter_skin = n
end, nil, "Set skin number for current outfit")


concommand.Add("outfitter_bodygroups_set", function(_, cmd, args, line)
	if not line then
		chat.AddText(L"outfitter_warnoutdatedaddon")
		line = args[1]
	end
	if line:Trim() == "" then
		print("Usage: outfitter_bodygroups_set HeadAttachment=0,Backpack=2,Shorts=1")
		return
	end

	local t = {}
	for entry in line:gmatch '[^%,]+' do
		local k, v = entry:match '([^%="]+)%=(%d%d?)' --TODO: parse a-z
		if k then
			t[k] = tonumber(v)
		end
	end

	local pl = LocalPlayer()
	local mdl = mdlinspect.Open(pl:GetModel())
	local bodyparts = mdl:BodyParts()
	local bp = mdlinspect.BodyPartBuilder(bodyparts, 0)

	dbgn(2, "outfitter_bodygroups_set", table.ToString(t))

	pl.outfitter_bodygroups = {}

	for k, v in next, t do
		local ok, a, b, c = bp:Set(k, v)

		if ok then
			pl.outfitter_bodygroups[k] = v
		else
			Msg("[Set Bodygroup] Failed setting ", k, ": ")
			print(b)
		end
	end

	pl:SetBodyGroupData(bp:GetValue())
end, nil, "Set bodygroups (e.g. HeadAttachment=0,Backpack=2)")


CWHITE = Color(255, 255, 255, 255)
CBLACK = Color(0, 0, 0, 0)
-- Human readable reason strings shared by the outfit choose/autowear paths
local function DownloadErr(err)
	if err == nil and GetLastMountErr then err = GetLastMountErr() end
	if err == nil then return L"outfitter_err_unknown" end
	return tostring(ExplainErrorCode and ExplainErrorCode(err) or err)
end

-- "Download failed for workshop X" / "Download failed for <url>"
local function DownloadFailMsg(source, err)
	return L(IsHTTPURL(source) and "outfitter_dlfailurl" or "outfitter_dlfailws", source, err)
end

local function ModelsErr(err)
	return err == "nomdls" and L"outfitter_nomodelsfound" or tostring(err)
end

local function BlockErr(err)
	return err == "oversize vtf" and L"outfitter_bigtextures" or tostring(err)
end

local ns = 0
function UIError(...)
	dbgn(2, ...)
	local t = { Color(200, 50, 10), '[Outfitter ERROR] ', CWHITE, ... }
	local now = RealTime()
	if ns < now then
		ns = now + 1
		SOUND("common/warning.wav")
	end
	local t2 = {}
	for i = 1, select('#', ...) do
		local v = select(i, ...)
		v = tostring(v) or "no value"
		t2[i] = v
	end
	local str = table.concat(t2, ' ')

	notification.AddLegacy(str, NOTIFY_ERROR, 4)
	chat.AddText(CWHITE, unpack(t))
end

local ns = 0
function UIMsg(...)
	local t = { Color(50, 200, 10), '[Outfitter] ', CWHITE, ... }
	local now = RealTime()
	if ns < now then
		ns = now + 1
		SOUND("weapons/grenade/tick1.wav")
	end
	chat.AddText(unpack(t))
end

local mdllist
local handslist
local chosen_download_info
local tried_mounting
local mount_path
local chosen_mdl
local mdllist_extra
local chosen_dependency_manifest
function UIGetMDLList()
	return mdllist
end

function UIGetMDLListExtra()
	return mdllist_extra
end

function UITriedMounting()
	return tried_mounting
end

function UIGetChosenMDL()
	return chosen_mdl
end

function UIGetWSID()
	return tonumber(chosen_download_info)
end

function UIGetDownloadInfo()
	return not tonumber(chosen_download_info) and chosen_download_info
end

function UIGetDownloadInfoX()
	return chosen_download_info
end

function UIGetDependencyManifest()
	return chosen_dependency_manifest
end

local function FindModelIndex(mdls, mdl)
	for k, v in ipairs(mdls) do
		if v.Name == mdl then return k end
	end
end

-- Point the selection state at an outfit that is already worn (autowear, api.apply,
-- state lost to a Lua refresh) so frontends can show it. Applies and mounts nothing.
function UIAdoptOutfit(wsid, mdl, path, mdls, extramodelinfos, dependency_manifest)
	local list = {}
	for k, v in ipairs(istable(mdls) and mdls or {}) do list[k] = v end
	local n = FindModelIndex(list, mdl)
	if not n then
		n = #list + 1
		list[n] = { Name = mdl }
	end

	chosen_download_info = wsid
	mdllist = list
	mdllist_extra = istable(extramodelinfos) and extramodelinfos or nil
	handslist = mdllist_extra and mdllist_extra.hands
	mount_path = path
	tried_mounting = nil
	chosen_mdl = n
	chosen_dependency_manifest = NormalizeDependencyManifest(dependency_manifest)

	UIStateChanged()
end

-- rejected models (in the addon but not usable as player models) --

-- extra.discards failed a check; extra.potential passed checks but is not a player model.
-- Returns at most max entries sorted by path, and the total count.
function UIGetRejectedModels(max)
	local extra = mdllist_extra
	if not extra then return {}, 0 end

	local listed = {}
	for _, v in ipairs(mdllist or {}) do listed[v.Name] = true end

	local t = {}
	for _, src in ipairs({ extra.discards, extra.potential }) do
		for _, entry in pairs(src or {}) do
			if entry.Name and not listed[entry.Name] then t[#t + 1] = entry end
		end
	end
	table.sort(t, function(a, b) return a.Name < b.Name end)

	local total = #t
	for i = total, (max or 30) + 1, -1 do t[i] = nil end
	return t, total
end

local category_reasons = {
	arms = "outfitter_reject_arms",
	viewmodel = "outfitter_reject_viewmodel",
	worldmodel = "outfitter_reject_worldmodel",
	animation = "outfitter_reject_animation",
	prop = "outfitter_reject_prop",
}

local player_reasons = {
	nobones = "outfitter_err_nobones",
	noattachments = "outfitter_err_noattachments",
	attachments = "outfitter_reject_attachments",
	physics = "outfitter_reject_physics",
	["bad model version"] = "outfitter_reject_version",
	valid = "outfitter_reject_valid",
	arms = "outfitter_reject_arms",
	badinclude = "outfitter_reject_badinclude",
	hdr = "outfitter_reject_header",
}

-- Human readable reasons why a rejected model entry is not offered as a player model
function UIGetRejectReasons(entry)
	local t = {}
	local function add(s)
		if s and not table.HasValue(t, s) then t[#t + 1] = s end
	end

	if entry.category and category_reasons[entry.category] then
		add(L(category_reasons[entry.category]))
	end

	local perr = entry.error_player
	if perr then
		add(player_reasons[perr] and L(player_reasons[perr]) or L("outfitter_reject_other", perr))
	end

	local verr = entry.error_vvd
	if verr then
		local translated = TranslateError(verr)
		add(translated ~= verr and translated or L("outfitter_reject_other", verr))
	end

	if entry.discard == "phy" then
		add(L"outfitter_reject_phy")
	elseif entry.discard == "MDLIsPlayermodel" then
		add(L"outfitter_reject_unreadable")
	end

	if #t == 0 then add(L"outfitter_reject_notplayer") end
	return t
end

-- model details for the model list context menus --

-- Opens a listed model for inspection: from the game filesystem when mounted, otherwise
-- straight out of the chosen addon's gma. Returns mdl, size, set of files in the gma.
local function OpenListedMDL(path, gma_path)
	if file.Exists(path, 'GAME') then
		local ok, mdl = pcall(mdlinspect.Open, path)
		if ok and mdl then return mdl, file.Size(path, 'GAME') end
	end

	gma_path = gma_path or mount_path
	if not gma_path then return nil, "not downloaded" end
	local f = file.Open(gma_path, 'rb', 'MOD') or file.Open(gma_path, 'rb', 'GAME')
	if not f then return nil, "addon file not readable" end

	local gma, err = gmaparse.Parser(f)
	local ok = gma and gma:ParseHeader()
	if not ok then
		f:Close()
		return nil, tostring(err or (gma and gma:GetError()) or "gma")
	end

	local files, offset, size = {}, nil, nil
	while true do
		local entry = gma:EnumFiles()
		if not entry then break end
		files[entry.Name:lower()] = true
		if entry.Name == path then offset, size = entry.Offset, entry.Size end
	end

	if not offset or not gma:SeekToFileOffset(offset) then
		f:Close()
		return nil, "model not in addon"
	end

	local mdl, err = mdlinspect.Open(f)
	if not mdl then
		f:Close()
		return nil, tostring(err)
	end
	return mdl, size, files
end

-- gma_path defaults to the chosen addon
function UIGetModelInfo(path, gma_path)
	if not isstring(path) then return nil, "no model" end
	local mdl, size, gmafiles = OpenListedMDL(path, gma_path)
	if not mdl then return nil, size end

	local info = { path = path, size = size }
	local ok, err = pcall(function()
		assert(mdl:ParseHeader(), "header")
		info.name = mdl.name
		info.version = mdl.version
		info.bones = mdl.bone_count
		info.skins = mdl.skinrfamily_count
		info.bodygroups = mdl.bodypart_count
		info.attachments = mdl.attachment_count
		info.sequences = mdl.localseq_count
		info.flexes = mdl.flexdesc_count
		info.includes = mdl.includemodel_count

		info.texturedirs = {}
		for i, dir in ipairs(mdl:TextureDirs()) do
			info.texturedirs[i] = dir:gsub("\\", "/")
		end
		info.textures = {}
		info.missing = {}
		for _, t in ipairs(mdl:Textures()) do
			local name = t[1]
			local found
			for _, dir in ipairs(info.texturedirs) do
				local vmt = ("materials/" .. dir .. name .. ".vmt"):gsub("\\", "/"):gsub("//+", "/"):lower()
				if (gmafiles and gmafiles[vmt]) or file.Exists(vmt, 'GAME') then
					found = true
					break
				end
			end
			info.textures[#info.textures + 1] = name
			if not found then info.missing[name] = true end
		end
	end)
	mdl:Close()

	if not ok then return nil, tostring(err) end
	return info
end

local adopting
function coUIAdoptCurrentOutfit()
	local pl = LocalPlayer()
	if not pl:IsValid() then return end

	local mdl, wsid = pl:OutfitInfo()
	if not mdl or mdl == "" or not tonumber(wsid) then return end

	-- same addon already selected: only the model may differ
	if mdllist and tostring(chosen_download_info) == tostring(wsid) then
		local n = FindModelIndex(mdllist, mdl)
		if n then
			if chosen_mdl ~= n then
				chosen_mdl = n
				UIStateChanged()
			end
			return true
		end
	end

	local key = mdl .. "|" .. tostring(wsid)
	if adopting == key then return end
	adopting = key

	local prev = chosen_download_info
	local path = coFetchWS(wsid) -- worn, so normally already fetched
	local mdls, extramodelinfos
	if isstring(path) then
		mdls, extramodelinfos = GMAPlayerModels(path)
	end
	adopting = nil

	if not isstring(path) then return end

	-- bail if the outfit or the selection changed while we were parsing
	local mdl2, wsid2 = pl:OutfitInfo()
	if mdl2 ~= mdl or tostring(wsid2) ~= tostring(wsid) then return end
	if chosen_download_info ~= prev then return end

	UIAdoptOutfit(wsid, mdl, path, mdls, extramodelinfos, pl:OutfitDependencyManifest())
	return true
end

function UISetDependencyManifest(dependency_manifest)
	chosen_dependency_manifest = NormalizeDependencyManifest(dependency_manifest)
end

function UIApplyDependencyManifest(dependency_manifest)
	UISetDependencyManifest(dependency_manifest)

	local pl = LocalPlayer()
	local mdl, download_info, skin, bodygroups = pl:OutfitInfo()
	if mdl and download_info == chosen_download_info then
		OnChangeOutfit(pl, mdl, download_info, skin, bodygroups, chosen_dependency_manifest)
	end
end

function coUIReviewDependencies(wsid, dependency_manifest)
	local graph, err = coResolveWSDependencies(wsid)
	if not graph then return nil, err end
	if graph.count == 0 then return MakeDependencyManifest() end
	if not GUIReviewDependencies then return nil, "no dependency review gui" end

	local cb = co.newcb()
	GUIReviewDependencies(graph, dependency_manifest, cb)
	return co.waitcb(cb)
end

function UICancelAll()
	UIMsg(L"outfitter_unsetting")

	mdllist = nil
	mdllist_extra = nil
	chosen_download_info = nil
	mount_path = nil
	tried_mounting = nil
	chosen_mdl = nil
	chosen_dependency_manifest = nil

	UIClearBodyGroupData()
	UIClearSkin()
	RemoveOutfit()
	EnforceHands()
	UIStateChanged()
end

function UIClearBodyGroupData()
	LocalPlayer():SetBodyGroupData(0)
end

function UIClearSkin()
	LocalPlayer().outfitter_skin = 0
	RequestSkin(0)
end

function UIBroadcastMyOutfit()
	local mdl, wsid = BroadcastMyOutfit()
	if mdl then
		SOUND "ui/item_robot_arm_pickup.wav"
	else
		SOUND "ui/item_robot_arm_drop.wav"
	end
	if mdl and tonumber(wsid) then
		co(function()
			local info = co_steamworks_FileInfo(wsid)
			if istable(info) and info.title then
				UIAddHistory(wsid, info.title, mdl)
			end
		end)
	end
	return mdl, wsid
end

local relay_opengui
function UIChangeModelToID(n, opengui)
	if co.make(n, opengui) then return end

	dbg("UIChangeModelToID", n)

	UIClearBodyGroupData()
	UIClearSkin()

	chosen_mdl = nil

	if not chosen_download_info then
		if opengui then UIOpenGUI() end
		return UIError(L"outfitter_typeonly")
	end
	if not mdllist or #mdllist == 0 then
		if opengui then UIOpenGUI() end
		return UIError(L"outfitter_whatmodel")
	end
	local mdl = mdllist[n]
	if not mdl then
		if opengui then UIOpenGUI() end
		return UIError(L"outfitter_invalidindex")
	end

	assert(mount_path, "mount_path missing for " .. tostring(chosen_download_info))
	local ok, err = coMountWS(mount_path)

	if not ok then
		if opengui then UIOpenGUI() end
		return UIError(L("outfitter_mountwserror", err))
	end

	assert(mdl.Name)

	chosen_mdl = n
	relay_opengui = opengui

	-- returns instantly, but should be instant anyway
	OnChangeOutfit(LocalPlayer(), mdl.Name, chosen_download_info, nil, nil, chosen_dependency_manifest)
	dbg("EnforceHands?", ShouldHands(), n, mdllist[2] == nil, handslist, handslist and handslist[1])
	if n == 1 and nil == mdllist[2] and handslist and next(handslist) ~= nil and ShouldHands() then
		local _, entry = next(handslist)
		EnforceHands(entry.Name)
	else
		EnforceHands()
	end
end

local silent_apply_mdl
function UISetSilentApplyModel(mdl)
	silent_apply_mdl = mdl
end

hook.Add("OutfitApply", Tag, function(pl, mdl)
	if pl == LocalPlayer() and mdl then
		local opengui = relay_opengui
		relay_opengui = false

		if NOUI then return end

		if mdl ~= "" then
			co(coUIAdoptCurrentOutfit)
		end

		notification.AddLegacy(L"outfitter_changed", NOTIFY_UNDO, 2)
		SOUND(GENERIC)
		-- no "type !outfit send" nag when everyone already sees it (e.g. set by the server)
		local networked = api and api.get_player_networked_data(pl)
		if silent_apply_mdl ~= mdl and not (networked and networked.mdl == mdl) then
			UIMsg(L"outfitter_sendoutfit")
		end
		silent_apply_mdl = nil
		if opengui then
			UIOpenGUI()
		end
	end
end)

function UIChoseWorkshop(wsid, opengui, review_dependencies)
	assert(tonumber(wsid))

	if co.make(wsid, opengui, review_dependencies) then return end

	local previous_dependency_manifest
	if tostring(chosen_download_info) == tostring(wsid) then
		previous_dependency_manifest = chosen_dependency_manifest
	end
	if not previous_dependency_manifest then
		local pl = LocalPlayer()
		if pl:IsValid() then
			local _, current_wsid = pl:OutfitInfo()
			local current_dependency_manifest = pl:OutfitDependencyManifest()
			if tostring(current_wsid) == tostring(wsid) then
				previous_dependency_manifest = current_dependency_manifest
			end
		end
	end

	mdllist = nil
	chosen_download_info = nil
	mount_path = nil
	tried_mounting = nil
	chosen_mdl = nil
	chosen_dependency_manifest = nil

	SetUIFetching(wsid, true)
	co.sleep(.5)
	local path, err, err2 = coFetchWS(wsid) -- also decompresses
	co.sleep(.2)
	SetUIFetching(wsid, false, not path and (err and tostring(err) or "FAILED?"))

	if not path then
		dbg("UIChoseWorkshop", wsid, "FetchWS failed:", err, err2)
		if opengui then UIOpenGUI() end
		return UIError(DownloadFailMsg(wsid, DownloadErr(err)))
	end
	co.sleep(.2)

	local mdls, extramodelinfos, err = GMAPlayerModels(path)
	--PrintTable(mdls)

	if not mdls and extramodelinfos == 'notgma' then
		local header = file.Read(path, 'GAME')
		dbgn(2, " TestLZMA(", path, ") ==", ("%q"):format(header and header:sub(1, 14) or "nil"), TestLZMA(path))
	end
	if not mdls and extramodelinfos == 'notgma' and TestLZMA(path) then
		local newpath, extramodelinfos = coDecompress(path)
		if not newpath then
			if opengui then UIOpenGUI() end
			return UIError(DownloadFailMsg(wsid, DownloadErr(extramodelinfos)))
		end
		path = newpath

		-- retry --
		mdls, extramodelinfos, err = GMAPlayerModels(path)
		-----------
	end


	if not mdls then
		dbge("UIChoseWorkshop", wsid, "GMAPlayerModels failed for:", extramodelinfos, err)
		notification.AddLegacy(
		'[Outfitter] ' .. ModelsErr(extramodelinfos),
			NOTIFY_ERROR, 2)
		if opengui then UIOpenGUI() end
		return UIError(L("outfitter_parsingaddon", wsid, ModelsErr(extramodelinfos)))
	end

	local ok, err = GMABlacklist(path)
	if not ok then
		if opengui then UIOpenGUI() end
		return UIError(L("outfitter_outfitblocked", BlockErr(err)))
	end

	if not mdls[1] then
		dbg("UIChoseWorkshop", "GMAPlayerModels", wsid, "no valid models!?")

		if opengui then UIOpenGUI() end

		UIError(L("outfitter_validplywarn", wsid))
		if extramodelinfos and istable(extramodelinfos) and extramodelinfos.discards and next(extramodelinfos.discards) then
			for mdl, dat in next, extramodelinfos.discards or {} do
				mdl = MDLToUI(mdl)
				if dat.error_vvd then
					UIError(mdl, ":", tostring(TranslateError(dat.error_vvd)))
				elseif dat.error_player then
					UIError(mdl, ":", tostring(TranslateError(dat.error_player)))
				end
			end
		end
	end

	if review_dependencies and ShouldMountChildren() then
		local dependency_manifest, err = coUIReviewDependencies(wsid, previous_dependency_manifest)
		if dependency_manifest == false then
			UIOpenGUI()
			return
		elseif dependency_manifest then
			chosen_dependency_manifest = dependency_manifest
		elseif err then
			UIError(L("outfitter_depreviewfailed", err))
		end
	end

	co.sleep(.2)

	if mdls[2] then
		UIMsg(L"outfitter_models")
		for k, mdl in next, mdls do
			UIMsg(" " .. k .. ". " .. tostring(mdl and MDLToUI(mdl.Name)))
		end
	elseif mdls[1] then
		UIMsg(L("outfitter_gotmodel", MDLToUI(mdls[1].Name)))
	end

	chosen_download_info = wsid
	mdllist = mdls
	mdllist_extra = extramodelinfos
	handslist = extramodelinfos.hands
	mount_path = path

	if mdls[2] then
		UIMsg(L"outfitter_choosemodelmnumber")
		if opengui then UIOpenGUI() end
	else
		UIChangeModelToID(1, opengui)
	end
end

function UIChoseHTTPGMA(download_info, opengui)
	if co.make(download_info, opengui) then return end
	assert(not tonumber(download_info))

	mdllist = nil
	chosen_download_info = nil
	mount_path = nil
	tried_mounting = nil
	chosen_mdl = nil
	chosen_dependency_manifest = nil

	local id = URLFilename(download_info) or "httpgma:" .. util.CRC(download_info)

	SetUIFetching(id, true)
	co.sleep(.1)
	local data, err, err2 = coFetchGMA(download_info)
	co.sleep(.1)
	SetUIFetching(id, false, not data and (err and tostring(err) or "FAILED?"))
	if not data then
		dbg("UIChoseHTTPGMA", id, "FetchWS failed:", err, err2)
		if opengui then UIOpenGUI() end
		return UIError(DownloadFailMsg(download_info, DownloadErr(err)))
	end
	co.sleep(.2)

	local path = data.path
	local mdls, extramodelinfos, err = GMAPlayerModels(path)
	--PrintTable(mdls)

	if not mdls and extramodelinfos == 'notgma' then
		local header = file.Read(path, 'GAME')
		dbgn(2, " TestLZMA(", path, ") ==", ("%q"):format(header and header:sub(1, 14) or "nil"), TestLZMA(path))
	end
	if not mdls and extramodelinfos == 'notgma' and TestLZMA(path) then
		local newpath, extramodelinfos = coDecompress(path)
		if not newpath then
			if opengui then UIOpenGUI() end
			return UIError(DownloadFailMsg(download_info, DownloadErr(extramodelinfos)))
		end
		path = newpath

		-- retry --
		mdls, extramodelinfos, err = GMAPlayerModels(path)
		-----------
	end


	if not mdls then
		dbge("UIChoseHTTPGMA", id, "GMAPlayerModels failed for:", extramodelinfos, err)
		notification.AddLegacy(
		'[Outfitter] ' .. ModelsErr(extramodelinfos),
			NOTIFY_ERROR, 2)
		if opengui then UIOpenGUI() end
		return UIError(L("outfitter_parsefail", download_info, ModelsErr(extramodelinfos)))
	end

	local ok, err = GMABlacklist(path)
	if not ok then
		if opengui then UIOpenGUI() end
		return UIError(L("outfitter_outfitblocked", BlockErr(err)))
	end

	if not mdls[1] then
		dbg("UIChoseHTTPGMA", "GMAPlayerModels", id, "no valid models!?")

		if opengui then UIOpenGUI() end

		UIError(L("outfitter_validplywarn", id))
		if extramodelinfos and istable(extramodelinfos) and extramodelinfos.discards and next(extramodelinfos.discards) then
			for mdl, dat in next, extramodelinfos.discards or {} do
				mdl = MDLToUI(mdl)
				if dat.error_vvd then
					UIError(mdl, ":", tostring(TranslateError(dat.error_vvd)))
				elseif dat.error_player then
					UIError(mdl, ":", tostring(TranslateError(dat.error_player)))
				end
			end
		end
	end

	co.sleep(.2)

	if mdls[2] then
		UIMsg(L"outfitter_models")
		for k, mdl in next, mdls do
			UIMsg(" " .. k .. ". " .. tostring(mdl and MDLToUI(mdl.Name)))
		end
	elseif mdls[1] then
		UIMsg(L("outfitter_gotmodel", MDLToUI(mdls[1].Name)))
	end

	chosen_download_info = download_info
	mdllist = mdls
	mdllist_extra = extramodelinfos
	handslist = extramodelinfos.hands
	mount_path = path

	if mdls[2] then
		UIMsg(L"outfitter_choosemodelmnumber")
		if opengui then UIOpenGUI() end
	else
		UIChangeModelToID(1, opengui)
	end
end

-- autowear --



function SetAutowear()
	local pl = LocalPlayer()

	local current = api.get_current()

	if current then
		local t = {
			mdl = current.mdl,
			wsid = current.download_path,
			skin = current.skin,
			bodygroup = current.bodygroups,
			setbodygroupdata = pl:GetBodyGroupData(),
			hands = pl.outfitter_hands,
			dependency_manifest = current.dependency_manifest
		}

		util.SetPData("0", Tag .. '_autowear', json.encode(t))
		UIMsg(L"outfitter_autowearon")
	else
		ClearAutowear()
	end
end

function ClearAutowear()
	util.RemovePData("0", Tag .. '_autowear')
	UIMsg(L"outfitter_autowearoff")
end

function GetAutowear()
	local dat = util.GetPData("0", Tag .. '_autowear')
	if not dat or dat == "" or dat == "nil" then return end
	local t = json.decode(dat)
	return t and t.mdl and t.mdl ~= "" and t or nil
end

local oversized = {}
function coUIOversizeMsg(pl, wsid)
	if oversized[wsid] then return end
	oversized[wsid] = true

	local fileinfo = co_steamworks_FileInfo(wsid)

	local maxsz = outfitter_maxsize:GetFloat()
	maxsz = maxsz * 1000 * 1000
	maxsz = NiceLimitSize(maxsz)
	local szstr = ""
	if fileinfo and istable(fileinfo) and fileinfo.size then
		szstr = ("(%s) "):format(string.NiceSize(fileinfo.size or 0))
	end

	UIMsg(L("outfitter_plyoutfitwarn", IsValid(pl) and pl:Nick() or tostring(pl), szstr, maxsz))
end

-- once per addon: whose outfit was blocked and which blocklist term / rating did it
local blocked_msgs = {}
function coUIBlockedMsg(pl, wsid)
	wsid = tostring(wsid)
	if blocked_msgs[wsid] then return end
	blocked_msgs[wsid] = true

	local fileinfo = co_steamworks_FileInfo(wsid)
	local reason = istable(fileinfo) and IsAddonNSFWBlocked(fileinfo, wsid)
	if not reason then
		reason = ExplainErrorCode("blocked title", wsid)
	end
	local title = istable(fileinfo) and isstring(fileinfo.title) and fileinfo.title or wsid

	UIMsg(L("outfitter_blockedmsg", IsValid(pl) and pl:Nick() or tostring(pl), title, reason))
end

local dependency_failures = {}
function coUIDependencyFailureMsg(pl, wsid, err, err2)
	local key = table.concat({ tostring(pl), tostring(wsid), tostring(err), tostring(err2) }, "|")
	if dependency_failures[key] then return end
	dependency_failures[key] = true

	local detail = err2 and " (" .. (err == "oversize" and string.NiceSize(err2) or tostring(err2)) .. ")" or ""
	local msg = L("outfitter_mounterror", IsValid(pl) and pl:Nick() or tostring(pl), err, detail)

	Msg("[Outfitter] ")
	print(msg)
	UIMsg(msg)
	notification.AddLegacy("[Outfitter] " .. msg, NOTIFY_ERROR, 4)
end

-- This is a horrible hack because of forethought was lacking when the rest of the code was made
-- duplicated from two different functions, etc
function coDoAutowear()
	local dat = util.GetPData("0", Tag .. '_autowear')
	if not dat or dat == "" or dat == "nil" then return end
	local t = json.decode(dat)
	if not t then return end
	if not t.mdl then return end
	if t.mdl == "" then return end

	local mdl, wsid, skin, bodygroup, setbodygroupdata = t.mdl, t.wsid, t.skin, t.bodygroup, t.setbodygroupdata
	local hands = t.hands
	local dependency_manifest = NormalizeDependencyManifest(t.dependency_manifest)

	if not mdl then return end

	dbg("Autowearing", mdl, "from", wsid, "setbodygroupdata=", setbodygroupdata)

	local is_http = IsHTTPURL(wsid)
	if is_http then
		-- our own saved choice, so like a URL typed into the GUI (warns if others can't see it)
		if not CheckOwnHTTPURL(wsid) then return end
	end

	local fetch_id = is_http and (URLFilename(wsid) or "httpgma:" .. util.CRC(wsid)) or wsid
	SetUIFetching(fetch_id, true)
	co.sleep(.5)
	local path, err, err2
	if is_http then
		local data
		data, err, err2 = coFetchGMA(wsid)
		path = data and data.path
		if data and not path then err = "nopath" end
	else
		path, err, err2 = coFetchWS(wsid)
	end
	co.sleep(.2)
	SetUIFetching(fetch_id, false, not path and (err and tostring(err) or "FAILED?"))

	if not path then
		dbg("coDoAutowear", wsid, "FetchWS failed:", err, err2)
		return UIError(DownloadFailMsg(wsid, DownloadErr(err)))
	end
	co.sleep(.2)

	local mdl_exists = file.Exists(mdl, 'GAME')
	local skip_additional_checks = mdl_exists
	if not IsUGCFilePath(path) then
		skip_additional_checks = false
	end

	local mdls, extramodelinfos, err

	if not skip_additional_checks then
		mdls, extramodelinfos, err = GMAPlayerModels(path)

		if not mdls and extramodelinfos == 'notgma' then
			local header = file.Read(path, 'GAME')
			dbgn(2, " TestLZMA(", path, ") ==", ("%q"):format(header and header:sub(1, 14) or "nil"), TestLZMA(path))
		end
		if not mdls and extramodelinfos == 'notgma' and TestLZMA(path) then
			local newpath, extramodelinfos = coDecompress(path)
			if not newpath then
				return UIError(DownloadFailMsg(wsid, DownloadErr(extramodelinfos)))
			end
			path = newpath

			-- retry --
			mdls, extramodelinfos, err = GMAPlayerModels(path)
			-----------
		end


		if not mdls then
			dbge("coDoAutowear", wsid, "GMAPlayerModels failed for:", extramodelinfos, err)
			notification.AddLegacy(
			'[Outfitter] ' .. ModelsErr(extramodelinfos),
				NOTIFY_ERROR, 2)
			return UIError(L("outfitter_parsingaddon", wsid, ModelsErr(extramodelinfos)))
		end

		local ok, err = GMABlacklist(path)
		if not ok then
			return UIError(L("outfitter_outfitblocked", BlockErr(err)))
		end

		if not mdls[1] then
			dbge("coDoAutowear", "GMAPlayerModels", wsid, "no models!?")
			return UIError(L("outfitter_noplsmodels", wsid))
		end
	end

	co.sleep(.2)

	local chosen_download_info = wsid
	local handslist = extramodelinfos and extramodelinfos.hands
	local mount_path = path

	if not skip_additional_checks then
		assert(mount_path, "mount_path missing for " .. tostring(chosen_download_info))
		local ok, err = coMountWS(mount_path)

		if not ok then
			return UIError(L("outfitter_mountwserror", err))
		end
	end

	assert(mdl)

	UISetSilentApplyModel(mdl)

	-- returns instantly, but should be instant anyway
	OnChangeOutfit(LocalPlayer(), mdl, chosen_download_info, nil, nil, dependency_manifest)

	if skip_additional_checks then
		mdls, extramodelinfos = GMAPlayerModels(mount_path)
	end
	UIAdoptOutfit(chosen_download_info, mdl, mount_path, mdls, extramodelinfos, dependency_manifest)

	-- cannot enforce hands without crashing at the moment
	dbg("coDoAutowear", "EnforceHands", ShouldHands(), next(handslist or {}))
	if next(handslist or {}) ~= nil and ShouldHands() then
		local _, entry = next(handslist)
		EnforceHands(entry.Name)
	else
		EnforceHands()
	end

	--LocalPlayer():SetWantOutfit(mdl,wsid,skin,bodygroup)

	if setbodygroupdata and setbodygroupdata ~= 0 then
		dbg("SetBodyGroupData", setbodygroupdata)
		LocalPlayer():SetBodyGroupData(setbodygroupdata)
	end
	if istable(bodygroup) then
		-- what outfitter_bodygroups_set would have left behind; SetAutowear saves it again
		LocalPlayer().outfitter_bodygroups = bodygroup
	end
	if skin then
		skin = tonumber(skin or 0) or 0
		LocalPlayer().outfitter_skin = skin
		RequestSkin(skin)
	end
	BroadcastMyOutfit()

	return true
end

local warned
function UIWarnDownloadFailures(wsid)
	wsid = tostring(wsid or "0")
	SetUIFetching(wsid, false, "TIMEOUT ERROR")
	SOUND("common/warning.wav")
	if not warned then
		warned = true
		chat.AddText(Color(255, 100, 100, 255), "!!! ALERT !!! ", Color(255, 144, 144, 255),
			L"outfitter_steambugalert")
	end
end

-- compressing a .gma for sharing it by URL --

local COMPRESS_ERRORS = {
	compressed = "outfitter_err_compressed",
	compress = "outfitter_err_compress",
	filewrite = "outfitter_err_filewrite",
	file = "outfitter_err_openfile",
}

local compressing

-- path: a .gma in garrysmod/ or garrysmod/data/, name: file name for the copy, taken from path if missing
function UICompressGMA(path, name)
	if compressing then return end

	path = path:Trim():gsub("\\", "/")
	if file.Exists(path, 'DATA') then path = "data/" .. path end

	name = (name or path):gsub("[?#].*$", ""):match("([^/]*)$"):lower()
	name = name:gsub("%.gma$", ""):gsub("%.dat$", "")
	local safe_name = name:gsub("[^%w_%-]+", "_")
	-- different names can end up the same, don't let their copies overwrite each other
	if safe_name ~= name or name == "" then safe_name = safe_name .. "_" .. util.CRC(name) end
	name = safe_name

	compressing = true
	co(function()
		UIMsg(L("outfitter_compress_busy", name .. ".gma"))
		co.sleep(.5) -- let the message show before the freeze

		local ok, out, size, compressed_size = pcall(coCompressGMA, path, name)
		compressing = false

		if not ok then
			ErrorNoHalt("[Outfitter] ", tostring(out), "\n")
			return UIError(L("outfitter_compress_fail", path, L"outfitter_err_compress"))
		end

		if not out then
			local phrase = COMPRESS_ERRORS[size]
			return UIError(L("outfitter_compress_fail", path, phrase and L(phrase) or ExplainErrorCode(size)))
		end

		UIMsg(L("outfitter_compress_done", string.NiceSize(size), string.NiceSize(compressed_size), "garrysmod/" .. out))

		local limit = OutfitDefaultMaxSize()
		if size > limit then
			UIMsg(L("outfitter_ws_overdefault", NiceLimitSize(limit)))
		end
	end)
end

-- Lists what can be compressed: the HTTP outfit being worn and every .gma in garrysmod/data/
function UIOpenCompressMenu()
	local menu = DermaMenu()

	local current = api.get_current()
	local url = current and current.download_path
	local downloaded = url and GetDownloadedHTTPGMA(url)
	if downloaded then
		menu:AddOption(L("outfitter_compress_current", ((URLFilename(url) or url):gsub("[?#].*$", ""))), function()
			UICompressGMA(downloaded, url)
		end):SetImage("icon16/user_green.png")
		menu:AddSpacer()
	end

	local files = file.Find("*.gma", "DATA")
	for _, name in ipairs(files or {}) do
		menu:AddOption(("%s (%s)"):format(name, string.NiceSize(file.Size(name, "DATA"))), function()
			UICompressGMA(name)
		end):SetImage("icon16/package.png")
	end

	if not files or not files[1] then
		menu:AddOption("#outfitter_compress_nofiles"):SetEnabled(false)
	end

	menu:Open()
end

concommand.Add(Tag .. '_compress', function(_, _, args, line)
	local path = args[2] and line or args[1]
	if not path or path == "" then
		return UIError(L"outfitter_compresstip")
	end
	UICompressGMA(path)
end, function(cmd, line)
	local typed = line:Trim():gsub('"', ""):lower()
	local options = {}
	for _, name in ipairs(file.Find("*.gma", "DATA") or {}) do
		if name:lower():StartsWith(typed) then
			options[#options + 1] = ('%s "%s"'):format(cmd, name)
		end
	end
	return options
end, "Make a compressed copy of a .gma in garrysmod/data for sharing it by URL")

-- entry points shared by all GUIs --

if not NOUI then
	concommand.Add(Tag .. '_open', function()
		UIOpenGUI()
	end, nil, "Open the outfit selection GUI (outfitter_gui_legacy picks which one)")

	local icon = "icon64/outfitter.png"
	icon = file.Exists("materials/" .. icon, 'GAME') and icon or "icon64/playermodel.png"

	list.Set("DesktopWindows", Tag, {
		title     = "Outfitter",
		icon      = icon,
		width     = 1,
		height    = 1,
		onewindow = false,
		init      = function(_, window)
			window:GetParent():Close()
			window:Remove()
			UIOpenGUI()
		end
	})
end

-- coroutine workshop --

local Tag = 'outfitter'
module(Tag, package.seeall)

function IsUGCFilePath(path)
	if path:find("^.:") or path:find("^[%\\%/]") then
		-- TODO: REMOVE? update removed absolute path
		return true
	end
	if path:find("content[\\/]4000[\\/]") then
		-- TODO: better way to check for UGC?
		return true
	end

	return false
end

-- External decompression helper (nerfed by http.Fetch)

local outfitter_disable_decompress_helper = CreateClientConVar("outfitter_disable_decompress_helper", '1', true, false,
	"Disable external decompression helper")
if not outfitter_disable_decompress_helper:GetBool() then
	file.Write("decomp_in_steamworks.dat", 'INIT')
end
local has_decompress_helper
function HasDecompressHelper()
	if outfitter_disable_decompress_helper:GetBool() then return false end
	return os.time() - (file.Time("of_dchelper.dat", 'DATA') or 0) < 120
end
---------------------------------

-- shadowing "dbge" because showing errors to expected behaviors in
-- user targeted code is highly stupid
local function dbge(...)
	Msg("[Outfitter] ")
	print(...)
end

local fetching = {}

local res = {}
local skip_maxsizes = {}
local function SYNC(cbs, ...)
	for k, cb in next, cbs do
		cb(...)
		co.waittick()
	end
	return ...
end

local function SYNCWS(wsid, cbs, ...)
	skip_maxsizes[wsid] = nil
	return SYNC(cbs, ...)
end

-- Forget a workshop item's cached failure state so the next FetchWS/NeedWS
-- attempt actually retries instead of instantly returning the old error.
function ResetWS(wsid)
	wsid = tostring(wsid)
	if fetching[wsid] == false then
		fetching[wsid] = nil
	end
	res[wsid] = nil
	skip_maxsizes[wsid] = nil
	if _load_info_history then
		_load_info_history[wsid] = nil
	end
end

local function steamworks_Download_work(fileid)
	local instant
	local path, fd
	local cb
	local done

	-- retry
	for i = 0, 4 do
		if path then break end

		instant, path, fd, cb = nil, nil, nil, nil

		if i ~= 0 then
			dbg("DownloadUGC", "retry attempt ====", i)
			co.sleep(math.random() * 3 + 1)
		end

		cb = co.newcb()
		local function cb2(a, b)
			SafeRunHook("OutfitterDownloadUGCResult", fileid, a, b)
			if done then return end

			dbg("DownloadUGC", fileid, instant == false and "" or "instant?", "result", a, b)
			if instant == nil then
				path = a
				fd = b
				instant = true
				return
			end
			done = true
			cb(a, b)
		end
		dbgn(2, "DownloadUGC", fileid, "START")
		steamworks.DownloadUGC(fileid, cb2)
		if instant == nil then
			timer.Simple(60 * 3, function()
				if done then return end
				dbg("DownloadUGC", fileid, "TIMEOUT (WIP)")
				UIWarnDownloadFailures(fileid)

				--cb2(false,false)
				--done=true
			end)
			instant = false
			path, fd = co.waitcb(cb)
		end
	end

	dbg("DownloadUGC", fileid, "returning", path, fd, instant and "<CACHED>" or "")

	return path, fd
end

DownloadUGC = co.worker(steamworks_Download_work)

local lme
local lwsid
function GetLastMountErr(wsid)
	if lwsid and lwsid ~= wsid then return end
	return lme
end

-- Requested models that were not accepted as player models. Not enforced (they still get
-- mounted and set), only remembered so outfitter_status / outfitter_dump can say why.
-- [download_info][mdl] = GMAPlayerModels entry, or false when the addon doesn't have it.
_rejected_requests = rawget(_M, "_rejected_requests") or {}
function RecordRejectedRequest(download_info, mdl, entry)
	if not download_info or not mdl then return end
	download_info = tostring(download_info)
	_rejected_requests[download_info] = _rejected_requests[download_info] or {}
	_rejected_requests[download_info][mdl] = entry or false
end

function GetRejectedRequest(download_info, mdl)
	local t = download_info and _rejected_requests[tostring(download_info)]
	if not t then return nil end
	return t[mdl]
end

local function cantmount(wsid, reason, ...)
	fetching[wsid] = false
	res[wsid] = reason or "failed?"
	_load_info_history[wsid] = {state = "error", error = reason or "failed?", time = SysTime()}
	if reason ~= 'oversize' or outfitter_maxsize:GetInt() == 60 then
		dbgn(3, "FetchWS", "downloading", wsid, "failed for reason:", reason, ...)

		local err_msg = ("FetchWS downloading %s failed for reason: %s"):format(tostring(wsid), reason)
		local why = ...
		if isstring(why) then err_msg = err_msg .. " (" .. why .. ")" end
		Msg("[Outfitter] ")
		print(err_msg)

		notification.AddLegacy(err_msg, NOTIFY_ERROR, 5)
	end

	lme = reason or "?"
	lwsid = wsid
	return false, reason
end

do -- steamworks fileinfo worker
	local worker, cache = co.work_cacher_filter(
		function(key, fileinfo)
			return (not key) or fileinfo
		end,

		co.work_cacher(
			function(wsid)
				local cb = co.newcb()
				steamworks.FileInfo(wsid, cb)
				local fileinfo = co.waitcb(cb)

				return fileinfo
			end)
	)
	co_steamworks_FileInfo = co.worker(worker)
	_M._ws_cache = cache
end


do
	local worker, cache = co.work_cacher_filter(
		function(key, fileinfo)
			return (not key) or fileinfo
		end,

		co.work_cacher(
			function(wsid)
				local cb = co.newcb()
				steamworks.VoteInfo(wsid, cb)
				local fileinfo = co.waitcb(cb)

				return fileinfo
			end)
	)
	co_steamworks_VoteInfo = co.worker(worker)
end


function coFetchWS(wsid, skip_maxsize)
	-- fetch cache ("promise/future") (no double-fetching)
	local dat = fetching[wsid]

	if dat then
		if dat == true then
			local fileinfo = co_steamworks_FileInfo(wsid)
			local why = istable(fileinfo) and IsAddonNSFWBlocked(fileinfo, wsid)
			if why then
				dbg("BLOCKED",wsid)
				return SYNCWS(wsid, dat, cantmount(wsid, "blocked title", why))
			end
			local ret = res[wsid] or true
			
			dbgn(8,"FetchWS","wsid=",wsid,"fetching=",dat,"ret=",ret)
			return ret
		elseif istable(dat) then
			-- become a waiter
			
			dbgn(8,"FetchWS","wsid=",wsid,"fetching=",dat,"awaiting...")
			if skip_maxsize then
				skip_maxsizes[wsid] = true
			end
			local cb = co.newcb()
			dat[#dat + 1] = cb
			return co.waitcb(cb)
		elseif dat == false then
			dbgn(2,"FetchWS","wsid=",wsid,"fetching=",dat)

			-- already failed, retry or cancel if because of size (TODO: retry at most every N seconds?)
			local res = res[wsid]
			local canskip = res == "oversize" and skip_maxsize
			if not canskip then
				return false, res
			end
		end
	end

	local isdbg = isdbg()

	if isdbg then dbg("FetchWS", wsid) end

	dat = {}
	fetching[wsid] = dat
	if skip_maxsize then
		skip_maxsizes[wsid] = true
	end

	local fileinfo = co_steamworks_FileInfo(wsid)

	dbg("steamworks.FileInfo", wsid, "->", fileinfo and "OK" or "fail?")
	if istable(fileinfo) then
		dbg("", "title", fileinfo.title)
		if fileinfo.error then
			dbg("", "error", fileinfo.error)
		end
		dbg("", "owner", fileinfo.owner)
		dbg("", "tags", fileinfo.tags)
		dbg("", "size", string.NiceSize(fileinfo.size or 0))
		dbg("", "fileid", fileinfo.fileid)
		local created = os.time() - (fileinfo.created or 0)

		dbg("", "created ago", string.NiceTime(created))

		--TODO: Check banned
		--TODO: Check popularity before mounting

		local installed = fileinfo.installed
		local disabled = fileinfo.disabled

		if fileinfo.banned then
			dbge(wsid, "BANNED!?")
			return SYNCWS(wsid, dat, cantmount(wsid, "banned"))
		end

		if next(fileinfo.children or {}) then
			dbg(wsid, "has dependencies") --TODO: print if mounting children enabled/blocked by filesize limit
			--return SYNC(dat,cantmount(wsid,"dependencies"))
		end

		if created < 60 * 60 * 24 * 7 then
			dbg(wsid, "WARNING: ONE WEEK OLD ADDON. NOT ENOUGH TIME FOR WORKSHOP MODERATORS.")
			if IsParanoidMode(1) then
				return SYNCWS(wsid, dat, cantmount(wsid, "new_addon"))
			end
		end
		if disabled then
			dbgn(3, "FileInfo", wsid, "Disabled?")
		end
		if installed then
			dbgn(3, "FileInfo", wsid, "installed? We shouldn't get this far if not disabled")
		end
		if fileinfo.content_descriptors then
			dbg("", "content_descriptors", table.ToString(fileinfo.content_descriptors))
		end
	end

	if not fileinfo or not fileinfo.title then
		return SYNCWS(wsid, dat, cantmount(wsid, "fileinfo"))
	end
	local why = IsAddonNSFWBlocked(fileinfo, wsid)
	if why then
		return SYNCWS(wsid, dat, cantmount(wsid, "blocked title", why))
	end

	if fileinfo.error and fileinfo.error ~= "" then
		return SYNCWS(wsid, dat, cantmount(wsid, "fileinfo: " .. tostring(fileinfo.error)))
	end

	if tonumber(fileinfo.size or 0) == 0 then
		return SYNCWS(wsid, dat, cantmount(wsid, "undownloadable"))
	end

	local maxsz = outfitter_maxsize:GetFloat()
	maxsz = maxsz * 1000 * 1000

	if maxsz > 0.1 and ((fileinfo.size or 0) - 1024 * 1024) > maxsz then
		-- "Temporarily Unblock & Retry" from the context menu also overrides the size limit
		skip_maxsize = skip_maxsize or skip_maxsizes[wsid] or IsTemporarilyAllowed(wsid)

		dbg("FetchWS", "MAXSIZE", skip_maxsize and "OVERRIDE" or "", wsid, string.NiceSize(fileinfo.size or 0))

		if not skip_maxsize then
			return SYNCWS(wsid, dat, cantmount(wsid, "oversize"))
		end
	end

	co.wait(.3)

	local decomp_in_steamworks = true --not HasDecompressHelper()

	local TIME = isdbg and SysTime()
	local path, fd = DownloadUGC(wsid)
	if isdbg then dbg("Download", wsid, "to", path or "<ERROR>", "took", SysTime() - TIME) end

	assert(path ~= true)

	if not path then
		return SYNCWS(wsid, dat, cantmount(wsid, "download"))
	end

	if not IsUGCFilePath(path) and file.Size(path, 'MOD') <= 512 then
		return SYNCWS(wsid, dat, cantmount(wsid, "file-corrupt"))
	end

	-- Decompress manually
	if not decomp_in_steamworks then
		local err
		path, err = coDecompress(path)
		if not path then
			return SYNCWS(wsid, dat, cantmount(wsid, 'decompress'))
		end

		if not IsUGCFilePath(path) and not file.Exists(path, 'MOD') then
			dbg(path, "IsUGCFilePath", IsUGCFilePath(path), "file.Exists", file.Exists(path, 'MOD'))
			return SYNCWS(wsid, dat, cantmount(wsid, "file-missing"))
		end
	end

	-- Strip lua files for exploit protection
	-- TODO: decompression
	if ShouldStripLuaFromDownloads() and fd then
		local accu = 0
		collectgarbage('step', 40000)
		local ok, ret, err, err2 = xpcall(gma.rebuild_nolua, debug.traceback, fd, wsid, false, function(sz)
			if sz == true or sz == false then
				collectgarbage('step', 40000)
			end
			accu = accu + (tonumber(sz) or 0)
			if accu > 1024 * 1024 then
				accu = 0
				collectgarbage('step', 20000)
			end
		end)
		dbg("gma.rebuild_nolua", ok, ret, err, err2)
		if not ok then
			err = ret
			ret = nil
		end
		if isstring(ret) then
			path = ret
		elseif ret == true then
			dbg("coFetchWS", "gma.rebuild_nolua", "No rebuild necessary or possible")
		else
			dbge("coFetchWS", "gma.rebuild_nolua", wsid, err, err2)
			return SYNCWS(wsid, dat, cantmount(wsid, "gmarebuild"))
		end
	end

	local result = path

	-- mark as fetched
	fetching[wsid] = true
	res[wsid] = result
	_load_info_history[wsid] = {state = "ready", time = SysTime()}

	return SYNCWS(wsid, dat, result)
end

function FetchWS(wsid, cb)
	if co.make(wsid, cb) then return end
	cb(coFetchWS(wsid))
end

function MountWS(path)
	--TODO: Check blacklist
	--[[ TODO: 	think I found a fix
				if something mounts fine once
				it gets whitelisted
		]]

	assert(path, 'no file given')
	assert(DidCrash, "Outfitter has not initialized properly??? Contact Python1320")
	local crashed = DidCrash("mountws", path)

	dbg("MountWS", path, crashed and "CRASHED, BAILING OUT")

	if crashed then return nil, "crashed" end

	local TIME = SysTime()
	CRITICAL("mountws", path)
	local ok, files = MountGMA(path)
	CRITICAL(false)
	local took = SysTime() - TIME
	if isdbg() then dbg("MountGMA", path, "took", math.Round(took * 1000) .. ' ms') end

	local result = ok or false
	return result, files, took
end

local function _coMountWS(path)
	UIMounting(true)
	co.sleep(.3)
	local res, files, took = MountWS(path)
	UIMounting(false)
	co.sleep(math.Clamp((took or 0) * 2.4, .2, 2))

	return res, files, took
end
local worker, cache = co.work_cacher_filter(
	function(key, ok)
		return (not key) or ok
	end,
	co.work_cacher(_coMountWS)
)
coMountWS = co.worker(worker)

function _coDecompressExt(path)
	if not HasDecompressHelper() then return nil, 'no helper' end
	if not path then return nil, 'invalid parameter' end
	dbgn(2, "coDecompressExt", path)

	local ok, data, len, hdr, code = co.post('http://localhost:27099/decompress', {
		file = path
	})

	if not ok or code ~= 200 then
		has_decompress_helper = false
		dbge("_coDecompressExt", data, code)
		return nil, data
	end


	local resultpath = path .. '.decompressed'
	local ex = file.Exists(resultpath, 'GAME')
	if not ex then
		dbge("coDecompress", "File not found", path, '->', resultpath)
		return nil, 'missing decompress'
	end
	return resultpath
end

-- TODO rework if even needed anymore
function coDecompress(path)
	if not path then return nil, 'invalid parameter' end
	if IsUGCFilePath(path) then return nil, 'new workshop file' end

	dbgn(2, "coDecompress", path)

	local ok, ret = _coDecompressExt(path)
	if ok then return ok, ret end

	local size, err = LZMASize(path)
	if not size then
		dbge("coDecompress", "LZMA header", path, err)
		return nil, err == 'lzma-nosize' and err or 'decompress'
	end

	-- path is relative to garrysmod/, safepath to garrysmod/data/
	local safepath = path:gsub("^data/", ""):gsub("%.cache$", ".dat")
	if "data/" .. safepath == path then
		safepath = safepath .. '.d.dat'
	end
	--assert(safepath~=path,"path change failed")

	-- Also unpack again if an earlier attempt was cut short
	if file.Size(safepath, 'DATA') ~= size then
		file.CreateDir(string.GetPathFromFilename(safepath))

		-- Both the packed and the unpacked addon have to fit in Lua memory at once
		dbgn(2, 'coDecompress', 'finished collecting 1', coMinimizeGarbage())

		local data = file.Read(path, 'GAME')
		co.sleep(.3)
		if not data then
			dbge("coDecompress", "File Read", path)
			return nil, 'read'
		end

		local decomp_in_steamworks, err = util.Decompress(data)
		data = nil
		co.sleep(.3)
		if not decomp_in_steamworks then
			dbge("coDecompress", "LZMA Decompress", path, err or "failed :(")
			return nil, 'decompress'
		end
		local sz = #decomp_in_steamworks
		if sz ~= size then
			dbge("coDecompress", "LZMA Decompress", path, "got", sz, "bytes, wanted", size)
			return nil, 'decompress'
		end

		file.Write(safepath, decomp_in_steamworks)
		decomp_in_steamworks = nil
		co.sleep(.3)

		dbgn(2, 'coDecompress', 'finished collecting 2', coMinimizeGarbage())

		if file.Size('data/' .. safepath, 'GAME') ~= sz then
			dbge("coDecompress", "LZMA Decompress SZ",
				file.Size('data/' .. safepath, 'GAME') or "FILE NO EXIST?",
				sz, path, safepath)
			return nil, 'decompress'
		end

		co.sleep(.2)
	end

	return 'data/' .. safepath
end

local COMPRESSED_DIR = "outfitter_compressed"

-- Makes a compressed copy of a .gma, which coFetchGMA unpacks after downloading.
-- path is relative to garrysmod/, name is what to call the copy.
-- The copy is also named .gma: file.Write doesn't allow .lzma, and Outfitter looks at the contents anyway.
---@return string|nil path relative to garrysmod/, or nil and an error code
---@return number|string original size or error code
---@return number|nil compressed size
function coCompressGMA(path, name)
	local f = file.Open(path, 'rb', 'GAME')
	if not f then return nil, 'file' end
	local size, ident = f:Size(), f:Read(4)
	f:Close()

	if ident ~= "GMAD" then
		return nil, LZMASize(path) and 'compressed' or 'notgma'
	end

	local out_path = COMPRESSED_DIR .. "/" .. name .. ".gma"
	if ("data/" .. out_path):lower() == path:lower() then return nil, 'filewrite' end

	-- Same as in coDecompress: make room for both copies
	dbgn(2, 'coCompressGMA', 'finished collecting 1', coMinimizeGarbage())

	local data = file.Read(path, 'GAME')
	if not data or #data ~= size then return nil, 'file' end
	co.sleep(.3)

	local compressed = util.Compress(data)
	data = nil
	co.sleep(.3)
	if not compressed or compressed == "" then return nil, 'compress' end

	local compressed_size = #compressed
	file.CreateDir(COMPRESSED_DIR)
	file.Write(out_path, compressed)
	compressed = nil
	co.sleep(.3)

	dbgn(2, 'coCompressGMA', 'finished collecting 2', coMinimizeGarbage())

	if file.Size(out_path, 'DATA') ~= compressed_size then return nil, 'filewrite' end

	return "data/" .. out_path, size, compressed_size
end

local function DependencyFileInfoError(fileinfo)
	if not fileinfo or not fileinfo.title then return "fileinfo" end
	if fileinfo.error and fileinfo.error ~= "" then return "fileinfo: " .. tostring(fileinfo.error) end
	if tonumber(fileinfo.size or 0) == 0 then return "undownloadable" end
end

local MAX_DEPENDENCY_DEPTH = 16

function coResolveWSDependencies(wsid)
	wsid = tostring(wsid)

	local graph = {
		root = wsid,
		nodes = {},
		order = {},
		count = 0
	}

	local function resolve(id, depth)
		id = tostring(id)

		local node = graph.nodes[id]
		if node then return true end

		if depth > MAX_DEPENDENCY_DEPTH then
			return nil, "dependency depth limit (" .. MAX_DEPENDENCY_DEPTH .. ")"
		end

		if depth > 0 and graph.count >= MAX_DEPENDENCY_COUNT then
			return nil, "dependency count limit (" .. MAX_DEPENDENCY_COUNT .. ")"
		end

		local fileinfo = co_steamworks_FileInfo(id)
		local fileinfo_error = DependencyFileInfoError(fileinfo)
		node = {
			size = tonumber(fileinfo and fileinfo.size or 0) or 0,
			title = fileinfo and fileinfo.title,
			children = {},
			error = fileinfo_error
		}
		graph.nodes[id] = node

		if depth > 0 then
			graph.count = graph.count + 1
		end

		if fileinfo_error then
			if depth == 0 then return nil, id .. ": " .. fileinfo_error end
		end

		for _, child in next, fileinfo and fileinfo.children or {} do
			child = tostring(child)
			node.children[#node.children + 1] = child

			local ok, err = resolve(child, depth + 1)
			if not ok then return nil, err end
		end

		if depth > 0 then
			graph.order[#graph.order + 1] = id
		end

		return true
	end

	local ok, err = resolve(wsid, 0)
	if not ok then return nil, err end

	return graph
end

function coPlanWSDependencies(wsid, dependency_manifest)
	local manifest, err = NormalizeDependencyManifest(dependency_manifest)
	if not manifest then return nil, err or "dependency manifest" end

	local plan = {
		order = {},
		dependency_size = 0,
		total_size = 0,
		failures = {}
	}
	if #manifest.dependencies == 0 then return plan end

	local graph, err = coResolveWSDependencies(wsid)
	if not graph then return nil, err end
	local root = graph.nodes[graph.root]
	plan.total_size = root and root.size or 0

	local selected = {}
	for _, id in next, manifest.dependencies do
		local node = graph.nodes[id]
		if id == graph.root then
			return nil, "invalid dependency"
		elseif not node then
			plan.failures[#plan.failures + 1] = id .. ": unavailable"
		elseif node.error then
			plan.failures[#plan.failures + 1] = id .. ": " .. node.error
		else
			selected[id] = true
			plan.dependency_size = plan.dependency_size + node.size
			plan.total_size = plan.total_size + node.size
		end
	end

	local maxsize = OutfitMaxSize()
	if maxsize > 0.1 and plan.total_size > maxsize and not IsTemporarilyAllowed(wsid) then
		return nil, "oversize", plan.total_size
	end

	for _, id in next, graph.order do
		if selected[id] then
			plan.order[#plan.order + 1] = id
		end
	end

	return plan
end

local function _coMountWSChildren(_, wsid, dependency_manifest)
	local plan, err, err2 = coPlanWSDependencies(wsid, dependency_manifest)
	if not plan then return nil, err, err2 end

	local failures = {}
	for _, failure in next, plan.failures do
		failures[#failures + 1] = failure
	end

	for _, id in next, plan.order do
		local path, err = coFetchWS(id, true)
		if path then
			local ok, blacklist_err = GMABlacklist(path, id)
			if ok then
				ok, err = coMountWS(path)
			else
				err = "blocked: " .. tostring(blacklist_err)
			end
			if not ok then
				failures[#failures + 1] = id .. ": " .. tostring(err)
			end
		else
			failures[#failures + 1] = id .. ": " .. tostring(err)
		end
	end

	if failures[1] then return nil, "dependency failed", table.concat(failures, "; ") end
	return true
end

local worker, cache = co.work_cacher_filter(
	function(key, ok)
		return (not key) or ok
	end,
	co.work_cacher(_coMountWSChildren)
)
local coMountWSDependencyManifest = co.worker(worker)

function coMountWSChildren(wsid, dependency_manifest)
	if not dependency_manifest then return true end

	local key = tostring(wsid) .. "|" .. DependencyManifestID(dependency_manifest)
	return coMountWSDependencyManifest(key, wsid, dependency_manifest)
end

--TODO: own cache
function NeedWS(wsid, pl, mdl, dependency_manifest)
	assert(tonumber(wsid), "NeedWS invalid wsid: " .. tostring(wsid))
	if co.make(wsid, pl, mdl, dependency_manifest) then return end

	-- already mounted, don't mount again
	if steamworks.IsSubscribed(wsid) and file.Exists(mdl, 'GAME') then
		local fileinfo = co_steamworks_FileInfo(wsid)
		if istable(fileinfo) and IsAddonNSFWBlocked(fileinfo, wsid) then
			dbg("NeedWS", wsid, "NSFW blocked on re-mount")
			return nil, "blocked title"
		end
		return true
	end

	SetUIFetching(wsid, true)

	co.sleep(.1)

	local path, err, err2 = coFetchWS(wsid) -- also decompresses

	co.sleep(1)

	SetUIFetching(wsid, false, not path and (err and tostring(err) or "FAILED?"))

	if not path then
		if err ~= 'oversize' then
			dbge("NeedWS", wsid, "fail", err, err2)
		end
		return nil, err or "fetchws", err2
	end

	local ok, err = GMABlacklist(path)
	if not ok and err == 'notgma' and TestLZMA(path) then
		local newpath, err = coDecompress(path)
		if not newpath then
			dbge("NeedWS", wsid, "fail", err)
			return nil, err or "decompress"
		end
		path = newpath

		-- retry --
		ok, err = GMABlacklist(path)
		-----------
	end

	if not ok then
		dbge("NeedWS", "GMABlacklist", wsid, "->", err)
		return nil, err or "gma-parse"
	end

	local mdls, extra, errlist = GMAPlayerModels(path)

	if not mdls then
		dbge("NeedWS", "GMAPlayerModels", wsid, "fail", extra)
		return false, "mdlparse", extra
	end

	if not mdls[1] then
		dbge("NeedWS", "GMAPlayerModels", wsid, "has no models")
		return false, "nomdls"
	end

	local has = not mdl
	if not has then
		has = extra.playermodels[mdl] or extra.hands[mdl]
		if not has then
			-- TODO: Make enforced
			local bad = extra.potential[mdl] or extra.discards[mdl]
			RecordRejectedRequest(wsid, mdl, bad)
			if bad then
				dbge("NeedWS", wsid, path, "requested mdl was discarded", mdl)
				--			elseif GMAHasFile()
			else
				dbge("NeedWS", wsid, path, "missing requested mdl", mdl)
			end
		end
	end

	if ShouldMountChildren() then
		local children_ok, children_err, children_err2 = coMountWSChildren(wsid, dependency_manifest)
		if not children_ok then
			dbg("NeedWS", wsid, "child mount fail", children_err, children_err2)
			coUIDependencyFailureMsg(pl, wsid, children_err, children_err2)
		end
	end

	local ok, err = coMountWS(path)

	if not ok then
		dbg("NeedWS", wsid, "mount fail", err)
		return nil, err or "mount"
	end

	return true
end

-- TODO: move


local function http_wrap(ok, err, okerr, ...)
	if okerr == ok then
		return true, ...
	elseif okerr == err then
		return false, ...
	else
		error "Invalid fetch callback called"
	end
end


function co_head(url, data, hdr)
	hdr = hdr or {}
	--hdr["Accept-Encoding"] = hdr["Accept-Encoding"] or "none"

	local ok, err = co.newcb(), co.newcb()
	HTTP({
		method = "HEAD",
		url = url,
		headers = hdr,
		success = function(code, data, headers, ...)
			ok(data, #data, headers, code, ...)
		end,
		failed = function(...)
			err(...)
		end
	})
	return http_wrap(ok, err, co.waitone())
end

-- TODO: MOVE
-- TODO: cache


local function checkhttp(ok, ret, len, hdrs, retcode, skip_maxsize)
	if retcode == 404 then return nil, 'not found' end
	if retcode ~= 200 then return nil, "http error", retcode end
	-- the header can be missing or wrong, so also check what was received (nothing for HEAD)
	local size = math.max(tonumber(hdrs["Content-Length"]) or 0, tonumber(len) or 0)

	local maxsz = outfitter_maxsize:GetFloat()
	maxsz = maxsz * 1000 * 1000

	if maxsz >= 1 and size > math.min(maxsz, 1024 * 1024 * 1024) then
		dbg("NeedHTTPGMA", "MAXSIZE", skip_maxsize and "OVERRIDE" or "",  string.NiceSize(size))

		if not skip_maxsize then
			return nil, "oversize"
		end
	end
	return true
end


function URLFilename(url)
	return url:match("([^/]+)$")
end

local http_downloaded = {}
function coFetchGMA(download_info, pl, mdl)
	if http_downloaded[download_info] then
		return http_downloaded[download_info]
	end


	local download_info_actual = MakeURLDownloadable(download_info)
	local filename = URLFilename(download_info) or "noname" .. util.CRC(download_info)
	local skip_maxsize = false --TODO: if server owners want to enforce a model
	--TODO: skip whitelist if server whitelisted?

	-- 1. first try getting header info to see if we are downloading insanity
	local ok, ret, len, hdrs, retcode = co_head(download_info_actual)
	if ok then
		local size = hdrs["Content-Length"] and tonumber(hdrs["Content-Length"])
		local ETag = hdrs["ETag"]
		local can_range = hdrs["Accept-Ranges"] and hdrs["Accept-Ranges"]:find "bytes" and true or false
		dbg("NeedHTTPGMA Header", download_info, "ETag=", ETag, "Size=", size, "can_range=", can_range,
			table.ToString(hdrs))

		local ok, err, err2 = checkhttp(ok, ret, len, hdrs, retcode, skip_maxsize)
		if not ok then
			return ok, err, err2
		end
	end


	co.sleep(.1)

	-- 2. then actually download the thing
	SetUIFetching(filename, true, nil, true)
	--dbgn(2,'NeedHTTPGMA','minimized garbage for download',coMinimizeGarbage())
	local ok, data, len, hdrs, retcode = co.fetch(download_info_actual)
	SetUIFetching(filename, false, not ok and data or retcode ~= 200 and "server returned an error" or nil, true)
	if not ok then return nil, data or 'download failed' end

	-- TODO: lower memory usage instantly rather than this?
	--dbgn(2,'NeedHTTPGMA','minimized garbage after download',coMinimizeGarbage())

	-- TODO: cache
	local ETag = hdrs["ETag"]
	local LastModified = hdrs["Last-Modified"]
	local can_range = hdrs["Accept-Ranges"] and hdrs["Accept-Ranges"]:find "bytes" and true or false
	dbg("NeedHTTPGMA Downloaded", download_info, "ETag=", ETag, "LastModified=", LastModified, "Size=",
		string.NiceSize(len), "can_range=", can_range, table.ToString(hdrs))

	local ok, err, err2 = checkhttp(ok, data, len, hdrs, retcode, skip_maxsize)
	if not ok then
		return ok, err, err2
	end
	file.CreateDir("cache", 'DATA')
	file.CreateDir("cache/httpgma", 'DATA')

	local sha1 = util.SHA1(data)

	local path_DATA = ("cache/httpgma/%s.dat"):format(sha1)
	file.Write(path_DATA, data)
	data = nil
	dbgn(2, 'NeedHTTPGMA', 'minimized garbage after data discard', coMinimizeGarbage())
	local path = "data/" .. path_DATA

	local ok, err = GMABlacklist(path)
	local unpacked_size, lzma_err
	if not ok and err == 'notgma' then
		unpacked_size, lzma_err = LZMASize(path)
		if lzma_err == 'lzma-nosize' then return nil, lzma_err end
	end
	if unpacked_size then
		-- the size limit is about the outfit, not about how well it compresses
		local maxsize = OutfitMaxSize()
		if maxsize >= 1 and unpacked_size > maxsize and not skip_maxsize then
			dbg("NeedHTTPGMA", "MAXSIZE unpacked", string.NiceSize(unpacked_size))
			return nil, "oversize"
		end

		local newpath, decompress_err = coDecompress(path)
		if not newpath then
			dbge("NeedHTTPGMA", download_info, "fail", decompress_err)
			return nil, decompress_err or "decompress"
		end
		path = newpath

		-- retry --
		ok, err = GMABlacklist(path)
		-----------
	end

	if not ok then
		dbge("NeedHTTPGMA", "GMABlacklist", download_info, "->", err)
		return nil, err or "notgma"
	end

	local gma_f = file.Open(path, 'rb', 'MOD')
	local http_title
	if gma_f then
		local gma_parser, gma_err = gmaparse.Parser(gma_f)
		if gma_parser then
			gma_parser:ParseHeader()
			http_title = gma_parser.name
			if IsTitleNSFW(http_title or "") then
				gma_f:Close()
				dbg("NeedHTTPGMA", "NSFW title", download_info, "->", http_title)
				return nil, "blocked title"
			end
		end
		gma_f:Close()
	end
	if http_title then
		_load_info_history[download_info] = _load_info_history[download_info] or {}
		_load_info_history[download_info].title = http_title
	end

	local mdls, extra, errlist = GMAPlayerModels(path)

	if not mdls then
		dbge("NeedHTTPGMA", "GMAPlayerModels", download_info, "fail", extra)
		return false, "mdlparse", extra
	end

	if not mdls[1] then
		dbge("NeedHTTPGMA", "GMAPlayerModels", download_info, "has no models")
		return false, "nomdls"
	end

	local has = not mdl
	if not has then
		has = extra.playermodels[mdl] or extra.hands[mdl]
		if not has then
			-- TODO: Make enforced
			local bad = extra.potential[mdl] or extra.discards[mdl]
			RecordRejectedRequest(download_info, mdl, bad)
			if bad then
				dbge("NeedHTTPGMA", download_info, path, "requested mdl was discarded", mdl)
				--			elseif GMAHasFile()
			else
				dbge("NeedHTTPGMA", download_info, path, "missing requested mdl", mdl)
			end
		end
	end

	if ShouldStripLuaFromDownloads() then
		local accu = 0
		collectgarbage('step', 20000)
		local target_id = sha1:sub(1, 32)
		local fd = file.Open(path, 'rb', 'MOD') -- not path_DATA, that one may be compressed
		if not fd then
			return false, "no file"
		end
		local ret, err, err2 = gma.rebuild_nolua(fd, target_id, false, function(sz)
			if sz == true or sz == false then
				co.waittick()
				collectgarbage('step', 40000)
				co.waittick()
			end
			accu = accu + (tonumber(sz) or 0)
			if accu > 1024 * 1024 then
				accu = 0
				collectgarbage('step', 20000)
				co.waittick()
			end
		end)

		fd:Close()

		dbg("gma.rebuild_nolua", ret, err, err2)
		if isstring(ret) then
			path = ret
		elseif ret == true then
			dbg("gma.rebuild_nolua", "No rebuild necessary or possible")
		else
			dbge("gma.rebuild_nolua", err, err2)
			return nil, "gmarebuild", err
		end
	end

	if not path or path == true then return path end

	local ret = { path = path, sha1 = sha1, downloaded_path = "data/" .. path_DATA }
	http_downloaded[download_info] = ret
	return ret
end

-- The file as it was downloaded this session, before unpacking or stripping Lua
function GetDownloadedHTTPGMA(url)
	local ret = http_downloaded[url]
	return ret and ret.downloaded_path
end

function NeedHTTPGMA(download_info, pl, mdl)
	if co.make(download_info, pl, mdl) then return end

	local data, err, err2, ok = coFetchGMA(download_info, pl, mdl)

	if not data then return data, err, err2 end
	if not data.path then return nil, 'nopath' end

	ok, err = coMountWS(data.path)

	if not ok then
		dbg("NeedHTTPGMA", download_info, "mount fail", err)
		return nil, err or "mount"
	end

	return true
end

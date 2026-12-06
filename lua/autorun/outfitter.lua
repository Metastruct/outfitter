--do return end
-- Open bugs, ideas and test addons: TODO.md in the repository root

local Tag='outfitter'

local function requireSH(name)
	AddCSLuaFile(("includes/modules/%s.lua"):format(name))
	local ok,err = pcall(require,name)
	if not ok then
		hook.Add("Initialize",Tag..'fail',function()

			timer.Simple(1,function()
				chat.AddText(Color(200,50,10,255),language.GetPhrase("outfitter_loadingfailed") .. " ",Color(255,255,255,255),tostring(err))
			end)

		end)
		return
	end
end

if not util.OnLocalPlayer then
	requireSH 'hookextras'
end


requireSH 'binfuncs'
requireSH 'co'
requireSH 'coext'
requireSH 'fileextras'
requireSH 'gmaparse'
requireSH 'imgparse'
requireSH 'isdormant'
requireSH 'mdlinspect'
requireSH 'netobj'
requireSH 'netqueue'
requireSH 'playerextras'
requireSH 'sqlext'
requireSH 'ubit'
requireSH 'urlimage'


module(Tag,package.seeall)

_M.this = setmetatable({},{__index = function(self,k) return rawget(_M,k) end,__newindex=_M})
this.Tag =Tag
this.NTag = 'OF'

local outfitter_dbg_tosv = SERVER and CreateConVar("outfitter_dbg_tosv","0", FCVAR_NONE, "Send debug messages to server console") or CreateClientConVar("outfitter_dbg_tosv","0",false,false, "Send debug messages to server console")
local outfitter_dbg = SERVER and CreateConVar("outfitter_dbg","1", FCVAR_NONE, "Print debug info to console") or CreateClientConVar("outfitter_dbg","0",true,false, "Print debug info to console")
_M.outfitter_dbg = outfitter_dbg

function isdbg(n)
	return outfitter_dbg:GetInt()>(n or 0)
end

function dbg(...)
	if isdbg() then
		Msg"[Outfitter] "
		if outfitter_dbg_tosv:GetBool() then
			if easylua then
				easylua.Print(...)
			else
				ErrorNoHalt(...)
			end
		else
			print(...)
		end
	end
end

function dbgn(n,...)
	if isdbg(n) then
		return dbg(...)
	end
end

function dbge(...)
	return dbgelvl(2,...)
end

local redcolor = Color(255, 0, 0)
function dbgelvl(lvl,...)
	--if not outfitter_dbg:GetBool() then return end
	local caller = debug.getinfo((lvl or 1)) or {}
	local src = caller.source or "?"
	src=src:gsub(".*/lua/","/")
	local t = {'[OF ERROR]',src..':'..(caller.currentline or -1)..':' }
	for i=1,select('#',...) do
		local v=select(i,...)
		v=tostring(v) or "no value"
		t[#t+1]=v
	end
	local traceback = debug.traceback
	if outfitter_dbg_tosv:GetBool() or OUTFITTER_DEBUG_VERBOSE then
		ErrorNoHalt(traceback(table.concat(t,' '), (lvl or 1))..'\n')
	else
		MsgC(redcolor, traceback(table.concat(t,' '), (lvl or 1))..'\n')
	end
end


local S=SERVER
local C=CLIENT
local function inc(str)
	return function(m)
		local path = Tag..'/'..str..'.lua'

		if S and (m=='sh' or m=='cl') then
			AddCSLuaFile(path)
		end

		if m == 'sh'
			or (S and m=='sv')
			or (C and m=='cl')
		then
			return include(path)
		end
	end
end

_M.json = inc 'json'		'sh'

inc 'cl_util'	'cl'
inc 'gma'		'sh'
inc 'cl_hacks'	'cl'
inc 'sh'		'sh'
inc 'sv'		'sv'
inc 'cows'		'cl'
inc 'cl'		'cl'
inc 'ui'		'cl'

inc 'gui_about'	'cl'
inc 'gui_ofworkshopicon'	'cl'
inc 'gui_workshop'	'cl'
inc 'gui_bodygroups'		'cl'
inc 'gui'		'cl'
inc 'gui_legacy'	'cl'

inc 'net'		'sh'

inc 'api'		'cl'
inc 'status'	'sh'

inc 'cl_hud'	'cl'

gma.rebuild_nolua_cache_purge(function(path)
	dbgn(4,"Attempting cleaning cache: "..tostring(path))
end)

local Tag = 'outfitter'
local NTag = 'OF'

-- The pre-2026 Outfitter window, kept as an alternative to gui.lua.
-- Select it with: outfitter_gui_legacy 1
-- Shares gui.lua's dependency review dialog and CEF check, and ui.lua's state and history.

module(Tag, package.seeall)

local LegacyPanel, LegacyRefresh, LegacyOpen, LegacyChooseMDL, LegacyCheckTransmit

------------------------------------------------------------
-- bodygroup and skin editor (radio buttons)
------------------------------------------------------------
local RADIO_FONT = "BudgetLabel"

local CCHECKED = Color(111, 255, 111, 255)
local CSTROKE  = Color(200, 200, 200, 255)
local CBGON    = Color(55, 55, 55, 255)
local CBGSEL   = Color(70, 100, 70, 255)

local function text_height(s, width)
	surface.SetFont(RADIO_FONT)
	local _, fh = surface.GetTextSize("Ay")
	if fh <= 0 then fh = 13 end
	if width <= 10 then width = 100 end
	local lines = 0
	for _, para in ipairs(string.Explode("\n", s or "")) do
		local lw, count = 0, 1
		local first = true
		for _, word in ipairs(string.Explode(" ", para)) do
			local ww = surface.GetTextSize(word)
			local sp = surface.GetTextSize(" ")
			if not first and lw + ww + sp > width then
				count = count + 1
				lw = ww
			else
				lw = lw + ww + sp
			end
			first = false
		end
		lines = lines + count
	end
	return lines * fh
end

local PANEL = {}
function PANEL:Init()
	self.checked = false
	self:SetCursor("hand")
	self:SetTall(20)
	self.lbl = vgui.Create("DLabel", self, "radio label")
	self.lbl:Dock(FILL)
	self.lbl:DockMargin(18, 1, 4, 1)
	self.lbl:SetFont(RADIO_FONT)
	self.lbl:SetWrap(true)
end

function PANEL:SetDescription(s)
	self.d = s or ""
	self.lbl:SetText(self.d)
	self:SetTooltip(self.d)
end

function PANEL:SetChecked(checked)
	self.checked = checked
end

function PANEL:OnMousePressed(mc)
	if mc ~= MOUSE_LEFT then return end
	surface.PlaySound("ui/buttonclick.wav")
	self:GetParent():SetChecked(self.n)
end

function PANEL:PerformLayout(w, h)
	self.lbl:SetSize(w, h)
end

function PANEL:Paint(w, h)
	draw.RoundedBox(3, 0, 0, w, h, self.checked and CBGSEL or CBGON)
	if self.checked then
		surface.SetDrawColor(CCHECKED)
		surface.DrawRect(2, 2, 8, 8)
	end
end
local radiobtn = vgui.RegisterTable(PANEL, "EditablePanel")





local PANEL = {}
function PANEL:Init()
	self.radios = self.radios or {}
end

function PANEL:OnSelected(n, pnl)
end

function PANEL:SetText(t)
	if not self.header then
		self.header = vgui.Create("DLabel", self, "group header")
		self.header:Dock(TOP)
		self.header:DockMargin(2, 4, 2, 2)
		self.header:SetFont(RADIO_FONT)
		self.header:SetWrap(true)
		self.header:SetAutoStretchVertical(true)
	end
	self.header:SetText(t)
	self:InvalidateLayout()
end

function PANEL:AddOption(description, letter)
	self.n = (self.n or 0) + 1
	local n = self.n

	local pnl = vgui.CreateFromTable(radiobtn, self, 'radiolist')
	pnl.n = n
	pnl:SetDescription(description == "" and "disable" or description)
	pnl:Dock(TOP)
	pnl:DockMargin(2, 1, 2, 1)

	self.radios = self.radios or {}
	self.radios[n] = pnl
	return n, pnl
end

-- silent: only show n as checked (initial state), don't fire OnSelected
function PANEL:SetChecked(n, silent)
	for k, v in next, self.radios do
		v:SetChecked(k == n)
	end
	if silent then return end
	self:OnSelected(n)
end

function PANEL:PerformLayout(w, h)
	local t = 0
	if IsValid(self.header) then
		self.header:SetWide(w)
		t = t + self.header:GetTall() + 6
	end
	for k, v in next, self.radios do
		v:SetTall(math.max(20, text_height(v.d, w) + 4))
		t = t + v:GetTall() + 2
	end
	self:SetTall(t)
end

vgui.Register('OFLegacyRadioButton', PANEL, "EditablePanel")

local PrettyName = function(name)
	name = name and name:gsub("%.smd$", "") or ""
	name = name:gsub("([a-z0-9])([A-Z])([a-z])",
		function(q, a, b)
			return q .. ' ' .. a:lower() .. b
		end)
	name = name:gsub("[_%.%-]", " ")
	name = name:gsub("(%s)%s*", "%1")
	return name
end






local PANEL = {}
function PANEL:Init()
end

function PANEL:Think()
end

function PANEL:Clear()
	for k, v in next, self:GetChildren() do v:Remove() end
end

function PANEL:Refresh()
	self:Clear()
	dbg("self.model")
	local a = mdlinspect.Open(self.model)
	a:ParseHeader()
	local parts = a:BodyPartsEx()
	self.parts = parts

	self.skins = a:ParseSkins()

	self:CreatePanels()
	self:InvalidateLayout()
end

function PANEL:UpdateBG()
	local t = {}
	for k, v in next, self.parts do
		if v.n then
			t[#t + 1] = ("%s=%s"):format(v.name, v.n)
		end
	end

	RunConsoleCommand("outfitter_bodygroups_set", table.concat(t, ","))
end

function PANEL:OnSelected(part, n)
	part.n = n
	self:UpdateBG()
end

function PANEL:CreatePanels()
	local pl = LocalPlayer()
	local on_model = pl:GetModel() == self.model

	-- skin (option n is skin n - 1)
	local r = self:Add("OFLegacyRadioButton")
	r.OnSelected = function(r, n)
		local setskin_id = n - 1
		RunConsoleCommand("outfitter_skin_set", tostring(setskin_id))
		LocalPlayer().outfitter_skin = setskin_id
	end

	r:SetText("#outfitter_skin")
	r:Dock(TOP)
	r:SizeToContents()

	for id, skindata in pairs(self.skins) do
		r:AddOption(skindata[1][1], tostring(id - 1))
	end

	local skin = on_model and pl:GetSkin() or (pl.outfitter_skin or 0)
	r:SetChecked(skin + 1, true)

	local divider = self:Add("EditablePanel")
	divider:SetSize(1, 16)
	divider:Dock(TOP)
	-- bodygroups
	local activeBodyGroups = LocalPlayer().outfitter_bodygroups or {}

	for k, part in next, self.parts do
		if #part.models < 2 then continue end

		local r = self:Add("OFLegacyRadioButton")
		r.OnSelected = function(r, n) self:OnSelected(part, n - 1) end

		r:SetText(PrettyName(part.name))
		r:Dock(TOP)

		local n = 0
		for k, partmdl in next, part.models do
			local name = PrettyName(partmdl.name)
			if name ~= "" then
				n = n + 1
			end
			local n, pnl = r:AddOption(name == "" and "disable" or name, name == "" and "" or n)
		end

		-- show what is actually worn (autowear only restores the bodygroup data, not activeBodyGroups)
		local current = on_model and pl:GetBodygroup(k - 1) or (activeBodyGroups[part.name] or 0)
		r:SetChecked(current + 1, true)
	end
end

function PANEL:SetModel(mdl)
	self.model = mdl
	if not mdl then return end
	self:Refresh()
end

function PANEL:PerformLayout()
	self:SizeToChildren(false, true)
end

local legacy_bodygroups_factor = vgui.RegisterTable(PANEL, "EditablePanel")

------------------------------------------------------------
-- main window
------------------------------------------------------------

local PANEL = {}
function PANEL:Init()
	local leftscroll = self:Add('DScrollPanel', 'settings')
	leftscroll:Dock(LEFT)
	leftscroll:SetWidth(377)
	leftscroll:SetHeight(300)
	leftscroll:DockMargin(4, 1, 24, 0)
	leftscroll:SetPaintBackground(false)

	local functions = leftscroll:Add('DPanel', 'settings')
	functions:Dock(TOP)
	functions:SetHeight(560)
	functions:SetPaintBackground(false)

	local function Add(itm, b)
		local c = vgui.Create(itm, functions, b)
		--settingslist:AddItem(c)
		c:Dock(BOTTOM)
		return c
	end

	do
		local b = functions:Add('DButton', 'choose button')
		self.btn_choose = b

		b:Dock(TOP)
		b:SetText("#open_workshop")
		b:SetTooltip [[#outfitter_choosemdl]]

		b.DoClick = function()
			self:GetParent():Hide()
			GUIWantChangeModel(nil, true)
		end
		b:DockMargin(0, 4, 1, 8)
		b:SetImage 'icon16/folder_user.png'
		b.PaintOver = function(b, w, h)
			if not next(self.mdllist:GetLines()) then
				b:NoClipping(false)
				surface.SetDrawColor(140, 255, 140, 255 * .5 + 255 * .3 * math.sin(RealTime() * 4))

				surface.DrawOutlinedRect(-1, -1, w + 2, h + 2)
				surface.DrawOutlinedRect(0, 0, w, h)
				b:NoClipping(true)
			end
		end
	end
	do
		local wrap = functions:Add('EditablePanel', 'url wrap')
		wrap:Dock(TOP)
		wrap:DockMargin(0, 4, 1, 8)
		wrap:SetTall(28)

		local b = wrap:Add('DTextEntry', 'url input')
		self.input_mdlsource = b

		b:Dock(FILL)
		b:SetText("")
		b:SetPlaceholderText("https://steamcommunity.com/sharedfiles/filedetails/?id=1234")

		local function SubmitURL(url, hidegui)
			if url == "puze" then
				url = "https://g2cf.metastruct.net/delme/puze.gma"
			end
			local wsid = UrlToWorkshopID(url, true)
			dbg("GUI", "UrlToWorkshopID", url, wsid)
			if wsid then
				surface.PlaySound "npc/vort/claw_swing1.wav"
				UIChoseWorkshop(wsid, true, true)
				hidegui()
			else
				if IsHTTPURL(url) then
					if CheckOwnHTTPURL(url) then
						hidegui()
						UIChoseHTTPGMA(url, true)
					end
				else
					dbg("Not HTTP URL", url)
					surface.PlaySound "common/warning.wav"
				end
			end
		end

		b.OnEnter = function()
			local url = b:GetValue():Trim()
			local hidegui = function() self:GetParent():Hide() end
			local submit = function()
				SubmitURL(url, hidegui)
			end
			if UrlToWorkshopID(url, true) or IsDirectGMAURL(url) then
				return submit()
			end
			if not GetConVar(Tag .. "_debug_cefcheck"):GetBool() then
				return submit()
			end
			CheckCEFCodec(function(codec_ok)
				if codec_ok then
					submit()
				else
					dbg("CEF codec not installed, opening URL in Steam overlay", url)
					gui.OpenURL(url, true)
				end
			end)
		end
	end

	local l = functions:Add("DLabel", 'chosen')
	self.lbl_chosen = l
	l:Dock(TOP)
	l:DockMargin(1, 1, 1, 1)
	l:SetWrap(true)
	l:SetTooltip [[#outfitter_ws_title]]
	l:SetText("#outfitter_choose_ws")
	l:SetTall(44)
	l:SetFont "BudgetLabel"

	local dependencies = functions:Add("DButton", 'dependencies')
	self.btn_dependencies = dependencies
	dependencies:Dock(TOP)
	dependencies:DockMargin(0, 1, 1, 4)
	dependencies:SetText("#outfitter_deps")
	dependencies:SetImage("icon16/bricks.png")
	dependencies:SetTooltip("#outfitter_review_deps")
	dependencies:SetVisible(false)
	dependencies.DoClick = function()
		local wsid = UIGetWSID()
		if not wsid then return end

		co(function()
			local dependency_manifest, err = coUIReviewDependencies(wsid, UIGetDependencyManifest())
			if dependency_manifest == false then return end
			if not dependency_manifest then
				return UIError("Dependency review failed: " .. tostring(err))
			end

			UIApplyDependencyManifest(dependency_manifest)
			LegacyRefresh()
		end)
	end



	local mdllist = functions:Add("DListView", 'modelname')
	mdllist:SetMultiSelect(false)
	mdllist:AddColumn("#gameui_playermodel")
	self.mdllist = mdllist
	mdllist:SetTooltip [[#outfitter_choose_of]]
	mdllist:DockMargin(0, 5, 0, 0)
	mdllist:Dock(TOP)
	mdllist:SetTall(200)
	mdllist.OnRowSelected = function(mdllist, n, itm)
		local ret = LegacyChooseMDL(n)
		if not ret then
			surface.PlaySound "common/warning.wav"
		end
	end

	mdllist.PaintOver = function(b, w, h)
		if next(mdllist:GetLines()) and not mdllist:GetSelectedLine() then
			mdllist:NoClipping(false)
			surface.SetDrawColor(255, 66, 22, 255 * .5 + 255 * .3 * math.sin(RealTime() * 4))

			surface.DrawOutlinedRect(-1, -1, w + 1, h + 1)
			surface.DrawOutlinedRect(0, 0, w, h)
			mdllist:NoClipping(true)
		end
	end

	local sheet = self:Add("DPropertySheet")
	self.sheet = sheet
	sheet:Dock(FILL)

	local mdlhistpanel = self:Add("EditablePanel")
	self.mdlhistpanel = mdlhistpanel
	sheet:AddSheet("#servers_history", mdlhistpanel, "icon16/user.png")
	local settingswrap = self:Add("DPanel")
	settingswrap:DockPadding(4, 4, 4, 4)
	local settingspnl = settingswrap:Add("DScrollPanel")
	self.settingspnl = settingspnl
	settingspnl:Dock(FILL)
	sheet:AddSheet("#spawnmenu.utilities.settings", settingswrap, "icon16/cog.png")
	local blocklistPanel = self:Add("DPanel")
	self.blocklistPanel = blocklistPanel
	sheet:AddSheet("#Blocklist", blocklistPanel, "icon16/stop.png")
	local infopanel = self:Add("EditablePanel")
	self.infopanel = infopanel
	infopanel.Think = function()
		infopanel.Think = function() end

		local p = vgui.CreateFromTable(about_factory, infopanel)
		self.aboutpnl = p
		--print"create about"
		infopanel.aboutpnl = p
		p:Dock(FILL)
	end
	infopanel:Dock(FILL)
	sheet:AddSheet("#information", infopanel, "icon16/information.png")

	local function AddS(itm, b)
		local c = vgui.Create(itm, settingspnl, b)
		--settingslist:AddItem(c)
		c:Dock(TOP)
		if c.Label then
			c.Label:SetDark(true)
		end
		return c
	end




	----------------------------------------------------


	blocklistPanel:DockPadding(2, 1, 2, 1)


	local txt = blocklistPanel:Add('DLabel', 'infomsg')
	txt:Dock(TOP)
	txt:SetText "#outfitter_titlebl"
	txt:SetWrap(true)



	local check = blocklistPanel:Add("DCheckBoxLabel", 'nsfwtoggle')
	check:SetConVar("nsfw")
	check:SetText("#outfitter_allownsfw")
	check:SizeToContents()
	check:SetTooltip [[#outfitter_allownsfwtip]]
	if check.Label then check.Label:SetDark(true) end
	check:DockMargin(1, 0, 1, 1)
	check:Dock(TOP)

	local TextEntry = blocklistPanel:Add("DTextEntry", "blocklist")
	TextEntry:SetSize(100, 200)
	TextEntry:Dock(FILL)
	TextEntry:SetValue(table.concat(GetTitleBlocklist(), "\n"))
	TextEntry:SetMultiline(true)
	TextEntry:SetVerticalScrollbarEnabled(true)
	TextEntry:SetAllowNonAsciiCharacters(true)
	TextEntry:SetEditable(true)
	TextEntry:SetTooltip "#outfitter_title_blacklist"
	TextEntry:SetPlaceholderText "#outfitter_title_blacklist"
	function TextEntry.OnLoseFocus()
		SetTitleBlocklist(TextEntry:GetValue())
		TextEntry:SetValue(table.concat(GetTitleBlocklist(), "\n"))
	end
	----------------------------------------------------

	mdlhistpanel:DockPadding(2, 1, 2, 1)

	local function hr()
		local b = AddS('EditablePanel')
		b:SetTall(2)
		b:DockMargin(1, 24, 1, 2)
		b.Paint = function(b, w, h)
			surface.SetDrawColor(240, 240, 240, 200)
			surface.DrawRect(0, 0, w, h)
		end
		local hr_line1 = b
	end

	local scroll = mdlhistpanel:Add("DScrollPanel", 'mdlhistscroll')
	scroll:Dock(FILL)
	local mdlhist = scroll:Add("DIconLayout", 'mdlhist')
	mdlhist:DockMargin(4, 4, 4, 4)
	--mdlhist:SetMultiSelect( false )
	--mdlhist:AddColumn( "#name" )
	--mdlhist:AddColumn( "#gameui_playermodel" )
	self.mdlhist = mdlhist


	mdlhist:Dock(FILL)
	mdlhist.OnRowSelected = function(mdlhist, n, itm)
		local dat = UIGetHistory()[n]
		if not dat then return end
		if not self:WantOutfitMDL(unpack(dat)) then
			surface.PlaySound "common/warning.wav"
		end
	end

	function mdlhist:Clear()
		local chld = self:GetChildren()
		for k, v in pairs(chld) do
			v:Remove()
		end
	end

	local b = mdlhistpanel:Add('DButton', 'choose button')
	self.btn_clearhist = b

	b:Dock(BOTTOM)

	b:SetText("#gameui_clearbutton")
	b.DoClick = function()
		UIClearHistory()
	end
	b:DockMargin(0, 5, 0, 0)
	b:SetImage 'icon16/bin.png'



	local check = AddS("DCheckBoxLabel")
	check:SetConVar(Tag .. "_enabled")
	check:SetText("#gameui_enabled")
	check:SizeToContents()
	check:SetTooltip [[#outfitter_on_tip]]
	check:DockMargin(1, 0, 1, 1)
	local btn_en = check

	local check = AddS("DCheckBoxLabel")
	check:SetConVar(Tag .. "_friendsonly")
	check:SetText("#outfitter_friendsonly")
	check:SetTooltip [[#outfitter_friendsonlytip]]
	check:SizeToContents()

	check:DockMargin(1, 4, 1, 1)
	local d_5 = check

	hr()

	local slider = AddS("DNumSlider")
	slider:SetText("#outfitter_dldistance")
	slider:SizeToContents()
	slider:DockPadding(0, 16, 0, 0)
	slider.Label:Dock(TOP)
	slider.Label:DockMargin(0, -16, 0, 0)
	slider:SetTooltip [[#outfitter_dldistancetip]]

	slider:DockMargin(1, 12, 1, 1)
	slider:SetMin(0)
	slider:SetMax(5000)
	slider:SetDecimals(0)
	slider:SetConVar(Tag .. '_distance')
	local sld_dist = slider

	local c = AddS("DComboBox")
	c:SetSize(100, 20)
	c:SetTooltip [[#outfitter_distmode]]
	--c.SetValue = function(c,val)
	--	local setv = val==0 and 2 or val==1 and 3 or 1
	--	dbgn(2,"ChooseDistanceModeCtrl",val,'->',setv)
	--	c:ChooseOptionID(setv)
	--end
	local distance_mode
	c.OnSelect = function(c, val)
		distance_mode = distance_mode or GetConVar(Tag .. '_distance_mode')
		local choose = val == 1 and -1 or val == 2 and 0 or 1
		dbgn(2, "ChooseDistanceMode", val, '->', choose)
		distance_mode:SetInt(choose)
	end
	c:AddChoice("#outfitter_def", '-1')
	c:AddChoice("#outfitter_sao", '0')
	c:AddChoice("#outfitter_noo", '1')

	c:SetConVar(Tag .. '_distance_mode')
	local d_4 = c
	c:DockMargin(0, 12, 0, 0)


	hr()

	local slider = AddS("DNumSlider")
	slider:SetText("#outfitter_maxdlsize")
	slider:SizeToContents()
	slider:DockPadding(0, 16, 0, 0)
	slider.Label:Dock(TOP)
	slider.Label:DockMargin(0, -16, 0, 0)

	slider:SetTooltip [[#outfitter_maxdlsizetip]]

	slider:DockMargin(1, 4, 1, 1)
	slider:SetMin(0)
	slider:SetMax(256)
	slider:SetDecimals(0)
	slider:SetConVar(Tag .. '_maxsize')
	local sld_dl = slider

	local hint = AddS("DLabel")
	hint:SetText(OutfitDefaultMaxSizeText())
	hint:SetDark(true)
	hint:SizeToContents()
	hint:DockMargin(1, 2, 1, 1)

	local check = AddS("DCheckBoxLabel")
	check:SetConVar(Tag .. "_allow_dependencies")
	check:SetText("#outfitter_allow_wsdeps")
	check:SizeToContents()
	check:SetTooltip [[#outfitter_allow_wsdepstip]]
	check:DockMargin(1, 12, 1, 1)

	--TODO
	--local check = functions:Add( "DCheckBoxLabel" )
	-- 	check:SetConVar(Tag.."_ask")
	--	check:SetText( "Ask mode")
	--	check:SizeToContents()
	--	check:Dock(TOP)
	--	check:DockMargin(1,4,1,1)


	hr()

	local check = AddS("DCheckBoxLabel")
	check:SetConVar(Tag .. "_hands")
	check:SetText("#outfitter_guesschands")
	check:SetTooltip [[#outfitter_guesschandstip]]
	check:SizeToContents()

	check:DockMargin(1, 4, 1, 1)
	local d_6 = check

	local check = AddS("DCheckBoxLabel")
	check:SetConVar(Tag .. "_sounds")
	check:SetText("#outfitter_uisfx")
	check:SetTooltip [[#outfitter_uisfxtip]]
	check:SizeToContents()

	check:DockMargin(1, 4, 1, 1)
	local d_7 = check

	local check = AddS("DCheckBoxLabel")
	check:SetConVar(Tag .. "_gui_legacy")
	check:SetText("#outfitter_gui_legacy")
	check:SetTooltip [[#outfitter_gui_legacytip]]
	check:SizeToContents()
	check:DockMargin(1, 4, 1, 1)

	local check = AddS("DCheckBoxLabel")
	check:SetConVar(Tag .. "_gui_focusdim")
	check:SetText("#outfitter_dimgui")
	check:SetTooltip [[#outfitter_dimguitip]]
	check:SizeToContents()
	check:DockMargin(1, 4, 1, 1)

	hr()
	local label = AddS("DLabel")
	label:SetText("#outfitter_httpwarn_title")
	label:SetDark(true)
	label:SizeToContents()
	label:DockMargin(1, 4, 1, 1)

	local combo = AddS("DComboBox")
	SetupHTTPModeCombo(combo)
	combo:DockMargin(1, 1, 1, 1)

	local check = AddS("DCheckBoxLabel")
	check:SetConVar(Tag .. "_allow_unsafe_http")
	check:SetText("#outfitter_untrustedurl")
	check:SetTooltip [[#outfitter_untrustedurltip]]
	check:SizeToContents()

	check:DockMargin(1, 4, 1, 1)

	local check = AddS("DButton")
	check:SetText("#outfitter_compress")
	check:SetTooltip("#outfitter_compresstip")
	check:SetImage 'icon16/compress.png'
	check:DockMargin(1, 4, 1, 1)
	check.DoClick = UIOpenCompressMenu

	hr()

	local debug = AddS("DCheckBoxLabel")
	debug:SetConVar(Tag .. "_dbg")
	debug:SetText("#debug")
	debug:SetTooltip [[#outfitter_debugtip]]
	debug:SizeToContents()

	debug:DockMargin(1, 14, 1, 1)
	local d_3 = debug

	local check = AddS("DCheckBoxLabel")
	check:SetConVar(Tag .. "_unsafe")
	check:SetText("#outfitter_unsafe")
	check:SizeToContents()

	check:SetTooltip [[#outfitter_removesafetychecks]]
	check:DockMargin(1, 4, 1, 1)
	local d_1 = check
	local check = AddS("DCheckBoxLabel")
	check:SetConVar(Tag .. "_failsafe")
	check:SetText("#outfitter_failsafe")
	check:SizeToContents()
	check:SetTooltip [[#outfitter_failsafetip]]

	check:DockMargin(1, 4, 1, 1)
	local d_2 = check

	local check = AddS("DCheckBoxLabel")
	check:SetConVar(Tag .. "_use_autoblacklist")
	check:SetText("#outfitter_autoblock")
	check:SizeToContents()
	check:SetTooltip [[#outfitter_autoblocktip]]
	check:DockMargin(1, 4, 1, 1)
	local d_2 = check

	hr()
	local check = AddS("DCheckBoxLabel")
	check:SetConVar(Tag .. "_animfix_oldmethod")
	check:SetText("#outfitter_legacy")
	check:SizeToContents()
	check:SetTooltip [[#outfitter_legacytip]]

	check:DockMargin(1, 4, 1, 1)

	local check = AddS("DCheckBoxLabel")
	check:SetConVar(Tag .. "_download_notifications")
	check:SetText("#outfitter_dlnotif")
	check:SizeToContents()
	check:SetTooltip [[#outfitter_dlnotiftip]]

	check:DockMargin(1, 4, 1, 1)

	local check = AddS("DCheckBoxLabel")
	check:SetConVar(Tag .. "_info_hud")
	check:SetText("#outfitter_ofitinfocontext")
	check:SizeToContents()
	check:SetTooltip [[#outfitter_ofitinfocontexttip]]

	check:DockMargin(1, 4, 1, 1)

	local check = AddS("DButton")
	check:SetText("#outfitter_clrmdlblacklist")
	check:DockMargin(1, 4, 1, 1)
	check.DoClick = function()
		RunConsoleCommand "outfitter_blacklist_clear"
	end
	check:SetImage 'icon16/tag_blue_delete.png'

	local check = AddS("DButton")
	check:SetText("#outfitter_fixfullupdate")
	check:DockMargin(1, 4, 1, 1)
	check.DoClick = function()
		Fullupdate()
	end
	check:SetImage 'icon16/transmit_error.png'

	local check = AddS("DButton")
	check:SetText("#outfitter_fixlplyanim")
	check:DockMargin(1, 4, 1, 1)
	check.DoClick = function()
		FixLocalPlayerAnimations(true)
	end
	check:SetImage 'icon16/transmit_error.png'



	--local b = Add('EditablePanel')
	--b:SetTall(1)
	--b:DockMargin(-4,24,-4,1)
	--b.Paint = function(b,w,h)
	--	surface.SetDrawColor(240,240,240,200)
	--	surface.DrawRect(0,0,w,h)
	--end
	--local hr_line1 = b

	--------------------------------------------------



	-- second layer
	local cont = functions:Add('EditablePanel', 'container')
	cont:SetTall(24)
	cont:Dock(TOP)

	local b = cont:Add('DButton', 'Autowear button')
	self.btn_autowear = b
	b:SetTooltip [[#outfitter_autoweartip]]
	b:SetText("#makepersistent")
	b:Dock(FILL)
	b:SizeToContents()
	b.DoClick = function()
		local m = DermaMenu()
		m:AddOption("#makepersistent", function()
			SetAutowear()
		end):SetIcon 'icon16/vcard_edit.png'
		local saved = GetAutowear()
		local opt = m:AddOption("#outfitter_loadsaved", function()
			if co.make() then return end
			coDoAutowear()
		end)
		opt:SetIcon 'icon16/transmit_go.png'
		opt:SetEnabled(saved and true or false)
		opt:SetTooltip(saved and L("outfitter_loadsavedtip", MDLToUI(saved.mdl)) or L"outfitter_loadsavednone")
		m:Open()
	end
	b:SetImage 'icon16/disk.png'


	--------------------------------------------------


	local cont = functions:Add('EditablePanel', 'container')
	cont:SetTall(32)
	cont:Dock(TOP)

	local b = cont:Add('DButton', 'Send button')
	self.btn_send = b
	b:Dock(LEFT)
	b:SetText("#gameui_submit")
	b:SetTooltip [[#outfitter_broadcastof]]
	b.DoClick = function()
		UIBroadcastMyOutfit()
		b._set_enabled = false
		self:GetParent():Hide()
	end
	b:SetImage 'icon16/transmit.png'
	b.PerformLayout = function(b, w, h)
		DButton.PerformLayout(b, w, h)
		b:SetWide(b:GetParent():GetWide() * .5)
	end
	self.btnSendOutfit = b
	function b.SetEnabled2(b, v)
		b:SetDisabled(not v)
		b._set_enabled = v
	end

	b.PaintOver = function(b, w, h)
		if b._set_enabled then
			if UIGetChosenMDL() and UIGetMDLList() and LocalPlayer().latest_want ~= UIGetMDLList()[UIGetChosenMDL()] then
				surface.SetDrawColor(55, 240, 55, 40 + 25 * math.sin(RealTime() * 7) ^ 2)
				surface.DrawRect(1, 1, w - 2, h - 2)
			end
		end
	end



	local b = cont:Add('DButton', 'Clear button')
	self.btn_clear = b
	b:SetTooltip [[#outfitter_remoutfit]]
	b:SetText("#gameui_cancel")
	b:Dock(FILL)
	b:SizeToContents()
	b.DoClick = function()
		UICancelAll()
		self:DoRefresh(trychoose_mdl)
		--self:GetParent():Hide()
	end
	b:SetImage 'icon16/cancel.png'

	local b = functions:Add('DButton', 'thirdperson')
	b:SetText("#tool.camera.name")
	b:SetTooltip [[#outfitter_thirdptip]]
	b:Dock(TOP)
	b:DockMargin(16, 2, 16, 1)
	b.DoClick = function() ToggleThirdperson() end
	b:SetImage 'icon16/find.png'

	-- bodygroup and skin editor, only usable once an outfit is submitted
	self.bg_edit_disabled = vgui.Create('DLabel', functions, 'bodygroups disabled label')
	self.bg_edit_disabled:Dock(TOP)
	self.bg_edit_disabled:DockMargin(4, 8, 4, 4)
	self.bg_edit_disabled:SetText("#outfitter_submitfirst")
	self.bg_edit_disabled:SetFont("DermaDefaultBold")
	self.bg_edit_disabled:SetWrap(true)
	self.bg_edit_disabled:SetAutoStretchVertical(true)

	self.bg_edit = vgui.CreateFromTable(legacy_bodygroups_factor, functions, 'bodygroups editor')
	self.bg_edit:Dock(TOP)
	self.bg_edit:DockMargin(0, 4, 0, 0)

	function self:RefreshBGE()
		local data = api and api.get_player_networked_data(LocalPlayer())
		local mdl = data and data.mdl
		if mdl and (file.Exists(mdl, 'workshop') or file.Exists(mdl, 'GAME')) then
			self.bg_edit_disabled:SetVisible(false)
			self.bg_edit:SetVisible(true)
			if self.bg_edit.model ~= mdl or #self.bg_edit:GetChildren() == 0 then
				local ok, err = pcall(self.bg_edit.SetModel, self.bg_edit, mdl)
				if not ok then
					dbgelvl(3, err)
					self.bg_edit:Clear()
					self.bg_edit:SetVisible(false)
					self.bg_edit_disabled:SetVisible(true)
				end
			end
		else
			self.bg_edit:SetVisible(false)
			self.bg_edit:Clear()
			self.bg_edit_disabled:SetVisible(true)
		end
	end

	local div = self:Add "DHorizontalDivider"
	div:Dock(FILL)

	leftscroll:Dock(NODOCK)
	sheet:Dock(NODOCK)
	div:SetCookieName(Tag)
	div:SetLeft(leftscroll)
	div:SetRight(sheet)
	div:SetDividerWidth(4) --set the divider width. DEF: 8
	div:SetLeftMin(150)   --set the minimun width of left side
	div:SetRightMin(0)
	div:SetLeftWidth(377)

	function functions.PerformLayout(functions, w, h)
		DPanel.PerformLayout(functions, w, h)
		local t = 0
		for k, v in next, functions:GetChildren() do
			local a, b = v:GetDockMargin()
			t = t + v:GetTall() + a + b
		end
		if t ~= functions:GetTall() then
			functions:SetTall(t)
		end
	end
	functions:InvalidateLayout()

	--------------------------------------------------
end

local gui_readytosend = false
local wanting = false
local want_wsid
local want_mdl
function PANEL:WantOutfitMDL(wsid, mdl, title)
	dbg("WantOutfitMDL", wanting and "ALREADY WANTING" or "", wsid, mdl, title)
	if wanting and want_wsid == wsid then
		want_mdl = mdl
	end

	if wanting then return false end
	want_wsid = wsid
	want_mdl = mdl

	local worker = co(function()
		if wanting then return end
		wanting = true
		self:GetParent():Hide()
		dbg("WantOutfitMDL", wanting and "ALREADY WANTING" or "", wsid, mdl, title)
		local ok, err = xpcall(UIChoseWorkshop, debug.traceback, wsid, false, true)
		if not ok then
			ErrorNoHalt(err .. '\n')
			wanting = false
			return
		end
		LegacyOpen(nil, want_mdl)
		wanting = false
	end)

	return worker
end

function PANEL:WSChoose()
	self:Hide()
	if self.chosen_id then
		surface.PlaySound "npc/vort/claw_swing1.wav"
		UIChoseWorkshop(self.chosen_id, false, true)
	end
end

local want_n
local choosing
function LegacyChooseMDL(n)
	dbg("GUIChooseMDL", n, choosing and "already choosing, changing" or "", want_n)
	want_n = n

	if choosing then return false end
	local mdllist = UIGetMDLList()
	local mdl = mdllist and mdllist[n]
	if not mdl then return false end

	co(function()
		if choosing then return end
		choosing = true
		UIChangeModelToID(n)
		if n ~= want_n and want_n then
			dbg("CHANGE WANT OT", want_n)
			UIChangeModelToID(want_n, true)
		end
		dbg("GUIChooseMDL", "FINISH", n)
		want_n = nil
		choosing = false
		LegacyCheckTransmit()
	end)
	return mdl
end

function LegacyCheckTransmit()
	local gui = LegacyPanel()
	if not gui then return end
	local self = gui.content
	if not self then return end

	local cansend = UIGetChosenMDL() and UIGetDownloadInfoX() and UIGetMDLList()
	self.btnSendOutfit:SetEnabled2(cansend)
	self:RefreshDependencyButton()
end

function PANEL:RefreshDependencyButton()
	local button = self.btn_dependencies
	if not button then return end

	local wsid = UIGetWSID()
	local visible = tonumber(wsid) ~= nil and ShouldMountChildren()
	self.dependency_button_request = (self.dependency_button_request or 0) + 1

	button:SetVisible(visible)
	button:SetEnabled(false)

	if not visible then return end

	if not UIGetChosenMDL() then
		button:SetTooltip("#outfitter_depscho")
		return
	end

	button:SetTooltip("#outfitter_depscheck")

	local request = self.dependency_button_request
	co(function()
		local graph, err = coResolveWSDependencies(wsid)
		if not self:IsValid() or not button:IsValid() then return end
		if request ~= self.dependency_button_request or wsid ~= UIGetWSID() then return end

		local has_dependencies = graph and graph.count > 0
		button:SetEnabled(has_dependencies)
		button:SetTooltip(has_dependencies and "#outfitter_review_deps" or
			(graph and "#outfitter_deps_none" or L("outfitter_deps_readfail", err)))
	end)
end

function PANEL:DoRefresh(trychoose_mdl)
	dbg("doRefresh", trychoose_mdl)
	self.mdllist:Clear()
	self:RefreshBGE()
	self.mdlhist:Clear()

	self.lbl_chosen:SetText("#outfitter_slctwsaddon")

	local wsid = UIGetWSID()

	co(function()
		self.lbl_chosen:SetText("-")

		if wsid and tonumber(wsid) then
			self.lbl_chosen:SetText("#outfitter_loadinginfo")
			local info = co_steamworks_FileInfo(wsid)
			if not self:IsValid() then return end
			if not self.lbl_chosen:IsValid() then return end

			if wsid ~= UIGetWSID() then
				return
			end
			if not info or not info.title then
				self.lbl_chosen:SetText("-")
			else
				local str = ("%s (%s)"):format(info.title, string.NiceSize(info.size or 0))
				self.lbl_chosen:SetText(str)
			end
		elseif wsid and wsid:find("http") then -- it's a gma download
			local ok, body, len, hdrs, code = co_head(wsid)
			if ok then
				self.lbl_chosen:SetText("#outfitter_badgma")
			else
				local size = hdrs and hdrs["Content-Length"] and tonumber(hdrs["Content-Length"])
				self.lbl_chosen:SetText(L("outfitter_gmaheadok", size and string.NiceSize(size) or L"outfitter_sizeunknown"))
			end
		end
	end)


	local tm = UITriedMounting()
	local mdllist = UIGetMDLList()

	LegacyCheckTransmit()


	-- model list
	local chosen
	local current = UIGetChosenMDL()
	for k, dat in next, mdllist or {} do
		if trychoose_mdl and trychoose_mdl == dat.Name then
			chosen = true
		end
		local pnl = GUIModelLine(self.mdllist:AddLine(dat.Name and MDLToUI(dat.Name) or "???"), dat)

		if chosen and chosen == true then
			chosen = pnl
		end

		if k == current then
			pnl:SetSelected(true)
		end
	end

	GUIAddRejectedLines(self.mdllist)

	for _, v in next, UIGetHistory() do
		local wsid, mdl, title = unpack(v)


		local pnl = self.mdlhist:Add('DOWorkshopIcon')
		pnl:SetAddon({ wsid = wsid, title = MDLToUI(mdl) })
		self.mdlhist:Layout()
		pnl:SetTooltip(title .. '\n' .. mdl)
		pnl._OnMousePressed = pnl.OnMousePressed
		pnl.OnMousePressed = function(pnl, mc)
			if mc == MOUSE_RIGHT then
				local m = DermaMenu()
				m:AddOption("#open_workshop", function()
					gui.OpenURL(("https://steamcommunity.com/workshop/filedetails/?id=%d"):format(wsid))
				end):SetIcon 'icon16/world.png'
				m:AddOption("#gameui_delete", function()
					for n, vv in next, UIGetHistory() do
						if vv == v then
							UIDelHistory(n)
							return
						end
					end
				end):SetIcon 'icon16/bin.png'
				m:Open()
				return
			elseif mc == MOUSE_LEFT then
				if not self:WantOutfitMDL(unpack(v)) then
					surface.PlaySound "common/warning.wav"
				end
			end
		end
	end

	if chosen then
		if chosen ~= true then
			dbg("SelectItem", "AUTO", chosen, trychoose_mdl)

			self.mdllist:SelectItem(chosen)
		else
			dbg("Choose missing", trychoose_mdl)
		end
	end
end

local factory = vgui.RegisterTable(PANEL, 'EditablePanel')

function PANEL:Think()
	if not self.bg_edit then return end
	local pl = LocalPlayer()
	local new = pl and pl:GetNetData(NTag)
	if new ~= self._bge_lastnvar then
		self._bge_lastnvar = new
		self:RefreshBGE()
	end
end









-- main panel

local PANEL = {}
function PANEL:Init()
	local pnl = vgui.CreateFromTable(factory, self)
	self.content = pnl
	pnl:Dock(FILL)

	local t = os.date "*t"
	self.m_bPaintHat = t.month == 12 and t.day <= 25

	self:SetCookieName "ofp"
	self:SetTitle "#outfitter_maintitle"
	self:SetMinHeight(290)
	self:SetMinWidth(312)
	self:SetPos(32, 32)
	self:SetDeleteOnClose(false)
	self.btnMinim:SetEnabled(true)
	self.btnMaxim:SetEnabled(true)
	local had_max = self:GetCookie("pmax", "") == '1'

	if had_max then
		self:SetSize(640, 586)
	else
		self:SetSize(377, 586)
	end

	self.btnMaxim.DoClick = function()
		self:SetSize(640, 586)
		self:SetCookie("pmax", '1')
		had_max = true
		self:CenterVertical()
	end

	self:CenterVertical()

	if not had_max then
		self.btnMaxim.PaintOver = function(b, w, h)
			if had_max then return end
			b:NoClipping(false)
			surface.SetDrawColor(255, 66, 22, 255 * .5 + 255 * .3 * math.sin(RealTime() * 4))

			surface.DrawOutlinedRect(-1, -1, w + 1, h + 1)
			surface.DrawOutlinedRect(0, 0, w, h)
			b:NoClipping(true)
		end
	end
	self.btnMinim.DoClick = function()
		self:SetSize(377, 586)
		self:CenterVertical()
	end
	self:SetDraggable(true)
	self:SetSizable(true)

	local title = self.lblTitle
	if title then
		self:SetIcon 'icon16/user.png'
		--local img = vgui.Create('DImage',title)
		--img:SetImage("icon16/user.png")
		--img:Dock(LEFT)
		--img.PerformLayout = function()
		--	img:SetWide(img:GetTall())
		--	title:SetTextInset(img:GetTall() + 5,0)
		--end

		local check = self:Add("DCheckBoxLabel")
		check:SetConVar(Tag .. "_enabled")
		check:SetText("#gameui_enabled")
		check:SizeToContents()
		check:SetTooltip [[#outfitter_on_tip]]
		self.btnCheck = check
	end
	local OnMouseReleased = self.OnMouseReleased
	self.OnMouseReleased = function(...)
		self.OnMouseReleasedHook(...)
		return OnMouseReleased(...)
	end
	local Think = self.Think
	self.Think = function(...)
		Think(...)

		local hovered = self:IsHovered() or self:IsChildHovered()

		if hovered and not self.hadhover then
			self.hadhover = true
		end

		local hasf = not GetConVar(Tag .. "_gui_focusdim"):GetBool() or (hovered or not self.hadhover) or self.Dragging or
		self.Sizing
		if hasf ~= self.hierfocused then
			self.hierfocused = hasf
			if hasf then
				self.fadeouttime = nil
				self:SetAlpha(255)
			else
				self.fadeouttime = RealTime()
			end
		end
		if self.fadeouttime then
			local f = (RealTime() - self.fadeouttime) / 0.15
			f = 1 - f
			f = f > 1 and 1 or f < 0 and 0 or f
			self:SetAlpha(f * 200 + 55)
		end

		local x, y = self:CursorPos()
		if x > 0 and x < 20 and y > 0 and y < 20 then
			self:SetCursor("hand")
		end
	end
end

function PANEL:OnMouseReleasedHook(mc)
	local x, y = self:CursorPos()
	if x < 0 or x > 20 then return end
	if y < 0 or y > 20 then return end


	if mc == MOUSE_LEFT then
		GUIAbout()
		return
	end

	local menu = DermaMenu()

	if UIGetChosenMDL() and UIGetMDLList() and LocalPlayer().latest_want ~= UIGetMDLList()[UIGetChosenMDL()] then
		menu:AddOption("#gameui_submit", function() UIBroadcastMyOutfit() end):SetImage 'icon16/transmit.png'
	end

	--menu:AddLine()

	menu:AddOption("#outfitter_bout", function() GUIAbout() end):SetImage 'icon16/information.png'
	menu:AddOption("#outfitter_close", function() self:Hide() end):SetImage 'icon16/door_out.png'
	menu:Open()
end

function PANEL:PerformLayout(w, h)
	DFrame.PerformLayout(self, w, h)
	self.btnMinim:SetEnabled(w > (self:GetMinWidth() + 5) or h > (5 + self:GetMinHeight()))

	local check = self.btnCheck
	local cw, ch = 0, 0
	if check then
		cw, ch = check:GetSize()
	end

	local b = self.btnMinim or self.btnMaxim
	if b and b:IsValid() then
		local bw, bh = b:GetWide(), b:GetTall()
		local bx, by = b:GetPos()
		if check then
			check:SetPos(bx - cw - 4, by + bh * .5 - ch * .5 + 1)
			check:SetVisible(w > 256)
		end
	end
end

function PANEL:Hide()
	self:SetVisible(false)
	--hook.Run("OnContextMenuClose")
	self:OnClose()
end

function PANEL:OnClose()
	self.want_thirdperson = InThirdperson()
	ToggleThirdperson(false)
end

function PANEL:Show(_, trychoose_mdl)
	--if not self:IsVisible() then
	surface.PlaySound "garrysmod/ui_return.wav"
	--end
	self:SetVisible(true)
	self:MakePopup()
	self:DoRefresh(trychoose_mdl)
	if self.want_thirdperson then
		ToggleThirdperson(true)
	end
end

function PANEL:DoRefresh(trychoose_mdl)
	if not self:IsVisible() then return end

	self.content:DoRefresh(trychoose_mdl)
end

local factory = vgui.RegisterTable(PANEL, 'DFrame')

local prev = rawget(_M, 'm_vLegacyGUIDlg')
if ValidPanel(prev) then prev:Remove() end
m_vLegacyGUIDlg = NULL

function LegacyPanel()
	return ValidPanel(m_vLegacyGUIDlg) and m_vLegacyGUIDlg
end

function LegacyRefresh()
	local gui = LegacyPanel()
	if gui then gui:DoRefresh() end
end

local alerted
function LegacyOpen(_, trychoose_mdl)
	if not ValidPanel(m_vLegacyGUIDlg) then
		m_vLegacyGUIDlg = vgui.CreateFromTable(factory, nil, Tag .. '_GUILegacy')
	end

	m_vLegacyGUIDlg:Show(nil, trychoose_mdl)

	-- show an outfit worn without going through the UI (autowear, api.apply, Lua refresh)
	co(coUIAdoptCurrentOutfit)

	if Derma_Message and not alerted and game.SinglePlayer() then
		alerted = true
		Derma_Message("#outfitter_dermaalertmsg", '#outfitter_warning')
	end

	return m_vLegacyGUIDlg
end

hook.Add("OutfitterUIState", Tag .. '_guilegacy', function()
	LegacyRefresh()
end)

UIRegisterGUI("legacy", {
	open = function(trychoose_mdl) return LegacyOpen(nil, trychoose_mdl) end,
	close = function()
		local gui = LegacyPanel()
		if gui and gui:IsVisible() then
			gui:Hide()
			return true
		end
	end,
})

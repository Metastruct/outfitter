local Tag = 'outfitter'
module(Tag, package.seeall)

local outfitter_info_hud = CreateClientConVar("outfitter_info_hud", "1", true, false, "Show outfit info in HUD when context menu is open")

local FONT = "TargetID"
local FONT_SM = "TargetIDSmall"

local function ResolveTitle(download_path)
    if not download_path then return end
    local info = _load_info_history[download_path]
    if info and info.title then return info.title end
    if tonumber(download_path) then
        local cached = _ws_cache and _ws_cache[download_path]
        if cached and istable(cached) then
            local fileinfo = cached[1]
            if istable(fileinfo) and isstring(fileinfo.title) then
                return fileinfo.title
            end
        end
    end
end

local function ResolveSizeStr(download_path)
    if not download_path then return end
    if tonumber(download_path) then
        local cached = _ws_cache and _ws_cache[download_path]
        if cached and istable(cached) then
            local fileinfo = cached[1]
            if istable(fileinfo) and fileinfo.size then
                return string.NiceSize(fileinfo.size)
            end
        end
    end
end

local context_menu_open = false

hook.Add("OnContextMenuOpen", Tag, function()
    context_menu_open = true
end)

hook.Add("OnContextMenuClose", Tag, function()
    context_menu_open = false
end)

hook.Add("HUDPaintBackground", Tag, function()
    if not outfitter_info_hud:GetBool() then return end
    if not context_menu_open then return end
    if not IsEnabled() then return end

    local ply = LocalPlayer()
    if not ply then return end

    local tr = ply:GetEyeTrace()
    if not tr or not tr.Hit or not tr.HitNonWorld then return end
    local ent = tr.Entity
    if not IsValid(ent) or not ent:IsPlayer() then return end

    local mdl, download_path = ent:OutfitInfo()

    local status
    local status_color
    local title
    local size_str

    if mdl then
        local info = download_path and _load_info_history[download_path]
        if info then
            if info.state == "error" then
                status = L("outfitter_hud_failed", ExplainErrorCode(info.error, download_path) or info.error or L"outfitter_err_unknown")
                status_color = Color(255, 120, 120)
            elseif info.state == "loading" then
                status = L"outfitter_hud_loading"
                status_color = Color(255, 255, 120)
            else
                status = nil
                status_color = Color(120, 255, 120)
            end
        elseif ent.outfitter_changing then
            status = L"outfitter_hud_loading"
            status_color = Color(255, 255, 120)
        elseif not HasMDL(mdl) then
            status = L"outfitter_hud_pending"
            status_color = Color(200, 200, 120)
        else
            status = nil
            status_color = Color(120, 255, 120)
        end
        title = ResolveTitle(download_path)
        size_str = ResolveSizeStr(download_path)
    else
        local reason, data = api.describe_outfit_error(ent)
        if not reason then return end
        status = L("outfitter_hud_failed", reason)
        status_color = Color(255, 120, 120)
        mdl = data and data.mdl or "?"
        title = ResolveTitle(data and data.download_path)
    end

    local mouse_x, mouse_y = input.GetCursorPos()
    if (mouse_x == 0 and mouse_y == 0) or not vgui.CursorVisible() then
        mouse_x, mouse_y = ScrW() / 2, ScrH() / 2
    end

    local lines = {}
    if title then
        lines[#lines + 1] = {text = title, color = Color(200, 200, 255), font = FONT}
    end
    lines[#lines + 1] = {text = mdl, color = Color(255, 255, 255), font = FONT_SM}
    if status then
        lines[#lines + 1] = {text = status, color = status_color, font = FONT_SM}
    end
    if size_str then
        lines[#lines + 1] = {text = size_str, color = Color(180, 180, 180), font = FONT_SM}
    end

    local total_w = 0
    local total_h = 0
    for _, l in ipairs(lines) do
        surface.SetFont(l.font)
        l.w, l.h = surface.GetTextSize(l.text)
        if l.w > total_w then total_w = l.w end
        total_h = total_h + l.h + 2
    end
    total_h = total_h + 6
    total_w = total_w + 16

    local right_x = mouse_x - 24
    local x0 = right_x - total_w
    local y = mouse_y + 30

    surface.SetDrawColor(0, 0, 0, 180)
    surface.DrawRect(x0, y - 4, total_w, total_h)
    surface.SetDrawColor(90, 90, 90, 200)
    surface.DrawOutlinedRect(x0, y - 4, total_w, total_h)

    for _, l in ipairs(lines) do
        surface.SetFont(l.font)
        draw.SimpleText(l.text, l.font, right_x - 8 - l.w, y, l.color)
        y = y + l.h + 2
    end
end)


-- First HTTP download ever: say that outfits also come from outside the Workshop, before the first one does.
-- ESC switches to manual downloads, otherwise they start after the countdown.
do
    local WARN_TAG = Tag .. "_http_warning"
    local WARN_TIME = 15
    local ACTIVE_TIME = 5 -- count down only if the player did something in the last seconds

    -- This is shown once, so it can't be raw keys when the Lua is newer than the localization files
    -- (clients get the Lua from the server, but the phrases from the Workshop addon)
    for key, english in pairs({
        outfitter_httpwarn_title = "Outfits from outside the Workshop",
        outfitter_httpwarn_text = "Some players' outfits are not on the Workshop. Outfitter will download them from trusted sites.",
        outfitter_httpwarn_any = "Some players' outfits are not on the Workshop. Outfitter will download them from any site.",
        outfitter_httpwarn_esc = "Press ESC to turn this off (%d)",
        outfitter_httpwarn_settings = "You can change this later in Outfitter's settings",
        outfitter_httpwarn_cancelled = "Outfits from outside the Workshop are now downloaded only when you ask: hold C and right-click a player, then Outfitter.",
    }) do
        if language.GetPhrase(key) == key then language.Add(key, english) end
    end

    local time_left
    local last_input = 0
    local last_buttons, last_x, last_y

    local COLOR_TITLE = Color(255, 200, 90)
    local COLOR_TEXT = Color(255, 255, 255)
    local COLOR_DIM = Color(180, 180, 180)

    local function Hide()
        time_left = nil
        hook.Remove("CreateMove", WARN_TAG)
        hook.Remove("OnPauseMenuShow", WARN_TAG)
        hook.Remove("HUDPaint", WARN_TAG)
    end

    local function OnInput(cmd)
        local buttons = cmd:GetButtons()
        if last_buttons and buttons ~= last_buttons or cmd:GetMouseX() ~= 0 or cmd:GetMouseY() ~= 0 then
            last_input = RealTime()
        end
        last_buttons = buttons
    end

    local function OnEscape()
        Hide()
        SetHTTPWarningShown()
        SetHTTPManual()
        SOUND("buttons/button2.wav")
        chat.AddText(COLOR_TITLE, "[Outfitter] ", COLOR_TEXT, L"outfitter_httpwarn_cancelled")
        return false -- keep the menu closed this once
    end

    local function Paint()
        -- answered by changing the setting meanwhile
        if HTTPWarningShown() then return Hide() end

        -- the cursor moves without CreateMove noticing while a window is open
        local x, y = input.GetCursorPos()
        if x ~= last_x or y ~= last_y then
            last_x, last_y = x, y
            last_input = RealTime()
        end

        -- Counting here means time only passes while this is actually on the screen
        local counting = system.HasFocus() and not gui.IsGameUIVisible() and RealTime() - last_input < ACTIVE_TIME
        if counting then
            time_left = time_left - math.min(RealFrameTime(), 0.1)
        end

        if time_left <= 0 then
            Hide()
            SetHTTPWarningShown()
            RetryHTTPPlayers()
            return
        end

        local lines = {
            {L"outfitter_httpwarn_title", FONT, COLOR_TITLE},
            {L(AllowsUntrustedURLs() and "outfitter_httpwarn_any" or "outfitter_httpwarn_text"), FONT_SM, COLOR_TEXT},
            {L("outfitter_httpwarn_esc", math.ceil(time_left)), FONT, COLOR_TEXT},
            {L"outfitter_httpwarn_settings", FONT_SM, COLOR_DIM},
        }

        local w, h = 0, 0
        for _, line in ipairs(lines) do
            surface.SetFont(line[2])
            local tw, th = surface.GetTextSize(line[1])
            w = math.max(w, tw)
            h = h + th + 4
        end
        w, h = w + 32, h + 24

        local cx = math.floor(ScrW() / 2)
        local left, top = math.floor(cx - w / 2), math.floor(ScrH() * 0.2)

        surface.SetDrawColor(0, 0, 0, 220)
        surface.DrawRect(left, top, w, h)
        surface.SetDrawColor(COLOR_TITLE.r, COLOR_TITLE.g, COLOR_TITLE.b, counting and 255 or 90)
        surface.DrawOutlinedRect(left, top, w, h)
        surface.DrawRect(left, top + h - 4, w * time_left / WARN_TIME, 4)

        local ty = top + 10
        for _, line in ipairs(lines) do
            local _, th = draw.SimpleText(line[1], line[2], cx, ty, line[3], TEXT_ALIGN_CENTER)
            ty = ty + th + 4
        end
    end

    function ShowHTTPWarning()
        if time_left or HTTPWarningShown() then return end
        time_left = WARN_TIME
        last_input = 0
        last_x, last_y = input.GetCursorPos()

        hook.Add("CreateMove", WARN_TAG, OnInput)
        hook.Add("OnPauseMenuShow", WARN_TAG, OnEscape)
        hook.Add("HUDPaint", WARN_TAG, Paint)
        SOUND("common/warning.wav")
    end
end

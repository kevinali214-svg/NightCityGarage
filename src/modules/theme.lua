-- Night City Garage :: theme
-- The settings window's look, taken from Night City Menu's "Edgerunner" theme so the Night City mods
-- read as one family. Also holds the in-game HUD colours (the game's own HUD red, cyan and amber).
-- Nothing here depends on Night City Menu being installed.

local ImGui = require("modules/gui")

local Theme = {}

local function hex(h, a)
    h = h:gsub("#", "")
    return {
        tonumber(h:sub(1, 2), 16) / 255,
        tonumber(h:sub(3, 4), 16) / 255,
        tonumber(h:sub(5, 6), 16) / 255,
        a or 1,
    }
end
Theme.hex = hex

-- Settings window (Night City Menu: Edgerunner)
Theme.p = {
    accent = hex("00E5FF"), accent2 = hex("FF2A8A"), danger = hex("FF4058"),
    bg = hex("06080E", 0.97), panel = hex("0C1019"), raised = hex("172032"),
    border = hex("00E5FF", 0.16), text = hex("E8F3FF"), dim = hex("7C8AA3"),
    onAccent = hex("03141A"),
}

-- In-game HUD: the game's own HUD language, shared by Night City Garage, Heat and Callouts.
Theme.hud = {
    red = hex("FF5D4D"),        -- frames, labels
    cyan = hex("5EF6FF"),       -- accent, "good"
    amber = hex("FFD741"),      -- warnings
    danger = hex("FF2E3B"),     -- critical (pulses)
    text = hex("E9F1F3"),
    dim = hex("FF5D4D", 0.55),
    backing = hex("000000"),    -- faint gradient behind the gauges (alpha from settings, at most 0.35)
    hot = hex("F4FFFF"),        -- the leading segment of a gauge and the "drain" trail
}

-- On the game's HUD layer colours may go above 1: the game's own HUD uses such values
-- (base\gameplay\gui\common\main_colors.inkstyle) and its bloom makes them glow. The native renderer
-- uses `hdr` where set; ImGui uses the plain 0..1 values.
Theme.hud.red.hdr = { 1.1761, 0.3809, 0.3476 }      -- MainColors.Red
Theme.hud.cyan.hdr = { 0.3686, 1.15, 1.2 }          -- between MainColors.Blue and ActiveBlue
Theme.hud.amber.hdr = { 1.1192, 0.8441, 0.2565 }    -- MainColors.Yellow
Theme.hud.danger.hdr = { 1.5698, 0.2437, 0.2049 }   -- MainColors.CombatRed
Theme.hud.hot.hdr = { 1.3, 1.45, 1.45 }

function Theme.U32(c, alpha)
    return ImGui.GetColorU32(c[1], c[2], c[3], (c[4] or 1) * (alpha or 1))
end

function Theme.Text(c, text)
    ImGui.TextColored(c[1], c[2], c[3], c[4] or 1, text)
end

local pushedColors, pushedVars = 0, 0

local function col(idx, c, alpha)
    if idx == nil then return end
    ImGui.PushStyleColor(idx, c[1], c[2], c[3], (c[4] or 1) * (alpha or 1))
    pushedColors = pushedColors + 1
end

local function var(idx, a, b)
    if idx == nil then return end
    if b ~= nil then ImGui.PushStyleVar(idx, a, b) else ImGui.PushStyleVar(idx, a) end
    pushedVars = pushedVars + 1
end

function Theme.Push()
    local p = Theme.p
    pushedColors, pushedVars = 0, 0
    col(ImGuiCol.WindowBg, p.bg)
    col(ImGuiCol.ChildBg, p.panel, 0.0)
    col(ImGuiCol.PopupBg, p.panel)
    col(ImGuiCol.Border, p.border)
    col(ImGuiCol.Text, p.text)
    col(ImGuiCol.TextDisabled, p.dim)
    col(ImGuiCol.TitleBg, p.bg)
    col(ImGuiCol.TitleBgActive, p.bg)
    col(ImGuiCol.TitleBgCollapsed, p.bg)
    col(ImGuiCol.FrameBg, p.raised)
    col(ImGuiCol.FrameBgHovered, p.accent, 0.18)
    col(ImGuiCol.FrameBgActive, p.accent, 0.28)
    col(ImGuiCol.Button, p.raised)
    col(ImGuiCol.ButtonHovered, p.accent, 0.30)
    col(ImGuiCol.ButtonActive, p.accent, 0.55)
    col(ImGuiCol.Header, p.accent, 0.16)
    col(ImGuiCol.HeaderHovered, p.accent, 0.26)
    col(ImGuiCol.HeaderActive, p.accent, 0.40)
    col(ImGuiCol.CheckMark, p.accent)
    col(ImGuiCol.SliderGrab, p.accent, 0.85)
    col(ImGuiCol.SliderGrabActive, p.accent)
    col(ImGuiCol.Separator, p.border)
    col(ImGuiCol.ScrollbarBg, p.bg, 0.0)
    col(ImGuiCol.ScrollbarGrab, p.accent, 0.25)
    col(ImGuiCol.ScrollbarGrabHovered, p.accent, 0.45)
    col(ImGuiCol.ScrollbarGrabActive, p.accent, 0.65)
    col(ImGuiCol.PlotHistogram, p.accent)
    col(ImGuiCol.Tab, p.raised)
    col(ImGuiCol.TabHovered, p.accent, 0.35)
    col(ImGuiCol.TabActive, p.accent, 0.25)
    col(ImGuiCol.TextSelectedBg, p.accent, 0.35)

    var(ImGuiStyleVar.WindowRounding, 8)
    var(ImGuiStyleVar.ChildRounding, 6)
    var(ImGuiStyleVar.FrameRounding, 4)
    var(ImGuiStyleVar.GrabRounding, 3)
    var(ImGuiStyleVar.PopupRounding, 6)
    var(ImGuiStyleVar.ScrollbarRounding, 8)
    var(ImGuiStyleVar.TabRounding, 4)
    var(ImGuiStyleVar.ScrollbarSize, 8)
    var(ImGuiStyleVar.GrabMinSize, 12)
    var(ImGuiStyleVar.WindowBorderSize, 1)
    var(ImGuiStyleVar.FrameBorderSize, 0)
    var(ImGuiStyleVar.WindowPadding, 14, 14)
    var(ImGuiStyleVar.FramePadding, 10, 6)
    var(ImGuiStyleVar.ItemSpacing, 8, 8)
end

function Theme.Pop()
    if pushedVars > 0 then ImGui.PopStyleVar(pushedVars) end
    if pushedColors > 0 then ImGui.PopStyleColor(pushedColors) end
    pushedColors, pushedVars = 0, 0
end

return Theme

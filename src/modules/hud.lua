-- Vehicle Overhaul :: HUD readout
-- A small borderless ImGui window with fuel and condition bars. CET draws onDraw also while its
-- overlay is closed, so this shows during normal play. Nothing here touches the game.

local ImGui = require("modules/gui")
local Config = require("modules/config")

local Hud = {}

local FLAGS = nil   -- built on first draw (ImGuiWindowFlags only exists inside the game)

local function Flags()
    if FLAGS then return FLAGS end
    local f = ImGuiWindowFlags
    FLAGS = f.NoDecoration + f.NoInputs + f.NoNav + f.NoMove + f.NoSavedSettings + f.AlwaysAutoResize + f.NoFocusOnAppearing
    return FLAGS
end

local function BarColor(pct, warnAt)
    if pct <= warnAt then return 1.0, 0.25, 0.2 end
    if pct <= warnAt * 2 then return 1.0, 0.75, 0.2 end
    return 0.3, 0.9, 0.55
end

local function Bar(label, pct, warnAt, width)
    local r, g, b = BarColor(pct, warnAt)
    ImGui.Text(label)
    ImGui.SameLine()
    ImGui.PushStyleColor(ImGuiCol.PlotHistogram, r, g, b, 1.0)
    ImGui.ProgressBar(math.max(0, math.min(1, pct / 100)), width, 0, ("%d%%"):format(math.floor(pct + 0.5)))
    ImGui.PopStyleColor(1)
end

---@param s table|nil  status from the main module (nil = not driving: nothing is drawn)
function Hud.Draw(s)
    if not s or not Config.data.hud or not Config.data.enabled then return end
    if not (Config.data.fuel or Config.data.wear) then return end

    local sw, sh = GetDisplayResolution()
    local scale = Config.data.hudScale
    local corner = Config.data.hudCorner
    local margin = 24
    local px = (corner == 2 or corner == 4) and (sw - margin) or margin
    local py = (corner == 3 or corner == 4) and (sh * 0.72) or (sh * 0.12)
    local ax = (corner == 2 or corner == 4) and 1 or 0
    local ay = (corner == 3 or corner == 4) and 1 or 0
    ImGui.SetNextWindowPos(px, py, ImGuiCond.Always, ax, ay)
    ImGui.SetNextWindowBgAlpha(Config.data.hudOpacity)

    if ImGui.Begin("##VehicleOverhaulHud", true, Flags()) then
        ImGui.SetWindowFontScale(scale)
        local width = 120 * scale
        if Config.data.fuel then
            Bar("FUEL", s.fuelPct, Config.data.fuelLowWarn, width)
        end
        if Config.data.wear then
            Bar("COND", s.condition, 20, width)
        end
        if s.station then ImGui.TextColored(0.4, 1.0, 0.6, 1.0, s.station .. ": refuel / repair key") end
    end
    ImGui.End()
end

return Hud

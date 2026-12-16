-- Night City Garage :: HUD fallback (ImGui)
-- Draws the same shapes as the native HUD (hudmodel.lua) with ImGui, for when the game's HUD layer
-- cannot be used (Codeware missing or broken). A see-through, click-through window covers the panel.

local ImGui = require("modules/gui")
local Theme = require("modules/theme")

local Hud = {}

local FLAGS = nil
local function Flags()
    if FLAGS then return FLAGS end
    local f = ImGuiWindowFlags
    FLAGS = f.NoDecoration + f.NoInputs + f.NoNav + f.NoMove + f.NoSavedSettings + f.NoBackground + f.NoFocusOnAppearing
    return FLAGS
end

local BASE_FONT = 18      -- ImGui's font height the text sizes are scaled from

---@param frame table  from HudModel.Build
function Hud.Draw(frame)
    if not frame or frame.alpha <= 0.001 or frame.count == 0 then return end
    local k = frame.scale
    -- The window spans the panel plus the prompt and toast above it.
    local top = 110
    local w, h = 300 * k, (110 + 125) * k        -- room below the panel for the odometer line
    ImGui.SetNextWindowPos(frame.x - 8 * k, frame.y - top * k, ImGuiCond.Always)
    ImGui.SetNextWindowSize(w, h, ImGuiCond.Always)
    if ImGui.Begin("##NightCityGarageHud", true, Flags()) then
        local dl = ImGui.GetWindowDrawList()
        for i = 1, frame.count do
            local p = frame.prims[i]
            local x, y = frame.x + p.x * k, frame.y + p.y * k
            if p.kind == "rect" or p.kind == "icon" then
                ImGui.ImDrawListAddRectFilled(dl, x, y, x + p.w * k, y + p.h * k, Theme.U32(p.color, p.alpha))
            elseif p.kind == "text" then
                local fs = p.size / BASE_FONT * k
                ImGui.SetWindowFontScale(fs)
                local tw = ImGui.CalcTextSize(p.text)
                if type(tw) ~= "number" then tw = #p.text * p.size * 0.5 * k end
                if p.align == "right" then x = x - tw elseif p.align == "center" then x = x - tw / 2 end
                ImGui.SetCursorScreenPos(x, y)
                Theme.Text({ p.color[1], p.color[2], p.color[3], p.alpha }, p.text)
            end
        end
        ImGui.SetWindowFontScale(1)
    end
    ImGui.End()
end

return Hud

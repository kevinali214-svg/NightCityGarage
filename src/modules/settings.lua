-- Night City Garage :: settings window
-- Night City Menu's look (theme.lua): accent-barred section headers, themed buttons, tooltips on every
-- control and a "reset" for each section. The controls are drawn from Config.SCHEMA, so every tunable
-- gets one without being listed here. While this window is open the HUD shows a live preview.

local ImGui = require("modules/gui")
local Config = require("modules/config")
local Theme = require("modules/theme")

local Settings = {}

-- Small themed helpers ----------------------------------------------------------------------------------
local caps = {}
---Calls an optional ImGui draw-list function; never again once CET refuses it.
local function Draw(name, ...)
    if caps[name] == false then return false end
    local fn = ImGui[name]
    if not fn then caps[name] = false return false end
    local ok = pcall(fn, ...)
    if caps[name] == nil then caps[name] = ok end
    return ok
end

local function DrawList()
    if caps.dl == false then return nil end
    local ok, dl = pcall(function() return ImGui.GetWindowDrawList() end)
    if not ok or dl == nil then caps.dl = false return nil end
    return dl
end

local function Tip(text)
    if text and ImGui.IsItemHovered() then ImGui.SetTooltip(text) end
end

local function Dim(text) Theme.Text(Theme.p.dim, text) end

local function Wrapped(text)
    local d = Theme.p.dim
    ImGui.PushStyleColor(ImGuiCol.Text, d[1], d[2], d[3], 1)
    ImGui.TextWrapped(text)
    ImGui.PopStyleColor(1)
end

---Section header: accent bar, uppercase title, faint rule under it.
local function Header(title, sub)
    local p = Theme.p
    ImGui.Spacing()
    local dl = DrawList()
    local ok, x, y = pcall(function() return ImGui.GetCursorScreenPos() end)
    if dl and ok and type(x) == "number" then
        local h = 14
        pcall(function() h = ImGui.GetTextLineHeight() end)
        Draw("ImDrawListAddRectFilled", dl, x, y + 2, x + 3, y + h - 2, Theme.U32(p.accent))
        pcall(function() ImGui.SetCursorPosX(ImGui.GetCursorPosX() + 10) end)
    end
    Theme.Text(p.text, string.upper(title))
    if sub then
        ImGui.SameLine()
        Dim(sub)
    end
    local ok2, lx, ly = pcall(function() return ImGui.GetCursorScreenPos() end)
    local ok3, lw = pcall(function() return ImGui.GetContentRegionAvail() end)
    if dl and ok2 and ok3 and type(lx) == "number" and type(lw) == "number" and lw > 20 then
        Draw("ImDrawListAddRectFilled", dl, lx, ly - 3, lx + lw, ly - 2, Theme.U32(p.accent, 0.18))
    end
end

local function StyledButton(label, base, textCol)
    ImGui.PushStyleColor(ImGuiCol.Button, base[1], base[2], base[3], 0.85)
    ImGui.PushStyleColor(ImGuiCol.ButtonHovered, base[1], base[2], base[3], 1.0)
    ImGui.PushStyleColor(ImGuiCol.ButtonActive, base[1] * 0.8, base[2] * 0.8, base[3] * 0.8, 1.0)
    ImGui.PushStyleColor(ImGuiCol.Text, textCol[1], textCol[2], textCol[3], 1)
    local pressed = ImGui.Button(label)
    ImGui.PopStyleColor(4)
    return pressed
end
local function Primary(label) return StyledButton(label, Theme.p.accent, Theme.p.onAccent) end
local function Danger(label) return StyledButton(label, Theme.p.danger, { 1, 1, 1 }) end

---A labelled value bar for the Vehicle tab (themed progress bar).
local function Meter(label, pct, text, color)
    Dim(label)
    ImGui.SameLine()
    pcall(function() ImGui.SetCursorPosX(110) end)
    ImGui.PushStyleColor(ImGuiCol.PlotHistogram, color[1], color[2], color[3], 0.9)
    ImGui.ProgressBar(math.max(0, math.min(1, pct / 100)), -1, 0, text)
    ImGui.PopStyleColor(1)
end

local function LevelColor(pct, low)
    local h = Theme.hud
    if pct <= low then return h.danger end
    if pct <= 25 then return h.amber end
    return h.cyan
end

-- Settings from the schema -------------------------------------------------------------------------------
local function DrawEntry(e)
    local v = Config.data[e.key]
    local label = e.label .. "##" .. e.key
    pcall(function() ImGui.PushItemWidth(-190) end)
    if e.type == "bool" then
        local nv, pressed = ImGui.Checkbox(label, v)
        if pressed then Config.Set(e.key, nv) end
    elseif e.type == "float" then
        local nv, used = ImGui.SliderFloat(label, v, e.min, e.max, "%.2f")
        if used then Config.Set(e.key, nv) end
    elseif e.type == "int" then
        local nv, used = ImGui.SliderInt(label, v, e.min, e.max)
        if used then Config.Set(e.key, nv) end
    elseif e.type == "choice" then
        if ImGui.BeginCombo(label, e.options[v] or "?") then
            for i, name in ipairs(e.options) do
                if ImGui.Selectable(name, i == v) then Config.Set(e.key, i) end
            end
            ImGui.EndCombo()
        end
    end
    Tip(e.tip)
    pcall(function() ImGui.PopItemWidth() end)
end

local SECTION_INFO = {
    General = "Switch the whole mod or its messages off.",
    HUD = "Where the gauges sit and how they look. They hide by themselves in menus and scenes.",
    Fuel = "How fast tanks empty and what fuel costs.",
    Wear = "How vehicles wear out and what repairs cost.",
    Handling = "Multipliers on the game's own vehicle data. Summon your car again to feel a change.",
}

local function ResetButton(section, class, what)
    if ImGui.SmallButton("Reset " .. what .. "##reset_" .. section .. (class or "")) then
        Config.ResetSection(section, class)
    end
    Tip("Puts these settings back to their defaults.")
end

local function DrawSection(section)
    Header(section, nil)
    Wrapped(SECTION_INFO[section] or "")
    ResetButton(section, false, string.lower(section) .. " settings")
    ImGui.Spacing()
    for _, e in ipairs(Config.SCHEMA) do
        if e.section == section and not e.class then DrawEntry(e) end
    end
    local any = false
    for _, e in ipairs(Config.SCHEMA) do
        if e.section == section and e.class then any = true break end
    end
    if not any then return end
    for _, cls in ipairs(Config.CLASSES) do
        Header(Config.CLASS_LABELS[cls], nil)
        for _, e in ipairs(Config.SCHEMA) do
            if e.section == section and e.class == cls then DrawEntry(e) end
        end
        ResetButton(section, cls, string.lower(Config.CLASS_LABELS[cls]))
    end
end

-- Vehicle tab --------------------------------------------------------------------------------------------
local function DrawVehicle(ctx)
    local s = ctx.status()
    Header("Current vehicle", nil)
    if not s then
        Wrapped("Get into the driver's seat of a vehicle to see its fuel and condition here. "
            .. "While this window is open the HUD shows a preview.")
        return
    end
    Theme.Text(Theme.p.text, s.name)
    Dim(("%s  |  odometer %.1f km"):format(Config.CLASS_LABELS[s.class] or s.class, s.km))
    Tip(s.key)
    ImGui.Spacing()
    if s.fuelOn then
        Meter("FUEL", s.fuelPct, ("%d%%  %.1f / %d L%s"):format(math.floor(s.fuelPct + 0.5), s.fuelLitres, s.tank,
            s.rangeKm and ("  ~%d km"):format(math.floor(s.rangeKm + 0.5)) or ""), LevelColor(s.fuelPct, Config.data.fuelLowWarn))
    end
    if s.wearOn then
        Meter("CONDITION", s.condition, ("%d%%  performance %d%%"):format(math.floor(s.condition + 0.5), math.floor(s.perf * 100 + 0.5)),
            LevelColor(s.condition, 10))
    end

    Header("Service", nil)
    if s.atStation then
        Theme.Text(Theme.hud.cyan, "At " .. s.station)
    elseif s.nearest then
        Dim(("Nearest station: %s, %d m"):format(s.nearest.name, math.floor(s.nearest.dist + 0.5)))
    else
        Wrapped("No gas station known yet: drive slowly past the pumps of one, or save a spot on the Stations tab.")
    end
    if s.fuelOn then
        if s.fuelNeed <= 0.05 then
            Dim("Tank is full.")
        elseif s.atStation or s.roadside then
            local what = s.atStation and "Fill up" or "Roadside delivery"
            if Primary(("%s: %.1f L for %d eddies##refuel"):format(what, s.fuelNeed, s.fuelCost)) then ctx.refuel() end
            Tip(s.atStation and "Fills the tank (or as much as your eddies cover)."
                or "Fuel brought to you, at the roadside price.")
        end
    end
    if s.wearOn and s.atStation then
        if s.repairNeed > 0.5 then
            if Primary(("Repair %d%% for %d eddies##repair"):format(math.floor(s.repairNeed + 0.5), s.repairCost)) then ctx.repair() end
            Tip("Back to 100% condition" .. (Config.data.repairHealth and ", bodywork and glass included." or "."))
        else
            Dim("Nothing to repair.")
        end
    end
    ImGui.Spacing()
    Wrapped("Bind 'Refuel / repair' in CET's Bindings tab to do this without the overlay.")
end

-- Stations tab -------------------------------------------------------------------------------------------
local function DrawStations(ctx)
    Header("Gas stations", nil)
    Wrapped("Stations are found when you drive slowly past fuel pumps. You can also save any spot "
        .. "(a garage, your apartment's parking) as a station of your own.")
    if Primary("Save this spot as a station##mark") then ctx.markHere() end
    Tip("Your current position becomes a station where you can refuel and repair.")
    ImGui.Spacing()
    local list = ctx.stations()
    if #list == 0 then Dim("None yet.") end
    for _, st in ipairs(list) do
        ImGui.PushID(st.index)
        if ImGui.SmallButton("x") then ctx.removeStation(st.index) end
        Tip("Forget this station")
        ImGui.SameLine()
        ImGui.Text(st.name .. (st.custom and "  (yours)" or ""))
        if st.dist then
            ImGui.SameLine()
            Dim(("%d m"):format(math.floor(st.dist + 0.5)))
        end
        ImGui.PopID()
    end
    Header("Troubleshooting", nil)
    Wrapped("If pumps are not detected, stand next to one and press Scan. The list shows what the "
        .. "game calls the objects around you; please include it in a bug report.")
    if ImGui.Button("Scan##scanbtn") then ctx.scan() end
    Tip("Lists the objects within 40 m.")
    for _, line in ipairs(ctx.lastScan()) do Dim(line) end
end

-- Window -------------------------------------------------------------------------------------------------
local resetArmed = 0

---@param ctx table  callbacks from init.lua (status, refuel, repair, markHere, scan, stations, ...)
function Settings.Draw(ctx)
    Theme.Push()
    ImGui.SetNextWindowSize(500, 640, ImGuiCond.FirstUseEver)
    local open = ImGui.Begin("Night City Garage")
    if open then
        -- Title strip
        Theme.Text(Theme.p.accent, "NIGHT CITY GARAGE")
        ImGui.SameLine()
        Dim("v" .. tostring(ctx.version) .. "  |  fuel, wear & handling")
        if Config.loadError then Theme.Text(Theme.p.danger, Config.loadError) end
        if ctx.hudNote() then Theme.Text(Theme.hud.amber, ctx.hudNote()) end

        if ImGui.BeginTabBar("##ncg_tabs") then
            if ImGui.BeginTabItem("Vehicle") then
                DrawVehicle(ctx)
                ImGui.EndTabItem()
            end
            for _, section in ipairs(Config.SECTIONS) do
                if ImGui.BeginTabItem(section) then
                    DrawSection(section)
                    ImGui.EndTabItem()
                end
            end
            if ImGui.BeginTabItem("Stations") then
                DrawStations(ctx)
                ImGui.EndTabItem()
            end
            ImGui.EndTabBar()
        end

        ImGui.Separator()
        local now = os.clock()
        if now < resetArmed then
            if Danger("Click again to reset everything##resetall2") then
                Config.Reset()
                resetArmed = 0
            end
        elseif ImGui.Button("Reset all settings##resetall") then
            resetArmed = now + 3
        end
        Tip("Every setting back to its default. Fuel, condition and stations are kept.")
    end
    ImGui.End()
    Theme.Pop()
end

return Settings

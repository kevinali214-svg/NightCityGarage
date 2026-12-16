-- Vehicle Overhaul :: settings window
-- Drawn from Config.SCHEMA: every tunable gets its widget without being listed here.
-- Also shows the current vehicle's state and the refuel / repair buttons when you are near a station.

local ImGui = require("modules/gui")
local Config = require("modules/config")

local Settings = {}

local function Tip(text)
    if text and ImGui.IsItemHovered() then ImGui.SetTooltip(text) end
end

local function DrawEntry(e)
    local v = Config.data[e.key]
    local label = e.label .. "##" .. e.key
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
end

local function DrawSection(section)
    -- Plain entries first, then one collapsible block per vehicle class.
    for _, e in ipairs(Config.SCHEMA) do
        if e.section == section and not e.class then DrawEntry(e) end
    end
    local any = false
    for _, e in ipairs(Config.SCHEMA) do
        if e.section == section and e.class then any = true break end
    end
    if not any then return end
    ImGui.Spacing()
    for _, cls in ipairs(Config.CLASSES) do
        if ImGui.TreeNode(Config.CLASS_LABELS[cls] .. "##" .. section .. cls) then
            for _, e in ipairs(Config.SCHEMA) do
                if e.section == section and e.class == cls then DrawEntry(e) end
            end
            ImGui.TreePop()
        end
    end
end

local function DrawVehicle(ctx)
    local s = ctx.status()
    if not s then
        ImGui.TextWrapped("Get into the driver's seat of a vehicle to see its fuel and condition here.")
        return
    end
    ImGui.Text(s.name)
    ImGui.TextDisabled(("%s  |  %s"):format(Config.CLASS_LABELS[s.class] or s.class, s.key))
    ImGui.Spacing()
    if s.fuelOn then
        ImGui.Text(("Fuel       %5.1f%%   (%.1f / %d L)"):format(s.fuelPct, s.fuelLitres, s.tank))
    end
    if s.wearOn then
        ImGui.Text(("Condition  %5.1f%%   (performance %d%%)"):format(s.condition, math.floor(s.perf * 100 + 0.5)))
    end
    ImGui.Text(("Odometer   %.1f km"):format(s.km))
    ImGui.Spacing()

    if s.atStation then
        ImGui.TextColored(0.4, 1.0, 0.6, 1.0, "At " .. s.station)
    elseif s.nearest then
        ImGui.TextDisabled(("Nearest station: %s, %d m"):format(s.nearest.name, math.floor(s.nearest.dist + 0.5)))
    else
        ImGui.TextDisabled("No gas station known yet: drive slowly past the pumps of one, or mark one on the Stations tab.")
    end

    if s.fuelOn then
        if s.fuelNeed <= 0.05 then
            ImGui.TextDisabled("Tank is full.")
        elseif s.atStation or s.roadside then
            local what = s.atStation and "Fill up" or "Roadside delivery"
            if ImGui.Button(("%s: %.1f L for %d eddies##refuel"):format(what, s.fuelNeed, s.fuelCost)) then ctx.refuel() end
        end
    end
    if s.wearOn and s.atStation then
        if s.repairNeed > 0.5 then
            if ImGui.Button(("Repair %d%% for %d eddies##repair"):format(math.floor(s.repairNeed + 0.5), s.repairCost)) then ctx.repair() end
        else
            ImGui.TextDisabled("Nothing to repair.")
        end
    end
    ImGui.Spacing()
    ImGui.TextDisabled("Tip: bind the 'Refuel / repair' hotkey in CET's Bindings to do this without the overlay.")
end

local function DrawStations(ctx)
    ImGui.TextWrapped("Stations are found when you drive slowly past fuel pumps. You can also save any spot "
        .. "(a garage, your apartment's parking) as a station of your own.")
    ImGui.Spacing()
    if ImGui.Button("Save this spot as a station##mark") then ctx.markHere() end
    ImGui.Spacing()
    local list = ctx.stations()
    if #list == 0 then ImGui.TextDisabled("None yet.") end
    for _, st in ipairs(list) do
        ImGui.PushID(st.index)
        if ImGui.SmallButton("x") then ctx.removeStation(st.index) end
        if ImGui.IsItemHovered() then ImGui.SetTooltip("Forget this station") end
        ImGui.SameLine()
        ImGui.Text(("%s%s  %s"):format(st.name, st.custom and " (yours)" or "",
            st.dist and (math.floor(st.dist + 0.5) .. " m") or ""))
        ImGui.PopID()
    end
    ImGui.Spacing()
    if ImGui.TreeNode("Troubleshooting##scan") then
        ImGui.TextWrapped("If pumps are not detected, stand next to one and press Scan. The list shows what the "
            .. "game calls the objects around you; please include it in a bug report.")
        if ImGui.Button("Scan##scanbtn") then ctx.scan() end
        for _, line in ipairs(ctx.lastScan()) do ImGui.TextDisabled(line) end
        ImGui.TreePop()
    end
end

---@param ctx table  callbacks from init.lua (status, refuel, repair, markHere, scan, stations, ...)
function Settings.Draw(ctx)
    ImGui.SetNextWindowSize(420, 520, ImGuiCond.FirstUseEver)
    if not ImGui.Begin("Vehicle Overhaul") then
        ImGui.End()
        return
    end
    if Config.loadError then ImGui.TextColored(1.0, 0.5, 0.3, 1.0, Config.loadError) end

    if ImGui.BeginTabBar("##vo_tabs") then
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
    if ImGui.Button("Reset all settings##reset") then Config.Reset() end
    ImGui.SameLine()
    ImGui.TextDisabled("v" .. tostring(ctx.version))
    ImGui.End()
end

return Settings

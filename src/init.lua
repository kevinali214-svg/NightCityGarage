-- Vehicle Overhaul :: entry point (the only file CET loads; everything else is in modules/)
-- Fuel, wear and per-class handling for the vehicle you drive, with a small HUD and a settings window.

local VERSION = "0.1.0"

local ImGui = require("modules/gui")
local Config = require("modules/config")
local State = require("modules/state")
local V = require("modules/vehicle")
local Stations = require("modules/stations")
local Handling = require("modules/handling")
local Hud = require("modules/hud")
local Settings = require("modules/settings")

local MAX_DT = 0.5          -- a longer frame (loading, alt-tab) is not counted as driving
local MAX_SPEED = 120       -- m/s; anything faster is a teleport or glitch, not driving
local FACT_EVERY = 3        -- seconds between copies of the current vehicle's state into the save's facts
local STATION_EVERY = 0.5   -- seconds between nearest-station checks
local SCAN_EVERY = 3        -- seconds between looks for fuel pumps while driving
local EMPTY_EVERY = 1.5     -- seconds between re-cutting the engine while the tank is empty
local STALL_BELOW = 35      -- condition % under which a worn engine may stall

local overlayOpen = false
local errors = {}           -- each runtime error is printed once

-- What is being driven right now (nil when on foot or a passenger).
local cur = nil
local status = nil          -- what the HUD and settings window show; rebuilt every update
local stationTimer, scanTimer = 0, 0
local nearest = nil         -- { name, dist, pos }
local handlingRevision = -1 -- Config.revision the handling was last applied for
local seenRevision, settleTimer = 0, 0
local inMenu, menuTimer = false, 0
local wasReady = false
local wasEnabled = true
local pending = nil         -- a button or hotkey request, run in the next update (never while drawing)

local function LogOnce(where, err)
    local msg = ("[VehicleOverhaul] %s: %s"):format(where, tostring(err))
    if not errors[msg] then
        errors[msg] = true
        print(msg)
    end
end

local function Notify(text)
    if Config.data.notifications then V.Notify(text) end
end

local function Tank(cls) return Config.Class(cls, "tank") end

local function Perf(cond)
    if not Config.data.wear then return 1 end
    local floor = Config.data.wearFloor / 100
    return floor + (1 - floor) * (cond / 100)
end

local function PerfOf(key)
    local v = State.vehicles[key]
    return Perf(v and v.cond or 100)
end

local function HandlingOn()
    return Config.data.enabled and Config.data.handling
end

-- Seats ---------------------------------------------------------------------------------------------
---The current vehicle's state (owned: saved per model; anything else: a temporary entry for that car).
local function Cur()
    return State.Get(cur.key, Tank(cur.cls), Config.data.startFuel, cur.tempId)
end

local function Leave()
    if not cur then return end
    if not cur.tempId then
        State.WriteFacts(cur.key)
        State.Touch()
    end
    -- Found by EntityID: the player has already got out, so it is no longer the mounted vehicle.
    if cur.stopped then V.SetEngineCut(cur.entityId, false) end
    if cur.stallLeft then V.Unstall(cur.entityId) end
    cur = nil
end

local function Enter(veh)
    local key = V.Key(veh)
    if not key then return end
    local cls = V.ClassOf(key)
    local owned = V.IsOwned(key)
    if owned then State.ReadFacts(key) end      -- the loaded save's own numbers win over vehicles.json
    cur = {
        key = key, cls = cls, name = V.Name(veh) or key, id = V.Id(veh), entityId = V.EntityId(veh),
        tempId = (not owned) and ("car:" .. V.Id(veh)) or nil,
        lastHealth = V.HealthPct(veh), factTimer = 0, emptyTimer = 0,
        warnedEmpty = false, stopped = false, stallLeft = nil, stallCheck = 0,
    }
    local st = Cur()
    cur.warnedLow = st.fuel / Tank(cls) * 100 <= Config.data.fuelLowWarn
    -- A lock left from an earlier empty tank (or another mod) must not keep a fuelled car dead.
    if st.fuel > 0 or not Config.data.fuel then V.SetEngineCut(cur.entityId, false) end
    -- A vehicle not in the garage list (stolen, quest car) gets its class handling here, without wear;
    -- it shows the next time that model spawns.
    if HandlingOn() then Handling.Apply(key, cls, owned and Perf(st.cond) or 1) end
    if owned then State.WriteFacts(key) end
end

-- Driving -------------------------------------------------------------------------------------------
local function Drive(veh, dt)
    local tank = Tank(cur.cls)
    local st = Cur()
    local speed = V.Speed(veh)
    if speed > MAX_SPEED then speed = 0 end
    local dist = speed * dt
    local km = dist / 1000

    -- Fuel
    if Config.data.fuel then
        local per100 = Config.Class(cur.cls, "per100") * Config.data.fuelRate
        local accel = math.max(0, speed - (cur.lastSpeed or speed)) / math.max(dt, 1e-3)
        local hard = math.max(0, speed - 25) / 25 + math.min(accel, 15) / 15     -- 0 when cruising in town
        local worn = Config.data.wear and (1 + Config.data.wearFuel / 100 * (1 - st.cond / 100)) or 1
        local used = km * per100 / 100 * (1 + Config.data.fuelThrottle * hard) * worn
        if speed < 0.5 then used = used + Config.data.fuelIdle * dt / 60 end
        st.fuel = math.max(0, st.fuel - used)

        local pct = st.fuel / tank * 100
        if st.fuel > 0 and pct <= Config.data.fuelLowWarn and not cur.warnedLow then
            cur.warnedLow = true
            Notify(("Low fuel: %d%% left"):format(math.floor(pct + 0.5)))
        elseif pct > Config.data.fuelLowWarn + 2 then
            cur.warnedLow = false
        end
        if st.fuel <= 0 then
            if not cur.warnedEmpty then
                cur.warnedEmpty = true
                Notify(Config.data.roadside and "Out of fuel. Press the refuel key for roadside delivery."
                    or "Out of fuel.")
            end
            cur.emptyTimer = cur.emptyTimer - dt
            if not cur.stopped or cur.emptyTimer <= 0 then
                V.SetEngineCut(cur.entityId, true, not cur.stopped)   -- brakes only on the first cut
                cur.stopped = true
                cur.emptyTimer = EMPTY_EVERY
            end
        end
    end
    if cur.stopped and (st.fuel > 0 or not Config.data.fuel) then
        cur.stopped = false
        cur.warnedEmpty = false
        V.SetEngineCut(cur.entityId, false)
    end

    -- A stall runs out whatever the settings say now.
    if cur.stallLeft then
        cur.stallLeft = cur.stallLeft - dt
        if cur.stallLeft <= 0 then
            cur.stallLeft = nil
            if not cur.stopped then V.Unstall(cur.entityId) end
        end
    end

    -- Wear
    local health = V.HealthPct(veh)
    if Config.data.wear then
        st.cond = st.cond - km * Config.data.wearPerKm
        if health and cur.lastHealth and health < cur.lastHealth then
            st.cond = st.cond - (cur.lastHealth - health) * Config.data.wearDamage
        end
        st.cond = math.max(0, st.cond)

        -- Stalls: checked once a second while moving; worse condition, more often (up to ~1 a minute).
        if not cur.stallLeft and Config.data.wearStalls and st.cond < STALL_BELOW and speed > 3 and not cur.stopped then
            cur.stallCheck = cur.stallCheck + dt
            if cur.stallCheck >= 1 then
                cur.stallCheck = 0
                local chance = (1 - st.cond / STALL_BELOW) / 60
                if math.random() < chance then
                    cur.stallLeft = 2 + math.random() * 2
                    V.Stall(cur.entityId)
                    Notify("The engine stalled. Get it repaired.")
                end
            end
        end
    end
    cur.lastHealth = health
    cur.lastSpeed = speed

    st.km = st.km + km
    if dist > 0 then State.Touch() end

    cur.factTimer = cur.factTimer + dt
    if cur.factTimer >= FACT_EVERY and not cur.tempId then
        cur.factTimer = 0
        if State.FactsChanged(cur.key) then
            -- A save was loaded while driving: its numbers win, nothing of ours is written over them.
            State.ReadFacts(cur.key)
            st = Cur()
            cur.warnedLow = st.fuel / tank * 100 <= Config.data.fuelLowWarn
            cur.warnedEmpty = false
        end
        State.WriteFacts(cur.key)
    end
    return st
end

-- Prices ---------------------------------------------------------------------------------------------
local function AtStation()
    return nearest ~= nil and nearest.dist <= Config.data.stationRadius
end

local function FuelQuote(st)
    local need = math.max(0, Tank(cur.cls) - st.fuel)
    local price = Config.data.fuelPrice * (AtStation() and 1 or Config.data.roadsideMult)
    return need, math.ceil(need * price), price
end

local function RepairQuote(st)
    local need = 100 - st.cond
    return need, math.ceil(need * Config.data.repairPrice)
end

local function BuildStatus(st)
    local tank = Tank(cur.cls)
    local s = {
        key = cur.key, name = cur.name, class = cur.cls, tank = tank,
        fuelLitres = st.fuel, fuelPct = st.fuel / tank * 100,
        condition = st.cond, perf = Perf(st.cond), km = st.km,
        nearest = nearest, atStation = AtStation(),
        station = AtStation() and nearest.name or nil,
        fuelOn = Config.data.fuel, wearOn = Config.data.wear,
        roadside = Config.data.fuel and Config.data.roadside and not AtStation(),
    }
    s.fuelNeed, s.fuelCost = FuelQuote(st)
    s.repairNeed, s.repairCost = RepairQuote(st)
    return s
end

-- Paying -----------------------------------------------------------------------------------------------
local function DoRefuel()
    if not cur or not Config.data.fuel then return end
    if not AtStation() and not Config.data.roadside then Notify("No gas station here.") return end
    local st = Cur()
    local need, cost, price = FuelQuote(st)
    if need <= 0.05 then Notify("The tank is full.") return end
    local litres = need
    local money = V.Money()
    if cost > money then
        litres = price > 0 and math.floor(money / price * 10) / 10 or need     -- what the eddies cover
        cost = math.ceil(litres * price)
        if litres <= 0 then Notify("Not enough eddies for fuel.") return end
    end
    if cost > 0 and not V.Pay(cost) then Notify("Payment failed.") return end
    st.fuel = math.min(Tank(cur.cls), st.fuel + litres)
    State.Touch()
    if not cur.tempId then State.WriteFacts(cur.key) end
    Notify(("%s %.1f L for %d eddies"):format(AtStation() and "Refuelled" or "Delivered", litres, cost))
end

local function DoRepair()
    if not cur or not Config.data.wear then return end
    if not AtStation() then Notify("Repairs are done at gas stations.") return end
    local st = Cur()
    local need, cost = RepairQuote(st)
    if need <= 0.5 then return end
    if cost > V.Money() then Notify(("A repair costs %d eddies."):format(cost)) return end
    if cost > 0 and not V.Pay(cost) then Notify("Payment failed.") return end
    st.cond = 100
    State.Touch()
    if not cur.tempId then State.WriteFacts(cur.key) end
    local veh = V.Find(cur.entityId)
    if veh and Config.data.repairHealth then
        V.Repair(veh)
        cur.lastHealth = V.HealthPct(veh)
    end
    if HandlingOn() then Handling.Apply(cur.key, cur.cls, cur.tempId and 1 or Perf(st.cond)) end
    Notify(("Repaired for %d eddies"):format(cost))
end

local function Service()
    if not status then return end
    local did = false
    if status.fuelOn and status.fuelNeed > 0.05 and (status.atStation or status.roadside) then DoRefuel() did = true end
    if status.atStation and status.wearOn and status.repairNeed > 0.5 then DoRepair() did = true end
    if not did then
        Notify(status.atStation and "Nothing to do here." or "No gas station here.")
    end
end

local function RunPending()
    local job = pending
    pending = nil
    if job == "refuel" then DoRefuel()
    elseif job == "repair" then DoRepair()
    elseif job == "service" then Service()
    elseif job == "mark" then
        local s = Stations.MarkHere(V.PlayerPos())
        if s then Notify(s.name .. " saved") end
        nearest = nil
    elseif job == "scan" then Stations.DebugScan()
    elseif type(job) == "table" and job.remove then
        Stations.Remove(job.remove)
        nearest = nil
    end
end

-- Update -----------------------------------------------------------------------------------------------
local function Update(dt)
    if dt > MAX_DT then dt = 0 end
    local ready = V.PlayerReady()
    if not ready then
        cur, status, nearest, wasReady = nil, nil, nil, false
        return
    end
    if not wasReady then
        wasReady = true
        handlingRevision = -1      -- a new session: the garage may be different
        State.NewSession()
        V.ForgetOwned()
    end

    menuTimer = menuTimer + dt
    if menuTimer >= 0.2 then
        menuTimer = 0
        inMenu = V.InMenu()
    end

    if pending then RunPending() end

    if not Config.data.enabled then
        if wasEnabled then
            Leave()
            Handling.Restore()
            handlingRevision = -1
        end
        wasEnabled = false
        status = nil
        return
    end
    wasEnabled = true

    -- Handling for the whole garage, again once handling settings have stopped changing for a second
    -- (a slider being dragged changes them every frame).
    if Config.handlingRevision ~= seenRevision then
        seenRevision = Config.handlingRevision
        settleTimer = 0
    else
        settleTimer = settleTimer + dt
    end
    if handlingRevision ~= Config.handlingRevision and (handlingRevision == -1 or settleTimer >= 1) then
        handlingRevision = Config.handlingRevision
        if Config.data.handling then
            Handling.Invalidate()
            Handling.ApplyOwned(PerfOf)
        else
            Handling.Restore()
        end
    end

    stationTimer = stationTimer + dt
    if stationTimer >= STATION_EVERY or not nearest then
        stationTimer = 0
        local pos = V.PlayerPos()
        nearest = pos and Stations.Nearest(pos) or nil
    end

    local veh, driver = V.Mounted()
    if not veh or not driver then
        Leave()
        status = nil
        return
    end
    if not cur or cur.id ~= V.Id(veh) then
        Leave()
        Enter(veh)
        if not cur then status = nil return end
    end

    -- Pumps are looked for while driving slowly (pulling into a station).
    scanTimer = scanTimer + dt
    if scanTimer >= SCAN_EVERY and V.Speed(veh) < 12 then
        scanTimer = 0
        local found = Stations.Scan()
        if found then
            Notify(found.name .. " found")
            nearest = nil
        end
    end

    local st = Drive(veh, dt)
    status = BuildStatus(st)
end

-- CET events -------------------------------------------------------------------------------------------
registerForEvent("onInit", function()
    Config.Load()
    State.Load()
    Stations.Load()
    print(("[VehicleOverhaul] %s loaded"):format(VERSION))
end)

registerForEvent("onUpdate", function(dt)
    local ok, err = pcall(Update, dt)
    if not ok then LogOnce("update", err) end
    State.Tick(dt)
    Config.Tick()
    Stations.Save()
end)

registerForEvent("onShutdown", function()
    pcall(Leave)
    pcall(Handling.Restore)
    if State.dirty then State.Save() end
    if Config.dirty then Config.Save() end
    Stations.Save()
end)

registerForEvent("onOverlayOpen", function() overlayOpen = true end)
registerForEvent("onOverlayClose", function() overlayOpen = false end)

local ctx = {
    version = VERSION,
    status = function() return status end,
    refuel = function() pending = "refuel" end,
    repair = function() pending = "repair" end,
    markHere = function() pending = "mark" end,
    scan = function() pending = "scan" end,
    removeStation = function(i) pending = { remove = i } end,
    stations = function() return Stations.List(V.PlayerPos()) end,
    lastScan = function() return Stations.lastScan end,
}

registerForEvent("onDraw", function()
    local ok, err = true, nil
    if not inMenu then ok, err = ImGui.Protect(Hud.Draw, status) end
    if not ok then LogOnce("hud", err) end
    if overlayOpen then
        ok, err = ImGui.Protect(Settings.Draw, ctx)
        if not ok then LogOnce("settings", err) end
    end
end)

registerHotkey("vo_service", "Refuel / repair (at a station, or roadside delivery)", function() pending = "service" end)
registerHotkey("vo_hud", "Show / hide the fuel HUD", function() Config.Set("hud", not Config.data.hud) end)

return { version = VERSION }

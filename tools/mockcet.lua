-- Vehicle Overhaul - mock CET
-- Loads the mod from the current folder the way CET does and drives it through scripted scenarios with
-- a fake game: a player, a car, money, quest facts, TweakDB flats, nearby objects and ImGui.
-- Run by tools\test.ps1 from a staging copy of src\. Exit code 0 = pass.
--   VO_PROFILE=full   scenarios with every check
--   VO_PROFILE=chaos  the same frames, but 15% of game calls throw (VO_SEED picks the pattern):
--                     nothing may escape to CET and ImGui must stay balanced
--   VO_PROFILE=bare   no game functions beyond the bare minimum (older patch / missing natives)

local PROFILE = os.getenv("VO_PROFILE") or "full"
local SEED = tonumber(os.getenv("VO_SEED") or "") or 1
math.randomseed(SEED)

local failures = 0
local realPrint = print
local checks = 0
local function check(cond, what)
    checks = checks + 1
    if not cond then
        failures = failures + 1
        realPrint("FAIL: " .. what)
    end
end

-- json (CET provides one) ----------------------------------------------------------------------------
local function encode(v, out)
    local t = type(v)
    if t == "table" then
        if #v > 0 or next(v) == nil then
            out[#out + 1] = "["
            for i, x in ipairs(v) do
                if i > 1 then out[#out + 1] = "," end
                encode(x, out)
            end
            out[#out + 1] = "]"
        else
            out[#out + 1] = "{"
            local first = true
            for k, x in pairs(v) do
                if not first then out[#out + 1] = "," end
                first = false
                out[#out + 1] = ("%q:"):format(tostring(k))
                encode(x, out)
            end
            out[#out + 1] = "}"
        end
    elseif t == "string" then out[#out + 1] = ("%q"):format(v)
    elseif t == "number" then out[#out + 1] = ("%.17g"):format(v)
    elseif t == "boolean" then out[#out + 1] = tostring(v)
    else out[#out + 1] = "null" end
end
json = {
    encode = function(v) local out = {} encode(v, out) return table.concat(out) end,
    decode = function(s)
        local i = 1
        local function ws() i = s:find("%S", i) or #s + 1 end
        local value
        local function str()
            local j = i + 1
            local out = {}
            while true do
                local c = s:sub(j, j)
                if c == "" then error("bad json string") end
                if c == '"' then break end
                if c == "\\" then
                    local n = s:sub(j + 1, j + 1)
                    out[#out + 1] = ({ n = "\n", t = "\t", r = "\r" })[n] or n
                    j = j + 2
                else
                    out[#out + 1] = c
                    j = j + 1
                end
            end
            i = j + 1
            return table.concat(out)
        end
        value = function()
            ws()
            local c = s:sub(i, i)
            if c == "{" then
                i = i + 1
                local t = {}
                ws()
                if s:sub(i, i) == "}" then i = i + 1 return t end
                while true do
                    ws()
                    local k = str()
                    ws()
                    assert(s:sub(i, i) == ":", "bad json object")
                    i = i + 1
                    t[k] = value()
                    ws()
                    local d = s:sub(i, i)
                    i = i + 1
                    if d == "}" then return t end
                    assert(d == ",", "bad json object")
                end
            elseif c == "[" then
                i = i + 1
                local t = {}
                ws()
                if s:sub(i, i) == "]" then i = i + 1 return t end
                while true do
                    t[#t + 1] = value()
                    ws()
                    local d = s:sub(i, i)
                    i = i + 1
                    if d == "]" then return t end
                    assert(d == ",", "bad json array")
                end
            elseif c == '"' then
                return str()
            elseif s:sub(i, i + 3) == "true" then i = i + 4 return true
            elseif s:sub(i, i + 4) == "false" then i = i + 5 return false
            elseif s:sub(i, i + 3) == "null" then i = i + 4 return nil
            else
                local num = s:match("^-?[%d%.eE+-]+", i)
                assert(num, "bad json value")
                i = i + #num
                return tonumber(num)
            end
        end
        return value()
    end,
}

-- chaos: wrap game-facing tables so their calls fail at random ---------------------------------------
local chaos = PROFILE == "chaos"
local function maybeFail()
    if chaos and math.random() < 0.15 then error("chaos: game call failed") end
end

-- fake game ----------------------------------------------------------------------------------------------
local game = {
    money = 5000, facts = {}, flats = {}, warnings = {}, speed = 0, health = 100,
    mounted = true, driver = true, engineOn = true, locked = false, repaired = 0,
    pos = { x = 0, y = 0, z = 0 }, nearby = {},
}

local function Flat(path, value) game.flats[path] = value end
local function Id(name) return { value = name } end
-- A garage of two cars sharing nothing, plus a bike.
for _, r in ipairs({ "Vehicle.v_standard2_archer_hella_player", "Vehicle.v_sport1_rayfield_caliburn_player", "Vehicle.v_sportbike1_yaiba_kusanagi_player" }) do
    local short = r:gsub("Vehicle%.", "")
    Flat(r .. ".vehEngineData", Id("Vehicle.Engine_" .. short))
    Flat("Vehicle.Engine_" .. short .. ".engineMaxTorque", 400)
    local drive = "Vehicle.Drive_" .. short
    Flat(r .. ".vehDriveModelData", Id(drive))
    if short:find("bike") then Flat(r .. ".bikeDriveModelData", Id("Vehicle.BikeLean_" .. short)) end
    Flat(drive .. ".brakingFrictionFactor", 1.5)
    Flat(drive .. ".wheelSetup", Id(drive .. "_wheels"))
    Flat(drive .. "_wheels.frontPreset", Id(drive .. "_front"))
    Flat(drive .. "_wheels.backPreset", Id(drive .. "_back"))
    for _, side in ipairs({ "_front", "_back" }) do
        Flat(drive .. side .. ".frictionMulLateral", 1.0)
        Flat(drive .. side .. ".frictionMulLongitudinal", 1.0)
    end
end
local ORIGINAL = {}
for k, v in pairs(game.flats) do ORIGINAL[k] = v end

local currentRecord = "Vehicle.v_standard2_archer_hella_player"
local entityHash = 1001

local vehicle = {}
function vehicle:GetRecordID() maybeFail() return { value = currentRecord } end
function vehicle:GetEntityID() maybeFail() return { hash = entityHash } end
function vehicle:GetCurrentSpeed() maybeFail() return -game.speed end
function vehicle:IsPlayerDriver() maybeFail() return game.driver end
function vehicle:TurnEngineOn(on) maybeFail() if not game.locked then game.engineOn = on end end
function vehicle:LockVehicleOnState(l) maybeFail() game.locked = l end
function vehicle:ForceBrakesUntilStoppedOrFor(t) maybeFail() end
function vehicle:GetVehicleComponent() maybeFail() return { RepairVehicle = function() game.health = 100 game.repaired = game.repaired + 1 end } end
function vehicle:DestructionResetGrid() end
function vehicle:DestructionResetGlass() end
function vehicle:GetVehiclePS() return { ForcePersistentStateChanged = function() end } end

local player = {}
function player:GetMountedVehicle() maybeFail() return game.mounted and vehicle or nil end
function player:GetWorldPosition() maybeFail() return { x = game.pos.x, y = game.pos.y, z = game.pos.z } end
function player:SetWarningMessage(t) maybeFail() game.warnings[#game.warnings + 1] = t end
function player:GetGame() return {} end

local function pump(x, y, desc)
    local e = {}
    function e:GetEntityID() return { hash = x * 1000 + y } end
    function e:GetWorldPosition() return { x = x, y = y, z = 0 } end
    function e:GetRecordID() return { value = desc } end
    function e:GetClassName() return { value = "gameObject" } end
    return e
end

local bare = PROFILE == "bare"
Game = {
    GetPlayer = function() maybeFail() return player end,
    GetSystemRequestsHandler = function() return { IsPreGame = function() return false end } end,
    GetQuestsSystem = function()
        maybeFail()
        return {
            GetFactStr = function(_, n) return game.facts[n] or 0 end,
            SetFactStr = function(_, n, v)
                check(v == math.floor(v) and v >= -2147483648 and v <= 2147483647, "fact value is a 32-bit integer")
                game.facts[n] = v
            end,
        }
    end,
    GetStatPoolsSystem = function()
        return { GetStatPoolValue = function(_, id, kind, pct) maybeFail() return game.health end }
    end,
    GetTransactionSystem = function()
        if bare then error("no transaction system") end
        return {
            GetItemQuantity = function() maybeFail() return game.money end,
            RemoveItem = function(_, _, _, n) maybeFail() game.money = game.money - n end,
        }
    end,
    GetLocalizedTextByKey = function() return "Archer Hella" end,
    GetTargetingSystem = function()
        return { GetTargetParts = function()
            maybeFail()
            local parts = {}
            for _, e in ipairs(game.nearby) do
                parts[#parts + 1] = { GetComponent = function() return { GetEntity = function() return e end } end }
            end
            return true, parts
        end }
    end,
    GetVehicleSystem = function()
        return { GetPlayerVehicles = function()
            maybeFail()
            return {
                { recordID = { value = "Vehicle.v_standard2_archer_hella_player" } },
                { recordID = { value = "Vehicle.v_sport1_rayfield_caliburn_player" } },
                { recordID = { value = "Vehicle.v_sportbike1_yaiba_kusanagi_player" } },
            }
        end }
    end,
}
Game["TSQ_ALL;"] = function() return {} end
Game.FindEntityByID = function(id) maybeFail() if id and id.hash == entityHash and game.exists ~= false then return vehicle end return nil end
Game.GetTimeSystem = function() return { IsPausedState = function() return game.paused == true end } end
gamedataStatPoolType = { Health = "Health" }
ItemID = { FromTDBID = function(x) return x end }
TweakDBID = { new = function(s) return { value = s } end }
TDBID = { ToStringDEBUG = function(id) return id.value end }
TweakDB = {
    GetFlat = function(_, path) maybeFail() return game.flats[path] end,
    SetFlat = function(_, path, v) maybeFail() game.flats[path] = v return true end,
    Update = function() end,
    GetRecord = function(_, id)
        local name = type(id) == "table" and id.value or id
        return {
            Type = function() return { EnumName = function() return name:find("bike") and "Bike" or "Car" end } end,
            Manufacturer = function() return { EnumName = function() return name:find("rayfield") and "Rayfield" or "Archer" end } end,
            DisplayName = function() return "LocKey#1" end,
        }
    end,
}
if bare then
    vehicle.IsPlayerDriver = nil
    vehicle.LockVehicleOnState = nil
    TweakDB.Update = nil
end

-- ImGui: balanced-scope tracker; every widget returns "unchanged" ------------------------------------
local depth = { window = 0, other = 0 }
local clicks = {}          -- labels to press this frame
local seenLabels = {}
local function label(l) if type(l) == "string" then seenLabels[l] = true end end
local function click(l) label(l) return clicks[l] == true end
ImGui = setmetatable({
    Begin = function(name) label(name) depth.window = depth.window + 1 return true end,
    End = function() depth.window = depth.window - 1 end,
    BeginTabBar = function() depth.other = depth.other + 1 return true end,
    EndTabBar = function() depth.other = depth.other - 1 end,
    BeginTabItem = function(l) label(l) depth.other = depth.other + 1 return true end,   -- every tab drawn
    EndTabItem = function() depth.other = depth.other - 1 end,
    BeginCombo = function(l) label(l) return false end,
    TreeNode = function(l) label(l) depth.other = depth.other + 1 return true end,
    TreePop = function() depth.other = depth.other - 1 end,
    PushID = function() depth.other = depth.other + 1 end,
    PopID = function() depth.other = depth.other - 1 end,
    PushStyleColor = function() depth.other = depth.other + 1 end,
    PopStyleColor = function(n) depth.other = depth.other - (n or 1) end,
    Button = function(l) return click(l) end,
    SmallButton = function(l) return click(l) end,
    Checkbox = function(l, v) label(l) return v, false end,
    SliderFloat = function(l, v) label(l) return v, false end,
    SliderInt = function(l, v) label(l) return v, false end,
    Selectable = function() return false end,
    IsItemHovered = function() return false end,
}, { __index = function() return function() end end })
ImGuiCond = { Always = 1, FirstUseEver = 4 }
ImGuiCol = { PlotHistogram = 40 }
ImGuiWindowFlags = setmetatable({}, { __index = function() return 1 end })
GetDisplayResolution = function() return 1920, 1080 end

-- CET registration ------------------------------------------------------------------------------------
local events, hotkeys = {}, {}
registerForEvent = function(name, fn) events[name] = fn end
registerHotkey = function(id, desc, fn) hotkeys[id] = fn end
registerInput = function(id, desc, fn) hotkeys[id] = fn end
print = function(...) local s = table.concat({ ... }, " ") if s:find("update:") or s:find("hud:") or s:find("settings:") then realPrint(s) end end

local function call(name, ...)
    local fn = events[name]
    if not fn then return end
    local ok, err = pcall(fn, ...)
    check(ok, name .. " escaped an error: " .. tostring(err))
    check(depth.window == 0 and depth.other == 0, name .. " left ImGui unbalanced")
    depth.window, depth.other = 0, 0
end

-- Load the mod ------------------------------------------------------------------------------------------
local chunk = assert(loadfile("init.lua"))
local ok, err = pcall(chunk)
check(ok, "init.lua loads: " .. tostring(err))
call("onInit")

local function frames(n, dt, overlay)
    for _ = 1, n do
        call("onUpdate", dt or 1 / 60)
        call("onDraw")
    end
end

-- Scenarios ---------------------------------------------------------------------------------------------
call("onOverlayOpen")
frames(5)
for _, l in ipairs({ "Vehicle Overhaul", "Mod enabled##enabled", "Litres per 100 km##car_per100", "Power##sport_power" }) do
    check(seenLabels[l], "settings window draws " .. l)
end

-- Handling: the garage got its class multipliers. Make sport power 1.5 and check the Rayfield engine.
local Config = package.loaded["modules/config"]
local State = package.loaded["modules/state"]
check(Config ~= nil and State ~= nil, "modules are loaded")
if PROFILE == "full" then
    Config.Set("sport_power", 1.5)
    frames(90)    -- settings settle for a second, then handling is applied
    check(math.abs(game.flats["Vehicle.Engine_v_sport1_rayfield_caliburn_player.engineMaxTorque"] - 600) < 0.01,
        "sport power multiplier applied to the Rayfield engine")
    check(game.flats["Vehicle.Engine_v_standard2_archer_hella_player.engineMaxTorque"] == 400, "car engine unchanged")
end

-- Drive 2 km at 25 m/s.
game.speed = 25
frames(80 * 60, 1 / 60)
local key = "Vehicle.v_standard2_archer_hella_player"
local st = State.vehicles[key]
check(st ~= nil, "vehicle state exists")
if PROFILE == "full" and st then
    local expected = 50 * 0.70 - 2.0 * 9.0 / 100     -- start fuel minus 2 km at 9 L/100 km (cruising, little wear)
    check(math.abs(st.fuel - expected) < 0.05, ("fuel after 2 km: %.3f (expected about %.3f)"):format(st.fuel, expected))
    check(math.abs(st.km - 2.0) < 0.01, ("odometer %.3f km"):format(st.km))
    check(st.cond < 100 and st.cond > 99.5, ("condition after 2 km: %.3f"):format(st.cond))
    local factCount = 0
    for _ in pairs(game.facts) do factCount = factCount + 1 end
    check(factCount == 3, "fuel, condition and km written as quest facts")
end

-- Crash damage lowers condition.
game.health = 60
frames(2)
if PROFILE == "full" and st then check(st.cond < 80, ("crash wear: condition %.1f"):format(st.cond)) end

-- Run dry: the engine is cut and stays cut.
if st then st.fuel = 0.0005 end
frames(120)
if PROFILE == "full" then
    check(game.engineOn == false and game.locked == true, "empty tank cuts and locks the engine")
    local saw = false
    for _, w in ipairs(game.warnings) do if w:find("Out of fuel") then saw = true end end
    check(saw, "out-of-fuel message shown")
end

-- Roadside delivery away from stations (3x price).
game.speed = 0
local before = game.money
hotkeys.vo_service()
frames(2)
if PROFILE == "full" and st then
    check(st.fuel > 49, ("roadside delivery filled the tank: %.2f"):format(st.fuel))
    check(before - game.money == math.ceil(50 * 4.0 * 3), ("roadside price paid: %d"):format(before - game.money))
    check(game.engineOn == true and game.locked == false, "engine given back after refuelling")
end

-- A pump nearby becomes a station; repair there.
game.nearby = { pump(10, 5, "Devices.FuelDispenser") }
frames(4 * 60)
local Stations = package.loaded["modules/stations"]
if PROFILE == "full" then
    check(#Stations.list == 1, "fuel pump found as a station")
    before = game.money
    clicks["Repair 40% for 1000 eddies##repair"] = nil
    hotkeys.vo_service()
    frames(2)
    check(st.cond == 100, "repaired at the station")
    check(game.repaired >= 1 and game.health == 100, "vehicle body repaired")
    check(before - game.money > 0, "repair was paid")
end

-- Not enough money: nothing free.
game.money = 0
if st then st.fuel = 10 end
hotkeys.vo_service()
frames(2)
if PROFILE == "full" and st then check(st.fuel == 10 or st.fuel < 10, "no eddies, no fuel") end

-- Getting out, a passenger seat, another save's facts.
game.mounted = false
frames(10)
game.mounted = true
game.driver = false
frames(10)
game.driver = true
entityHash = 2002
for k in pairs(game.facts) do game.facts[k] = nil end
frames(10)

if PROFILE == "full" then
    -- Bikes: brakes come from vehDriveModelData like every other class.
    Config.Set("bike_brakes", 2.0)
    frames(90)
    check(game.flats["Vehicle.Drive_v_sportbike1_yaiba_kusanagi_player.brakingFrictionFactor"] == 3.0,
        "bike brake multiplier applied through vehDriveModelData")

    -- Run dry, get out, turn fuel off: the parked car must not stay locked.
    st = State.vehicles[key]
    st.fuel = 0.0005
    game.speed = 25
    frames(120)
    check(game.locked == true, "empty tank locks the engine (2)")
    game.mounted = false
    frames(5)
    check(game.locked == false, "getting out of a dry car releases the engine lock")

    -- Coming back to a dry car and turning the fuel system off gives the engine back.
    game.mounted = true
    frames(5)
    Config.Set("fuel", false)
    frames(5)
    check(game.locked == false and game.engineOn == true, "fuel system off: engine given back")
    Config.Set("fuel", true)
    st.fuel = 20
    frames(5)

    -- A save is loaded while driving: its facts win over this session's numbers.
    frames(4 * 60)
    for name in pairs(game.facts) do
        if name:sub(-2) == "_f" then game.facts[name] = 1234 + 1 end   -- 12.34 L in that save
    end
    frames(4 * 60)
    check(math.abs(State.vehicles[key].fuel - 12.34) < 0.3,
        ("fuel taken from the loaded save: %.2f"):format(State.vehicles[key].fuel))

    -- A stall runs out even when wear is switched off during it.
    State.vehicles[key].cond = 0
    math.randomseed(7)
    local stalled = false
    for _ = 1, 600 do
        frames(60)
        if game.engineOn == false then stalled = true break end
    end
    check(stalled, "a worn engine stalls")
    Config.Set("wear", false)
    frames(5 * 60)
    check(game.engineOn == true, "stall ends after wear is switched off")
    Config.Set("wear", true)
    State.vehicles[key].cond = 100

    -- A car the player does not own: its own tank, nothing saved.
    local factsBefore = 0
    for _ in pairs(game.facts) do factsBefore = factsBefore + 1 end
    currentRecord = "Vehicle.v_standard2_villefort_cortes_police"
    entityHash = 3003
    frames(60)
    check(State.vehicles[currentRecord] == nil, "a stolen car is not saved per model")
    local factsAfter = 0
    for _ in pairs(game.facts) do factsAfter = factsAfter + 1 end
    check(factsAfter == factsBefore, "a stolen car writes no facts")
    local temp = State.temp["car:3003"]
    check(temp ~= nil and temp.fuel > 0, "a stolen car gets a temporary tank")
    currentRecord = key
    entityHash = 1001
    frames(10)

    -- HUD is hidden in menus.
    game.paused = true
    frames(30)
    seenLabels["##VehicleOverhaulHud"] = nil
    frames(2)
    check(not seenLabels["##VehicleOverhaulHud"], "HUD hidden while paused")
    game.paused = false
    frames(30)
    check(seenLabels["##VehicleOverhaulHud"], "HUD shown while driving")
end

-- Turning the mod off restores every TweakDB value.
Config.Set("enabled", false)
frames(5)
if PROFILE == "full" then
    local same = true
    for k, v in pairs(ORIGINAL) do if game.flats[k] ~= v then same = false end end
    check(same, "disabling restores the game's handling values")
end
Config.Set("enabled", true)
frames(90)

call("onOverlayClose")
frames(5)
call("onShutdown")
check(io.open("config.json") ~= nil, "config.json written")
check(io.open("vehicles.json") ~= nil, "vehicles.json written")

-- The files written can be read again.
State.Load()
if PROFILE == "full" then check(State.vehicles[key] ~= nil, "vehicles.json reloads") end

if failures > 0 then
    realPrint(("%d check(s) failed [%s]"):format(failures, PROFILE))
    os.exit(1)
end
realPrint(("all %d checks passed [%s]"):format(checks, PROFILE))
os.exit(0)

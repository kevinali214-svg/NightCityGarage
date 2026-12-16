-- Night City Garage :: config
-- Every tunable is listed once in SCHEMA: its default, its range and how the settings window shows it.
-- The settings window draws itself from this list, so a new tunable needs exactly one line here.
-- Persisted to config.json in the mod folder (written atomically: temp file, then moved into place).

local Config = {}
local FILE = "config.json"
local BACKUP = "config.bak.json"
local TEMP = "config.tmp.json"

local CLASSES = { "car", "bike", "truck", "sport" }
Config.CLASSES = CLASSES
Config.CLASS_LABELS = { car = "Cars", bike = "Bikes", truck = "Trucks & vans", sport = "Sports cars" }

-- type: "bool" checkbox, "float"/"int" slider, "choice" combo (options = list of labels, value = index)
local SCHEMA = {
    -- General
    { section = "General", key = "enabled", type = "bool", default = true, label = "Mod enabled",
      tip = "Off: nothing drains, wears or changes. Handling goes back to the game's own." },
    { section = "General", key = "notifications", type = "bool", default = true, label = "On-screen messages",
      tip = "Game-style messages: low fuel, empty tank, refuelled, repaired, station found." },

    -- HUD
    { section = "HUD", key = "hud", type = "bool", default = true, label = "Dashboard HUD",
      tip = "Fuel and condition gauges next to the game's speedometer while you drive.\nHidden by itself in menus, the map, photo mode, scenes and braindances." },
    { section = "HUD", key = "hudCorner", type = "choice", default = 4, label = "Anchor",
      options = { "Top left", "Top right", "Bottom left", "Bottom right" },
      tip = "Which screen corner the gauges hang from. Bottom right sits beside the game's speedometer." },
    { section = "HUD", key = "hudOffsetX", type = "float", default = 0.0, min = -50.0, max = 50.0, label = "Move left / right (%)",
      tip = "Nudges the gauges sideways, in % of the screen width." },
    { section = "HUD", key = "hudOffsetY", type = "float", default = 0.0, min = -50.0, max = 50.0, label = "Move up / down (%)",
      tip = "Nudges the gauges up (negative) or down (positive), in % of the screen height." },
    { section = "HUD", key = "hudScale", type = "float", default = 1.0, min = 0.6, max = 2.0, label = "HUD scale",
      tip = "Size of the gauges. They already follow your screen resolution; this is on top of that." },
    { section = "HUD", key = "hudShade", type = "float", default = 0.25, min = 0.0, max = 0.35, label = "Backing shade",
      tip = "The faint dark shade behind the gauges (0 = none)." },
    { section = "HUD", key = "hudRange", type = "bool", default = true, label = "Show estimated range",
      tip = "Kilometres left in the tank at this vehicle's average consumption." },
    { section = "HUD", key = "hudPrompt", type = "bool", default = true, label = "Station prompt",
      tip = "At a gas station: a game-style prompt with the price of a fill-up or repair." },
    { section = "HUD", key = "hudKey", type = "choice", default = 1, label = "Key shown in the prompt",
      options = { "KEY", "F1", "F2", "F3", "F4", "F5", "F6", "F7", "F8", "F9", "F10", "F11", "F12", "B", "G", "H", "J", "K", "L", "N", "O", "P", "T", "U", "V", "X", "Y", "Z", "ALT", "CTRL", "SHIFT" },
      tip = "CET does not tell mods which key you bound, so pick the one you gave 'Refuel / repair' in CET's Bindings." },
    { section = "HUD", key = "hudAnimate", type = "bool", default = true, label = "Animations",
      tip = "Fades, easing gauges and the low-fuel pulse." },

    -- Fuel
    { section = "Fuel", key = "fuel", type = "bool", default = true, label = "Fuel system",
      tip = "Tanks drain while you drive; an empty tank stops the engine." },
    { section = "Fuel", key = "fuelRate", type = "float", default = 1.0, min = 0.1, max = 5.0, label = "Consumption multiplier",
      tip = "1 = the per-class figures below. 2 = tanks empty twice as fast." },
    { section = "Fuel", key = "fuelThrottle", type = "float", default = 0.6, min = 0.0, max = 2.0, label = "Hard driving penalty",
      tip = "Extra consumption at high speed and when accelerating hard (0 = none)." },
    { section = "Fuel", key = "fuelIdle", type = "float", default = 0.03, min = 0.0, max = 0.5, label = "Idle use (litres / minute)",
      tip = "Fuel used while sitting in the driver's seat without moving." },
    { section = "Fuel", key = "fuelLowWarn", type = "int", default = 10, min = 0, max = 50, label = "Low fuel warning at (%)",
      tip = "Below this the gauge turns red and pulses, and a LOW FUEL message shows once. (Amber from 25%.)" },
    { section = "Fuel", key = "fuelPrice", type = "float", default = 4.0, min = 0.0, max = 50.0, label = "Price per litre (eddies)",
      tip = "What a litre costs at a gas station." },
    { section = "Fuel", key = "stationRadius", type = "int", default = 25, min = 5, max = 100, label = "Gas station range (m)",
      tip = "How close to a station's pumps you must stop to refuel." },
    { section = "Fuel", key = "startFuel", type = "int", default = 70, min = 1, max = 100, label = "New vehicle starts at (%)",
      tip = "Fuel in a vehicle the mod has not seen before." },
    { section = "Fuel", key = "roadside", type = "bool", default = true, label = "Roadside delivery",
      tip = "Away from any known station, the refuel key orders fuel brought to you at a higher price." },
    { section = "Fuel", key = "roadsideMult", type = "float", default = 3.0, min = 1.0, max = 10.0, label = "Roadside price multiplier",
      tip = "Roadside delivery costs the station price times this." },

    -- Wear
    { section = "Wear", key = "wear", type = "bool", default = true, label = "Wear system",
      tip = "Vehicles wear with distance and damage, lose performance and need repairs." },
    { section = "Wear", key = "wearPerKm", type = "float", default = 0.15, min = 0.0, max = 2.0, label = "Wear per km (%)",
      tip = "Condition lost per kilometre driven." },
    { section = "Wear", key = "wearDamage", type = "float", default = 0.5, min = 0.0, max = 2.0, label = "Crash damage to wear",
      tip = "Condition lost per 1% of the vehicle's health lost in crashes and gunfire." },
    { section = "Wear", key = "wearFloor", type = "int", default = 60, min = 10, max = 100, label = "Performance at 0% condition (%)",
      tip = "A worn-out vehicle keeps this share of its power and grip (applies the next time it is summoned)." },
    { section = "Wear", key = "repairPrice", type = "float", default = 25.0, min = 0.0, max = 500.0, label = "Repair price per 1% (eddies)",
      tip = "A repair from 40% to 100% costs 60 times this." },
    { section = "Wear", key = "repairHealth", type = "bool", default = true, label = "Repair also fixes body damage",
      tip = "Restores the vehicle's health and visible damage when you pay for a repair." },
    { section = "Wear", key = "wearStalls", type = "bool", default = true, label = "Worn engines stall",
      tip = "Below 35% condition the engine sometimes dies for a few seconds. More often the worse it gets." },
    { section = "Wear", key = "wearFuel", type = "int", default = 25, min = 0, max = 100, label = "Extra fuel use at 0% condition (%)",
      tip = "A worn engine burns more: this much extra at 0% condition, less as it gets better." },

    -- Handling
    { section = "Handling", key = "handling", type = "bool", default = true, label = "Per-class handling",
      tip = "Written into the game's vehicle data. Shows on vehicles that spawn afterwards: summon your car again." },
}

-- Per class numbers: tank size, consumption and the three handling multipliers.
local CLASS_DEFAULTS = {
    car   = { tank = 50,  per100 = 9.0,  power = 1.00, brakes = 1.00, grip = 1.00 },
    bike  = { tank = 15,  per100 = 4.5,  power = 1.00, brakes = 1.00, grip = 1.00 },
    truck = { tank = 90,  per100 = 18.0, power = 1.00, brakes = 1.00, grip = 1.00 },
    sport = { tank = 60,  per100 = 14.0, power = 1.00, brakes = 1.00, grip = 1.00 },
}
local CLASS_FIELDS = {
    { field = "tank",   type = "int",   min = 5,   max = 200, label = "Tank size (litres)", section = "Fuel",
      tip = "How much fuel a full tank holds." },
    { field = "per100", type = "float", min = 1,   max = 60,  label = "Litres per 100 km",  section = "Fuel",
      tip = "Consumption when cruising; hard driving adds to it." },
    { field = "power",  type = "float", min = 0.5, max = 2.0, label = "Power",              section = "Handling",
      tip = "Engine torque multiplier (1 = the game's own)." },
    { field = "brakes", type = "float", min = 0.5, max = 2.0, label = "Brakes",             section = "Handling",
      tip = "Braking strength multiplier (1 = the game's own)." },
    { field = "grip",   type = "float", min = 0.5, max = 2.0, label = "Grip",               section = "Handling",
      tip = "Tyre grip multiplier, sideways and forwards (1 = the game's own)." },
}
for _, cls in ipairs(CLASSES) do
    for _, f in ipairs(CLASS_FIELDS) do
        SCHEMA[#SCHEMA + 1] = {
            section = f.section, class = cls, key = cls .. "_" .. f.field, type = f.type,
            default = CLASS_DEFAULTS[cls][f.field], min = f.min, max = f.max, label = f.label, tip = f.tip,
        }
    end
end

Config.SCHEMA = SCHEMA
Config.SECTIONS = { "General", "HUD", "Fuel", "Wear", "Handling" }

local BY_KEY = {}
for _, e in ipairs(SCHEMA) do BY_KEY[e.key] = e end

local function Defaults()
    local s = {}
    for _, e in ipairs(SCHEMA) do s[e.key] = e.default end
    return s
end

---Puts one value back inside what the schema allows (wrong type, NaN, out of range).
local function Clean(entry, v)
    if entry.type == "bool" then
        if type(v) ~= "boolean" then return entry.default end
        return v
    end
    if type(v) ~= "number" or v ~= v then return entry.default end
    if entry.type == "choice" then
        v = math.floor(v + 0.5)
        if v < 1 or v > #entry.options then return entry.default end
        return v
    end
    if entry.type == "int" then v = math.floor(v + 0.5) end
    return math.max(entry.min, math.min(entry.max, v))
end

Config.data = Defaults()
Config.dirty = false
Config.loadError = nil
Config.revision = 0         -- goes up on every change
Config.handlingRevision = 0 -- goes up only when a setting that feeds the vehicles' handling changes
Config.changedAt = 0        -- os.clock() of the last change (saving waits until changes stop)

local function FeedsHandling(key)
    return key == "enabled" or key == "handling" or key == "wear" or key == "wearFloor"
        or key:match("_power$") or key:match("_brakes$") or key:match("_grip$")
end

local function ReadFile(path)
    local f = io.open(path, "r")
    if not f then return nil, nil end
    local text = f:read("*a")
    f:close()
    local ok, decoded = pcall(json.decode, text)
    if ok and type(decoded) == "table" then return decoded, text end
    return nil, text
end

local function WriteFile(path, text)
    local f = io.open(path, "w")
    if not f then return false end
    local ok = pcall(function() f:write(text) end)
    f:close()
    return ok
end

function Config.Load()
    Config.loadError = nil
    local raw, text = ReadFile(FILE)
    if not raw then
        if type(text) == "string" and text:match("%S") then
            pcall(WriteFile, "config.bad.json", text)
            Config.loadError = "config.json could not be read; kept as config.bad.json."
        end
        raw = ReadFile(BACKUP)
        if raw then Config.dirty = true end
    end
    local settings = type(raw) == "table" and type(raw.settings) == "table" and raw.settings or {}
    local data = {}
    for _, e in ipairs(SCHEMA) do data[e.key] = Clean(e, settings[e.key]) end
    Config.data = data
    return data
end

function Config.Save()
    local ok, text = pcall(json.encode, { schema = 1, settings = Config.data })
    if not ok or type(text) ~= "string" then return false end
    local moved = false
    if type(os) == "table" and os.rename and os.remove and WriteFile(TEMP, text) then
        moved = pcall(function()
            os.remove(BACKUP)
            os.rename(FILE, BACKUP)          -- fails on the first save, when there is no file yet
            assert(os.rename(TEMP, FILE))
        end)
        if not moved then pcall(os.remove, TEMP) end
    end
    if not moved and not WriteFile(FILE, text) then return false end
    Config.dirty = false
    return true
end

---Sets one value (cleaned) and marks the config for saving.
function Config.Set(key, v)
    local e = BY_KEY[key]
    if not e then return end
    v = Clean(e, v)
    if Config.data[key] ~= v then
        Config.data[key] = v
        Config.dirty = true
        Config.revision = Config.revision + 1
        Config.changedAt = os.clock()
        if FeedsHandling(key) then Config.handlingRevision = Config.handlingRevision + 1 end
    end
end

function Config.ByKey(key)
    return BY_KEY[key]
end

function Config.Get(key)
    return Config.data[key]
end

---Value for a vehicle class, e.g. Config.Class("bike", "tank").
function Config.Class(cls, field)
    local v = Config.data[(cls or "car") .. "_" .. field]
    if v == nil then v = Config.data["car_" .. field] end
    return v
end

function Config.Reset()
    Config.data = Defaults()
    Config.dirty = true
    Config.revision = Config.revision + 1
    Config.handlingRevision = Config.handlingRevision + 1
    Config.changedAt = os.clock()
end

---Puts one section's settings back to their defaults.
---@param class string|false|nil  a class name: only its settings; false: only the plain ones; nil: all
function Config.ResetSection(section, class)
    for _, e in ipairs(SCHEMA) do
        local match = class == nil or (class == false and e.class == nil) or (class and e.class == class)
        if e.section == section and match then Config.Set(e.key, e.default) end
    end
end

---Saves once nothing has changed for a second (a dragged slider changes a value every frame).
function Config.Tick()
    if Config.dirty and os.clock() - Config.changedAt >= 1 then Config.Save() end
end

return Config

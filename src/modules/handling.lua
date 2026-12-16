-- Night City Garage :: handling
-- Per-class multipliers written into the vehicles' TweakDB records:
--   power   engine record   .engineMaxTorque
--   brakes  drive model     .brakingFrictionFactor
--   grip    wheel presets   .frictionMulLateral / .frictionMulLongitudinal (front and back)
-- The game reads these when a vehicle spawns, so a change shows on vehicles that appear afterwards
-- (summon your car again). Engine / drive / wheel records are shared between models: the first class
-- that claims a shared record sets it, so a bike tweak can never land on a car through a shared record.
-- Every original value is remembered and written back by Restore.

local V = require("modules/vehicle")
local Config = require("modules/config")

local Handling = {}

local original = {}     -- [flat path] = game's own value
local owner = {}        -- [flat path] = class that set it
local applied = {}      -- [record name] = signature of what was applied
local touched = {}      -- [sub-record name] = true (for TweakDB:Update)

-- Each target: how to reach the sub-record from the vehicle record, the field, and which multiplier.
local TARGETS = {
    { chain = { "vehEngineData" },                          field = "engineMaxTorque",         mult = "power" },
    { chain = { "vehDriveModelData" },                      field = "brakingFrictionFactor",   mult = "brakes" },
    { chain = { "vehDriveModelData", "wheelSetup", "frontPreset" }, field = "frictionMulLateral",      mult = "grip" },
    { chain = { "vehDriveModelData", "wheelSetup", "frontPreset" }, field = "frictionMulLongitudinal", mult = "grip" },
    { chain = { "vehDriveModelData", "wheelSetup", "backPreset" },  field = "frictionMulLateral",      mult = "grip" },
    { chain = { "vehDriveModelData", "wheelSetup", "backPreset" },  field = "frictionMulLongitudinal", mult = "grip" },
}
-- (Bikes use vehDriveModelData too; their bikeDriveModelData only holds lean and balance values.)

local usage = {}        -- [flat path] = how many owned vehicles use it (from the last ApplyOwned)

local function Resolve(record, chain)
    local name = record
    for _, link in ipairs(chain) do
        name = V.FlatName(name .. "." .. link)
        if not name then return nil end
    end
    return name
end

---Writes the class multipliers into one vehicle's records. The wear factor is added to power and grip
---only where a record belongs to this one owned vehicle: a shared engine or wheel record would pass one
---car's wear on to the others and to traffic of the same model.
---@param perf number 0..1 from wear (1 = as new)
function Handling.Apply(record, cls, perf)
    if not record then return end
    perf = perf or 1
    local sig = ("%s|%.3f|%.3f|%.3f|%.2f"):format(cls, Config.Class(cls, "power"), Config.Class(cls, "brakes"), Config.Class(cls, "grip"), perf)
    if applied[record] == sig then return end
    for _, t in ipairs(TARGETS) do
        local sub = Resolve(record, t.chain)
        if sub then
            local path = sub .. "." .. t.field
            if owner[path] == nil or owner[path] == cls then
                if original[path] == nil then original[path] = V.GetFlat(path) end
                local base = original[path]
                if base then
                    local m = Config.Class(cls, t.mult)
                    if t.mult ~= "brakes" and usage[path] == 1 then m = m * perf end
                    if V.SetFlat(path, base * m) then
                        owner[path] = cls
                        touched[sub] = true
                    end
                end
            end
        end
    end
    applied[record] = sig
    for sub in pairs(touched) do V.UpdateRecord(sub) end
    touched = {}
end

---Applies to every vehicle the player owns (the wear factor of each comes from perfOf(record)).
function Handling.ApplyOwned(perfOf)
    usage = {}
    for _, key in ipairs(V.OwnedKeys()) do
        local seen = {}
        for _, t in ipairs(TARGETS) do
            local sub = Resolve(key, t.chain)
            if sub then
                local path = sub .. "." .. t.field
                if not seen[path] then
                    seen[path] = true
                    usage[path] = (usage[path] or 0) + 1
                end
            end
        end
    end
    for _, key in ipairs(V.OwnedKeys()) do
        Handling.Apply(key, V.ClassOf(key), perfOf(key))
    end
end

---Puts every changed value back to the game's own.
function Handling.Restore()
    local subs = {}
    for path, value in pairs(original) do
        if value ~= nil then
            V.SetFlat(path, value)
            subs[path:match("^(.*)%.[^%.]+$") or path] = true
        end
    end
    for sub in pairs(subs) do V.UpdateRecord(sub) end
    original, owner, applied = {}, {}, {}
end

---Forgets what was applied, so the next Apply writes again (after a settings change).
function Handling.Invalidate()
    applied = {}
end

return Handling

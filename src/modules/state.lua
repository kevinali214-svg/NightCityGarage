-- Night City Garage :: per-vehicle state
-- Fuel, condition and odometer for each vehicle the player has driven.
--
-- CET has no hook into the game's save files, so state is kept in two places:
--   1. vehicles.json in the mod folder: the working copy, written a few seconds after a change.
--   2. Quest facts (integers the game stores inside each save): fuel, condition and km per vehicle.
--      When a save is loaded, the facts in that save win, so loading an older save brings back the
--      fuel and condition you had at that time. A vehicle with no facts yet falls back to vehicles.json.
-- Vehicles are keyed by their TweakDB record (player-owned vehicles are one per record).
-- Vehicles the player does not own (stolen, borrowed, quest cars) share their record with all traffic of
-- that model, so they get a temporary entry per car instead, which is never saved.

local State = {}

local FILE = "vehicles.json"
local TEMP = "vehicles.tmp.json"
local BACKUP = "vehicles.bak.json"

State.vehicles = {}     -- [key] = { fuel = litres, cond = 0..100, km = number }   (owned, saved)
State.temp = {}         -- [entity hash] = same fields, for vehicles that are not the player's (not saved)
local lastWritten = {}  -- [key] = the fuel fact value this session last wrote
State.dirty = false
local saveTimer = 0

local function ReadFile(path)
    local f = io.open(path, "r")
    if not f then return nil end
    local text = f:read("*a")
    f:close()
    local ok, decoded = pcall(json.decode, text)
    if ok and type(decoded) == "table" then return decoded end
    return nil
end

local function WriteFile(path, text)
    local f = io.open(path, "w")
    if not f then return false end
    local ok = pcall(function() f:write(text) end)
    f:close()
    return ok
end

local function Num(v, lo, hi, default)
    if type(v) ~= "number" or v ~= v then return default end
    return math.max(lo, math.min(hi, v))
end

function State.Load()
    local raw = ReadFile(FILE) or ReadFile(BACKUP) or {}
    local list = type(raw.vehicles) == "table" and raw.vehicles or {}
    State.vehicles = {}
    for key, v in pairs(list) do
        if type(key) == "string" and type(v) == "table" then
            State.vehicles[key] = {
                fuel = Num(v.fuel, 0, 1000, nil),
                cond = Num(v.cond, 0, 100, 100),
                km = Num(v.km, 0, 1e7, 0),
            }
        end
    end
end

function State.Save()
    local ok, text = pcall(json.encode, { schema = 1, vehicles = State.vehicles })
    if not ok or type(text) ~= "string" then return false end
    local moved = false
    if type(os) == "table" and os.rename and os.remove and WriteFile(TEMP, text) then
        moved = pcall(function()
            os.remove(BACKUP)
            os.rename(FILE, BACKUP)
            assert(os.rename(TEMP, FILE))
        end)
        if not moved then pcall(os.remove, TEMP) end
    end
    if not moved and not WriteFile(FILE, text) then return false end
    State.dirty = false
    return true
end

---Writes vehicles.json at most every few seconds while things change.
function State.Tick(dt)
    if not State.dirty then return end
    saveTimer = saveTimer + dt
    if saveTimer >= 5 then
        saveTimer = 0
        State.Save()
    end
end

-- Quest facts --------------------------------------------------------------------------------------
-- Names are short and made of the record's hash so they fit the game's fact naming.
-- Stored as integers: fuel in centilitres + 1, condition in hundredths of a % + 1, km in tenths + 1
-- (the +1 tells "never written" (0) from a real zero).

local function FactBase(key)
    -- A stable short id for the record name (djb2 over the string, kept in 31 bits).
    local h = 5381
    for i = 1, #key do h = (h * 33 + key:byte(i)) % 2147483647 end
    return "vo_" .. h
end

local function GetFact(name)
    local ok, v = pcall(function() return Game.GetQuestsSystem():GetFactStr(name) end)
    if ok and type(v) == "number" then return v end
    return 0
end

local function SetFact(name, value)
    pcall(function() Game.GetQuestsSystem():SetFactStr(name, math.floor(value)) end)
end

---Copies one vehicle's state into the current game's facts (they are saved with the next save).
function State.WriteFacts(key)
    local v = State.vehicles[key]
    if not v then return end
    local base = FactBase(key)
    local f = math.floor((v.fuel or 0) * 100 + 0.5) + 1
    SetFact(base .. "_f", f)
    lastWritten[key] = f
    SetFact(base .. "_c", math.floor(v.cond * 100 + 0.5) + 1)
    SetFact(base .. "_k", math.min(2000000000, math.floor(v.km * 10 + 0.5) + 1))
end

---True when the game's fact no longer holds what this session wrote: a save was loaded since.
function State.FactsChanged(key)
    local mine = lastWritten[key]
    if mine == nil then return false end
    return GetFact(FactBase(key) .. "_f") ~= mine
end

---Takes a vehicle's state from the loaded save, if that save has it. Returns true if it did.
function State.ReadFacts(key)
    local base = FactBase(key)
    lastWritten[key] = nil
    local f, c, k = GetFact(base .. "_f"), GetFact(base .. "_c"), GetFact(base .. "_k")
    if f <= 0 and c <= 0 then return false end
    local v = State.vehicles[key] or {}
    if f > 0 then v.fuel = (f - 1) / 100 end
    if c > 0 then v.cond = Num((c - 1) / 100, 0, 100, 100) end
    if k > 0 then v.km = (k - 1) / 10 end
    v.cond = v.cond or 100
    v.km = v.km or 0
    State.vehicles[key] = v
    State.dirty = true
    return true
end

---State of one vehicle, created on first sight.
---@param tank number litres, used for a new vehicle's starting fuel
---@param startPct number
---@param tempId string|nil  set for a vehicle that is not the player's: a temporary entry for that car
function State.Get(key, tank, startPct, tempId)
    local store, id = State.vehicles, key
    if tempId then store, id = State.temp, tempId end
    local v = store[id]
    if not v then
        v = { fuel = tank * startPct / 100, cond = 100, km = 0 }
        store[id] = v
        if not tempId then State.dirty = true end
    end
    if type(v.fuel) ~= "number" then v.fuel = tank * startPct / 100 end
    if v.fuel > tank then v.fuel = tank end
    return v
end

function State.Touch()
    State.dirty = true
end

---A new game session: temporary vehicles are gone, and facts must be read again.
function State.NewSession()
    State.temp = {}
    lastWritten = {}
end

return State

-- Night City Garage :: gas stations
-- The game has no list of gas stations a script can read (no map pins, no coordinates in its data).
-- So stations are found the way a driver finds them: by the pumps. While you drive, objects within
-- SCAN_RADIUS are checked every few seconds; a fuel pump makes that spot a known station, saved in
-- stations.json so it can be found again. You can also mark any spot as a station yourself.

local V = require("modules/vehicle")

local Stations = {}

local FILE = "stations.json"
local SCAN_RADIUS = 40
local MERGE = 60            -- pumps closer than this to a known station belong to it
local PUMP_WORDS = { "fueldispenser", "fuel_dispenser", "fuel_dispener", "gas_pump", "gaspump", "fuelpump", "fuel_pump" }

Stations.list = {}          -- { name, x, y, z, custom = bool, pumps = { {x,y,z}, ... } }
local MAX_PUMPS = 12        -- pumps remembered per station; range is measured to the closest one
Stations.lastScan = {}      -- what the last debug scan saw (for the Stations tab)
local dirty = false

local function Dist(a, b)
    local dx, dy, dz = a.x - b.x, a.y - b.y, a.z - b.z
    return math.sqrt(dx * dx + dy * dy + dz * dz)
end

function Stations.Load()
    Stations.list = {}
    local f = io.open(FILE, "r")
    if not f then return end
    local text = f:read("*a")
    f:close()
    local ok, data = pcall(json.decode, text)
    if not ok or type(data) ~= "table" or type(data.stations) ~= "table" then return end
    for _, s in ipairs(data.stations) do
        if type(s) == "table" and type(s.x) == "number" and type(s.y) == "number" and type(s.z) == "number" then
            local pumps = {}
            if type(s.pumps) == "table" then
                for _, p in ipairs(s.pumps) do
                    if type(p) == "table" and type(p.x) == "number" and type(p.y) == "number" and type(p.z) == "number"
                        and #pumps < MAX_PUMPS then
                        pumps[#pumps + 1] = { x = p.x, y = p.y, z = p.z }
                    end
                end
            end
            Stations.list[#Stations.list + 1] = {
                name = type(s.name) == "string" and s.name ~= "" and s.name or ("Station " .. (#Stations.list + 1)),
                x = s.x, y = s.y, z = s.z, custom = s.custom == true, pumps = pumps,
            }
        end
    end
end

function Stations.Save()
    if not dirty then return end
    local ok, text = pcall(json.encode, { schema = 1, stations = Stations.list })
    if not ok then return end
    local f = io.open(FILE, "w")
    if not f then return end
    pcall(function() f:write(text) end)
    f:close()
    dirty = false
end

local function Known(pos)
    for _, s in ipairs(Stations.list) do
        if Dist(s, pos) < MERGE then return s end
    end
    return nil
end

---Distance from pos to a station: to its closest pump, or to its marked spot.
local function StationDist(s, pos)
    local best = Dist(s, pos)
    for _, p in ipairs(s.pumps or {}) do
        local d = Dist(p, pos)
        if d < best then best = d end
    end
    return best
end

local function AddPump(s, pos)
    s.pumps = s.pumps or {}
    if #s.pumps >= MAX_PUMPS then return end
    for _, p in ipairs(s.pumps) do
        if Dist(p, pos) < 3 then return end
    end
    s.pumps[#s.pumps + 1] = { x = pos.x, y = pos.y, z = pos.z }
    dirty = true
end

local function Add(pos, name, custom)
    local s = { name = name, x = pos.x, y = pos.y, z = pos.z, custom = custom or false, pumps = {} }
    Stations.list[#Stations.list + 1] = s
    dirty = true
    return s
end

local function IsPump(desc)
    local low = desc:lower()
    for _, w in ipairs(PUMP_WORDS) do
        if low:find(w, 1, true) then return true end
    end
    return false
end

---Looks for pumps around the player. Returns the station that was newly found, if any.
function Stations.Scan()
    local found = nil
    V.ForEachNearby(SCAN_RADIUS, function(ent, pos)
        if not IsPump(V.Describe(ent)) then return end
        local known = Known(pos)
        if known then
            AddPump(known, pos)          -- every pump of a big station counts, not just the first
        else
            found = Add(pos, "Gas station " .. (#Stations.list + 1), false)
            AddPump(found, pos)
        end
    end)
    return found
end

---Lists what is around (for finding out what pumps are called on this patch).
function Stations.DebugScan()
    local out = {}
    V.ForEachNearby(SCAN_RADIUS, function(ent, pos)
        if #out < 40 then out[#out + 1] = V.Describe(ent) end
    end)
    Stations.lastScan = out
end

function Stations.MarkHere(pos)
    if not pos then return nil end
    local s = Known(pos)
    if s then return s end
    local n = 0
    for _, st in ipairs(Stations.list) do if st.custom then n = n + 1 end end
    return Add(pos, "My station " .. (n + 1), true)
end

function Stations.Remove(index)
    if Stations.list[index] then
        table.remove(Stations.list, index)
        dirty = true
    end
end

---Nearest station to pos: { name, dist, pos } or nil.
function Stations.Nearest(pos)
    local best, bestD = nil, math.huge
    for _, s in ipairs(Stations.list) do
        local d = StationDist(s, pos)
        if d < bestD then best, bestD = s, d end
    end
    if not best then return nil end
    return { name = best.name, dist = bestD, pos = { x = best.x, y = best.y, z = best.z } }
end

---All stations with their distance from pos, nearest first.
function Stations.List(pos)
    local out = {}
    for i, s in ipairs(Stations.list) do
        out[#out + 1] = { index = i, name = s.name, custom = s.custom, dist = pos and StationDist(s, pos) or nil }
    end
    if pos then table.sort(out, function(a, b) return a.dist < b.dist end) end
    return out
end

return Stations

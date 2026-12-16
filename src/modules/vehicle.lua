-- Night City Garage :: game API
-- The only module that talks to the game's vehicles, money and messages. Every call is protected:
-- a missing function on some patch turns into "no data", never into an error in the main loop.
-- Vehicles are held by EntityID and looked up again when needed, never kept as handles.

local V = {}

local function Try(fn, ...)
    local ok, a, b = pcall(fn, ...)
    if ok then return a, b end
    return nil
end

function V.Init() end

function V.Player()
    return Try(function() return Game.GetPlayer() end)
end

---True once a save is loaded and the player is in the world.
function V.PlayerReady()
    local p = V.Player()
    if not p then return false end
    local paused = Try(function() return Game.GetSystemRequestsHandler():IsPreGame() end)
    return paused ~= true
end

function V.PlayerPos()
    local p = V.Player()
    if not p then return nil end
    return Try(function()
        local v = p:GetWorldPosition()
        return { x = v.x, y = v.y, z = v.z }
    end)
end

---The vehicle the player sits in, and whether the player is its driver.
---@return any vehicle, boolean driver
function V.Mounted()
    local p = V.Player()
    if not p then return nil, false end
    local veh = Try(function() return p:GetMountedVehicle() end)
    if not veh then return nil, false end
    local driver = Try(function() return veh:IsPlayerDriver() end)
    if driver == nil then
        driver = Try(function() return VehicleComponent.IsDriver(Game.GetPlayer():GetGame(), p) end)
    end
    if driver == nil then driver = true end      -- nothing could tell: assume the usual case
    return veh, driver == true
end

---Record name, e.g. "Vehicle.v_sport2_quadra_type66_player". Used as the key for saved state.
function V.Key(veh)
    local key = Try(function() return veh:GetRecordID().value end)
    if type(key) ~= "string" or key == "" then
        key = Try(function() return TDBID.ToStringDEBUG(veh:GetRecordID()) end)
    end
    if type(key) ~= "string" or key == "" then return nil end
    return key
end

---Changes whenever a different car entity is entered (also the same model summoned again).
function V.Id(veh)
    return Try(function() return tostring(veh:GetEntityID().hash) end) or "?"
end

---The game's EntityID, kept so the vehicle can be found again after the player got out.
function V.EntityId(veh)
    return Try(function() return veh:GetEntityID() end)
end

---The vehicle with this EntityID, wherever the player is (nil once it has despawned).
function V.Find(entityId)
    if entityId == nil then return nil end
    return Try(function() return Game.FindEntityByID(entityId) end)
end

---True whenever the game's own HUD is not on screen: menus, inventory, map, pause, photo mode,
---scenes / cinematics, braindance, tutorial pop-ups and loading. Asked at most ten times a second.
local hiddenAge, hiddenValue = math.huge, false
---@param dt number  seconds since the last call (the answer is reused for a tenth of a second)
function V.HudHidden(dt)
    hiddenAge = hiddenAge + (dt or 0)
    if hiddenAge < 0.1 then return hiddenValue end
    hiddenAge = 0
    hiddenValue = V.InMenu()
        or Try(function() return Game.GetPhotoModeSystem():IsPhotoModeActive() end) == true
        or Try(function()
            local d = GetAllBlackboardDefs()
            return Game.GetBlackboardSystem():Get(d.PhotoMode):GetBool(d.PhotoMode.IsActive)
        end) == true
        or Try(function()
            local d = GetAllBlackboardDefs()
            return Game.GetBlackboardSystem():Get(d.Braindance):GetBool(d.Braindance.IsActive)
        end) == true
        or Try(function()
            local d = GetAllBlackboardDefs()
            local bb = Game.GetBlackboardSystem():GetLocalInstanced(Game.GetPlayer():GetEntityID(), d.PlayerStateMachine)
            local tier = bb:GetInt(d.PlayerStateMachine.SceneTier)
            return type(tier) == "number" and tier >= 4        -- tiers 4-5: cinematics (3 can be a quest drive)
        end) == true
        or Try(function() return Game.GetTimeSystem():IsTimeDilationActive("UI_TutorialPopup") end) == true
        or Try(function() return Game.GetSystemRequestsHandler():IsPreGame() end) == true
    return hiddenValue
end

---True while a menu, the map, photo mode or the pause screen is up.
function V.InMenu()
    local paused = Try(function() return Game.GetTimeSystem():IsPausedState() end)
    if paused == true then return true end
    local menu = Try(function()
        local defs = GetAllBlackboardDefs()
        return Game.GetBlackboardSystem():Get(defs.UI_System):GetBool(defs.UI_System.IsInMenu)
    end)
    return menu == true
end

function V.Name(veh)
    return Try(function()
        local rec = TweakDB:GetRecord(veh:GetRecordID())
        local name = Game.GetLocalizedTextByKey(rec:DisplayName())
        if name and name ~= "" then return name end
        return nil
    end)
end

-- Classification -----------------------------------------------------------------------------------
-- The game only knows Car and Bike. Trucks and sports cars are told apart by names and numbers.
local TRUCK_WORDS = { "truck", "van", "pickup", "mackinaw", "kaukaz", "zeya", "bratsk", "coach", "bus",
                      "hauler", "thorton_colby", "mahir_supron", "chevillon_centurion" }
local SPORT_WORDS = { "sport1", "rayfield", "herrera", "porsche", "911", "mizutani_shion", "quadra_turbo",
                      "caliburn", "aerondight", "outlaw", "hozuki" }
local SPORT_MAKERS = { Rayfield = true, Herrera = true, Porsche = true }

local classCache = {}

local function HasWord(s, words)
    for _, w in ipairs(words) do
        if s:find(w, 1, true) then return true end
    end
    return false
end

---"car", "bike", "truck" or "sport" for a record name.
function V.ClassOf(key)
    if classCache[key] then return classCache[key] end
    local cls = "car"
    local kind = Try(function() return TweakDB:GetRecord(key):Type():EnumName() end)
    local maker = Try(function() return TweakDB:GetRecord(key):Manufacturer():EnumName() end)
    local drive = Try(function() return V.FlatName(key .. ".vehDriveModelData") end) or ""
    local low = (key .. " " .. drive):lower()
    if kind == "Bike" or low:find("bike", 1, true) then
        cls = "bike"
    elseif HasWord(low, TRUCK_WORDS) then
        cls = "truck"
    elseif (maker and SPORT_MAKERS[maker]) or HasWord(low, SPORT_WORDS) then
        cls = "sport"
    end
    classCache[key] = cls
    return cls
end

function V.Class(veh)
    local key = V.Key(veh)
    return key and V.ClassOf(key) or "car"
end

---The record name a foreign-key flat points to, as text ("" when it points nowhere).
function V.FlatName(path)
    local id = Try(function() return TweakDB:GetFlat(path) end)
    if id == nil then return nil end
    local name = Try(function() return id.value end)
    if type(name) ~= "string" or name == "" then
        name = Try(function() return TDBID.ToStringDEBUG(id) end)
    end
    if type(name) ~= "string" or name == "" or name:find("<", 1, true) then return nil end
    return name
end

-- Driving state ------------------------------------------------------------------------------------
---Speed in metres per second (always positive).
function V.Speed(veh)
    local s = Try(function() return veh:GetCurrentSpeed() end)
    if type(s) ~= "number" or s ~= s then return 0 end
    return math.abs(s)
end

---Health in % (0..100), or nil when the game does not say.
function V.HealthPct(veh)
    local h = Try(function()
        return Game.GetStatPoolsSystem():GetStatPoolValue(veh:GetEntityID(), gamedataStatPoolType.Health, true)
    end)
    if type(h) ~= "number" or h ~= h then return nil end
    return math.max(0, math.min(100, h))
end

---Cuts the engine (on = true) or gives it back. While the tank is empty this is called again now and
---then, because the game switches a stopped engine back on when you press the throttle.
---@param brake boolean  also brake to a stop (only the first time, so the car does not stay braked)
function V.SetEngineCut(entityId, on, brake)
    local veh = V.Find(entityId)
    if not veh then return end
    if on then
        Try(function() veh:TurnEngineOn(false) end)
        Try(function() veh:LockVehicleOnState(true) end)
        if brake then Try(function() veh:ForceBrakesUntilStoppedOrFor(2.0) end) end
    else
        Try(function() veh:LockVehicleOnState(false) end)
        Try(function() veh:TurnEngineOn(true) end)
    end
end

---A short stall from wear: engine off for a moment, nothing locked.
function V.Stall(entityId)
    local veh = V.Find(entityId)
    if veh then Try(function() veh:TurnEngineOn(false) end) end
end

function V.Unstall(entityId)
    local veh = V.Find(entityId)
    if veh then Try(function() veh:TurnEngineOn(true) end) end
end

---Full repair of health and visible damage.
function V.Repair(veh)
    Try(function() veh:GetVehicleComponent():RepairVehicle() end)
    Try(function() veh.vehicleComponent:RepairVehicle() end)
    Try(function() veh:DestructionResetGrid() end)
    Try(function() veh:DestructionResetGlass() end)
    Try(function() veh:GetVehiclePS():ForcePersistentStateChanged() end)
end

-- Money and messages -------------------------------------------------------------------------------
local function MoneyId()
    return ItemID.FromTDBID(TweakDBID.new("Items.money"))
end

function V.Money()
    local p = V.Player()
    if not p then return 0 end
    local n = Try(function() return Game.GetTransactionSystem():GetItemQuantity(p, MoneyId()) end)
    return type(n) == "number" and n or 0
end

---Takes `amount` eddies. Returns false (and takes nothing) when the player has less.
function V.Pay(amount)
    amount = math.floor(amount + 0.5)
    if amount <= 0 then return true end
    local p = V.Player()
    if not p or V.Money() < amount then return false end
    local before = V.Money()
    local ok = pcall(function() Game.GetTransactionSystem():RemoveItem(p, MoneyId(), amount) end)
    if not ok then return false end
    return V.Money() < before          -- the count went down: paid
end

function V.Notify(text)
    local p = V.Player()
    if p then Try(function() p:SetWarningMessage(text) end) end
end

-- Nearby world objects -----------------------------------------------------------------------------
---Calls fn(entity, position) for every targetable object within radius metres.
function V.ForEachNearby(radius, fn)
    local p = V.Player()
    if not p then return end
    local query = Try(function() return Game["TSQ_ALL;"]() end)
    if not query then return end
    query.maxDistance = radius
    local success, parts = Try(function() return Game.GetTargetingSystem():GetTargetParts(p, query) end)
    if success == false or type(parts) ~= "table" then return end
    local seen = {}
    for i = 1, math.min(#parts, 400) do
        pcall(function()
            local part = parts[i]
            local ent = part:GetComponent(part):GetEntity()
            if not ent then return end
            local key = tostring(ent:GetEntityID().hash)
            if seen[key] then return end
            seen[key] = true
            local w = ent:GetWorldPosition()
            fn(ent, { x = w.x, y = w.y, z = w.z })
        end)
    end
end

---Every name the game gives an object, lowercased and joined (record, class, appearance).
function V.Describe(ent)
    local parts = {}
    local rec = Try(function() return ent:GetRecordID().value end)
    if type(rec) == "string" then parts[#parts + 1] = rec end
    local cls = Try(function() return ent:GetClassName().value end)
    if type(cls) == "string" then parts[#parts + 1] = cls end
    local look = Try(function() return ent:GetCurrentAppearanceName().value end)
    if type(look) == "string" then parts[#parts + 1] = look end
    return table.concat(parts, " | ")
end

-- Handling (TweakDB) -------------------------------------------------------------------------------
function V.GetFlat(path)
    local v = Try(function() return TweakDB:GetFlat(path) end)
    if type(v) == "number" and v == v then return v end
    return nil
end

function V.SetFlat(path, value)
    return Try(function() return TweakDB:SetFlat(path, value) end) ~= false
end

function V.UpdateRecord(name)
    Try(function() TweakDB:Update(name) end)
end

---The player's own unlocked vehicles (record names). Cached for a few seconds.
local ownedCache, ownedAt = nil, -100
function V.OwnedKeys()
    local now = os.clock()
    if ownedCache and now - ownedAt < 5 then return ownedCache end
    local out = {}
    local list = Try(function() return Game.GetVehicleSystem():GetPlayerVehicles() end)
    if type(list) == "table" then
        for _, entry in ipairs(list) do
            local name = Try(function() return entry.recordID.value end)
            local unlocked = Try(function() return entry.isUnlocked end)
            if type(name) == "string" and name ~= "" and unlocked ~= false then out[#out + 1] = name end
        end
    end
    ownedCache, ownedAt = out, now
    return out
end

function V.IsOwned(key)
    for _, k in ipairs(V.OwnedKeys()) do
        if k == key then return true end
    end
    return false
end

function V.ForgetOwned()
    ownedCache = nil
end

return V

-- Night City Garage :: native HUD (ink widgets on the game's HUD layer)
-- Draws the shapes from hudmodel.lua as the game's own UI widgets (needs Codeware), so the gauges
-- render with the game, in its Rajdhani font, and show while the CET overlay is closed.
-- Widgets are only touched from onUpdate. Each one is kept in a pool by its id and only the properties
-- that changed are sent to the game. If anything fails while setting up, the mod falls back to the
-- ImGui renderer (hud.lua) and says so in the log and the settings window.
--
-- The HUD layer's window is laid out in screen pixels (measured in game by Night City Menu: 3440 x 1440
-- on a 3440 x 1440 screen), so design units are simply multiplied by the frame's scale.

local InkHud = {}

local FONT = "base\\gameplay\\gui\\fonts\\raj\\raj.inkfontfamily"

local state = {
    root = nil, failed = false, reason = nil,
    pool = {},          -- [id] = { w = widget, kind, ... last values }
    stamp = 0,
    shown = false,
}

local function Root()
    local sys = nil
    pcall(function() sys = Game.GetInkSystem() end)
    if sys == nil then pcall(function() sys = GameInstance.GetInkSystem() end) end
    if sys == nil then error("the game's UI system is not available (Codeware missing?)") end
    local root = sys:GetLayer(CName.new("inkHUDLayer")):GetVirtualWindow()
    if root == nil then error("the HUD layer has no window") end
    return root
end

local function Color(c)
    local v = c.hdr or c                -- the game's HDR HUD colours where the theme has them
    return HDRColor.new({ Red = v[1], Green = v[2], Blue = v[3], Alpha = 1.0 })
end

local function Make(id, kind)
    local w
    if kind == "text" then
        w = inkText.new()
        w:SetFontFamily(FONT)
        w:SetFontStyle(CName.new("Semi-Bold"))
        w:SetFontSize(16)
        pcall(function() w:SetLetterCase(textLetterCase.UpperCase) end)
        w:SetText("")
    else
        w = inkRectangle.new()
    end
    w:SetName(CName.new("ncg_" .. id))
    w:SetVisible(false)
    w:Reparent(state.root, -1)
    local e = { w = w, kind = kind }
    state.pool[id] = e
    return e
end

---Sets up the HUD layer and tries one of each widget kind. Returns false when it cannot be used.
function InkHud.Ensure()
    if state.root then return true end
    if state.failed then return false end
    local ok, err = pcall(function()
        local hasInk = inkText ~= nil and inkRectangle ~= nil and HDRColor ~= nil
        if not hasInk then error("ink widgets are not available (Codeware is needed)") end
        state.root = Root()
        Make("probeRect", "rect")
        Make("probeText", "text")
    end)
    if not ok then
        state.failed = true
        state.reason = tostring(err)
        InkHud.Unload()
        state.failed = true
        return false
    end
    return true
end

function InkHud.Failed() return state.failed end
function InkHud.Reason() return state.reason end

local function Set(e, key, value, fn)
    if e[key] ~= value then
        e[key] = value
        fn()
    end
end

local function Round(v) return math.floor(v * 2 + 0.5) / 2 end      -- half pixels: no shimmer

---Draws one frame. Must be called from onUpdate.
function InkHud.Render(frame)
    if not InkHud.Ensure() then return false end
    local ok, err = pcall(function()
        state.stamp = state.stamp + 1
        local stamp = state.stamp
        if frame and frame.alpha > 0.001 then
            local k = frame.scale
            for i = 1, frame.count do
                local p = frame.prims[i]
                local e = state.pool[p.id]
                if e and e.kind ~= p.kind then e = nil end
                if not e then e = Make(p.id, p.kind) end
                e.stamp = stamp
                local w = e.w
                Set(e, "color", p.color, function() w:SetTintColor(Color(p.color)) end)
                Set(e, "alpha", math.floor(p.alpha * 100 + 0.5), function() w:SetOpacity(p.alpha) end)
                local x, y = frame.x + p.x * k, frame.y + p.y * k
                if p.kind == "text" then
                    Set(e, "text", p.text, function() w:SetText(p.text) e.changedAt = stamp end)
                    local size = math.max(6, math.floor(p.size * k + 0.5))
                    Set(e, "size", size, function() w:SetFontSize(size) e.changedAt = stamp end)
                    Set(e, "style", p.style, function() w:SetFontStyle(CName.new(p.style)) e.changedAt = stamp end)
                    if p.align ~= "left" then
                        -- The game lays text out one frame after it changes, so its width is read again on
                        -- every update (only a handful of texts are aligned) and the guess covers the gap.
                        local tw = nil
                        pcall(function()
                            local d = w:GetDesiredSize()
                            if d and d.X and d.X > 1 then tw = d.X end
                        end)
                        if e.changedAt == stamp or not tw then tw = #p.text * size * 0.48 end
                        if p.align == "right" then x = x - tw else x = x - tw / 2 end
                    end
                else
                    local ww, hh = math.max(1, Round(p.w * k)), math.max(1, Round(p.h * k))
                    if e.ww ~= ww or e.hh ~= hh then
                        e.ww, e.hh = ww, hh
                        w:SetSize(ww, hh)
                    end
                end
                local mx, my = Round(x), Round(y)
                if e.mx ~= mx or e.my ~= my then
                    e.mx, e.my = mx, my
                    w:SetMargin(mx, my, 0, 0)
                end
                Set(e, "visible", true, function() w:SetVisible(true) end)
            end
        end
        -- Anything not drawn this frame is hidden.
        for _, e in pairs(state.pool) do
            if e.stamp ~= stamp and e.visible ~= false then
                e.visible = false
                e.w:SetVisible(false)
            end
        end
    end)
    if not ok then
        state.failed = true
        state.reason = tostring(err)
        InkHud.Unload()
        state.failed = true
        return false
    end
    return true
end

---Takes every widget off the HUD (mod unload, another save loaded, or a failure).
function InkHud.Unload()
    for _, e in pairs(state.pool) do
        pcall(function() e.w:SetVisible(false) end)
        pcall(function() state.root:RemoveChild(e.w) end)
    end
    state.pool, state.root = {}, nil
end

---A new game session: widgets from the last one belong to a HUD that no longer exists.
function InkHud.OnSession()
    InkHud.Unload()             -- hide and remove first, in case the old HUD window lives on
    state.pool, state.root = {}, nil
    state.failed, state.reason = false, nil
end

function InkHud.State() return state end

return InkHud

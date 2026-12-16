-- Night City Garage :: HUD layout and animation
-- Decides what the dashboard HUD shows and where, as a flat list of shapes ("prims"): rectangles, text
-- and icons in design units (1080p pixels, relative to the panel's top-left corner). Two renderers draw
-- that list: the native one on the game's HUD layer (inkhud.lua) and an ImGui fallback (hud.lua).
-- Nothing here touches the game, so the whole layout runs in the tests.
--
-- Look (shared with Night City Heat and Night City Callouts): Rajdhani, small letter-spaced uppercase
-- labels in the game's HUD red, cyan for good values, amber for warnings; no solid boxes, only a faint
-- shade behind; thin lines, a corner bracket and a cut on the frame; segmented bars; eased motion.

local Config = require("modules/config")
local Theme = require("modules/theme")
local Anim = require("modules/anim")

local Model = {}

local H = Theme.hud
local PANEL_W, PANEL_H = 264, 98
local SEGMENTS = 24
local AMBER_AT = 25                 -- % fuel: gauge turns amber
local REPAIR_AT = 50                -- % condition: "NEEDS REPAIR" tag
local TOAST_SECONDS = 3.2
local FADE = 0.2                    -- seconds for the panel to fade in or out

-- Where the panel sits for each anchor corner: distance of its outer corner from the screen corner
-- (design units). Bottom right puts it just left of the game's speedometer / vehicle HUD.
local ANCHORS = {
    { x = 48,  y = 140 },           -- top left
    { x = 48,  y = 330 },           -- top right: below the minimap
    { x = 48,  y = 64 },            -- bottom left
    { x = 330, y = 52 },            -- bottom right: beside the speedometer
}
Model.ANCHORS = ANCHORS
Model.PANEL_W, Model.PANEL_H = PANEL_W, PANEL_H

local st = {
    alpha = 0, slide = 0, shownFuel = nil, shownCond = nil, time = 0,
    trailFuel = nil, trailCond = nil,  -- lag behind the gauges after a drop: the white "drain"
    boot = 1,                       -- seconds since the panel started to appear (boot flicker)
    bootArmed = true,               -- set by Reset / ArmBoot: the next appear flickers
    toast = nil,                    -- { title, sub, color, t }
    flash = 0,                      -- 1 right after an important change, fading to 0
    lastLow = false, lastEmpty = false, lastRepair = false,
    promptAlpha = 0,
}

---Queues a game-style toast ("LOW FUEL", "REFUELLED", ...).
function Model.Toast(title, sub, kind)
    local color = H.cyan
    if kind == "warn" then color = H.amber elseif kind == "bad" then color = H.danger end
    st.toast = { title = title, sub = sub or "", color = color, t = 0 }
    st.flash = 1
end

function Model.Reset()
    st.alpha, st.slide, st.shownFuel, st.shownCond, st.toast, st.flash = 0, 0, nil, nil, nil, 0
    st.trailFuel, st.trailCond, st.boot, st.bootArmed = nil, nil, 1, true
    st.lastLow, st.lastEmpty, st.lastRepair, st.promptAlpha = false, false, false, 0
end

-- Example values for the preview while the settings window is open and you are not driving.
function Model.Sample()
    return {
        fuelPct = 34, condition = 62, perf = 0.85, rangeKm = 212, tank = 50, fuelLitres = 17, km = 1834.6,
        fuelOn = Config.data.fuel, wearOn = Config.data.wear, preview = true,
        atStation = true, fuelNeed = 33, fuelCost = 132, repairNeed = 38, repairCost = 950,
    }
end

local function LevelColor(pct, low)
    if pct <= low then return H.danger end
    if pct <= AMBER_AT then return H.amber end
    return H.cyan
end

local function CondColor(pct)
    if pct <= 25 then return H.danger end
    if pct <= REPAIR_AT then return H.amber end
    return H.cyan
end

---"F U E L": the game's labels are widely letter-spaced.
local function Spaced(s)
    return (s:gsub("(.)", "%1 "):gsub(" $", ""))
end
Model.Spaced = Spaced

-- Building the shape list ----------------------------------------------------------------------------------
local prims, n = {}, 0

local function Prim(id, kind)
    n = n + 1
    local p = prims[n]
    if not p then p = {} prims[n] = p end
    for k in pairs(p) do p[k] = nil end
    p.id, p.kind = id, kind
    return p
end

local function Rect(id, x, y, w, h, color, alpha)
    local p = Prim(id, "rect")
    p.x, p.y, p.w, p.h, p.color, p.alpha = x, y, w, h, color, alpha or 1
    return p
end

---Text: size in design pixels; align "left" or "right" (x is then the right edge).
local function Text(id, x, y, text, size, color, alpha, style, align)
    local p = Prim(id, "text")
    p.x, p.y, p.text, p.size, p.color, p.alpha = x, y, text, size, color, alpha or 1
    p.style, p.align = style or "Medium", align or "left"
    return p
end

-- Icons are drawn from thin rectangles (the game has no fuel pump or wrench glyph a mod can use).
-- Each shape is on a 20 x 20 grid: { x, y, w, h }.
local SHAPES = {
    fuel = {                                         -- a fuel pump with its hose
        { 2, 3, 2, 15 }, { 11, 3, 2, 15 }, { 2, 3, 11, 2 }, { 0, 18, 15, 2 },
        { 5, 7, 5, 4 },                              -- the dial window
        { 13, 6, 3, 1.6 }, { 15.4, 6, 1.6, 9 }, { 17, 13.4, 2, 1.6 }, { 17.4, 8, 1.6, 7 },
    },
    repair = {                                       -- an engine block
        { 4, 6, 12, 2 }, { 4, 16, 12, 2 }, { 4, 6, 2, 12 }, { 14, 6, 2, 12 },
        { 7, 3, 6, 2 }, { 9, 4, 2, 3 },              -- filler cap
        { 0, 9, 4, 2 }, { 0, 9, 2, 6 },              -- left mount
        { 16, 10, 4, 2 },                            -- right stub
        { 8, 10, 4, 4 },
    },
}

local function Icon(id, x, y, w, h, icon, color, alpha)
    local shape = SHAPES[icon]
    if not shape then return end
    local kx, ky = w / 20, h / 20
    for i, r in ipairs(shape) do
        Rect(id .. i, x + r[1] * kx, y + r[2] * ky, r[3] * kx, r[4] * ky, color, alpha)
    end
end

---Segmented bar; `ramp` makes the segments grow taller to the right (a slanted gauge).
---The last lit segment burns brighter, and segments between `value` and `trail` (a recent drop)
---show in white and fade out as the trail catches up.
local function Bar(id, x, y, w, h, ramp, value, trail, color, alpha, pulse)
    local gap = 2
    local segW = (w - gap * (SEGMENTS - 1)) / SEGMENTS
    local filled = value / 100 * SEGMENTS
    local drained = math.max(filled, (trail or value) / 100 * SEGMENTS)
    local tip = math.ceil(filled - 0.001)
    local unlit, unlitA = H.red, 0.16
    for i = 1, SEGMENTS do
        local sh = h
        if ramp then sh = h * (0.3 + 0.7 * (i - 1) / (SEGMENTS - 1)) end
        local sx = x + (i - 1) * (segW + gap)
        local sy = y + h - sh
        local f = math.max(0, math.min(1, filled - (i - 1)))
        local lit, litA = color, alpha * pulse
        if i == tip and value > 0.5 and color == H.cyan then lit = H.hot end   -- warnings stay solid
        if f >= 0.999 then
            Rect(id .. i, sx, sy, segW, sh, lit, litA)
        elseif f > 0 then
            -- the partly filled segment: lit part plus the unlit rest
            Rect(id .. i, sx, sy, segW * f, sh, lit, litA)
            Rect(id .. i .. "r", sx + segW * f, sy, segW * (1 - f), sh, unlit, alpha * unlitA)
        elseif i <= math.ceil(drained - 0.001) then
            local k = math.min(1, (drained - filled) / 2)        -- fades as the trail closes in
            Rect(id .. i, sx, sy, segW, sh, H.hot, alpha * (unlitA + 0.5 * k))
        else
            Rect(id .. i, sx, sy, segW, sh, unlit, alpha * unlitA)
        end
    end
end

---Scale ticks under a gauge at each quarter, plus a red mark at the warning level.
local function Ticks(id, x, y, w, warnPct, alpha)
    for q = 0, 4 do
        local tx = x + w * q / 4 - 0.75
        Rect(id .. q, tx, y, 1.5, (q == 0 or q == 4) and 5 or 3, H.red, alpha * 0.55)
    end
    if warnPct then
        Rect(id .. "w", x + w * warnPct / 100 - 0.75, y - 1, 1.5, 6, H.danger, alpha * 0.9)
    end
end

---A big number with a small unit after it, right-aligned at x (the game's readout style).
local function Value(id, x, y, number, unit, size, color, alpha)
    local unitSize = math.floor(size * 0.55 + 0.5)
    local unitW = unitSize * 0.78 * #unit     -- generous: the ImGui fallback's font is wider than Rajdhani
    Text(id .. "U", x, y + size - unitSize * 1.18, unit, unitSize, color, alpha * 0.85, "Semi-Bold", "right")
    Text(id, x - unitW - 1, y, number, size, color, alpha, "Semi-Bold", "right")
end

---Thin frame: top rule with a cut corner, a bracket at the bottom right.
local function Frame(a)
    local W = PANEL_W
    Rect("frTop", 14, 0, W * 0.55, 1.5, H.red, a * 0.9)
    Rect("frCut", 0, 5, 10, 1.5, H.red, a * 0.9)               -- the "cut": the rule drops a step at the left
    Rect("frCutV", 10, 0, 1.5, 6.5, H.red, a * 0.9)
    Rect("frBrH", W - 14, PANEL_H - 1.5, 14, 1.5, H.red, a * 0.8)
    Rect("frBrV", W - 1.5, PANEL_H - 14, 1.5, 14, H.red, a * 0.8)
    Rect("frTick", W - 40, 0, 26, 1.5, H.cyan, a * 0.6)
    Rect("frDot", W - 46, 0, 3, 1.5, H.cyan, a * 0.6)
end

---Faint shade behind the panel: strips fading from right (next to the speedometer) to left.
local function Backing(a)
    local shade = Config.data.hudShade
    if shade <= 0.005 then return end
    local strips = 6
    local sw = PANEL_W / strips
    for i = 1, strips do
        local k = (i / strips) ^ 1.6                 -- fades out toward the left, strongest by the speedometer
        Rect("bg" .. i, (i - 1) * sw, 0, sw + 0.5, PANEL_H, H.backing, a * shade * k)
    end
end

local function Prompt(s, a, key)
    -- Game-style interaction prompt above the panel: [KEY]  ACTION  €$ price
    local action, price
    if s.atStation then
        local fuel = s.fuelOn and s.fuelNeed and s.fuelNeed > 0.05
        local fix = s.wearOn and s.repairNeed and s.repairNeed > 0.5
        if fuel and fix then action, price = "REFUEL & REPAIR", (s.fuelCost or 0) + (s.repairCost or 0)
        elseif fuel then action, price = "REFUEL", s.fuelCost
        elseif fix then action, price = "REPAIR", s.repairCost end
    elseif s.roadside and s.fuelPct <= AMBER_AT and s.fuelNeed and s.fuelNeed > 0.05 then
        action, price = "ROADSIDE FUEL", s.fuelCost
    end
    if not action then return false end
    local y = -34
    local kw = math.max(22, 9 * #key + 12)
    Rect("pkFill", 0, y, kw, 22, H.backing, a * 0.45)
    Rect("pkT", 0, y, kw, 1.5, H.cyan, a)
    Rect("pkB", 0, y + 20.5, kw, 1.5, H.cyan, a)
    Rect("pkL", 0, y, 1.5, 22, H.cyan, a)
    Rect("pkR", kw - 1.5, y, 1.5, 22, H.cyan, a)
    Text("pkKey", kw / 2, y + 2, key, 15, H.text, a, "Semi-Bold", "center")
    Text("pAct", kw + 10, y + 1, action, 17, H.text, a, "Semi-Bold")
    Text("pPrice", PANEL_W, y + 1, ("€$ %d"):format(math.floor((price or 0) + 0.5)), 17, H.cyan, a, "Semi-Bold", "right")
    return true
end

local function Toast(a, dt)
    local t = st.toast
    if not t then return end
    t.t = t.t + dt
    if t.t > TOAST_SECONDS then st.toast = nil return end
    local inK = Anim.Smooth(t.t / 0.22)
    local outK = Anim.Smooth((TOAST_SECONDS - t.t) / 0.3)
    local k = math.min(inK, outK)
    local dx = (1 - inK) * 24
    local y = -96
    local ta = a * k
    Rect("tLine", dx, y, 46, 2, t.color, ta)
    Rect("tLine2", dx + 50, y, PANEL_W - 50, 1, H.red, ta * 0.5)
    Rect("tBlock", dx, y + 9, 4, 14, t.color, ta)
    Text("tTitle", dx + 10, y + 5, Spaced(t.title), 20, t.color, ta, "Semi-Bold")
    if t.sub ~= "" then Text("tSub", dx + 10, y + 30, t.sub, 14, H.text, ta * 0.85, "Medium") end
    -- how long the message stays: a thin line that runs down
    local left = math.max(0, 1 - t.t / TOAST_SECONDS)
    Rect("tTimer", dx + 10, y + 50, (PANEL_W - 10) * left, 1, t.color, ta * 0.5)
end

---Builds this frame's HUD.
---@param s table|nil   status from init.lua (nil: nothing to show)
---@param show boolean  whether the HUD should be on screen (driving, game HUD visible)
---@param key string    the key text for the prompt
---@return table frame  { alpha, x, y, scale, prims, count }
function Model.Build(s, show, dt, sw, sh, key)
    n = 0
    local animate = Config.data.hudAnimate
    st.time = st.time + dt
    local target = (show and s) and 1 or 0
    -- the boot flicker plays when the HUD first comes up for a car, not after every menu
    if target == 1 and st.alpha <= 0.001 and st.bootArmed then st.boot, st.bootArmed = 0, false end
    st.alpha = animate and Anim.Step(st.alpha, target, dt, FADE) or target
    st.boot = st.boot + dt
    if s then st.last = s end
    s = s or st.last
    local a = st.alpha
    if a <= 0.001 or not s then
        if target == 0 then   -- a hidden toast is dropped; the next car starts without a drain trail
            st.shownFuel, st.shownCond, st.toast, st.trailFuel, st.trailCond = nil, nil, nil, nil, nil
        end
        return { alpha = 0, count = 0, prims = prims }
    end

    -- Events: pulse/flash on important changes, plus the one-time LOW FUEL toast.
    local low = s.fuelOn and s.fuelPct <= Config.data.fuelLowWarn and s.fuelPct > 0
    local empty = s.fuelOn and s.fuelPct <= 0
    if not s.preview then
        -- once per drop below the level; not over a message that just appeared (e.g. FUEL DELIVERED)
        local busy = st.toast and st.toast.t < 1.2
        if low and not st.lastLow and Config.data.notifications and not busy then
            Model.Toast("LOW FUEL", ("%d%% left"):format(math.floor(s.fuelPct + 0.5)), "bad")
        end
        local needsRepair = s.wearOn and s.condition <= REPAIR_AT
        if needsRepair and not st.lastRepair then st.flash = 1 end
        st.lastLow, st.lastEmpty, st.lastRepair = low, empty, needsRepair
    end
    st.flash = math.max(0, st.flash - dt / 0.5)

    -- Eased gauge values.
    local ease = animate and 0.35 or 0
    st.shownFuel = Anim.Ease(st.shownFuel, s.fuelPct or 0, dt, ease)
    st.shownCond = Anim.Ease(st.shownCond, s.condition or 0, dt, ease)
    -- The trail holds a moment after a drop, then drains down; it never sits below the gauge.
    local function Trail(trail, shown)
        if not animate or trail == nil or trail < shown then return shown end
        return Anim.Ease(trail, shown, dt, 0.9)
    end
    st.trailFuel = Trail(st.trailFuel, st.shownFuel)
    st.trailCond = Trail(st.trailCond, st.shownCond)

    local scale = (sh / 1080) * Config.data.hudScale
    local corner = Config.data.hudCorner
    local anc = ANCHORS[corner] or ANCHORS[4]
    local right = corner == 2 or corner == 4
    local bottom = corner == 3 or corner == 4
    local x = right and (sw - (anc.x + PANEL_W) * scale) or (anc.x * scale)
    local y = bottom and (sh - (anc.y + PANEL_H) * scale) or (anc.y * scale)
    x = x + Config.data.hudOffsetX / 100 * sw
    y = y + Config.data.hudOffsetY / 100 * sh
    -- slide in from the side it is anchored to
    local slide = (1 - Anim.Smooth(st.alpha)) * 18 * scale
    x = x + (right and slide or -slide)

    -- Everything is built at full strength; the panel's fade is applied to all of it at the end.
    local panelAlpha = a
    -- Boot flicker as the panel comes up, like the game's HUD widgets (fixed pattern, ~0.25 s).
    if animate and st.boot < 0.26 then
        local b = st.boot
        local k = (b < 0.05 and 0.35) or (b < 0.09 and 0.9) or (b < 0.13 and 0.2) or (b < 0.2 and 0.75) or 1
        panelAlpha = panelAlpha * k
    end
    a = 1
    Backing(a)
    Frame(a)

    local pulseLow = 1
    if s.fuelOn and s.fuelPct <= Config.data.fuelLowWarn then
        pulseLow = animate and (0.45 + 0.55 * Anim.Pulse(st.time, 1.6)) or 1
    end
    local flash = 1 + st.flash * 0.6

    -- Fuel
    if s.fuelOn then
        local c = LevelColor(s.fuelPct, Config.data.fuelLowWarn)
        Icon("fIcon", 8, 9, 18, 20, "fuel", c, a * pulseLow)
        Text("fLabel", 32, 7, Spaced("FUEL"), 13, H.red, a, "Semi-Bold")
        if Config.data.hudRange and s.rangeKm then
            Text("fRange", 32, 23, ("~%d KM"):format(math.floor(s.rangeKm + 0.5)), 13, H.text, a * 0.7, "Medium")
        elseif s.fuelPct <= 0 then
            Text("fRange", 32, 23, "EMPTY", 13, H.danger, a * pulseLow, "Semi-Bold")
        end
        Value("fValue", PANEL_W - 8, 2, tostring(math.floor(st.shownFuel + 0.5)), "%", 28, c, math.min(1, a * pulseLow * flash))
        Bar("fSeg", 8, 40, PANEL_W - 16, 16, true, st.shownFuel, st.trailFuel, c, a, pulseLow)
        Ticks("fTick", 8, 58, PANEL_W - 16, Config.data.fuelLowWarn, a)
    end

    -- Condition
    if s.wearOn then
        local c = CondColor(s.condition)
        local y0 = s.fuelOn and 68 or 8
        Icon("cIcon", 8, y0, 15, 15, "repair", c, a)
        Text("cLabel", 28, y0, Spaced("COND"), 12, H.red, a, "Semi-Bold")
        if s.condition <= REPAIR_AT then
            Rect("cTagL", 84, y0 + 1, 1.5, 14, H.amber, a * flash)
            Text("cTag", 90, y0, Spaced("NEEDS REPAIR"), 11, H.amber, math.min(1, a * flash), "Semi-Bold")
        end
        Value("cValue", PANEL_W - 8, y0 - 2, tostring(math.floor(st.shownCond + 0.5)), "%", 17, c, a)
        Bar("cSeg", 8, y0 + 20, PANEL_W - 16, 4, false, st.shownCond, st.trailCond, c, a, 1)
    end

    -- Odometer in small print under the bracket, like the game's HUD fluff text.
    if s.km then
        Text("odo", PANEL_W - 18, PANEL_H + 3, ("ODO %07.1f KM"):format(s.km % 1000000), 10, H.red, a * 0.55, "Medium", "right")
    end

    -- Station prompt and toasts sit above the panel.
    local want = Config.data.hudPrompt and Prompt(s, 1, key or "KEY")
    st.promptAlpha = animate and Anim.Step(st.promptAlpha, want and 1 or 0, dt, 0.15) or (want and 1 or 0)
    if want and st.promptAlpha < 1 then
        -- redraw with the fading alpha (the prims of this frame are overwritten in place)
        for i = 1, n do
            local p = prims[i]
            if p.id:sub(1, 1) == "p" then p.alpha = p.alpha * st.promptAlpha end
        end
    end
    for i = 1, n do prims[i].alpha = prims[i].alpha * panelAlpha end
    Toast(panelAlpha, dt)

    return { alpha = panelAlpha, x = x, y = y, scale = scale, prims = prims, count = n }
end

---The low-fuel warning was already given another way (the game's message while the HUD was hidden).
function Model.MarkLowWarned()
    st.lastLow = true
end

---The next time the HUD appears it plays the boot flicker (called when the player takes a driver's seat).
function Model.ArmBoot()
    st.bootArmed = true
end

function Model.State() return st end

return Model

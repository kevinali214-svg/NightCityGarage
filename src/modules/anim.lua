-- Night City Garage :: animation helpers (shared by the ink HUD and its ImGui fallback)
-- Frame-rate independent easing, so motion looks the same at 30 and 144 fps and never jitters.

local Anim = {}

---Moves `cur` toward `target`, covering most of the gap in about `seconds`.
function Anim.Ease(cur, target, dt, seconds)
    if cur == nil then return target end
    if seconds <= 0 then return target end
    local k = 1 - math.exp(-dt * 4.6 / seconds)        -- 99% of the way after `seconds`
    local v = cur + (target - cur) * k
    if math.abs(target - v) < 1e-3 then v = target end
    return v
end

---Moves `cur` toward `target` at a constant rate (full range 0..1 in `seconds`).
function Anim.Step(cur, target, dt, seconds)
    if seconds <= 0 then return target end
    local d = dt / seconds
    if cur < target then return math.min(target, cur + d) end
    return math.max(target, cur - d)
end

---Smooth 0..1..0 pulse, `hz` times a second.
function Anim.Pulse(t, hz)
    return 0.5 + 0.5 * math.sin(t * hz * 2 * math.pi)
end

function Anim.Smooth(t)
    t = math.max(0, math.min(1, t))
    return t * t * (3 - 2 * t)
end

function Anim.Mix(a, b, t)
    return { a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t, (a[4] or 1) + ((b[4] or 1) - (a[4] or 1)) * t }
end

return Anim

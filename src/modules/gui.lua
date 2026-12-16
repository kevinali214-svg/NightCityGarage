-- Night City Garage :: guarded ImGui
-- Every module draws through this table instead of the global ImGui. Calls go straight through, but
-- scopes that must be closed again (windows, children, IDs, colours, style vars, ...) are remembered,
-- so a Lua error half way through drawing cannot leave ImGui unbalanced (which breaks the overlay).
--
--   local ok, err = Gui.Protect(drawFunction)

local real = ImGui

local Gui = setmetatable({}, {
    __index = function(t, k)
        local v = real[k]
        if v ~= nil then rawset(t, k, v) end
        return v
    end,
})

local stack = {}

-- opener, closer, kind, conditional (closer only when the opener returned true), counted (closer takes n)
local PAIRS = {
    { "Begin",          "End",           "window" },
    { "BeginChild",     "EndChild",      "child" },
    { "BeginGroup",     "EndGroup",      "group" },
    { "BeginTooltip",   "EndTooltip",    "tooltip" },
    { "BeginCombo",     "EndCombo",      "combo",   true },
    { "BeginTabBar",    "EndTabBar",     "tabbar",  true },
    { "BeginTabItem",   "EndTabItem",    "tabitem", true },
    { "TreeNode",       "TreePop",       "tree",    true },
    { "PushID",         "PopID",         "id" },
    { "PushItemWidth",  "PopItemWidth",  "width" },
    { "PushStyleColor", "PopStyleColor", "color",   false, true },
    { "PushStyleVar",   "PopStyleVar",   "var",     false, true },
}

local closers = {}

local function removeTop(kind)
    for i = #stack, 1, -1 do
        if stack[i] == kind then
            table.remove(stack, i)
            return
        end
    end
end

for _, p in ipairs(PAIRS) do
    local openName, closeName, kind, conditional, counted = p[1], p[2], p[3], p[4], p[5]
    local open, close = real[openName], real[closeName]
    if open and close then
        Gui[openName] = function(...)
            local a, b, c = open(...)
            if not conditional or a then stack[#stack + 1] = kind end
            return a, b, c
        end
        Gui[closeName] = function(...)
            local n = counted and (...) or 1
            for _ = 1, (type(n) == "number" and n or 1) do removeTop(kind) end
            return close(...)
        end
        closers[kind] = counted and function() close(1) end or function() close() end
    end
end

---Closes every scope opened since `mark`, newest first.
local function Unwind(mark)
    for i = #stack, mark + 1, -1 do
        local kind = stack[i]
        stack[i] = nil
        local closer = closers[kind]
        if closer then pcall(closer) end
    end
end

---Runs fn protected and closes anything it left open, whether it failed or just forgot.
---@return boolean ok, any err
function Gui.Protect(fn, ...)
    local mark = #stack
    local ok, err = pcall(fn, ...)
    if #stack > mark then Unwind(mark) end
    return ok, err
end

return Gui

-- Toast manager: style-agnostic stacking, merging, timing and movement.
local ADDON, ns = ...

local Toasts = {}
ns.Toasts = Toasts

local FADE_IN, FADE_OUT = 0.2, 0.8
local DRIFT = 6        -- units a toast rises while fading in
local SLIDE = 12       -- how fast toasts glide to new slots (higher = snappier)
local FILL = 7         -- how fast bars ease to the new rank

local anchor, driver
local active = {}      -- visible toasts, oldest first
local pools = {}       -- [styleKey] = { frames }

---------------------------------------------------------------------------
-- Anchor (the spot toasts grow from). Moving/resizing UI lives in Mover.lua.
---------------------------------------------------------------------------
local function CreateAnchor()
    anchor = CreateFrame("Frame", "ProgressionToastAnchor", UIParent)
    anchor:SetSize(220, 24)
    anchor:SetFrameStrata("HIGH")
    anchor:SetMovable(true)
    anchor:SetClampedToScreen(true)
    anchor:EnableMouse(false)
    if anchor.SetDontSavePosition then anchor:SetDontSavePosition(true) end -- we save it ourselves, per layout
    Toasts.anchor = anchor

    driver = CreateFrame("Frame")
    driver:Hide()
end

-- Saved points are in UIParent units, so changing the scale never moves the popups.
function Toasts:ApplyPosition()
    local p, s = ns:GetPoint(), ns.db.scale
    anchor:SetScale(s)
    anchor:ClearAllPoints()
    anchor:SetPoint(p[1], UIParent, p[2], p[3] / s, p[4] / s)
end

-- Read the anchor's current point back (after a drag) in UIParent units.
function Toasts:ReadPosition()
    local p, _, rp, x, y = anchor:GetPoint()
    local s = ns.db.scale
    return { p, rp, (x or 0) * s, (y or 0) * s }
end

-- Size of the stacked popups in the anchor's units (what the Edit Mode box covers).
function Toasts:Footprint()
    local st, n = ns:GetStyle(), ns.db.maxShown
    return st.width or 200, (st.height or 20) * n + (st.spacing or 4) * (n - 1)
end

-- Compatibility with 2.0 callers.
function Toasts:SetUnlocked(on)
    if on then ns.Mover:Show("unlock") else ns.Mover:Hide() end
end

---------------------------------------------------------------------------
-- Frames
---------------------------------------------------------------------------
local function Acquire(style)
    local pool = pools[style.key]
    if not pool then pool = {} pools[style.key] = pool end
    local f = table.remove(pool)
    if not f then
        f = CreateFrame("Frame", nil, anchor)
        f:SetSize(style.width or 200, style.height or 20)
        f.style = style
        style.Create(f)
        -- hover for details: motion only, so clicks still pass through to the world
        if f.SetMouseMotionEnabled and f.SetMouseClickEnabled then
            f:SetMouseClickEnabled(false)
            f:SetMouseMotionEnabled(true)
            f:SetScript("OnEnter", function(self)
                if self.d then self.d.hover = true end
                ns.Tooltip.Show(self)
            end)
            f:SetScript("OnLeave", function(self)
                if self.d then self.d.hover = false end
                ns.Tooltip.Hide(self)
            end)
        end
    end
    f:SetAlpha(0)
    f:Show()
    return f
end

local function Release(f, skipLayout)
    if ns.Tooltip then ns.Tooltip.Hide(f) end
    f:Hide()
    f:ClearAllPoints()
    for i, a in ipairs(active) do
        if a == f then table.remove(active, i) break end
    end
    table.insert(pools[f.style.key], f)
    if not skipLayout then Toasts:Layout() end
end

local function Place(f)
    local d = f.d
    f:ClearAllPoints()
    if ns.db.growth == "DOWN" then
        f:SetPoint("TOP", anchor, "TOP", 0, -d.y - d.drift)
    else
        f:SetPoint("BOTTOM", anchor, "BOTTOM", 0, d.y - d.drift)
    end
end

-- Newest toast sits at the anchor; older ones are pushed away from it.
function Toasts:Layout()
    local y = 0
    for i = #active, 1, -1 do
        local f = active[i]
        f.d.ty = y
        if not f.d.y then f.d.y = y end
        y = y + f:GetHeight() + (f.style.spacing or 4)
    end
end

---------------------------------------------------------------------------
-- Animation loop (only runs while something is visible)
---------------------------------------------------------------------------
local function OnUpdate(_, elapsed)
    local hold = ns.db.duration
    for i = #active, 1, -1 do
        local f = active[i]
        local d = f.d
        d.t = d.t + elapsed
        d.up = d.up + elapsed
        if (d.pinned or d.hover) and d.t > FADE_IN then d.t = FADE_IN end -- hovering keeps it up
        if d.t >= FADE_IN + hold + FADE_OUT then
            Release(f)
        else
            local a
            if d.t < FADE_IN then
                local p = d.t / FADE_IN
                a, d.drift = p, (1 - p) * DRIFT
            elseif d.t < FADE_IN + hold then
                a, d.drift = 1, 0
            else
                a, d.drift = 1 - (d.t - FADE_IN - hold) / FADE_OUT, 0
            end
            d.y = d.y + (d.ty - d.y) * math.min(1, elapsed * SLIDE)
            if d.max then d.disp = d.disp + (d.rank - d.disp) * math.min(1, elapsed * FILL) end
            f:SetAlpha(a)
            Place(f)
            if f.style.Animate then f.style.Animate(f, d, elapsed) end
        end
    end
    if #active == 0 then driver:Hide() end
end

---------------------------------------------------------------------------
-- Public
---------------------------------------------------------------------------
local function Sounds(d, isNew)
    if ns.IsCapped(d) and ns.db.capSound then
        PlaySound(SOUNDKIT.IG_QUEST_LIST_COMPLETE)
    elseif ns.db.sound then
        PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
    end
end

-- info = { name, id, cat, gain, rank, max }; force skips the category filter (tests)
local REP_ICON = "Interface\\Icons\\Achievement_Reputation_01"

function Toasts:Show(info, force, pinned)
    if not force and not ns.db.show[info.cat or "other"] then return end
    if not force and info.kind == "rep" and info.gain < 0 and not ns.db.repLosses then return end

    for _, f in ipairs(active) do
        local d = f.d
        if d.name == info.name and d.kind == info.kind then
            d.gain = d.gain + info.gain
            d.rank = info.rank
            d.max = info.max or d.max
            d.reaction = info.reaction or d.reaction
            d.newStanding = info.newStanding or d.newStanding
            if d.t > FADE_IN then d.t = FADE_IN end
            d.up = 0
            f.style.Update(f, d)
            if d.hover and GameTooltip:IsOwned(f) then ns.Tooltip.Show(f) end
            Sounds(d)
            return
        end
    end

    while #active >= ns.db.maxShown do
        local victim = active[1]
        for _, f in ipairs(active) do
            if f.d.t > victim.d.t then victim = f end -- closest to finishing
        end
        Release(victim, true)
    end

    local style = ns:GetStyle()
    local f = Acquire(style)
    local startAt = info.rank
    if info.max then startAt = math.min(info.max, math.max(0, info.rank - info.gain)) end
    f.d = {
        kind = info.kind, name = info.name, id = info.id, cat = info.cat or "other",
        icon = info.kind == "rep" and REP_ICON or ns.IconFor(info.id),
        gain = info.gain, rank = info.rank, max = info.max,
        reaction = info.reaction, newStanding = info.newStanding,
        disp = startAt,
        t = 0, up = 0, drift = DRIFT, pinned = pinned,
    }
    table.insert(active, f)
    style.Update(f, f.d)
    self:Layout()
    Place(f)
    driver:Show()
    if not pinned then Sounds(f.d, true) end
end

function Toasts:Clear()
    for i = #active, 1, -1 do Release(active[i], true) end
end

function Toasts:Count() return #active end

local SAMPLES = {
    { name = "Daggers", id = 173, gain = 1, rank = 87,  max = 135 },
    { name = "Fishing", id = 356, gain = 1, rank = 112, max = 150 },
    { name = "Cooking", id = 185, gain = 1, rank = 150, max = 150 },
    { name = "Mining",  id = 186, gain = 2, rank = 76,  max = 150 },
    { name = "Herbalism", id = 182, gain = 1, rank = 60, max = 75 },
    { name = "Defense", id = 95,  gain = 1, rank = 101, max = 135 },
    { kind = "rep", name = "Booty Bay", id = 21, cat = "reputation", gain = 25, rank = 1250, max = 6000, reaction = 5 },
}
local PREVIEW = { 1, 7, 3, 2, 4, 5 } -- Daggers, a reputation, Cooking (capped), Fishing, ...

local function Sample(s)
    return { kind = s.kind, name = s.name, id = s.id, cat = s.cat or ns.Category(s.id), gain = s.gain,
             rank = s.rank, max = s.max, reaction = s.reaction }
end

-- Hold sample popups on screen (Edit Mode / unlock) so size and position can be judged.
function Toasts:SetPreview(on)
    self.previewing = on and true or false
    self:Clear()
    if not on then return end
    for i = math.min(ns.db.maxShown, #PREVIEW), 1, -1 do
        self:Show(Sample(SAMPLES[PREVIEW[i]]), true, true)
    end
end
function Toasts:Test()
    if self.previewing then self:SetPreview(true) return end
    for n, i in ipairs({ 1, 2, 3, 7 }) do -- three skills, then a reputation
        C_Timer.After((n - 1) * 0.6, function() Toasts:Show(Sample(SAMPLES[i]), true) end)
    end
end

---------------------------------------------------------------------------
-- Wiring
---------------------------------------------------------------------------
ns:On("INIT", function()
    CreateAnchor()
    driver:SetScript("OnUpdate", OnUpdate)
    Toasts:ApplyPosition()
end)

ns:On("SKILL_UP", function(info) Toasts:Show(info) end)
ns:On("REP_CHANGE", function(info) Toasts:Show(info) end)

ns:On("SETTINGS_CHANGED", function(key)
    if key == "style" or key == "all" then Toasts:Clear() end
    if Toasts.previewing and (key == "style" or key == "maxShown" or key == "all") then Toasts:SetPreview(true) end
    if key == "point" or key == "scale" or key == "all" then Toasts:ApplyPosition() end
    if key == "growth" or key == "all" then
        Toasts:Layout()
        for _, f in ipairs(active) do f.d.y = f.d.ty Place(f) end
    end
end)

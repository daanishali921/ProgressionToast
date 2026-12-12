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
    local n, w, h, gap = ns.db.maxShown, 0, 0, 0
    for _, g in ipairs(ns.STYLE_GROUPS) do -- room for the widest and tallest of the chosen styles
        local st = ns:GetStyle(g.key)
        w, h, gap = math.max(w, st.width or 200), math.max(h, st.height or 20), math.max(gap, st.spacing or 4)
    end
    return w, h * n + gap * (n - 1)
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

local groupPool = {}

local function ReleaseRow(r)
    if ns.Tooltip then ns.Tooltip.Hide(r) end
    r:Hide()
    r:ClearAllPoints()
    r:SetParent(anchor)
    r:SetScale(1)
    r.d = nil
    table.insert(pools[r.style.key], r)
end

local function Release(f, skipLayout)
    if ns.Tooltip then ns.Tooltip.Hide(f) end
    f:Hide()
    f:ClearAllPoints()
    for i, a in ipairs(active) do
        if a == f then table.remove(active, i) break end
    end
    if f.isGroup == true then
        if ns.Tooltip then ns.Tooltip.Hide(f.head) end
        for _, r in ipairs(f.rows) do ReleaseRow(r) end
        for i = #f.rows, 1, -1 do f.rows[i] = nil end
        table.insert(groupPool, f)
    else
        table.insert(pools[f.style.key], f)
    end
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
        if f.isGroup == true then d.hover = Toasts.GroupHovered(f) d.anim = d.anim + elapsed end
        if (d.pinned or d.hover) and d.t > FADE_IN then d.t = FADE_IN end -- hovering keeps it up
        local holdThis = hold + (d.extraHold or 0)
        if d.t >= FADE_IN + holdThis + FADE_OUT then
            Release(f)
        else
            local a
            if d.t < FADE_IN then
                local p = d.t / FADE_IN
                a, d.drift = p, (1 - p) * DRIFT
            elseif d.t < FADE_IN + holdThis then
                a, d.drift = 1, 0
            else
                a, d.drift = 1 - (d.t - FADE_IN - holdThis) / FADE_OUT, 0
            end
            d.y = d.y + (d.ty - d.y) * math.min(1, elapsed * SLIDE)
            if d.max then d.disp = d.disp + (d.rank - d.disp) * math.min(1, elapsed * FILL) end
            f:SetAlpha(a)
            Place(f)
            if f.isGroup == true then
                Toasts.AnimateGroup(f, elapsed)
            elseif f.style.Animate then
                f.style.Animate(f, d, elapsed)
            end
        end
    end
    if #active == 0 then
        driver:Hide()
        if Toasts.raised then anchor:SetFrameStrata("HIGH") Toasts.raised = false end
    end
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

-- "Most on screen at once" applies to skill popups only: reputation popups don't count
-- toward it and are never pushed off, so every faction that changed stays visible.
local function IsRepToast(f) return f.isGroup == true or f.d.kind == "rep" end
local function MakeRoom()
    while true do
        local n, victim = 0, nil
        for _, f in ipairs(active) do
            if not IsRepToast(f) then
                n = n + 1
                if not victim or f.d.t > victim.d.t then victim = f end -- closest to finishing
            end
        end
        if n < ns.db.maxShown or not victim then return end
        Release(victim, true)
    end
end

-- info = { name, id, cat, gain, rank, max }; force skips the category filter (tests)
local REP_ICON = "Interface\\Icons\\Achievement_Reputation_01"

function Toasts:Show(info, force, pinned)
    if not force and not ns.db.show[info.cat or "other"] then return end
    if not force and info.kind == "rep" and info.gain < 0 and not ns.db.repLosses then return end

    if info.kind == "rep" and Toasts.MergeIntoGroup(info) then return end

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

    if info.kind ~= "rep" then MakeRoom() end -- reputation never waits for room or pushes others off

    local style = ns:StyleFor(info.kind == "rep" and "reputation" or (info.cat or "other"))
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

---------------------------------------------------------------------------
-- Nested reputation popups: a header ("Horde") on top, its factions unfolding underneath
---------------------------------------------------------------------------
local ROW_SCALE = 0.9    -- factions are drawn a little smaller than the header line
local HEAD_H = 16
local STAGGER = 0.09     -- seconds between each faction appearing
local ROW_FADE = 0.18
local ROW_DROP = 5       -- units each faction slides down while appearing

local function NewGroup()
    local g = CreateFrame("Frame", nil, anchor)
    g.isGroup = true
    g.rows = {}
    g.ticks = {}
    local head = CreateFrame("Frame", nil, g)
    head:SetPoint("TOPLEFT") head:SetPoint("TOPRIGHT")
    head:SetHeight(HEAD_H)
    -- "flat" styles (Reputation window) draw the header like the window's own group header
    head.box = head:CreateTexture(nil, "BACKGROUND")
    head.box:SetAllPoints()
    head.box:Hide()
    head.minus = head:CreateTexture(nil, "BORDER")
    head.minus:SetPoint("RIGHT", -8, -1)
    head.minus:Hide()
    head.name = head:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    head.name:SetPoint("LEFT", 2, 0)
    head.value = head:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    head.value:SetPoint("RIGHT", -2, 0)
    if head.SetMouseMotionEnabled and head.SetMouseClickEnabled then
        head:SetMouseClickEnabled(false)
        head:SetMouseMotionEnabled(true)
        head:SetScript("OnEnter", function(self) self.hover = true ns.Tooltip.Show(self) end)
        head:SetScript("OnLeave", function(self) self.hover = false ns.Tooltip.Hide(self) end)
    end
    g.head = head
    g.line = g:CreateTexture(nil, "ARTWORK")
    g.line:SetColorTexture(1, 0.82, 0, 0.35)
    g.line:SetWidth(1)
    return g
end

-- Look of the group for its style: nested (header line, indented smaller rows, guide line) or
-- flat like the Reputation window (header box, full-width rows straight underneath).
local FLAT_HEAD_H = 26
local function ConfigureGroup(g)
    local flat = g.style.groupFlat and true or false
    g.flat = flat
    g.scale = flat and 1 or ROW_SCALE
    g.headH = flat and FLAT_HEAD_H or HEAD_H
    local h = g.head
    h:SetHeight(g.headH)
    h.name:ClearAllPoints()
    h.name:SetPoint("LEFT", flat and 10 or 2, 0)
    if flat then
        if ns.AtlasInfo and ns.AtlasInfo("common-button-list-collapseExpand") then
            h.box:SetAtlas("common-button-list-collapseExpand")
        else
            h.box:SetColorTexture(0.17, 0.1, 0.04, 0.9)
        end
        if ns.AtlasInfo and ns.AtlasInfo("common-button-list-minus") then
            h.minus:SetAtlas("common-button-list-minus", true)
            h.minus:Show()
        else
            h.minus:Hide()
        end
        h.box:Show()
    else
        h.box:Hide()
        h.minus:Hide()
    end
    g.line:SetShown(not flat)
end

local function Tick(g, i)
    local t = g.ticks[i]
    if not t then
        t = g:CreateTexture(nil, "ARTWORK")
        t:SetColorTexture(1, 0.82, 0, 0.35)
        t:SetSize(6, 1)
        g.ticks[i] = t
    end
    return t
end

local function RowData(info, born)
    local startAt = info.rank
    if info.max then startAt = math.min(info.max, math.max(0, info.rank - info.gain)) end
    return { kind = "rep", name = info.name, id = info.id, cat = "reputation", icon = REP_ICON,
             gain = info.gain, rank = info.rank, max = info.max, reaction = info.reaction,
             newStanding = info.newStanding, disp = startAt, from = startAt, pos = info.pos,
             t = 0, up = 0, drift = 0, born = born }
end

local function UpdateHead(g)
    local h, hd = g.head, g.head.d
    h.name:SetText(hd.gain ~= 0 and (hd.name .. " " .. ns.GainText(hd)) or hd.name)
    h.value:SetText(hd.max and ns.ValueText(hd) or "")
    hd.children = {}
    for _, r in ipairs(g.rows) do table.insert(hd.children, r.d) end
end

-- Size and place the header line and the faction rows (in the group's own units).
local function LayoutGroup(g)
    local style = g.style
    local sc, headH = g.scale or ROW_SCALE, g.headH or HEAD_H
    local W, H = style.width or 200, (style.height or 20) * sc
    local gap = (style.spacing or 4) * sc
    local indent = W * (1 - sc)
    g:SetSize(W, headH + #g.rows * (H + gap))
    local y = headH + gap
    for i, r in ipairs(g.rows) do
        r.slotY = y
        local tick = Tick(g, i)
        tick:ClearAllPoints()
        tick:SetPoint("LEFT", g, "TOPLEFT", indent * 0.4, -(y + H / 2))
        tick:SetWidth(math.max(1, indent * 0.6 - 2))
        if g.flat then tick:Hide() end
        y = y + H + gap
    end
    for i = #g.rows + 1, #g.ticks do g.ticks[i]:Hide() end
    g.line:ClearAllPoints()
    g.line:SetPoint("TOPLEFT", g, "TOPLEFT", indent * 0.4, -headH)
    g.line:SetHeight(math.max(1, (g.rows[#g.rows] and g.rows[#g.rows].slotY or headH) + H / 2 - headH))
end

local function AddRow(g, info)
    local r = Acquire(g.style)
    r:SetParent(g)
    r:SetScale(g.scale or ROW_SCALE)
    r:SetAlpha(0)
    r.d = RowData(info, g.d.anim)
    r.d.index = r.d.born > 0 and 0 or #g.rows -- rows added later unfold right away
    table.insert(g.rows, r)
    g.style.Update(r, r.d)
    return r
end

function Toasts.GroupHovered(g)
    if g.head.hover == true then return true end
    for _, r in ipairs(g.rows) do if r.d and r.d.hover then return true end end
    return false
end

function Toasts.AnimateGroup(g, elapsed)
    local style = g.style
    local sc, headH = g.scale or ROW_SCALE, g.headH or HEAD_H
    local H = (style.height or 20) * sc
    local reach = 0 -- how far down the guide line has grown
    for i, r in ipairs(g.rows) do
        local d = r.d
        local start = d.born + FADE_IN * 0.5 + STAGGER * d.index
        local p = math.max(0, math.min(1, (g.d.anim - start) / ROW_FADE))
        local tick = g.ticks[i]
        if tick then tick:SetShown(p > 0 and not g.flat) tick:SetAlpha(p) end
        if p > 0 then reach = math.max(reach, r.slotY - headH + (H / 2) * p) end
        r:SetAlpha(p)
        r:ClearAllPoints()
        r:SetPoint("TOPRIGHT", g, "TOPRIGHT", 0, -(r.slotY - (1 - p) * ROW_DROP) / sc)
        if p > 0 then
            d.t = d.t + elapsed
            d.up = d.up + elapsed -- drives each row's gain flash; without it the flash never fades
            if d.max then d.disp = d.disp + (d.rank - d.disp) * math.min(1, elapsed * FILL) end
            if style.Animate then style.Animate(r, d, elapsed) end
        end
    end
    g.line:SetShown(reach > 0 and not g.flat)
    if reach > 0 then g.line:SetHeight(reach) end
end

local function MergeRow(g, info)
    for _, r in ipairs(g.rows) do
        local d = r.d
        if d.name == info.name then
            d.gain = d.gain + info.gain
            d.rank, d.max = info.rank, info.max or d.max
            d.reaction = info.reaction or d.reaction
            d.newStanding = info.newStanding or d.newStanding
            d.up = 0
            g.style.Update(r, d)
            return true
        end
    end
end

-- A faction that changes again while its group is still up: update that row.
function Toasts.MergeIntoGroup(info)
    for _, g in ipairs(active) do
        if g.isGroup == true and g.d.name == info.name then -- the header itself ("Horde")
            g.head.d.gain = g.head.d.gain + info.gain
            if info.max then g.head.d.rank, g.head.d.max, g.head.d.reaction = info.rank, info.max, info.reaction end
            if g.d.t > FADE_IN then g.d.t = FADE_IN end
            UpdateHead(g)
            return true
        end
        if g.isGroup == true and MergeRow(g, info) then
            if g.d.t > FADE_IN then g.d.t = FADE_IN end
            UpdateHead(g)
            return true
        end
        -- another faction under the same header: join the open group at its panel place
        if g.isGroup == true and info.parent and info.parent == g.d.name then
            if info.gain < 0 and not ns.db.repLosses then return true end
            AddRow(g, info)
            ns.SortByPanel(g.rows, function(r) return r.d end)
            if g.d.t > FADE_IN then g.d.t = FADE_IN end
            g.d.extraHold = STAGGER * #g.rows
            UpdateHead(g)
            LayoutGroup(g)
            Toasts:Layout()
            return true
        end
    end
end

-- info = { name = header, head = rep info (may have no bar), children = { rep infos } }
function Toasts:ShowGroup(info, force, pinned)
    if not force and not ns.db.show.reputation then return end
    local kids = {}
    for _, c in ipairs(info.children or {}) do
        if force or c.gain >= 0 or ns.db.repLosses then table.insert(kids, c) end
    end
    local head = info.head or { kind = "rep", name = info.name, gain = 0, rank = 0 }
    if #kids == 0 then
        if head.gain ~= 0 then self:Show(head, force, pinned) end
        return
    end
    if #kids == 1 and head.gain == 0 then self:Show(kids[1], force, pinned) return end

    -- already showing this header: fold the new numbers in
    for _, g in ipairs(active) do
        if g.isGroup == true and g.d.name == info.name then
            g.head.d.gain = g.head.d.gain + head.gain
            if head.max then g.head.d.rank, g.head.d.max, g.head.d.reaction = head.rank, head.max, head.reaction end
            for _, c in ipairs(kids) do
                if not MergeRow(g, c) then AddRow(g, c) end
            end
            ns.SortByPanel(g.rows, function(r) return r.d end) -- newcomers take their place in panel order
            if g.d.t > FADE_IN then g.d.t = FADE_IN end
            g.d.extraHold = STAGGER * #g.rows
            UpdateHead(g)
            LayoutGroup(g)
            self:Layout()
            return
        end
    end


    local g = table.remove(groupPool) or NewGroup()
    g.style = ns:GetStyle("reputation")
    ConfigureGroup(g)
    g:SetAlpha(0)
    g:Show()
    g.d = { kind = "repgroup", name = info.name, cat = "reputation", t = 0, anim = 0, up = 0, drift = DRIFT, pinned = pinned }
    g.head.d = { kind = "rep", name = head.name, id = head.id, cat = "reputation", gain = head.gain,
                 rank = head.rank or 0, max = head.max, reaction = head.reaction }
    ns.SortByPanel(kids)
    for _, c in ipairs(kids) do AddRow(g, c) end
    g.d.extraHold = STAGGER * #g.rows
    UpdateHead(g)
    LayoutGroup(g)
    table.insert(active, g)
    self:Layout()
    Place(g)
    driver:Show()
    if not pinned then
        local loud = false
        for _, r in ipairs(g.rows) do if ns.IsCapped(r.d) then loud = true end end
        if loud and ns.db.capSound then PlaySound(SOUNDKIT.IG_QUEST_LIST_COMPLETE)
        elseif ns.db.sound then PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON) end
    end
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
local GROUP_SAMPLE = {
    name = "Horde",
    head = { kind = "rep", name = "Horde", cat = "reputation", gain = 25, rank = 0 },
    children = {
        { kind = "rep", name = "Orgrimmar", id = 76, cat = "reputation", gain = 25, rank = 1625, max = 6000, reaction = 5 },
        { kind = "rep", name = "Darkspear Trolls", id = 530, cat = "reputation", gain = 25, rank = 2100, max = 3000, reaction = 4 },
        { kind = "rep", name = "Thunder Bluff", id = 81, cat = "reputation", gain = 25, rank = 400, max = 3000, reaction = 4 },
        { kind = "rep", name = "Undercity", id = 68, cat = "reputation", gain = 25, rank = 950, max = 3000, reaction = 4 },
    },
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
-- Previews: one moment at a time, at the popups' real spot and size. From the options panel they
-- are lifted above the settings window until they fade.
local STANDING_SAMPLE = { kind = "rep", name = "Darkspear Trolls", id = 530, cat = "reputation",
                          gain = 250, rank = 150, max = 6000, reaction = 5, newStanding = 5 }
Toasts.PREVIEWS = {
    { key = "weapon",     label = "Weapon skill" },
    { key = "profession", label = "Profession" },
    { key = "reputation", label = "Reputation" },
    { key = "standing",   label = "Standing up" },
    { key = "turnin",     label = "Quest turn-in" },
    { key = "all",        label = "Everything" },
}
function Toasts:Preview(kind, raise)
    if self.previewing then self:SetPreview(true) return end
    if raise then anchor:SetFrameStrata("FULLSCREEN_DIALOG") self.raised = true end
    if kind == "reputation" then self:Show(Sample(SAMPLES[7]), true)
    elseif kind == "profession" then self:Show(Sample(SAMPLES[4]), true)
    elseif kind == "standing" then self:Show(STANDING_SAMPLE, true)
    elseif kind == "turnin" then self:ShowGroup(GROUP_SAMPLE, true)
    elseif kind == "all" then self:Test()
    else self:Show(Sample(SAMPLES[1]), true) end
end

-- One sample of a single group, for when its style is changed.
function Toasts:TestGroup(group, raise) self:Preview(group, raise) end

function Toasts:Test()
    if self.previewing then self:SetPreview(true) return end
    for n, i in ipairs({ 1, 2, 3, 7 }) do -- three skills, then a reputation
        C_Timer.After((n - 1) * 0.6, function() Toasts:Show(Sample(SAMPLES[i]), true) end)
    end
    C_Timer.After(2.4, function() Toasts:ShowGroup(GROUP_SAMPLE, true) end) -- then a quest turn-in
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
ns:On("REP_GROUP", function(info) Toasts:ShowGroup(info) end)

ns:On("SETTINGS_CHANGED", function(key)
    if key == "style" or key == "all" then Toasts:Clear() end
    if Toasts.previewing and (key == "style" or key == "maxShown" or key == "all") then Toasts:SetPreview(true) end
    if key == "point" or key == "scale" or key == "all" then Toasts:ApplyPosition() end
    if key == "growth" or key == "all" then
        Toasts:Layout()
        for _, f in ipairs(active) do f.d.y = f.d.ty Place(f) end
    end
end)

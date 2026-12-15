-- ProgressionToast core: settings, a tiny event bus, the style registry and helpers shared by styles.
local ADDON, ns = ...
_G.ProgressionToast = ns -- handy for /dump and for future plug-in modules

ns.version = "3.2.4"

---------------------------------------------------------------------------
-- Settings
---------------------------------------------------------------------------
ns.DEFAULTS = {
    dbVersion = 2,
    styles    = {},         -- per group: { weapon = key, profession = key, reputation = key }
    duration  = 3,          -- seconds fully visible
    scale     = 1,
    maxShown  = 3,
    growth    = "UP",       -- "UP" or "DOWN" from the anchor
    point     = { "BOTTOM", "BOTTOM", 0, 150 },
    sound     = false,      -- sound on every skill-up
    capSound  = true,       -- sound when a skill reaches its cap
    show      = { weapon = true, profession = true, secondary = true, other = true, reputation = true },
    repLosses = true,       -- also pop up when reputation goes down
    editMode  = true,       -- show a movable box in Blizzard's Edit Mode
    perLayout = true,       -- remember a position per Edit Mode layout
    snap      = true,
    tooltips  = true,       -- hover a popup for details       -- snap like Edit Mode when moving (follows Edit Mode's Snap setting)
    layoutPoints = {},      -- [layout name] = point (UIParent units)
}

local function CopyDefaults(src, dst)
    for k, v in pairs(src) do
        if type(v) == "table" then
            if type(dst[k]) ~= "table" then dst[k] = {} end
            CopyDefaults(v, dst[k])
        elseif dst[k] == nil then
            dst[k] = v
        end
    end
end

function ns:InitDB()
    local db = ProgressionToastDB
    if type(db) ~= "table" or (db.dbVersion or 1) < ns.DEFAULTS.dbVersion then
        db = {} -- settings from 1.x don't map onto 2.x
    end
    CopyDefaults(ns.DEFAULTS, db)
    -- one style per group; an older single "style" setting carries over to all of them
    local base = db.style or "castbar"
    db.style = nil
    for _, g in ipairs(ns.STYLE_GROUPS) do
        if type(db.styles[g.key]) ~= "string" then db.styles[g.key] = (g.key == "reputation") and "repwindow" or base end
    end
    -- 3.2: reputation popups switch once to the new Reputation window look (still changeable)
    -- 3.2.4: reputation losses are shown by default (once, for settings saved before then)
    if not db.repLossesIntroduced then
        db.repLosses = true
        db.repLossesIntroduced = true
    end
    if not db.repWindowIntroduced then
        db.styles.reputation = "repwindow"
        db.repWindowIntroduced = true
    end
    ProgressionToastDB = db
    ns.db = db
end

function ns:ResetDB()
    ProgressionToastDB = nil
    ns:InitDB()
    ns:Fire("SETTINGS_CHANGED", "all")
end

-- Current Edit Mode layout name, if the client has Edit Mode.
function ns:LayoutKey()
    local mgr = EditModeManagerFrame
    if mgr and mgr.GetActiveLayoutInfo then
        local ok, info = pcall(mgr.GetActiveLayoutInfo, mgr)
        if ok and type(info) == "table" and info.layoutName then return info.layoutName end
    end
end

-- Where the popups sit (UIParent units): per Edit Mode layout when enabled, else the global point.
function ns:GetPoint()
    local key = ns.db.perLayout and ns:LayoutKey()
    return key and ns.db.layoutPoints[key] or ns.db.point
end

function ns:SavePoint(point)
    local key = ns.db.perLayout and ns:LayoutKey()
    if key then ns.db.layoutPoints[key] = point else ns.db.point = point end
    ns:Fire("SETTINGS_CHANGED", "point")
end

function ns:Set(key, value)
    if key == "style" then return ns:SetStyle(nil, value) end -- all groups at once
    ns.db[key] = value
    ns:Fire("SETTINGS_CHANGED", key)
end

---------------------------------------------------------------------------
-- Event bus: modules talk through ns:On / ns:Fire
--   INIT                       saved variables are ready
--   SKILL_UP (info)            a skill went up {name,id,cat,gain,rank,max}
--   REP_CHANGE (info)          reputation changed {kind="rep",name,id,gain,rank,max,reaction,newStanding}
--   SETTINGS_CHANGED (key)     a setting changed ("all" after a reset)
---------------------------------------------------------------------------
local handlers = {}
function ns:On(event, fn)
    handlers[event] = handlers[event] or {}
    table.insert(handlers[event], fn)
end
function ns:Fire(event, ...)
    local list = handlers[event]
    if not list then return end
    for _, fn in ipairs(list) do fn(...) end
end

---------------------------------------------------------------------------
-- Style registry
--   ns:RegisterStyle(key, {
--       name    = "Shown in options",
--       width, height, spacing,          -- frame size and gap between stacked toasts
--       Create  = function(frame) end,   -- build textures once per frame (frames are pooled)
--       Update  = function(frame, d) end,-- fill in text/colours whenever the data changes
--       Animate = function(frame, d, elapsed) end, -- optional, every frame while visible
--   })
-- d = { name, id, cat, icon, gain, rank, max, disp (eased rank for bars), up (seconds since last gain) }
---------------------------------------------------------------------------
ns.styles, ns.styleOrder = {}, {}
function ns:RegisterStyle(key, def)
    def.key = key
    if not ns.styles[key] then table.insert(ns.styleOrder, key) end
    ns.styles[key] = def
end
-- Each kind of popup has its own look. "other" skills (languages, armor) go with weapons;
-- secondary skills (Fishing, Cooking, First Aid) go with professions.
ns.STYLE_GROUPS = {
    { key = "weapon",     label = "Weapon skills and Defense", short = "Weapons" },
    { key = "profession", label = "Professions",               short = "Professions" },
    { key = "reputation", label = "Reputation",                short = "Reputation" },
}
local GROUP_OF = { weapon = "weapon", other = "weapon", profession = "profession", secondary = "profession", reputation = "reputation" }
function ns.StyleGroup(cat) return GROUP_OF[cat or "other"] or "weapon" end

function ns:GetStyle(group)
    local key = ns.db.styles[group or "weapon"]
    return ns.styles[key] or ns.styles[ns.styleOrder[1]]
end
function ns:StyleFor(cat) return ns:GetStyle(ns.StyleGroup(cat)) end

-- group nil = every group
function ns:SetStyle(group, key)
    if not ns.styles[key] then return end
    for _, g in ipairs(ns.STYLE_GROUPS) do
        if group == nil or g.key == group then ns.db.styles[g.key] = key end
    end
    ns:Fire("SETTINGS_CHANGED", "style")
end

---------------------------------------------------------------------------
-- Shared media and helpers for styles
---------------------------------------------------------------------------
ns.Media = {
    statusBar     = "Interface\\TargetingFrame\\UI-StatusBar",
    skillBar      = "Interface\\PaperDollInfoFrame\\UI-Character-Skills-Bar",
    skillBorder   = "Interface\\PaperDollInfoFrame\\UI-Character-Skills-BarBorder",
    castBorder    = "Interface\\CastingBar\\UI-CastingBar-Border-Small",
    castFlash     = "Interface\\CastingBar\\UI-CastingBar-Flash-Small",
    spark         = "Interface\\CastingBar\\UI-CastingBar-Spark",
    tooltipBorder = "Interface\\Tooltips\\UI-Tooltip-Border",
    dialogBgDark  = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
    dialogBg      = "Interface\\DialogFrame\\UI-DialogBox-Background",
    slot          = "Interface\\Buttons\\UI-Quickslot2",
}

ns.Colors = {
    bar      = { 0.25, 0.40, 0.90 },
    skillBar = { 0.15, 0.30, 1.00 },
    cap      = { 1.00, 0.50, 0.00 },
}

function ns.IsSecret(v)
    return issecretvalue and issecretvalue(v) or false
end

function ns.IsRep(d) return d.kind == "rep" end

function ns.IsCapped(d)
    if ns.IsRep(d) then return (d.reaction or 0) >= 8 end -- Exalted
    return d.max and d.rank >= d.max or false
end

local function Big(n)
    if type(BreakUpLargeNumbers) == "function" then
        local ok, s = pcall(BreakUpLargeNumbers, n)
        if ok and s then return s end
    end
    return tostring(n)
end
ns.Big = Big

function ns.GainText(d)
    if d.gain < 0 then return ("|cffff2020%s|r"):format(Big(d.gain)) end
    return ("|cff20ff20+%s|r"):format(Big(d.gain))
end

function ns.ValueText(d)
    if ns.IsRep(d) then
        if not d.max then return "" end
        if ns.IsCapped(d) then return ns.RepStanding(d.reaction) end
        if d.newStanding then return ns.RepStanding(d.newStanding) end
        return ("%s/%s"):format(Big(d.rank), Big(d.max))
    end
    if d.max then return ("%d/%d"):format(d.rank, d.max) end
    return tostring(d.rank)
end

-- Short text for "this has reached the top" in styles that say so.
function ns.CapText(d)
    if ns.IsRep(d) then return ns.RepStanding(d.reaction) end
    if d.cat == "weapon" then return "Maxed for your level" end
    return "Skill capped — train the next rank"
end

-- Reputation colours: Blizzard's FACTION_BAR_COLORS, with its classic values as fallback.
local REP_FALLBACK = {
    { 0.8, 0.3, 0.22 }, { 0.8, 0.3, 0.22 }, { 0.75, 0.27, 0 }, { 0.9, 0.7, 0 },
    { 0, 0.6, 0.1 }, { 0, 0.6, 0.1 }, { 0, 0.6, 0.1 }, { 0, 0.6, 0.1 },
}
function ns.RepColor(reaction)
    local c = type(FACTION_BAR_COLORS) == "table" and FACTION_BAR_COLORS[reaction]
    if type(c) == "table" and c.r then return c.r, c.g, c.b end
    c = REP_FALLBACK[reaction] or REP_FALLBACK[4]
    return c[1], c[2], c[3]
end

-- Which of Forever's reputation fills to use (same mapping as its watched-reputation bar).
function ns.RepFillRow(reaction)
    if (reaction or 4) <= 2 then return "red" end
    if reaction == 3 then return "orange" end
    if reaction == 4 then return "gold" end
    return "green"
end

function ns.Glow(d, seconds)
    return math.max(0, 1 - (d.up or 99) / (seconds or 0.6))
end

-- Horizontal/vertical alpha gradient on a solid texture, across client API versions.
function ns.Gradient(tex, orientation, r, g, b, a1, a2)
    tex:SetColorTexture(1, 1, 1, 1)
    if CreateColor and tex.SetGradient then
        local ok = pcall(tex.SetGradient, tex, orientation, CreateColor(r, g, b, a1), CreateColor(r, g, b, a2))
        if ok then return end
    end
    if tex.SetGradientAlpha then tex:SetGradientAlpha(orientation, r, g, b, a1, r, g, b, a2) end
end

-- A status bar with a dark backing. Returns the bar.
function ns.MakeBar(parent, texture, w, h)
    local bar = CreateFrame("StatusBar", nil, parent)
    bar:SetStatusBarTexture(texture or ns.Media.statusBar)
    bar:SetSize(w, h)
    bar:SetMinMaxValues(0, 1)
    bar:SetValue(0)
    bar.bg = bar:CreateTexture(nil, "BACKGROUND")
    bar.bg:SetAllPoints()
    bar.bg:SetColorTexture(0, 0, 0, 0.55)
    return bar
end

function ns.SetBarColor(bar, d, normal)
    if ns.IsRep(d) then bar:SetStatusBarColor(ns.RepColor(d.reaction or 4)) return end
    local c = ns.IsCapped(d) and ns.Colors.cap or normal or ns.Colors.bar
    bar:SetStatusBarColor(c[1], c[2], c[3])
end

-- Bar range from data; the value itself is animated through d.disp.
function ns.SetBarRange(bar, d)
    if d.max then
        bar:SetMinMaxValues(0, d.max)
        bar:SetValue(d.disp or d.rank)
        bar:Show()
    else
        bar:Hide()
    end
end

-- Cast-bar spark, additive; position it with ns.PlaceSpark.
function ns.MakeSpark(bar, w, h)
    local s = bar:CreateTexture(nil, "OVERLAY")
    s:SetTexture(ns.Media.spark)
    s:SetBlendMode("ADD")
    s:SetSize(w, h)
    s:SetAlpha(0)
    return s
end

function ns.PlaceSpark(spark, bar, d)
    if not d.max or d.max <= 0 then spark:SetAlpha(0) return end
    local pct = math.min(1, (d.disp or d.rank) / d.max)
    spark:ClearAllPoints()
    spark:SetPoint("CENTER", bar, "LEFT", bar:GetWidth() * pct, 0)
    spark:SetAlpha(ns.Glow(d))
end

function ns:Print(msg)
    print("|cffffd100ProgressionToast:|r " .. msg)
end

---------------------------------------------------------------------------
-- Boot
---------------------------------------------------------------------------
local boot = CreateFrame("Frame")
boot:RegisterEvent("ADDON_LOADED")
boot:SetScript("OnEvent", function(self, _, name)
    if name ~= ADDON then return end
    self:UnregisterEvent("ADDON_LOADED")
    ns:InitDB()
    ns:Fire("INIT")
end)

-- Tooltip: hover a popup for details about the skill, laid out like Forever's own tooltips.
-- Every number comes from the game or from Blizzard's own Forever code:
--   weapon skills  -> Blizzard_UIPanels_Game/Camelot/SkillsFrame.lua (Skills tab)
--   Defense, armor -> Blizzard_UIPanels_Game/Camelot/PaperDollFrameStats.lua (character sheet)
-- Text uses the game's own localized strings where they exist.
local ADDON, ns = ...

local Tip = {}
ns.Tooltip = Tip

local RANKS_PER_LEVEL = 5     -- SKILL_RANKS_PER_SKILL_LEVEL
local STAT_PER_DEFENSE = 0.04 -- PaperDollFrame_SetDefense
local RAID_BOSS_LEVEL = 63
local DEFENSE_ID = 95
local RANGED = { [45] = true, [46] = true, [176] = true, [226] = true, [228] = true }
local TIER = { [75] = "Apprentice", [150] = "Journeyman", [225] = "Expert", [300] = "Artisan" }

-- Blizzard's colour objects, with their standard values as fallback.
local function Color(name, r, g, b)
    local c = _G[name]
    if type(c) == "table" and c.r then return c.r, c.g, c.b end
    return r, g, b
end
local function NORMAL() return Color("NORMAL_FONT_COLOR", 1, 0.82, 0) end
local function WHITE() return Color("HIGHLIGHT_FONT_COLOR", 1, 1, 1) end
local function GRAY() return Color("GRAY_FONT_COLOR", 0.5, 0.5, 0.5) end
local function GREEN() return Color("GREEN_FONT_COLOR", 0.1, 1, 0.1) end
local function ORANGE() return Color("ORANGE_FONT_COLOR", 1, 0.5, 0.25) end

local function S(name, fallback) local v = _G[name] return type(v) == "string" and v or fallback end

local function Fmt(fmt, ...)
    local ok, s = pcall(string.format, fmt, ...)
    return ok and s or nil
end

-- Call an API that returns numbers; skip secret or missing values.
local function Num(fn, ...)
    if type(fn) ~= "function" then return end
    local r = { pcall(fn, ...) }
    if not r[1] then return end
    for i = 2, #r do if ns.IsSecret(r[i]) then return end end
    return select(2, unpack(r))
end

local function Signed(v)
    if v == 0 then v = 0 end -- no "-0.00%"
    local s = ("%.2f%%"):format(v)
    return v > 0 and ("+" .. s) or s
end

local function Big(n)
    if type(BreakUpLargeNumbers) == "function" then
        local ok, s = pcall(BreakUpLargeNumbers, n)
        if ok then return s end
    end
    return tostring(n)
end

local function Category(tt, text) tt:AddLine(" ") tt:AddLine(text, WHITE()) end
local function Row(tt, text) tt:AddLine(text, NORMAL()) end
local function Wrapped(tt, text) local r, g, b = NORMAL() tt:AddLine(text, r, g, b, true) end

---------------------------------------------------------------------------
-- Weapon skills (Skills tab): 0.04% per point between target defense and your skill
---------------------------------------------------------------------------
local function WeaponDelta(levelOffset, skill)
    return ((UnitLevel("player") + levelOffset) * RANKS_PER_LEVEL - skill) * -0.04
end

local function AddWeapon(tt, d, mod)
    local skill = d.rank + (mod or 0)
    local ranged = RANGED[d.id]

    Category(tt, S("WEAPON_SKILL_DETAIL_SAME_LEVEL_HEADER", "Against enemies your level"))
    local v = Signed(WeaponDelta(0, skill))
    local fmt = ranged and S("WEAPON_SKILL_DETAIL_SAME_LEVEL_RANGED", "%s chance to hit, %s chance to crit")
                        or S("WEAPON_SKILL_DETAIL_SAME_LEVEL", "%s chance to hit, %s chance to crit")
    Wrapped(tt, Fmt(fmt, v, v) or (v .. " / " .. v))

    Category(tt, S("WEAPON_SKILL_DETAIL_BOSS_HEADER", "Against raid bosses"))
    local b = Signed(WeaponDelta(RAID_BOSS_LEVEL - UnitLevel("player"), skill))
    local line
    if not ranged and type(GetGlancingBlowChance) == "function" and type(GetGlancingBlowPenalty) == "function" then
        local def = RAID_BOSS_LEVEL * RANKS_PER_LEVEL
        local gc, gp = Num(GetGlancingBlowChance, skill, def), Num(GetGlancingBlowPenalty, skill, def)
        if gc and gp then
            line = Fmt(S("WEAPON_SKILL_DETAIL_BOSS", "%s chance to hit, %s chance to crit, %s glancing blows for -%s damage"),
                b, b, ("%.0f%%"):format(gc * 100), ("%.0f%%"):format(gp * 100))
        end
    end
    if not line then
        line = Fmt(ranged and S("WEAPON_SKILL_DETAIL_BOSS_RANGED", "%s chance to hit, %s chance to crit")
                           or "%s chance to hit, %s chance to crit", b, b)
    end
    Wrapped(tt, line or (b .. " / " .. b))
end

---------------------------------------------------------------------------
-- Defense (character sheet): Defense line, armor damage reduction, avoidance
---------------------------------------------------------------------------
local function AddDefense(tt, d, mod)
    local level = UnitLevel("player")
    local maxDefense = level * RANKS_PER_LEVEL
    local base, modifier = Num(UnitDefenseSkill, "player")
    local effective = base and math.max(0, base + (modifier or 0)) or (d.rank + (mod or 0))
    local bonus = math.max(effective - maxDefense, 0) * STAT_PER_DEFENSE

    tt:AddLine(" ")
    Wrapped(tt, Fmt(S("DEFAULT_STATDEFENSE_TOOLTIP",
        "Increases chance to dodge, block and parry by %.2f%%.|nDecreases chance to be hit and critically hit by %.2f%%."),
        bonus, bonus) or ("%.2f%%"):format(bonus))
    if bonus == 0 then
        tt:AddLine(("Counts from Defense above %d (your level x 5)."):format(maxDefense), GRAY())
    end

    -- armor: the same call the character sheet uses
    local _, armor = Num(UnitArmor, "player")
    local eff = armor and C_PaperDollInfo and Num(C_PaperDollInfo.GetArmorEffectiveness, armor,
        Num(UnitEffectiveLevel, "player") or level)
    if armor and eff then
        Category(tt, ("%s %s"):format(S("ARMOR", "Armor"), Big(armor)))
        Wrapped(tt, Fmt(S("STAT_ARMOR_TOOLTIP", "Reduces physical damage taken by %0.2f%%"), eff * 100)
            or ("%.2f%%"):format(eff * 100))
    end

    -- current avoidance, as the sheet shows it
    local rows = {
        { S("DODGE_CHANCE", "Dodge Chance"), Num(GetDodgeChance) },
        { S("PARRY_CHANCE", "Parry Chance"), Num(GetParryChance) },
        { S("BLOCK_CHANCE", "Block Chance"), Num(GetBlockChance) },
    }
    local first = true
    for _, r in ipairs(rows) do
        if r[2] and r[2] > 0 then
            if first then tt:AddLine(" ") first = false end
            local nr, ng, nb = NORMAL()
            local wr, wg, wb = WHITE()
            tt:AddDoubleLine(r[1], ("%.1f%%"):format(r[2]), nr, ng, nb, wr, wg, wb)
        end
    end
end

---------------------------------------------------------------------------
-- Reputation (like Forever's Reputation window: standing, "(current / max)", description)
---------------------------------------------------------------------------
local function FillRep(tt, d)
    local info = ns.RepDetails and ns.RepDetails(d.name)
    local reaction = d.reaction or (info and info.reaction)
    local capped = ns.IsCapped(d)
    local wr, wg, wb = WHITE()
    if reaction then
        local rr, rg, rb = ns.RepColor(reaction)
        tt:AddDoubleLine(d.name, ns.RepStanding(reaction), wr, wg, wb, rr, rg, rb)
    else
        tt:AddLine(d.name, wr, wg, wb)
    end

    local kind = S("REPUTATION", "Reputation")
    if info and info.atWar then
        local r, g, b = Color("RED_FONT_COLOR", 1, 0.1, 0.1)
        tt:AddDoubleLine(kind, S("AT_WAR", "At War"), 0.5, 0.5, 0.5, r, g, b)
    else
        tt:AddLine(kind, GRAY())
    end

    if info and type(info.desc) == "string" and info.desc ~= "" then
        tt:AddLine(" ")
        tt:AddLine(info.desc, 1, 1, 1, true) -- the Reputation window shows this in white
    end

    if reaction and d.max then
        tt:AddLine(" ")
        if capped then
            tt:AddLine(ns.RepStanding(reaction), WHITE())
        else
            tt:AddLine(("%s (%s / %s)"):format(ns.RepStanding(reaction), ns.Big(d.rank), ns.Big(d.max)), WHITE())
            local nr, ng, nb = NORMAL()
            tt:AddDoubleLine(("To %s"):format(ns.RepStanding(reaction + 1)), ns.Big(d.max - d.rank), nr, ng, nb, wr, wg, wb)
        end
    end

    -- a nested popup's header: list what changed underneath it
    if d.children and #d.children > 0 then
        tt:AddLine(" ")
        for _, c in ipairs(d.children) do
            local right = ns.GainText(c)
            if c.reaction then right = right .. "  " .. ns.RepStanding(c.reaction) end
            tt:AddDoubleLine(c.name, right, wr, wg, wb, 1, 1, 1)
        end
    end

    local net = ns.RepSessionGain and ns.RepSessionGain(d.name) or 0
    if net ~= 0 then
        tt:AddLine(" ")
        if net > 0 then tt:AddLine(("+%s this session"):format(ns.Big(net)), GREEN())
        else tt:AddLine(("%s this session"):format(ns.Big(net)), Color("RED_FONT_COLOR", 1, 0.1, 0.1)) end
    end
end

---------------------------------------------------------------------------
-- Build
---------------------------------------------------------------------------
function Tip.Fill(tt, d)
    if ns.IsRep(d) then return FillRep(tt, d) end
    local info = ns.SkillDetails and ns.SkillDetails(d.name)
    local mod = info and info.mod or 0
    local capped = ns.IsCapped(d)

    -- header: "Name   rank (+bonus)/max", like the character sheet's skill rows
    local value
    if d.max then
        value = (mod ~= 0) and ("%d (%+d)/%d"):format(d.rank, mod, d.max) or ("%d/%d"):format(d.rank, d.max)
    else
        value = tostring(d.rank)
    end
    local wr, wg, wb = WHITE()
    local vr, vg, vb = WHITE()
    if capped then vr, vg, vb = ORANGE() end
    tt:AddDoubleLine(d.name, value, wr, wg, wb, vr, vg, vb)

    local kind = ({ weapon = "Weapon Skill", profession = "Profession", secondary = "Secondary Skill" })[d.cat] or "Skill"
    if d.id == DEFENSE_ID then kind = S("DEFENSE", "Defense") end
    if (d.cat == "profession" or d.cat == "secondary") and d.max and TIER[d.max] then
        kind = kind .. " · " .. TIER[d.max]
    end
    tt:AddLine(kind, GRAY())

    if info and type(info.desc) == "string" and info.desc ~= "" then
        Wrapped(tt, info.desc)
    end

    if d.id == DEFENSE_ID then
        AddDefense(tt, d, mod)
    elseif d.cat == "weapon" then
        AddWeapon(tt, d, mod)
    elseif capped then
        tt:AddLine(" ")
        local r, g, b = ORANGE()
        tt:AddLine("At the cap for this rank. Visit a trainer to keep leveling.", r, g, b, true)
    end

    local session = ns.SessionGain and ns.SessionGain(d.name) or 0
    if session > 0 then
        tt:AddLine(" ")
        tt:AddLine(("+%d this session"):format(session), GREEN())
    end
end

function Tip.Show(f)
    if not ns.db.tooltips or not f.d then return end
    local tt = GameTooltip
    local x = f:GetCenter()
    local left = x and (x * f:GetEffectiveScale() / UIParent:GetEffectiveScale()) > UIParent:GetWidth() / 2
    tt:SetOwner(f, left and "ANCHOR_LEFT" or "ANCHOR_RIGHT")
    Tip.Fill(tt, f.d)
    tt:Show()
end

function Tip.Hide(f)
    if GameTooltip:IsOwned(f) then GameTooltip:Hide() end
end

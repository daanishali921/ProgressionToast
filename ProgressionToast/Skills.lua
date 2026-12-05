-- Skill tracking: watches the skill list and fires ns:Fire("SKILL_UP", info).
local ADDON, ns = ...

---------------------------------------------------------------------------
-- Known skill lines (classic skill line IDs): category + icon
---------------------------------------------------------------------------
local I = "Interface\\Icons\\"
ns.SkillInfo = {
    -- weapons + Defense
    [43]  = { cat = "weapon", icon = I.."INV_Sword_04" },              -- Swords
    [44]  = { cat = "weapon", icon = I.."INV_Axe_01" },                -- Axes
    [45]  = { cat = "weapon", icon = I.."INV_Weapon_Bow_05" },         -- Bows
    [46]  = { cat = "weapon", icon = I.."INV_Weapon_Rifle_01" },       -- Guns
    [54]  = { cat = "weapon", icon = I.."INV_Mace_01" },               -- Maces
    [55]  = { cat = "weapon", icon = I.."INV_Sword_06" },              -- Two-Handed Swords
    [95]  = { cat = "weapon", icon = I.."INV_Shield_06" },             -- Defense
    [136] = { cat = "weapon", icon = I.."INV_Staff_08" },              -- Staves
    [160] = { cat = "weapon", icon = I.."INV_Hammer_09" },             -- Two-Handed Maces
    [162] = { cat = "weapon", icon = I.."INV_Gauntlets_04" },          -- Unarmed
    [172] = { cat = "weapon", icon = I.."INV_Axe_09" },                -- Two-Handed Axes
    [173] = { cat = "weapon", icon = I.."INV_Weapon_ShortBlade_01" },  -- Daggers
    [176] = { cat = "weapon", icon = I.."INV_ThrowingKnife_02" },      -- Thrown
    [226] = { cat = "weapon", icon = I.."INV_Weapon_Crossbow_01" },    -- Crossbows
    [228] = { cat = "weapon", icon = I.."INV_Wand_01" },               -- Wands
    [229] = { cat = "weapon", icon = I.."INV_Spear_06" },              -- Polearms
    [473] = { cat = "weapon", icon = I.."INV_Gauntlets_04" },          -- Fist Weapons
    -- primary professions
    [164] = { cat = "profession", icon = I.."Trade_BlackSmithing" },
    [165] = { cat = "profession", icon = I.."INV_Misc_ArmorKit_17" },  -- Leatherworking
    [171] = { cat = "profession", icon = I.."Trade_Alchemy" },
    [182] = { cat = "profession", icon = I.."Trade_Herbalism" },
    [186] = { cat = "profession", icon = I.."Trade_Mining" },
    [197] = { cat = "profession", icon = I.."Trade_Tailoring" },
    [202] = { cat = "profession", icon = I.."Trade_Engineering" },
    [333] = { cat = "profession", icon = I.."Trade_Engraving" },       -- Enchanting
    [393] = { cat = "profession", icon = I.."INV_Misc_Pelt_Wolf_01" }, -- Skinning
    -- secondary / utility
    [129] = { cat = "secondary", icon = I.."Spell_Holy_SealOfSacrifice" }, -- First Aid
    [185] = { cat = "secondary", icon = I.."INV_Misc_Food_15" },           -- Cooking
    [356] = { cat = "secondary", icon = I.."Trade_Fishing" },
    [633] = { cat = "secondary", icon = I.."Spell_Nature_MoonKey" },       -- Lockpicking
    [40]  = { cat = "secondary", icon = I.."Trade_BrewPoison" },           -- Poisons
}
local FALLBACK_ICON = I.."INV_Misc_QuestionMark"

function ns.Category(id)
    local s = id and ns.SkillInfo[id]
    return s and s.cat or "other"
end

function ns.IconFor(id)
    local s = id and ns.SkillInfo[id]
    if s then return s.icon end
    if id and C_TradeSkillUI and C_TradeSkillUI.GetTradeSkillTexture then
        local ok, tex = pcall(C_TradeSkillUI.GetTradeSkillTexture, id)
        if ok and tex then return tex end
    end
    return FALLBACK_ICON
end

---------------------------------------------------------------------------
-- Skill API (Forever's C_SkillInfo, legacy API as fallback)
---------------------------------------------------------------------------
local function NumLines()
    if C_SkillInfo and C_SkillInfo.GetNumSkillLines then return C_SkillInfo.GetNumSkillLines() end
    if GetNumSkillLines then return GetNumSkillLines() end
    return 0
end

-- returns name, isHeader, rank, maxRank, skillID, description, modifier
local function LineInfo(i)
    if C_SkillInfo and C_SkillInfo.GetSkillLineInfo then
        local t = C_SkillInfo.GetSkillLineInfo(i)
        if t then return t.name, t.isHeader, t.rank, t.maxRank, t.skillID, t.description, t.modifier end
        return
    end
    if GetSkillLineInfo then
        local name, header, _, rank, _, mod, maxRank, _, _, _, _, _, desc = GetSkillLineInfo(i)
        return name, header, rank, maxRank, nil, desc, mod
    end
end

---------------------------------------------------------------------------
-- Diffing
---------------------------------------------------------------------------
local known = {}      -- [name] = { rank, max, id, desc, mod }
local lastShown = {}  -- [name] = GetTime(), so scan + chat don't double up
local session = {}    -- [name] = points gained since login
local primed = false

-- Details for tooltips: { rank, max, id, desc, mod } or nil
function ns.SkillDetails(name) return known[name] end
function ns.SessionGain(name) return session[name] or 0 end

local function Announce(name, id, gain, rank, max)
    lastShown[name] = GetTime()
    session[name] = (session[name] or 0) + gain
    ns:Fire("SKILL_UP", { name = name, id = id, cat = ns.Category(id), gain = gain, rank = rank, max = max })
end

local function Scan()
    local n = NumLines()
    if not n or ns.IsSecret(n) then return end
    for i = 1, n do
        local name, isHeader, rank, max, id, desc, mod = LineInfo(i)
        if name and not isHeader and rank and max
            and not ns.IsSecret(name) and not ns.IsSecret(rank) and not ns.IsSecret(max)
            and max > 1 then -- max 1 = proficiencies (armor etc.)
            local old = known[name]
            if primed and old and rank > old.rank then
                -- rank and cap rising together to the cap = automatic level-up raise (class skill lines)
                local autoRaise = max > old.max and rank == max
                if not autoRaise then Announce(name, id, rank - old.rank, rank, max) end
            end
            if ns.IsSecret(desc) then desc = old and old.desc end
            if ns.IsSecret(mod) or type(mod) ~= "number" then mod = old and old.mod or 0 end
            known[name] = { rank = rank, max = max, id = id, desc = desc, mod = mod }
        end
    end
    primed = true
end
ns.ScanSkills = Scan

local scanQueued = false
local function QueueScan()
    if scanQueued then return end
    scanQueued = true
    C_Timer.After(0.1, function() scanQueued = false Scan() end)
end

-- Chat fallback for skills hidden under collapsed headers in the Skills tab.
local chatPattern
do
    local s = SKILL_RANK_UP or "Your skill in %s has increased to %d."
    s = s:gsub("%%%d?%$?s", "\1"):gsub("%%%d?%$?d", "\2")
    s = s:gsub("[%(%)%.%+%-%*%?%[%]%^%$%%]", "%%%0")
    chatPattern = "^" .. s:gsub("\1", "(.+)"):gsub("\2", "(%%d+)") .. "$"
end

local function OnChatSkill(msg)
    if not msg or ns.IsSecret(msg) then return end
    local name, rank = msg:match(chatPattern)
    rank = tonumber(rank)
    if not name or not rank then return end
    Scan()
    if lastShown[name] and GetTime() - lastShown[name] < 1 then return end
    local old = known[name]
    if old then
        if rank > old.rank then
            Announce(name, old.id, rank - old.rank, rank, old.max)
            old.rank = rank
        end
    else
        Announce(name, nil, 1, rank, nil)
        known[name] = { rank = rank, max = rank, id = nil }
    end
end

ns:On("INIT", function()
    local f = CreateFrame("Frame")
    f:RegisterEvent("PLAYER_ENTERING_WORLD")
    f:RegisterEvent("SKILL_LINES_CHANGED")
    f:RegisterEvent("PLAYER_REGEN_ENABLED") -- catch anything hidden during combat
    f:RegisterEvent("CHAT_MSG_SKILL")
    f:SetScript("OnEvent", function(_, event, arg1)
        if event == "PLAYER_ENTERING_WORLD" then
            Scan()
        elseif event == "CHAT_MSG_SKILL" then
            OnChatSkill(arg1)
        else
            QueueScan()
        end
    end)
end)

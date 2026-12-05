-- Reputation tracking: watches C_Reputation and fires ns:Fire("REP_CHANGE", info).
-- Mirrors how Forever's own Reputation window reads factions
-- (Blizzard_UIPanels_Game/Camelot/ReputationFrame.lua, forever branch).
local ADDON, ns = ...

local MAX_REACTION = 8 -- MAX_REPUTATION_REACTION (Exalted)
local STANDINGS = { "Hated", "Hostile", "Unfriendly", "Neutral", "Friendly", "Honored", "Revered", "Exalted" }

local known = {}     -- [factionID] = { standing, reaction, name, desc, atWar }
local byName = {}    -- [name] = factionID
local session = {}   -- [factionID] = net change since login
local lastShown = {} -- [name] = GetTime()
local primed = false

-- Standing name as the game shows it ("Friendly"), gendered where the language needs it.
function ns.RepStanding(reaction)
    if not reaction then return "" end
    if GetText then
        local gender = UnitSex and UnitSex("player") or nil
        local ok, s = pcall(GetText, "FACTION_STANDING_LABEL" .. reaction, gender)
        if ok and type(s) == "string" and s ~= "" then return s end
    end
    return _G["FACTION_STANDING_LABEL" .. reaction] or STANDINGS[reaction] or ""
end

function ns.RepDetails(name) local id = byName[name] return id and known[id] end
function ns.RepSessionGain(name) local id = byName[name] return id and session[id] or 0 end

-- Bar numbers the way the Reputation window normalises them.
local function BarValues(fd)
    if fd.reaction >= MAX_REACTION then return 1, 1, true end
    return fd.currentStanding - fd.currentReactionThreshold,
           fd.nextReactionThreshold - fd.currentReactionThreshold, false
end

local function Usable(fd)
    if type(fd) ~= "table" or not fd.factionID or fd.factionID == 0 then return false end
    if fd.isHeader and not fd.isHeaderWithRep then return false end
    for _, k in ipairs({ "factionID", "name", "reaction", "currentStanding", "currentReactionThreshold", "nextReactionThreshold" }) do
        if fd[k] == nil or ns.IsSecret(fd[k]) then return false end
    end
    return true
end

local function Announce(fd, delta, oldReaction)
    local id = fd.factionID
    session[id] = (session[id] or 0) + delta
    lastShown[fd.name] = GetTime()
    local rank, max = BarValues(fd)
    ns:Fire("REP_CHANGE", {
        kind = "rep", name = fd.name, id = id, cat = "reputation",
        gain = delta, rank = rank, max = max, reaction = fd.reaction,
        newStanding = (oldReaction and fd.reaction ~= oldReaction) and fd.reaction or nil,
    })
end

local function Consider(fd)
    if not Usable(fd) then return end
    local id, old = fd.factionID, known[fd.factionID]
    known[id] = { standing = fd.currentStanding, reaction = fd.reaction, name = fd.name,
                  desc = (not ns.IsSecret(fd.description)) and fd.description or (old and old.desc),
                  atWar = fd.atWarWith and true or false }
    byName[fd.name] = id
    if primed and old and fd.currentStanding ~= old.standing then
        Announce(fd, fd.currentStanding - old.standing, old.reaction)
    end
end

local function ByIndex(i)
    local ok, fd = pcall(C_Reputation.GetFactionDataByIndex, i)
    return ok and fd or nil
end
local function ByID(id)
    if not C_Reputation.GetFactionDataByID then return end
    local ok, fd = pcall(C_Reputation.GetFactionDataByID, id)
    return ok and fd or nil
end

local function Scan()
    if not (C_Reputation and C_Reputation.GetNumFactions) then return end
    local n = C_Reputation.GetNumFactions()
    if not n or ns.IsSecret(n) then return end
    local seen = {}
    for i = 1, n do
        local fd = ByIndex(i)
        if fd and fd.factionID then seen[fd.factionID] = true Consider(fd) end
    end
    -- factions hidden under collapsed headers: look them up directly
    for id in pairs(known) do
        if not seen[id] then Consider(ByID(id)) end
    end
    primed = true
end
ns.ScanReputation = Scan

local queued = false
local function QueueScan()
    if queued then return end
    queued = true
    C_Timer.After(0.1, function() queued = false Scan() end)
end

-- Chat line fallback ("Reputation with X increased by N."), for a faction we haven't seen yet.
local patterns
local function Pattern(fmt)
    if type(fmt) ~= "string" then return end
    local s = fmt:gsub("%%%d?%$?s", "\1"):gsub("%%%d?%$?d", "\2")
    s = s:gsub("[%(%)%.%+%-%*%?%[%]%^%$%%]", "%%%0")
    return "^" .. s:gsub("\1", "(.+)"):gsub("\2", "(%%d+)") .. "$"
end

local function OnChat(msg)
    if not msg or ns.IsSecret(msg) then return end
    if not patterns then
        patterns = {}
        for _, g in ipairs({ { "FACTION_STANDING_INCREASED", 1, "Reputation with %s increased by %d." },
                             { "FACTION_STANDING_DECREASED", -1, "Reputation with %s decreased by %d." } }) do
            local p = Pattern(_G[g[1]] or g[3])
            if p then table.insert(patterns, { p, g[2] }) end
        end
    end
    for _, p in ipairs(patterns) do
        local name, amount = msg:match(p[1])
        amount = tonumber(amount)
        if name and amount then
            Scan()
            if lastShown[name] and GetTime() - lastShown[name] < 1 then return end
            local id = byName[name]
            if id then
                Consider(ByID(id))
            else
                -- unknown faction (header collapsed before we ever saw it): show it without a bar
                lastShown[name] = GetTime()
                ns:Fire("REP_CHANGE", { kind = "rep", name = name, cat = "reputation", gain = amount * p[2], rank = 0 })
            end
            return
        end
    end
end

ns:On("INIT", function()
    local f = CreateFrame("Frame")
    f:RegisterEvent("PLAYER_ENTERING_WORLD")
    f:RegisterEvent("UPDATE_FACTION")
    f:RegisterEvent("PLAYER_REGEN_ENABLED")
    f:RegisterEvent("CHAT_MSG_COMBAT_FACTION_CHANGE")
    f:SetScript("OnEvent", function(_, event, arg1)
        if event == "PLAYER_ENTERING_WORLD" then Scan()
        elseif event == "CHAT_MSG_COMBAT_FACTION_CHANGE" then OnChat(arg1)
        else QueueScan() end
    end)
end)

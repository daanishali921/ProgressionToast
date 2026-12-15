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
local parentOf = {}  -- [factionID] = name of the header it sits under
local listPos = {}   -- [factionID] = its place under that header in the Reputation panel (remembered
                     -- from the last time the header was open, so collapsed headers keep their order)
local headers = {}   -- [name] = true for header rows ("Horde", "Steamwheedle Cartel", ...)
local sessionByName = {} -- net change for names we only know from chat (headers without a bar)
local pending = {}   -- changes waiting to be grouped
local fresh = {}     -- [factionID] = true when a faction showed up for the first time this session
local Scan, ByID     -- defined further down
local GROUP_WINDOW = 0.15 -- changes this close together count as one event (a quest turn-in)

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
function ns.RepSessionGain(name)
    local id = byName[name]
    if id then return session[id] or 0 end
    return sessionByName[name] or 0
end
function ns.RepIsHeader(name) return headers[name] or false end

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

-- Order factions the way the Reputation panel lists them; ones whose place we don't know yet
-- (only seen in chat) go last, in the order they arrived.
function ns.SortByPanel(list, get)
    get = get or function(x) return x end
    for i, x in ipairs(list) do get(x).seq = i end
    table.sort(list, function(a, b)
        a, b = get(a), get(b)
        local pa, pb = a.pos or math.huge, b.pos or math.huge
        if pa ~= pb then return pa < pb end
        return (a.seq or 0) < (b.seq or 0)
    end)
end

-- Changes that land together (a quest turn-in) and share a header become one nested popup:
-- the header on top (no bar unless the header has its own reputation), its factions underneath.
-- A faction known only from its chat line (a brand-new faction, often listed a moment after the
-- message): look it up again so it gets its full bar.
local function Resolve(info)
    if info.max or info.id then return end
    local id = byName[info.name]
    if not id then return end
    local fd = ByID(id)
    if not Usable(fd) then return end
    local rank, max = BarValues(fd)
    info.id, info.rank, info.max, info.reaction = id, rank, max, fd.reaction
    info.parent, info.pos = parentOf[id], listPos[id]
    if sessionByName[info.name] then
        session[id] = (session[id] or 0) + sessionByName[info.name]
        sessionByName[info.name] = nil
    end
end

local function Flush()
    pcall(Scan) -- the list has usually caught up with the chat lines by now
    local list = pending
    pending = {}
    for _, info in ipairs(list) do Resolve(info) end
    local groups, order, singles = {}, {}, {}
    for _, info in ipairs(list) do
        local key = headers[info.name] and info.name or info.parent
        if key then
            local g = groups[key]
            if not g then g = { members = {} } groups[key] = g table.insert(order, key) end
            if info.name == key then
                if g.head then g.head.gain = g.head.gain + info.gain else g.head = info end
            else
                table.insert(g.members, info)
            end
        else
            table.insert(singles, info)
        end
    end
    for _, key in ipairs(order) do
        local g = groups[key]
        ns.SortByPanel(g.members)
        if #g.members >= 2 or (g.head and #g.members >= 1) then
            local head = g.head or { kind = "rep", name = key, cat = "reputation", gain = 0, rank = 0 }
            ns:Fire("REP_GROUP", { kind = "repgroup", name = key, cat = "reputation", head = head, children = g.members })
        else
            if g.head then table.insert(singles, g.head) end
            for _, m in ipairs(g.members) do table.insert(singles, m) end
        end
    end
    for _, info in ipairs(singles) do ns:Fire("REP_CHANGE", info) end
end

function ns.QueueRep(info)
    if #pending == 0 then C_Timer.After(GROUP_WINDOW, Flush) end
    table.insert(pending, info)
end

local function Announce(fd, delta, oldReaction)
    local id = fd.factionID
    session[id] = (session[id] or 0) + delta
    lastShown[fd.name] = GetTime()
    local rank, max = BarValues(fd)
    ns.QueueRep({
        kind = "rep", name = fd.name, id = id, cat = "reputation",
        gain = delta, rank = rank, max = max, reaction = fd.reaction,
        newStanding = (oldReaction and fd.reaction ~= oldReaction) and fd.reaction or nil,
        parent = parentOf[id], pos = listPos[id],
    })
end

local function Consider(fd)
    if not Usable(fd) then return end
    local id, old = fd.factionID, known[fd.factionID]
    known[id] = { standing = fd.currentStanding, reaction = fd.reaction, name = fd.name,
                  desc = (not ns.IsSecret(fd.description)) and fd.description or (old and old.desc),
                  atWar = fd.atWarWith and true or false }
    byName[fd.name] = id
    if primed and not old then fresh[id] = true end
    if primed and old and fd.currentStanding ~= old.standing then
        Announce(fd, fd.currentStanding - old.standing, old.reaction)
    end
end

local function ByIndex(i)
    local ok, fd = pcall(C_Reputation.GetFactionDataByIndex, i)
    return ok and fd or nil
end
ByID = function(id)
    if not C_Reputation.GetFactionDataByID then return end
    local ok, fd = pcall(C_Reputation.GetFactionDataByID, id)
    return ok and fd or nil
end

Scan = function()
    if not (C_Reputation and C_Reputation.GetNumFactions) then return end
    local n = C_Reputation.GetNumFactions()
    if not n or ns.IsSecret(n) then return end
    local seen = {}
    local top, sub
    local count = {} -- factions placed under each header so far in this pass
    local function Place(id, parent)
        parentOf[id] = parent
        count[parent] = (count[parent] or 0) + 1
        listPos[id] = count[parent]
    end
    for i = 1, n do
        local fd = ByIndex(i)
        if fd and fd.factionID then
            seen[fd.factionID] = true
            local name = (not ns.IsSecret(fd.name)) and fd.name or nil
            if fd.isHeader and name then
                headers[name] = true
                if fd.isChild then
                    if top and top ~= name then Place(fd.factionID, top) end
                    sub = name
                else
                    top, sub = name, nil
                end
            elseif sub and fd.isChild then
                Place(fd.factionID, sub) -- under a sub-header
            elseif top then
                Place(fd.factionID, top)
            end
            Consider(fd)
        end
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
            if id and fresh[id] then
                -- first reputation with this faction: it only just appeared in the list, so there is
                -- no earlier standing to compare with; the chat line says how much it changed
                fresh[id] = nil
                local fd = ByID(id)
                if Usable(fd) then Announce(fd, amount * p[2], nil) end
            elseif id then
                Consider(ByID(id))
            else
                -- a header without its own bar ("Horde"), or a faction whose header was collapsed
                -- before we ever saw it: show it without a bar
                lastShown[name] = GetTime()
                sessionByName[name] = (sessionByName[name] or 0) + amount * p[2]
                ns.QueueRep({ kind = "rep", name = name, cat = "reputation", gain = amount * p[2], rank = 0 })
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

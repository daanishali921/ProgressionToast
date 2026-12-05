-- Options: a settings panel (Esc > Options > AddOns > ProgressionToast) and /progressiontoast commands.
local ADDON, ns = ...

local panel
local refresh = {}
local UI = ns.UI

local function Refresh() UI.Refresh(refresh) end

local function ResetPosition()
    local d = ns.DEFAULTS.point
    ns:SavePoint({ d[1], d[2], d[3], d[4] })
end

---------------------------------------------------------------------------
-- Panel
---------------------------------------------------------------------------
local function Build()
    panel = CreateFrame("Frame")
    panel.name = "ProgressionToast"

    local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText("ProgressionToast")
    UI.Note(panel, "Popups for skill-ups and reputation changes.  v" .. ns.version, 16, -40)

    -- Style: one per kind of popup
    UI.Header(panel, "Style", 16, -70)
    local y = UI.StyleRows(refresh, panel, 16, -92, 190, 240, function(group) ns.Toasts:TestGroup(group, true) end, false, 80)
    y = y - 4
    UI.Button(panel, "Use the weapon style for all", 16, y, 200, function()
        ns:SetStyle(nil, ns.db.styles.weapon) Refresh()
    end)

    -- Preview: show one moment at a time where the popups really appear (above this window)
    y = y - 34
    UI.Header(panel, "Preview", 16, y)
    UI.Note(panel, "Plays a sample at the popups' real spot and size, in your chosen styles.", 90, y - 2)
    for i, pv in ipairs(ns.Toasts.PREVIEWS) do
        UI.Button(panel, pv.label, 16 + (i - 1) * 96, y - 22, 92, function() ns.Toasts:Preview(pv.key, true) end)
    end
    y = y - 22

    -- Position & size
    y = y - 40
    UI.Header(panel, "Position and size", 16, y)
    UI.Note(panel, "Move and resize in Edit Mode (Esc > Edit Mode), or with Unlock below. Drag the box to move; drag its corner to resize.", 16, y - 18)
    local unlockBtn = UI.Button(panel, "Unlock", 16, y - 40, 100, function() ns.Mover:Toggle() Refresh() end)
    table.insert(refresh, function() unlockBtn:SetText(ns.Mover.active and "Lock" or "Unlock") end)
    UI.Button(panel, "Reset position", 120, y - 40, 120, ResetPosition)
    UI.Check(refresh, panel, "Show in Edit Mode", 16, y - 68,
        function() return ns.db.editMode end, function(v) ns:Set("editMode", v) end)
    UI.Check(refresh, panel, "Separate position for each Edit Mode layout", 16, y - 92,
        function() return ns.db.perLayout end, function(v) ns:Set("perLayout", v) ns.Toasts:ApplyPosition() end)
    UI.Check(refresh, panel, "Snap while moving (follows Edit Mode's Snap setting; hold Shift to place freely)", 16, y - 116,
        function() return ns.db.snap end, function(v) ns:Set("snap", v) end)
    UI.Slider(refresh, panel, "Size", 330, y - 40, 0.5, 2, 0.05, "%.2f",
        function() return ns.db.scale end, function(v) ns:Set("scale", v) end)

    -- Show for / sound
    y = y - 156
    UI.Header(panel, "Show popups for", 16, y)
    UI.Check(refresh, panel, "Weapon skills and Defense", 16, y - 20,
        function() return ns.db.show.weapon end, function(v) ns.db.show.weapon = v end)
    UI.Check(refresh, panel, "Professions", 16, y - 44,
        function() return ns.db.show.profession end, function(v) ns.db.show.profession = v end)
    UI.Check(refresh, panel, "Cooking, Fishing, First Aid, Lockpicking, Poisons", 16, y - 68,
        function() return ns.db.show.secondary end, function(v) ns.db.show.secondary = v end)
    UI.Check(refresh, panel, "Reputation gains", 16, y - 92,
        function() return ns.db.show.reputation end, function(v) ns.db.show.reputation = v end)
    UI.Check(refresh, panel, "Anything else", 16, y - 116,
        function() return ns.db.show.other end, function(v) ns.db.show.other = v end)
    UI.Check(refresh, panel, "Also show reputation losses", 16, y - 140,
        function() return ns.db.repLosses end, function(v) ns:Set("repLosses", v) end)
    UI.Check(refresh, panel, "Hover a popup for details (keeps it on screen)", 16, y - 164,
        function() return ns.db.tooltips end, function(v) ns:Set("tooltips", v) end)

    UI.Header(panel, "Sound", 330, y)
    UI.Check(refresh, panel, "On every skill-up", 330, y - 20,
        function() return ns.db.sound end, function(v) ns:Set("sound", v) end)
    UI.Check(refresh, panel, "When a skill reaches its cap", 330, y - 44,
        function() return ns.db.capSound end, function(v) ns:Set("capSound", v) end)

    -- Behaviour
    y = y - 200
    UI.Header(panel, "Behaviour", 16, y)
    UI.Slider(refresh, panel, "Time on screen", 16, y - 22, 1, 10, 0.5, "%.1fs",
        function() return ns.db.duration end, function(v) ns:Set("duration", v) end)
    UI.Slider(refresh, panel, "Most skill popups at once", 330, y - 22, 1, 6, 1, "%d",
        function() return ns.db.maxShown end, function(v) ns:Set("maxShown", v) end)
    local gl = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    gl:SetPoint("TOPLEFT", 16, y - 76)
    gl:SetText("New popups stack")
    UI.Choice(refresh, panel, 130, y - 72, 80, { { text = "Upward", value = "UP" }, { text = "Downward", value = "DOWN" } },
        function() return ns.db.growth end, function(v) ns:Set("growth", v) end)

    UI.Button(panel, "Reset all settings", 16, y - 110, 150, function() ns:ResetDB() Refresh() end)

    panel:SetScript("OnShow", Refresh)

    if Settings and Settings.RegisterCanvasLayoutCategory then
        local category = Settings.RegisterCanvasLayoutCategory(panel, "ProgressionToast")
        Settings.RegisterAddOnCategory(category)
        ns.settingsCategory = category
    elseif InterfaceOptions_AddCategory then
        InterfaceOptions_AddCategory(panel)
    end
end

function ns:OpenOptions()
    if ns.settingsCategory and Settings and Settings.OpenToCategory then
        Settings.OpenToCategory(ns.settingsCategory:GetID())
    elseif InterfaceOptionsFrame_OpenToCategory then
        InterfaceOptionsFrame_OpenToCategory(panel)
        InterfaceOptionsFrame_OpenToCategory(panel) -- first call sometimes only opens the frame
    end
end

ns:On("INIT", Build)
ns:On("SETTINGS_CHANGED", function() if panel and panel:IsShown() then Refresh() end end)

---------------------------------------------------------------------------
-- Slash commands
---------------------------------------------------------------------------
local function OnOff(v) return v and "|cff20ff20on|r" or "|cffff2020off|r" end

SLASH_PROGRESSIONTOAST1 = "/progressiontoast"
SLASH_PROGRESSIONTOAST2 = "/ptoast"
SlashCmdList.PROGRESSIONTOAST = function(input)
    local cmd, arg = (input or ""):lower():match("^%s*(%S*)%s*(.-)%s*$")
    if cmd == "" or cmd == "options" or cmd == "config" then
        ns:OpenOptions()
    elseif cmd == "test" then
        -- /progressiontoast test [weapon|profession|reputation|standing|turnin]
        local kinds = { weapon = "weapon", weapons = "weapon", profession = "profession", professions = "profession",
                        rep = "reputation", reputation = "reputation", standing = "standing", turnin = "turnin", quest = "turnin" }
        if kinds[arg] then ns.Toasts:Preview(kinds[arg]) else ns.Toasts:Test() end
    elseif cmd == "style" then
        -- "/progressiontoast style xpbar" sets all; "/progressiontoast style reputation xpbar" sets one
        local group, key = arg:match("^(%S+)%s+(%S+)$")
        local groups = { weapon = "weapon", weapons = "weapon", profession = "profession", professions = "profession",
                         rep = "reputation", reputation = "reputation" }
        if group and groups[group] and ns.styles[key] then
            ns:SetStyle(groups[group], key)
            ns:Print(("%s: %s"):format(groups[group], ns.styles[key].name))
            ns.Toasts:TestGroup(groups[group])
        elseif ns.styles[arg] then
            ns:SetStyle(nil, arg)
            ns:Print("Style (all): " .. ns.styles[arg].name)
            ns.Toasts:Test()
        else
            ns:Print("Styles: " .. table.concat(ns.styleOrder, ", "))
            ns:Print(("Current: weapon %s, profession %s, reputation %s"):format(
                ns.db.styles.weapon, ns.db.styles.profession, ns.db.styles.reputation))
            ns:Print("Use /progressiontoast style <name> for all, or style <weapon|profession|reputation> <name>")
        end
    elseif cmd == "unlock" or cmd == "move" then
        ns.Mover:Show("unlock")
        ns:Print("Drag the box to move, drag its corner to resize. /progressiontoast lock when done.")
    elseif cmd == "lock" then
        ns.Mover:Hide()
        ns:Print("Position saved.")
    elseif cmd == "size" or cmd == "scale" then
        local v = tonumber(arg)
        if v then
            ns:Set("scale", math.max(0.5, math.min(2, v)))
            ns:Print(("Size %.2f"):format(ns.db.scale))
        else
            ns:Print(("Size is %.2f (use /progressiontoast size 0.5-2)"):format(ns.db.scale))
        end
    elseif cmd == "resetpos" then
        ResetPosition()
        ns:Print("Position reset.")
    elseif cmd == "sound" then
        ns:Set("sound", not ns.db.sound)
        ns:Print("Sound on every skill-up " .. OnOff(ns.db.sound))
    elseif cmd == "reset" then
        ns:ResetDB()
        ns:Print("Settings reset.")
    else
        ns:Print("commands:")
        print("  /progressiontoast — open options")
        print("  /progressiontoast test — preview popups")
        print("  /progressiontoast test <weapon|profession|reputation|standing|turnin> — one kind")
        print("  /progressiontoast style <" .. table.concat(ns.styleOrder, "|") .. "> — all popups")
        print("  /progressiontoast style <weapon|profession|reputation> <name> — one kind")
        print("  /progressiontoast unlock | lock — move and resize (also in Edit Mode)")
        print("  /progressiontoast size <0.5-2> — set the size")
        print("  /progressiontoast resetpos — put them back at the default spot")
        print("  /progressiontoast sound — toggle sound on every skill-up")
        print("  /progressiontoast reset — restore defaults")
    end
end

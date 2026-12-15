-- Drives ProgressionToast through realistic situations against the mock API.
local ROOT = ...
local ns = {}
local files = {}
for line in io.lines(ROOT .. "/ProgressionToast.toc") do
    if not line:match("^#") and line:match("%.lua%s*$") then table.insert(files, (line:gsub("\\", "/"):gsub("%s+$", ""))) end
end
for _, f in ipairs(files) do
    local chunk = assert(loadfile(ROOT .. "/" .. f))
    chunk("ProgressionToast", ns)
end

local passed, failed = 0, 0
local function check(cond, msg)
    if cond then passed = passed + 1 else failed = failed + 1 MOCK.realprint("  FAIL: " .. msg) end
end
local function section(s) MOCK.realprint("== " .. s) end
local function names()
    local t = {}
    for _, f in ipairs(MOCK.frames) do end
    return t
end
local T = function() return ns.Toasts end
local function activeData()
    -- walk pools via a Show/Count round trip isn't exposed; inspect visible frames instead
    local out = {}
    for _, f in ipairs(MOCK.frames) do
        if f.d and f._shown and f._parent == ProgressionToastAnchor then table.insert(out, f.d) end
    end
    return out
end
local function find(name)
    for _, d in ipairs(activeData()) do if d.name == name then return d end end
end

section("load")
check(#ns.styleOrder == 11, "11 styles registered, got " .. #ns.styleOrder)
MOCK.fire("ADDON_LOADED", "ProgressionToast")
check(ns.db and ns.db.styles.weapon == "castbar" and ns.db.styles.profession == "castbar" and ns.db.styles.reputation == "repwindow", "defaults applied (reputation uses the Reputation window look)")
check(ProgressionToastAnchor ~= nil, "anchor created")
check(MOCK.panel ~= nil, "options panel registered")

section("skill list + priming")
MOCK.skills = {
    { name = "Class Skills", header = true },
    { name = "Combat", rank = 135, max = 135, id = 38 },
    { name = "Weapon Skills", header = true },
    { name = "Daggers", rank = 86, max = 135, id = 173 },
    { name = "Swords", rank = 40, max = 135, id = 43 },
    { name = "Defense", rank = 100, max = 135, id = 95 },
    { name = "Secondary Skills", header = true },
    { name = "Fishing", rank = 100, max = 150, id = 356 },
    { name = "Cooking", rank = 149, max = 150, id = 185 },
    { name = "Armor Proficiencies", header = true },
    { name = "Leather", rank = 1, max = 1, id = 414 },
}
local function skill(n) for _, s in ipairs(MOCK.skills) do if s.name == n then return s end end end
MOCK.fire("PLAYER_ENTERING_WORLD")
MOCK.advance(0.5)
check(T():Count() == 0, "no toasts on login")

section("single skill-up")
skill("Daggers").rank = 87
MOCK.fire("SKILL_LINES_CHANGED")
MOCK.advance(0.3)
check(T():Count() == 1, "one toast after Daggers +1")
local d = find("Daggers")
check(d and d.gain == 1 and d.rank == 87 and d.max == 135 and d.cat == "weapon", "Daggers data correct")

section("merge")
skill("Daggers").rank = 88
MOCK.fire("SKILL_LINES_CHANGED")
MOCK.advance(0.3)
d = find("Daggers")
check(T():Count() == 1 and d and d.gain == 2 and d.rank == 88, "Daggers merged to +2 / 88")

section("chat line arriving after the scan doesn't double up")
MOCK.fire("CHAT_MSG_SKILL", "Your skill in Daggers has increased to 88.")
check(T():Count() == 1 and find("Daggers").gain == 2, "no duplicate from chat")

section("level-up raises class skill and weapon caps: no toasts")
skill("Combat").rank, skill("Combat").max = 140, 140
skill("Daggers").max = 140
skill("Swords").max = 140
MOCK.fire("SKILL_LINES_CHANGED")
MOCK.advance(0.3)
check(find("Combat") == nil, "Combat auto-raise ignored")
check(T():Count() == 1, "still one toast")

section("bar eases toward the new rank")
check(d.disp > 86 and d.disp <= 88, "disp eased: " .. tostring(d.disp))

section("cap + sound")
local soundsBefore = #MOCK.sounds
skill("Cooking").rank = 150
MOCK.fire("SKILL_LINES_CHANGED")
MOCK.advance(0.3)
local c = find("Cooking")
check(c and ns.IsCapped(c), "Cooking capped")
check(#MOCK.sounds == soundsBefore + 1 and MOCK.sounds[#MOCK.sounds] == 878, "cap sound played")

section("max on screen + eviction keeps the freshest")
skill("Fishing").rank = 101 MOCK.fire("SKILL_LINES_CHANGED") MOCK.advance(0.3)
check(T():Count() == 3, "three toasts")
skill("Daggers").rank = 89 MOCK.fire("SKILL_LINES_CHANGED") MOCK.advance(0.3) -- refresh Daggers
skill("Defense").rank = 101 MOCK.fire("SKILL_LINES_CHANGED") MOCK.advance(0.3)
check(T():Count() == 3, "still capped at 3")
check(find("Daggers") ~= nil, "refreshed Daggers survived eviction")
check(find("Defense") ~= nil, "new Defense shown")

section("layout: newest at anchor, others stacked away")
local ds = activeData()
local def = find("Defense")
check(def.ty == 0, "newest at slot 0")
for _, x in ipairs(ds) do check(x.ty >= 0, "slot offsets non-negative") end

section("everything expires")
MOCK.advance(6)
check(T():Count() == 0, "all gone after duration")
check(not ns.Mover.active, "still locked")

section("chat fallback for hidden skills")
MOCK.fire("CHAT_MSG_SKILL", "Your skill in Lockpicking has increased to 5.")
check(find("Lockpicking") ~= nil, "Lockpicking toast via chat")
MOCK.fire("CHAT_MSG_SKILL", "You have learned a new spell.")
MOCK.advance(5)

section("category filter")
ns.db.show.weapon = false
skill("Swords").rank = 41 MOCK.fire("SKILL_LINES_CHANGED") MOCK.advance(0.3)
check(T():Count() == 0, "weapon toast suppressed")
ns.db.show.weapon = true
skill("Swords").rank = 42 MOCK.fire("SKILL_LINES_CHANGED") MOCK.advance(0.3)
check(find("Swords") and find("Swords").gain == 1, "weapon toast back, gain counts only the new point")
MOCK.advance(5)

section("every style: test, merge, cap, animate, expire")
for _, key in ipairs(ns.styleOrder) do
    ns:Set("style", key)
    ns.Toasts:Test()
    MOCK.advance(1.5)
    check(T():Count() == 3, key .. ": 3 test toasts")
    skill("Fishing").rank = skill("Fishing").rank + 1
    MOCK.fire("SKILL_LINES_CHANGED")
    MOCK.advance(0.5)
    check(find("Fishing") and find("Fishing").gain == 2, key .. ": merge into test Fishing toast")
    for _, x in ipairs(activeData()) do
        check(x.disp ~= nil, key .. ": disp set")
    end
    MOCK.advance(8)
    check(T():Count() == 0, key .. ": expired")
end

section("growth down + scale + duration")
ns:Set("growth", "DOWN") ns:Set("scale", 1.3) ns:Set("duration", 1)
ns.Toasts:Test() MOCK.advance(1.3)
local anyTop = false
for _, f in ipairs(MOCK.frames) do
    if f.d and f._shown and f._parent == ProgressionToastAnchor and f._points[1] and f._points[1][1] == "TOP" then anyTop = true end
end
check(anyTop, "toasts anchored TOP when growing down")
check(ProgressionToastAnchor._scale == 1.3, "anchor scaled")
MOCK.advance(4)
check(T():Count() == 0, "short duration respected")

section("options panel + slash")
SlashCmdList.PROGRESSIONTOAST("")
check(MOCK.openedCategory == 42 and MOCK.panel:IsShown(), "slash opens settings")
SlashCmdList.PROGRESSIONTOAST("style line")
check(ns.db.styles.weapon == "line" and ns.db.styles.reputation == "line", "slash style switch sets all")
SlashCmdList.PROGRESSIONTOAST("style nope")
SlashCmdList.PROGRESSIONTOAST("unlock")
check(ns.Mover.active, "unlocked")
SlashCmdList.PROGRESSIONTOAST("lock")
check(not ns.Mover.active, "locked")
SlashCmdList.PROGRESSIONTOAST("sound")
check(ns.db.sound == true, "sound toggled on")
SlashCmdList.PROGRESSIONTOAST("help")
-- drive panel widgets
local sliders, checks, buttons = {}, {}, {}
for _, f in ipairs(MOCK.frames) do
    if f._kind == "Slider" then table.insert(sliders, f) end
    if f._kind == "CheckButton" then table.insert(checks, f) end
    if f._kind == "Button" then table.insert(buttons, f) end
end
check(#sliders >= 3, "panel sliders, got " .. #sliders)
check(#checks == 13, "12 panel + 1 dialog checkboxes, got " .. #checks)
sliders[2]:SetValue(5)
check(ns.db.duration == 5, "duration slider sets value")
sliders[1]:SetValue(1.25)
check(math.abs(ns.db.scale - 1.25) < 1e-9, "size slider sets value")
checks[4]:SetChecked(false) checks[4]:Click()
check(ns.db.show.weapon == false, "weapon checkbox")
-- one "< style >" row per kind of popup
ns:SetStyle(nil, "castbar")
local nexts = {}
for _, b in ipairs(buttons) do if b._text == ">" and b._parent == MOCK.panel then table.insert(nexts, b) end end
check(#nexts == 3, "three style rows in the panel, got " .. #nexts)
local function after(key) for i, k in ipairs(ns.styleOrder) do if k == key then return ns.styleOrder[i % #ns.styleOrder + 1] end end end
if nexts[2] then nexts[2]:Click() end
check(ns.db.styles.profession == after("castbar") and ns.db.styles.weapon == "castbar" and ns.db.styles.reputation == "castbar",
      "profession row changes only professions")
if nexts[3] then nexts[3]:Click() nexts[3]:Click() end
check(ns.db.styles.reputation == after(after("castbar")), "reputation row changes only reputation")
for _, b in ipairs(buttons) do if b._text == "Use the weapon style for all" then b:Click() end end
check(ns.db.styles.profession == "castbar" and ns.db.styles.reputation == "castbar", "use weapon style for all")
MOCK.advance(2)
for _, b in ipairs(buttons) do if b._text == "Reset all settings" then b:Click() end end
check(ns.db.styles.weapon == "castbar" and ns.db.duration == 3 and ns.db.show.weapon == true, "reset restores defaults")
MOCK.panel:Hide()

section("secret values are skipped safely")
issecretvalue = function(v) return v == 999 end
skill("Daggers").rank = 999
MOCK.fire("SKILL_LINES_CHANGED") MOCK.advance(0.3)
check(find("Daggers") == nil, "secret rank ignored")
issecretvalue = nil
skill("Daggers").rank = 90
MOCK.fire("PLAYER_REGEN_ENABLED") MOCK.advance(0.3)
check(find("Daggers") and find("Daggers").rank == 90, "picked up after combat")

section("Forever-art widgets")
do
    local holder = CreateFrame("Frame", nil, UIParent)
    local b = ns.MakeProfBar(holder, 260, 20)
    check(b.bg._atlas == "Professions-skillbar-bg" and b.border._atlas == "Professions-skillbar-frame", "bar uses the window's atlases")
    ns.ProfBarSetKit(b, "Mining")
    check(b.rows == 30 and b.cols == 2, "Mining flipbook is 2x30, got " .. b.cols .. "x" .. b.rows)
    check(b.hasFlare and b.flare._atlas == "Skillbar_Flare_Mining", "Mining flare")
    local info = MOCK.atlases["Skillbar_Fill_Flipbook_Mining"]
    for i = 0, 59 do
        MOCK.now = i * (2 / 60) + 0.001
        ns.ProfBarUpdate(b, 0.5, 0, false)
        local tc = b.fill._tc
        check(tc[1] >= info.leftTexCoord - 1e-9 and tc[2] <= info.rightTexCoord + 1e-9
          and tc[3] >= info.topTexCoord - 1e-9 and tc[4] <= info.bottomTexCoord + 1e-9, "frame " .. i .. " inside atlas")
    end
    check(math.abs(b.fill._w - b.fw * 0.5) < 1e-6, "fill revealed to 50%")
    ns.ProfBarUpdate(b, 1, 0, true)
    check(b.flare._alpha == 0, "flare hidden when capped and not glowing")
    ns.ProfBarSetKit(b, "Alchemy") -- not in this mock: falls back to default blue
    check(b.fillInfo == MOCK.atlases["Skillbar_Fill_Flipbook_DefaultBlue"] and b.rows == 1 and not b.hasFlare, "unknown kit -> default blue, no flare")
    ns.ProfBarUpdate(b, 0, 0, false)
    check(not b.fill._shown, "empty bar hides fill")
    local saved = C_Texture
    C_Texture = nil
    local b2 = ns.MakeProfBar(holder, 100, 10)
    check(rawget(b2.bg, "_atlas") == nil and b2.bg._tex == "Interface\\Professions\\Professions", "no atlas API -> file + texcoords")
    ns.ProfBarUpdate(b2, 0.3, 0, false)
    C_Texture = saved
    check(ns.KitFor(186) == "Mining" and ns.KitFor(173) == nil, "kit lookup")
end

section("Edit Mode")
do
    ns:ResetDB()
    MOCK.advance(6)
    local A = ProgressionToastAnchor
    check(T():Count() == 0, "idle before Edit Mode")
    MOCK.trigger("EditMode.Enter")
    local box = ProgressionToastMover
    check(ns.Mover.active and ns.Mover.source == "editmode", "Edit Mode shows the mover")
    check(box and box._shown and box._nineKit == "editmode-actionbar-highlight", "box uses Edit Mode highlight art")
    MOCK.advance(10)
    check(T():Count() == ns.db.maxShown, "pinned previews stay during Edit Mode (" .. T():Count() .. ")")
    local fw, fh = ns.Toasts:Footprint()
    check(box._w == fw + 8 and box._h == fh + 8, "box covers the stack")
    -- select -> selected art + dialog
    box._scripts.OnMouseDown(box)
    check(box._nineKit == "editmode-actionbar-selected" and ProgressionToastEditDialog._shown, "click selects and opens dialog")
    -- Blizzard selecting another system deselects ours
    EditModeManagerFrame:SelectSystem({})
    check(not ns.Mover.selected and not ProgressionToastEditDialog._shown and box._nineKit == "editmode-actionbar-highlight", "Blizzard selection deselects ours")
    -- drag: simulate the anchor ending up somewhere else
    box._scripts.OnDragStart(box)
    A._points[1] = { "CENTER", UIParent, "BOTTOMLEFT", 400, 500 }
    box._scripts.OnDragStop(box)
    local p = ns.db.layoutPoints["Modern"]
    check(p and p[1] == "CENTER" and p[3] == 400 and p[4] == 500, "drag saved for the active layout")
    -- resize with the grip keeps the screen position
    box._scripts.OnMouseDown(box)
    local grip
    for _, f in ipairs(MOCK.frames) do if f._parent == box and f._kind == "Button" then grip = f end end
    box._cx = 683
    MOCK.cursor = { 683 + 100, 300 }
    grip._scripts.OnMouseDown(grip)
    MOCK.cursor = { 683 + 150, 300 }
    grip._scripts.OnUpdate(grip, 0.016)
    check(math.abs(ns.db.scale - 1.5) < 1e-9, "dragging the grip outward scales up: " .. ns.db.scale)
    local ap = A._points[1]
    check(math.abs(ap[4] * A._scale - 400) < 1e-6 and math.abs(ap[5] * A._scale - 500) < 1e-6, "screen position unchanged after resize")
    MOCK.cursor = { 683 + 10, 300 }
    grip._scripts.OnUpdate(grip, 0.016)
    check(ns.db.scale == 0.5, "scale clamps at 0.5")
    grip._scripts.OnMouseUp(grip)
    ns:Set("scale", 1)
    -- dialog settings change previews live
    ns:Set("maxShown", 2)
    check(T():Count() == 2, "preview follows max-on-screen")
    ns:Set("style", "profbar")
    check(T():Count() == 2, "preview follows style")
    -- per-layout positions
    MOCK.layout = "Raid"
    MOCK.fire("EDIT_MODE_LAYOUTS_UPDATED")
    check(A._points[1][1] == "BOTTOM" and A._points[1][5] == 150, "new layout uses default spot")
    MOCK.layout = "Modern"
    MOCK.fire("EDIT_MODE_LAYOUTS_UPDATED")
    check(A._points[1][1] == "CENTER" and A._points[1][4] == 400, "switching back restores that layout's spot")
    ns.db.perLayout = false
    ns.Toasts:ApplyPosition()
    check(A._points[1][1] == "BOTTOM", "per-layout off uses the global spot")
    ns.db.perLayout = true
    -- exit
    MOCK.trigger("EditMode.Exit")
    check(not ns.Mover.active and not box._shown and T():Count() == 0, "exit hides mover and previews")
    -- editMode option off
    ns:Set("editMode", false)
    MOCK.trigger("EditMode.Enter")
    check(not ns.Mover.active, "Edit Mode ignored when option is off")
    MOCK.trigger("EditMode.Exit")
    ns:Set("editMode", true)
    -- unlock mode, then combat closes it; Edit Mode exit doesn't close unlock mode
    SlashCmdList.PROGRESSIONTOAST("unlock")
    check(ns.Mover.active and ns.Mover.source == "unlock", "unlock shows mover")
    MOCK.trigger("EditMode.Exit")
    check(ns.Mover.active, "Edit Mode exit leaves unlock alone")
    MOCK.fire("PLAYER_REGEN_DISABLED")
    check(not ns.Mover.active, "combat closes the unlock mover")
    -- size command + reset position
    SlashCmdList.PROGRESSIONTOAST("size 1.4")
    check(math.abs(ns.db.scale - 1.4) < 1e-9, "size command")
    SlashCmdList.PROGRESSIONTOAST("resetpos")
    check(ns:GetPoint()[1] == "BOTTOM" and ns:GetPoint()[4] == 150, "resetpos")
    -- real skill-ups still work after all that
    ns:Set("scale", 1)
    skill("Swords").rank = skill("Swords").rank + 1
    MOCK.fire("SKILL_LINES_CHANGED") MOCK.advance(0.3)
    check(find("Swords") ~= nil, "skill-ups still toast after editing")
    -- no Edit Mode art available -> fallback look
    MOCK.atlases["editmode-actionbar-highlight-NineSlice-Corner"] = nil
    MOCK.trigger("EditMode.Enter")
    check(box.fallback._shown, "fallback look without Edit Mode art")
    MOCK.trigger("EditMode.Exit")
end

section("Snap math (Blizzard's rules)")
do
    local C, W, H, R = ns.Snap.Compute, 1365, 768, 8
    local function rect(l, b, w, h) return { l = l, r = l + w, b = b, t = b + h } end
    local dx, dy, g = C(rect(100, 300, 200, 60), {}, W, H, nil, R)
    check(dx == 0 and dy == 0 and #g == 0, "nothing in range: no snap")
    dx, dy, g = C(rect(5, 300, 200, 60), {}, W, H, nil, R)
    check(dx == -5 and dy == 0 and g[1].x == 0, "left screen edge")
    dx, dy, g = C(rect(1365 - 200 - 3, 300, 200, 60), {}, W, H, nil, R)
    check(dx == 3 and g[1].x == 1365, "right screen edge")
    dx, dy, g = C(rect(682.5 - 100 + 4, 300, 200, 60), {}, W, H, nil, R)
    check(math.abs(dx + 4) < 1e-9 and math.abs(g[1].x - 682.5) < 1e-9, "horizontal centre")
    dx, dy, g = C(rect(3, 2, 200, 60), {}, W, H, nil, R)
    check(dx == -3 and dy == -2 and #g == 2, "bottom-left corner of screen: double snap")
    -- grid (spacing 40 around the centre)
    dx, dy, g = C(rect(682.5 + 40 * 3 + 5, 300, 100, 30), {}, W, H, 40, R)
    check(math.abs(dx + 5) < 1e-9, "left edge onto a grid line: " .. dx)
    dx, dy = C(rect(682.5 + 40 * 3 + 5, 300, 100, 30), {}, W, H, nil, R)
    check(dx == 0, "no grid snap when grid hidden")
    -- other elements
    local bar = rect(450, 8, 465, 36)
    dx, dy, g = C(rect(560, 50, 260, 70), { bar }, W, H, nil, R)
    check(dx == 0 and dy == -6 and g[1].y == 44, "sits right on top of the action bar")
    dx, dy = C(rect(560, 60, 260, 70), { bar }, W, H, nil, R)
    check(dy == 0, "too far from the action bar: no snap")
    local mm = rect(1207, 614, 140, 140)
    dx, dy, g = C(rect(1207 - 260 - 5, 650, 260, 60), { mm }, W, H, nil, R)
    check(dx == 5 and dy == 0, "butts against the minimap's left side")
    dx, dy = C(rect(1207 - 260 - 5, 690, 260, 60), { mm }, W, H, nil, R)
    check(dx == 5 and dy == 4, "near the minimap's corner: corner snap wins")
    -- corner beats edge: our bottom-left near the bar's top-left
    dx, dy, g = C(rect(453, 47, 200, 60), { bar }, W, H, nil, R)
    check(dx == -3 and dy == -3 and #g == 2 and g[1].x == 450 and g[2].y == 44, "corner to corner")
    -- no corner across a diagonal (our top-right to their bottom-left)
    local box2 = rect(100, 500, 100, 40)
    dx, dy = C(rect(100 - 100 - 3, 500 - 40 - 3, 100, 40), { box2 }, W, H, nil, R)
    check(not (dx == 3 and dy == 3), "no diagonal corner snap")
end

section("Snapping while dragging")
do
    ns:ResetDB()
    MOCK.trigger("EditMode.Enter")
    local box, A = ProgressionToastMover, ProgressionToastAnchor
    local fw, fh = ns.Toasts:Footprint()
    -- drop it 5 units right of the left screen edge (box rect includes 4 padding)
    local function dropAt(l, b)
        box._scripts.OnDragStart(box)
        A._points[1] = { "BOTTOMLEFT", UIParent, "BOTTOMLEFT", l, b }
        box._rect = { l - 4, b - 4, fw + 8, fh + 8 }
        box._scripts.OnUpdate(box, 0.016)
        box._scripts.OnDragStop(box)
        return ns.db.layoutPoints["Modern"]
    end
    local guides = 0
    local p = dropAt(5, 300)
    check(p[3] == 0 and p[4] == 300, "snapped to the left edge on release")
    MOCK.snapEnabled = false
    p = dropAt(5, 300)
    check(p[3] == 5, "Edit Mode Snap off: no snapping")
    MOCK.snapEnabled = true
    MOCK.shift = true
    p = dropAt(5, 300)
    check(p[3] == 5, "Shift held: no snapping")
    MOCK.shift = false
    ns:Set("snap", false)
    p = dropAt(5, 300)
    check(p[3] == 5, "addon snap option off: no snapping")
    ns:Set("snap", true)
    -- snap to a Blizzard element (read-only)
    local bar = CreateFrame("Frame", nil, UIParent)
    bar.Selection = CreateFrame("Frame", nil, bar)
    bar.Selection._rect = { 450, 8, 465, 36 }
    EditModeMagnetismManager.magneticFrames[bar] = true
    p = dropAt(560, 50)
    check(p[4] == 44, "snapped onto the Edit Mode action bar: " .. p[4])
    check(rawget(bar, "_points") and #bar._points == 0 and #bar.Selection._points == 0, "Blizzard frame untouched")
    EditModeMagnetismManager.magneticFrames[bar] = nil
    -- grid when Edit Mode shows it
    EditModeManagerFrame.Grid._gridShown = true
    p = dropAt(682.5 + 120 - 3, 300)
    check(math.abs(p[3] - (682.5 + 120)) < 1e-9, "grid snap when Edit Mode grid is on")
    EditModeManagerFrame.Grid._gridShown = false
    -- unlock mode snaps to the screen but ignores Edit Mode's grid/elements
    MOCK.trigger("EditMode.Exit")
    SlashCmdList.PROGRESSIONTOAST("unlock")
    MOCK.snapEnabled = false
    p = (function()
        box._scripts.OnDragStart(box)
        A._points[1] = { "BOTTOMLEFT", UIParent, "BOTTOMLEFT", 5, 300 }
        box._rect = { 1, 296, fw + 8, fh + 8 }
        box._scripts.OnDragStop(box)
        return ns.db.layoutPoints["Modern"]
    end)()
    check(p[3] == 0, "unlock mode uses the addon's own snap setting")
    MOCK.snapEnabled = true
    SlashCmdList.PROGRESSIONTOAST("lock")
end

section("Hover tooltips")
do
    ns:ResetDB()
    MOCK.advance(8)
    local function frameFor(name)
        for _, f in ipairs(MOCK.frames) do
            if f.d and f._shown and f._parent == ProgressionToastAnchor and f.d.name == name then return f end
        end
    end
    -- descriptions come from the game's skill info
    skill("Daggers").desc = "Allows for the use of daggers."
    skill("Defense").desc = "Increases your chance to avoid attacks."
    skill("Cooking").desc = "Cook food."
    MOCK.fire("SKILL_LINES_CHANGED") MOCK.advance(0.3)
    check(ns.SkillDetails("Daggers").desc == "Allows for the use of daggers.", "description stored from C_SkillInfo")

    skill("Daggers").rank, skill("Daggers").max = 120, 140
    MOCK.fire("SKILL_LINES_CHANGED") MOCK.advance(0.3)
    local f = frameFor("Daggers")
    check(f and f._motion == true and f._click == false, "popup takes hover but lets clicks through")
    f._scripts.OnEnter(f)
    check(GameTooltip.shown and GameTooltip.owner == f, "tooltip shows on hover")
    check(MOCK.tipHas("Daggers | 120/140") and MOCK.tipHas("Weapon Skill") and MOCK.tipHas("Allows for the use of daggers."), "name, rank, kind, description")
    check(MOCK.tipHas("-0.60%"), "same-level numbers use Blizzard's formula ((135-120) x -0.04)")
    check(MOCK.tipHas("-7.80%"), "raid boss numbers ((315-120) x -0.04)")
    -- weapon skill bonus counts, like Blizzard's (rank + modifier)
    skill("Daggers").mod = 5
    MOCK.fire("SKILL_LINES_CHANGED") MOCK.advance(0.3)
    f._scripts.OnEnter(f)
    check(MOCK.tipHas("-0.40%"), "bonus skill counted: (135-125) x -0.04")
    check(MOCK.tipHas("Daggers | 120 (+5)/140"), "header shows the bonus like the character sheet")
    skill("Daggers").mod = 0
    MOCK.fire("SKILL_LINES_CHANGED") MOCK.advance(0.3)
    -- hovering keeps it on screen
    MOCK.advance(15)
    check(frameFor("Daggers") ~= nil, "stays while hovered")
    f._scripts.OnLeave(f)
    check(not GameTooltip.shown, "tooltip hides on leave")
    MOCK.advance(6)
    check(frameFor("Daggers") == nil, "fades normally after leaving")
    -- session gains
    skill("Daggers").rank = 121
    MOCK.fire("SKILL_LINES_CHANGED") MOCK.advance(0.3)
    f = frameFor("Daggers")
    f._scripts.OnEnter(f)
    check(MOCK.tipHas("this session") and ns.SessionGain("Daggers") >= 3, "session gains shown: " .. ns.SessionGain("Daggers"))
    f._scripts.OnLeave(f)
    -- Defense: live avoidance from the game, no invented per-point numbers
    skill("Defense").rank = skill("Defense").rank + 1
    MOCK.fire("SKILL_LINES_CHANGED") MOCK.advance(0.3)
    f = frameFor("Defense")
    f._scripts.OnEnter(f)
    check(MOCK.tipHas("Increases your chance to avoid attacks.") and MOCK.tipHas("Dodge Chance | 5.2%") and MOCK.tipHas("Parry Chance | 5.0%"), "Defense shows the game's description and live avoidance")
    check(not MOCK.tipHas("Block Chance"), "missing stats are left out")
    check(MOCK.tipHas("by 0.40%"), "Defense line: (145-135) x 0.04 like the character sheet")
    check(MOCK.tipHas("Armor 1500") and MOCK.tipHas("23.45%"), "armor damage reduction from C_PaperDollInfo")
    check(MOCK.armorCall and MOCK.armorCall[1] == 1500 and MOCK.armorCall[2] == 27, "armor effectiveness asked with effective armor and level")
    f._scripts.OnLeave(f)
    MOCK.defense = { 120, 0 }
    f._scripts.OnEnter(f)
    check(MOCK.tipHas("by 0.00%") and MOCK.tipHas("Counts from Defense above 135"), "below the cap: 0% and a hint")
    MOCK.defense = { 135, 10 }
    check(not MOCK.tipHas("chance to crit"), "no weapon rows on Defense")
    f._scripts.OnLeave(f)
    -- secret values in combat are skipped
    issecretvalue = function(v) return v == 5.21 end
    f._scripts.OnEnter(f)
    check(not MOCK.tipHas("Dodge Chance"), "secret stats skipped")
    issecretvalue = nil
    f._scripts.OnLeave(f)
    -- professions: tier + capped hint
    MOCK.advance(8)
    skill("Cooking").rank, skill("Cooking").max = 150, 150
    for _, sk in ipairs(MOCK.skills) do if sk.name == "Cooking" then sk.rank = 149 end end
    MOCK.fire("SKILL_LINES_CHANGED") MOCK.advance(0.3)
    skill("Cooking").rank = 150
    MOCK.fire("SKILL_LINES_CHANGED") MOCK.advance(0.3)
    f = frameFor("Cooking")
    f._scripts.OnEnter(f)
    check(MOCK.tipHas("Secondary Skill · Journeyman") and MOCK.tipHas("Visit a trainer"), "profession tier and cap hint")
    check(MOCK.tipHas("Cook food."), "profession description")
    f._scripts.OnLeave(f)
    -- tooltips can be turned off
    ns:Set("tooltips", false)
    f._scripts.OnEnter(f)
    check(not GameTooltip.shown, "no tooltip when turned off")
    f._scripts.OnLeave(f)
    ns:Set("tooltips", true)
    -- works for every style
    MOCK.advance(8)
    for _, key in ipairs(ns.styleOrder) do
        ns:Set("style", key)
        ns.Toasts:Test()
        MOCK.advance(1.5)
        local tf = frameFor("Fishing")
        tf._scripts.OnEnter(tf)
        check(GameTooltip.shown and MOCK.tipHas("Fishing"), key .. ": tooltip on hover")
        tf._scripts.OnLeave(tf)
        MOCK.advance(6)
    end
end

section("Reputation")
do
    ns:ResetDB()
    MOCK.advance(8)
    local TH = { [2] = { -6000, -3000 }, [4] = { 0, 3000 }, [5] = { 3000, 9000 }, [6] = { 9000, 21000 }, [8] = { 42000, 42999 } }
    local function fac(id, name, reaction, standing, desc)
        return { factionID = id, name = name, description = desc or "", reaction = reaction, currentStanding = standing,
                 currentReactionThreshold = TH[reaction][1], nextReactionThreshold = TH[reaction][2],
                 atWarWith = false, isHeader = false, isHeaderWithRep = false, isChild = true }
    end
    MOCK.factions = {
        { factionID = 1118, name = "Classic", isHeader = true, isHeaderWithRep = false, reaction = 0, currentStanding = 0, currentReactionThreshold = 0, nextReactionThreshold = 0 },
        fac(21, "Booty Bay", 5, 4250, "The goblins of Booty Bay."),
        fac(54, "Gnomeregan", 4, 2990),
        fac(87, "Bloodsail Buccaneers", 2, -5000),
    }
    MOCK.fire("UPDATE_FACTION") MOCK.advance(0.3)
    check(T():Count() == 0, "priming reputation shows nothing")
    local function rep(name)
        for _, f in ipairs(MOCK.frames) do
            if f.d and f._shown and f._parent == ProgressionToastAnchor and f.d.name == name and f.d.kind == "rep" then return f end
        end
    end
    -- gain
    MOCK.faction(21).currentStanding = 4275
    MOCK.fire("UPDATE_FACTION") MOCK.advance(0.3)
    local f = rep("Booty Bay")
    check(f and f.d.gain == 25 and f.d.rank == 1275 and f.d.max == 6000 and f.d.reaction == 5 and f.d.cat == "reputation", "reputation gain toast")
    check(f.d.icon:find("Achievement_Reputation") ~= nil, "reputation icon")
    check(ns.ValueText(f.d) == "1275/6000", "value text " .. ns.ValueText(f.d))
    -- merge
    MOCK.faction(21).currentStanding = 4300
    MOCK.fire("UPDATE_FACTION") MOCK.advance(0.3)
    check(rep("Booty Bay").d.gain == 50 and T():Count() == 1, "merges into +50")
    -- chat line right after doesn't double up
    MOCK.fire("CHAT_MSG_COMBAT_FACTION_CHANGE", "Reputation with Booty Bay increased by 25.")
    check(rep("Booty Bay").d.gain == 50 and T():Count() == 1, "chat line doesn't double count")
    -- standing up, and the faction ID that matches a weapon skill ID (54 = Maces)
    local g = MOCK.faction(54)
    g.currentStanding, g.reaction, g.currentReactionThreshold, g.nextReactionThreshold = 3010, 5, 3000, 9000
    MOCK.fire("UPDATE_FACTION") MOCK.advance(0.3)
    f = rep("Gnomeregan")
    check(f and f.d.newStanding == 5 and ns.ValueText(f.d) == "Friendly", "standing up shows the new standing")
    check(f.d.icon:find("Achievement_Reputation") ~= nil and f.d.cat == "reputation" and ns.KitForData(f.d) == nil, "faction 54 is not treated as Maces")
    f._scripts.OnEnter(f)
    check(not MOCK.tipHas("chance to crit") and MOCK.tipHas("Gnomeregan | Friendly"), "faction 54 tooltip is a reputation tooltip")
    f._scripts.OnLeave(f)
    MOCK.advance(8)
    -- losses: shown by default (in red), hidden when turned off
    MOCK.faction(87).currentStanding = -5025
    MOCK.fire("UPDATE_FACTION") MOCK.advance(0.3)
    f = rep("Bloodsail Buccaneers")
    check(f and f.d.gain == -25 and ns.GainText(f.d):find("ff2020") ~= nil, "loss shown in red by default")
    MOCK.advance(8)
    ns:Set("repLosses", false)
    MOCK.faction(87).currentStanding = -5050
    MOCK.fire("UPDATE_FACTION") MOCK.advance(0.3)
    check(rep("Bloodsail Buccaneers") == nil, "losses hidden when turned off")
    ns:Set("repLosses", true)
    MOCK.advance(8)
    -- collapsed header: still tracked by ID
    MOCK.collapsed = true
    MOCK.faction(21).currentStanding = 4400
    MOCK.fire("UPDATE_FACTION") MOCK.advance(0.3)
    check(rep("Booty Bay") and rep("Booty Bay").d.gain == 100, "collapsed header: change still found by faction ID")
    MOCK.collapsed = false
    MOCK.advance(8)
    -- a faction we've never seen (its header was collapsed from the start): chat fallback, no bar
    MOCK.fire("CHAT_MSG_COMBAT_FACTION_CHANGE", "Reputation with Timbermaw Hold increased by 50.")
    MOCK.advance(0.3)
    f = rep("Timbermaw Hold")
    check(f and f.d.gain == 50 and f.d.max == nil and ns.ValueText(f.d) == "", "unknown faction from the chat line")
    MOCK.advance(8)
    -- tooltip
    MOCK.faction(21).currentStanding = 4425
    MOCK.fire("UPDATE_FACTION") MOCK.advance(0.3)
    f = rep("Booty Bay")
    f._scripts.OnEnter(f)
    check(MOCK.tipHas("Booty Bay | Friendly") and MOCK.tipHas("Reputation") and MOCK.tipHas("The goblins of Booty Bay."), "reputation tooltip header and description")
    check(MOCK.tipHas("Friendly (1425 / 6000)") and MOCK.tipHas("To Honored | 4575"), "progress and points to next standing")
    check(MOCK.tipHas("+175 this session"), "session total")
    f._scripts.OnLeave(f)
    MOCK.advance(8)
    -- at war
    MOCK.faction(87).atWarWith = true
    MOCK.faction(87).currentStanding = -5000
    MOCK.fire("UPDATE_FACTION") MOCK.advance(0.3)
    f = rep("Bloodsail Buccaneers")
    f._scripts.OnEnter(f)
    check(MOCK.tipHas("Reputation | At War"), "at-war flag")
    f._scripts.OnLeave(f)
    MOCK.advance(8)
    -- exalted
    local b = MOCK.faction(21)
    b.reaction, b.currentStanding, b.currentReactionThreshold, b.nextReactionThreshold = 8, 42100, 42000, 42999
    MOCK.fire("UPDATE_FACTION") MOCK.advance(0.3)
    f = rep("Booty Bay")
    check(f and ns.IsCapped(f.d) and ns.ValueText(f.d) == "Exalted" and f.d.rank == 1 and f.d.max == 1, "exalted: full bar, standing name")
    MOCK.advance(8)
    -- category toggle
    ns.db.show.reputation = false
    b.currentStanding = 42200
    MOCK.fire("UPDATE_FACTION") MOCK.advance(0.3)
    check(rep("Booty Bay") == nil, "reputation popups can be turned off")
    ns.db.show.reputation = true
    -- every style renders a reputation and its tooltip
    for _, key in ipairs(ns.styleOrder) do
        ns:Set("style", key)
        MOCK.advance(8)
        b.currentStanding = b.currentStanding + 10
        MOCK.fire("UPDATE_FACTION") MOCK.advance(0.5)
        f = rep("Booty Bay")
        check(f ~= nil, key .. ": shows a reputation popup")
        if f then
            f._scripts.OnEnter(f)
            check(GameTooltip.shown and MOCK.tipHas("Booty Bay | Exalted"), key .. ": reputation tooltip")
            f._scripts.OnLeave(f)
        end
        local g2 = MOCK.faction(54)
        g2.currentStanding = g2.currentStanding + 5
        MOCK.fire("UPDATE_FACTION") MOCK.advance(0.5)
        check(rep("Gnomeregan") ~= nil, key .. ": non-exalted reputation")
    end
    -- /progressiontoast test includes a reputation
    ns:Set("style", "castbar")
    MOCK.advance(8)
    ns.Toasts:Test()
    MOCK.advance(2.2)
    check(rep("Booty Bay") ~= nil, "test shows a reputation sample")
    MOCK.advance(8)
end

section("A style per kind of popup")
do
    ns:ResetDB()
    ns.Toasts:Clear()
    MOCK.advance(8)
    ns:SetStyle("weapon", "line")
    ns:SetStyle("profession", "profbar")
    ns:SetStyle("reputation", "xpbar")
    check(ns.db.styles.weapon == "line" and ns.db.styles.profession == "profbar" and ns.db.styles.reputation == "xpbar", "three styles stored")
    ns.Toasts:Show({ name = "Daggers", id = 173, cat = "weapon", gain = 1, rank = 90, max = 135 }, true)
    ns.Toasts:Show({ name = "Mining", id = 186, cat = "profession", gain = 1, rank = 77, max = 150 }, true)
    ns.Toasts:Show({ name = "Fishing", id = 356, cat = "secondary", gain = 1, rank = 114, max = 150 }, true)
    ns.Toasts:Show({ kind = "rep", name = "Booty Bay", id = 21, cat = "reputation", gain = 25, rank = 100, max = 6000, reaction = 5 }, true)
    MOCK.advance(0.5)
    local by = {}
    for _, f in ipairs(MOCK.frames) do
        local d = rawget(f, "d")
        if d and f._shown and f._parent == ProgressionToastAnchor then by[d.name] = rawget(f, "style") end
    end
    check(by.Daggers == nil or by.Daggers.key == "line", "weapon popup uses its style") -- may be evicted (3 max)
    check(by.Mining and by.Mining.key == "profbar", "profession popup uses its style")
    check(by.Fishing and by.Fishing.key == "profbar", "secondary skills go with professions")
    check(by["Booty Bay"] and by["Booty Bay"].key == "xpbar", "reputation popup uses its style")
    local w, h = ns.Toasts:Footprint()
    check(w >= ns.styles.line.width and w >= ns.styles.profbar.width and w >= ns.styles.xpbar.width, "Edit Mode box covers the widest style")
    MOCK.advance(8)
    -- slash: one group
    SlashCmdList.PROGRESSIONTOAST("style reputation gilded")
    check(ns.db.styles.reputation == "gilded" and ns.db.styles.weapon == "line", "slash sets one kind")
    SlashCmdList.PROGRESSIONTOAST("style card")
    check(ns.db.styles.weapon == "card" and ns.db.styles.profession == "card" and ns.db.styles.reputation == "card", "slash sets all")
    MOCK.advance(8)
    -- older saved settings with a single style carry over
    ProgressionToastDB = { dbVersion = 2, style = "tag" }
    ns:InitDB()
    check(ns.db.styles.weapon == "tag" and ns.db.styles.profession == "tag" and ns.db.styles.reputation == "repwindow" and ns.db.style == nil, "single style carries over; reputation gets the Reputation window look")
    ProgressionToastDB = { dbVersion = 2, styles = { weapon = "line", profession = "card", reputation = "gilded" }, repWindowIntroduced = true }
    ns:InitDB()
    check(ns.db.styles.reputation == "gilded", "a reputation style picked after 3.2 is kept")
    ns:ResetDB()
    MOCK.advance(8)
end

section("Previews from the options panel")
do
    ns:ResetDB()
    ns.Toasts:Clear()
    MOCK.advance(8)
    local function shownNames()
        local out = {}
        for _, x in ipairs(MOCK.frames) do
            local d = rawget(x, "d")
            if d and x._shown and x._parent == ProgressionToastAnchor then out[d.name] = x end
        end
        return out
    end
    -- buttons in the panel: one Preview per style row, plus one per moment
    local labels = {}
    for _, x in ipairs(MOCK.frames) do
        if x._kind == "Button" and x._parent == MOCK.panel and x._shown ~= false then labels[x._text] = (labels[x._text] or 0) + 1 end
    end
    check(labels["Preview"] == 3, "a Preview button on each style row, got " .. tostring(labels["Preview"]))
    for _, pv in ipairs(ns.Toasts.PREVIEWS) do check(labels[pv.label] == 1, "panel button: " .. pv.label) end
    -- each moment
    local function run(label)
        for _, x in ipairs(MOCK.frames) do
            if x._kind == "Button" and x._parent == MOCK.panel and x._text == label then x:Click() end
        end
        MOCK.advance(1)
    end
    run("Weapon skill")
    check(shownNames().Daggers and ProgressionToastAnchor._strata == "FULLSCREEN_DIALOG", "weapon preview, lifted above the settings window")
    MOCK.advance(8)
    check(ns.Toasts:Count() == 0 and ProgressionToastAnchor._strata == "HIGH", "back to normal once it fades")
    run("Profession") check(shownNames().Mining ~= nil, "profession preview") MOCK.advance(8)
    run("Reputation") check(shownNames()["Booty Bay"] ~= nil, "reputation preview") MOCK.advance(8)
    run("Standing up")
    local st = shownNames()["Darkspear Trolls"]
    check(st and st.d.newStanding == 5, "standing-up preview") MOCK.advance(8)
    run("Quest turn-in")
    local grp
    for _, x in ipairs(MOCK.frames) do if rawget(x, "isGroup") and x._shown then grp = x end end
    check(grp and #grp.rows == 4, "turn-in preview") MOCK.advance(10)
    -- the Preview button on the reputation style row
    local rowPreviews = {}
    for _, x in ipairs(MOCK.frames) do
        if x._kind == "Button" and x._parent == MOCK.panel and x._text == "Preview" then table.insert(rowPreviews, x) end
    end
    if rowPreviews[3] then rowPreviews[3]:Click() end
    MOCK.advance(0.5)
    check(shownNames()["Booty Bay"] ~= nil, "reputation row's Preview shows a reputation popup")
    MOCK.advance(8)
    -- slash
    SlashCmdList.PROGRESSIONTOAST("test turnin")
    MOCK.advance(1)
    grp = nil
    for _, x in ipairs(MOCK.frames) do if rawget(x, "isGroup") and x._shown then grp = x end end
    check(grp ~= nil, "/progressiontoast test turnin")
    MOCK.advance(10)
end

section("Turn-in rows follow the Reputation panel's order")
do
    ns:ResetDB()
    ns.Toasts:Clear()
    MOCK.advance(8)
    local TH = { [4] = { 0, 3000 }, [5] = { 3000, 9000 } }
    local function fac(id, name, reaction, standing)
        return { factionID = id, name = name, description = "", reaction = reaction, currentStanding = standing,
                 currentReactionThreshold = TH[reaction][1], nextReactionThreshold = TH[reaction][2],
                 atWarWith = false, isHeader = false, isHeaderWithRep = false, isChild = false }
    end
    local function hdr(id, name)
        return { factionID = id, name = name, isHeader = true, isHeaderWithRep = false, isChild = false,
                 reaction = 0, currentStanding = 0, currentReactionThreshold = 0, nextReactionThreshold = 0 }
    end
    MOCK.factions = {
        hdr(1067, "Horde"),
        fac(1530, "Darkspear Trolls", 4, 2000), fac(1076, "Orgrimmar", 5, 4000),
        fac(1081, "Thunder Bluff", 4, 300), fac(1068, "Undercity", 4, 900),
    }
    MOCK.collapsed = false
    MOCK.fire("UPDATE_FACTION") MOCK.advance(0.3) -- seen once with Horde open
    local function rowNames()
        for _, x in ipairs(MOCK.frames) do
            if rawget(x, "isGroup") and x._shown then
                local out = {}
                for _, r in ipairs(x.rows) do table.insert(out, r.d.name) end
                return table.concat(out, ", ")
            end
        end
        return ""
    end
    -- Horde collapsed in the panel: changes arrive in a jumbled order
    MOCK.collapsed = true
    for _, id in ipairs({ 1068, 1076, 1530 }) do MOCK.faction(id).currentStanding = MOCK.faction(id).currentStanding + 25 end
    MOCK.fire("CHAT_MSG_COMBAT_FACTION_CHANGE", "Reputation with Undercity increased by 25.")
    MOCK.fire("UPDATE_FACTION") MOCK.advance(0.5)
    check(rowNames() == "Darkspear Trolls, Orgrimmar, Undercity", "collapsed header: panel order, got " .. rowNames())
    -- a faction above them gains while the popup is up: it slots in at its place
    MOCK.faction(1081).currentStanding = MOCK.faction(1081).currentStanding + 10
    MOCK.fire("UPDATE_FACTION") MOCK.advance(0.5)
    check(rowNames() == "Darkspear Trolls, Orgrimmar, Thunder Bluff, Undercity", "late gain takes its panel place, got " .. rowNames())
    MOCK.advance(12)
    -- header open: same order
    MOCK.collapsed = false
    for _, id in ipairs({ 1081, 1530 }) do MOCK.faction(id).currentStanding = MOCK.faction(id).currentStanding + 5 end
    MOCK.fire("UPDATE_FACTION") MOCK.advance(0.5)
    check(rowNames() == "Darkspear Trolls, Thunder Bluff", "open header: panel order, got " .. rowNames())
    MOCK.advance(12)
end

section("New factions and losses (Gelkis vs Magram)")
do
    ns:ResetDB()
    ns.Toasts:Clear()
    MOCK.advance(8)
    check(ns.db.repLosses == true, "losses on by default")
    local TH = { [3] = { -3000, 0 }, [4] = { 0, 3000 } }
    local function fac(id, name, reaction, standing)
        return { factionID = id, name = name, description = "", reaction = reaction, currentStanding = standing,
                 currentReactionThreshold = TH[reaction][1], nextReactionThreshold = TH[reaction][2],
                 atWarWith = false, isHeader = false, isHeaderWithRep = false, isChild = false }
    end
    local function hdr(id, name)
        return { factionID = id, name = name, isHeader = true, isHeaderWithRep = false, isChild = false,
                 reaction = 0, currentStanding = 0, currentReactionThreshold = 0, nextReactionThreshold = 0 }
    end
    MOCK.collapsed = false
    MOCK.factions = { hdr(2169, "Other"), fac(2092, "Gelkis Clan Centaur", 4, 500) }
    MOCK.fire("UPDATE_FACTION") MOCK.advance(0.3)
    ns.Toasts:Clear()
    local function find(name)
        for _, x in ipairs(MOCK.frames) do
            local d = rawget(x, "d")
            if d and x._shown and d.name == name and d.kind == "rep" then return x end
        end
    end
    -- first time with Magram: the chat line arrives before the faction is in the list
    MOCK.fire("CHAT_MSG_COMBAT_FACTION_CHANGE", "Reputation with Magram Clan Centaur decreased by 20.")
    table.insert(MOCK.factions, fac(2093, "Magram Clan Centaur", 3, -20)) -- listed a moment later
    MOCK.fire("UPDATE_FACTION")
    MOCK.advance(0.5)
    local m = find("Magram Clan Centaur")
    check(m and m.d.max == 3000 and m.d.reaction == 3 and m.d.gain == -20, "brand-new faction gets its full bar (Unfriendly, -20)")
    MOCK.advance(10)
    -- first time with another faction that is already listed when the chat line comes
    table.insert(MOCK.factions, fac(2094, "Shen'dralar", 4, 50))
    MOCK.fire("CHAT_MSG_COMBAT_FACTION_CHANGE", "Reputation with Shen'dralar increased by 50.")
    MOCK.advance(0.5)
    local sh = find("Shen'dralar")
    check(sh and sh.d.max == 3000 and sh.d.gain == 50, "new faction already listed: shown with bar and gain")
    MOCK.advance(10)
    -- killing a Magram: Gelkis up, Magram down, together
    MOCK.faction(2092).currentStanding = 520
    MOCK.faction(2093).currentStanding = -40
    MOCK.fire("CHAT_MSG_COMBAT_FACTION_CHANGE", "Reputation with Gelkis Clan Centaur increased by 20.")
    MOCK.fire("CHAT_MSG_COMBAT_FACTION_CHANGE", "Reputation with Magram Clan Centaur decreased by 20.")
    MOCK.fire("UPDATE_FACTION")
    MOCK.advance(0.5)
    local gains = {}
    for _, x in ipairs(MOCK.frames) do
        if rawget(x, "isGroup") and x._shown then for _, r in ipairs(x.rows) do gains[r.d.name] = r.d.gain end end
        local d = rawget(x, "d")
        if d and x._shown and d.kind == "rep" and x._parent == ProgressionToastAnchor then gains[d.name] = d.gain end
    end
    check(gains["Gelkis Clan Centaur"] == 20 and gains["Magram Clan Centaur"] == -20, "Gelkis +20 and Magram -20 both shown")
    MOCK.advance(10)
end

section("Reputation window style")
do
    ns:ResetDB()
    ns.Toasts:Clear()
    MOCK.advance(8)
    ns.Toasts:Show({ kind = "rep", name = "Orgrimmar", id = 76, cat = "reputation", gain = 25, rank = 1625, max = 6000, reaction = 5 }, true)
    MOCK.advance(1)
    local f
    for _, x in ipairs(MOCK.frames) do
        local d = rawget(x, "d")
        if d and x._shown and x._parent == ProgressionToastAnchor and d.name == "Orgrimmar" then f = x end
    end
    check(f and rawget(f, "style").key == "repwindow", "reputation uses the Reputation window style by default")
    if f then
        check(f.name._text == "Orgrimmar" and f.gain._text:find("+25", 1, true), "name and gain on the left")
        check(f.bar._shown ~= false and f.bar.Text._text == "Friendly", "standing written in the bar, got " .. tostring(f.bar.Text._text))
        local w = f.bar.Fill._w or 0
        check(math.abs(w - (1625 / 6000) * 148) < 1, ("bar filled to 1625/6000 (%.1f)"):format(w))
        check(f.bar.Fill._vertex and math.abs(f.bar.Fill._vertex[2] - 0.6) < 0.05, "bar in the Friendly colour")
    end
    -- a long name is shortened; the gain always stays visible before the bar
    ns.Toasts:Show({ kind = "rep", name = "Bloodsail Buccaneers of the Southern Seas", id = 87, cat = "reputation", gain = 25, rank = 100, max = 36000, reaction = 1 }, true)
    MOCK.advance(0.5)
    local lf
    for _, x in ipairs(MOCK.frames) do
        local d = rawget(x, "d")
        if d and x._shown and x._parent == ProgressionToastAnchor and d.name:find("Bloodsail") then lf = x end
    end
    check(lf and lf.name._w and lf.name._w + 4 + lf.gain:GetStringWidth() <= 310 - 160 - 3 - 8, "long name shortened so the gain fits before the bar")
    check(lf and lf.bar.Text._text == "Hated" and lf.bar.Fill._vertex and lf.bar.Fill._vertex[1] > 0.7, "Hated: red bar")
    -- header-only (no bar) faction: name only
    ns.Toasts:Show({ kind = "rep", name = "Horde", cat = "reputation", gain = 25, rank = 0 }, true)
    MOCK.advance(0.5)
    local h
    for _, x in ipairs(MOCK.frames) do
        local d = rawget(x, "d")
        if d and x._shown and x._parent == ProgressionToastAnchor and d.name == "Horde" then h = x end
    end
    check(h and h.bar._shown == false, "no bar for a faction without one")
    -- skills drawn with it too
    ns:SetStyle("weapon", "repwindow")
    ns.Toasts:Show({ name = "Daggers", id = 173, cat = "weapon", gain = 1, rank = 90, max = 135 }, true)
    MOCK.advance(0.5)
    local s
    for _, x in ipairs(MOCK.frames) do
        local d = rawget(x, "d")
        if d and x._shown and x._parent == ProgressionToastAnchor and d.name == "Daggers" then s = x end
    end
    check(s and s.bar.Text._text == "90 / 135", "skill shows rank / max in the bar")
    MOCK.advance(10)
    -- a turn-in looks like the window: header box, full-size rows straight underneath, no guide line
    ns.Toasts:Preview("turnin")
    MOCK.advance(1)
    local grp
    for _, x in ipairs(MOCK.frames) do if rawget(x, "isGroup") and x._shown then grp = x end end
    check(grp and grp.flat and grp.rows[1]._scale == 1, "flat group: rows at full size")
    check(grp and grp.head.box._shown and grp.head._h == 26, "flat group: header box like the window")
    check(grp and not grp.line._shown, "flat group: no guide line")
    local flashOff = true
    for _, r in ipairs(grp and grp.rows or {}) do if (r.flash._alpha or 0) > 0.01 then flashOff = false end end
    check(flashOff, "gain flash on each row has faded after a second (no washed-out bars)")
    check(grp and grp.rows[1].flash._points[1] and grp.rows[1].flash._points[1][2] == grp.rows[1].bar.Fill, "flash covers only the filled part")
    local p1 = grp and grp.rows[1]._points[1]
    check(p1 and p1[1] == "TOPRIGHT" and math.abs((p1[5] or 0) + (26 + 2)) < 0.01, "first row right under the header")
    MOCK.advance(10)
    ns:ResetDB()
end

section("Reputation ignores the on-screen limit")
do
    ns:ResetDB()
    ns.Toasts:Clear()
    MOCK.advance(8)
    check(ns.db.maxShown == 3, "limit is 3")
    for i, n in ipairs({ "Daggers", "Swords", "Maces" }) do
        ns.Toasts:Show({ name = n, id = 170 + i, cat = "weapon", gain = 1, rank = 50, max = 135 }, true)
    end
    local reps = { "Booty Bay", "Gadgetzan", "Cenarion Circle", "Timbermaw Hold", "Thorium Brotherhood" }
    for i, n in ipairs(reps) do
        ns.Toasts:Show({ kind = "rep", name = n, id = 900 + i, cat = "reputation", gain = 25, rank = 100, max = 3000, reaction = 4 }, true)
    end
    MOCK.advance(0.3)
    check(ns.Toasts:Count() == 8, "3 skills + 5 reputations all on screen, got " .. ns.Toasts:Count())
    ns.Toasts:Show({ name = "Defense", id = 95, cat = "weapon", gain = 1, rank = 60, max = 135 }, true)
    local skills, repsShown = 0, 0
    for _, f in ipairs(MOCK.frames) do
        local d = rawget(f, "d")
        if d and f._shown and f._parent == ProgressionToastAnchor then
            if d.kind == "rep" then repsShown = repsShown + 1 else skills = skills + 1 end
        end
    end
    check(skills == 3 and repsShown == 5, ("a new skill pushes off a skill, not a reputation (%d skills, %d reps)"):format(skills, repsShown))
    MOCK.advance(10)
    check(ns.Toasts:Count() == 0, "all fade out")
end

section("Nested reputation (quest turn-in)")
do
    ns:ResetDB()
    ns:SetStyle("reputation", "castbar") -- the nested look (the Reputation window style is tested on its own)
    ns.Toasts:Clear()
    MOCK.advance(8)
    local TH = { [4] = { 0, 3000 }, [5] = { 3000, 9000 } }
    local function fac(id, name, reaction, standing, child)
        return { factionID = id, name = name, description = name .. " desc", reaction = reaction, currentStanding = standing,
                 currentReactionThreshold = TH[reaction][1], nextReactionThreshold = TH[reaction][2],
                 atWarWith = false, isHeader = false, isHeaderWithRep = false, isChild = child or false }
    end
    local function hdr(id, name, child)
        return { factionID = id, name = name, isHeader = true, isHeaderWithRep = false, isChild = child or false,
                 reaction = 0, currentStanding = 0, currentReactionThreshold = 0, nextReactionThreshold = 0 }
    end
    MOCK.factions = {
        hdr(67, "Horde"),
        fac(530, "Darkspear Trolls", 4, 2075),
        fac(76, "Orgrimmar", 5, 4600),
        fac(81, "Thunder Bluff", 4, 375),
        fac(68, "Undercity", 4, 925),
        hdr(169, "Steamwheedle Cartel"),
        fac(21, "Booty Bay", 5, 4250),
        fac(369, "Gadgetzan", 4, 100),
    }
    MOCK.fire("UPDATE_FACTION") MOCK.advance(0.3)
    ns.Toasts:Clear() -- setting up the list above moves some standings; start clean
    local function groups()
        local out = {}
        for _, f in ipairs(MOCK.frames) do
            if rawget(f, "isGroup") and f._shown then table.insert(out, f) end
        end
        return out
    end
    local function shown(name)
        for _, f in ipairs(MOCK.frames) do
            local d = rawget(f, "d")
            if d and f._shown and f._parent == ProgressionToastAnchor and d.name == name and d.kind == "rep" then return f end
        end
    end
    -- quest turn-in: Horde (no bar) +25, and each city +25, chat lines plus the faction update
    for _, id in ipairs({ 530, 76, 81, 68 }) do MOCK.faction(id).currentStanding = MOCK.faction(id).currentStanding + 25 end
    MOCK.fire("CHAT_MSG_COMBAT_FACTION_CHANGE", "Reputation with Horde increased by 25.")
    MOCK.fire("CHAT_MSG_COMBAT_FACTION_CHANGE", "Reputation with Orgrimmar increased by 25.")
    MOCK.fire("UPDATE_FACTION")
    MOCK.advance(0.3)
    local gs = groups()
    check(#gs == 1 and ns.Toasts:Count() == 1, ("one nested popup for the whole turn-in (%d groups, %d popups)"):format(#gs, ns.Toasts:Count()))
    local g = gs[1]
    check(g and g.head.d.name == "Horde" and g.head.d.gain == 25 and g.head.d.max == nil, "header row: Horde +25, no bar")
    check(g and #g.rows == 4, "four factions underneath")
    local names = {}
    for _, r in ipairs(g.rows) do names[r.d.name] = r.d.gain end
    check(names["Orgrimmar"] == 25 and names["Darkspear Trolls"] == 25 and names["Thunder Bluff"] == 25 and names["Undercity"] == 25, "each faction +25")
    check(shown("Horde") == nil and shown("Orgrimmar") == nil, "no separate popups as well")
    -- rows unfold one after another
    MOCK.advance(0.0)
    local a = {}
    for i, r in ipairs(g.rows) do a[i] = r:GetAlpha() end
    check(a[1] > a[4], ("rows unfold one after another (%.2f then %.2f)"):format(a[1], a[4]))
    MOCK.advance(1)
    local all = true
    for _, r in ipairs(g.rows) do if r:GetAlpha() < 1 then all = false end end
    check(all, "all factions visible after the unfold")
    check(g.rows[4]._scale == 0.9 and g._h > (ns:GetStyle("reputation").height or 20) * 4, "rows are nested under the header")
    -- tooltips
    g.head._scripts.OnEnter(g.head)
    check(MOCK.tipHas("Horde") and MOCK.tipHas("Orgrimmar") and MOCK.tipHas("+25 this session"), "header tooltip lists the factions")
    g.head._scripts.OnLeave(g.head)
    g.rows[2]._scripts.OnEnter(g.rows[2])
    check(MOCK.tipHas("Reputation"), "a faction row has its own tooltip")
    -- hovering holds the whole group
    MOCK.advance(10)
    check(#groups() == 1, "hovering a row keeps the group up")
    g.rows[2]._scripts.OnLeave(g.rows[2])
    -- another gain while it's up folds in
    MOCK.faction(76).currentStanding = MOCK.faction(76).currentStanding + 10
    MOCK.fire("UPDATE_FACTION") MOCK.advance(0.3)
    local org
    for _, r in ipairs(g.rows) do if r.d.name == "Orgrimmar" then org = r end end
    check(org and org.d.gain == 35 and #groups() == 1 and ns.Toasts:Count() == 1, "later gain merges into the row")
    MOCK.advance(10)
    check(#groups() == 0 and ns.Toasts:Count() == 0, "group fades out")
    -- two factions under the same header without a header line: still nested
    MOCK.faction(21).currentStanding = 4300
    MOCK.faction(369).currentStanding = 150
    MOCK.fire("UPDATE_FACTION") MOCK.advance(0.3)
    gs = groups()
    check(#gs == 1 and gs[1].head.d.name == "Steamwheedle Cartel" and #gs[1].rows == 2, "two Steamwheedle towns nest under their header")
    MOCK.advance(10)
    -- a single faction stays a normal popup
    MOCK.faction(21).currentStanding = 4350
    MOCK.fire("UPDATE_FACTION") MOCK.advance(0.3)
    check(#groups() == 0 and shown("Booty Bay") ~= nil, "one faction alone is a normal popup")
    MOCK.advance(10)
    -- every style can draw it
    for _, key in ipairs(ns.styleOrder) do
        ns:Set("style", key)
        MOCK.advance(8)
        for _, id in ipairs({ 530, 76 }) do MOCK.faction(id).currentStanding = MOCK.faction(id).currentStanding + 5 end
        MOCK.fire("UPDATE_FACTION") MOCK.advance(1)
        gs = groups()
        check(#gs == 1 and #gs[1].rows == 2, key .. ": nested popup")
    end
    -- /progressiontoast test ends with a turn-in
    ns:Set("style", "castbar")
    MOCK.advance(8)
    ns.Toasts:Test()
    MOCK.advance(3)
    check(#groups() == 1 and groups()[1].head.d.name == "Horde", "test shows a nested sample")
    MOCK.advance(10)
end

MOCK.realprint(("\n%d passed, %d failed"):format(passed, failed))
local unk = {}
for k, v in pairs(MOCK.unknown) do table.insert(unk, k .. "x" .. v) end
table.sort(unk)
MOCK.realprint("API methods called that the mock doesn't model: " .. (#unk > 0 and table.concat(unk, ", ") or "none"))
return failed

-- Minimal WoW API stand-in: enough to load and drive ProgressionToast outside the game.
MOCK = { now = 0, timers = {}, frames = {}, unknown = {}, sounds = {}, prints = {} }

local FrameMT = {}
local methods = {}

local function new(kind, parent)
    local o = { _kind = kind, _scripts = {}, _events = {}, _shown = true, _alpha = 1, _w = 0, _h = 0,
                _points = {}, _parent = parent, _text = "", _min = 0, _max = 1, _value = 0, _level = 1 }
    return setmetatable(o, FrameMT)
end
FrameMT.__index = function(t, k)
    if methods[k] then return methods[k] end
    MOCK.unknown[k] = (MOCK.unknown[k] or 0) + 1
    return function() end
end

-- scripts & events
function methods:SetScript(s, fn) self._scripts[s] = fn end
function methods:GetScript(s) return self._scripts[s] end
function methods:HookScript(s, fn) self._scripts[s] = fn end
function methods:RegisterEvent(e) self._events[e] = true end
function methods:UnregisterEvent(e) self._events[e] = nil end
function methods:RegisterForDrag() end
-- visibility
function methods:Show() local was = self._shown self._shown = true if not was and self._scripts.OnShow then self._scripts.OnShow(self) end end
function methods:Hide() local was = self._shown self._shown = false if was and self._scripts.OnHide then self._scripts.OnHide(self) end end
function methods:SetShown(v) if v then self:Show() else self:Hide() end end
function methods:IsShown() return self._shown end
function methods:IsVisible()
    local p = self while p do if not rawget(p, "_shown") then return false end p = rawget(p, "_parent") end return true
end
function methods:SetAlpha(a) assert(type(a) == "number", "SetAlpha needs number") self._alpha = a end
function methods:GetAlpha() return self._alpha end
-- geometry
function methods:SetSize(w, h) assert(type(w) == "number" and type(h) == "number", "SetSize needs numbers") self._w, self._h = w, h end
function methods:SetWidth(w) assert(type(w) == "number", "SetWidth needs number") self._w = w end
function methods:SetHeight(h) assert(type(h) == "number", "SetHeight needs number") self._h = h end
function methods:GetWidth() return self._w end
function methods:GetHeight() return self._h end
function methods:SetAllPoints(rel) self._points = { { "ALL", rel } } end
function methods:SetPoint(p, rel, rp, x, y)
    assert(type(p) == "string", "SetPoint: bad point")
    if type(rel) == "number" then x, y = rel, rp rel = nil end
    if type(rp) == "number" then x, y = rp, x rp = nil end
    assert(x == nil or type(x) == "number", "SetPoint: x not number")
    assert(y == nil or type(y) == "number", "SetPoint: y not number")
    self._points[1] = { p, rel, rp or p, x or 0, y or 0 }
end
function methods:ClearAllPoints() self._points = {} end
function methods:GetPoint() local p = self._points[1] if p then return p[1], p[2], p[3], p[4], p[5] end end
function methods:GetFrameLevel() return self._level end
function methods:SetFrameLevel(l) self._level = l end
function methods:GetParent() return self._parent end
function methods:SetParent(p) self._parent = p end
function methods:SetVertexColor(r, g, b, a) self._vertex = { r, g, b, a } end
function methods:GetRect() local r = rawget(self, "_rect") if r then return r[1], r[2], r[3], r[4] end end
function methods:GetCenter() return rawget(self, "_cx") or 683, rawget(self, "_cy") or 384 end
function methods:GetEffectiveScale()
    local s, p = 1, self
    while p do s = s * (rawget(p, "_scale") or 1) p = rawget(p, "_parent") end
    return s
end
-- children
function methods:CreateTexture() return new("Texture", self) end
function methods:CreateFontString(_, _, template) local fs = new("FontString", self) fs._template = template return fs end
-- text
function methods:SetText(t) assert(t == nil or type(t) == "string" or type(t) == "number", "SetText bad type") self._text = t and tostring(t) or "" end
function methods:GetText() return self._text end
function methods:GetStringWidth() local plain = self._text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") return #plain * 6 end
function methods:SetFormattedText(fmt, ...) self._text = fmt:format(...) end
-- textures
function methods:SetTexture(t) self._tex = t end
function methods:SetColorTexture(r, g, b, a) self._color = { r, g, b, a } end
function methods:SetGradient(o, c1, c2) assert(type(c1) == "table" and type(c2) == "table", "SetGradient needs colors") end
-- status bars / sliders
function methods:SetMinMaxValues(a, b) assert(type(a) == "number" and type(b) == "number", "SetMinMaxValues") self._min, self._max = a, b end
function methods:GetMinMaxValues() return self._min, self._max end
function methods:SetValue(v)
    assert(type(v) == "number", "SetValue needs number")
    local old = self._value
    self._value = v
    if self._scripts.OnValueChanged and v ~= old then self._scripts.OnValueChanged(self, v) end
end
function methods:GetValue() return self._value end
-- checkbuttons
function methods:SetChecked(v) self._checked = v and true or false end
function methods:GetChecked() return self._checked end
function methods:Click() if self._scripts.OnClick then self._scripts.OnClick(self, "LeftButton") end end
-- moving
function methods:StartMoving() end
function methods:StopMovingOrSizing() end
function methods:SetMovable() end
function methods:SetClampedToScreen() end
function methods:EnableMouse() end
function methods:EnableMouseWheel() end
function methods:SetFrameStrata(s) self._strata = s end
function methods:GetFrameStrata() return self._strata or "MEDIUM" end
function methods:SetScale(s) assert(type(s) == "number", "SetScale needs number") self._scale = s end
-- backdrop
function methods:SetBackdrop() end
function methods:SetBackdropColor() end
function methods:SetBackdropBorderColor() end
function methods:SetStatusBarTexture() end
function methods:SetStatusBarColor(r, g, b) self._barColor = { r, g, b } end
function methods:SetTexCoord(l, r, t, b)
    for _, v in ipairs({ l, r, t, b }) do assert(type(v) == "number", "SetTexCoord needs numbers") end
    assert(l >= -1e-6 and r <= 1 + 1e-6 and t >= -1e-6 and b <= 1 + 1e-6, ("texcoord out of range %s %s %s %s"):format(l, r, t, b))
    self._tc = { l, r, t, b }
end
function methods:SetAtlas(name) assert(MOCK.atlases[name], "SetAtlas on unknown atlas " .. tostring(name)) self._atlas = name end
function methods:SetBlendMode() end
function methods:SetJustifyH() end
function methods:SetTextColor() end
function methods:SetOrientation() end
function methods:SetThumbTexture() end
function methods:SetValueStep() end
function methods:SetObeyStepOnDrag() end
function methods:LockHighlight() self._hl = true end
function methods:UnlockHighlight() self._hl = false end
function methods:SetDrawLayer() end
function methods:SetMouseMotionEnabled(v) self._motion = v end
function methods:SetMouseClickEnabled(v) self._click = v end

function CreateFrame(kind, name, parent, template)
    local f = new(kind, parent)
    f._template = template
    if name then _G[name] = f end
    table.insert(MOCK.frames, f)
    return f
end

UIParent = new("Frame") UIParent._w, UIParent._h = 1365, 768

function GetTime() return MOCK.now end
C_Timer = { After = function(sec, fn) table.insert(MOCK.timers, { at = MOCK.now + sec, fn = fn }) end }
SOUNDKIT = { IG_QUEST_LIST_COMPLETE = 878, IG_MAINMENU_OPTION_CHECKBOX_ON = 856 }
function PlaySound(id) table.insert(MOCK.sounds, id) end
function CreateColor(r, g, b, a) return { r = r, g = g, b = b, a = a } end
SKILL_RANK_UP = "Your skill in %s has increased to %d."
SlashCmdList = {}
unpack = unpack or table.unpack
local realprint = print
function print(...) local t = {} for i = 1, select("#", ...) do t[#t + 1] = tostring(select(i, ...)) end table.insert(MOCK.prints, table.concat(t, " ")) end

Settings = {
    RegisterCanvasLayoutCategory = function(panel, name) MOCK.panel = panel return { GetID = function() return 42 end } end,
    RegisterAddOnCategory = function() end,
    OpenToCategory = function(id) MOCK.openedCategory = id MOCK.panel:Show() end,
}

-- atlases the Forever client ships (subset, retail values)
MOCK.atlases = {
    ["Professions-skillbar-bg"] = { file = 4417031, leftTexCoord = 0.6640625, rightTexCoord = 0.88427734375, topTexCoord = 0.193359375, bottomTexCoord = 0.20751953125, width = 451, height = 29 },
    ["Professions-skillbar-frame"] = { file = 4417031, leftTexCoord = 0.2333984375, rightTexCoord = 0.45361328125, topTexCoord = 0.28662109375, bottomTexCoord = 0.30078125, width = 451, height = 29 },
    ["Professions-Slot-Frame"] = { file = 4417031, leftTexCoord = 0.19775390625, rightTexCoord = 0.21728515625, topTexCoord = 0.80224609375, bottomTexCoord = 0.82177734375, width = 40, height = 40 },
    ["Skillbar_Fill_Flipbook_DefaultBlue"] = { file = 4417031, leftTexCoord = 0.2333984375, rightTexCoord = 0.6630859375, topTexCoord = 0.193359375, bottomTexCoord = 0.20947265625, width = 880, height = 33 },
    ["Skillbar_Fill_Flipbook_Mining"] = { file = 4872225, leftTexCoord = 0.00048828125, rightTexCoord = 0.83642578125, topTexCoord = 0.00048828125, bottomTexCoord = 0.49853515625, width = 1712, height = 1020 },
    ["Skillbar_Flare_Mining"] = { file = 4872225, leftTexCoord = 0.83740234375, rightTexCoord = 0.86328125, topTexCoord = 0.00048828125, bottomTexCoord = 0.0166015625, width = 53, height = 33 },
    ["Skillbar_Fill_Flipbook_Fishing"] = { file = 4881612, leftTexCoord = 0.00048828125, rightTexCoord = 0.83642578125, topTexCoord = 0.0009765625, bottomTexCoord = 0.9970703125, width = 1712, height = 1020 },
    ["Skillbar_Flare_Fishing"] = { file = 4881612, leftTexCoord = 0.83740234375, rightTexCoord = 0.86328125, topTexCoord = 0.0009765625, bottomTexCoord = 0.033203125, width = 53, height = 33 },
    ["Skillbar_Fill_Flipbook_Cooking"] = { file = 4872261, leftTexCoord = 0.00048828125, rightTexCoord = 0.83642578125, topTexCoord = 0.0009765625, bottomTexCoord = 0.9970703125, width = 1712, height = 1020 },
    ["Skillbar_Flare_Cooking"] = { file = 4872261, leftTexCoord = 0.83740234375, rightTexCoord = 0.86328125, topTexCoord = 0.0009765625, bottomTexCoord = 0.033203125, width = 53, height = 33 },
}
C_Texture = { GetAtlasInfo = function(name) return MOCK.atlases[name] end }
GameFontHighlightSmallOutline = {}
MOCK.atlases["editmode-actionbar-highlight-NineSlice-Corner"] = { file = 1, leftTexCoord = 0, rightTexCoord = 0.1, topTexCoord = 0, bottomTexCoord = 0.1, width = 16, height = 16 }
MOCK.atlases["editmode-actionbar-selected-NineSlice-Corner"] = { file = 1, leftTexCoord = 0, rightTexCoord = 0.1, topTexCoord = 0, bottomTexCoord = 0.1, width = 16, height = 16 }
NineSliceUtil = { ApplyLayout = function(frame, layout, kit)
    assert(layout.TopLeftCorner and layout.Center, "layout table")
    frame._nineKit = kit
end }
MOCK.registry = {}
EventRegistry = {
    RegisterCallback = function(self, event, fn, owner) MOCK.registry[event] = MOCK.registry[event] or {} table.insert(MOCK.registry[event], fn) end,
}
function MOCK.trigger(event) for _, fn in ipairs(MOCK.registry[event] or {}) do fn() end end
MOCK.layout = "Modern"
EditModeManagerFrame = { SelectSystem = function() end, GetActiveLayoutInfo = function(self) return { layoutName = MOCK.layout } end }
function hooksecurefunc(tbl, name, fn)
    local orig = tbl[name]
    tbl[name] = function(...) local r = { orig(...) } fn(...) return unpack(r) end
end
MOCK.cursor = { 683, 300 }
MOCK.level = 27
function UnitLevel(unit) return MOCK.level end
MOCK.avoid = { dodge = 5.21, parry = 5, block = nil }
function GetDodgeChance() return MOCK.avoid.dodge end
function GetParryChance() return MOCK.avoid.parry end
MOCK.defense = { 135, 10 }
function UnitDefenseSkill(unit) return MOCK.defense[1], MOCK.defense[2] end
function UnitArmor(unit) return 1400, 1500, 1500, 100 end
function UnitEffectiveLevel(unit) return MOCK.level end
C_PaperDollInfo = { GetArmorEffectiveness = function(armor, level) MOCK.armorCall = { armor, level } return 0.2345 end }
GameTooltip = { lines = {}, owner = nil, shown = false }
function GameTooltip:SetOwner(f, anchor) self.owner, self.anchorType, self.lines = f, anchor, {} end
function GameTooltip:AddLine(t) table.insert(self.lines, tostring(t)) end
function GameTooltip:AddDoubleLine(a, b) table.insert(self.lines, tostring(a) .. " | " .. tostring(b)) end
function GameTooltip:Show() self.shown = true end
function GameTooltip:Hide() self.shown = false self.owner = nil end
function GameTooltip:IsOwned(f) return self.owner == f end
function MOCK.tipHas(text) for _, l in ipairs(GameTooltip.lines) do if l:find(text, 1, true) then return true end end return false end
MOCK.shift = false
function IsShiftKeyDown() return MOCK.shift end
MOCK.snapEnabled = true
EditModeManagerFrame.IsSnapEnabled = function(self) return MOCK.snapEnabled end
EditModeManagerFrame.Grid = { gridSpacing = 40, _gridShown = false, IsShown = function(self) return self._gridShown end }
EditModeMagnetismManager = { magneticFrames = {} }
function GetCursorPosition() return MOCK.cursor[1], MOCK.cursor[2] end

-- reputation
MOCK.factions = {}
MOCK.collapsed = false
local function copy(t) local c = {} for k, v in pairs(t) do c[k] = v end return c end
local function visible()
    local out = {}
    for _, f in ipairs(MOCK.factions) do
        if f.isHeader or not MOCK.collapsed then table.insert(out, f) end
    end
    return out
end
C_Reputation = {
    GetNumFactions = function() return #visible() end,
    GetFactionDataByIndex = function(i) local f = visible()[i] return f and copy(f) end,
    GetFactionDataByID = function(id) for _, f in ipairs(MOCK.factions) do if f.factionID == id then return copy(f) end end end,
}
function UnitSex() return 2 end
function GetText(name, gender) return _G[name] end
FACTION_STANDING_INCREASED = "Reputation with %s increased by %d."
FACTION_STANDING_DECREASED = "Reputation with %s decreased by %d."
function MOCK.faction(id) for _, f in ipairs(MOCK.factions) do if f.factionID == id then return f end end end

-- skills
MOCK.skills = {}
C_SkillInfo = {
    GetNumSkillLines = function() return #MOCK.skills end,
    GetSkillLineInfo = function(i)
        local s = MOCK.skills[i]
        if not s then return nil end
        return { name = s.name, isHeader = s.header or false, rank = s.rank or 0, maxRank = s.max or 0, skillID = s.id,
                 description = s.desc, modifier = s.mod or 0 }
    end,
}

-- drivers
function MOCK.fire(event, ...)
    for _, f in ipairs(MOCK.frames) do
        if f._events[event] and f._scripts.OnEvent then f._scripts.OnEvent(f, event, ...) end
    end
end
function MOCK.advance(sec, step)
    step = step or 1 / 30
    local target = MOCK.now + sec
    while MOCK.now < target - 1e-9 do
        MOCK.now = MOCK.now + step
        local due = {}
        for i = #MOCK.timers, 1, -1 do
            if MOCK.timers[i].at <= MOCK.now then table.insert(due, 1, table.remove(MOCK.timers, i)) end
        end
        table.sort(due, function(a, b) return a.at < b.at end)
        for _, t in ipairs(due) do t.fn() end
        for _, f in ipairs(MOCK.frames) do
            if f._shown and f._scripts.OnUpdate then f._scripts.OnUpdate(f, step) end
        end
    end
end
MOCK.realprint = realprint

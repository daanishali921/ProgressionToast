-- Mover: move and resize the popups, in Blizzard's Edit Mode or with /progressiontoast unlock.
-- Looks like an Edit Mode system (same highlight art), but never calls into Edit Mode itself,
-- so it can't taint Blizzard's frames. It only listens for EditMode.Enter / EditMode.Exit.
local ADDON, ns = ...

local Mover = {}
ns.Mover = Mover

local MIN_SCALE, MAX_SCALE, SCALE_STEP = 0.5, 2, 0.05
local box, grip, dialog
local dialogRefresh = {}

-- Blizzard's EditModeSystemSelectionLayout (it's local in their file, so it's copied here).
local SELECTION_LAYOUT = {
    TopRightCorner    = { atlas = "%s-NineSlice-Corner", mirrorLayout = true, x = 8, y = 8 },
    TopLeftCorner     = { atlas = "%s-NineSlice-Corner", mirrorLayout = true, x = -8, y = 8 },
    BottomLeftCorner  = { atlas = "%s-NineSlice-Corner", mirrorLayout = true, x = -8, y = -8 },
    BottomRightCorner = { atlas = "%s-NineSlice-Corner", mirrorLayout = true, x = 8, y = -8 },
    TopEdge    = { atlas = "_%s-NineSlice-EdgeTop" },
    BottomEdge = { atlas = "_%s-NineSlice-EdgeBottom" },
    LeftEdge   = { atlas = "!%s-NineSlice-EdgeLeft" },
    RightEdge  = { atlas = "!%s-NineSlice-EdgeRight" },
    Center     = { atlas = "%s-NineSlice-Center", x = -8, y = 8, x1 = 8, y1 = -8 },
}
local KIT = { highlight = "editmode-actionbar-highlight", selected = "editmode-actionbar-selected" }

local function Clamp(v, lo, hi) return math.max(lo, math.min(hi, v)) end

---------------------------------------------------------------------------
-- Look
---------------------------------------------------------------------------
local function SetLook(state)
    if box.look == state then return end
    box.look = state
    local applied = false
    if NineSliceUtil and NineSliceUtil.ApplyLayout and ns.AtlasInfo(KIT[state] .. "-NineSlice-Corner") then
        applied = pcall(NineSliceUtil.ApplyLayout, box, SELECTION_LAYOUT, KIT[state])
    end
    box.fallback:SetShown(not applied)
    if not applied then
        if state == "selected" then box.fallback:SetBackdropBorderColor(1, 0.82, 0)
        else box.fallback:SetBackdropBorderColor(0.3, 0.6, 1) end
    end
    box.label:SetShown(state == "selected" or box.hover)
end

---------------------------------------------------------------------------
-- Box
---------------------------------------------------------------------------
function Mover:Resize()
    if not box then return end
    local w, h = ns.Toasts:Footprint()
    box:SetSize(w + 8, h + 8)
    box:ClearAllPoints()
    local anchor = ns.Toasts.anchor
    if ns.db.growth == "DOWN" then
        box:SetPoint("TOP", anchor, "TOP", 0, 4)
    else
        box:SetPoint("BOTTOM", anchor, "BOTTOM", 0, -4)
    end
end

local function StartResize()
    local es = UIParent:GetEffectiveScale()
    local x = GetCursorPosition() / es
    local cx = box:GetCenter() * box:GetEffectiveScale() / es
    grip.start = { scale = ns.db.scale, dist = math.max(20, math.abs(x - cx)) }
    grip:SetScript("OnUpdate", function()
        local cur = GetCursorPosition() / es
        local d = math.max(10, math.abs(cur - cx))
        local s = grip.start.scale * d / grip.start.dist
        s = Clamp(math.floor(s / SCALE_STEP + 0.5) * SCALE_STEP, MIN_SCALE, MAX_SCALE)
        if math.abs(s - ns.db.scale) > 1e-9 then ns:Set("scale", s) end
    end)
end

local function StopResize()
    grip:SetScript("OnUpdate", nil)
    grip.start = nil
end

local function CreateBox()
    local anchor = ns.Toasts.anchor
    box = CreateFrame("Frame", "ProgressionToastMover", anchor)
    box:SetFrameStrata("DIALOG")
    box:EnableMouse(true)
    box:RegisterForDrag("LeftButton")
    box:Hide()

    -- shown only if Edit Mode art isn't available
    box.fallback = CreateFrame("Frame", nil, box, "BackdropTemplate")
    box.fallback:SetAllPoints()
    box.fallback:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background", edgeFile = ns.Media.tooltipBorder,
        edgeSize = 12, insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    box.fallback:SetBackdropColor(0.1, 0.3, 0.6, 0.35)

    box.label = box:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
    box.label:SetPoint("BOTTOM", box, "TOP", 0, 10) -- above the box so it never covers the popups
    box.label:SetText("ProgressionToast")

    box:SetScript("OnDragStart", function()
        anchor:StartMoving()
        box.dragging = true
        -- preview where it will snap, like Edit Mode's red lines
        box:SetScript("OnUpdate", function()
            local _, _, guides = ns.Snap:Solve(box, Mover.source)
            if #guides > 0 then ns.Snap:ShowGuides(guides) else ns.Snap:HideGuides() end
        end)
    end)
    box:SetScript("OnDragStop", function()
        anchor:StopMovingOrSizing()
        box.dragging = false
        box:SetScript("OnUpdate", nil)
        ns.Snap:HideGuides()
        local point = ns.Toasts:ReadPosition()
        local dx, dy = ns.Snap:Solve(box, Mover.source)
        point[3], point[4] = point[3] + dx, point[4] + dy
        ns:SavePoint(point)
    end)
    box:SetScript("OnMouseDown", function() Mover:Select() end)
    box:SetScript("OnEnter", function() box.hover = true box.label:Show() end)
    box:SetScript("OnLeave", function() box.hover = false box.label:SetShown(box.look == "selected") end)

    grip = CreateFrame("Button", nil, box)
    grip:SetSize(16, 16)
    grip:SetPoint("BOTTOMRIGHT", -2, 2)
    grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    grip:SetScript("OnMouseDown", function() Mover:Select() StartResize() end)
    grip:SetScript("OnMouseUp", StopResize)
    grip:SetScript("OnHide", StopResize)
    box:SetScript("OnHide", function()
        if box.dragging then anchor:StopMovingOrSizing() box.dragging = false end
        box:SetScript("OnUpdate", nil)
        ns.Snap:HideGuides()
    end)
end

---------------------------------------------------------------------------
-- Dialog (settings next to the box, like Edit Mode's system dialog)
---------------------------------------------------------------------------
local function CreateDialog()
    dialog = CreateFrame("Frame", "ProgressionToastEditDialog", UIParent, "BackdropTemplate")
    dialog:SetSize(300, 360)
    dialog:SetFrameStrata("DIALOG")
    dialog:SetFrameLevel(box:GetFrameLevel() + 10)
    dialog:SetClampedToScreen(true)
    dialog:EnableMouse(true)
    dialog:SetMovable(true)
    dialog:RegisterForDrag("LeftButton")
    dialog:SetScript("OnDragStart", dialog.StartMoving)
    dialog:SetScript("OnDragStop", dialog.StopMovingOrSizing)
    dialog:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background", edgeFile = ns.Media.tooltipBorder,
        edgeSize = 16, insets = { left = 4, right = 4, top = 4, bottom = 4 },
    })
    dialog:SetBackdropColor(0.05, 0.05, 0.05, 0.92)
    dialog:SetBackdropBorderColor(0.6, 0.6, 0.6)
    dialog:Hide()

    local title = dialog:CreateFontString(nil, "ARTWORK", "GameFontHighlightLarge")
    title:SetPoint("TOP", 0, -14)
    title:SetText("ProgressionToast")
    local close = CreateFrame("Button", nil, dialog, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -2, -2)
    close:SetScript("OnClick", function() Mover:Deselect() end)

    local UI, r, x = ns.UI, dialogRefresh, 20
    UI.Header(dialog, "Style", x, -44)
    UI.Cycler(r, dialog, x, -62, 260, UI.StyleOptions,
        function() return ns.db.style end, function(v) ns:Set("style", v) end)
    UI.Slider(r, dialog, "Size", x, -96, MIN_SCALE, MAX_SCALE, SCALE_STEP, "%.2f",
        function() return ns.db.scale end, function(v) ns:Set("scale", v) end, 260)
    UI.Slider(r, dialog, "Most on screen at once", x, -146, 1, 6, 1, "%d",
        function() return ns.db.maxShown end, function(v) ns:Set("maxShown", v) end, 260)
    UI.Slider(r, dialog, "Time on screen", x, -196, 1, 10, 0.5, "%.1fs",
        function() return ns.db.duration end, function(v) ns:Set("duration", v) end, 260)
    local gl = dialog:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    gl:SetPoint("TOPLEFT", x, -246)
    gl:SetText("Stack")
    UI.Choice(r, dialog, x + 60, -242, 96, { { text = "Upward", value = "UP" }, { text = "Downward", value = "DOWN" } },
        function() return ns.db.growth end, function(v) ns:Set("growth", v) end)
    UI.Check(r, dialog, "Snap (hold Shift to place freely)", x - 4, -276,
        function() return ns.db.snap end, function(v) ns:Set("snap", v) end)
    UI.Button(dialog, "Reset position", x, -312, 125, function()
        local d = ns.DEFAULTS.point
        ns:SavePoint({ d[1], d[2], d[3], d[4] })
    end)
    UI.Button(dialog, "More options", x + 135, -312, 125, function() ns:OpenOptions() end)
end

function Mover:PlaceDialog()
    if not dialog then return end
    dialog:ClearAllPoints()
    local x = box:GetCenter()
    local onRight = x and (x * box:GetEffectiveScale() / UIParent:GetEffectiveScale()) < UIParent:GetWidth() / 2
    if onRight then dialog:SetPoint("LEFT", box, "RIGHT", 16, 0)
    else dialog:SetPoint("RIGHT", box, "LEFT", -16, 0) end
end

---------------------------------------------------------------------------
-- Public
---------------------------------------------------------------------------
function Mover:Show(source)
    if not box then CreateBox() CreateDialog() end
    self.active, self.source = true, source
    self:Resize()
    box.look = nil
    SetLook("highlight")
    box:Show()
    ns.Toasts:SetPreview(true)
end

function Mover:Hide()
    if not box then return end
    self.active, self.source = false, nil
    self:Deselect()
    box:Hide()
    if ns.Toasts.previewing then ns.Toasts:SetPreview(false) end
end

function Mover:Select()
    if not self.active then return end
    self.selected = true
    SetLook("selected")
    ns.UI.Refresh(dialogRefresh)
    self:PlaceDialog()
    dialog:Show()
end

function Mover:Deselect()
    self.selected = false
    if box and box:IsShown() then SetLook("highlight") end
    if dialog then dialog:Hide() end
end

function Mover:Toggle()
    if self.active then self:Hide() else self:Show("unlock") end
end

---------------------------------------------------------------------------
-- Wiring
---------------------------------------------------------------------------
ns:On("INIT", function()
    if EventRegistry and EventRegistry.RegisterCallback then
        EventRegistry:RegisterCallback("EditMode.Enter", function()
            if ns.db.editMode then Mover:Show("editmode") end
        end, Mover)
        EventRegistry:RegisterCallback("EditMode.Exit", function()
            if Mover.source == "editmode" then Mover:Hide() end
        end, Mover)
    end
    -- selecting a Blizzard system deselects ours, like Edit Mode does between systems
    if EditModeManagerFrame and EditModeManagerFrame.SelectSystem and hooksecurefunc then
        hooksecurefunc(EditModeManagerFrame, "SelectSystem", function() Mover:Deselect() end)
    end
    local ev = CreateFrame("Frame")
    ev:RegisterEvent("EDIT_MODE_LAYOUTS_UPDATED")
    ev:RegisterEvent("PLAYER_REGEN_DISABLED")
    ev:SetScript("OnEvent", function(_, event)
        if event == "EDIT_MODE_LAYOUTS_UPDATED" then
            ns.Toasts:ApplyPosition() -- the active layout may have changed
        elseif event == "PLAYER_REGEN_DISABLED" and Mover.source == "unlock" then
            Mover:Hide() -- don't leave the mover up in combat
        end
    end)
end)

ns:On("SETTINGS_CHANGED", function(key)
    if not Mover.active then return end
    if key == "style" or key == "maxShown" or key == "growth" or key == "scale" or key == "all" then
        Mover:Resize()
    end
    if Mover.selected then ns.UI.Refresh(dialogRefresh) end
end)

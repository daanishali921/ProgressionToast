-- Reputation window: a row exactly like Forever's Reputation window (character panel > Reputation):
-- faction name in white on the left, the window's own bar on the right in the standing colour,
-- with the standing written inside it. The bar is Blizzard's ColoredProgressBarTemplate, the same
-- template the window uses; if a client doesn't have it, the same atlases are drawn by hand.
local ADDON, ns = ...

local W, H = 310, 29
local BAR_W = 160

-- Bar built from Blizzard's own template when the client has it.
local function TemplateBar(parent)
    local ok, bar = pcall(CreateFrame, "Frame", nil, parent, "ColoredProgressBarTemplate")
    if ok and bar and type(bar.SetFillPercent) == "function" and type(bar.Fill) == "table"
        and type(bar.SetText) == "function" then
        return bar
    end
    if ok and bar and bar.Hide then bar:Hide() end
end

-- Same look from the template's atlases (or a plain status bar on clients without them).
local function HandBar(parent)
    local bar = CreateFrame("Frame", nil, parent)
    local hasAtlas = ns.AtlasInfo and ns.AtlasInfo("common-stat-bar-BG")
    local bg = bar:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    if hasAtlas then bg:SetAtlas("common-stat-bar-BG") else bg:SetColorTexture(0, 0, 0, 0.6) end
    local area = CreateFrame("Frame", nil, bar)
    area:SetPoint("TOPLEFT", 6, 0)
    area:SetPoint("BOTTOMRIGHT", -6, 0)
    bar.Fill = bar:CreateTexture(nil, "BORDER")
    bar.Fill:SetHeight(hasAtlas and 15 or 11)
    bar.Fill:SetPoint("LEFT", area, "LEFT")
    if hasAtlas then bar.Fill:SetAtlas("common-stat-bar-white") else bar.Fill:SetTexture(ns.Media.statusBar) end
    bar.Text = bar:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    bar.Text:SetPoint("LEFT") bar.Text:SetPoint("RIGHT")
    bar.areaWidth = BAR_W - 12
    function bar:SetFillPercent(p)
        p = math.min(1, math.max(0, p))
        self.Fill:SetShown(p > 0)
        self.Fill:SetWidth(math.max(0.01, p * self.areaWidth))
        if not hasAtlas then self.Fill:SetTexCoord(0, p, 0, 1) end
    end
    function bar:SetText(t) self.Text:SetText(t) end
    return bar
end

ns:RegisterStyle("repwindow", {
    name = "Reputation window",
    width = W, height = H, spacing = 2,
    groupFlat = true, -- quest turn-ins look like the window: header box, rows straight underneath

    Create = function(f)
        -- name, then the gain right after it; a name too long for the space is shortened, never the gain
        f.name = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        f.name:SetPoint("LEFT", 4, 0)
        f.name:SetJustifyH("LEFT")
        if f.name.SetWordWrap then f.name:SetWordWrap(false) end
        f.gain = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        f.gain:SetPoint("LEFT", f.name, "RIGHT", 4, 0)
        f.bar = TemplateBar(f) or HandBar(f)
        f.bar:SetSize(BAR_W, H)
        f.bar:SetPoint("RIGHT", -3, 0)
        -- a soft flash over the bar on each gain
        -- a short flash over the filled part only (never the empty track), gone within ~0.6 s
        f.flash = f.bar:CreateTexture(nil, "OVERLAY")
        f.flash:SetAllPoints(f.bar.Fill)
        f.flash:SetColorTexture(1, 1, 1, 1)
        f.flash:SetBlendMode("ADD")
        f.flash:SetAlpha(0)
    end,

    Update = function(f, d)
        f.gain:SetText(ns.GainText(d))
        f.name:SetText(d.name)
        local room = W - BAR_W - 3 - 8 - 4 - 4 - (f.gain:GetStringWidth() or 0)
        local full = (f.name.GetUnboundedStringWidth and f.name:GetUnboundedStringWidth()) or f.name:GetStringWidth() or 0
        f.name:SetWidth(math.max(20, math.min(full + 1, room)))
        if not d.max then
            f.bar:Hide() -- a faction (or header) we only know from chat: name only, like a header row
            return
        end
        f.bar:Show()
        local r, g, b
        if ns.IsRep(d) then
            r, g, b = ns.RepColor(d.reaction or 4)
            f.bar:SetText(ns.RepStanding(d.reaction))
        else
            local c = ns.IsCapped(d) and ns.Colors.cap or ns.Colors.bar
            r, g, b = c[1], c[2], c[3]
            f.bar:SetText(("%d / %d"):format(d.rank, d.max))
        end
        f.bar.Fill:SetVertexColor(r, g, b)
        f.bar:SetFillPercent((d.disp or d.rank) / d.max)
    end,

    Animate = function(f, d)
        if d.max then f.bar:SetFillPercent(math.min(1, d.disp / d.max)) end
        f.flash:SetAlpha(ns.Glow(d) * 0.15)
    end,
})

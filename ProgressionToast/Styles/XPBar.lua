-- G · Forever XP bar: Forever's slim XP bar frame, fills coloured by skill type,
-- a small text line above and the gold tick riding the fill.
local ADDON, ns = ...

local PATH, TW, TH = ns.Paths.xpBar, 1024, 256
local W, BAR_H = 220, 9
local ROWS = { tan = 32, purple = 47, red = 62, blue = 77, green = 92, teal = 107,
               green2 = 122, orange = 137, red2 = 152, gold = 167, navy = 182 }
local BY_CAT = { weapon = "red", profession = "gold", secondary = "blue", other = "teal" }

ns:RegisterStyle("xpbar", {
    name = "Forever XP bar",
    width = W, height = 24, spacing = 6,

    Create = function(f)
        f.name = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        f.name:SetPoint("TOPLEFT", 2, 0)
        f.value = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        f.value:SetPoint("TOPRIGHT", -2, 0)

        local bar = CreateFrame("Frame", nil, f)
        bar:SetSize(W, BAR_H)
        bar:SetPoint("TOPLEFT", 0, -14)
        f.track = bar:CreateTexture(nil, "BACKGROUND")
        f.track:SetAllPoints()
        f.track:SetTexture(PATH)
        f.track:SetTexCoord(0, 1022 / TW, 2 / TH, 13 / TH)

        f.fill = bar:CreateTexture(nil, "ARTWORK")
        f.fill:SetPoint("LEFT", 1, 0)
        f.fill:SetSize(W - 2, BAR_H)
        f.fill:SetTexture(PATH)

        f.frame = bar:CreateTexture(nil, "OVERLAY")
        f.frame:SetTexture(PATH)
        f.frame:SetTexCoord(0, 1022 / TW, 15 / TH, 30 / TH)
        f.frame:SetSize(W + 2, BAR_H * 15 / 11)
        f.frame:SetPoint("CENTER")

        f.tick = bar:CreateTexture(nil, "OVERLAY", nil, 2)
        f.tick:SetTexture(PATH)
        f.tick:SetTexCoord(0, 14 / TW, 195 / TH, 211 / TH)
        f.tick:SetSize(11, 13)
        f.bar = bar
    end,

    Update = function(f, d)
        f.name:SetText(d.name .. " " .. ns.GainText(d))
        if ns.IsRep(d) then
            local r, g, b = ns.RepColor(d.reaction or 4)
            local standing = (not ns.IsCapped(d) and not d.newStanding and d.max) and (" " .. ns.RepStanding(d.reaction)) or ""
            f.value:SetText(("|cffd8d8d8%s|r|cff%02x%02x%02x%s|r"):format(ns.ValueText(d), r * 255, g * 255, b * 255, standing))
            f.row = ROWS[ns.RepFillRow(d.reaction)]
        elseif ns.IsCapped(d) then
            f.value:SetText("|cffff8000" .. ns.ValueText(d) .. " · capped|r")
            f.row = ROWS.orange
        else
            f.value:SetText("|cffd8d8d8" .. ns.ValueText(d) .. "|r")
            f.row = ROWS[BY_CAT[d.cat] or "teal"]
        end
    end,

    Animate = function(f, d)
        local pct = d.max and math.min(1, d.disp / d.max) or 1
        if pct <= 0 then f.fill:Hide() else
            f.fill:Show()
            f.fill:SetWidth((W - 2) * pct)
            f.fill:SetTexCoord(2 / TW, (2 + 1018 * pct) / TW, f.row / TH, (f.row + 11) / TH)
        end
        f.tick:ClearAllPoints()
        f.tick:SetPoint("TOP", f.bar, "TOPLEFT", 1 + (W - 2) * pct, 4)
        f.tick:SetAlpha(0.8 + 0.2 * ns.Glow(d, 0.8))
    end,
})

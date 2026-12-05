-- D · Skill bar: the bar from the character Skills tab, info on the bar, no icon.
local ADDON, ns = ...
local M = ns.Media

local W, H = 200, 12

ns:RegisterStyle("skillbar", {
    name = "Skill bar",
    width = W, height = H, spacing = 16, -- the border art reaches ~5 units past the bar

    Create = function(f)
        f.bar = ns.MakeBar(f, M.skillBar, W, H)
        f.bar:SetAllPoints()
        -- border texture is 256x32 with the opening at x 7-249, y 11-20
        local border = f.bar:CreateTexture(nil, "OVERLAY")
        border:SetTexture(M.skillBorder)
        border:SetPoint("TOPLEFT", -6, 15)
        border:SetPoint("BOTTOMRIGHT", 6, -16)

        f.spark = ns.MakeSpark(f.bar, 16, 24)
        local over = CreateFrame("Frame", nil, f.bar)
        over:SetAllPoints()
        over:SetFrameLevel(f.bar:GetFrameLevel() + 2)
        f.name = over:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        f.name:SetPoint("LEFT", 5, 0)
        f.value = over:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        f.value:SetPoint("RIGHT", -5, 0)
    end,

    Update = function(f, d)
        f.name:SetText(d.name .. " " .. ns.GainText(d))
        f.value:SetText(ns.ValueText(d))
        ns.SetBarRange(f.bar, d)
        if not d.max then f.bar:Show() f.bar:SetMinMaxValues(0, 1) f.bar:SetValue(1) end
        ns.SetBarColor(f.bar, d, ns.Colors.skillBar)
    end,

    Animate = function(f, d)
        if d.max then
            f.bar:SetValue(d.disp)
            ns.PlaceSpark(f.spark, f.bar, d)
        end
    end,
})

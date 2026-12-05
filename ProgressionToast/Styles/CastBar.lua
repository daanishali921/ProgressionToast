-- E · Cast bar: slim bar in the small cast-bar frame, centred text, cast-complete flash.
local ADDON, ns = ...
local M = ns.Media

local W, H = 150, 10

ns:RegisterStyle("castbar", {
    name = "Cast bar",
    width = W, height = H, spacing = 10,

    Create = function(f)
        f.bar = ns.MakeBar(f, M.statusBar, W, H)
        f.bar:SetAllPoints()
        -- border/flash textures are 256x64; at 197x49 their opening fits a 150x10 bar
        local border = f.bar:CreateTexture(nil, "OVERLAY")
        border:SetTexture(M.castBorder)
        border:SetSize(197, 49)
        border:SetPoint("CENTER")
        f.flash = f.bar:CreateTexture(nil, "OVERLAY", nil, 2)
        f.flash:SetTexture(M.castFlash)
        f.flash:SetBlendMode("ADD")
        f.flash:SetSize(197, 49)
        f.flash:SetPoint("CENTER")
        f.flash:SetAlpha(0)

        f.spark = ns.MakeSpark(f.bar, 16, 20)
        local over = CreateFrame("Frame", nil, f.bar)
        over:SetAllPoints()
        over:SetFrameLevel(f.bar:GetFrameLevel() + 2)
        f.text = over:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        f.text:SetPoint("CENTER", 0, 1)
    end,

    Update = function(f, d)
        f.text:SetText(d.name .. " " .. ns.GainText(d) .. "  " .. ns.ValueText(d))
        ns.SetBarRange(f.bar, d)
        if not d.max then f.bar:Show() f.bar:SetMinMaxValues(0, 1) f.bar:SetValue(1) end
        ns.SetBarColor(f.bar, d)
    end,

    Animate = function(f, d)
        f.flash:SetAlpha(ns.Glow(d) * 0.9)
        if d.max then
            f.bar:SetValue(d.disp)
            ns.PlaceSpark(f.spark, f.bar, d)
        end
    end,
})

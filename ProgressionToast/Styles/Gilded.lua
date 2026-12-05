-- H · Gilded: gold-swirl fill over the dark ten-segment track, with a gem at the right
-- end (silver while levelling, gold at the cap; pulses on each gain). Art: Professions12.
local ADDON, ns = ...

local PATH, TW, TH = ns.Paths.professions12, 512, 256
local W, H, GEM = 210, 22, 18

ns:RegisterStyle("gilded", {
    name = "Gilded",
    width = W, height = H, spacing = 6,

    Create = function(f)
        f.track = f:CreateTexture(nil, "BACKGROUND")
        f.track:SetAllPoints()
        f.track:SetTexture(PATH)
        f.track:SetTexCoord(0, 374 / TW, 54 / TH, 108 / TH)

        f.fill = f:CreateTexture(nil, "ARTWORK")
        f.fill:SetPoint("TOPLEFT") f.fill:SetPoint("BOTTOMLEFT")
        f.fill:SetTexture(PATH)

        f.gem = f:CreateTexture(nil, "OVERLAY", nil, 2)
        f.gem:SetTexture(PATH)
        f.gem:SetSize(GEM, GEM)

        f.text = f:CreateFontString(nil, "OVERLAY", ns.Font("GameFontHighlightSmallOutline", "GameFontHighlightSmall"))
        f.text:SetPoint("LEFT", 8, 0)
    end,

    Update = function(f, d)
        local capped = ns.IsCapped(d)
        f.text:SetText(d.name .. " " .. ns.GainText(d) .. "  " .. ((capped and not ns.IsRep(d)) and "|cffffb040" or "|cffe6e6e6") .. ns.ValueText(d) .. "|r")
        if capped then f.gem:SetTexCoord(435 / TW, 468 / TW, 9 / TH, 42 / TH)
        else f.gem:SetTexCoord(385 / TW, 415 / TW, 11 / TH, 41 / TH) end
    end,

    Animate = function(f, d)
        local pct = d.max and math.min(1, d.disp / d.max) or 1
        if pct <= 0 then f.fill:Hide() else
            f.fill:Show()
            f.fill:SetWidth(W * pct)
            f.fill:SetTexCoord(0, 374 * pct / TW, 0, 54 / TH)
        end
        local glow = ns.Glow(d, 0.8)
        local size = GEM * (1 + 0.35 * glow)
        f.gem:SetSize(size, size)
        f.gem:ClearAllPoints()
        f.gem:SetPoint("CENTER", f, "RIGHT", -GEM / 2 - 2, 0) -- fixed at the end so it never covers the text
    end,
})

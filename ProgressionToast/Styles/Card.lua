-- I · Profession card: a slim banner from the profession's card art in the Professions
-- window, icon in the window's slot frame, name, rank and a mini profession bar.
local ADDON, ns = ...

local W, H = 300, 46
local CROP = { 0, 677 / 1024, 190 / 1024, 294 / 1024 } -- band through the card illustration

ns:RegisterStyle("card", {
    name = "Profession card",
    width = W, height = H, spacing = 6,

    Create = function(f)
        f.art = f:CreateTexture(nil, "BACKGROUND", nil, 0)
        f.art:SetAllPoints()
        f.shade = f:CreateTexture(nil, "BACKGROUND", nil, 1)
        f.shade:SetAllPoints()
        ns.Gradient(f.shade, "HORIZONTAL", 0, 0, 0, 0.55, 0.15)
        ns.Outline(f, 0, 0, 0, 0.9, 0)
        ns.Outline(f, 0.59, 0.47, 0.27, 0.35, 1)

        f.icon = f:CreateTexture(nil, "ARTWORK")
        f.icon:SetSize(30, 30)
        f.icon:SetPoint("TOPLEFT", 8, -8)
        f.slot = f:CreateTexture(nil, "OVERLAY")
        f.slot:SetSize(34, 34)
        f.slot:SetPoint("CENTER", f.icon)
        ns.SetArt(f.slot, "Professions-Slot-Frame", ns.Paths.professions,
            0.19775390625, 0.21728515625, 0.80224609375, 0.82177734375)

        f.name = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        f.name:SetPoint("TOPLEFT", 46, -7)
        f.value = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        f.value:SetPoint("TOPRIGHT", -10, -8)

        f.bar = ns.MakeProfBar(f, 248, 16)
        f.bar:SetPoint("TOPLEFT", 44, -24)
    end,

    Update = function(f, d)
        local kit = ns.KitForData(d)
        f.art:SetTexture(ns.Paths.cardArt .. (kit or ""))
        f.art:SetTexCoord(CROP[1], CROP[2], CROP[3], CROP[4])
        f.icon:SetTexture(d.icon)
        f.name:SetText(d.name .. " " .. ns.GainText(d))
        if ns.IsRep(d) then
            local r, g, b = ns.RepColor(d.reaction or 4)
            local standing = (not ns.IsCapped(d) and not d.newStanding and d.max) and (" · " .. ns.RepStanding(d.reaction)) or ""
            f.value:SetText(("|cffd8d8d8%s|r|cff%02x%02x%02x%s|r"):format(ns.ValueText(d), r * 255, g * 255, b * 255, standing))
        elseif ns.IsCapped(d) then
            f.value:SetText("|cffff8000" .. ns.ValueText(d) .. " · train next rank|r")
        else
            f.value:SetText("|cffd8d8d8" .. ns.ValueText(d) .. "|r")
        end
        ns.ProfBarSetKit(f.bar, kit, ns.IsRep(d) and ns.RepFill(d.reaction) or nil)
    end,

    Animate = function(f, d)
        ns.ProfBarUpdate(f.bar, d.max and d.disp / d.max or 1, ns.Glow(d, 0.8), ns.IsCapped(d))
    end,
})

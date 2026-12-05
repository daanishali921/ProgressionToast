-- F · Profession bar: the rank bar from Forever's Professions window, with the
-- profession's own animated fill and edge flare. Weapons and others use default blue.
local ADDON, ns = ...

local W, H = 260, 20

ns:RegisterStyle("profbar", {
    name = "Profession bar",
    width = W, height = H, spacing = 6,

    Create = function(f)
        f.bar = ns.MakeProfBar(f, W, H)
        f.bar:SetAllPoints()
        local over = CreateFrame("Frame", nil, f)
        over:SetAllPoints()
        over:SetFrameLevel(f.bar:GetFrameLevel() + 2)
        f.text = over:CreateFontString(nil, "OVERLAY", ns.Font("GameFontHighlightSmallOutline", "NumberFontNormalSmall"))
        f.text:SetPoint("CENTER", 0, -1)
    end,

    Update = function(f, d)
        ns.ProfBarSetKit(f.bar, ns.KitForData(d), ns.IsRep(d) and ns.RepFill(d.reaction) or nil)
        f.text:SetText(d.name .. " " .. ns.GainText(d) .. "  " .. ns.ValueText(d))
    end,

    Animate = function(f, d)
        ns.ProfBarUpdate(f.bar, d.max and d.disp / d.max or 1, ns.Glow(d, 0.8), ns.IsCapped(d))
    end,
})

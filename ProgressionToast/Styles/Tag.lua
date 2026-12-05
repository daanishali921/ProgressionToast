-- C · Icon tag: action-slot icon with the gain on it; name and rank beside it.
local ADDON, ns = ...

ns:RegisterStyle("tag", {
    name = "Icon tag",
    width = 130, height = 32, spacing = 6,

    Create = function(f)
        f.icon = f:CreateTexture(nil, "ARTWORK")
        f.icon:SetSize(30, 30)
        f.icon:SetPoint("TOPLEFT")
        f.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
        local slot = f:CreateTexture(nil, "OVERLAY")
        slot:SetTexture(ns.Media.slot)
        slot:SetPoint("TOPLEFT", f.icon, -8, 8)
        slot:SetPoint("BOTTOMRIGHT", f.icon, 8, -8)

        f.gain = f:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
        f.gain:SetPoint("BOTTOMRIGHT", f.icon, "BOTTOMRIGHT", -1, 1)
        f.gain:SetTextColor(0.13, 1, 0.13)

        f.name = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        f.name:SetPoint("TOPLEFT", f.icon, "TOPRIGHT", 8, -3)
        f.value = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        f.value:SetPoint("TOPLEFT", f.name, "BOTTOMLEFT", 0, -3)
        f.value:SetTextColor(0.81, 0.81, 0.81)

        f.bar = ns.MakeBar(f, ns.Media.statusBar, 44, 2)
        f.bar:SetPoint("LEFT", f.value, "RIGHT", 6, 0)
    end,

    Update = function(f, d)
        f.icon:SetTexture(d.icon)
        f.gain:SetText("+" .. d.gain)
        f.name:SetText(d.name)
        f.value:SetText(ns.ValueText(d))
        if ns.IsRep(d) then f.value:SetTextColor(ns.RepColor(d.reaction or 4))
        elseif ns.IsCapped(d) then f.value:SetTextColor(1, 0.5, 0) else f.value:SetTextColor(0.81, 0.81, 0.81) end
        ns.SetBarRange(f.bar, d)
        ns.SetBarColor(f.bar, d)
    end,

    Animate = function(f, d)
        if d.max then f.bar:SetValue(d.disp) end
    end,
})

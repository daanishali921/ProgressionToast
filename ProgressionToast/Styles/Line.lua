-- A · Line: small icon, one line of text, hairline progress. No background.
local ADDON, ns = ...

local ICON, PAD, MIN_BAR = 16, 6, 90

ns:RegisterStyle("line", {
    name = "Line",
    width = 200, height = 20, spacing = 3,

    Create = function(f)
        f.iconBg = f:CreateTexture(nil, "BACKGROUND")
        f.iconBg:SetColorTexture(0, 0, 0, 1)
        f.iconBg:SetSize(ICON + 2, ICON + 2)
        f.iconBg:SetPoint("TOPLEFT", -1, -1)
        f.icon = f:CreateTexture(nil, "ARTWORK")
        f.icon:SetSize(ICON, ICON)
        f.icon:SetPoint("TOPLEFT", 0, -2)
        f.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
        f.iconBg:SetPoint("TOPLEFT", f.icon, -1, 1)

        f.text = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        f.text:SetPoint("TOPLEFT", f.icon, "TOPRIGHT", PAD, 0)
        f.value = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        f.value:SetPoint("BOTTOMLEFT", f.text, "BOTTOMRIGHT", PAD, 1)
        f.value:SetTextColor(0.81, 0.81, 0.81)

        f.bar = ns.MakeBar(f, ns.Media.statusBar, MIN_BAR, 2)
        f.bar:SetPoint("TOPLEFT", f.icon, "BOTTOMRIGHT", PAD, 0)
    end,

    Update = function(f, d)
        f.icon:SetTexture(d.icon)
        f.text:SetText(d.name .. " " .. ns.GainText(d))
        if ns.IsRep(d) then
            local standing = (not ns.IsCapped(d) and not d.newStanding and d.max) and (" · " .. ns.RepStanding(d.reaction)) or ""
            f.value:SetText(ns.ValueText(d) .. standing)
            f.value:SetTextColor(ns.RepColor(d.reaction or 4))
        else
            f.value:SetText(ns.ValueText(d) .. (ns.IsCapped(d) and " · capped" or ""))
            if ns.IsCapped(d) then f.value:SetTextColor(1, 0.5, 0) else f.value:SetTextColor(0.81, 0.81, 0.81) end
        end
        local textW = f.text:GetStringWidth() + PAD + f.value:GetStringWidth()
        local barW = math.max(MIN_BAR, textW)
        f.bar:SetWidth(barW)
        f:SetWidth(ICON + PAD + barW)
        ns.SetBarRange(f.bar, d)
        ns.SetBarColor(f.bar, d)
    end,

    Animate = function(f, d)
        if d.max then f.bar:SetValue(d.disp) end
    end,
})

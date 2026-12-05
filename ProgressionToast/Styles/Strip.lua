-- B · Soft strip: icon + text on a dark band that fades out at both ends.
local ADDON, ns = ...

local W, H, EDGE, INSET = 230, 24, 32, 26

ns:RegisterStyle("strip", {
    name = "Soft strip",
    width = W, height = H, spacing = 3,

    Create = function(f)
        local l = f:CreateTexture(nil, "BACKGROUND")
        l:SetPoint("TOPLEFT") l:SetPoint("BOTTOMLEFT") l:SetWidth(EDGE)
        ns.Gradient(l, "HORIZONTAL", 0, 0, 0, 0, 0.62)
        local r = f:CreateTexture(nil, "BACKGROUND")
        r:SetPoint("TOPRIGHT") r:SetPoint("BOTTOMRIGHT") r:SetWidth(EDGE)
        ns.Gradient(r, "HORIZONTAL", 0, 0, 0, 0.62, 0)
        local m = f:CreateTexture(nil, "BACKGROUND")
        m:SetPoint("TOPLEFT", l, "TOPRIGHT") m:SetPoint("BOTTOMRIGHT", r, "BOTTOMLEFT")
        m:SetColorTexture(0, 0, 0, 0.62)

        f.icon = f:CreateTexture(nil, "ARTWORK")
        f.icon:SetSize(18, 18)
        f.icon:SetPoint("LEFT", INSET, 0)
        f.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
        f.text = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        f.text:SetPoint("LEFT", f.icon, "RIGHT", 6, 1)
        f.value = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        f.value:SetPoint("RIGHT", -INSET, 1)

        f.bar = ns.MakeBar(f, ns.Media.statusBar, W - INSET * 2 - 24, 2)
        f.bar:SetPoint("BOTTOMLEFT", INSET + 24, 2)
    end,

    Update = function(f, d)
        f.icon:SetTexture(d.icon)
        f.text:SetText(d.name .. " " .. ns.GainText(d))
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

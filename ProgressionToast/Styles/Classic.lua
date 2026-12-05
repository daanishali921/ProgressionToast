-- Classic: the original gold-bordered box with icon, title, name and bar.
local ADDON, ns = ...
local M = ns.Media

local TITLES = {
    reputation = "Reputation Increased",
    weapon = "Weapon Skill Increased",
    profession = "Profession Skill Increased",
    secondary = "Skill Increased",
    other = "Skill Increased",
}

ns:RegisterStyle("classic", {
    name = "Classic box",
    width = 300, height = 62, spacing = 6,

    Create = function(f)
        local bg = CreateFrame("Frame", nil, f, "BackdropTemplate")
        bg:SetAllPoints()
        bg:SetBackdrop({
            bgFile = M.dialogBgDark, edgeFile = M.tooltipBorder,
            edgeSize = 16, insets = { left = 4, right = 4, top = 4, bottom = 4 },
        })
        bg:SetBackdropColor(0, 0, 0, 0.9)
        bg:SetBackdropBorderColor(1, 0.82, 0)
        bg:SetFrameLevel(f:GetFrameLevel())

        f.icon = bg:CreateTexture(nil, "ARTWORK")
        f.icon:SetSize(40, 40)
        f.icon:SetPoint("LEFT", 11, 0)
        f.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
        local slot = bg:CreateTexture(nil, "OVERLAY")
        slot:SetTexture(M.slot)
        slot:SetPoint("TOPLEFT", f.icon, -11, 11)
        slot:SetPoint("BOTTOMRIGHT", f.icon, 11, -11)

        f.title = bg:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        f.title:SetPoint("TOPLEFT", f.icon, "TOPRIGHT", 10, 1)
        f.title:SetPoint("RIGHT", -12, 0)
        f.title:SetJustifyH("LEFT")
        f.name = bg:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        f.name:SetPoint("TOPLEFT", f.title, "BOTTOMLEFT", 0, -3)
        f.value = bg:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        f.value:SetPoint("RIGHT", -12, 0)
        f.value:SetPoint("TOP", f.name, "TOP", 0, 0)

        f.bar = ns.MakeBar(bg, M.statusBar, 227, 9)
        f.bar:SetPoint("BOTTOMLEFT", f.icon, "BOTTOMRIGHT", 10, 1)
        local edge = CreateFrame("Frame", nil, f.bar, "BackdropTemplate")
        edge:SetPoint("TOPLEFT", -2, 2)
        edge:SetPoint("BOTTOMRIGHT", 2, -2)
        edge:SetBackdrop({ edgeFile = M.tooltipBorder, edgeSize = 8 })
        edge:SetBackdropBorderColor(0.6, 0.6, 0.6)
    end,

    Update = function(f, d)
        f.icon:SetTexture(d.icon)
        f.name:SetText(d.name .. "  " .. ns.GainText(d))
        if ns.IsRep(d) then
            local r, g, b = ns.RepColor(d.reaction or 4)
            local standing = ("|cff%02x%02x%02x%s|r"):format(r * 255, g * 255, b * 255, ns.RepStanding(d.newStanding or d.reaction))
            f.title:SetText((d.gain < 0 and "Reputation Decreased" or (d.newStanding and "Now" or TITLES.reputation)) .. " · " .. standing)
        elseif ns.IsCapped(d) then
            f.title:SetText("|cffff8000" .. ns.CapText(d) .. "|r")
        else
            f.title:SetText(TITLES[d.cat] or TITLES.other)
        end
        f.value:SetText(ns.ValueText(d))
        ns.SetBarRange(f.bar, d)
        ns.SetBarColor(f.bar, d)
    end,

    Animate = function(f, d)
        if d.max then f.bar:SetValue(d.disp) end
    end,
})

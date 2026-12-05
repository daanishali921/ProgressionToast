-- Shared building blocks for the Forever-art styles (profession bar, art lookups).
local ADDON, ns = ...

ns.Paths = {
    professions   = "Interface\\Professions\\Professions",      -- 2048x2048 sheet
    professions12 = "Interface\\Professions\\Professions12",    -- 512x256: gold-swirl bars + gems
    xpBar         = "Interface\\HUD\\UIExperienceBarCamelot",   -- 1024x256: Forever XP bar pieces
    cardArt       = "Interface\\Professions\\ProfessionBackgroundArt",
}

-- Profession "kit" names used by Blizzard's per-profession art (Skillbar_Fill_Flipbook_<kit>, card art, ...)
ns.ProfessionKit = {
    [171] = "Alchemy", [164] = "Blacksmithing", [185] = "Cooking", [333] = "Enchanting",
    [202] = "Engineering", [356] = "Fishing", [182] = "Herbalism", [165] = "Leatherworking",
    [186] = "Mining", [393] = "Skinning", [197] = "Tailoring",
}
function ns.KitFor(id) return id and ns.ProfessionKit[id] end
-- Kit for popup data; reputations never use profession art (faction IDs can match skill IDs).
function ns.KitForData(d) if d.kind == "rep" then return nil end return ns.KitFor(d.id) end

-- Forever's reputation fills (rows of the XP bar sheet), as a static profession-bar fill.
local XP_ROWS = { red = 62, orange = 137, gold = 167, green = 92 }
function ns.RepFill(reaction)
    local row = XP_ROWS[ns.RepFillRow(reaction)]
    return { file = ns.Paths.xpBar, leftTexCoord = 2 / 1024, rightTexCoord = 1020 / 1024,
             topTexCoord = row / 256, bottomTexCoord = (row + 11) / 256, width = 1018, height = 34, static = true }
end

function ns.AtlasInfo(name)
    if C_Texture and C_Texture.GetAtlasInfo then
        local ok, info = pcall(C_Texture.GetAtlasInfo, name)
        if ok and info then return info end
    end
end

-- Use a named atlas when the client has it, else the file + texcoords we measured.
function ns.SetArt(tex, atlas, path, l, r, t, b)
    if atlas and ns.AtlasInfo(atlas) then
        tex:SetAtlas(atlas)
    else
        tex:SetTexture(path)
        if l then tex:SetTexCoord(l, r, t, b) end
    end
end

-- Pixel rect -> texcoords
function ns.Px(path, w, h, x1, y1, x2, y2)
    return path, x1 / w, x2 / w, y1 / h, y2 / h
end

---------------------------------------------------------------------------
-- Profession bar: the rank bar from the Professions window, at any size.
--   local bar = ns.MakeProfBar(parent, w, h)
--   ns.ProfBarSetKit(bar, kit)                 -- kit = "Mining" etc, nil = default blue
--   ns.ProfBarUpdate(bar, pct, glow, capped)   -- every frame
---------------------------------------------------------------------------
local P = ns.Paths
local FALLBACK_FILL = { file = P.professions, leftTexCoord = 0.2333984375, rightTexCoord = 0.6630859375,
                        topTexCoord = 0.193359375, bottomTexCoord = 0.20947265625, width = 880, height = 33 }

function ns.MakeProfBar(parent, W, H)
    local sx, sy = W / 451, H / 29
    local b = CreateFrame("Frame", nil, parent)
    b:SetSize(W, H)
    b.fw, b.fh = 441 * sx, 18 * sy

    b.bg = b:CreateTexture(nil, "ARTWORK", nil, 1)
    b.bg:SetAllPoints()
    ns.SetArt(b.bg, "Professions-skillbar-bg", P.professions, 0.6640625, 0.88427734375, 0.193359375, 0.20751953125)

    b.fill = b:CreateTexture(nil, "ARTWORK", nil, 2)
    b.fill:SetPoint("TOPLEFT", 5 * sx, -3 * sy)
    b.fill:SetSize(b.fw, b.fh)

    b.flare = b:CreateTexture(nil, "ARTWORK", nil, 3)
    b.flare:SetBlendMode("ADD")
    b.flare:SetSize(53 * sx, 33 * sy)
    b.flare:SetPoint("RIGHT", b.fill, "RIGHT", 0, 0)

    b.border = b:CreateTexture(nil, "ARTWORK", nil, 4)
    b.border:SetAllPoints()
    ns.SetArt(b.border, "Professions-skillbar-frame", P.professions, 0.2333984375, 0.45361328125, 0.28662109375, 0.30078125)

    ns.ProfBarSetKit(b, nil)
    return b
end

function ns.ProfBarSetKit(b, kit, staticFill)
    local key = staticFill and ("static:" .. staticFill.topTexCoord) or kit
    if b.kit == key and b.fillInfo then return end
    b.kit = key
    if staticFill then
        b.fillInfo, b.cols, b.rows, b.hasFlare = staticFill, 1, 1, false
        b.fill:SetTexture(staticFill.file)
        b.flare:Hide()
        return
    end
    local info = kit and ns.AtlasInfo("Skillbar_Fill_Flipbook_" .. kit)
        or ns.AtlasInfo("Skillbar_Fill_Flipbook_DefaultBlue") or FALLBACK_FILL
    b.fillInfo = info
    b.cols = 2
    b.rows = math.max(1, math.floor((info.height or 33) / 34 + 0.5))
    b.fill:SetTexture(info.file)

    local flare = kit and ns.AtlasInfo("Skillbar_Flare_" .. kit)
    if flare then
        b.flare:SetAtlas("Skillbar_Flare_" .. kit)
        b.hasFlare = true
    else
        b.hasFlare = false
        b.flare:Hide()
    end
end

-- Reveals the animated fill up to pct (the art stays put, like the game's mask).
function ns.ProfBarUpdate(b, pct, glow, capped)
    if pct <= 0 then b.fill:Hide() b.flare:Hide() return end
    pct = math.min(1, pct)
    local info = b.fillInfo
    local n = b.cols * b.rows
    local frame = math.floor((GetTime() % 2) / 2 * n) % n -- 2s loop, like the game
    local col, row = frame % b.cols, math.floor(frame / b.cols)
    local cw = (info.rightTexCoord - info.leftTexCoord) / b.cols
    local rh = (info.bottomTexCoord - info.topTexCoord) / b.rows
    local l, t = info.leftTexCoord + col * cw, info.topTexCoord + row * rh
    b.fill:SetTexCoord(l, l + cw * pct, t, t + rh)
    b.fill:SetWidth(b.fw * pct)
    b.fill:Show()
    if b.hasFlare then
        b.flare:Show()
        b.flare:SetAlpha(capped and (glow or 0) or math.min(1, 0.75 + (glow or 0)))
    end
end

-- Thin outline made of four textures (inset = how far inside the frame edge).
function ns.Outline(frame, r, g, b, a, inset, layer, sub)
    inset = inset or 0
    local t = {}
    for i = 1, 4 do
        t[i] = frame:CreateTexture(nil, layer or "BORDER", nil, sub or 0)
        t[i]:SetColorTexture(r, g, b, a)
    end
    t[1]:SetPoint("TOPLEFT", inset, -inset) t[1]:SetPoint("TOPRIGHT", -inset, -inset) t[1]:SetHeight(1)
    t[2]:SetPoint("BOTTOMLEFT", inset, inset) t[2]:SetPoint("BOTTOMRIGHT", -inset, inset) t[2]:SetHeight(1)
    t[3]:SetPoint("TOPLEFT", inset, -inset) t[3]:SetPoint("BOTTOMLEFT", inset, inset) t[3]:SetWidth(1)
    t[4]:SetPoint("TOPRIGHT", -inset, -inset) t[4]:SetPoint("BOTTOMRIGHT", -inset, inset) t[4]:SetWidth(1)
    return t
end

-- First font object that exists (newer clients have outlined number fonts).
function ns.Font(...)
    for i = 1, select("#", ...) do
        local name = select(i, ...)
        if _G[name] then return name end
    end
    return "GameFontHighlightSmall"
end

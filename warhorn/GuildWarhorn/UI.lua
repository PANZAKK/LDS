-- Guild Warhorn — interface
-- Papier, encre et une couleur d'accent au choix ; titres en New Rocker, repères en Space Mono,
-- texte en Inter. Tout se repeint quand l'utilisateur change l'apparence (onglet Apparence).

local GW = _G.GuildWarhorn
local L = GW.L
local MEDIA = GW.MEDIA

------------------------------------------------------------------------
-- Thèmes et couleurs
------------------------------------------------------------------------
local PALETTES = {
    papier = { bg = { .925, .918, .902 }, panel = { .886, .875, .855 }, ink = { .07, .07, .07 },
               muted = { .37, .35, .33 }, line = { .07, .07, .07, .22 }, input = { 1, 1, 1, .55 }, grain = .10 },
    nuit   = { bg = { .031, .027, .029 }, panel = { .086, .031, .042 }, ink = { .965, .955, .955 },
               muted = { .62, .58, .59 }, line = { .36, .05, .09, 1 }, input = { 0, 0, 0, .55 }, grain = 0 },
}
-- Couleurs d'accent : chaque joueur choisit celle de sa guilde.
local ACCENTS = {
    rouge    = { .784, .063, .180 },
    bordeaux = { .560, .035, .110 },
    or_      = { .700, .490, .080 },
    vert     = { .110, .500, .250 },
    bleu     = { .110, .330, .720 },
    violet   = { .430, .190, .680 },
}
local ACCENT_ORDER = {
    { "rouge", "Rouge" }, { "bordeaux", "Bordeaux" }, { "or_", "Or" },
    { "vert", "Vert" }, { "bleu", "Bleu" }, { "violet", "Violet" },
}
GW.PALETTES, GW.ACCENTS = PALETTES, ACCENTS

local function Look() return GuildWarhornDB.settings.look end
local function Alerts() return GuildWarhornDB.settings.alerts end

-- dark = section toujours sombre (le classement).
-- En mode transparent peu opaque, le texte passe en clair (avec ombre) pour rester lisible sur le jeu.
local function Pal(dark)
    local lk = Look()
    local light = lk.transparent and (lk.transAlpha or 1) < .6
    local p = (dark or lk.theme == "nuit" or light) and PALETTES.nuit or PALETTES.papier
    local a = ACCENTS[lk.accent] or ACCENTS.rouge
    p.accent = a
    if p == PALETTES.nuit and p._acc ~= lk.accent then
        -- En thème sombre, panneaux et filets prennent une pointe de la couleur d'accent.
        p._acc = lk.accent
        p.panel = { .031 + a[1] * .07, .027 + a[2] * .07, .029 + a[3] * .07 }
        p.line = { a[1] * .46, a[2] * .46, a[3] * .46, 1 }
    end
    return p
end

-- Opacité appliquée aux fonds (fond de page, panneaux, champs).
local function BgAlpha(role)
    local lk = Look()
    if not lk.transparent then return 1 end
    local a = lk.transAlpha or .35
    if role == "panel" or role == "input" then return math.min(1, a + .2) end
    return a
end
GW.Pal = Pal

local function hex(c) return string.format("ff%02x%02x%02x", math.floor(c[1] * 255 + .5), math.floor(c[2] * 255 + .5), math.floor(c[3] * 255 + .5)) end
function GW:AccentHex()
    if not GuildWarhornDB then return GW.HEX end
    return hex(Pal().accent)
end

------------------------------------------------------------------------
-- Registre de peinture : chaque élément sait se repeindre.
------------------------------------------------------------------------
local skins = {}
local function Skin(fn) table.insert(skins, fn); fn() end

function GW:Repaint()
    for _, fn in ipairs(skins) do fn() end
    if GW.ApplyWindowLook then GW:ApplyWindowLook() end
    if GW.Refresh then GW:Refresh() end
end

------------------------------------------------------------------------
-- Polices
------------------------------------------------------------------------
local FONTS = {
    disp = MEDIA .. "NewRocker.ttf",
    pirata = MEDIA .. "PirataOne-Regular.ttf",
    mono = MEDIA .. "SpaceMono-Bold.ttf",
    body = MEDIA .. "Inter-Regular.ttf",
    bold = MEDIA .. "Inter-SemiBold.ttf",
}

-- Au tout premier lancement du jeu avec l'addon, ses polices ne sont pas encore chargées :
-- un texte affiché à ce moment-là peut rester vide jusqu'au /reload. On les charge dès le
-- chargement de l'addon, hors de l'écran.
do
    local pre = CreateFrame("Frame", nil, UIParent)
    pre:SetSize(10, 10); pre:SetPoint("TOP", UIParent, "BOTTOM", 0, -9000)
    for _, path in pairs(FONTS) do
        local fs = pre:CreateFontString(nil, "OVERLAY")
        fs:SetAllPoints(pre)
        if pcall(fs.SetFont, fs, path, 12, "") then
            fs:SetText("AaBbÉéÈèÊêÀàÇçÔôÛûÎîŒœÄäÖöÜüß 0123456789 ·«»'?!:%")
        end
    end
end
-- Les polices fournies ne couvrent que l'alphabet latin : en russe, coréen ou chinois, on garde celles du jeu.
local NONLATIN = ({ ruRU = true, koKR = true, zhCN = true, zhTW = true })[GW.LOCALE or ""] or false

local function ApplyFont(obj, path, size)
    if NONLATIN then path = STANDARD_TEXT_FONT end
    local ok, res = pcall(obj.SetFont, obj, path, size, "")
    if not ok or res == false or not obj:GetFont() then obj:SetFont(STANDARD_TEXT_FONT, size, "") end
end
local function SetFont(fs, kind, size)
    local path = FONTS[kind] or FONTS.body
    if kind == "disp" then
        local tf = Look().titleFont
        if tf == "classique" then path = FONTS.bold; size = math.floor(size * .82)
        elseif tf == "pirata" then path = FONTS.pirata end
    end
    ApplyFont(fs, path, size)
end

-- string.upper ne gère pas les accents UTF-8 : « réglages » → « RÉGLAGES ».
local UP = { ["à"]="À",["â"]="Â",["ä"]="Ä",["ç"]="Ç",["é"]="É",["è"]="È",["ê"]="Ê",["ë"]="Ë",["î"]="Î",["ï"]="Ï",["ô"]="Ô",["ö"]="Ö",["ù"]="Ù",["û"]="Û",["ü"]="Ü",["œ"]="Œ" }
local function Upper(s)
    s = tostring(s or ""):upper()
    for k, v in pairs(UP) do s = s:gsub(k, v) end
    return s
end
GW.Upper = Upper

local function color(p, role)
    if role == "accent" then return p.accent end
    if role == "white" then return { 1, 1, 1 } end
    return p[role] or p.ink
end

local allTexts = {}
local function Text(parent, kind, size, role, dark, justify)
    local fs = parent:CreateFontString(nil, "OVERLAY")
    allTexts[#allTexts + 1] = fs
    fs:SetJustifyH(justify or "LEFT")
    fs:SetWordWrap(true)
    fs.kind, fs.size, fs.role = kind, size, role or "ink"
    Skin(function()
        SetFont(fs, fs.kind, fs.size)
        local c = color(Pal(dark), fs.role)
        fs:SetTextColor(c[1], c[2], c[3])
        if Look().transparent and Pal(dark) == PALETTES.nuit then fs:SetShadowColor(0, 0, 0, .95); fs:SetShadowOffset(1, -1)
        else fs:SetShadowOffset(0, 0) end
    end)
    return fs
end

-- Réduit la police d'un texte sur une ligne jusqu'à ce qu'il tienne dans la largeur.
local function FitText(fs, text, maxW, minSize)
    fs:SetText(text)
    local size = fs.size
    SetFont(fs, fs.kind, size)
    while size > (minSize or 14) and (fs:GetStringWidth() or 0) > maxW do
        size = size - 2; SetFont(fs, fs.kind, size)
    end
end

local function Fill(parent, layer, role, dark, alpha)
    local t = parent:CreateTexture(nil, layer or "BACKGROUND")
    t:SetTexture("Interface\\Buttons\\WHITE8X8")
    Skin(function()
        local p = Pal(dark)
        local c = role == "accent" and p.accent or p[role] or p.bg
        local a = alpha or c[4] or 1
        if role == "panel" or role == "input" then a = a * BgAlpha(role) end
        t:SetVertexColor(c[1], c[2], c[3], a)
    end)
    return t
end

local function Line(parent, dark)
    local t = Fill(parent, "ARTWORK", "line", dark)
    t:SetHeight(1)
    return t
end

local function SetBorderRole(frame, role, dark)
    local p = Pal(dark)
    local c = role == "accent" and p.accent or p[role] or p.line
    for _, t in ipairs(frame.border) do t:SetVertexColor(c[1], c[2], c[3], c[4] or 1) end
end

local function Border(frame, role, dark, size)
    size = size or 1
    local b = {}
    for i = 1, 4 do
        b[i] = frame:CreateTexture(nil, "BORDER")
        b[i]:SetTexture("Interface\\Buttons\\WHITE8X8")
    end
    b[1]:SetPoint("TOPLEFT"); b[1]:SetPoint("TOPRIGHT"); b[1]:SetHeight(size)
    b[2]:SetPoint("BOTTOMLEFT"); b[2]:SetPoint("BOTTOMRIGHT"); b[2]:SetHeight(size)
    b[3]:SetPoint("TOPLEFT"); b[3]:SetPoint("BOTTOMLEFT"); b[3]:SetWidth(size)
    b[4]:SetPoint("TOPRIGHT"); b[4]:SetPoint("BOTTOMRIGHT"); b[4]:SetWidth(size)
    frame.border = b
    frame.borderRole = role or "line"
    Skin(function() SetBorderRole(frame, frame.borderRole, dark) end)
    return b
end

local function Background(frame, dark)
    local bg = Fill(frame, "BACKGROUND", "bg", dark)
    bg:SetAllPoints()
    local grain = frame:CreateTexture(nil, "BACKGROUND", nil, 1)
    grain:SetTexture(MEDIA .. "grain", "REPEAT", "REPEAT")
    grain:SetHorizTile(true); grain:SetVertTile(true)
    grain:SetAllPoints()
    Skin(function()
        local p = Pal(dark)
        grain:SetVertexColor(p.ink[1], p.ink[2], p.ink[3], Look().transparent and 0 or p.grain)
        bg:SetAlpha(BgAlpha("bg"))
    end)
    return bg
end

------------------------------------------------------------------------
-- Emblème : celui du tabard de la guilde s'il existe, sinon le cor de guerre.
------------------------------------------------------------------------
local emblems = {}

local function guildHasTabard()
    if not IsInGuild() then return false end
    if C_GuildInfo and C_GuildInfo.GetGuildTabardInfo then
        local ok, info = pcall(C_GuildInfo.GetGuildTabardInfo, "player")
        if ok then
            local id = info and info.emblemFileID
            return id ~= nil and not GW.IsSecret(id) and id ~= 0 and id ~= -1
        end
    end
    if GetGuildLogoInfo then
        local ok, _, _, _, _, _, _, _, _, _, file = pcall(GetGuildLogoInfo, "player")
        return ok and file ~= nil and not GW.IsSecret(file)
    end
    return false
end

local function PaintEmblem(tex)
    local used = false
    if SetLargeGuildTabardTextures and guildHasTabard() then
        -- Fond et bordure invisibles : certaines versions du jeu les exigent.
        if not tex.hiddenBg then
            local parent = tex:GetParent()
            tex.hiddenBg = parent:CreateTexture(nil, "BACKGROUND"); tex.hiddenBg:Hide()
            tex.hiddenBorder = parent:CreateTexture(nil, "BACKGROUND"); tex.hiddenBorder:Hide()
        end
        local ok, res = pcall(SetLargeGuildTabardTextures, "player", tex, tex.hiddenBg, tex.hiddenBorder)
        used = ok and res ~= false and tex:GetTexture() ~= nil
    end
    if not used then
        tex:SetTexture(MEDIA .. "embleme-blanc")
        tex:SetTexCoord(0, 1, 0, 1)
    end
    tex.isGuild = used
    if tex.paint then tex.paint() end
end

function GW:RefreshEmblems()
    for _, tex in ipairs(emblems) do PaintEmblem(tex) end
end

-- Texture d'emblème teintée par le thème ; role : "accent" ou "ink".
local function EmblemTexture(parent, layer, sub, size, role, dark, alpha)
    local tex = parent:CreateTexture(nil, layer or "ARTWORK", nil, sub or 0)
    tex:SetSize(size, size)
    tex.paint = function()
        local p = Pal(dark)
        local c = role == "accent" and p.accent or p.ink
        tex:SetVertexColor(c[1], c[2], c[3], alpha or 1)
    end
    table.insert(emblems, tex)
    PaintEmblem(tex)
    Skin(tex.paint)
    return tex
end

------------------------------------------------------------------------
-- Contrôles
------------------------------------------------------------------------
-- style : "accent" (plein), "ghost" (contour encre), "chip" (onglet), "link" (navigation)
local function Button(parent, label, w, h, style, dark)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(w or 150, h or 32)
    b:EnableMouse(true); b:RegisterForClicks("LeftButtonUp")
    b.style, b.dark = style or "accent", dark
    b.bg = Fill(b, "BACKGROUND", "accent", dark)
    b.bg:SetAllPoints()
    Border(b, "ink", dark)
    b.text = Text(b, "bold", 12, "white", dark, "CENTER")
    b.text:SetPoint("CENTER", 0, 0)
    b.text:SetText(label)
    b.under = b:CreateTexture(nil, "ARTWORK")
    b.under:SetTexture("Interface\\Buttons\\WHITE8X8")
    b.under:SetPoint("BOTTOMLEFT", 6, 4); b.under:SetPoint("BOTTOMRIGHT", -6, 4); b.under:SetHeight(2)

    function b:Paint()
        local p = Pal(self.dark)
        local hover, on = self.hover, self.active
        local bgc, bga, tc, brd, showB = p.accent, 1, { 1, 1, 1 }, "accent", true
        if self.style == "ghost" then
            bga = hover and 1 or 0; bgc = p.ink; tc = hover and p.bg or p.ink; brd = "ink"
        elseif self.style == "chip" then
            if on then bgc, bga, tc, brd = p.accent, 1, { 1, 1, 1 }, "accent"
            else bgc, bga, tc, brd = p.panel, 1, p.ink, hover and "accent" or "line" end
        elseif self.style == "link" then
            bga, tc, showB = 0, (on or hover) and p.ink or p.muted, false
        elseif hover then
            bgc = { p.accent[1] * .72, p.accent[2] * .72, p.accent[3] * .72 }
        end
        self.bg:SetVertexColor(bgc[1], bgc[2], bgc[3], bga)
        self.text:SetTextColor(tc[1], tc[2], tc[3])
        self.borderRole = brd
        for _, t in ipairs(self.border) do t:SetShown(showB) end
        if showB then SetBorderRole(self, brd, self.dark) end
        self.under:SetVertexColor(p.accent[1], p.accent[2], p.accent[3], on and 1 or .45)
        self.under:SetShown(self.style == "link" and (on or hover) and true or false)
    end
    b:SetScript("OnEnter", function(self) self.hover = true; self:Paint() end)
    b:SetScript("OnLeave", function(self) self.hover = false; self:Paint() end)
    b:SetScript("OnHide", function(self) self.hover = false end)
    function b:SetLabelSize(n) self.text.size = n; SetFont(self.text, self.text.kind, n) end
    -- Largeur ajustée au libellé (traductions de longueurs différentes).
    function b:FitWidth(minW, pad) self:SetWidth(math.max(minW or 60, (self.text:GetStringWidth() or 0) + (pad or 28))) end
    Skin(function() b:Paint() end)
    return b
end

local function Input(parent, w, label, dark)
    local e = CreateFrame("EditBox", nil, parent)
    e:SetSize(w, 28)
    e:EnableMouse(true)
    e:SetAutoFocus(false)
    e:SetTextInsets(8, 8, 0, 0)
    local bg = Fill(e, "BACKGROUND", "input", dark); bg:SetAllPoints()
    Border(e, "line", dark)
    Skin(function()
        local p = Pal(dark)
        ApplyFont(e, FONTS.body, 12)
        e:SetTextColor(p.ink[1], p.ink[2], p.ink[3])
    end)
    e:SetScript("OnEditFocusGained", function() e.borderRole = "accent"; SetBorderRole(e, "accent", dark) end)
    e:SetScript("OnEditFocusLost", function() e.borderRole = "line"; SetBorderRole(e, "line", dark) end)
    e:SetScript("OnEscapePressed", e.ClearFocus)
    e:SetScript("OnEnterPressed", e.ClearFocus)
    if label then
        e.label = Text(parent, "mono", 9, "muted", dark)
        e.label:SetPoint("BOTTOMLEFT", e, "TOPLEFT", 0, 4)
        e.label:SetText(Upper(label))
    end
    return e
end

-- Interrupteur avec libellé et description facultative.
local function Switch(parent, label, desc, get, set, dark)
    local row = CreateFrame("Button", nil, parent)
    row:SetSize(330, desc and 38 or 26)
    row:EnableMouse(true); row:RegisterForClicks("LeftButtonUp")
    local rail = row:CreateTexture(nil, "ARTWORK"); rail:SetTexture("Interface\\Buttons\\WHITE8X8")
    rail:SetSize(34, 18); rail:SetPoint("TOPRIGHT", 0, -2)
    local knob = row:CreateTexture(nil, "OVERLAY"); knob:SetTexture("Interface\\Buttons\\WHITE8X8")
    knob:SetSize(14, 14)
    local t = Text(row, "bold", 12, "ink", dark); t:SetPoint("TOPLEFT", 0, -3); t:SetWidth(280); t:SetWordWrap(false); t:SetText(label)
    if desc then local d = Text(row, "body", 10, "muted", dark); d:SetPoint("TOPLEFT", 0, -19); d:SetWidth(280); d:SetWordWrap(false); d:SetText(desc) end
    function row:Paint()
        local p, on = Pal(dark), get() and true or false
        local enabled = not self.disabledFn or not self.disabledFn()
        if on then rail:SetVertexColor(p.accent[1], p.accent[2], p.accent[3], 1)
        else rail:SetVertexColor(p.muted[1], p.muted[2], p.muted[3], .45) end
        knob:SetVertexColor(1, 1, 1, 1)
        knob:ClearAllPoints()
        knob:SetPoint("CENTER", rail, on and "RIGHT" or "LEFT", on and -9 or 9, 0)
        row:SetAlpha(enabled and 1 or .45)
    end
    row:SetScript("OnClick", function(self)
        if self.disabledFn and self.disabledFn() then return end
        set(not get()); GW:Repaint()
    end)
    Skin(function() row:Paint() end)
    return row
end

-- Choix en pastilles (une seule valeur).
local function Choice(parent, label, options, get, set, dark)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(330, 52)
    local t = Text(f, "mono", 9, "muted", dark); t:SetPoint("TOPLEFT"); t:SetText(Upper(label))
    local prev
    f.btns = {}
    for _, o in ipairs(options) do
        local b = Button(f, o[2], o[3] or 96, 28, "chip", dark)
        b:SetPoint("TOPLEFT", prev or f, prev and "TOPRIGHT" or "TOPLEFT", prev and 6 or 0, prev and 0 or -16)
        b:SetScript("OnClick", function() set(o[1]); GW:Repaint() end)
        b.value = o[1]
        table.insert(f.btns, b); prev = b
    end
    Skin(function() for _, b in ipairs(f.btns) do b.active = (get() == b.value); b:Paint() end end)
    return f
end

-- Choix de couleur en pastilles colorées.
local function ColorChoice(parent, label, dark)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(330, 52)
    local t = Text(f, "mono", 9, "muted", dark); t:SetPoint("TOPLEFT"); t:SetText(Upper(label))
    f.name = Text(f, "mono", 9, "ink", dark, "RIGHT"); f.name:SetPoint("TOPRIGHT")
    f.sw = {}
    for i, o in ipairs(ACCENT_ORDER) do
        local b = CreateFrame("Button", nil, f)
        b:SetSize(48, 28); b:SetPoint("TOPLEFT", (i - 1) * 56, -16)
        b:EnableMouse(true); b:RegisterForClicks("LeftButtonUp")
        local c = ACCENTS[o[1]]
        local sw = b:CreateTexture(nil, "ARTWORK"); sw:SetTexture("Interface\\Buttons\\WHITE8X8")
        sw:SetPoint("TOPLEFT", 3, -3); sw:SetPoint("BOTTOMRIGHT", -3, 3); sw:SetVertexColor(c[1], c[2], c[3], 1)
        Border(b, "line", dark, 2)
        b.key = o[1]
        b:SetScript("OnClick", function() Look().accent = o[1]; GW:Repaint() end)
        b:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:AddLine(L[o[2]]); GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        f.sw[i] = b
    end
    Skin(function()
        for i, b in ipairs(f.sw) do
            local on = Look().accent == b.key
            b.borderRole = on and "ink" or "line"
            SetBorderRole(b, b.borderRole, dark)
            for _, tx in ipairs(b.border) do tx:SetShown(on) end
            if on then f.name:SetText(Upper(L[ACCENT_ORDER[i][2]])) end
        end
    end)
    return f
end

-- Curseur (affiché en %).
local function Slider(parent, label, min, max, step, get, set, dark)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(330, 46)
    local t = Text(f, "mono", 9, "muted", dark); t:SetPoint("TOPLEFT"); t:SetText(Upper(label))
    local v = Text(f, "mono", 10, "ink", dark, "RIGHT"); v:SetPoint("TOPRIGHT")
    local s = CreateFrame("Slider", nil, f)
    s:SetOrientation("HORIZONTAL"); s:SetSize(330, 16); s:SetPoint("TOPLEFT", 0, -20)
    s:EnableMouse(true)
    s:SetMinMaxValues(min, max); s:SetValueStep(step)
    if s.SetObeyStepOnDrag then s:SetObeyStepOnDrag(true) end
    local track = Fill(s, "BACKGROUND", "line", dark); track:SetPoint("LEFT"); track:SetPoint("RIGHT"); track:SetHeight(3)
    s:SetThumbTexture("Interface\\Buttons\\WHITE8X8")
    local thumb = s:GetThumbTexture(); thumb:SetSize(10, 16)
    Skin(function() local p = Pal(dark); thumb:SetVertexColor(p.accent[1], p.accent[2], p.accent[3]) end)
    s:SetValue(get())
    v:SetText(math.floor(get() * 100 + .5) .. " %")
    s:SetScript("OnValueChanged", function(_, val)
        val = math.floor(val / step + .5) * step
        v:SetText(math.floor(val * 100 + .5) .. " %")
        if math.abs(val - get()) > .001 then set(val); GW:Repaint() end
    end)
    f.slider = s
    return f
end

------------------------------------------------------------------------
-- Formats selon la langue
------------------------------------------------------------------------
local FR = GW.LOCALE == "frFR"
local MONTHS_FR = { "JANV", "FÉVR", "MARS", "AVR", "MAI", "JUIN", "JUIL", "AOÛT", "SEPT", "OCT", "NOV", "DÉC" }
local MONTHS_EN = { "JAN", "FEB", "MAR", "APR", "MAY", "JUN", "JUL", "AUG", "SEP", "OCT", "NOV", "DEC" }

local function Ordinal(n)
    if FR then return n == 1 and "1er" or (n .. "e") end
    local s = (n % 100 >= 11 and n % 100 <= 13) and "th" or ({ "st", "nd", "rd" })[n % 10] or "th"
    return n .. s
end
local function Clock(t) return FR and date("%Hh%M", t) or date("%H:%M", t) end
local function DayMonth(t) return date("%d/%m", t) end

------------------------------------------------------------------------
-- Fenêtre « copier un lien »
------------------------------------------------------------------------
local copy
function GW:ShowCopy(title, url)
    if not copy then
        copy = CreateFrame("Frame", "GuildWarhornCopyFrame", UIParent)
        copy:SetSize(420, 132); copy:SetPoint("CENTER", 0, 180); copy:SetFrameStrata("FULLSCREEN_DIALOG")
        copy:EnableMouse(true)
        Background(copy); Border(copy, "ink")
        local bar = Fill(copy, "ARTWORK", "accent"); bar:SetPoint("TOPLEFT"); bar:SetPoint("TOPRIGHT"); bar:SetHeight(4)
        copy.kicker = Text(copy, "mono", 9, "muted"); copy.kicker:SetPoint("TOPLEFT", 18, -18); copy.kicker:SetText(Upper(L["Ctrl+C pour copier, puis colle dans ton navigateur"]))
        copy.title = Text(copy, "disp", 24, "accent"); copy.title:SetPoint("TOPLEFT", 18, -32)
        copy.box = Input(copy, 384); copy.box:SetPoint("TOPLEFT", 18, -76)
        copy.box:SetScript("OnEscapePressed", function() copy:Hide() end)
        copy.box:SetScript("OnKeyUp", function(_, key) if key == "C" and IsControlKeyDown() then copy:Hide(); GW:Print(L["Lien copié."]) end end)
        local close = Button(copy, L["Fermer"], 70, 22, "ghost"); close:SetPoint("TOPRIGHT", -12, -12); close:FitWidth(60, 20)
        close:SetScript("OnClick", function() copy:Hide() end)
        tinsert(UISpecialFrames, "GuildWarhornCopyFrame")
    end
    copy.title:SetText(title)
    copy.box:SetText(url)
    copy:Show(); copy.box:SetFocus(); copy.box:HighlightText()
end

------------------------------------------------------------------------
-- Pop-up d'alerte reçue
------------------------------------------------------------------------
local popup
local PW = 420
function GW:ShowAlertPopup(a)
    if not popup then
        popup = CreateFrame("Frame", "GuildWarhornAlertPopup", UIParent)
        popup:SetSize(PW, 220); popup:SetPoint("TOP", 0, -120); popup:SetFrameStrata("DIALOG")
        popup:SetMovable(true); popup:EnableMouse(true); popup:RegisterForDrag("LeftButton"); popup:SetClampedToScreen(true)
        popup:SetScript("OnDragStart", popup.StartMoving)
        popup:SetScript("OnDragStop", function(self) self:StopMovingOrSizing(); if self.SetUserPlaced then self:SetUserPlaced(false) end end)
        Background(popup); Border(popup, "ink")
        local bar = Fill(popup, "ARTWORK", "accent"); bar:SetPoint("TOPLEFT"); bar:SetPoint("TOPRIGHT"); bar:SetHeight(5)
        local emb = EmblemTexture(popup, "ARTWORK", 0, 64, "accent", false, .9); emb:SetPoint("TOPRIGHT", -16, -18)

        popup.kicker = Text(popup, "mono", 9, "muted"); popup.kicker:SetPoint("TOPLEFT", 20, -20)
        popup.name = Text(popup, "disp", 30, "accent"); popup.name:SetPoint("TOPLEFT", 20, -34)
        popup.name:SetWordWrap(false); popup.name:SetWidth(PW - 120)
        popup.verb = Text(popup, "body", 11, "muted"); popup.verb:SetPoint("TOPLEFT", popup.name, "BOTTOMLEFT", 1, -4)
        popup.verb:SetText(L["est attaqué"])

        popup.place = Text(popup, "bold", 15, "ink"); popup.place:SetPoint("TOPLEFT", popup.verb, "BOTTOMLEFT", 0, -12)
        popup.place:SetWidth(PW - 40); popup.place:SetWordWrap(false)
        popup.area = Text(popup, "body", 11, "muted"); popup.area:SetPoint("TOPLEFT", popup.place, "BOTTOMLEFT", 0, -3)
        popup.area:SetWidth(PW - 40); popup.area:SetWordWrap(false)
        popup.coords = Text(popup, "mono", 9, "muted"); popup.coords:SetPoint("TOPLEFT", popup.area, "BOTTOMLEFT", 0, -4)
        popup.note = Text(popup, "body", 12, "ink"); popup.note:SetPoint("TOPLEFT", popup.coords, "BOTTOMLEFT", 0, -10)
        popup.note:SetWidth(PW - 40)
        if popup.note.SetMaxLines then popup.note:SetMaxLines(3) end

        popup.go = Button(popup, L["J'arrive"], 150, 34, "accent"); popup.go:SetPoint("BOTTOMLEFT", 20, 18)
        popup.map = Button(popup, L["Voir la carte"], 120, 34, "ghost"); popup.map:SetPoint("LEFT", popup.go, "RIGHT", 8, 0)
        popup.no = Button(popup, L["Pas dispo"], 94, 34, "ghost"); popup.no:SetPoint("LEFT", popup.map, "RIGHT", 8, 0)
        popup.map:FitWidth(100); popup.no:FitWidth(80)
        popup.no:SetScript("OnClick", function() popup:Hide() end)
    end
    popup.alert = a
    popup:Show()

    -- Nom : une seule ligne, police réduite si le nom est long.
    popup.name.size = 30
    FitText(popup.name, GW.Short(a.from), PW - 120, 16)

    local main, area, coords = GW:Place(a)
    popup.kicker:SetText(Upper(L["Appel aux armes"]) .. " · " .. Clock(a.t or time()))
    popup.place:SetText(main)
    popup.area:SetText(area ~= "" and area or " ")
    popup.coords:SetText(coords ~= "" and (Upper(L["Coordonnées"]) .. " " .. coords) or Upper(L["Position exacte indisponible ici"]))
    local note = a.note and strtrim(a.note) or ""
    popup.note:SetText(note ~= "" and (FR and ("« " .. note .. " »") or ("“" .. note .. "”")) or "")
    popup.note:SetShown(note ~= "")

    -- Hauteur ajustée au contenu : rien ne se chevauche.
    local h = 20 + 14 + (popup.name:GetStringHeight() or 30) + 4 + 14 + 12 + 18 + 3 + 14 + 4 + 12
    if note ~= "" then h = h + 10 + (popup.note:GetStringHeight() or 16) end
    popup:SetHeight(math.max(200, h + 18 + 34 + 20))

    popup.go:SetScript("OnClick", function() GW:OnMyWay(a); popup:Hide() end)
    popup.map:SetScript("OnClick", function() GW:ShowOnMap(a) end)
    popup.map:SetShown(tonumber(a.mapID) ~= nil and tonumber(a.x) ~= nil)
    if Look().anim and UIFrameFadeIn then UIFrameFadeIn(popup, .2, 0, 1) end
    C_Timer.After(45, function() if popup.alert == a then popup:Hide() end end)
end

------------------------------------------------------------------------
-- Fenêtre principale
------------------------------------------------------------------------
local W, H, HEAD = 780, 540, 58
local main, nav, pages = nil, {}, {}
local current = "home"

local TABS = {
    { "home",    "Accueil" },
    { "rank",    "Classement", dark = true },
    { "events",  "Sorties" },
    { "alerts",  "Alertes" },
    { "members", "Membres" },
    { "look",    "Apparence" },
}

local function ShowTab(key)
    if not GW:IsMember() then key = "gate"
    elseif key == "gate" or not pages[key] then key = GW.lastTab or "home" end
    if key ~= "gate" then GW.lastTab = key end
    current = key
    for k, p in pairs(pages) do p:SetShown(k == key) end
    for k, b in pairs(nav) do b.active = (k == key); b:SetShown(key ~= "gate"); b:Paint() end
    GW:Refresh()
end
GW.ShowTab = function(_, key) ShowTab(key) end

function GW:OpenTab(key)
    if not main then GW:BuildUI() end
    if not main:IsShown() then GW:Toggle() end
    ShowTab(key)
end

local function NewPage(key, dark)
    local p = CreateFrame("Frame", nil, main)
    p:SetPoint("TOPLEFT", 0, -HEAD); p:SetPoint("BOTTOMRIGHT")
    Background(p, dark)
    p.dark = dark
    p:Hide()
    pages[key] = p
    return p
end

local function Header(p, kicker, title, y)
    local k = Text(p, "mono", 10, "muted", p.dark); k:SetPoint("TOPLEFT", 36, y or -28); k:SetText(Upper(kicker))
    local t = Text(p, "disp", 46, "accent", p.dark); t:SetPoint("TOPLEFT", 34, (y or -28) - 16); t:SetText(title)
    t:SetWordWrap(false)
    return k, t
end

local function classColor(token)
    local c = RAID_CLASS_COLORS and RAID_CLASS_COLORS[token or ""]
    return c and c.colorStr and ("|c" .. c.colorStr) or nil
end
local function className(token)
    return (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[token or ""]) or ""
end
local function colored(name, token)
    local c = classColor(token)
    return c and (c .. name .. "|r") or name
end

-- Emblème posé sur un anneau et un halo.
local function Emblem(p, cx, cy, size, dark)
    local halo = p:CreateTexture(nil, "ARTWORK", nil, 1); halo:SetTexture(MEDIA .. "halo"); halo:SetSize(size, size); halo:SetPoint("CENTER", p, "TOPLEFT", cx, cy)
    local ring = p:CreateTexture(nil, "ARTWORK", nil, 2); ring:SetTexture(MEDIA .. "anneau"); ring:SetSize(size, size); ring:SetPoint("CENTER", p, "TOPLEFT", cx, cy)
    local emb = EmblemTexture(p, "ARTWORK", 3, size * .62, "ink", dark); emb:SetPoint("CENTER", p, "TOPLEFT", cx, cy)
    Skin(function()
        local pl = Pal(dark)
        halo:SetVertexColor(pl.accent[1], pl.accent[2], pl.accent[3], .45)
        ring:SetVertexColor(pl.ink[1], pl.ink[2], pl.ink[3], .25)
    end)
end

-- SANS GUILDE ----------------------------------------------------------
local function BuildGate(p)
    Header(p, L["Addon de guilde"], L["Rejoins une guilde"], -40)
    local lead = Text(p, "body", 13, "ink"); lead:SetPoint("TOPLEFT", 36, -124); lead:SetWidth(380)
    lead:SetText(L["Guild Warhorn relie les membres d'une même guilde : appels aux armes avec le lieu exact, sorties, classements de la semaine."])
    local lead2 = Text(p, "body", 13, "ink"); lead2:SetPoint("TOPLEFT", 36, -200); lead2:SetWidth(380)
    lead2:SetText(L["Ton personnage n'est dans aucune guilde pour l'instant. Dès que tu en rejoins une, tout s'active, sans rien régler."])
    local tip = Text(p, "body", 11, "muted"); tip:SetPoint("TOPLEFT", 36, -268); tip:SetWidth(380)
    tip:SetText(L["Plus il y a de membres avec l'addon, plus il est utile : partage-le avec ta guilde."])
    local b = Button(p, L["Chercher une guilde"], 200, 38, "accent"); b:SetPoint("TOPLEFT", 36, -320); b:FitWidth(180)
    b:SetScript("OnClick", function()
        local ok = false
        if ToggleGuildFinder then ok = pcall(ToggleGuildFinder) end
        if not ok and ToggleGuildFrame then ok = pcall(ToggleGuildFrame) end
        if not ok then GW:Print(L["Ouvre le menu Guilde et communautés du jeu (touche J)."]) end
    end)
    Emblem(p, 594, -210, 270)
end

-- ACCUEIL --------------------------------------------------------------
local function BuildHome(p)
    p.kicker, p.title = Header(p, L["Ta guilde"], "", -34)
    p.motdK = Text(p, "mono", 9, "muted"); p.motdK:SetPoint("TOPLEFT", 36, -112); p.motdK:SetText(Upper(L["Message du jour"]))
    p.motd = Text(p, "body", 13, "ink"); p.motd:SetPoint("TOPLEFT", 36, -128); p.motd:SetWidth(400)
    if p.motd.SetMaxLines then p.motd:SetMaxLines(3) end

    p.discord = Button(p, L["Discord de la guilde"], 176, 36, "accent"); p.discord:SetPoint("TOPLEFT", 36, -196); p.discord:FitWidth(160)
    p.discord:SetScript("OnClick", function() local link = GW:Discord(); if link then GW:ShowCopy(L["Discord de la guilde"], link) end end)
    p.sos = Button(p, L["Prévenir la guilde"], 160, 36, "ghost"); p.sos:FitWidth(150)
    p.sos:SetScript("OnClick", function() GW:SendAlert("") end)
    p.noDiscord = Text(p, "body", 10, "muted"); p.noDiscord:SetPoint("TOPLEFT", 36, -238); p.noDiscord:SetWidth(400)

    p.nextK = Text(p, "mono", 9, "muted"); p.nextK:SetPoint("TOPLEFT", 36, -276); p.nextK:SetText(Upper(L["Prochaine sortie"]))
    p.next = Text(p, "bold", 12, "ink"); p.next:SetPoint("TOPLEFT", 36, -292); p.next:SetWidth(420); p.next:SetWordWrap(false)
    p.lastK = Text(p, "mono", 9, "muted"); p.lastK:SetPoint("TOPLEFT", 36, -320); p.lastK:SetText(Upper(L["Dernière alerte"]))
    p.last = Text(p, "bold", 12, "ink"); p.last:SetPoint("TOPLEFT", 36, -336); p.last:SetWidth(420); p.last:SetWordWrap(false)

    Emblem(p, 610, -180, 240)

    -- Bande de chiffres
    local band = CreateFrame("Frame", nil, p); band:SetPoint("BOTTOMLEFT"); band:SetPoint("BOTTOMRIGHT"); band:SetHeight(92)
    local bb = Fill(band, "BACKGROUND", "accent"); bb:SetAllPoints()
    p.stats = {}
    local labels = { L["membres en ligne"], L["avec l'addon"], L["ton rang cette semaine"] }
    for i = 1, 3 do
        local cell = CreateFrame("Frame", nil, band); cell:SetSize(W / 3, 92); cell:SetPoint("TOPLEFT", (i - 1) * W / 3, 0)
        if i > 1 then local sep = cell:CreateTexture(nil, "ARTWORK"); sep:SetColorTexture(1, 1, 1, .28); sep:SetPoint("TOPLEFT", 0, -18); sep:SetPoint("BOTTOMLEFT", 0, 18); sep:SetWidth(1) end
        local n = Text(cell, "disp", 40, "white"); n:SetPoint("TOPLEFT", 30, -14)
        local l = Text(cell, "body", 12, "white"); l:SetPoint("TOPLEFT", 32, -62); l:SetText(labels[i])
        p.stats[i] = n
    end
end

-- CLASSEMENT -----------------------------------------------------------
local RANK_ROWS = 6
local DESC = {
    pts = "Score général : niveaux, victoires honorables, temps de jeu, renforts et sorties.",
    lvl = "Niveaux gagnés sur la période. En total : niveau actuel du personnage.",
    hk = "Victoires honorables.", sec = "Temps de jeu, hors AFK.", deaths = "Nombre de morts.",
}
local function fmtValue(key, v)
    v = tonumber(v) or 0
    if key == "sec" then
        local s = string.format("%.1f h", v / 3600)
        return FR and (s:gsub("%.", ",")) or s
    end
    local unit = ({ pts = " pts", lvl = " " .. L["niv."], hk = " " .. L["VH"] })[key] or ""
    return v .. unit
end

local function BuildRank(p)
    p.kicker = Header(p, L["Semaine en cours"], L["Classement"], -24)
    p.key, p.period, p.offset = "pts", "W", 0

    local seg = CreateFrame("Frame", nil, p); seg:SetSize(184, 34); seg:SetPoint("TOPRIGHT", -36, -40)
    Border(seg, "line", true)
    p.segW = Button(seg, L["Semaine"], 88, 26, "chip", true); p.segW:SetPoint("LEFT", 4, 0)
    p.segT = Button(seg, L["Total"], 88, 26, "chip", true); p.segT:SetPoint("LEFT", p.segW, "RIGHT", 0, 0)
    p.segW:SetScript("OnClick", function() p.period = "W"; p.offset = 0; GW:Refresh() end)
    p.segT:SetScript("OnClick", function() p.period = "T"; p.offset = 0; GW:Refresh() end)

    p.cats = {}
    local prev
    for _, b in ipairs(GW.BOARDS) do
        local cb = Button(p, L[b.label], 92, 30, "chip", true); cb:FitWidth(84, 26)
        cb:SetPoint("TOPLEFT", prev or p, prev and "TOPRIGHT" or "TOPLEFT", prev and 6 or 36, prev and 0 or -96)
        cb:SetScript("OnClick", function() p.key = b.key; p.offset = 0; GW:Refresh() end)
        p.cats[b.key], prev = cb, cb
    end
    p.desc = Text(p, "body", 11, "muted", true); p.desc:SetPoint("TOPLEFT", 36, -136); p.desc:SetWidth(560)

    local help = Button(p, "?", 26, 22, "ghost", true); help:SetPoint("TOPRIGHT", -36, -100)
    help:SetScript("OnEnter", function(self)
        self.hover = true; self:Paint()
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine(L["Renommée"])
        local P = GW.POINTS
        GameTooltip:AddLine(string.format(L["Niveau gagné %d · victoire honorable %d"], P.level, P.hk), 1, 1, 1)
        GameTooltip:AddLine(string.format(L["Heure de jeu %d · renfort %d"], P.hour, P.renfort), 1, 1, 1)
        GameTooltip:AddLine(string.format(L["Sortie organisée %d · inscription %d"], P.org, P.sign), 1, 1, 1)
        GameTooltip:AddLine(" ")
        local tt = {}
        for _, t in ipairs(GW.TITLES) do table.insert(tt, L[t[2]] .. (t[1] > 0 and (" " .. t[1]) or "")) end
        GameTooltip:AddLine(L["Titres (total) :"] .. " " .. table.concat(tt, ", "), .8, .8, .8, true)
        GameTooltip:AddLine(L["Remise à zéro chaque lundi."], .8, .8, .8)
        GameTooltip:Show()
    end)
    help:SetScript("OnLeave", function(self) self.hover = false; self:Paint(); GameTooltip:Hide() end)

    -- Podium (le 1er au centre)
    p.pods = {}
    for i = 1, 3 do
        local c = CreateFrame("Frame", nil, p); c:SetSize(224, 84)
        local x = ({ 36 + 232, 36, 36 + 464 })[i]
        c:SetPoint("TOPLEFT", x, -158)
        local bg = Fill(c, "BACKGROUND", "panel", true); bg:SetAllPoints()
        Border(c, i == 1 and "accent" or "line", true)
        c.rk = Text(c, "mono", 9, "muted", true); c.rk:SetPoint("TOPLEFT", 14, -12)
        c.nm = Text(c, "disp", 22, "ink", true); c.nm:SetPoint("TOPLEFT", 14, -24); c.nm:SetWidth(196); c.nm:SetWordWrap(false)
        c.meta = Text(c, "body", 9, "muted", true); c.meta:SetPoint("TOPLEFT", 14, -50); c.meta:SetWidth(110); c.meta:SetWordWrap(false)
        c.vl = Text(c, "disp", 22, "white", true, "RIGHT"); c.vl:SetPoint("BOTTOMRIGHT", -14, 12)
        p.pods[i] = c
    end

    -- Lignes
    p.rows = {}
    for i = 1, RANK_ROWS do
        local r = CreateFrame("Frame", nil, p); r:SetSize(W - 72, 30); r:SetPoint("TOPLEFT", 36, -254 - (i - 1) * 31)
        local ln = Line(r, true); ln:SetPoint("BOTTOMLEFT"); ln:SetPoint("BOTTOMRIGHT")
        r.rk = Text(r, "mono", 11, "muted", true); r.rk:SetPoint("LEFT", 2, 0); r.rk:SetWidth(30)
        r.nm = Text(r, "bold", 12, "ink", true); r.nm:SetPoint("LEFT", 40, 5); r.nm:SetWidth(190); r.nm:SetWordWrap(false)
        r.meta = Text(r, "body", 9, "muted", true); r.meta:SetPoint("LEFT", 40, -8); r.meta:SetWidth(190); r.meta:SetWordWrap(false)
        r.ttl = Text(r, "mono", 9, "accent", true); r.ttl:SetPoint("LEFT", 240, 0); r.ttl:SetWidth(130); r.ttl:SetWordWrap(false)
        r.track = Fill(r, "ARTWORK", "line", true); r.track:SetPoint("LEFT", 380, 0); r.track:SetSize(200, 5)
        r.bar = Fill(r, "OVERLAY", "accent", true); r.bar:SetPoint("LEFT", r.track, "LEFT"); r.bar:SetHeight(5)
        r.vl = Text(r, "disp", 17, "ink", true, "RIGHT"); r.vl:SetPoint("RIGHT", -2, 0)
        p.rows[i] = r
    end
    p.empty = Text(p, "body", 12, "muted", true, "CENTER"); p.empty:SetPoint("TOP", 0, -300); p.empty:SetWidth(520)
    p.me = Text(p, "mono", 10, "ink", true); p.me:SetPoint("BOTTOMLEFT", 36, 14)
    p.more = Text(p, "mono", 9, "muted", true, "RIGHT"); p.more:SetPoint("BOTTOMRIGHT", -36, 14)

    p:EnableMouseWheel(true)
    p:SetScript("OnMouseWheel", function(_, delta) p.offset = math.max(0, p.offset - delta); GW:Refresh() end)
end

-- SORTIES --------------------------------------------------------------
local EVENT_ROWS = 4
local function BuildEvents(p)
    Header(p, L["Inscriptions en jeu"], L["Prochaines sorties"], -24)
    p.offset = 0
    local title = Input(p, 200, L["Titre"]); title:SetPoint("TOPLEFT", 36, -114)
    local place = Input(p, 140, L["Lieu"]); place:SetPoint("LEFT", title, "RIGHT", 8, 0)
    local day = Input(p, 70, L["Jour (JJ/MM)"]); day:SetPoint("LEFT", place, "RIGHT", 8, 0)
    local hour = Input(p, 60, L["Heure"]); hour:SetPoint("LEFT", day, "RIGHT", 8, 0)
    local typ = Button(p, "PvP", 54, 28, "chip"); typ:SetPoint("LEFT", hour, "RIGHT", 8, 0)
    typ.kind, typ.active = "PvP", true; typ:Paint()
    typ:SetScript("OnClick", function() typ.kind = (typ.kind == "PvP") and "PvE" or "PvP"; typ.text:SetText(typ.kind); typ.active = typ.kind == "PvP"; typ:Paint() end)
    local add = Button(p, L["Publier"], 98, 28, "accent"); add:SetPoint("LEFT", typ, "RIGHT", 8, 0)
    day:SetText(date("%d/%m")); hour:SetText("21:00")
    add:SetScript("OnClick", function()
        local d, m = day:GetText():match("^(%d+)/(%d+)$")
        local hh, mm = hour:GetText():match("^(%d+)[:hH](%d+)$")
        d, m, hh, mm = tonumber(d), tonumber(m), tonumber(hh), tonumber(mm)
        if strtrim(title:GetText()) == "" or not d or not hh or m < 1 or m > 12 or d < 1 or d > 31 or hh > 23 or mm > 59 then
            return GW:Print(L["Il faut un titre, une date (JJ/MM) et une heure (HH:MM)."])
        end
        local y = tonumber(date("%Y"))
        local when = time({ year = y, month = m, day = d, hour = hh, min = mm })
        if when < time() - 86400 then when = time({ year = y + 1, month = m, day = d, hour = hh, min = mm }) end
        GW:CreateEvent(typ.kind, title:GetText(), place:GetText(), when)
        title:SetText(""); place:SetText("")
    end)

    p.rows = {}
    for i = 1, EVENT_ROWS do
        local r = CreateFrame("Frame", nil, p); r:SetSize(W - 72, 64); r:SetPoint("TOPLEFT", 36, -164 - (i - 1) * 72)
        local ln = Line(r); ln:SetPoint("TOPLEFT"); ln:SetPoint("TOPRIGHT")
        r.box = CreateFrame("Frame", nil, r); r.box:SetSize(52, 50); r.box:SetPoint("LEFT", 0, -3); Border(r.box, "ink")
        r.day = Text(r.box, "disp", 22, "accent", false, "CENTER"); r.day:SetPoint("TOP", 0, -6)
        r.mon = Text(r.box, "mono", 8, "ink", false, "CENTER"); r.mon:SetPoint("BOTTOM", 0, 7)
        r.pill = CreateFrame("Frame", nil, r); r.pill:SetSize(34, 16); r.pill:SetPoint("TOPLEFT", 66, -14)
        r.pillBg = r.pill:CreateTexture(nil, "BACKGROUND"); r.pillBg:SetTexture("Interface\\Buttons\\WHITE8X8"); r.pillBg:SetAllPoints()
        r.pillT = Text(r.pill, "mono", 8, "white", false, "CENTER"); r.pillT:SetPoint("CENTER")
        r.tt = Text(r, "bold", 13, "ink"); r.tt:SetPoint("LEFT", r.pill, "RIGHT", 8, 0); r.tt:SetWidth(330); r.tt:SetWordWrap(false)
        r.meta = Text(r, "body", 10, "muted"); r.meta:SetPoint("TOPLEFT", 66, -38); r.meta:SetWidth(430); r.meta:SetWordWrap(false)
        r.join = Button(r, L["Je viens"], 100, 30, "accent"); r.join:SetPoint("RIGHT", -36, -2)
        r.del = Button(r, "×", 28, 30, "ghost"); r.del:SetPoint("RIGHT", 0, -2)
        p.rows[i] = r
    end
    p.empty = Text(p, "body", 12, "muted"); p.empty:SetPoint("TOPLEFT", 36, -180); p.empty:SetWidth(600)
    p.more = Text(p, "mono", 9, "muted", false, "RIGHT"); p.more:SetPoint("BOTTOMRIGHT", -36, 12)
    p:EnableMouseWheel(true)
    p:SetScript("OnMouseWheel", function(_, delta) p.offset = math.max(0, p.offset - delta); GW:Refresh() end)
end

-- ALERTES --------------------------------------------------------------
local function BuildAlerts(p)
    Header(p, L["Quand tu es attaqué"], L["Appel aux armes"], -24)
    local lead = Text(p, "body", 12, "ink"); lead:SetPoint("TOPLEFT", 36, -102); lead:SetWidth(320)
    lead:SetText(L["Les membres connectés reçoivent ta zone et ta position, avec un bouton « J'arrive »."])
    local note = Input(p, 320, L["Note (facultatif)"]); note:SetPoint("TOPLEFT", 36, -164); note:SetMaxLetters(60)
    local big = Button(p, L["Prévenir la guilde"], 320, 44, "accent"); big:SetPoint("TOPLEFT", 36, -202)
    big:SetLabelSize(14)
    big:SetScript("OnClick", function() GW:SendAlert(note:GetText()); note:SetText("") end)
    note:SetScript("OnEnterPressed", function(self) GW:SendAlert(self:GetText()); self:SetText(""); self:ClearFocus() end)
    local tip = Text(p, "body", 10, "muted"); tip:SetPoint("TOPLEFT", 36, -254); tip:SetWidth(320)
    tip:SetText(L["Raccourcis : /warhorn sos [note] ou clic droit sur le bouton de la minicarte."])

    local lk = Text(p, "mono", 9, "muted"); lk:SetPoint("TOPLEFT", 36, -292); lk:SetText(Upper(L["Dernières alertes reçues"]))
    p.lines = {}
    for i = 1, 5 do
        local l = Text(p, "body", 11, "ink"); l:SetPoint("TOPLEFT", 36, -292 - i * 22); l:SetWidth(320); l:SetWordWrap(false)
        p.lines[i] = l
    end

    -- Réglages de réception
    local col = CreateFrame("Frame", nil, p); col:SetSize(330, 440); col:SetPoint("TOPLEFT", 414, -30)
    local panel = Fill(col, "BACKGROUND", "panel"); panel:SetPoint("TOPLEFT", -18, 12); panel:SetPoint("BOTTOMRIGHT", 18, -12)
    local ck = Text(col, "mono", 9, "muted"); ck:SetPoint("TOPLEFT"); ck:SetText(Upper(L["Réglages personnels"]))
    local ct = Text(col, "disp", 26, "accent"); ct:SetPoint("TOPLEFT", 0, -14); ct:SetText(L["Recevoir les alertes"])
    local A = Alerts
    local y = -54
    local master = Switch(col, L["Alertes de la guilde"], L["Désactivé : rien ne s'affiche quand un membre est attaqué."],
        function() return A().enabled end, function(v) A().enabled = v end)
    master:SetPoint("TOPLEFT", 0, y); y = y - 48
    local function sub(label, desc, field)
        local s = Switch(col, label, desc, function() return A()[field] end, function(v) A()[field] = v end)
        s.disabledFn = function() return not A().enabled end
        s:SetPoint("TOPLEFT", 0, y); y = y - (desc and 42 or 28)
        return s
    end
    sub(L["Fenêtre « J'arrive »"], nil, "popup")
    sub(L["Son"], nil, "sound")
    sub(L["Message au centre de l'écran"], nil, "center")
    sub(L["Ligne dans le chat"], nil, "chat")
    sub(L["Silence en combat"], L["Ni fenêtre ni son pendant un combat."], "quietCombat")
    sub(L["Silence en instance"], L["Donjons, raids et champs de bataille."], "quietInstance")
    local sep = Line(col); sep:SetPoint("TOPLEFT", 0, y + 2); sep:SetPoint("TOPRIGHT", 0, y + 2); y = y - 10
    local e1 = Switch(col, L["Annonce des nouvelles sorties"], nil, function() return A().events end, function(v) A().events = v end); e1:SetPoint("TOPLEFT", 0, y); y = y - 28
    local e2 = Switch(col, L["Exploits de la guilde dans le chat"], nil, function() return A().exploits end, function(v) A().exploits = v end); e2:SetPoint("TOPLEFT", 0, y)
end

-- MEMBRES --------------------------------------------------------------
local MEMBER_ROWS = 13
local function BuildMembers(p)
    p.kicker = Header(p, L["Connectés maintenant"], L["Membres en ligne"], -24)
    p.offset = 0
    p.cols = {}
    for c = 1, 2 do
        p.cols[c] = {}
        for i = 1, MEMBER_ROWS do
            local r = CreateFrame("Frame", nil, p); r:SetSize(340, 26); r:SetPoint("TOPLEFT", 36 + (c - 1) * 370, -108 - (i - 1) * 28)
            local ln = Line(r); ln:SetPoint("BOTTOMLEFT"); ln:SetPoint("BOTTOMRIGHT")
            r.dot = Fill(r, "ARTWORK", "accent"); r.dot:SetSize(6, 6); r.dot:SetPoint("LEFT", 0, 0)
            r.nm = Text(r, "bold", 12, "ink"); r.nm:SetPoint("LEFT", 12, 0); r.nm:SetWidth(140); r.nm:SetWordWrap(false)
            r.info = Text(r, "body", 10, "muted", false, "RIGHT"); r.info:SetPoint("RIGHT"); r.info:SetWidth(186); r.info:SetWordWrap(false)
            p.cols[c][i] = r
        end
    end
    p.empty = Text(p, "body", 12, "muted"); p.empty:SetPoint("TOPLEFT", 36, -112)
    p.legend = Text(p, "mono", 9, "muted", false, "RIGHT"); p.legend:SetPoint("BOTTOMRIGHT", -36, 12)
    p.legend:SetText(Upper(L["a l'addon"]))
    local ld = Fill(p, "ARTWORK", "accent"); ld:SetSize(6, 6); ld:SetPoint("RIGHT", p.legend, "LEFT", -6, 0)
    p:EnableMouseWheel(true)
    p:SetScript("OnMouseWheel", function(_, delta) p.offset = math.max(0, p.offset - delta * 2); GW:Refresh() end)
end

-- APPARENCE ------------------------------------------------------------
local function BuildLook(p)
    Header(p, L["Réglages de l'addon"], L["Apparence"], -24)
    local lk = Look
    local left = CreateFrame("Frame", nil, p); left:SetSize(330, 380); left:SetPoint("TOPLEFT", 36, -104)
    local right = CreateFrame("Frame", nil, p); right:SetSize(330, 380); right:SetPoint("TOPLEFT", 414, -104)

    Choice(left, L["Thème"], { { "papier", L["Papier"] }, { "nuit", L["Nuit"] } }, function() return lk().theme end, function(v) lk().theme = v end):SetPoint("TOPLEFT", 0, 0)
    ColorChoice(left, L["Couleur"]):SetPoint("TOPLEFT", 0, -62)
    Choice(left, L["Police des titres"], { { "rocker", "New Rocker", 104 }, { "pirata", "Pirata One", 104 }, { "classique", L["Classique"], 104 } },
        function() return lk().titleFont end, function(v) lk().titleFont = v end):SetPoint("TOPLEFT", 0, -124)
    p.scale = Slider(left, L["Taille de la fenêtre"], .7, 1.3, .05, function() return lk().scale end, function(v) lk().scale = v end)
    p.scale:SetPoint("TOPLEFT", 0, -190)
    p.alpha = Slider(left, L["Opacité en mode transparent"], 0, 1, .05, function() return lk().transAlpha end, function(v) lk().transAlpha = v end)
    p.alpha:SetPoint("TOPLEFT", 0, -246)

    Switch(right, L["Mode transparent"], L["Le jeu reste visible derrière la fenêtre."],
        function() return lk().transparent end, function(v) lk().transparent = v end):SetPoint("TOPLEFT", 0, 0)
    Switch(right, L["Bouton sur la minicarte"], L["Clic gauche : ouvrir. Clic droit : prévenir la guilde."],
        function() return lk().minimapButton end, function(v) lk().minimapButton = v end):SetPoint("TOPLEFT", 0, -50)
    Switch(right, L["Verrouiller la fenêtre"], L["Empêche de la déplacer par erreur."],
        function() return lk().lock end, function(v) lk().lock = v end):SetPoint("TOPLEFT", 0, -100)
    Switch(right, L["Animations"], L["Fondu à l'ouverture et sur les alertes."],
        function() return lk().anim end, function(v) lk().anim = v end):SetPoint("TOPLEFT", 0, -150)

    local reset = Button(right, L["Réglages par défaut"], 180, 32, "ghost"); reset:SetPoint("TOPLEFT", 0, -208); reset:FitWidth(160)
    reset:SetScript("OnClick", function()
        GuildWarhornDB.settings.look = CopyTable(GW.DEFAULTS.settings.look)
        local l = lk()
        p.scale.slider:SetValue(l.scale); p.alpha.slider:SetValue(l.transAlpha)
        GW:Repaint()
    end)
    local where = Text(right, "body", 10, "muted"); where:SetPoint("TOPLEFT", 0, -254); where:SetWidth(320)
    where:SetText(L["Réglages enregistrés pour tout ton compte. Les alertes se règlent dans l'onglet Alertes. Raccourci : /warhorn options."])
end

------------------------------------------------------------------------
-- Rafraîchissement des données
------------------------------------------------------------------------
local function sortedEvents()
    local list = {}
    for _, e in pairs(GW:G().events) do table.insert(list, e) end
    table.sort(list, function(a, b) return (tonumber(a.time) or 0) < (tonumber(b.time) or 0) end)
    return list
end

local function signupInfo(e)
    local n, names = 0, {}
    for who in pairs(e.signups) do n = n + 1; if #names < 3 then table.insert(names, GW.Short(who)) end end
    return n, names
end

local function signedText(n)
    if FR then return n .. " inscrit" .. (n > 1 and "s" or "") end
    return n .. " " .. L["inscrit(s)"]
end

function GW:Refresh()
    if not main or not main:IsShown() then return end
    if current ~= "gate" and not GW:IsMember() then return ShowTab("gate") end
    if current == "gate" and GW:IsMember() then return ShowTab(GW.lastTab or "home") end
    local g, me = GW:G(), GW:Me()
    local r = GW.roster or {}

    if current == "home" then
        local p = pages.home
        local name = GW:GuildName() or L["Ta guilde"]
        p.title.size = 46
        FitText(p.title, name, 440, 22)
        local _, faction = UnitFactionGroup("player")
        p.kicker:SetText(Upper(L["Ta guilde"] .. ((faction and faction ~= "") and (" · " .. faction) or "")))
        local motd = GW:MOTD()
        p.motd:SetText(motd ~= "" and motd or L["Pas de message du jour."])
        p.motd.role = motd ~= "" and "ink" or "muted"
        local pc = color(Pal(), p.motd.role); p.motd:SetTextColor(pc[1], pc[2], pc[3])
        local link = GW:Discord()
        p.discord:SetShown(link ~= nil)
        p.sos:ClearAllPoints()
        if link then p.sos:SetPoint("LEFT", p.discord, "RIGHT", 10, 0) else p.sos:SetPoint("TOPLEFT", 36, -196) end
        p.noDiscord:SetText(link and "" or L["Pas de lien Discord : un officier peut coller l'invitation dans les infos de guilde."])

        local evs = sortedEvents()
        local e = evs[1]
        if e then
            local n = signupInfo(e)
            p.next:SetText(DayMonth(tonumber(e.time) or 0) .. " · " .. Clock(tonumber(e.time) or 0) .. " · " .. e.title .. " · " .. signedText(n))
        else
            p.next:SetText(L["Aucune sortie prévue."])
        end
        local a = g.alerts[1]
        if a then
            local placeMain = GW:Place(a)
            p.last:SetText(Clock(a.t or 0) .. " · " .. GW.Short(a.from) .. " · " .. placeMain)
        else
            p.last:SetText(L["Aucune alerte pour l'instant."])
        end

        local list = GW:Ranking("pts", "W")
        local pos, users = nil, 0
        for i, it in ipairs(list) do if GW:IsMe(it.full) then pos = i end end
        for _, m in ipairs(r.members or {}) do if m.online and GW:HasAddon(m.full) then users = users + 1 end end
        p.stats[1]:SetText(r.total and ((r.online or 0) .. "/" .. r.total) or "–")
        p.stats[2]:SetText(r.total and math.max(users, 1) or "–")
        p.stats[3]:SetText(pos and Ordinal(pos) or "–")

    elseif current == "rank" then
        local p = pages.rank
        p.segW.active, p.segT.active = p.period == "W", p.period == "T"; p.segW:Paint(); p.segT:Paint()
        for k, cb in pairs(p.cats) do cb.active = (k == p.key); cb:Paint() end
        p.desc:SetText(L[DESC[p.key]])
        local start = GW:WeekStart()
        p.kicker:SetText(p.period == "W" and Upper(string.format(L["Semaine du %s au %s"], DayMonth(start), DayMonth(start + 6 * 86400))) or Upper(L["Depuis l'installation de l'addon"]))

        local list = GW:Ranking(p.key, p.period)
        if p.period == "W" then local f = {}; for _, e in ipairs(list) do if e.value > 0 then table.insert(f, e) end end; list = f end
        local max = 1; for _, e in ipairs(list) do max = math.max(max, e.value) end
        for i, c in ipairs(p.pods) do
            local e = list[i]
            c:SetShown(e ~= nil)
            if e then
                c.rk:SetText(Upper(Ordinal(i)))
                c.nm:SetText(colored(e.name, e.class))
                c.meta:SetText(className(e.class) .. " " .. L["niv."] .. " " .. (e.level or "?") .. " · " .. (e.title or ""))
                c.vl:SetText(fmtValue(p.key, e.value))
            end
        end
        p.offset = math.min(p.offset, math.max(0, #list - RANK_ROWS))
        local myPos
        for i, e in ipairs(list) do if GW:IsMe(e.full) then myPos = i end end
        for i, row in ipairs(p.rows) do
            local idx = i + p.offset
            local e = list[idx]
            row:SetShown(e ~= nil)
            if e then
                row.rk:SetText(string.format("%02d", idx))
                row.nm:SetText(colored(e.name, e.class))
                row.meta:SetText(className(e.class) .. " " .. L["niv."] .. " " .. (e.level or "?"))
                row.ttl:SetText(Upper(e.title))
                row.bar:SetWidth(math.max(4, 200 * e.value / max))
                row.vl:SetText(fmtValue(p.key, e.value))
            end
        end
        p.empty:SetShown(#list == 0)
        p.empty:SetText(L["Personne n'est classé ici pour l'instant. Les stats arrivent quand les membres se connectent avec l'addon."])
        local mine = myPos and list[myPos]
        p.me:SetText(mine and Upper(string.format(L["Toi : %s sur %d · %s"], Ordinal(myPos), #list, fmtValue(p.key, mine.value))) or Upper(L["Toi : pas encore classé"]))
        p.more:SetText(#list > RANK_ROWS and Upper(L["Molette pour voir la suite"]) or "")

    elseif current == "events" then
        local p = pages.events
        local list = sortedEvents()
        p.offset = math.min(p.offset, math.max(0, #list - EVENT_ROWS))
        local pl = Pal()
        for i, row in ipairs(p.rows) do
            local e = list[i + p.offset]
            row:SetShown(e ~= nil)
            if e then
                local n, names = signupInfo(e)
                local t = tonumber(e.time) or 0
                row.day:SetText(date("%d", t))
                row.mon:SetText((FR and MONTHS_FR or MONTHS_EN)[tonumber(date("%m", t))] or "")
                local pv = (e.type or "PvP") == "PvP"
                row.pillT:SetText(pv and "PVP" or "PVE")
                local c = pv and pl.accent or pl.ink
                row.pillBg:SetVertexColor(c[1], c[2], c[3], 1)
                row.pillT.role = pv and "white" or "ink"
                if pv then row.pillT:SetTextColor(1, 1, 1) else row.pillT:SetTextColor(pl.bg[1], pl.bg[2], pl.bg[3]) end
                row.tt:SetText(e.title)
                row.meta:SetText(Clock(t) .. ((e.place or "") ~= "" and (" · " .. e.place) or "") .. " · " .. signedText(n)
                    .. (#names > 0 and (" : " .. table.concat(names, ", ")) or "") .. " · " .. string.format(L["par %s"], GW.Short(e.author)))
                local on = e.signups[me] or e.signups[GW:Key(me)]
                row.join.style = on and "ghost" or "accent"; row.join.text:SetText(on and L["Inscrit"] or L["Je viens"]); row.join:Paint()
                row.join:SetScript("OnClick", function() GW:ToggleSignup(e.id) end)
                row.del:SetShown(GW:IsMe(e.author) or GW:CanModerate())
                row.del:SetScript("OnClick", function() GW:DeleteEvent(e.id) end)
            end
        end
        p.empty:SetShown(#list == 0)
        p.empty:SetText(L["Aucune sortie prévue. Remplis le formulaire ci-dessus pour en proposer une."])
        p.more:SetText(#list > EVENT_ROWS and Upper(L["Molette pour voir la suite"]) or "")

    elseif current == "alerts" then
        local acc = GW:AccentHex()
        for i, l in ipairs(pages.alerts.lines) do
            local a = g.alerts[i]
            local placeMain = a and (GW:Place(a)) or ""
            l:SetText(a and string.format("|c%s%s|r  %s · %s", acc, DayMonth(a.t or 0) .. " " .. Clock(a.t or 0), GW.Short(a.from), placeMain)
                or (i == 1 and L["Aucune alerte pour l'instant."] or ""))
        end

    elseif current == "members" then
        local p = pages.members
        local on, users = {}, 0
        for _, m in ipairs(r.members or {}) do
            if m.online then
                m.hasAddon = GW:HasAddon(m.full)
                if m.hasAddon then users = users + 1 end
                table.insert(on, m)
            end
        end
        table.sort(on, function(a, b) if (a.rankIndex or 9) == (b.rankIndex or 9) then return a.name < b.name end return (a.rankIndex or 9) < (b.rankIndex or 9) end)
        p.kicker:SetText(Upper(string.format(L["%d connectés sur %d · %d avec l'addon"], #on, r.total or 0, users)))
        local per = MEMBER_ROWS * 2
        p.offset = math.min(p.offset, math.max(0, #on - per))
        for c = 1, 2 do
            for i, row in ipairs(p.cols[c]) do
                local m = on[p.offset + (c - 1) * MEMBER_ROWS + i]
                row:SetShown(m ~= nil)
                if m then
                    row.dot:SetShown(m.hasAddon and true or false)
                    row.nm:SetText(colored(m.name, m.classFile))
                    row.info:SetText(L["niv."] .. " " .. (m.level or "?") .. " · " .. (m.class or "") .. " · " .. (m.zone or ""))
                end
            end
        end
        p.empty:SetShown(#on == 0)
        p.empty:SetText(GW.roster and L["Personne n'est connecté pour l'instant."] or L["Chargement de la liste de guilde…"])
        if not GW.roster then GW.RequestRoster() end
    end
end

------------------------------------------------------------------------
-- Construction
------------------------------------------------------------------------
function GW:ApplyWindowLook()
    if not main then return end
    local lk = Look()
    main:SetScale(lk.scale or 1)
    if GW.minimapButton then GW.minimapButton:SetShown(lk.minimapButton and true or false) end
end

function GW:BuildUI()
    if main then return end
    main = CreateFrame("Frame", "GuildWarhornMainFrame", UIParent)
    main:SetSize(W, H); main:SetFrameStrata("HIGH"); main:SetToplevel(true)
    local pos = GuildWarhornDB.settings.pos
    if pos and pos.point then main:SetPoint(pos.point, UIParent, pos.rel or pos.point, pos.x or 0, pos.y or 0) else main:SetPoint("CENTER") end
    main:SetMovable(true); main:EnableMouse(true); main:RegisterForDrag("LeftButton"); main:SetClampedToScreen(true)
    main:SetScript("OnDragStart", function(self) if not Look().lock then self:StartMoving() end end)
    main:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        if self.SetUserPlaced then self:SetUserPlaced(false) end
        local point, _, rel, x, y = self:GetPoint(1)
        GuildWarhornDB.settings.pos = { point = point, rel = rel, x = x, y = y }
    end)
    main:Hide()
    tinsert(UISpecialFrames, "GuildWarhornMainFrame")

    local shadow = main:CreateTexture(nil, "BACKGROUND", nil, -8)
    shadow:SetColorTexture(0, 0, 0, .35); shadow:SetPoint("TOPLEFT", -6, 6); shadow:SetPoint("BOTTOMRIGHT", 6, -6)
    Skin(function() shadow:SetShown(not Look().transparent) end)

    -- En-tête
    local head = CreateFrame("Frame", nil, main); head:SetPoint("TOPLEFT"); head:SetPoint("TOPRIGHT"); head:SetHeight(HEAD)
    Background(head)
    local hl = Line(head); hl:SetPoint("BOTTOMLEFT"); hl:SetPoint("BOTTOMRIGHT")
    local emb = EmblemTexture(head, "ARTWORK", 0, 36, "accent"); emb:SetPoint("LEFT", 20, 0)
    local brand = Text(head, "disp", 24, "accent"); brand:SetPoint("LEFT", emb, "RIGHT", 8, -1); brand:SetText("Warhorn")

    local prev
    for i = #TABS, 1, -1 do
        local t = TABS[i]
        local b = Button(head, L[t[2]], 80, 40, "link")
        b:FitWidth(60, 22)
        if prev then b:SetPoint("RIGHT", prev, "LEFT", 0, 0) else b:SetPoint("RIGHT", head, "RIGHT", -56, 0) end
        b:SetScript("OnClick", function() ShowTab(t[1]) end)
        nav[t[1]], prev = b, b
    end
    local close = Button(head, "×", 30, 30, "ghost"); close:SetPoint("RIGHT", -16, 0)
    close:SetLabelSize(16)
    close:SetScript("OnClick", function() GW:Toggle() end)

    local frameBorder = CreateFrame("Frame", nil, main); frameBorder:SetAllPoints(); frameBorder:SetFrameLevel(main:GetFrameLevel() + 20)
    Border(frameBorder, "ink")

    local builders = { home = BuildHome, rank = BuildRank, events = BuildEvents, alerts = BuildAlerts, members = BuildMembers, look = BuildLook }
    for _, t in ipairs(TABS) do builders[t[1]](NewPage(t[1], t.dark)) end
    BuildGate(NewPage("gate"))

    main:SetScript("OnShow", function(self)
        -- Première ouverture : polices réappliquées et textes réécrits une fois, au cas où une
        -- police n'était pas encore prête (sinon des libellés restent vides jusqu'au /reload).
        if not self.fontsChecked then
            self.fontsChecked = true
            C_Timer.After(.3, function()
                GW:Repaint()
                for _, fs in ipairs(allTexts) do
                    local t = fs:GetText()
                    if t and t ~= "" then fs:SetText(""); fs:SetText(t) end
                end
            end)
        end
        GW:RefreshEmblems(); GW:Refresh()
    end)
    GW:BuildMinimap()
    GW:BuildSettingsPanel()
    GW:ApplyWindowLook()
    ShowTab("home")
end

function GW:Toggle()
    if not main then GW:BuildUI() end
    if main:IsShown() then
        main:Hide()
    else
        if Look().anim and UIFrameFadeIn then UIFrameFadeIn(main, .15, 0, 1) else main:Show() end
        ShowTab(current)
    end
end

------------------------------------------------------------------------
-- Bouton de minicarte
------------------------------------------------------------------------
function GW:BuildMinimap()
    if GW.minimapButton then return end
    local b = CreateFrame("Button", "GuildWarhornMinimapButton", Minimap)
    GW.minimapButton = b
    b:SetSize(32, 32); b:SetFrameStrata("MEDIUM"); b:SetFrameLevel(8)
    b:RegisterForClicks("AnyUp"); b:RegisterForDrag("LeftButton")
    local icon = b:CreateTexture(nil, "ARTWORK"); icon:SetTexture(MEDIA .. "icone"); icon:SetSize(26, 26); icon:SetPoint("CENTER")
    local function place()
        local a = math.rad(GuildWarhornDB.settings.minimap or 225)
        local rad = (Minimap:GetWidth() / 2) + 6
        b:ClearAllPoints()
        b:SetPoint("CENTER", Minimap, "CENTER", math.cos(a) * rad, math.sin(a) * rad)
    end
    b:SetScript("OnDragStart", function(self)
        self:SetScript("OnUpdate", function()
            local mx, my = Minimap:GetCenter()
            local cx, cy = GetCursorPosition()
            local s = Minimap:GetEffectiveScale()
            local atan2 = math.atan2 or function(y, x) return math.atan(y, x) end
            GuildWarhornDB.settings.minimap = math.deg(atan2(cy / s - my, cx / s - mx))
            place()
        end)
    end)
    b:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
    b:SetScript("OnClick", function(_, btn)
        if btn == "RightButton" and IsInGuild() then GW:SendAlert("") else GW:Toggle() end
    end)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine("|c" .. GW:AccentHex() .. "Guild Warhorn|r")
        if IsInGuild() then
            GameTooltip:AddLine(L["Clic gauche : ouvrir"], 1, 1, 1)
            GameTooltip:AddLine(L["Clic droit : prévenir la guilde"], 1, 1, 1)
            GameTooltip:AddLine(L["Alertes de la guilde :"] .. " " .. (Alerts().enabled and L["activées"] or L["désactivées"]), .8, .8, .8)
        else
            GameTooltip:AddLine(L["Rejoins une guilde pour utiliser l'addon."], 1, 1, 1)
        end
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    place()
    b:SetShown(Look().minimapButton and true or false)
end

------------------------------------------------------------------------
-- Entrée dans Options > AddOns de Blizzard
------------------------------------------------------------------------
function GW:BuildSettingsPanel()
    if GW.settingsPanel or not (Settings and Settings.RegisterCanvasLayoutCategory) then return end
    local f = CreateFrame("Frame")
    local t = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge"); t:SetPoint("TOPLEFT", 16, -16); t:SetText("Guild Warhorn")
    local d = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight"); d:SetPoint("TOPLEFT", 16, -44); d:SetWidth(520); d:SetJustifyH("LEFT")
    d:SetText(L["Les réglages de l'addon (alertes et apparence) sont dans sa propre fenêtre."])
    local b1 = CreateFrame("Button", nil, f, "UIPanelButtonTemplate"); b1:SetSize(200, 26); b1:SetPoint("TOPLEFT", 16, -76); b1:SetText(L["Réglages des alertes"])
    b1:SetScript("OnClick", function() if SettingsPanel then HideUIPanel(SettingsPanel) end; GW:OpenTab("alerts") end)
    local b2 = CreateFrame("Button", nil, f, "UIPanelButtonTemplate"); b2:SetSize(200, 26); b2:SetPoint("LEFT", b1, "RIGHT", 10, 0); b2:SetText(L["Apparence"])
    b2:SetScript("OnClick", function() if SettingsPanel then HideUIPanel(SettingsPanel) end; GW:OpenTab("look") end)
    local cat = Settings.RegisterCanvasLayoutCategory(f, "Guild Warhorn")
    Settings.RegisterAddOnCategory(cat)
    GW.settingsPanel = f
end

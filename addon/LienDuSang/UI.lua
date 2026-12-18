-- Lien du Sang <LDS> — interface
-- Même direction artistique que le site : papier, encre, un seul rouge ;
-- titres en New Rocker, repères en Space Mono, texte en Inter.
-- Tout se repeint quand l'utilisateur change l'apparence (onglet Apparence).

local LDS = _G.LDS
local MEDIA = LDS.MEDIA

------------------------------------------------------------------------
-- Thèmes
------------------------------------------------------------------------
local PALETTES = {
    papier = { bg = { .925, .918, .902 }, panel = { .886, .875, .855 }, ink = { .07, .07, .07 },
               muted = { .37, .35, .33 }, line = { .07, .07, .07, .22 }, input = { 1, 1, 1, .55 }, grain = .10 },
    nuit   = { bg = { .031, .024, .027 }, panel = { .086, .020, .031 }, ink = { .965, .955, .955 },
               muted = { .62, .56, .58 }, line = { .36, .05, .09, 1 }, input = { 0, 0, 0, .55 }, grain = 0 },
}
local ACCENTS = {
    sang     = { .784, .063, .180 },
    ecarlate = { .925, .110, .200 },
    bordeaux = { .560, .035, .110 },
    or_      = { .700, .490, .080 },
    vert     = { .110, .500, .250 },
    bleu     = { .110, .330, .720 },
    violet   = { .430, .190, .680 },
}
local ACCENT_ORDER = {
    { "sang", "Sang" }, { "ecarlate", "Écarlate" }, { "bordeaux", "Bordeaux" }, { "or_", "Or" },
    { "vert", "Vert" }, { "bleu", "Bleu" }, { "violet", "Violet" },
}
LDS.PALETTES, LDS.ACCENTS = PALETTES, ACCENTS

local function Look() return LDS_DB.settings.look end
local function Alerts() return LDS_DB.settings.alerts end

-- dark = section toujours sombre (comme le classement sur le site)
-- En mode transparent, le texte passe en clair (avec ombre) pour rester lisible sur le jeu.
local function Pal(dark)
    local L = Look()
    local light = L.transparent and (L.transAlpha or 1) < .6
    local p = (dark or L.theme == "nuit" or light) and PALETTES.nuit or PALETTES.papier
    local a = ACCENTS[L.accent] or ACCENTS.sang
    p.accent = a
    if p == PALETTES.nuit and p._acc ~= L.accent then
        -- En thème sombre, panneaux et filets prennent une pointe de la couleur choisie.
        p._acc = L.accent
        p.panel = { .031 + a[1] * .07, .024 + a[2] * .07, .027 + a[3] * .07 }
        p.line = { a[1] * .46, a[2] * .46, a[3] * .46, 1 }
    end
    return p
end

-- Opacité appliquée aux fonds (fond de page, panneaux, champs).
local function BgAlpha(role)
    local L = Look()
    if not L.transparent then return 1 end
    local a = L.transAlpha or .35
    if role == "panel" or role == "input" then return math.min(1, a + .2) end
    return a
end
LDS.Pal = Pal

local function hex(c) return string.format("ff%02x%02x%02x", math.floor(c[1] * 255 + .5), math.floor(c[2] * 255 + .5), math.floor(c[3] * 255 + .5)) end
function LDS:AccentHex() return hex(Pal().accent) end

------------------------------------------------------------------------
-- Registre de peinture : chaque élément sait se repeindre.
------------------------------------------------------------------------
local skins = {}
local function Skin(fn) table.insert(skins, fn); fn() end

function LDS:Repaint()
    for _, fn in ipairs(skins) do fn() end
    if LDS.ApplyWindowLook then LDS:ApplyWindowLook() end
    if LDS.Refresh then LDS:Refresh() end
end

------------------------------------------------------------------------
-- Animations (réglables une par une dans l'onglet Apparence)
-- Elles passent toutes par les groupes d'animation du jeu : rien ne tourne en Lua à chaque image.
------------------------------------------------------------------------
-- kind : "Open" (fenêtre), "Border" (contour), "Tabs" (onglets), "Bars" (classement), "Alerts" (alertes).
local function AnimOn(kind)
    local lk = Look()
    return lk.anim and lk["anim" .. kind] ~= false
end
LDS.AnimOn = AnimOn

local function SetScaleAnim(a, fx, fy, tx, ty)
    if a.SetScaleFrom then a:SetScaleFrom(fx, fy); a:SetScaleTo(tx, ty)
    elseif a.SetFromScale then a:SetFromScale(fx, fy); a:SetToScale(tx, ty) end
end

-- Apparition en fondu, avec un léger zoom si « zoom » est donné.
local function FadeIn(region, dur, delay, zoom)
    local g = region.fadeIn
    if not g then
        g = region:CreateAnimationGroup()
        local a = g:CreateAnimation("Alpha"); a:SetFromAlpha(0); a:SetToAlpha(1); a:SetSmoothing("OUT")
        g.alpha = a
        if zoom then
            local sc = g:CreateAnimation("Scale"); SetScaleAnim(sc, zoom, zoom, 1, 1); sc:SetSmoothing("OUT"); g.scale = sc
        end
        if g.SetToFinalAlpha then g:SetToFinalAlpha(true) end
        g:SetScript("OnFinished", function() region:SetAlpha(1) end)
        g:SetScript("OnStop", function() region:SetAlpha(1) end)
        region.fadeIn = g
    end
    g:Stop()
    g.alpha:SetDuration(dur); g.alpha:SetStartDelay(delay or 0)
    if g.scale then g.scale:SetDuration(dur); g.scale:SetStartDelay(delay or 0) end
    region:SetAlpha(0)
    g:Play()
end

-- Disparition en fondu, puis la fenêtre se cache.
local function FadeOutHide(frame, dur)
    local g = frame.fadeOut
    if not g then
        g = frame:CreateAnimationGroup()
        local a = g:CreateAnimation("Alpha"); a:SetFromAlpha(1); a:SetToAlpha(0); a:SetDuration(dur); a:SetSmoothing("IN")
        if g.SetToFinalAlpha then g:SetToFinalAlpha(true) end
        g:SetScript("OnFinished", function() frame:Hide(); frame:SetAlpha(1) end)
        frame.fadeOut = g
    end
    g:Stop(); g:Play()
end

-- Barre de classement qui se remplit depuis la gauche.
local function GrowBar(tex)
    local g = tex.grow
    if not g then
        g = tex:CreateAnimationGroup()
        local sc = g:CreateAnimation("Scale"); SetScaleAnim(sc, .02, 1, 1, 1)
        sc:SetOrigin("LEFT", 0, 0); sc:SetDuration(.45); sc:SetSmoothing("OUT")
        tex.grow = g
    end
    g:Stop(); g:Play()
end

-- Contour animé de la fenêtre : une lumière fait le tour du cadre pendant que le bord « respire ».
-- Que des groupes d'animation du jeu, arrêtés dès que la fenêtre est fermée.
local COMET, COMET_SPEED = 150, 320   -- longueur de la lumière (pixels) et vitesse (pixels par seconde)

local function Gradient(t, orient, c, headAtMax)
    local a1, a2 = headAtMax and 0 or 1, headAtMax and 1 or 0
    if CreateColor and t.SetGradient and pcall(t.SetGradient, t, orient, CreateColor(c[1], c[2], c[3], a1), CreateColor(c[1], c[2], c[3], a2)) then return end
    if t.SetGradientAlpha then pcall(t.SetGradientAlpha, t, orient, c[1], c[2], c[3], a1, c[1], c[2], c[3], a2) end
end

local function AnimatedBorder(frame)
    local w, h = frame:GetWidth(), frame:GetHeight()
    -- Bord qui respire
    local glow = CreateFrame("Frame", nil, frame); glow:SetAllPoints(); glow:SetFrameLevel(frame:GetFrameLevel() + 22)
    glow:SetAlpha(0)
    local edges = {}
    for i = 1, 4 do edges[i] = glow:CreateTexture(nil, "OVERLAY"); edges[i]:SetTexture("Interface\\Buttons\\WHITE8X8") end
    edges[1]:SetPoint("TOPLEFT"); edges[1]:SetPoint("TOPRIGHT"); edges[1]:SetHeight(2)
    edges[2]:SetPoint("BOTTOMLEFT"); edges[2]:SetPoint("BOTTOMRIGHT"); edges[2]:SetHeight(2)
    edges[3]:SetPoint("TOPLEFT"); edges[3]:SetPoint("BOTTOMLEFT"); edges[3]:SetWidth(2)
    edges[4]:SetPoint("TOPRIGHT"); edges[4]:SetPoint("BOTTOMRIGHT"); edges[4]:SetWidth(2)
    local breathe = glow:CreateAnimationGroup(); breathe:SetLooping("BOUNCE")
    local b = breathe:CreateAnimation("Alpha"); b:SetFromAlpha(.2); b:SetToAlpha(.75); b:SetDuration(1.8); b:SetSmoothing("IN_OUT")

    -- Lumière qui fait le tour, dans le sens des aiguilles d'une montre : haut, droite, bas, gauche.
    local legs = {
        { "TOPLEFT",     0,  2, COMET, 6, w - COMET, 0,          "HORIZONTAL", true  },
        { "TOPRIGHT",    2,  0, 6, COMET, 0, -(h - COMET),       "VERTICAL",   false },
        { "BOTTOMRIGHT", 0, -2, COMET, 6, -(w - COMET), 0,       "HORIZONTAL", false },
        { "BOTTOMLEFT", -2,  0, 6, COMET, 0, h - COMET,          "VERTICAL",   true  },
    }
    local runner = { on = false }
    for i, L in ipairs(legs) do
        local c = CreateFrame("Frame", nil, frame); c:SetFrameLevel(frame:GetFrameLevel() + 23)
        c:SetSize(L[4], L[5]); c:SetPoint(L[1], L[2], L[3]); c:SetAlpha(0)
        local core = c:CreateTexture(nil, "OVERLAY", nil, 2); core:SetTexture("Interface\\Buttons\\WHITE8X8")
        local halo = c:CreateTexture(nil, "OVERLAY", nil, 1); halo:SetTexture("Interface\\Buttons\\WHITE8X8"); halo:SetAllPoints()
        if L[8] == "HORIZONTAL" then core:SetPoint("LEFT"); core:SetPoint("RIGHT"); core:SetHeight(2)
        else core:SetPoint("TOP"); core:SetPoint("BOTTOM"); core:SetWidth(2) end
        local dur = math.max(.6, math.abs(L[6] + L[7]) / COMET_SPEED)
        local g = c:CreateAnimationGroup()
        local mv = g:CreateAnimation("Translation"); mv:SetOffset(L[6], L[7]); mv:SetDuration(dur)
        local fi = g:CreateAnimation("Alpha"); fi:SetFromAlpha(0); fi:SetToAlpha(1); fi:SetDuration(.2)
        local fo = g:CreateAnimation("Alpha"); fo:SetFromAlpha(1); fo:SetToAlpha(0); fo:SetDuration(.25); fo:SetStartDelay(dur - .25)
        g:SetScript("OnFinished", function() if runner.on then runner[i % 4 + 1].g:Play() end end)
        runner[i] = { g = g, core = core, halo = halo, orient = L[8], head = L[9] }
    end

    function runner:Paint()
        local a = Pal().accent
        local light = { a[1] + (1 - a[1]) * .35, a[2] + (1 - a[2]) * .35, a[3] + (1 - a[3]) * .35 }
        for _, e in ipairs(edges) do e:SetVertexColor(a[1], a[2], a[3], 1) end
        for i = 1, 4 do
            Gradient(self[i].core, self[i].orient, light, self[i].head)
            Gradient(self[i].halo, self[i].orient, { a[1], a[2], a[3] }, self[i].head)
            self[i].halo:SetAlpha(.35)
        end
    end
    function runner:Run(on)
        on = on and true or false
        if on == self.on then return end
        self.on = on
        if on then breathe:Play(); self[1].g:Play()
        else breathe:Stop(); for i = 1, 4 do self[i].g:Stop() end end
    end
    Skin(function()
        runner:Paint()
        runner:Run(frame:IsShown() and AnimOn("Border"))
    end)
    return runner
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
-- un texte affiché à ce moment-là peut rester vide jusqu'au /reload (ex. « Montée » en 1.4.x).
-- On les charge dès le chargement de l'addon, hors de l'écran, avec tous les caractères utilisés.
do
    local pre = CreateFrame("Frame", nil, UIParent)
    pre:SetSize(10, 10); pre:SetPoint("TOP", UIParent, "BOTTOM", 0, -9000)
    for _, path in pairs(FONTS) do
        local fs = pre:CreateFontString(nil, "OVERLAY")
        fs:SetAllPoints(pre)
        if pcall(fs.SetFont, fs, path, 12, "") then
            fs:SetText("AaBbÉéÈèÊêÀàÇçÔôÛûÎîŒœ 0123456789 ·«»'?!:%")
        end
    end
end
local function ApplyFont(obj, path, size)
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
LDS.Upper = Upper

-- role : "ink", "muted", "accent", "white"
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
    local t = Text(row, "bold", 12, "ink", dark); t:SetPoint("TOPLEFT", 0, -3); t:SetWidth(280); t:SetText(label)
    if desc then local d = Text(row, "body", 10, "muted", dark); d:SetPoint("TOPLEFT", 0, -19); d:SetWidth(280); d:SetText(desc) end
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
        set(not get()); LDS:Repaint()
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
        b:SetScript("OnClick", function() set(o[1]); LDS:Repaint() end)
        b.value = o[1]
        table.insert(f.btns, b); prev = b
    end
    Skin(function() for _, b in ipairs(f.btns) do b.active = (get() == b.value); b:Paint() end end)
    return f
end

-- Choix de la couleur en pastilles colorées.
local function ColorChoice(parent, label, dark)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(330, 52)
    local t = Text(f, "mono", 9, "muted", dark); t:SetPoint("TOPLEFT"); t:SetText(Upper(label))
    f.name = Text(f, "mono", 9, "ink", dark, "RIGHT"); f.name:SetPoint("TOPRIGHT")
    f.sw = {}
    for i, o in ipairs(ACCENT_ORDER) do
        local b = CreateFrame("Button", nil, f)
        b:SetSize(40, 28); b:SetPoint("TOPLEFT", (i - 1) * 47, -16)
        b:EnableMouse(true); b:RegisterForClicks("LeftButtonUp")
        local c = ACCENTS[o[1]]
        local sw = b:CreateTexture(nil, "ARTWORK"); sw:SetTexture("Interface\\Buttons\\WHITE8X8")
        sw:SetPoint("TOPLEFT", 3, -3); sw:SetPoint("BOTTOMRIGHT", -3, 3); sw:SetVertexColor(c[1], c[2], c[3], 1)
        Border(b, "line", dark, 2)
        b.key = o[1]
        b:SetScript("OnClick", function() Look().accent = o[1]; LDS:Repaint() end)
        b:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:AddLine(o[2]); GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        f.sw[i] = b
    end
    Skin(function()
        for i, b in ipairs(f.sw) do
            local on = Look().accent == b.key
            SetBorderRole(b, "ink", dark)
            for _, tx in ipairs(b.border) do tx:SetShown(on) end
            if on then f.name:SetText(Upper(ACCENT_ORDER[i][2])) end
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
        if math.abs(val - get()) > .001 then set(val); LDS:Repaint() end
    end)
    f.slider = s
    return f
end

------------------------------------------------------------------------
-- Fenêtre « copier un lien »
------------------------------------------------------------------------
local copy
function LDS:ShowCopy(title, url)
    if not copy then
        copy = CreateFrame("Frame", "LDSCopyFrame", UIParent)
        copy:SetSize(420, 132); copy:SetPoint("CENTER", 0, 180); copy:SetFrameStrata("FULLSCREEN_DIALOG")
        copy:EnableMouse(true)
        Background(copy); Border(copy, "ink")
        local bar = Fill(copy, "ARTWORK", "accent"); bar:SetPoint("TOPLEFT"); bar:SetPoint("TOPRIGHT"); bar:SetHeight(4)
        copy.kicker = Text(copy, "mono", 9, "muted"); copy.kicker:SetPoint("TOPLEFT", 18, -18); copy.kicker:SetText("CTRL+C POUR COPIER, PUIS COLLE DANS TON NAVIGATEUR")
        copy.title = Text(copy, "disp", 24, "accent"); copy.title:SetPoint("TOPLEFT", 18, -32)
        copy.box = Input(copy, 384); copy.box:SetPoint("TOPLEFT", 18, -76)
        copy.box:SetScript("OnEscapePressed", function() copy:Hide() end)
        copy.box:SetScript("OnKeyUp", function(_, key) if key == "C" and IsControlKeyDown() then copy:Hide(); LDS:Print("Lien copié.") end end)
        local close = Button(copy, "Fermer", 70, 22, "ghost"); close:SetPoint("TOPRIGHT", -12, -12)
        close:SetScript("OnClick", function() copy:Hide() end)
        tinsert(UISpecialFrames, "LDSCopyFrame")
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
function LDS:ShowAlertPopup(a)
    if not popup then
        popup = CreateFrame("Frame", "LDSAlertPopup", UIParent)
        popup:SetSize(PW, 220); popup:SetPoint("TOP", 0, -120); popup:SetFrameStrata("DIALOG")
        popup:SetMovable(true); popup:EnableMouse(true); popup:RegisterForDrag("LeftButton"); popup:SetClampedToScreen(true)
        popup:SetScript("OnDragStart", popup.StartMoving)
        popup:SetScript("OnDragStop", function(self) self:StopMovingOrSizing(); if self.SetUserPlaced then self:SetUserPlaced(false) end end)
        Background(popup); Border(popup, "ink")
        local bar = Fill(popup, "ARTWORK", "accent"); bar:SetPoint("TOPLEFT"); bar:SetPoint("TOPRIGHT"); bar:SetHeight(5)
        -- Bordure de couleur qui clignote trois fois à l'arrivée de l'alerte.
        popup.glow = CreateFrame("Frame", nil, popup)
        popup.glow:SetPoint("TOPLEFT", -3, 3); popup.glow:SetPoint("BOTTOMRIGHT", 3, -3)
        Border(popup.glow, "accent", false, 3); popup.glow:SetAlpha(0)
        popup.pulse = popup.glow:CreateAnimationGroup()
        for i = 1, 3 do
            local up = popup.pulse:CreateAnimation("Alpha"); up:SetFromAlpha(0); up:SetToAlpha(1); up:SetDuration(.28); up:SetOrder(i * 2 - 1)
            local dn = popup.pulse:CreateAnimation("Alpha"); dn:SetFromAlpha(1); dn:SetToAlpha(0); dn:SetDuration(.28); dn:SetOrder(i * 2)
        end
        local emb = popup:CreateTexture(nil, "ARTWORK"); emb:SetTexture(MEDIA .. "embleme-blanc"); emb:SetSize(64, 64); emb:SetPoint("TOPRIGHT", -16, -18)
        Skin(function() local p = Pal(); emb:SetVertexColor(p.accent[1], p.accent[2], p.accent[3], .9) end)

        popup.kicker = Text(popup, "mono", 9, "muted"); popup.kicker:SetPoint("TOPLEFT", 20, -20)
        popup.name = Text(popup, "disp", 30, "accent"); popup.name:SetPoint("TOPLEFT", 20, -34)
        popup.name:SetWordWrap(false); popup.name:SetWidth(PW - 120)
        popup.verb = Text(popup, "body", 11, "muted"); popup.verb:SetPoint("TOPLEFT", popup.name, "BOTTOMLEFT", 1, -4)
        popup.verb:SetText("est attaqué")

        popup.place = Text(popup, "bold", 15, "ink"); popup.place:SetPoint("TOPLEFT", popup.verb, "BOTTOMLEFT", 0, -12)
        popup.place:SetWidth(PW - 40); popup.place:SetWordWrap(false)
        popup.area = Text(popup, "body", 11, "muted"); popup.area:SetPoint("TOPLEFT", popup.place, "BOTTOMLEFT", 0, -3)
        popup.area:SetWidth(PW - 40); popup.area:SetWordWrap(false)
        popup.coords = Text(popup, "mono", 9, "muted"); popup.coords:SetPoint("TOPLEFT", popup.area, "BOTTOMLEFT", 0, -4)
        popup.note = Text(popup, "body", 12, "ink"); popup.note:SetPoint("TOPLEFT", popup.coords, "BOTTOMLEFT", 0, -10)
        popup.note:SetWidth(PW - 40)
        if popup.note.SetMaxLines then popup.note:SetMaxLines(3) end

        popup.go = Button(popup, "J'arrive", 150, 34, "accent"); popup.go:SetPoint("BOTTOMLEFT", 20, 18)
        popup.map = Button(popup, "Voir la carte", 120, 34, "ghost"); popup.map:SetPoint("LEFT", popup.go, "RIGHT", 8, 0)
        popup.no = Button(popup, "Pas dispo", 94, 34, "ghost"); popup.no:SetPoint("LEFT", popup.map, "RIGHT", 8, 0)
        popup.no:SetScript("OnClick", function() popup:Hide() end)
    end
    popup.alert = a
    popup:Show()

    -- Nom : une seule ligne, police réduite si le nom est long.
    local size = 30
    popup.name:SetText(LDS.Short(LDS:DisplayName(a.from)))
    SetFont(popup.name, "disp", size)
    while size > 16 and (popup.name:GetStringWidth() or 0) > PW - 120 do
        size = size - 2; SetFont(popup.name, "disp", size)
    end
    popup.name.size = size

    local main, area, coords = LDS:Place(a)
    popup.kicker:SetText("APPEL AUX ARMES · " .. date("%Hh%M", a.t or time()))
    popup.place:SetText(main)
    popup.area:SetText(area ~= "" and area or " ")
    popup.coords:SetText(coords ~= "" and ("COORDONNÉES " .. coords) or "POSITION EXACTE INDISPONIBLE ICI")
    local note = a.note and strtrim(a.note) or ""
    popup.note:SetText(note ~= "" and ("« " .. note .. " »") or "")
    popup.note:SetShown(note ~= "")

    -- Hauteur ajustée au contenu : rien ne se chevauche.
    local h = 20 + 14 + (popup.name:GetStringHeight() or 30) + 4 + 14 + 12 + 18 + 3 + 14 + 4 + 12
    if note ~= "" then h = h + 10 + (popup.note:GetStringHeight() or 16) end
    popup:SetHeight(math.max(200, h + 18 + 34 + 20))

    popup.go:SetScript("OnClick", function() LDS:OnMyWay(a); LDS:StartArrow(a); popup:Hide() end)
    popup.map:SetScript("OnClick", function() LDS:ShowOnMap(a) end)
    popup.map:SetShown(tonumber(a.mapID) ~= nil and tonumber(a.x) ~= nil)
    if AnimOn("Alerts") then
        FadeIn(popup, .22, 0, .94)
        popup.pulse:Stop(); popup.pulse:Play()
    end
    C_Timer.After(45, function() if popup.alert == a then popup:Hide() end end)
end

------------------------------------------------------------------------
-- Flèche de direction vers une alerte (« J'arrive ») : montre où aller et à quelle distance.
------------------------------------------------------------------------
local arrow
local ARRIVED = 12            -- mètres : considéré arrivé
local ARROW_MAX_TIME = 10 * 60 -- la flèche disparaît seule au bout de 10 minutes

-- Position de la cible dans la carte du joueur, en mètres : vers l'est (dx) et vers le sud (dy).
local function targetOffset(t)
    if not (C_Map and C_Map.GetBestMapForUnit and C_Map.GetPlayerMapPosition) then return end
    local okM, pmap = pcall(C_Map.GetBestMapForUnit, "player"); if not okM or not pmap then return end
    local okP, ppos = pcall(C_Map.GetPlayerMapPosition, pmap, "player"); if not okP or not ppos then return end
    local px, py = ppos:GetXY()
    if not px or (issecretvalue and issecretvalue(px)) then return end
    local tx, ty
    if pmap == t.mapID then
        tx, ty = t.x, t.y
    else
        if not (C_Map.GetWorldPosFromMapPos and C_Map.GetMapPosFromWorldPos and CreateVector2D) then return end
        local ok1, cont, world = pcall(C_Map.GetWorldPosFromMapPos, t.mapID, CreateVector2D(t.x, t.y))
        if not ok1 or not cont or not world then return end
        local ok2, _, mpos = pcall(C_Map.GetMapPosFromWorldPos, cont, world, pmap)
        if not ok2 or not mpos then return end
        tx, ty = mpos:GetXY()
    end
    local okS, w, h = pcall(C_Map.GetMapWorldSize, pmap)
    if not okS or not w or w == 0 or not h or h == 0 then return end
    return (tx - px) * w, (ty - py) * h
end

local function BuildArrow()
    arrow = CreateFrame("Frame", "LDSArrow", UIParent)
    arrow:SetSize(150, 104); arrow:SetFrameStrata("HIGH")
    arrow:SetMovable(true); arrow:EnableMouse(true); arrow:RegisterForDrag("LeftButton"); arrow:SetClampedToScreen(true)
    local pos = LDS_DB.settings.look.arrowPos
    if pos then arrow:SetPoint("CENTER", UIParent, "BOTTOMLEFT", pos[1], pos[2]) else arrow:SetPoint("TOP", 0, -150) end
    arrow:SetScript("OnDragStart", arrow.StartMoving)
    arrow:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local x, y = self:GetCenter(); LDS_DB.settings.look.arrowPos = { x, y }
    end)
    arrow:SetScript("OnMouseUp", function(_, btn) if btn == "RightButton" then arrow:Hide() end end)
    arrow.tex = arrow:CreateTexture(nil, "ARTWORK"); arrow.tex:SetTexture(MEDIA .. "fleche"); arrow.tex:SetSize(56, 56)
    arrow.tex:SetPoint("TOP", 0, 0)
    arrow.dist = Text(arrow, "disp", 18, "white", true, "CENTER"); arrow.dist:SetPoint("TOP", arrow.tex, "BOTTOM", 0, -2)
    arrow.label = Text(arrow, "body", 10, "white", true, "CENTER"); arrow.label:SetPoint("TOP", arrow.dist, "BOTTOM", 0, -2)
    arrow.label:SetWidth(150); arrow.label:SetWordWrap(false)
    Skin(function() local a = Pal().accent; arrow.tex:SetVertexColor(a[1], a[2], a[3]) end)
    local acc = 0
    arrow:SetScript("OnUpdate", function(self, elapsed)
        acc = acc + elapsed
        if acc < .05 then return end
        acc = 0
        local t = self.target
        if not t or GetTime() - t.started > ARROW_MAX_TIME then self:Hide(); return end
        local dx, dy = targetOffset(t)
        local facing = GetPlayerFacing and GetPlayerFacing()
        if not dx or not facing or (issecretvalue and issecretvalue(facing)) then
            self.tex:SetAlpha(.25); self.tex:SetRotation(0)
            self.dist:SetText("?"); self.label:SetText("Direction indisponible ici")
            return
        end
        local dist = math.sqrt(dx * dx + dy * dy)
        if dist <= ARRIVED then
            self.tex:SetAlpha(1); self.tex:SetRotation(0)
            self.dist:SetText("Arrivé !"); self.label:SetText(t.who .. " · " .. t.place)
            if not t.arrivedAt then t.arrivedAt = GetTime() elseif GetTime() - t.arrivedAt > 4 then self:Hide() end
            return
        end
        -- Cap à suivre (sens des aiguilles depuis le nord), moins l'orientation du personnage.
        local bearing = math.atan2(dx, -dy)
        self.tex:SetAlpha(1)
        self.tex:SetRotation(-(bearing + facing))
        self.dist:SetText(math.floor(dist + .5) .. " m")
        self.label:SetText(t.who .. " · " .. t.place)
    end)
    arrow:Hide()
end

function LDS:StartArrow(a)
    local mapID, x, y = tonumber(a.mapID), tonumber(a.x), tonumber(a.y)
    if not (mapID and x and y) then return LDS:Print("Position exacte inconnue : pas de flèche pour cette alerte.") end
    if not arrow then BuildArrow() end
    arrow.target = { mapID = mapID, x = x / 100, y = y / 100, place = (LDS:Place(a)), who = LDS.Short(LDS:DisplayName(a.from)), started = GetTime() }
    arrow:Show()
    LDS:Print("Flèche affichée : suis-la jusqu'à " .. arrow.target.who .. ". Clic droit dessus pour la fermer.")
end

function LDS:StopArrow() if arrow then arrow:Hide() end end

------------------------------------------------------------------------
-- Mini-barre : ton rang de la semaine et l'objectif de la guilde, sans ouvrir la fenêtre.
------------------------------------------------------------------------
local mini
local function BuildMini()
    mini = CreateFrame("Button", "LDSMiniBar", UIParent)
    mini:SetSize(214, 40); mini:SetFrameStrata("MEDIUM")
    mini:SetMovable(true); mini:EnableMouse(true); mini:RegisterForDrag("LeftButton"); mini:SetClampedToScreen(true)
    mini:RegisterForClicks("LeftButtonUp")
    local pos = LDS_DB.settings.look.miniPos
    if pos then mini:SetPoint("CENTER", UIParent, "BOTTOMLEFT", pos[1], pos[2]) else mini:SetPoint("TOP", 0, -24) end
    mini:SetScript("OnDragStart", mini.StartMoving)
    mini:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local x, y = self:GetCenter(); LDS_DB.settings.look.miniPos = { x, y }
    end)
    mini:SetScript("OnClick", function() LDS:OpenTab("rank") end)
    local bg = Fill(mini, "BACKGROUND", "bg"); bg:SetAllPoints()
    Skin(function() local pl = Pal(); bg:SetVertexColor(pl.bg[1], pl.bg[2], pl.bg[3], math.max(.35, BgAlpha("page"))) end)
    Border(mini, "line")
    mini.rank = Text(mini, "disp", 20, "accent", false, "CENTER"); mini.rank:SetPoint("LEFT", 8, 0); mini.rank:SetWidth(42)
    mini.top = Text(mini, "mono", 9, "ink"); mini.top:SetPoint("TOPLEFT", 54, -7); mini.top:SetWidth(152); mini.top:SetWordWrap(false)
    mini.goal = Text(mini, "mono", 8, "muted"); mini.goal:SetPoint("TOPLEFT", 54, -20); mini.goal:SetWidth(152); mini.goal:SetWordWrap(false)
    mini.track = Fill(mini, "ARTWORK", "line"); mini.track:SetPoint("BOTTOMLEFT", 54, 6); mini.track:SetSize(152, 3)
    mini.bar = Fill(mini, "OVERLAY", "accent"); mini.bar:SetPoint("LEFT", mini.track, "LEFT"); mini.bar:SetHeight(3)
    mini:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:AddLine("Lien du Sang")
        GameTooltip:AddLine("Ton rang au classement Général de la semaine et l'objectif de la guilde.", 1, 1, 1, true)
        GameTooltip:AddLine("Clic : ouvrir le classement · glisser : déplacer", .8, .8, .8)
        GameTooltip:Show()
    end)
    mini:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

function LDS:UpdateMiniBar()
    local on = LDS_DB and LDS_DB.settings and LDS_DB.settings.look.miniBar ~= false and IsInGuild() and LDS:IsMember()
    if not on then if mini then mini:Hide() end return end
    if not mini then BuildMini() end
    local list = LDS:Ranking("pts", "W")
    local pos, val, n = nil, 0, 0
    for i, e in ipairs(list) do
        if (e.value or 0) > 0 then n = n + 1 end
        if LDS:IsMe(e.full) then pos, val = i, e.value or 0 end
    end
    if pos and val > 0 then
        mini.rank:SetText(pos == 1 and "1er" or (pos .. "e"))
        mini.top:SetText(Upper("Général · " .. LDS:FormatValue("pts", val) .. " · sur " .. n))
    else
        mini.rank:SetText("–")
        mini.top:SetText(Upper("Pas encore classé cette semaine"))
    end
    local gk, target, sum, done, auto = LDS:Goal()
    local gl = "Général"; for _, b in ipairs(LDS.BOARDS) do if b.key == gk then gl = b.label end end
    mini.goal:SetText(Upper((auto and "Défi " or "Objectif ") .. gl .. " : " .. LDS:GoalText(gk, sum) .. " / " .. LDS:GoalText(gk, target) .. (done and " ✓" or "")))
    mini.bar:SetWidth(math.max(2, math.min(152, 152 * sum / math.max(1, target))))
    mini:Show()
end

------------------------------------------------------------------------
-- Fenêtre principale
------------------------------------------------------------------------
local W, H, HEAD = 780, 540, 58
local main, nav, pages = nil, {}, {}

-- Plusieurs messages arrivent souvent à la suite (stats de toute la guilde) : on regroupe
-- les demandes de rafraîchissement en un seul, et rien n'est calculé fenêtre fermée.
local RefreshNow
local refreshQueued = false
function LDS:WindowShown() return main ~= nil and main:IsShown() end
function LDS:Refresh()
    if not main or not main:IsShown() or refreshQueued then return end
    refreshQueued = true
    C_Timer.After(.15, function()
        refreshQueued = false
        if main and main:IsShown() then RefreshNow() end
    end)
end
local current = "home"

local TABS = {
    { "home",    "Accueil" },
    { "rank",    "Classement", dark = true },
    { "events",  "Sorties" },
    { "dispo",   "Dispo" },
    { "alerts",  "Alertes" },
    { "members", "Membres" },
    { "look",    "Apparence" },
}

local function ShowTab(key)
    if LDS.HideCard then LDS:HideCard() end
    if not LDS:IsMember() then key = "gate"
    elseif key == "gate" or not pages[key] then key = LDS.lastTab or "home" end
    if key ~= "gate" then LDS.lastTab = key end
    local prev = current
    current = key
    for k, p in pairs(pages) do p:SetShown(k == key) end
    for k, b in pairs(nav) do b.active = (k == key); b:SetShown(key ~= "gate"); b:Paint() end
    if key ~= "rank" and pages.rank then pages.rank.animSig = nil end
    if prev ~= key and pages[key] and main and main:IsShown() and AnimOn("Tabs") then FadeIn(pages[key], .16) end
    if RefreshNow then RefreshNow() end
end
LDS.ShowTab = function(_, key) ShowTab(key) end

function LDS:OpenTab(key)
    if not main then LDS:BuildUI() end
    if not main:IsShown() then LDS:Toggle() end
    ShowTab(key)
end

function LDS:OpenHonor()
    if not main then LDS:BuildUI() end
    pages.rank.period, pages.rank.offset = "H", 0
    LDS:OpenTab("rank")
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
    return k, t
end

local MONTHS = { "JANV", "FÉVR", "MARS", "AVR", "MAI", "JUIN", "JUIL", "AOÛT", "SEPT", "OCT", "NOV", "DÉC" }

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

-- Emblème posé sur un anneau et un halo, comme sur le site.
local function Emblem(p, cx, cy, size, dark)
    local halo = p:CreateTexture(nil, "ARTWORK", nil, 1); halo:SetTexture(MEDIA .. "halo"); halo:SetSize(size, size); halo:SetPoint("CENTER", p, "TOPLEFT", cx, cy)
    local ring = p:CreateTexture(nil, "ARTWORK", nil, 2); ring:SetTexture(MEDIA .. "anneau"); ring:SetSize(size, size); ring:SetPoint("CENTER", p, "TOPLEFT", cx, cy)
    local emb = p:CreateTexture(nil, "ARTWORK", nil, 3); emb:SetTexture(MEDIA .. "embleme-blanc"); emb:SetSize(size * .82, size * .82); emb:SetPoint("CENTER", p, "TOPLEFT", cx, cy - 4)
    Skin(function()
        local pl = Pal(dark)
        halo:SetVertexColor(pl.accent[1], pl.accent[2], pl.accent[3], .45)
        ring:SetVertexColor(pl.ink[1], pl.ink[2], pl.ink[3], .25)
        emb:SetVertexColor(pl.ink[1], pl.ink[2], pl.ink[3], 1)
    end)
end

-- RÉSERVÉ AUX MEMBRES --------------------------------------------------
local function BuildGate(p)
    Header(p, "Addon de guilde", "Réservé aux membres", -40)
    local lead = Text(p, "body", 13, "ink"); lead:SetPoint("TOPLEFT", 36, -124); lead:SetWidth(380)
    lead:SetText("Cet addon est réservé aux membres de la guilde Lien du Sang <LDS>, guilde Horde de WoW Forever.")
    p.status = Text(p, "body", 12, "muted"); p.status:SetPoint("TOPLEFT", 36, -176); p.status:SetWidth(380)
    local lead2 = Text(p, "body", 13, "ink"); lead2:SetPoint("TOPLEFT", 36, -222); lead2:SetWidth(380)
    lead2:SetText("Tu veux nous rejoindre ? Passe sur le Discord et présente-toi : un officier t'invitera en jeu. Le recrutement est ouvert à toutes les classes et à tous les niveaux.")
    local d = Button(p, "Rejoindre le Discord", 200, 38, "accent"); d:SetPoint("TOPLEFT", 36, -300)
    d:SetScript("OnClick", function() LDS:ShowCopy("Discord de Lien du Sang", LDS.DISCORD) end)
    local s = Button(p, "Voir le site", 130, 38, "ghost"); s:SetPoint("LEFT", d, "RIGHT", 10, 0)
    s:SetScript("OnClick", function() LDS:ShowCopy("Site de Lien du Sang", LDS.SITE) end)
    local url = Text(p, "mono", 10, "muted"); url:SetPoint("TOPLEFT", 36, -352); url:SetText(Upper((LDS.DISCORD:gsub("https://", ""))))
    Emblem(p, 594, -210, 270)
end

-- ACCUEIL --------------------------------------------------------------
local function BuildHome(p)
    Header(p, "Guilde Horde · WoW Forever", "Lien du Sang", -34)
    local lead = Text(p, "body", 13, "ink"); lead:SetPoint("TOPLEFT", 36, -112); lead:SetWidth(380)
    lead:SetText("PvP sauvage, donjons et raids, sans horaires imposés. Recrutement ouvert à toutes les classes et à tous les niveaux.")

    local d = Button(p, "Discord de la guilde", 176, 36, "accent"); d:SetPoint("TOPLEFT", 36, -166)
    d:SetScript("OnClick", function() LDS:ShowCopy("Discord de la guilde", LDS.DISCORD) end)
    local s = Button(p, "Site et classement", 160, 36, "ghost"); s:SetPoint("LEFT", d, "RIGHT", 10, 0)
    s:SetScript("OnClick", function() LDS:ShowCopy("Site de la guilde", LDS.SITE) end)

    local msg = Input(p, 250, "Message à la guilde"); msg:SetPoint("TOPLEFT", 36, -246); msg:SetMaxLetters(200)
    local mg = Button(p, "Guilde", 66, 28, "ghost"); mg:SetPoint("LEFT", msg, "RIGHT", 8, 0)
    mg:SetScript("OnClick", function() LDS:SendGuildMessage(msg:GetText(), true, false); msg:SetText("") end)
    local md = Button(p, "+ Discord", 84, 28, "accent"); md:SetPoint("LEFT", mg, "RIGHT", 6, 0)
    md:SetScript("OnClick", function() LDS:SendGuildMessage(msg:GetText(), true, true); msg:SetText("") end)
    msg:SetScript("OnEnterPressed", function(self) LDS:SendGuildMessage(self:GetText(), true, false); self:SetText(""); self:ClearFocus() end)
    local hint = Text(p, "body", 10, "muted"); hint:SetPoint("TOPLEFT", 36, -282); hint:SetWidth(420)
    hint:SetText("« + Discord » le publie aussi sur le Discord, à la prochaine mise à jour du site (une fois par jour, le soir).")

    Emblem(p, 594, -170, 250)

    -- Nouvelle version disponible
    p.newer = Text(p, "mono", 9, "accent", false, "RIGHT"); p.newer:SetPoint("TOPRIGHT", -36, -30); p.newer:SetWidth(360)

    -- Objectif de la guilde (barre commune, en direct) et progression vers le prochain titre
    p.goalK = Text(p, "mono", 9, "muted"); p.goalK:SetPoint("TOPLEFT", 36, -318)
    p.goalV = Text(p, "mono", 9, "ink", false, "RIGHT"); p.goalV:SetPoint("TOPRIGHT", p, "TOPLEFT", 456, -318); p.goalV:SetWidth(200)
    p.goalTrack = Fill(p, "ARTWORK", "line"); p.goalTrack:SetPoint("TOPLEFT", 36, -333); p.goalTrack:SetSize(420, 6)
    p.goalBar = Fill(p, "OVERLAY", "accent"); p.goalBar:SetPoint("LEFT", p.goalTrack, "LEFT"); p.goalBar:SetHeight(6)
    p.titleL = Text(p, "mono", 9, "muted"); p.titleL:SetPoint("TOPLEFT", 36, -350); p.titleL:SetWidth(420); p.titleL:SetWordWrap(false)
    p.titleTrack = Fill(p, "ARTWORK", "line"); p.titleTrack:SetPoint("TOPLEFT", 36, -365); p.titleTrack:SetSize(420, 3)
    p.titleBar = Fill(p, "OVERLAY", "accent"); p.titleBar:SetPoint("LEFT", p.titleTrack, "LEFT"); p.titleBar:SetHeight(3)
    -- Ta course : ton rang de la semaine au Général, avec les joueurs juste au-dessus et juste en dessous.
    p.raceK = Text(p, "mono", 9, "muted"); p.raceK:SetPoint("TOPLEFT", 36, -384); p.raceK:SetWidth(420); p.raceK:SetWordWrap(false)
    p.race = {}
    for i = 1, 5 do
        local t = Text(p, "mono", 9, "ink"); t:SetPoint("TOPLEFT", 36, -386 - i * 14); t:SetWidth(420); t:SetWordWrap(false)
        p.race[i] = t
    end
    p.goalParts = { p.goalK, p.goalV, p.goalTrack, p.goalBar, p.titleL, p.titleTrack, p.titleBar, p.raceK, p.race[1], p.race[2], p.race[3], p.race[4], p.race[5] }

    -- Officiers : régler l'objectif de la semaine sans commande.
    p.goalEdit = Button(p, "Modifier l'objectif", 130, 22, "ghost"); p.goalEdit:SetPoint("TOPLEFT", 470, -312)
    local ed = CreateFrame("Frame", nil, p); ed:SetSize(708, 40); ed:SetPoint("TOPLEFT", 36, -320); ed:Hide()
    p.goalEditor = ed
    local GOAL_CHOICES = { { "pts", "Général", "PTS" }, { "lvl", "Leveling", "NIVEAUX" }, { "hk", "PvP", "VICTOIRES" }, { "sec", "Temps de jeu", "HEURES" } }
    ed.chips, ed.key = {}, "pts"
    local prev
    for _, c in ipairs(GOAL_CHOICES) do
        local b = Button(ed, c[2], 80, 26, "chip")
        b:SetWidth(math.max(70, math.floor((b.text:GetStringWidth() or 50) + 26)))
        if prev then b:SetPoint("LEFT", prev, "RIGHT", 4, 0) else b:SetPoint("LEFT", ed, "LEFT", 0, 0) end
        b:SetScript("OnClick", function()
            -- Nouvelle catégorie : on propose sa cible habituelle (et non le nombre de l'ancienne catégorie).
            ed.key = c[1]
            local t = LDS.AutoTargetFor and LDS:AutoTargetFor(c[1]) or 0
            ed.num:SetText(tostring(c[1] == "sec" and math.floor(t / 3600) or t))
            ed:Paint()
        end)
        b.key, b.unit = c[1], c[3]
        ed.chips[#ed.chips + 1] = b; prev = b
    end
    ed.num = Input(ed, 76, nil); ed.num:SetPoint("LEFT", prev, "RIGHT", 10, 0); ed.num:SetNumeric(true); ed.num:SetMaxLetters(6)
    ed.unit = Text(ed, "mono", 9, "muted"); ed.unit:SetPoint("LEFT", ed.num, "RIGHT", 6, 0)
    ed.ok = Button(ed, "Valider", 70, 26, "accent"); ed.ok:SetPoint("LEFT", ed.num, "RIGHT", 70, 0)
    ed.cancel = Button(ed, "Annuler", 64, 26, "ghost"); ed.cancel:SetPoint("LEFT", ed.ok, "RIGHT", 4, 0)
    function ed:Paint()
        for _, b in ipairs(self.chips) do
            b.active = (b.key == self.key); b:Paint()
            if b.active then self.unit:SetText(b.unit) end
        end
    end
    local function closeEditor() ed:Hide(); ed.num:ClearFocus(); RefreshNow() end
    p.goalEdit:SetScript("OnClick", function()
        local k, target = LDS:Goal()
        ed.key = k
        ed.num:SetText(tostring(k == "sec" and math.floor(target / 3600) or target))
        ed:Paint(); ed:Show(); ed.num:SetFocus(); RefreshNow()
    end)
    ed.cancel:SetScript("OnClick", closeEditor)
    local function validate()
        local n = tonumber(ed.num:GetText())
        if not n or n <= 0 then return LDS:Print("Entre un nombre plus grand que 0.") end
        LDS:SetGoal(ed.key, ed.key == "sec" and n * 3600 or n)
        LDS:Print("Nouvel objectif de la semaine : " .. LDS:GoalText(ed.key, ed.key == "sec" and n * 3600 or n) .. ".")
        closeEditor()
    end
    ed.ok:SetScript("OnClick", validate)
    ed.num:SetScript("OnEnterPressed", validate)

    -- Bande de chiffres
    local band = CreateFrame("Frame", nil, p); band:SetPoint("BOTTOMLEFT"); band:SetPoint("BOTTOMRIGHT"); band:SetHeight(92)
    local bb = Fill(band, "BACKGROUND", "accent"); bb:SetAllPoints()
    p.stats = {}
    local labels = { "membres", "classés cette semaine", "ton rang cette semaine" }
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
local HONOR_ROWS = 6
local DESC = {
    pts = "Classement général : niveaux, victoires PvP, heures de jeu, renforts et sorties.",
    lvl = "Niveaux gagnés cette semaine. En total : le niveau actuel du personnage.",
    hk = "Victoires honorables : joueurs ennemis tués en PvP.",
    sec = "Temps de jeu du personnage, le même que la commande /played.",
    deaths = "Nombre de morts, en PvP comme en PvE.",
}
-- Ce que « Total » veut dire pour chaque catégorie.
local TOTAL_KICKER = {
    pts = "DEPUIS LA CRÉATION DU PERSONNAGE",
    lvl = "NIVEAU ACTUEL DU PERSONNAGE",
    hk = "DEPUIS LA CRÉATION DU PERSONNAGE",
    sec = "DEPUIS LA CRÉATION DU PERSONNAGE",
    deaths = "DEPUIS LA CRÉATION DU PERSONNAGE",
}
-- 11840 → « 11 840 » (les totals depuis la création du personnage sont souvent grands).
local function group(n)
    local s = tostring(math.floor(tonumber(n) or 0))
    return (s:reverse():gsub("(%d%d%d)", "%1 "):reverse():gsub("^ ", ""))
end
local function fmtValue(key, v)
    v = tonumber(v) or 0
    if key == "sec" then
        local h = string.format("%.1f", v / 3600)
        local int, dec = h:match("^(%d+)%.(%d)$")
        return group(int or 0) .. "," .. (dec or "0") .. " h"
    end
    local unit = ({ pts = " pts", lvl = " niv.", hk = " VH" })[key] or ""
    return group(v) .. unit
end

local function BuildRank(p)
    p.kicker = Header(p, "Semaine en cours", "Classement", -24)
    p.key, p.period, p.offset = "pts", "W", 0

    local seg = CreateFrame("Frame", nil, p); seg:SetSize(272, 34); seg:SetPoint("TOPRIGHT", -36, -40)
    Border(seg, "line", true)
    p.segW = Button(seg, "Semaine", 88, 26, "chip", true); p.segW:SetPoint("LEFT", 4, 0)
    p.segT = Button(seg, "Total", 88, 26, "chip", true); p.segT:SetPoint("LEFT", p.segW, "RIGHT", 0, 0)
    p.segW:SetScript("OnClick", function() p.period = "W"; p.offset = 0; RefreshNow() end)
    p.segT:SetScript("OnClick", function() p.period = "T"; p.offset = 0; RefreshNow() end)
    p.segH = Button(seg, "Honneur", 88, 26, "chip", true); p.segH:SetPoint("LEFT", p.segT, "RIGHT", 0, 0)
    p.segH:SetScript("OnClick", function() p.period = "H"; p.offset = 0; RefreshNow() end)

    p.cats = {}
    local prev
    for _, b in ipairs(LDS.BOARDS) do
        local cb = Button(p, b.label, 92, 30, "chip", true)
        cb:SetWidth(math.max(76, math.floor((cb.text:GetStringWidth() or 60) + 34)))
        cb:SetPoint("TOPLEFT", prev or p, prev and "TOPRIGHT" or "TOPLEFT", prev and 6 or 36, prev and 0 or -96)
        cb:SetScript("OnClick", function() p.key = b.key; p.offset = 0; RefreshNow() end)
        p.cats[b.key], prev = cb, cb
    end
    p.desc = Text(p, "body", 11, "muted", true); p.desc:SetPoint("TOPLEFT", 36, -136); p.desc:SetWidth(560)

    local help = Button(p, "?", 26, 22, "ghost", true); help:SetPoint("TOPRIGHT", -36, -100)
    help:SetScript("OnEnter", function(self)
        self.hover = true; self:Paint()
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine("Points du classement Général")
        local P = LDS.POINTS
        GameTooltip:AddLine(string.format("Niveau gagné %d · victoire honorable %d\nHeure de jeu %d · renfort %d\nSortie organisée %d · inscription %d", P.level, P.hk, P.hour, P.renfort, P.org, P.sign), 1, 1, 1)
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("Semaine : depuis lundi. Total : depuis la création du personnage.", .8, .8, .8, true)
        GameTooltip:AddLine("Titres (total) : Recrue de sang, Lame 500, Croc 1 500, Écorcheur 4 000, Champion du Sang 10 000", .8, .8, .8, true)
        GameTooltip:AddLine("Chiffres mis à jour en direct.", .8, .8, .8)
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
        -- Classe, niveau et titre sur la ligne du rang : la valeur (parfois « 11 840 pts ») a toute la place en bas.
        c.meta = Text(c, "body", 9, "muted", true); c.meta:SetPoint("TOPLEFT", 44, -11); c.meta:SetWidth(166); c.meta:SetWordWrap(false)
        c.vl = Text(c, "disp", 22, "white", true, "RIGHT"); c.vl:SetPoint("BOTTOMRIGHT", -14, 12)
        c:EnableMouse(true)
        c:SetScript("OnMouseUp", function(self) if self.full then LDS:ShowCard(self.full) end end)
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
        r:EnableMouse(true)
        r:SetScript("OnMouseUp", function(self) if self.full then LDS:ShowCard(self.full) end end)
        p.rows[i] = r
    end
    -- Tableau d'honneur : le 1er de chaque catégorie, semaine après semaine.
    local hon = CreateFrame("Frame", nil, p); hon:SetPoint("TOPLEFT", 36, -100); hon:SetSize(W - 72, 340); hon:Hide()
    p.hon = hon
    local hk = Text(hon, "mono", 9, "muted", true); hk:SetPoint("TOPLEFT", 0, 0); hk:SetText("SEMAINE")
    hon.heads = {}
    for i, b in ipairs(LDS.BOARDS) do
        local t = Text(hon, "mono", 9, "muted", true); t:SetPoint("TOPLEFT", 120 + (i - 1) * 118, 0); t:SetText(Upper(b.label))
        hon.heads[i] = t
    end
    hon.rows = {}
    for r = 1, HONOR_ROWS do
        local row = CreateFrame("Frame", nil, hon); row:SetSize(W - 72, 48); row:SetPoint("TOPLEFT", 0, -18 - (r - 1) * 50)
        local ln = Line(row, true); ln:SetPoint("BOTTOMLEFT"); ln:SetPoint("BOTTOMRIGHT")
        row.wk = Text(row, "mono", 10, "ink", true); row.wk:SetPoint("TOPLEFT", 0, -10)
        row.sub = Text(row, "mono", 8, "accent", true); row.sub:SetPoint("TOPLEFT", 0, -26)
        row.cells = {}
        for i, b in ipairs(LDS.BOARDS) do
            local c = CreateFrame("Frame", nil, row); c:SetSize(112, 44); c:SetPoint("TOPLEFT", 120 + (i - 1) * 118, -2)
            c.nm = Text(c, "bold", 12, "ink", true); c.nm:SetPoint("TOPLEFT", 0, -6); c.nm:SetWidth(112); c.nm:SetWordWrap(false)
            c.vl = Text(c, "mono", 9, "muted", true); c.vl:SetPoint("TOPLEFT", 0, -24); c.vl:SetWidth(112); c.vl:SetWordWrap(false)
            c.key = b.key
            c:EnableMouse(true)
            c:SetScript("OnEnter", function(self)
                if not self.pod or #self.pod == 0 then return end
                GameTooltip:SetOwner(self, "ANCHOR_TOP")
                GameTooltip:AddLine(b.label .. " · " .. self.when)
                for k, e in ipairs(self.pod) do
                    GameTooltip:AddDoubleLine(({ "1er", "2e", "3e" })[k] .. "  " .. e.name, LDS:FormatValue(b.key, e.value), 1, 1, 1, .8, .8, .8)
                end
                GameTooltip:Show()
            end)
            c:SetScript("OnLeave", function() GameTooltip:Hide() end)
            c:SetScript("OnMouseUp", function(self) if self.pod and self.pod[1] then LDS:ShowCard(self.pod[1].full) end end)
            row.cells[i] = c
        end
        hon.rows[r] = row
    end
    p.empty = Text(p, "body", 12, "muted", true, "CENTER"); p.empty:SetPoint("TOP", 0, -300); p.empty:SetWidth(520)
    p.me = Text(p, "mono", 10, "ink", true); p.me:SetPoint("BOTTOMLEFT", 36, 14)
    p.more = Text(p, "mono", 9, "muted", true, "RIGHT"); p.more:SetPoint("BOTTOMRIGHT", -36, 14)

    p:EnableMouseWheel(true)
    p:SetScript("OnMouseWheel", function(_, delta) p.offset = math.max(0, p.offset - delta); RefreshNow() end)
end

-- SORTIES --------------------------------------------------------------
local EVENT_ROWS = 4
local function BuildEvents(p)
    Header(p, "Inscriptions en jeu, affichées sur le site", "Prochaines sorties", -24)
    p.offset = 0
    local title = Input(p, 170, "Titre"); title:SetPoint("TOPLEFT", 36, -114); title:SetMaxLetters(40)
    local place = Input(p, 118, "Lieu"); place:SetPoint("LEFT", title, "RIGHT", 8, 0); place:SetMaxLetters(30)
    local day = Input(p, 70, "Jour (JJ/MM)"); day:SetPoint("LEFT", place, "RIGHT", 8, 0)
    local hour = Input(p, 60, "Heure"); hour:SetPoint("LEFT", day, "RIGHT", 8, 0)
    local typ = Button(p, "PvP", 54, 28, "chip"); typ:SetPoint("LEFT", hour, "RIGHT", 8, 0)
    typ.kind, typ.active = "PvP", true; typ:Paint()
    typ:SetScript("OnClick", function() typ.kind = (typ.kind == "PvP") and "PvE" or "PvP"; typ.text:SetText(typ.kind); typ.active = typ.kind == "PvP"; typ:Paint() end)
    -- Places (donjons, raids) : clic pour changer ; « Libre » = sans limite.
    local PLACES = { false, 5, 10, 20, 40 }
    local slots = Button(p, "Libre", 64, 28, "chip"); slots:SetPoint("LEFT", typ, "RIGHT", 8, 0)
    slots.i = 1
    slots.label = Text(p, "mono", 9, "muted"); slots.label:SetPoint("BOTTOMLEFT", slots, "TOPLEFT", 0, 4); slots.label:SetText("PLACES")
    slots:SetScript("OnClick", function()
        slots.i = slots.i % #PLACES + 1
        local v = PLACES[slots.i]
        slots.text:SetText(v and tostring(v) or "Libre"); slots.active = v and true or false; slots:Paint()
    end)
    local add = Button(p, "Publier", 90, 28, "accent"); add:SetPoint("LEFT", slots, "RIGHT", 8, 0)
    -- Par défaut : ce soir 21 h, ou demain 21 h s'il est déjà plus de 20 h.
    local function defaultDay() return date("%d/%m", tonumber(date("%H")) >= 20 and time() + 86400 or time()) end
    day:SetText(defaultDay()); hour:SetText("21:00")
    add:SetScript("OnClick", function()
        local d, m = day:GetText():match("^(%d+)/(%d+)$")
        local hh, mm = hour:GetText():match("^(%d+)[:h](%d+)$")
        if title:GetText() == "" or not d or not hh then return LDS:Print("Il faut un titre, une date (JJ/MM) et une heure (HH:MM).") end
        local y = tonumber(date("%Y"))
        local when = time({ year = y, month = tonumber(m), day = tonumber(d), hour = tonumber(hh), min = tonumber(mm) })
        if when < time() - 86400 then when = time({ year = y + 1, month = tonumber(m), day = tonumber(d), hour = tonumber(hh), min = tonumber(mm) }) end
        if when < time() then return LDS:Print("Cette heure est déjà passée : choisis une heure à venir.") end
        LDS:CreateEvent(typ.kind, title:GetText(), place:GetText(), when, PLACES[slots.i] or nil)
        if when - time() < 3 * 3600 then
            LDS:Print("Sortie publiée. Astuce : annoncée la veille, elle apparaît aussi sur le site et sur Discord avant le départ.")
        end
        title:SetText(""); place:SetText(""); day:SetText(defaultDay())
        slots.i = 1; slots.text:SetText("Libre"); slots.active = false; slots:Paint()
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
        r.join = Button(r, "Je viens", 100, 30, "accent"); r.join:SetPoint("RIGHT", -36, -2)
        r.inv = Button(r, "Inviter", 70, 30, "ghost"); r.inv:SetPoint("RIGHT", r.join, "LEFT", -6, 0)
        r.del = Button(r, "×", 28, 30, "ghost"); r.del:SetPoint("RIGHT", 0, -2)
        -- Choix du rôle (sorties avec places) : remplace « Je viens » le temps de choisir.
        r.roles = CreateFrame("Frame", nil, r); r.roles:SetSize(220, 30); r.roles:SetPoint("RIGHT", -36, -2); r.roles:Hide()
        local prevB
        for _, ro in ipairs(LDS.ROLES) do
            local b = Button(r.roles, ro.name, 70, 30, "chip")
            if prevB then b:SetPoint("RIGHT", prevB, "LEFT", -4, 0) else b:SetPoint("RIGHT", 0, 0) end
            b.role = ro.id
            r.roles[ro.id] = b; prevB = b
        end
        p.rows[i] = r
    end
    p.empty = Text(p, "body", 12, "muted"); p.empty:SetPoint("TOPLEFT", 36, -180); p.empty:SetWidth(600)
    p.more = Text(p, "mono", 9, "muted", false, "RIGHT"); p.more:SetPoint("BOTTOMRIGHT", -36, 12)
    p:EnableMouseWheel(true)
    p:SetScript("OnMouseWheel", function(_, delta) p.offset = math.max(0, p.offset - delta); RefreshNow() end)
end

-- ALERTES --------------------------------------------------------------
local function BuildAlerts(p)
    Header(p, "Quand tu es attaqué", "Appel aux armes", -24)
    local lead = Text(p, "body", 12, "ink"); lead:SetPoint("TOPLEFT", 36, -102); lead:SetWidth(320)
    lead:SetText("Les membres connectés reçoivent ta zone et ta position, avec un bouton « J'arrive ».")
    local note = Input(p, 320, "Note (facultatif)"); note:SetPoint("TOPLEFT", 36, -164); note:SetMaxLetters(60)
    local big = Button(p, "Prévenir la guilde", 320, 44, "accent"); big:SetPoint("TOPLEFT", 36, -202)
    big:SetLabelSize(14)
    big:SetScript("OnClick", function() LDS:SendAlert(note:GetText()); note:SetText("") end)
    local tip = Text(p, "body", 10, "muted"); tip:SetPoint("TOPLEFT", 36, -254); tip:SetWidth(320)
    tip:SetText("Raccourcis : /lds alerte [note] ou clic droit sur le bouton de la minicarte.")

    local lk = Text(p, "mono", 9, "muted"); lk:SetPoint("TOPLEFT", 36, -292); lk:SetText("DERNIÈRES ALERTES REÇUES")
    p.lines = {}
    for i = 1, 5 do
        local l = Text(p, "body", 11, "ink"); l:SetPoint("TOPLEFT", 36, -292 - i * 22); l:SetWidth(320); l:SetWordWrap(false)
        p.lines[i] = l
    end

    -- Réglages de réception
    local col = CreateFrame("Frame", nil, p); col:SetSize(330, 440); col:SetPoint("TOPLEFT", 414, -30)
    local panel = Fill(col, "BACKGROUND", "panel"); panel:SetPoint("TOPLEFT", -18, 12); panel:SetPoint("BOTTOMRIGHT", 18, -12)
    local ck = Text(col, "mono", 9, "muted"); ck:SetPoint("TOPLEFT"); ck:SetText("RÉGLAGES PERSONNELS")
    local ct = Text(col, "disp", 26, "accent"); ct:SetPoint("TOPLEFT", 0, -14); ct:SetText("Recevoir les alertes")
    local A = Alerts
    local y = -54
    local master = Switch(col, "Alertes de la guilde", "Désactivé : rien ne s'affiche quand un membre est attaqué.",
        function() return A().enabled end, function(v) A().enabled = v end)
    master:SetPoint("TOPLEFT", 0, y); y = y - 48
    local function sub(label, desc, field)
        local s = Switch(col, label, desc, function() return A()[field] end, function(v) A()[field] = v end)
        s.disabledFn = function() return not A().enabled end
        s:SetPoint("TOPLEFT", 0, y); y = y - (desc and 42 or 28)
        return s
    end
    sub("Fenêtre « J'arrive »", nil, "popup")
    sub("Son", nil, "sound")
    sub("Message au centre de l'écran", nil, "center")
    sub("Ligne dans le chat", nil, "chat")
    sub("Silence en combat", "Ni fenêtre ni son pendant un combat.", "quietCombat")
    sub("Silence en instance", "Donjons, raids et champs de bataille.", "quietInstance")
    local sep = Line(col); sep:SetPoint("TOPLEFT", 0, y + 2); sep:SetPoint("TOPRIGHT", 0, y + 2); y = y - 10
    local e1 = Switch(col, "Annonce des nouvelles sorties", nil, function() return A().events end, function(v) A().events = v end); e1:SetPoint("TOPLEFT", 0, y); y = y - 28
    local e2 = Switch(col, "Exploits de la guilde dans le chat", nil, function() return A().exploits end, function(v) A().exploits = v end); e2:SetPoint("TOPLEFT", 0, y); y = y - 28
    local e3 = Switch(col, "Notifications du classement", "« Zul te dépasse en PvP », objectif de guilde atteint…",
        function() return A().rankNotes ~= false end, function(v) A().rankNotes = v end)
    e3:SetPoint("TOPLEFT", 0, y)
end

-- MEMBRES --------------------------------------------------------------
local MEMBER_ROWS = 13
local function MemberSettings() return LDS_DB.settings.members end

-- « il y a 3 j » à partir d'un nombre d'heures.
local function Away(h)
    h = tonumber(h)
    if not h then return "hors ligne" end
    if h < 1 then return "vu il y a moins d'1 h" end
    if h < 24 then return "vu il y a " .. math.floor(h) .. " h" end
    local d = math.floor(h / 24)
    if d < 30 then return "vu il y a " .. d .. " j" end
    if d < 365 then return "vu il y a " .. math.floor(d / 30) .. " mois" end
    return "vu il y a plus d'un an"
end

-- « Qui est dispo ? » : chercher du monde maintenant.
local DISPO_ROWS = 4
local function BuildDispo(p)
    Header(p, "Pour jouer ensemble maintenant", "Qui est dispo ?", -24)
    local kinds, durations = LDS.DISPO_KINDS, { 30, 60, 120 }
    local kind = Button(p, kinds[1], 140, 28, "chip"); kind:SetPoint("TOPLEFT", 36, -114)
    kind.i = 1; kind.active = true; kind:Paint()
    kind:SetScript("OnClick", function() kind.i = kind.i % #kinds + 1; kind.text:SetText(kinds[kind.i]) end)
    local kl = Text(p, "mono", 9, "muted"); kl:SetPoint("BOTTOMLEFT", kind, "TOPLEFT", 0, 4); kl:SetText("ACTIVITÉ (CLIC POUR CHANGER)")
    local note = Input(p, 230, "Précision (lieu, niveau…)"); note:SetPoint("LEFT", kind, "RIGHT", 8, 0); note:SetMaxLetters(40)
    local dur = Button(p, "1 h", 60, 28, "chip"); dur:SetPoint("LEFT", note, "RIGHT", 8, 0); dur.i = 2
    local dl = Text(p, "mono", 9, "muted"); dl:SetPoint("BOTTOMLEFT", dur, "TOPLEFT", 0, 4); dl:SetText("PENDANT")
    dur:SetScript("OnClick", function()
        dur.i = dur.i % #durations + 1
        local m = durations[dur.i]; dur.text:SetText(m < 60 and (m .. " min") or ((m / 60) .. " h"))
    end)
    p.post = Button(p, "Je cherche du monde", 160, 28, "accent"); p.post:SetPoint("LEFT", dur, "RIGHT", 8, 0)
    p.post:SetScript("OnClick", function()
        if LDS:MyDispo() then LDS:CancelDispo() else LDS:PostDispo(kinds[kind.i], note:GetText(), durations[dur.i]); note:SetText("") end
    end)
    p.hint = Text(p, "body", 10, "muted"); p.hint:SetPoint("TOPLEFT", 36, -150); p.hint:SetWidth(700)
    p.hint:SetText("Ton annonce s'affiche chez tous les membres connectés qui ont l'addon. Aussi en tapant /lds dispo donjon Maraudon.")
    p.rows = {}
    for i = 1, DISPO_ROWS do
        local r = CreateFrame("Frame", nil, p); r:SetSize(W - 72, 64); r:SetPoint("TOPLEFT", 36, -178 - (i - 1) * 70)
        local ln = Line(r); ln:SetPoint("TOPLEFT"); ln:SetPoint("TOPRIGHT")
        r.name = Text(r, "body", 14, "ink"); r.name:SetPoint("TOPLEFT", 0, -12)
        r.what = Text(r, "body", 12, "ink"); r.what:SetPoint("TOPLEFT", 0, -32); r.what:SetWidth(470)
        r.when = Text(r, "mono", 9, "muted", false, "RIGHT"); r.when:SetPoint("TOPRIGHT", -190, -14); r.when:SetWidth(200)
        r.write = Button(r, "Écrire", 80, 30, "ghost"); r.write:SetPoint("RIGHT", -96, -4)
        r.inv = Button(r, "Inviter", 86, 30, "accent"); r.inv:SetPoint("RIGHT", 0, -4)
        r:Hide(); p.rows[i] = r
    end
    p.empty = Text(p, "body", 12, "muted"); p.empty:SetPoint("TOPLEFT", 36, -200); p.empty:SetWidth(600)
    p.empty:SetText("Personne ne cherche de groupe pour l'instant. Lance une annonce : donjon, champ de bataille, PvP sauvage, quêtes…")
end

local function BuildMembers(p)
    p.kicker, p.title = Header(p, "Connectés maintenant", "Membres en ligne", -24)
    p.offset = 0
    -- Interrupteur : afficher aussi les membres hors ligne.
    local sw = Switch(p, "Afficher les hors ligne", nil,
        function() return MemberSettings().showOffline end,
        function(v) MemberSettings().showOffline = v; p.offset = 0 end)
    sw:SetWidth(220); sw:SetPoint("TOPRIGHT", -36, -50)
    -- Officiers : les membres pas vus depuis 2 semaines ou plus, pour faire le ménage.
    p.inactSw = Switch(p, "Inactifs seulement (14 j +)", nil,
        function() return MemberSettings().inactive end,
        function(v) MemberSettings().inactive = v; p.offset = 0 end)
    p.inactSw:SetWidth(220); p.inactSw:SetPoint("TOPRIGHT", -36, -76)
    p.cols = {}
    for c = 1, 2 do
        p.cols[c] = {}
        for i = 1, MEMBER_ROWS do
            local r = CreateFrame("Frame", nil, p); r:SetSize(340, 26); r:SetPoint("TOPLEFT", 36 + (c - 1) * 370, -108 - (i - 1) * 28)
            local ln = Line(r); ln:SetPoint("BOTTOMLEFT"); ln:SetPoint("BOTTOMRIGHT")
            -- Petite icône : ce membre a l'addon (survol : sa version).
            r.badge = CreateFrame("Frame", nil, r); r.badge:SetSize(14, 14); r.badge:SetPoint("LEFT", 0, 0)
            r.badge:EnableMouse(true)
            r.icon = r.badge:CreateTexture(nil, "ARTWORK"); r.icon:SetTexture(MEDIA .. "embleme-blanc"); r.icon:SetAllPoints()
            Skin(function() local pl = Pal(); r.icon:SetVertexColor(pl.accent[1], pl.accent[2], pl.accent[3]) end)
            r.badge:SetScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:AddLine("A l'addon Lien du Sang")
                if self.version then GameTooltip:AddLine("Version " .. self.version, 1, 1, 1) end
                GameTooltip:Show()
            end)
            r.badge:SetScript("OnLeave", function() GameTooltip:Hide() end)
            r.nm = Text(r, "bold", 12, "ink"); r.nm:SetPoint("LEFT", 20, 0); r.nm:SetWidth(136); r.nm:SetWordWrap(false)
            r.info = Text(r, "body", 10, "muted", false, "RIGHT"); r.info:SetPoint("RIGHT"); r.info:SetWidth(180); r.info:SetWordWrap(false)
            p.cols[c][i] = r
        end
    end
    p.empty = Text(p, "body", 12, "muted"); p.empty:SetPoint("TOPLEFT", 36, -112)
    p.more = Text(p, "mono", 9, "muted"); p.more:SetPoint("BOTTOMLEFT", 36, 12)
    -- Légende
    p.legend = Text(p, "mono", 9, "muted", false, "RIGHT"); p.legend:SetPoint("BOTTOMRIGHT", -36, 12); p.legend:SetText(Upper("A l'addon"))
    local li = p:CreateTexture(nil, "ARTWORK"); li:SetTexture(MEDIA .. "embleme-blanc"); li:SetSize(12, 12)
    li:SetPoint("RIGHT", p.legend, "LEFT", -5, 0)
    Skin(function() local pl = Pal(); li:SetVertexColor(pl.accent[1], pl.accent[2], pl.accent[3]) end)
    p:EnableMouseWheel(true)
    p:SetScript("OnMouseWheel", function(_, delta) p.offset = math.max(0, p.offset - delta * 2); RefreshNow() end)
end

-- APPARENCE ------------------------------------------------------------
local function BuildLook(p)
    Header(p, "Réglages de l'addon", "Apparence", -24)
    local L = Look
    local left = CreateFrame("Frame", nil, p); left:SetSize(330, 380); left:SetPoint("TOPLEFT", 36, -104)
    local right = CreateFrame("Frame", nil, p); right:SetSize(330, 380); right:SetPoint("TOPLEFT", 414, -104)

    Choice(left, "Thème", { { "papier", "Papier" }, { "nuit", "Nuit" } }, function() return L().theme end, function(v) L().theme = v end):SetPoint("TOPLEFT", 0, 0)
    ColorChoice(left, "Couleur"):SetPoint("TOPLEFT", 0, -62)
    Choice(left, "Police des titres", { { "rocker", "New Rocker", 104 }, { "pirata", "Pirata One", 104 }, { "classique", "Classique", 104 } },
        function() return L().titleFont end, function(v) L().titleFont = v end):SetPoint("TOPLEFT", 0, -124)
    p.scale = Slider(left, "Taille de la fenêtre", .7, 1.3, .05, function() return L().scale end, function(v) L().scale = v end)
    p.scale:SetPoint("TOPLEFT", 0, -190)
    p.alpha = Slider(left, "Opacité en mode transparent", 0, 1, .05, function() return L().transAlpha end, function(v) L().transAlpha = v end)
    p.alpha:SetPoint("TOPLEFT", 0, -246)
    Switch(left, "Mini-barre à l'écran", "Ton rang de la semaine et l'objectif de la guilde, sans ouvrir la fenêtre.",
        function() return L().miniBar ~= false end, function(v) L().miniBar = v; LDS:UpdateMiniBar() end):SetPoint("TOPLEFT", 0, -306)

    Switch(right, "Mode transparent", "Le jeu reste visible derrière la fenêtre.",
        function() return L().transparent end, function(v) L().transparent = v end):SetPoint("TOPLEFT", 0, 0)
    Switch(right, "Bouton sur la minicarte", nil,
        function() return L().minimapButton end, function(v) L().minimapButton = v end):SetPoint("TOPLEFT", 0, -46)
    Switch(right, "Verrouiller la fenêtre", nil,
        function() return L().lock end, function(v) L().lock = v end):SetPoint("TOPLEFT", 0, -74)
    local sep = Line(right); sep:SetPoint("TOPLEFT", 0, -106); sep:SetPoint("TOPRIGHT", 0, -106)
    Switch(right, "Animations", "Toutes les animations de l'interface.",
        function() return L().anim end, function(v) L().anim = v end):SetPoint("TOPLEFT", 0, -116)
    local y = -158
    for _, a in ipairs({ { "animOpen", "Ouverture de la fenêtre" }, { "animBorder", "Contour animé de la fenêtre" },
                         { "animTabs", "Changement d'onglet" }, { "animBars", "Barres et podium du classement" },
                         { "animAlerts", "Alertes qui clignotent" } }) do
        local sw = Switch(right, a[2], nil, function() return L()[a[1]] ~= false end, function(v) L()[a[1]] = v end)
        sw.disabledFn = function() return not L().anim end
        sw:SetPoint("TOPLEFT", 14, y); sw:SetWidth(316); y = y - 26
    end

    local reset = Button(right, "Réglages par défaut", 180, 32, "ghost"); reset:SetPoint("TOPLEFT", 0, -300)
    reset:SetScript("OnClick", function()
        LDS_DB.settings.look = CopyTable(LDS.DEFAULTS.settings.look)
        local l = L()
        p.scale.slider:SetValue(l.scale); p.alpha.slider:SetValue(l.transAlpha)
        LDS:Repaint()
    end)
    local where = Text(right, "body", 10, "muted"); where:SetPoint("TOPLEFT", 0, -342); where:SetWidth(320)
    where:SetText("Réglages enregistrés pour tout ton compte. Les alertes se règlent dans l'onglet Alertes. Raccourci : /lds options.")
end

------------------------------------------------------------------------
-- Rafraîchissement des données
------------------------------------------------------------------------
RefreshNow = function()
    if not main or not main:IsShown() then return end
    if current ~= "gate" and not LDS:IsMember() then return ShowTab("gate") end
    if current == "gate" and LDS:IsMember() then return ShowTab(LDS.lastTab or "home") end
    local db, me = LDS_DB, LDS:Me()
    local r = db.roster or {}

    if current == "gate" then
        local g = IsInGuild() and GetGuildInfo("player")
        pages.gate.status:SetText(g and ("Ton personnage est dans la guilde « " .. g .. " ».") or "Ton personnage n'est dans aucune guilde.")

    elseif current == "home" then
        local list = LDS:Ranking("pts", "W")
        local ranked, pos = 0, nil
        for i, e in ipairs(list) do if e.value > 0 then ranked = ranked + 1 end; if LDS:IsMe(e.full) then pos = i end end
        local p = pages.home
        p.stats[1]:SetText(r.total or "–")
        p.stats[2]:SetText(ranked)
        local myPts = pos and list[pos] and list[pos].value or 0
        p.stats[3]:SetText((pos and myPts > 0) and (pos == 1 and "1er" or (pos .. "e")) or "–")
        p.newer:SetText(LDS.newer and ("NOUVELLE VERSION DISPONIBLE : " .. LDS.newer .. " · /LDS SITE") or "")
        local editing = p.goalEditor:IsShown()
        for _, r in ipairs(p.goalParts) do r:SetShown(not editing) end
        p.goalEdit:SetShown(LDS:CanModerate() and not editing)
        -- Objectif de la guilde
        local gk, target, sum, done, auto = LDS:Goal()
        local gl = "GÉNÉRAL"; for _, b in ipairs(LDS.BOARDS) do if b.key == gk then gl = Upper(b.label) end end
        p.goalK:SetText((auto and "DÉFI DE LA SEMAINE · " or "OBJECTIF DE LA GUILDE · ") .. gl .. (done and (auto and " · RÉUSSI !" or " · ATTEINT !") or ""))
        p.goalV:SetText(Upper(LDS:GoalText(gk, sum) .. " / " .. LDS:GoalText(gk, target)))
        local gw = math.max(2, math.min(420, 420 * sum / math.max(1, target)))
        if p.goalW ~= gw then p.goalW = gw; p.goalBar:SetWidth(gw); if AnimOn("Bars") then GrowBar(p.goalBar) end end
        -- Titre et prochain titre (points au total)
        local mine = LDS:CurrentStats()
        local nextT, missing, at = LDS:NextTitle(mine.ptsT)
        if nextT then
            p.titleL:SetText(Upper("Ton titre : " .. mine.title .. " · encore " .. LDS:FormatValue("pts", missing) .. " avant " .. nextT))
            p.titleBar:SetWidth(math.max(2, 420 * mine.ptsT / at))
        else
            p.titleL:SetText(Upper("Ton titre : " .. mine.title .. " · le plus haut titre de Sang !"))
            p.titleBar:SetWidth(420)
        end
        -- Ta course (Général de la semaine) et ta part du défi
        local share = LDS.GoalShare and LDS:GoalShare(me) or 0
        p.raceK:SetText(Upper("Ta course cette semaine (Général)" .. (share > 0 and (" · ta part du " .. (auto and "défi" or "objectif") .. " : " .. share .. " %") or "")))
        local shownRace = {}
        if pos and myPts > 0 then
            for i = math.max(1, pos - 2), math.min(#list, pos + 2) do
                local e = list[i]
                if e.value > 0 or i <= pos then shownRace[#shownRace + 1] = { i = i, e = e } end
            end
        end
        for i, t in ipairs(p.race) do
            local x = shownRace[i]
            if x then
                local isMe = x.i == pos
                local gap = ""
                if x.i == pos - 1 then gap = " · " .. LDS:FormatValue("pts", x.e.value - myPts + 1) .. " pour passer devant"
                elseif x.i == pos + 1 then gap = " · " .. LDS:FormatValue("pts", myPts - x.e.value) .. " d'avance" end
                t:SetText((isMe and "|c" .. LDS:AccentHex() .. "> " or "  ") .. x.i .. ". " .. (x.e.name or "?") .. " · " .. LDS:FormatValue("pts", x.e.value) .. gap .. (isMe and "|r" or ""))
            else
                t:SetText(i == 1 and "  Gagne tes premiers points de la semaine pour entrer dans la course." or "")
            end
        end

    elseif current == "rank" and pages.rank.period == "H" then
        -- Tableau d'honneur
        local p = pages.rank
        p.segW.active, p.segT.active, p.segH.active = false, false, true; p.segW:Paint(); p.segT:Paint(); p.segH:Paint()
        for _, cb in pairs(p.cats) do cb:Hide() end
        for _, c in ipairs(p.pods) do c:Hide() end
        for _, row in ipairs(p.rows) do row:Hide() end
        p.kicker:SetText("LES VAINQUEURS DE CHAQUE SEMAINE")
        p.desc:SetText("")
        local first = not p.hon:IsShown()
        p.hon:Show()
        if first and AnimOn("Bars") then FadeIn(p.hon, .25) end
        local cur = LDS:WeekId()
        local weeks = { cur }
        for _, wk in ipairs(LDS:HonorWeeks()) do weeks[#weeks + 1] = wk end
        local any = false
        -- 1re ligne : les records de la guilde (meilleure semaine jamais vue).
        local recs, recRow = LDS:Records(), p.hon.rows[1]
        recRow:Show()
        recRow.wk:SetText("RECORDS")
        recRow.sub:SetText("MEILLEURE SEMAINE")
        for i, c in ipairs(recRow.cells) do
            local r = recs[c.key]
            if r then any = true end
            c.pod = r and { { full = r.full, name = LDS:IsMe(r.full) and LDS.Short(LDS:MyDisplay()) or (r.n or LDS.Short(r.full)), class = r.c, value = r.v } } or {}
            c.when = r and ("record, semaine du " .. date("%d/%m", LDS:WeekStart(r.wk))) or ""
            c.nm:SetText(r and colored(c.pod[1].name, r.c) or "–")
            c.vl:SetText(r and Upper(LDS:FormatValue(c.key, r.v) .. " · " .. date("%d/%m", LDS:WeekStart(r.wk))) or "")
        end
        p.offset = math.min(p.offset, math.max(0, #weeks - (HONOR_ROWS - 1)))
        for r, row in ipairs(p.hon.rows) do
            local wk = r > 1 and weeks[r - 1 + p.offset] or nil
            if r > 1 then row:SetShown(wk ~= nil) end
            if wk then
                local s0 = LDS:WeekStart(wk)
                local when = date("%d/%m", s0) .. " → " .. date("%d/%m", s0 + 6 * 86400)
                row.wk:SetText(when)
                row.sub:SetText(wk == cur and "EN COURS" or "")
                for i, c in ipairs(row.cells) do
                    local pod = LDS:HonorPodium(wk, c.key)
                    c.pod, c.when = pod, (wk == cur and "semaine en cours" or ("semaine du " .. when))
                    local top = pod[1]
                    if top then any = true end
                    c.nm:SetText(top and colored(top.name, top.class) or "–")
                    c.vl:SetText(top and Upper(LDS:FormatValue(c.key, top.value)) or "")
                end
            end
        end
        p.empty:SetShown(not any)
        p.empty:SetText("Le tableau d'honneur se remplit au fil des semaines : les vainqueurs de cette semaine y entrent lundi.")
        local wins = LDS:HonorWins(LDS:Me())
        p.me:SetText(wins > 0 and ("TES PREMIÈRES PLACES : " .. wins) or "TES PREMIÈRES PLACES : AUCUNE POUR L'INSTANT")
        p.more:SetText(#weeks > HONOR_ROWS - 1 and "MOLETTE POUR REMONTER LE TEMPS · CLIC : FICHE" or "CLIC SUR UN NOM : SA FICHE")

    elseif current == "rank" then
        local p = pages.rank
        p.hon:Hide()
        for _, cb in pairs(p.cats) do cb:Show() end
        p.segW.active, p.segT.active, p.segH.active = p.period == "W", p.period == "T", false
        p.segW:Paint(); p.segT:Paint(); p.segH:Paint()
        for k, cb in pairs(p.cats) do cb.active = (k == p.key); cb:Paint() end
        p.desc:SetText(DESC[p.key])
        local start = 345600 + LDS:WeekId() * 604800
        p.kicker:SetText(p.period == "W" and ("SEMAINE DU " .. date("%d/%m", start) .. " AU " .. date("%d/%m", start + 6 * 86400)) or TOTAL_KICKER[p.key])

        local list = LDS:Ranking(p.key, p.period)
        if p.period == "W" then local f = {}; for _, e in ipairs(list) do if e.value > 0 then table.insert(f, e) end end; list = f end
        local max = 1; for _, e in ipairs(list) do max = math.max(max, e.value) end
        -- Animation seulement quand on change de catégorie ou de période, pas à chaque mise à jour.
        local sig = p.key .. p.period
        local animate = p.animSig ~= sig and AnimOn("Bars")
        p.animSig = sig
        for i, c in ipairs(p.pods) do
            local e = list[i]
            c:SetShown(e ~= nil)
            if e then
                c.rk:SetText(({ "1ER", "2E", "3E" })[i])
                c.nm:SetText(colored(e.name, e.class))
                c.meta:SetText(className(e.class) .. " niv. " .. (e.level or "?") .. " · " .. (e.title or ""))
                c.vl:SetText(fmtValue(p.key, e.value))
                c.full = e.full
                if animate then FadeIn(c, .28, (i - 1) * .07) end
            end
        end
        p.offset = math.min(p.offset, math.max(0, #list - RANK_ROWS))
        local myPos
        for i, e in ipairs(list) do if LDS:IsMe(e.full) then myPos = i end end
        for i, row in ipairs(p.rows) do
            local idx = i + p.offset
            local e = list[idx]
            row:SetShown(e ~= nil)
            if e then
                row.rk:SetText(string.format("%02d", idx))
                row.nm:SetText(colored(e.name, e.class))
                row.meta:SetText(className(e.class) .. " niv. " .. (e.level or "?"))
                row.ttl:SetText(Upper(e.title))
                row.bar:SetWidth(math.max(4, 200 * e.value / max))
                if animate then GrowBar(row.bar) end
                row.vl:SetText(fmtValue(p.key, e.value))
                row.full = e.full
            end
        end
        p.empty:SetShown(#list == 0)
        p.empty:SetText("Personne n'est classé ici pour l'instant. Les stats arrivent quand les membres se connectent avec l'addon.")
        local mine = myPos and list[myPos]
        p.me:SetText(mine and string.format("TOI : %s SUR %d · %s", myPos == 1 and "1ER" or (myPos .. "E"), #list, Upper(fmtValue(p.key, mine.value))) or "TOI : PAS ENCORE CLASSÉ")
        p.more:SetText(#list > RANK_ROWS and "MOLETTE POUR LA SUITE · CLIC SUR UN NOM : SA FICHE" or "CLIC SUR UN NOM : SA FICHE")

    elseif current == "events" then
        local p = pages.events
        local list = {}
        for _, e in pairs(db.events) do table.insert(list, e) end
        table.sort(list, function(a, b) return (tonumber(a.time) or 0) < (tonumber(b.time) or 0) end)
        p.offset = math.min(p.offset, math.max(0, #list - EVENT_ROWS))
        local pl = Pal()
        for i, row in ipairs(p.rows) do
            local e = list[i + p.offset]
            row:SetShown(e ~= nil)
            if e then
                local n, names = 0, {}
                for who in pairs(e.signups) do n = n + 1; if #names < 3 then table.insert(names, LDS.Short(LDS:DisplayName(who))) end end
                local _, places, got, missing = LDS:EventNeeds(e)
                row.day:SetText(date("%d", tonumber(e.time) or 0))
                row.mon:SetText(MONTHS[tonumber(date("%m", tonumber(e.time) or 0))] or "")
                local pv = (e.type or "PvP") == "PvP"
                row.pillT:SetText(pv and "PVP" or "PVE")
                local c = pv and pl.accent or pl.ink
                row.pillBg:SetVertexColor(c[1], c[2], c[3], 1)
                row.pillT.role = pv and "white" or "ink"
                if pv then row.pillT:SetTextColor(1, 1, 1) else row.pillT:SetTextColor(pl.bg[1], pl.bg[2], pl.bg[3]) end
                row.tt:SetText(e.title)
                local who = n .. " inscrit" .. (n > 1 and "s" or "") .. (#names > 0 and (" : " .. table.concat(names, ", ")) or "")
                if places then
                    local need = {}
                    for _, ro in ipairs(LDS.ROLES) do
                        local m = missing[ro.id]
                        if m > 0 then need[#need + 1] = m .. " " .. (m > 1 and ro.plural or ro.name:lower()) end
                    end
                    who = n .. "/" .. places .. " · " .. got.tank .. " tank, " .. got.heal .. " soin, " .. got.dps .. " dégâts"
                        .. (#need > 0 and (" · manque " .. table.concat(need, ", ")) or (n >= places and " · complet" or ""))
                end
                row.meta:SetText(date("%Hh%M", tonumber(e.time) or 0) .. ((e.place or "") ~= "" and (" · " .. e.place) or "") .. " · " .. who
                    .. " · par " .. LDS.Short(LDS:DisplayName(e.author)))
                local on = e.signups[me] or e.signups[LDS:Key(me)]
                local full = places and n >= places and not on
                row.join.style = (on or full) and "ghost" or "accent"
                row.join.text:SetText(on and (type(on) == "string" and ({ tank = "Tank", heal = "Soin", dps = "Dégâts" })[on] or "Inscrit") or (full and "Complet" or "Je viens"))
                row.join:Paint()
                row.roles:Hide(); row.join:Show()
                row.inv:SetShown((LDS:IsMe(e.author) or LDS:CanModerate()) and n > 1)
                row.inv:SetScript("OnClick", function() LDS:InviteSignups(e.id) end)
                row.join:SetScript("OnClick", function()
                    if on then return LDS:ToggleSignup(e.id) end
                    if full then return LDS:Print("Cette sortie est complète.") end
                    if places then row.join:Hide(); row.inv:Hide(); row.roles:Show(); return end
                    LDS:ToggleSignup(e.id)
                end)
                for _, ro in ipairs(LDS.ROLES) do
                    local b = row.roles[ro.id]
                    b.active = (missing and missing[ro.id] or 0) > 0; b:Paint()
                    b:SetScript("OnClick", function() row.roles:Hide(); LDS:ToggleSignup(e.id, ro.id) end)
                end
                row.del:SetShown(LDS:IsMe(e.author) or LDS:CanModerate())
                row.del:SetScript("OnClick", function() LDS:DeleteEvent(e.id) end)
            end
        end
        p.empty:SetShown(#list == 0)
        p.empty:SetText("Aucune sortie prévue. Remplis le formulaire ci-dessus pour en proposer une.")
        p.more:SetText(#list > EVENT_ROWS and "MOLETTE POUR VOIR LA SUITE" or "")

    elseif current == "alerts" then
        local acc = LDS:AccentHex()
        for i, l in ipairs(pages.alerts.lines) do
            local a = db.alerts[i]
            local placeMain = a and (LDS:Place(a)) or ""
            l:SetText(a and string.format("|c%s%s|r  %s · %s", acc, date("%d/%m %Hh%M", a.t), LDS.Short(LDS:DisplayName(a.from)), placeMain)
                or (i == 1 and "Aucune alerte pour l'instant." or ""))
        end

    elseif current == "dispo" then
        local p = pages.dispo
        local mine = LDS:MyDispo()
        p.post.text:SetText(mine and "Retirer mon annonce" or "Je cherche du monde")
        local list = LDS:Dispos()
        for i, row in ipairs(p.rows) do
            local d = list[i]
            row:SetShown(d ~= nil)
            if d then
                local me = d == mine
                row.name:SetText(colored(d.who, d.class) .. ((tonumber(d.level) or 0) > 0 and ("  |cff999999niv. " .. d.level .. "|r") or "") .. (me and "  |cff999999(toi)|r" or ""))
                row.what:SetText(d.kind .. (d.note ~= "" and (" — " .. d.note) or ""))
                local left = math.max(0, math.floor((d.ends - ((GetServerTime and GetServerTime()) or time())) / 60))
                row.when:SetText(Upper("encore " .. left .. " min"))
                row.write:SetShown(not me); row.inv:SetShown(not me)
                row.write:SetScript("OnClick", function() LDS:WhisperTo(d.full or d.who) end)
                row.inv:SetScript("OnClick", function() LDS:InviteName(d.full or d.who) end)
            end
        end
        p.empty:SetShown(#list == 0)

    elseif current == "members" then
        local p = pages.members
        local officer = LDS:CanModerate()
        p.inactSw:SetShown(officer)
        local inactive = officer and MemberSettings().inactive
        local showOff = MemberSettings().showOffline
        local list, online, users = {}, 0, 0
        for _, m in ipairs(r.members or {}) do
            m.hasAddon, m.version = LDS:HasAddon(m.full or m.name)
            if m.online then online = online + 1 end
            if m.hasAddon then users = users + 1 end
            if inactive then
                if not m.online and (tonumber(m.away) or 0) >= 14 * 24 then table.insert(list, m) end
            elseif m.online or showOff then table.insert(list, m) end
        end
        -- En ligne d'abord (par rang), puis hors ligne (les plus récemment vus d'abord) ;
        -- inactifs : les plus anciens d'abord.
        table.sort(list, function(a, b)
            if inactive then return (a.away or 0) > (b.away or 0) end
            if a.online ~= b.online then return a.online end
            if not a.online and (a.away or 1e9) ~= (b.away or 1e9) then return (a.away or 1e9) < (b.away or 1e9) end
            if (a.rankIndex or 9) == (b.rankIndex or 9) then return a.name < b.name end
            return (a.rankIndex or 9) < (b.rankIndex or 9)
        end)
        p.title:SetText(inactive and "Membres inactifs" or (showOff and "Membres" or "Membres en ligne"))
        p.kicker:SetText(inactive and (#list .. " PAS VUS DEPUIS 2 SEMAINES OU PLUS · SUR " .. (r.total or 0))
            or (online .. " CONNECTÉS SUR " .. (r.total or 0) .. " · " .. users .. " AVEC L'ADDON"))
        local per = MEMBER_ROWS * 2
        p.offset = math.min(p.offset, math.max(0, #list - per))
        for c = 1, 2 do
            for i, row in ipairs(p.cols[c]) do
                local m = list[p.offset + (c - 1) * MEMBER_ROWS + i]
                row:SetShown(m ~= nil)
                if m then
                    row.badge:SetShown(m.hasAddon and true or false)
                    row.badge.version = m.version
                    row.nm:SetText(colored(m.name, m.classFile))
                    if m.online then
                        row.info:SetText("niv. " .. (m.level or "?") .. " · " .. (m.class or "") .. " · " .. (m.zone or ""))
                    else
                        row.info:SetText("niv. " .. (m.level or "?") .. " · " .. (inactive and ((m.rank or "") .. " · ") or "") .. Away(m.away))
                    end
                    row:SetAlpha(m.online and 1 or .5)
                end
            end
        end
        p.more:SetText(#list > per and Upper("Molette pour voir la suite") or "")
        p.empty:SetShown(#list == 0)
        p.empty:SetText(not r.members and "Chargement de la liste de guilde…"
            or (inactive and "Aucun membre absent depuis 2 semaines ou plus." or "Personne n'est connecté pour l'instant."))
    end
end

-- Fiche d'un joueur (clic sur un nom du classement ou du tableau d'honneur).
local card
local function BuildCard()
    card = CreateFrame("Frame", nil, main); card:SetSize(450, 320); card:SetPoint("CENTER", 0, -14)
    card:SetFrameLevel(main:GetFrameLevel() + 40); card:EnableMouse(true); card:Hide()
    local bg = Fill(card, "BACKGROUND", "panel", true); bg:SetAllPoints()
    -- Fond presque opaque, même en mode transparent : le classement derrière ne gêne pas la lecture.
    Skin(function() local pl = Pal(true); bg:SetVertexColor(pl.panel[1], pl.panel[2], pl.panel[3], .96) end)
    Border(card, "accent", true)
    card.close = Button(card, "×", 28, 28, "ghost", true); card.close:SetPoint("TOPRIGHT", -10, -10)
    card.close:SetScript("OnClick", function() card:Hide() end)
    local k = Text(card, "mono", 9, "muted", true); k:SetPoint("TOPLEFT", 20, -18); k:SetText("FICHE DU JOUEUR")
    card.name = Text(card, "disp", 26, "ink", true); card.name:SetPoint("TOPLEFT", 20, -32); card.name:SetWidth(360); card.name:SetWordWrap(false)
    card.meta = Text(card, "body", 11, "muted", true); card.meta:SetPoint("TOPLEFT", 20, -66); card.meta:SetWidth(410)
    local hW = Text(card, "mono", 9, "accent", true, "RIGHT"); hW:SetPoint("TOPRIGHT", card, "TOPLEFT", 300, -94); hW:SetText("CETTE SEMAINE")
    local hT = Text(card, "mono", 9, "accent", true, "RIGHT"); hT:SetPoint("TOPRIGHT", card, "TOPLEFT", 430, -94); hT:SetText("TOTAL")
    card.lines = {}
    for i, b in ipairs(LDS.BOARDS) do
        local y = -112 - (i - 1) * 18
        local l = Text(card, "body", 11, "muted", true); l:SetPoint("TOPLEFT", 20, y); l:SetText(b.label)
        local w = Text(card, "bold", 11, "ink", true, "RIGHT"); w:SetPoint("TOPRIGHT", card, "TOPLEFT", 300, y)
        local t = Text(card, "bold", 11, "ink", true, "RIGHT"); t:SetPoint("TOPRIGHT", card, "TOPLEFT", 430, y)
        card.lines[i] = { key = b.key, w = w, t = t }
    end
    card.wins = Text(card, "mono", 9, "ink", true); card.wins:SetPoint("TOPLEFT", 20, -210)
    card.best = Text(card, "body", 10, "muted", true); card.best:SetPoint("TOPLEFT", 20, -226); card.best:SetWidth(410)
    card.recs = Text(card, "body", 10, "accent", true); card.recs:SetPoint("TOPLEFT", 20, -272); card.recs:SetWidth(410)
    -- Défi 1 contre 1
    card.duelBtn = Button(card, "Duel", 80, 28, "accent", true); card.duelBtn:SetPoint("TOPRIGHT", -46, -10)
    local ch = CreateFrame("Frame", nil, card); ch:SetSize(450, 78); ch:SetPoint("TOP", card, "BOTTOM", 0, -6); ch:Hide()
    ch:EnableMouse(true)
    local chbg = Fill(ch, "BACKGROUND", "panel", true); chbg:SetAllPoints()
    Skin(function() local pl = Pal(true); chbg:SetVertexColor(pl.panel[1], pl.panel[2], pl.panel[3], .96) end)
    Border(ch, "accent", true)
    card.chooser = ch
    local k1 = Text(ch, "mono", 9, "muted", true); k1:SetPoint("TOPLEFT", 14, -12); k1:SetText("LE PLUS DE")
    local k2 = Text(ch, "mono", 9, "muted", true); k2:SetPoint("TOPLEFT", 14, -50); k2:SetText("JUSQU'À")
    ch.metric, ch.dur, ch.mb, ch.db = "hk", "soir", {}, {}
    local prev
    for _, m in ipairs(LDS.DUEL_METRICS) do
        local b = Button(ch, m.name, 84, 24, "chip", true)
        if prev then b:SetPoint("LEFT", prev, "RIGHT", 4, 0) else b:SetPoint("TOPLEFT", 84, -6) end
        b:SetScript("OnClick", function() ch.metric = m.key; ch:Paint() end)
        b.key = m.key; ch.mb[#ch.mb + 1] = b; prev = b
    end
    prev = nil
    for _, du in ipairs(LDS.DUEL_DURATIONS) do
        local b = Button(ch, du.name, 74, 24, "chip", true)
        if prev then b:SetPoint("LEFT", prev, "RIGHT", 4, 0) else b:SetPoint("TOPLEFT", 84, -44) end
        b:SetScript("OnClick", function() ch.dur = du.id; ch:Paint() end)
        b.key = du.id; ch.db[#ch.db + 1] = b; prev = b
    end
    ch.send = Button(ch, "Proposer le duel", 112, 24, "accent", true); ch.send:SetPoint("TOPLEFT", 326, -44)
    function ch:Paint()
        for _, b in ipairs(self.mb) do b.active = b.key == self.metric; b:Paint() end
        for _, b in ipairs(self.db) do b.active = b.key == self.dur; b:Paint() end
    end
    ch.send:SetScript("OnClick", function()
        if card.full then LDS:ChallengeDuel(card.full, ch.metric, ch.dur) end
        ch:Hide()
    end)
    -- Le choix s'ouvre sous la fiche : on remonte la fiche pour que tout tienne dans la fenêtre.
    local function place(open) card:ClearAllPoints(); card:SetPoint("CENTER", 0, open and 36 or -14) end
    card.duelBtn:SetScript("OnClick", function() local open = not ch:IsShown(); ch:SetShown(open); place(open); ch:Paint() end)
    ch:SetScript("OnHide", function() place(false) end)
    card:SetScript("OnHide", function() ch:Hide() end)
end

function LDS:HideCard() if card then card:Hide() end end

function LDS:ShowCard(full)
    if not main or not full then return end
    if not card then BuildCard() end
    local d = LDS:PlayerCard(full)
    local s = d.stats or {}
    local thisWeek = tonumber(s.week) == LDS:WeekId()
    card.name:SetText(colored(d.name, s.class))
    local extra = {}
    local _, ver = LDS:HasAddon(full)
    if ver then extra[#extra + 1] = "addon " .. ver end
    local disp = LDS.Short(LDS:DisplayName(full) or full)
    local jd = LDS.JoinedDays and LDS:JoinedDays(disp)
    if jd then extra[#extra + 1] = jd == 0 and "arrivé aujourd'hui" or ("arrivé il y a " .. jd .. " j") end
    local par = LDS_DB.parrains and LDS_DB.parrains[disp]
    if par then extra[#extra + 1] = "parrain : " .. par end
    card.meta:SetText(className(s.class) .. " niv. " .. (s.level or "?") .. ((s.title and s.title ~= "") and (" · " .. s.title) or "")
        .. (#extra > 0 and (" · " .. table.concat(extra, " · ")) or ""))
    for _, ln in ipairs(card.lines) do
        local wv = thisWeek and (tonumber(s[ln.key .. "W"]) or 0) or 0
        local tv = ln.key == "lvl" and (tonumber(s.level) or 0) or (tonumber(s[ln.key .. "T"]) or 0)
        ln.w:SetText(ln.key == "lvl" and ("+" .. wv .. " niv.") or fmtValue(ln.key, wv))
        ln.t:SetText(ln.key == "lvl" and ("niveau " .. tv) or fmtValue(ln.key, tv))
    end
    card.full = full
    local mine = LDS:IsMe(full)
    local du = not mine and LDS.DuelWith and LDS:DuelWith(full)
    local canDuel = not mine and not du and LDS:HasAddon(full)
    card.duelBtn:SetShown(canDuel)
    card.name:SetWidth(canDuel and 296 or 360)
    card.chooser:Hide()
    local wins = "PREMIÈRES PLACES AU TABLEAU D'HONNEUR : " .. d.wins
    if du then
        local a, b = LDS:DuelScore(du)
        local me, him = a, b
        if LDS:IsMe(du.to) then me, him = b, a end
        local first = (LDS:DisplayName(full) or full):match("^(%S+)") or full
        local m = LDS.DUEL_METRICS and select(2, pcall(function() for _, x in ipairs(LDS.DUEL_METRICS) do if x.key == du.key then return x end end end))
        wins = "1ER AU TABLEAU D'HONNEUR : " .. d.wins .. " FOIS · DUEL " .. Upper(m and m.name or "") .. " : TOI " .. Upper(LDS:FormatValue(du.key, me))
            .. " · " .. Upper(first) .. " " .. Upper(LDS:FormatValue(du.key, him))
    end
    card.wins:SetText(wins)
    local parts = {}
    for i = 1, math.min(3, #d.best) do
        local b = d.best[i]
        local lbl; for _, bb in ipairs(LDS.BOARDS) do if bb.key == b.key then lbl = bb.label end end
        parts[#parts + 1] = (b.rank == 1 and "1er" or (b.rank .. "e")) .. " en " .. (lbl or b.key) .. " la semaine du "
            .. date("%d/%m", LDS:WeekStart(b.wk)) .. " (" .. LDS:FormatValue(b.key, b.value) .. ")"
    end
    card.best:SetText(#parts > 0 and ("Meilleures semaines : " .. table.concat(parts, " · ")) or "Pas encore de podium au tableau d'honneur.")
    local rec = {}
    for _, r in ipairs(d.records) do
        local lbl; for _, bb in ipairs(LDS.BOARDS) do if bb.key == r.key then lbl = bb.label end end
        rec[#rec + 1] = (lbl or r.key) .. " (" .. LDS:FormatValue(r.key, r.v) .. ")"
    end
    local bl = {}
    for _, b in ipairs(d.badges or {}) do bl[#bl + 1] = b.name end
    card.recs:SetText((#rec > 0 and ("Record de la guilde : " .. table.concat(rec, " · ")) or "")
        .. ((#rec > 0 and #bl > 0) and "\n" or "") .. (#bl > 0 and ("Badges : " .. table.concat(bl, " · ")) or ""))
    card:Show()
    if AnimOn("Open") then FadeIn(card, .2, 0, true) end
end

------------------------------------------------------------------------
-- Construction
------------------------------------------------------------------------
function LDS:ApplyWindowLook()
    local L = Look()
    if LDS.minimapButton then LDS.minimapButton:SetShown(L.minimapButton and true or false) end
    if main then main:SetScale(L.scale or 1) end
end

function LDS:BuildUI()
    if main then return end
    main = CreateFrame("Frame", "LDSMainFrame", UIParent)
    main:SetSize(W, H); main:SetFrameStrata("HIGH"); main:SetToplevel(true)
    local pos = LDS_DB.settings.pos
    if pos and pos.point then main:SetPoint(pos.point, UIParent, pos.rel or pos.point, pos.x or 0, pos.y or 0) else main:SetPoint("CENTER") end
    main:SetMovable(true); main:EnableMouse(true); main:RegisterForDrag("LeftButton"); main:SetClampedToScreen(true)
    main:SetScript("OnDragStart", function(self) if not Look().lock then self:StartMoving() end end)
    main:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        if self.SetUserPlaced then self:SetUserPlaced(false) end
        local point, _, rel, x, y = self:GetPoint(1)
        LDS_DB.settings.pos = { point = point, rel = rel, x = x, y = y }
    end)
    main:Hide()
    tinsert(UISpecialFrames, "LDSMainFrame")

    local shadow = main:CreateTexture(nil, "BACKGROUND", nil, -8)
    shadow:SetColorTexture(0, 0, 0, .35); shadow:SetPoint("TOPLEFT", -6, 6); shadow:SetPoint("BOTTOMRIGHT", 6, -6)
    Skin(function() shadow:SetShown(not Look().transparent) end)

    -- En-tête façon site
    local head = CreateFrame("Frame", nil, main); head:SetPoint("TOPLEFT"); head:SetPoint("TOPRIGHT"); head:SetHeight(HEAD)
    Background(head)
    local hl = Line(head); hl:SetPoint("BOTTOMLEFT"); hl:SetPoint("BOTTOMRIGHT")
    local emb = head:CreateTexture(nil, "ARTWORK"); emb:SetTexture(MEDIA .. "embleme-blanc"); emb:SetSize(38, 38); emb:SetPoint("LEFT", 20, 0)
    Skin(function() local p = Pal(); emb:SetVertexColor(p.accent[1], p.accent[2], p.accent[3]) end)
    local brand = Text(head, "disp", 24, "accent"); brand:SetPoint("LEFT", emb, "RIGHT", 8, -1); brand:SetText("LDS")

    local prev
    for i = #TABS, 1, -1 do
        local t = TABS[i]
        local b = Button(head, t[2], 80, 40, "link")
        b:SetWidth(math.max(60, (b.text:GetStringWidth() or 60) + 22))
        if prev then b:SetPoint("RIGHT", prev, "LEFT", 0, 0) else b:SetPoint("RIGHT", head, "RIGHT", -56, 0) end
        b:SetScript("OnClick", function() ShowTab(t[1]) end)
        nav[t[1]], prev = b, b
    end
    local close = Button(head, "×", 30, 30, "ghost"); close:SetPoint("RIGHT", -16, 0)
    close:SetLabelSize(16)
    close:SetScript("OnClick", function() LDS:Toggle() end)

    local frameBorder = CreateFrame("Frame", nil, main); frameBorder:SetAllPoints(); frameBorder:SetFrameLevel(main:GetFrameLevel() + 20)
    Border(frameBorder, "ink")
    local runner = AnimatedBorder(main)

    local builders = { home = BuildHome, rank = BuildRank, events = BuildEvents, dispo = BuildDispo, alerts = BuildAlerts, members = BuildMembers, look = BuildLook }
    for _, t in ipairs(TABS) do builders[t[1]](NewPage(t[1], t.dark)) end
    BuildGate(NewPage("gate"))

    main:SetScript("OnShow", function(self)
        -- Première ouverture : polices réappliquées et textes réécrits une fois, au cas où une
        -- police n'était pas encore prête (sinon des libellés restent vides jusqu'au /reload).
        if not self.fontsChecked then
            self.fontsChecked = true
            C_Timer.After(.3, function()
                LDS:Repaint()
                for _, fs in ipairs(allTexts) do
                    local t = fs:GetText()
                    if t and t ~= "" then fs:SetText(""); fs:SetText(t) end
                end
            end)
        end
        LDS:SnapshotRosterIfDirty()
        LDS:Freshen()
        RefreshNow()
        runner:Run(AnimOn("Border"))
    end)
    main:SetScript("OnHide", function()
        LDS:HideCard()
        if pages.rank then pages.rank.animSig = nil end
        runner:Run(false)
    end)
    -- Fenêtre ouverte : les nouvelles infos s'affichent dès qu'elles arrivent (messages de la
    -- guilde). En plus, toutes les 10 s : chiffres recalculés (temps de jeu qui avance) ;
    -- toutes les 30 s : liste de guilde redemandée.
    local tick, ask = 0, 0
    main:SetScript("OnUpdate", function(_, elapsed)
        tick, ask = tick + elapsed, ask + elapsed
        if tick >= 10 then tick = 0; LDS:Refresh() end
        if ask >= 30 then ask = 0; LDS:Freshen() end
    end)
    LDS:BuildShell()
    ShowTab("home")
end

-- Au chargement, seulement le bouton de minicarte et l'entrée dans les options du jeu.
function LDS:BuildShell()
    LDS:BuildMinimap()
    LDS:BuildSettingsPanel()
    LDS:ApplyWindowLook()
end

function LDS:Toggle()
    if not main then LDS:BuildUI() end
    local closing = main.fadeOut and main.fadeOut:IsPlaying()
    if main:IsShown() and not closing then
        if AnimOn("Open") then FadeOutHide(main, .12) else main:Hide() end
    else
        if main.fadeOut then main.fadeOut:Stop() end
        main:SetAlpha(1)
        main:Show()
        if AnimOn("Open") then FadeIn(main, .18, 0, .97) end
        ShowTab(current)
    end
end

------------------------------------------------------------------------
-- Bouton de minicarte
------------------------------------------------------------------------
function LDS:BuildMinimap()
    if LDS.minimapButton then return end
    local b = CreateFrame("Button", "LDSMinimapButton", Minimap)
    LDS.minimapButton = b
    b:SetSize(32, 32); b:SetFrameStrata("MEDIUM"); b:SetFrameLevel(8)
    b:RegisterForClicks("AnyUp"); b:RegisterForDrag("LeftButton")
    local icon = b:CreateTexture(nil, "ARTWORK"); icon:SetTexture(MEDIA .. "icone"); icon:SetSize(26, 26); icon:SetPoint("CENTER")
    local function place()
        local a = math.rad(LDS_DB.settings.minimap or 225)
        local rad = (Minimap:GetWidth() / 2) + 6
        b:ClearAllPoints()
        b:SetPoint("CENTER", Minimap, "CENTER", math.cos(a) * rad, math.sin(a) * rad)
    end
    b:SetScript("OnDragStart", function(self)
        self:SetScript("OnUpdate", function()
            local mx, my = Minimap:GetCenter()
            local cx, cy = GetCursorPosition()
            local s = Minimap:GetEffectiveScale()
            LDS_DB.settings.minimap = math.deg(math.atan2(cy / s - my, cx / s - mx))
            place()
        end)
    end)
    b:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
    b:SetScript("OnClick", function(_, btn)
        if btn == "RightButton" and LDS:IsMember() then LDS:ConfirmAlert() else LDS:Toggle() end
    end)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine("|c" .. LDS:AccentHex() .. "Lien du Sang|r")
        if LDS:IsMember() then
            GameTooltip:AddLine("Clic gauche : ouvrir", 1, 1, 1)
            GameTooltip:AddLine("Clic droit : prévenir la guilde (avec confirmation)", 1, 1, 1)
            GameTooltip:AddLine("Alertes : " .. (Alerts().enabled and "activées" or "désactivées"), .8, .8, .8)
        else
            GameTooltip:AddLine("Réservé aux membres de la guilde", 1, 1, 1)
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
function LDS:BuildSettingsPanel()
    if LDS.settingsPanel or not (Settings and Settings.RegisterCanvasLayoutCategory) then return end
    local f = CreateFrame("Frame")
    local t = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge"); t:SetPoint("TOPLEFT", 16, -16); t:SetText("Lien du Sang <LDS>")
    local d = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight"); d:SetPoint("TOPLEFT", 16, -44); d:SetWidth(520); d:SetJustifyH("LEFT")
    d:SetText("Les réglages de l'addon (alertes et apparence) sont dans sa propre fenêtre.")
    local b1 = CreateFrame("Button", nil, f, "UIPanelButtonTemplate"); b1:SetSize(200, 26); b1:SetPoint("TOPLEFT", 16, -76); b1:SetText("Réglages des alertes")
    b1:SetScript("OnClick", function() if SettingsPanel then HideUIPanel(SettingsPanel) end; LDS:OpenTab("alerts") end)
    local b2 = CreateFrame("Button", nil, f, "UIPanelButtonTemplate"); b2:SetSize(200, 26); b2:SetPoint("LEFT", b1, "RIGHT", 10, 0); b2:SetText("Apparence")
    b2:SetScript("OnClick", function() if SettingsPanel then HideUIPanel(SettingsPanel) end; LDS:OpenTab("look") end)
    local cat = Settings.RegisterCanvasLayoutCategory(f, "Lien du Sang")
    Settings.RegisterAddOnCategory(cat)
    LDS.settingsPanel = f
end

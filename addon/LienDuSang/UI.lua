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
               muted = { .74, .69, .71 }, line = { .36, .05, .09, 1 }, input = { 0, 0, 0, .55 }, grain = 0 },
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
local UP = { ["à"]="À",["â"]="Â",["ä"]="Ä",["ç"]="Ç",["é"]="É",["è"]="È",["ê"]="Ê",["ë"]="Ë",["î"]="Î",["ï"]="Ï",["ô"]="Ô",["ö"]="Ö",["ù"]="Ù",["û"]="Û",["ü"]="Ü",["œ"]="Œ",
             ["æ"]="Æ",["ø"]="Ø",["å"]="Å",["ñ"]="Ñ",["á"]="Á",["í"]="Í",["ó"]="Ó",["ú"]="Ú",["ã"]="Ã",["õ"]="Õ",["ý"]="Ý",["ì"]="Ì",["ò"]="Ò" }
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
-- Tailles minimales pour rester lisible (petits repères en Space Mono, textes d'aide en Inter).
local MIN_SIZE = { mono = 10, body = 11, bold = 11 }
local function Text(parent, kind, size, role, dark, justify)
    local fs = parent:CreateFontString(nil, "OVERLAY")
    allTexts[#allTexts + 1] = fs
    fs:SetJustifyH(justify or "LEFT")
    fs:SetWordWrap(true)
    fs.kind, fs.size, fs.role = kind, math.max(size or 12, MIN_SIZE[kind] or 0), role or "ink"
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
-- Bulles d'aide au survol
------------------------------------------------------------------------
-- body : texte, liste de lignes, ou fonction qui renvoie l'un ou l'autre (contenu à jour au survol).
local function ShowTip(owner, title, body, anchor)
    if type(title) == "function" then local t, b = title(); title = t; if b ~= nil then body = b end end
    if not title or title == "" then return end
    GameTooltip:SetOwner(owner, anchor or "ANCHOR_TOP")
    GameTooltip:ClearLines()
    GameTooltip:AddLine(title, 1, 1, 1)
    if type(body) == "function" then body = body() end
    if type(body) == "table" then
        for _, l in ipairs(body) do GameTooltip:AddLine(l, .85, .85, .85, true) end
    elseif body and body ~= "" then
        GameTooltip:AddLine(body, .85, .85, .85, true)
    end
    GameTooltip:Show()
end

-- Fiche d'un objet (jeton = numéro d'objet) ou d'un sort (« s » + numéro, enchantements), plus une ligne d'aide.
local function ItemTip(owner, tok, hint)
    GameTooltip:SetOwner(owner, "ANCHOR_TOPLEFT")
    local id, sid = tonumber(tok), tostring(tok or ""):match("^s(%d+)$")
    local ok = false
    if id and GameTooltip.SetItemByID then ok = pcall(GameTooltip.SetItemByID, GameTooltip, id)
    elseif sid and GameTooltip.SetSpellByID then ok = pcall(GameTooltip.SetSpellByID, GameTooltip, tonumber(sid)) end
    if not ok then GameTooltip:ClearLines(); GameTooltip:AddLine((LDS.TokenName and LDS:TokenName(tok)) or "?", 1, 1, 1) end
    if hint then GameTooltip:AddLine(hint, .5, .85, .5) end
    GameTooltip:Show()
end
LDS.ShowTip = ShowTip

-- Bulle sur n'importe quel cadre (sans écraser ses scripts de survol).
local function Tip(frame, title, body, anchor)
    frame.tipTitle, frame.tipBody, frame.tipAnchor = title, body, anchor
    if frame.tipHooked then return frame end
    frame.tipHooked = true
    if frame.EnableMouse and not frame:IsMouseEnabled() then frame:EnableMouse(true) end
    local function enter(self) if self.tipTitle then ShowTip(self, self.tipTitle, self.tipBody, self.tipAnchor) end end
    local function leave(self) if self.tipTitle then GameTooltip:Hide() end end
    if frame:GetScript("OnEnter") then frame:HookScript("OnEnter", enter) else frame:SetScript("OnEnter", enter) end
    if frame:GetScript("OnLeave") then frame:HookScript("OnLeave", leave) else frame:SetScript("OnLeave", leave) end
    return frame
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
    b:SetScript("OnEnter", function(self)
        self.hover = true; self:Paint()
        if self.tipTitle then ShowTip(self, self.tipTitle, self.tipBody, self.tipAnchor) end
    end)
    b:SetScript("OnLeave", function(self) self.hover = false; self:Paint(); if self.tipTitle then GameTooltip:Hide() end end)
    b:SetScript("OnHide", function(self) self.hover = false end)
    b.tipHooked = true
    function b:SetLabelSize(n) self.text.size = n; SetFont(self.text, self.text.kind, n) end
    function b:SetTip(title, body, anchor) self.tipTitle, self.tipBody, self.tipAnchor = title, body, anchor; return self end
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
        else rail:SetVertexColor(p.muted[1], p.muted[2], p.muted[3], .8) end
        if on then knob:SetVertexColor(1, 1, 1, 1) else knob:SetVertexColor(.94, .93, .93, 1) end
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

-- Barre segmentée : items = { { clé, libellé, bulle (facultatif) } } ; seg:Select(clé).
local function Segmented(parent, items, dark, h)
    h = h or 26
    local seg = CreateFrame("Frame", nil, parent)
    Border(seg, "line", dark)
    seg.btns = {}
    local x = 4
    for _, it in ipairs(items) do
        local b = Button(seg, it[2], 80, h, "chip", dark)
        b:SetWidth(math.max(80, math.floor((b.text:GetStringWidth() or 60) + 30)))
        b:SetPoint("LEFT", x, 0); x = x + b:GetWidth()
        b.key = it[1]
        if it[3] then b:SetTip(it[2], it[3]) end
        seg.btns[#seg.btns + 1] = b
        seg[it[1]] = b
    end
    seg:SetSize(x + 4, h + 8)
    function seg:Select(key) for _, b in ipairs(self.btns) do b.active = (b.key == key); b:Paint() end end
    return seg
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
function LDS:ShowCopy(title, url, kicker)
    if not copy then
        copy = CreateFrame("Frame", "LDSCopyFrame", UIParent)
        copy:SetSize(420, 132); copy:SetPoint("CENTER", 0, 180); copy:SetFrameStrata("FULLSCREEN_DIALOG")
        copy:EnableMouse(true)
        Background(copy); Border(copy, "ink")
        local bar = Fill(copy, "ARTWORK", "accent"); bar:SetPoint("TOPLEFT"); bar:SetPoint("TOPRIGHT"); bar:SetHeight(4)
        copy.kicker = Text(copy, "mono", 9, "muted"); copy.kicker:SetPoint("TOPLEFT", 18, -18); copy.kicker:SetWidth(316); copy.kicker:SetWordWrap(false)
        copy.title = Text(copy, "disp", 24, "accent"); copy.title:SetPoint("TOPLEFT", 18, -32)
        copy.box = Input(copy, 384); copy.box:SetPoint("TOPLEFT", 18, -76)
        copy.box:SetScript("OnEscapePressed", function() copy:Hide() end)
        copy.box:SetScript("OnKeyUp", function(_, key) if key == "C" and IsControlKeyDown() then copy:Hide(); LDS:Print(copy.isLink and "Lien copié." or "Texte copié.") end end)
        local close = Button(copy, "Fermer", 70, 22, "ghost"); close:SetPoint("TOPRIGHT", -12, -12)
        close:SetScript("OnClick", function() copy:Hide() end)
        tinsert(UISpecialFrames, "LDSCopyFrame")
    end
    copy.title:SetText(title)
    copy.isLink = kicker == nil
    copy.kicker:SetText(kicker or "CTRL+C POUR COPIER, PUIS COLLE DANS TON NAVIGATEUR")
    copy.box:SetText(url)
    if copy.box.SetCursorPosition then copy.box:SetCursorPosition(0) end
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
    mini:SetSize(260, 42); mini:SetFrameStrata("MEDIUM")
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
    mini.top = Text(mini, "mono", 10, "ink"); mini.top:SetPoint("TOPLEFT", 54, -7); mini.top:SetWidth(198); mini.top:SetWordWrap(false)
    mini.goal = Text(mini, "mono", 10, "muted"); mini.goal:SetPoint("TOPLEFT", 54, -21); mini.goal:SetWidth(198); mini.goal:SetWordWrap(false)
    mini.track = Fill(mini, "ARTWORK", "line"); mini.track:SetPoint("BOTTOMLEFT", 54, 6); mini.track:SetSize(198, 3)
    mini.bar = Fill(mini, "OVERLAY", "accent"); mini.bar:SetPoint("LEFT", mini.track, "LEFT"); mini.bar:SetHeight(3)
    mini:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:AddLine("Lien du Sang")
        GameTooltip:AddLine("Ton rang au classement Général de la semaine et l'objectif de la guilde.", 1, 1, 1, true)
        if self.goalFull then GameTooltip:AddLine(self.goalFull, 1, .82, 0, true) end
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
    -- En pourcentage sur la mini-barre (court) ; les chiffres complets sont dans la bulle.
    local pct = math.floor(100 * sum / math.max(1, target))
    mini.goal:SetText(Upper((auto and "Défi " or "Objectif ") .. gl .. (done and (auto and " réussi !" or " atteint !") or (" : " .. pct .. " %"))))
    mini.goalFull = (auto and "Défi " or "Objectif ") .. gl .. " : " .. LDS:GoalText(gk, sum) .. " / " .. LDS:GoalText(gk, target)
    mini.bar:SetWidth(math.max(2, math.min(198, 198 * sum / math.max(1, target))))
    mini:Show()
end

------------------------------------------------------------------------
-- Fenêtre principale
------------------------------------------------------------------------
local W, H, HEAD = 780, 540, 58
local main, nav, pages = nil, {}, {}
LDS.UIPages = pages   -- pour les tests et le diagnostic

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
    { "atelier", "Atelier" },
    { "alerts",  "Alertes" },
    { "members", "Membres" },
    { "recruit", "Recrutement" },
    { "look",    "Apparence" },
}

-- Onglets du haut : 6 catégories. « Sorties » regroupe les sorties prévues, « Qui est dispo ? » et les alertes
-- (sous-onglets en haut de la page) ; « Métiers » a ses propres sous-onglets (Demandes, Artisans, Mes métiers).
local GROUPS = {
    { key = "home",    label = "Accueil",    subs = { "home" }, tip = "Ta semaine en un coup d'œil, et ce qui t'attend." },
    { key = "rank",    label = "Classement", subs = { "rank" }, tip = "Classements de la semaine, depuis toujours, et tableau d'honneur." },
    { key = "play",    label = "Sorties",    subs = { "events", "dispo", "alerts" }, tip = "Sorties prévues, qui cherche du monde, et alertes quand un membre est attaqué." },
    { key = "atelier", label = "Métiers",    subs = { "atelier" }, tip = "Demandes de craft, de récolte et de recettes ; qui sait faire quoi ; campement." },
    { key = "members", label = "Membres",    subs = { "members", "recruit" }, tip = "Qui est connecté, où, qui a l'addon ; et les classes et métiers à recruter." },
    { key = "look",    label = "Réglages",   subs = { "look" }, tip = "Apparence de la fenêtre et animations." },
}
local SUBLABELS = { events = "Sorties prévues", dispo = "Qui est dispo ?", alerts = "Alertes", members = "Membres", recruit = "Recrutement" }
local SUBTIPS = {
    events = "Les sorties proposées par la guilde : inscris-toi ou propose la tienne.",
    dispo = "Chercher du monde maintenant, ou voir qui cherche un groupe.",
    alerts = "Prévenir la guilde quand tu es attaqué, et choisir les alertes que tu reçois.",
    members = "Qui est connecté, où, et qui a l'addon.",
    recruit = "Les classes et les métiers qui manquent, et une annonce prête à envoyer.",
}
-- Bulle du bouton « ? » : à quoi sert la page affichée.
local HELP = {
    home = { "Accueil", { "Le défi de la semaine, ton titre et ta place au classement.",
        "À droite : ce qui t'attend (prochaine sortie, demandes de métier, qui cherche du monde). Clique pour y aller.",
        "« Message à la guilde » : écrit dans le chat de guilde ; « + Discord » le publie aussi sur le Discord." } },
    rank = { "Classement", { "Semaine : depuis lundi. Total : depuis la création du personnage. Honneur : les vainqueurs de chaque semaine.",
        "Clique sur un nom pour voir sa fiche ; la molette fait défiler la liste.", "Survole « ? » à droite des catégories pour le détail des points." } },
    events = { "Sorties prévues", { "Propose une sortie avec le formulaire (titre, lieu, jour, heure), puis « Publier ». Type « Camp » : un campement de guilde.",
        "Les membres s'inscrivent avec « Je viens ». Survole une sortie pour voir tous les inscrits.",
        "« Inviter » invite tous les inscrits d'un clic (organisateur et officiers)." } },
    dispo = { "Qui est dispo ?", { "Dis à la guilde que tu cherches du monde maintenant : donjon, PvP, quêtes…",
        "Ton annonce disparaît seule à la fin de la durée choisie. Les autres peuvent t'écrire ou t'inviter d'un clic." } },
    alerts = { "Alertes", { "« Prévenir la guilde » envoie ta zone et ta position aux membres connectés.",
        "À droite, choisis ce que tu reçois : fenêtre, son, message, silence en combat…" } },
    atelier = { "Métiers", { "Demandes : les crafts, récoltes et recettes à apprendre demandés dans la guilde.",
        "Artisans : qui sait faire quoi. Clique sur un métier pour voir ses recettes, puis sur un artisan pour ne voir que les siennes.",
        "Clique sur une recette : la demande se prépare, adressée à cet artisan. Survole-la pour voir l'objet.",
        "Mes métiers : ce que tu partages, ton objet de camp et tes prochains paliers.",
        "« + Nouvelle demande » pour demander un objet (Maj+clic sur un objet remplit son nom)." } },
    members = { "Membres", { "Les membres de la guilde avec leur niveau, leur classe et leur zone.",
        "Le petit emblème devant un nom : ce membre a l'addon (survole-le pour sa version)." } },
    recruit = { "Recrutement", { "Les classes des membres actifs (vus ces 30 jours). « À recruter » : personne ne la joue, ou bien moins que la moyenne.",
        "Les métiers comptent les membres qui ont l'addon ; « personne » : à chercher en priorité.",
        "« Écrire dans le canal Recrutement » met l'annonce dans ta fenêtre de discussion : relis-la et appuie sur Entrée. Ce canal n'existe qu'en ville." } },
    look = { "Réglages", { "Apparence de la fenêtre : thème, couleur, transparence, taille, animations.",
        "Les alertes se règlent dans Sorties › Alertes." } },
    gate = { "Lien du Sang", { "Cette fenêtre est réservée aux membres de la guilde." } },
}
local groupOf = {}
for _, g in ipairs(GROUPS) do for _, k in ipairs(g.subs) do groupOf[k] = g end end

local reqCard
local function ShowTab(key)
    if LDS.HideCard then LDS:HideCard() end
    if reqCard then reqCard:Hide() end  -- la fiche d'une demande ne reste pas ouverte sur un autre onglet
    if not LDS:IsMember() then key = "gate"
    elseif key == "gate" or not pages[key] then key = LDS.lastTab or "home" end
    if key ~= "gate" then LDS.lastTab = key end
    local prev = current
    current = key
    for k, p in pairs(pages) do p:SetShown(k == key) end
    local g = groupOf[key]
    if g then g.last = key end
    for k, b in pairs(nav) do b.active = (g ~= nil and k == g.key); b:SetShown(key ~= "gate"); b:Paint() end
    if pages[key] and pages[key].subnav then
        for _, sb in ipairs(pages[key].subnav) do sb.active = sb.key == key; sb:Paint() end
    end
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
    p._kicker = k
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
-- onTheme : le texte suit le thème de la page (papier ou nuit). Sur papier, les couleurs de classe
-- trop claires (Prêtre blanc, Voleur jaune, Chasseur, Mage…) sont foncées pour rester lisibles.
local function colored(name, token, onTheme)
    local c = classColor(token)
    if c and onTheme and Pal() == PALETTES.papier then
        local r, g, b = tonumber(c:sub(5, 6), 16), tonumber(c:sub(7, 8), 16), tonumber(c:sub(9, 10), 16)
        if r and g and b then
            local lum = (.299 * r + .587 * g + .114 * b) / 255
            if lum > .45 then
                local k = .45 / lum
                c = string.format("|cff%02x%02x%02x", math.floor(r * k), math.floor(g * k), math.floor(b * k))
            end
        end
    end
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
local HOME_BAR = 404   -- largeur de la colonne de gauche de l'accueil (barres du défi et du titre)
local function BuildHome(p)
    Header(p, "Guilde Horde · WoW Forever", "Lien du Sang", -24)
    local lead = Text(p, "body", 13, "ink"); lead:SetPoint("TOPLEFT", 36, -98); lead:SetWidth(440)
    lead:SetText("PvP sauvage, donjons et raids, sans horaires imposés. Recrutement ouvert à toutes les classes et à tous les niveaux.")

    local d = Button(p, "Discord de la guilde", 176, 30, "accent"); d:SetPoint("TOPLEFT", 36, -142)
    d:SetScript("OnClick", function() LDS:ShowCopy("Discord de la guilde", LDS.DISCORD) end)
    d:SetTip("Discord de la guilde", "Affiche le lien d'invitation, prêt à copier (Ctrl+C).")
    local s = Button(p, "Site et classement", 160, 30, "ghost"); s:SetPoint("LEFT", d, "RIGHT", 10, 0)
    s:SetScript("OnClick", function() LDS:ShowCopy("Site de la guilde", LDS.SITE) end)
    s:SetTip("Site de la guilde", "Classements, tableau d'honneur, sorties et membres, mis à jour chaque soir.")

    Emblem(p, 636, -98, 156)

    -- Nouvelle version disponible
    p.newer = Text(p, "mono", 10, "accent", false, "RIGHT"); p.newer:SetPoint("TOPRIGHT", -36, -14); p.newer:SetWidth(420)

    -- Colonne de gauche : ta semaine (défi de la guilde, titre, ta course)
    p.goalK = Text(p, "mono", 10, "muted"); p.goalK:SetPoint("TOPLEFT", 36, -196); p.goalK:SetWidth(HOME_BAR - 96); p.goalK:SetWordWrap(false)
    p.goalV = Text(p, "bold", 14, "ink"); p.goalV:SetPoint("TOPLEFT", 36, -212); p.goalV:SetWidth(HOME_BAR - 96); p.goalV:SetWordWrap(false)
    p.goalTrack = Fill(p, "ARTWORK", "line"); p.goalTrack:SetPoint("TOPLEFT", 36, -236); p.goalTrack:SetSize(HOME_BAR, 6)
    p.goalBar = Fill(p, "OVERLAY", "accent"); p.goalBar:SetPoint("LEFT", p.goalTrack, "LEFT"); p.goalBar:SetHeight(6)
    p.titleL = Text(p, "mono", 10, "muted"); p.titleL:SetPoint("TOPLEFT", 36, -254); p.titleL:SetWidth(HOME_BAR); p.titleL:SetWordWrap(false)
    p.titleTrack = Fill(p, "ARTWORK", "line"); p.titleTrack:SetPoint("TOPLEFT", 36, -270); p.titleTrack:SetSize(HOME_BAR, 3)
    p.titleBar = Fill(p, "OVERLAY", "accent"); p.titleBar:SetPoint("LEFT", p.titleTrack, "LEFT"); p.titleBar:SetHeight(3)
    -- Ta course : ton rang de la semaine au Général, avec les joueurs juste au-dessus et juste en dessous.
    p.raceK = Text(p, "mono", 10, "muted"); p.raceK:SetPoint("TOPLEFT", 36, -283); p.raceK:SetWidth(HOME_BAR); p.raceK:SetWordWrap(false)
    p.race = {}
    for i = 1, 5 do
        local t = Text(p, "mono", 10, "ink"); t:SetPoint("TOPLEFT", 36, -285 - i * 13); t:SetWidth(HOME_BAR); t:SetWordWrap(false)
        p.race[i] = t
    end
    p.goalParts = { p.goalK, p.goalV, p.goalTrack, p.goalBar, p.titleL, p.titleTrack, p.titleBar, p.raceK, p.race[1], p.race[2], p.race[3], p.race[4], p.race[5] }

    -- Colonne de droite : ce qui t'attend (chaque ligne mène à la bonne page).
    local nk = Text(p, "mono", 10, "muted"); nk:SetPoint("TOPLEFT", 488, -196); nk:SetText("CE QUI T'ATTEND")
    p.next = {}
    for i = 1, 4 do
        local b = CreateFrame("Button", nil, p); b:SetSize(256, 44); b:SetPoint("TOPLEFT", 488, -212 - (i - 1) * 48)
        b:EnableMouse(true); b:RegisterForClicks("LeftButtonUp")
        b.hl = Fill(b, "BACKGROUND", "panel"); b.hl:SetAllPoints(); b.hl:Hide()
        b.mark = Fill(b, "ARTWORK", "accent"); b.mark:SetPoint("TOPLEFT"); b.mark:SetPoint("BOTTOMLEFT"); b.mark:SetWidth(2)
        b.k = Text(b, "mono", 10, "accent"); b.k:SetPoint("TOPLEFT", 12, -7); b.k:SetWidth(216); b.k:SetWordWrap(false)
        b.t = Text(b, "body", 12, "ink"); b.t:SetPoint("TOPLEFT", 12, -23); b.t:SetWidth(216); b.t:SetWordWrap(false)
        b.go = Text(b, "bold", 16, "muted", false, "RIGHT"); b.go:SetPoint("RIGHT", -8, 0); b.go:SetText("›")
        b:SetScript("OnEnter", function(self) self.hl:Show(); if self.tipTitle then ShowTip(self, self.tipTitle, self.tipBody, "ANCHOR_RIGHT") end end)
        b:SetScript("OnLeave", function(self) self.hl:Hide(); GameTooltip:Hide() end)
        b:SetScript("OnClick", function(self) if self.onClick then self.onClick() elseif self.tab then ShowTab(self.tab) end end)
        p.next[i] = b
    end

    -- Message à la guilde
    local msg = Input(p, HOME_BAR - 168, "Message à la guilde"); msg:SetPoint("TOPLEFT", 36, -392); msg:SetMaxLetters(200)
    local mg = Button(p, "Guilde", 70, 28, "ghost"); mg:SetPoint("LEFT", msg, "RIGHT", 8, 0)
    mg:SetScript("OnClick", function() LDS:SendGuildMessage(msg:GetText(), true, false); msg:SetText("") end)
    mg:SetTip("Envoyer dans le chat de guilde", "Aussi avec la touche Entrée.")
    local md = Button(p, "+ Discord", 82, 28, "accent"); md:SetPoint("LEFT", mg, "RIGHT", 8, 0)
    md:SetScript("OnClick", function() LDS:SendGuildMessage(msg:GetText(), true, true); msg:SetText("") end)
    md:SetTip("Guilde + Discord", "Écrit dans le chat de guilde, et le publie aussi sur le Discord à la prochaine mise à jour du site (une fois par jour, le soir).")
    msg:SetScript("OnEnterPressed", function(self) LDS:SendGuildMessage(self:GetText(), true, false); self:SetText(""); self:ClearFocus() end)

    -- Officiers : régler l'objectif de la semaine sans commande.
    p.goalEdit = Button(p, "Modifier", 84, 22, "ghost"); p.goalEdit:SetPoint("TOPRIGHT", p, "TOPLEFT", 36 + HOME_BAR, -205)
    p.goalEdit:SetTip("Modifier l'objectif de la semaine", "Officiers : choisis la catégorie et le nombre à atteindre ensemble. Sans objectif, un défi est calculé tout seul.")
    local ed = CreateFrame("Frame", nil, p); ed:SetSize(HOME_BAR, 84); ed:SetPoint("TOPLEFT", 36, -196); ed:Hide()
    p.goalEditor = ed
    local edK = Text(ed, "mono", 10, "muted"); edK:SetPoint("TOPLEFT"); edK:SetText("OBJECTIF DE LA SEMAINE : CATÉGORIE, PUIS NOMBRE")
    local GOAL_CHOICES = { { "pts", "Général", "PTS" }, { "lvl", "Leveling", "NIVEAUX" }, { "hk", "PvP", "VICTOIRES" }, { "sec", "Temps de jeu", "HEURES" } }
    ed.chips, ed.key = {}, "pts"
    local prev
    for _, c in ipairs(GOAL_CHOICES) do
        local b = Button(ed, c[2], 80, 26, "chip")
        b:SetWidth(math.max(70, math.floor((b.text:GetStringWidth() or 50) + 26)))
        if prev then b:SetPoint("LEFT", prev, "RIGHT", 4, 0) else b:SetPoint("TOPLEFT", ed, "TOPLEFT", 0, -16) end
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
    ed.num = Input(ed, 76, nil); ed.num:SetPoint("TOPLEFT", ed, "TOPLEFT", 0, -52); ed.num:SetNumeric(true); ed.num:SetMaxLetters(6)
    ed.unit = Text(ed, "mono", 10, "muted"); ed.unit:SetPoint("LEFT", ed.num, "RIGHT", 6, 0)
    ed.ok = Button(ed, "Valider", 70, 26, "accent"); ed.ok:SetPoint("LEFT", ed.num, "RIGHT", 84, 0)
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
    local band = CreateFrame("Frame", nil, p); band:SetPoint("BOTTOMLEFT"); band:SetPoint("BOTTOMRIGHT"); band:SetHeight(54)
    local bb = Fill(band, "BACKGROUND", "accent"); bb:SetAllPoints()
    p.stats = {}
    local labels = { "membres", "classés cette semaine", "ton rang cette semaine" }
    for i = 1, 3 do
        local cell = CreateFrame("Frame", nil, band); cell:SetSize(W / 3, 54); cell:SetPoint("TOPLEFT", (i - 1) * W / 3, 0)
        if i > 1 then local sep = cell:CreateTexture(nil, "ARTWORK"); sep:SetColorTexture(1, 1, 1, .28); sep:SetPoint("TOPLEFT", 0, -12); sep:SetPoint("BOTTOMLEFT", 0, 12); sep:SetWidth(1) end
        local n = Text(cell, "disp", 30, "white"); n:SetPoint("LEFT", 30, 2)
        local l = Text(cell, "body", 12, "white"); l:SetPoint("LEFT", n, "RIGHT", 10, -2); l:SetText(labels[i])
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
    p.segW:SetTip("Semaine", "Depuis lundi : tout le monde repart de zéro chaque semaine.")
    p.segT:SetTip("Total", "Depuis la création du personnage.")
    p.segH:SetTip("Tableau d'honneur", "Le 1er de chaque catégorie, semaine après semaine, et les records de la guilde.")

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

    local help = Button(p, "Barème", 70, 24, "ghost", true); help:SetPoint("TOPRIGHT", -36, -99)
    p.help = help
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
function LDS:ConfirmDeleteEvent(e)
    if not StaticPopupDialogs or not StaticPopup_Show then return LDS:DeleteEvent(e.id) end
    StaticPopupDialogs["LDS_DELETE_EVENT"] = StaticPopupDialogs["LDS_DELETE_EVENT"] or {
        text = "Supprimer la sortie « %s » ?\nLes inscrits ne la verront plus.",
        button1 = "Supprimer", button2 = "Garder",
        OnAccept = function(_, data) if data then LDS:DeleteEvent(data) end end,
        timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
    }
    local dlg = StaticPopup_Show("LDS_DELETE_EVENT", e.title or "?")
    if dlg then dlg.data = e.id end
end
local function BuildEvents(p)
    Header(p, "Inscriptions en jeu, affichées sur le site", "Prochaines sorties", -24)
    p.offset = 0
    local title = Input(p, 170, "Titre"); title:SetPoint("TOPLEFT", 36, -114); title:SetMaxLetters(40)
    local place = Input(p, 118, "Lieu"); place:SetPoint("LEFT", title, "RIGHT", 8, 0); place:SetMaxLetters(30)
    local day = Input(p, 70, "Jour"); day:SetPoint("LEFT", place, "RIGHT", 8, 0)
    local hour = Input(p, 60, "Heure"); hour:SetPoint("LEFT", day, "RIGHT", 8, 0)
    Tip(day, "Jour de la sortie", "Au format JJ/MM, par exemple 27/12.")
    Tip(hour, "Heure de la sortie", "Au format HH:MM, par exemple 21:00.")
    local typ = Button(p, "PvP", 64, 28, "chip"); typ:SetPoint("LEFT", hour, "RIGHT", 8, 0)
    typ.kind = "PvP"
    local NEXT_TYPE = { PvP = "PvE", PvE = "Camp", Camp = "PvP" }
    typ:SetScript("OnClick", function() typ.kind = NEXT_TYPE[typ.kind] or "PvP"; typ.text:SetText(typ.kind) end)
    typ.label = Text(p, "mono", 10, "muted"); typ.label:SetPoint("BOTTOMLEFT", typ, "TOPLEFT", 0, 4); typ.label:SetText("TYPE")
    typ:SetTip("Type de sortie", "Clique pour changer : PvP (sauvage, champs de bataille), PvE (donjon, raid, quêtes) ou Camp (campement de guilde : un cuisinier allume le feu, chacun pose l'objet de camp de son métier).")
    title:SetScript("OnEnterPressed", function(self) self:ClearFocus(); place:SetFocus() end)
    place:SetScript("OnEnterPressed", function(self) self:ClearFocus(); day:SetFocus() end)
    day:SetScript("OnEnterPressed", function(self) self:ClearFocus(); hour:SetFocus() end)
    -- Places (donjons, raids) : clic pour changer ; « Libre » = sans limite.
    local PLACES = { false, 5, 10, 20, 40 }
    local slots = Button(p, "Libre", 64, 28, "chip"); slots:SetPoint("LEFT", typ, "RIGHT", 8, 0)
    slots.i = 1
    slots.label = Text(p, "mono", 10, "muted"); slots.label:SetPoint("BOTTOMLEFT", slots, "TOPLEFT", 0, 4); slots.label:SetText("PLACES")
    slots:SetTip("Nombre de places", "Clique pour changer : libre (sans limite), 5, 10, 20 ou 40. Avec des places, chacun choisit son rôle en s'inscrivant (tank, soin, dégâts).")
    slots:SetScript("OnClick", function()
        slots.i = slots.i % #PLACES + 1
        local v = PLACES[slots.i]
        slots.text:SetText(v and tostring(v) or "Libre"); slots.active = v and true or false; slots:Paint()
    end)
    local add = Button(p, "Publier", 90, 28, "accent"); add:SetPoint("LEFT", slots, "RIGHT", 8, 0)
    add:SetTip("Publier la sortie", "Elle s'affiche chez tous les membres qui ont l'addon, puis sur le site et sur Discord.")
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
        r.meta = Text(r, "body", 11, "muted"); r.meta:SetPoint("TOPLEFT", 66, -35); r.meta:SetWidth(420); r.meta:SetWordWrap(false)
        r.meta2 = Text(r, "body", 11, "ink"); r.meta2:SetPoint("TOPLEFT", 66, -51); r.meta2:SetWidth(420); r.meta2:SetWordWrap(false)
        Tip(r, function() return r.tipT end, function() return r.tipB end, "ANCHOR_TOPLEFT")
        r.join = Button(r, "Je viens", 100, 30, "accent"); r.join:SetPoint("RIGHT", -36, -2)
        r.inv = Button(r, "Inviter", 70, 30, "ghost"); r.inv:SetPoint("RIGHT", r.join, "LEFT", -6, 0)
        r.join:SetTip("Inscription", "Clique pour t'inscrire ; clique à nouveau pour te désinscrire. Avec des places, choisis ton rôle.")
        r.inv:SetTip("Inviter les inscrits", "Envoie une invitation de groupe à tous les inscrits connectés.")
        r.del = Button(r, "×", 28, 30, "ghost"); r.del:SetPoint("RIGHT", 0, -2)
        r.del:SetTip("Supprimer la sortie", "Pour l'organisateur et les officiers. Une confirmation est demandée.")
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
    big:SetTip("Prévenir la guilde", "Envoie ta zone et ta position aux membres connectés, avec un bouton « J'arrive » et une flèche pour te rejoindre.")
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
    local master = Switch(col, "Alertes de la guilde", "Désactivé : aucune alerte ne s'affiche.",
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
    e3:SetPoint("TOPLEFT", 0, y); y = y - 42
    local e4 = Switch(col, "Demandes de métier", "Craft, récolte ou recette demandé à toi ou à ton métier.", function() return A().craft ~= false end, function(v) A().craft = v end)
    e4:SetPoint("TOPLEFT", 0, y)
end

-- MEMBRES --------------------------------------------------------------
local MEMBER_ROWS = 12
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
    local kind = Button(p, kinds[1], 150, 28, "chip"); kind:SetPoint("TOPLEFT", 36, -114)
    kind.i = 1
    kind:SetScript("OnClick", function() kind.i = kind.i % #kinds + 1; kind.text:SetText(kinds[kind.i]) end)
    kind:SetTip("Activité", "Clique pour changer : " .. table.concat(kinds, ", ") .. ".")
    local kl = Text(p, "mono", 10, "muted"); kl:SetPoint("BOTTOMLEFT", kind, "TOPLEFT", 0, 4); kl:SetText("ACTIVITÉ")
    local note = Input(p, 250, "Précision (lieu, niveau…)"); note:SetPoint("LEFT", kind, "RIGHT", 10, 0); note:SetMaxLetters(40)
    local dur = Button(p, "1 h", 70, 28, "chip"); dur:SetPoint("LEFT", note, "RIGHT", 10, 0); dur.i = 2
    dur:SetTip("Durée de l'annonce", "Clique pour changer : 30 min, 1 h ou 2 h. Ensuite, elle disparaît toute seule.")
    local dl = Text(p, "mono", 10, "muted"); dl:SetPoint("BOTTOMLEFT", dur, "TOPLEFT", 0, 4); dl:SetText("PENDANT")
    dur:SetScript("OnClick", function()
        dur.i = dur.i % #durations + 1
        local m = durations[dur.i]; dur.text:SetText(m < 60 and (m .. " min") or ((m / 60) .. " h"))
    end)
    p.post = Button(p, "Je cherche du monde", 170, 28, "accent"); p.post:SetPoint("LEFT", dur, "RIGHT", 10, 0)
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
        r.write:SetTip("Écrire", "Ouvre un message privé (chuchotement) vers ce membre.")
        r.inv = Button(r, "Inviter", 86, 30, "accent"); r.inv:SetPoint("RIGHT", 0, -4)
        r.inv:SetTip("Inviter", "Invite ce membre dans ton groupe.")
        r:Hide(); p.rows[i] = r
    end
    p.empty = Text(p, "body", 12, "muted"); p.empty:SetPoint("TOPLEFT", 36, -200); p.empty:SetWidth(600)
    p.empty:SetText("Personne ne cherche de groupe pour l'instant. Lance une annonce : donjon, champ de bataille, PvP sauvage, quêtes…")
end

------------------------------------------------------------------------
-- Atelier : demandes de craft, de récolte et de patrons ; artisans ; mes métiers.
------------------------------------------------------------------------
local AT_ROWS = 4

-- Fiche d'une demande (par-dessus la fenêtre, comme la fiche joueur).
local function BuildReqCard()
    reqCard = CreateFrame("Frame", nil, main); reqCard:SetSize(560, 372); reqCard:SetPoint("CENTER", 0, -14)
    reqCard:SetFrameLevel(main:GetFrameLevel() + 40); reqCard:EnableMouse(true); reqCard:Hide()
    local bg = Fill(reqCard, "BACKGROUND", "panel", true); bg:SetAllPoints()
    Skin(function() local pl = Pal(true); bg:SetVertexColor(pl.panel[1], pl.panel[2], pl.panel[3], .97) end)
    Border(reqCard, "accent", true)
    reqCard.close = Button(reqCard, "×", 28, 28, "ghost", true); reqCard.close:SetPoint("TOPRIGHT", -10, -10)
    reqCard.close:SetScript("OnClick", function() reqCard:Hide() end)
    reqCard.tag = Text(reqCard, "mono", 9, "accent", true); reqCard.tag:SetPoint("TOPLEFT", 20, -18)
    reqCard.title = Text(reqCard, "disp", 24, "ink", true); reqCard.title:SetPoint("TOPLEFT", 20, -32); reqCard.title:SetWidth(480); reqCard.title:SetWordWrap(false)
    reqCard.meta = Text(reqCard, "body", 11, "muted", true); reqCard.meta:SetPoint("TOPLEFT", 20, -66); reqCard.meta:SetWidth(520)
    reqCard.note = Text(reqCard, "body", 12, "ink", true); reqCard.note:SetPoint("TOPLEFT", 20, -104); reqCard.note:SetWidth(520)
    reqCard.matsK = Text(reqCard, "mono", 9, "muted", true); reqCard.matsK:SetPoint("TOPLEFT", 20, -136); reqCard.matsK:SetText("COMPOSANTS")
    reqCard.lines = {}
    for i = 1, 6 do
        local l = CreateFrame("Frame", nil, reqCard); l:SetSize(520, 24); l:SetPoint("TOPLEFT", 20, -150 - (i - 1) * 26)
        l.t = Text(l, "body", 12, "ink", true); l.t:SetPoint("LEFT", 0, 0); l.t:SetWidth(520); l.t:SetWordWrap(false)
        l:Hide(); reqCard.lines[i] = l
    end
    reqCard.none = Text(reqCard, "body", 11, "muted", true); reqCard.none:SetPoint("TOPLEFT", 20, -152); reqCard.none:SetWidth(520)
    reqCard.acts = {}
    for i = 1, 4 do
        local b = Button(reqCard, "", 120, 30, i == 1 and "accent" or "ghost", true)
        b:SetPoint("BOTTOMLEFT", 20 + (i - 1) * 128, 18); b:Hide(); reqCard.acts[i] = b
    end
end

-- Actions possibles sur une demande, selon qui regarde : { { libellé, fonction } }
local function reqActions(r)
    local acts, me = {}, LDS:MyDisplay()
    local mineFrom = LDS:IsMe(r.from) or r.from == me
    local mineBy = r.by and (LDS:IsMe(r.by) or r.by == me)
    if r.done or r.state == "done" or r.state == "cancel" then return acts end
    if mineFrom then
        if r.state == "ready" or r.state == "taken" then acts[#acts + 1] = { "Reçue, merci !", function() LDS:SetRequestState(r.id, "done") end } end
        acts[#acts + 1] = { "Annuler", function() LDS:SetRequestState(r.id, "cancel") end }
        if r.by then acts[#acts + 1] = { "Écrire à " .. (LDS.Short(r.by):match("^(%S+)") or r.by), function() LDS:WhisperTo(r.by) end } end
    else
        if r.state == "open" then
            acts[#acts + 1] = { r.kind == "p" and "Je l'ai / je l'apprends" or "Je m'en occupe", function() LDS:SetRequestState(r.id, "taken") end }
            if r.to ~= "" and (LDS:IsMe(r.to) or r.to == me) then acts[#acts + 1] = { "Je ne peux pas", function() LDS:SetRequestState(r.id, "refused") end } end
        elseif r.state == "taken" and mineBy then
            acts[#acts + 1] = { r.kind == "p" and "C'est appris" or "Prête", function() LDS:SetRequestState(r.id, "ready") end }
            acts[#acts + 1] = { "Je ne peux plus", function() LDS:SetRequestState(r.id, "refused") end }
        end
        acts[#acts + 1] = { "Écrire à " .. (LDS.Short(r.from):match("^(%S+)") or r.from), function() LDS:WhisperTo(r.from) end }
    end
    return acts
end

local function reqTitle(r)
    local n = r.name or "?"
    local c = r.tok and LDS:TokenColor(r.tok)
    if c then n = c .. n .. "|r" end
    if r.kind == "p" then return (LDS:RecipeWord(r.prof)) .. " : " .. n end
    return (r.qty or 1) .. "× " .. n
end

local function reqStateText(r)
    if r.done or r.state == "done" then return "REÇUE" .. (r.by and r.by ~= "" and (" · PAR " .. Upper(r.by)) or "") end
    if r.state == "cancel" then return "ANNULÉE" end
    if r.state == "taken" then return Upper("en cours · " .. (r.by or "?")) end
    if r.state == "ready" then return Upper("prête · " .. (r.by or "?")) end
    return r.to ~= "" and Upper("pour " .. r.to) or Upper("ouverte à tous")
end

function LDS:ShowRequest(id)
    if not main then return end
    if not reqCard then BuildReqCard() end
    local a = LDS.AtelierDB()
    local r = a.req[id]
    if not r and a.done[id] then local d = a.done[id]; r = { id = id, done = true, by = d.by, from = d.to, kind = d.kind, qty = d.qty, name = d.name, t = d.t, state = "done" } end
    if not r then return end
    reqCard.id = id
    reqCard.tag:SetText(Upper((LDS.REQ_KINDS[r.kind] or "Demande") .. (r.prof and r.prof ~= "" and (" · " .. r.prof) or "")) .. "  ·  " .. reqStateText(r))
    reqCard.title:SetText(reqTitle(r))
    local bits = { "Demandée par " .. (r.from or "?") .. " " .. LDS.Ago(r.t) }
    if not r.done then
        bits[#bits + 1] = (r.to and r.to ~= "") and ("à " .. r.to) or (r.prof ~= "" and ("à tous les artisans en " .. r.prof) or "à toute la guilde")
        if r.kind == "c" then bits[#bits + 1] = "composants : " .. (LDS.MATS[r.mats] or "?") end
        if r.refusedBy then bits[#bits + 1] = "refusée par " .. r.refusedBy end
    end
    -- Qui sait le faire (pour un craft ou un patron).
    if r.tok and r.tok ~= "" and r.kind ~= "r" and not r.done then
        local res = LDS:FindCrafters(nil, r.tok)
        if res[1] then
            local names = {}
            for i, c in ipairs(res[1].crafters) do if i <= 4 then names[#names + 1] = c.name .. (LDS:IsOnline(c.name) and " (en ligne)" or "") end end
            bits[#bits + 1] = "sait le faire : " .. table.concat(names, ", ")
        end
    end
    reqCard.meta:SetText(table.concat(bits, " · "))
    reqCard.note:SetText((r.note and r.note ~= "") and ("« " .. r.note .. " »") or "")
    -- Composants et contributions
    local needs = r.done and {} or LDS:RequestNeeds(r)
    reqCard.matsK:SetShown(not r.done)
    for i, l in ipairs(reqCard.lines) do
        local x = needs[i]
        l:SetShown(x ~= nil)
        if x then
            local name = LDS:TokenName(x.item) or ("objet n° " .. x.item)
            local mine = LDS:ItemCount(x.item)
            l.t:SetText(x.need .. "× " .. name .. (x.missing > 0 and ("  |cffff8040il en manque " .. x.missing .. "|r") or "  |cff7fd383réuni|r")
                .. (mine > 0 and ("  |cff999999(tu en as " .. mine .. ")|r") or ""))
        end
    end
    local noneText = ""
    if not r.done and #needs == 0 then
        if r.kind == "c" then noneText = "L'artisan verra la liste des composants quand il prendra la demande en charge."
        elseif r.kind == "p" then noneText = "Un membre qui connaît déjà cette recette, ou qui va l'apprendre, peut répondre."
        else noneText = "Précise la quantité voulue dans la note si besoin." end
    end
    reqCard.none:SetText(noneText); reqCard.none:SetShown(noneText ~= "")
    local acts = reqActions(r)
    for i, b in ipairs(reqCard.acts) do
        local act = acts[i]
        b:SetShown(act ~= nil)
        if act then
            b.text:SetText(act[1]); b:SetWidth(math.max(110, b.text:GetStringWidth() + 24))
            b:SetScript("OnClick", function() act[2](); if reqCard:IsShown() then LDS:ShowRequest(r.id) end end)
        end
    end
    -- Hauteur de la fiche selon son contenu (pas de grand vide sans composants).
    local shownLines = 0
    for _, l in ipairs(reqCard.lines) do if l:IsShown() then shownLines = shownLines + 1 end end
    reqCard:SetHeight(shownLines > 0 and (150 + shownLines * 26 + 70) or 250)
    -- Boutons côte à côte
    local x = 20
    for _, b in ipairs(reqCard.acts) do if b:IsShown() then b:ClearAllPoints(); b:SetPoint("BOTTOMLEFT", x, 18); x = x + b:GetWidth() + 8 end end
    reqCard:Show()
end

local function BuildAtelier(p)
    Header(p, "L'atelier de la guilde · craft, récolte, recettes", "Métiers", -24)
    p.week = Text(p, "mono", 10, "muted", nil, "RIGHT"); p.week:SetPoint("TOPRIGHT", -36, -30); p.week:SetWidth(380)
    p.viewBtns = {}
    local seg = Segmented(p, {
        { "requests", "Demandes", "Les crafts, récoltes et recettes à apprendre demandés dans la guilde." },
        { "artisans", "Artisans", "Qui sait faire quoi : cherche un objet, ou parcours les métiers." },
        { "mine", "Mes métiers", "Ce que tu partages avec la guilde : métiers, niveaux, recettes, recharges." },
    }, nil, 26)
    seg:SetPoint("TOPLEFT", 32, -92)
    for _, b in ipairs(seg.btns) do
        b.view = b.key
        b:SetScript("OnClick", function() LDS.atelierView = b.key; LDS:Refresh() end)
        p.viewBtns[#p.viewBtns + 1] = b
    end
    local newB = Button(p, "+ Nouvelle demande", 170, 30, "accent"); newB:SetPoint("TOPRIGHT", -36, -94)
    newB.view = "new"
    newB:SetScript("OnClick", function() LDS.atelierView = "new"; p.ResetNew(); LDS:Refresh() end)
    newB:SetTip("Nouvelle demande", "Demander un craft, une récolte ou une recette à la guilde. Astuce : Maj+clic sur un objet remplit son nom.")
    p.viewBtns[#p.viewBtns + 1] = newB
    local function area() local f = CreateFrame("Frame", nil, p); f:SetSize(W, 350); f:SetPoint("TOPLEFT", 0, -132); return f end

    -- Demandes --------------------------------------------------------
    local R = area(); p.vRequests = R
    R.filters = {}
    local filters = { { "open", "Toutes", "Toutes les demandes en cours dans la guilde." },
                      { "mine", "Pour moi", "Les demandes qui te sont adressées, ou qui touchent un de tes métiers." },
                      { "own", "Les miennes", "Les demandes que tu as faites." },
                      { "done", "Livrées", "Les dernières demandes terminées." } }
    local prev
    for _, fl in ipairs(filters) do
        local b = Button(R, fl[2], 96, 24, "chip")
        b:SetTip(fl[2], fl[3])
        if prev then b:SetPoint("LEFT", prev, "RIGHT", 4, 0) else b:SetPoint("TOPLEFT", 36, -4) end
        b.key = fl[1]
        b:SetScript("OnClick", function() p.filter = fl[1]; p.page = 1; LDS:Refresh() end)
        R.filters[#R.filters + 1] = b; prev = b
    end
    p.filter, p.page = "open", 1
    R.rows = {}
    for i = 1, AT_ROWS do
        local r = CreateFrame("Button", nil, R); r:SetSize(W - 72, 64); r:SetPoint("TOPLEFT", 36, -38 - (i - 1) * 68)
        r:EnableMouse(true); r:RegisterForClicks("LeftButtonUp")
        local ln = Line(r); ln:SetPoint("TOPLEFT"); ln:SetPoint("TOPRIGHT")
        r.tag = Text(r, "mono", 9, "accent"); r.tag:SetPoint("TOPLEFT", 0, -10); r.tag:SetWidth(300); r.tag:SetWordWrap(false)
        r.title = Text(r, "body", 14, "ink"); r.title:SetPoint("TOPLEFT", 0, -24); r.title:SetWidth(430); r.title:SetWordWrap(false)
        r.meta = Text(r, "body", 11, "muted"); r.meta:SetPoint("TOPLEFT", 0, -44); r.meta:SetWidth(470); r.meta:SetWordWrap(false)
        r:SetScript("OnEnter", function(self) if self.tipT then ShowTip(self, self.tipT, self.tipB, "ANCHOR_TOPLEFT") end end)
        r:SetScript("OnLeave", function() GameTooltip:Hide() end)
        r.state = Text(r, "mono", 9, "muted", nil, "RIGHT"); r.state:SetPoint("TOPRIGHT", 0, -10); r.state:SetWidth(240); r.state:SetWordWrap(false)
        r.act = Button(r, "", 130, 28, "accent"); r.act:SetPoint("BOTTOMRIGHT", -84, 6)
        r.more = Button(r, "Détails", 76, 28, "ghost"); r.more:SetPoint("BOTTOMRIGHT", 0, 6)
        r.more:SetTip("Détails", "Composants, qui sait le faire, et toutes les actions possibles.")
        r:SetScript("OnClick", function(self) if self.id then LDS:ShowRequest(self.id) end end)
        r.more:SetScript("OnClick", function() if r.id then LDS:ShowRequest(r.id) end end)
        r:Hide(); R.rows[i] = r
    end
    R.empty = Text(R, "body", 12, "muted"); R.empty:SetPoint("TOPLEFT", 36, -52); R.empty:SetWidth(660)
    R.prev = Button(R, "<", 32, 24, "ghost"); R.prev:SetPoint("TOPLEFT", 36, -318)
    R.next = Button(R, ">", 32, 24, "ghost"); R.next:SetPoint("LEFT", R.prev, "RIGHT", 4, 0)
    R.pageT = Text(R, "mono", 9, "muted"); R.pageT:SetPoint("LEFT", R.next, "RIGHT", 10, 0)
    R.prev:SetScript("OnClick", function() p.page = math.max(1, p.page - 1); LDS:Refresh() end)
    R.next:SetScript("OnClick", function() p.page = p.page + 1; LDS:Refresh() end)

    -- Nouvelle demande ------------------------------------------------
    local N = area(); p.vNew = N
    N.kinds = {}
    prev = nil
    local KIND_TIPS = { c = "Un objet à fabriquer par un artisan de la guilde.", r = "Des matériaux à récolter : minerai, herbes, cuir, poisson…",
                        p = "Une recette que tu cherches à apprendre : plans de Forge, formule d'Enchantement, schéma d'Ingénierie, patron de Couture ou de Cuir, recette d'Alchimie ou de Cuisine, manuel de Secourisme." }
    for _, k in ipairs({ { "c", "Craft" }, { "r", "Récolte" }, { "p", "Recette à apprendre" } }) do
        local b = Button(N, k[2], k[1] == "p" and 156 or 96, 24, "chip")
        b:SetTip(k[2], KIND_TIPS[k[1]])
        if prev then b:SetPoint("LEFT", prev, "RIGHT", 4, 0) else b:SetPoint("TOPLEFT", 36, -4) end
        b.key = k[1]
        b:SetScript("OnClick", function() p.newKind = k[1]; p.newProfI = nil; p.UpdateNew() end)
        N.kinds[#N.kinds + 1] = b; prev = b
    end
    N.obj = Input(N, 420, "Objet : son nom, ou Maj+clic sur l'objet"); N.obj:SetPoint("TOPLEFT", 36, -58); N.obj:SetMaxLetters(40)
    N.qty = Input(N, 64, "Quantité"); N.qty:SetPoint("LEFT", N.obj, "RIGHT", 10, 0); N.qty:SetNumeric(true); N.qty:SetMaxLetters(3)
    N.who = Text(N, "body", 11, "muted"); N.who:SetPoint("TOPLEFT", 36, -92); N.who:SetWidth(700)
    N.profK = Text(N, "mono", 9, "muted"); N.profK:SetPoint("TOPLEFT", 36, -116); N.profK:SetText("MÉTIER (CLIC POUR CHANGER)")
    N.prof = Button(N, "", 190, 26, "chip"); N.prof:SetPoint("TOPLEFT", 36, -130)
    N.destK = Text(N, "mono", 9, "muted"); N.destK:SetPoint("TOPLEFT", 236, -116); N.destK:SetText("POUR (CLIC POUR CHANGER)")
    N.dest = Button(N, "", 230, 26, "chip"); N.dest:SetPoint("TOPLEFT", 236, -130)
    N.matsK = Text(N, "mono", 9, "muted"); N.matsK:SetPoint("TOPLEFT", 476, -116); N.matsK:SetText("COMPOSANTS")
    N.mats = Button(N, "", 230, 26, "chip"); N.mats:SetPoint("TOPLEFT", 476, -130)
    N.note = Input(N, 708, "Petit mot (facultatif)"); N.note:SetPoint("TOPLEFT", 36, -184); N.note:SetMaxLetters(60)
    N.send = Button(N, "Envoyer la demande", 180, 30, "accent"); N.send:SetPoint("TOPLEFT", 36, -228)
    N.cancel = Button(N, "Annuler", 90, 30, "ghost"); N.cancel:SetPoint("LEFT", N.send, "RIGHT", 8, 0)
    N.hint = Text(N, "body", 11, "muted"); N.hint:SetPoint("TOPLEFT", 36, -272); N.hint:SetWidth(700)
    N.hint:SetText("L'artisan choisi reçoit une fenêtre ; sinon, tous les artisans du métier voient la demande. L'objet se donne ensuite par échange ou par courrier.")
    local MATS = { "r", "p", "t" }

    function p.ResetNew(tok, name, prof, to, kind)
        p.newKind, p.newTok, p.newProf, p.newTo, p.newMats = kind or "c", tok, prof, to, "r"
        N.obj:SetText(name or ""); N.qty:SetText("1"); N.note:SetText("")
        p.UpdateNew()
    end

    function p.UpdateNew()
        for _, b in ipairs(N.kinds) do b.active = b.key == p.newKind; b:Paint() end
        p.newTo, p.newMats = p.newTo or "", p.newMats or "r"
        local text = N.obj:GetText()
        if p.newTok and LDS:TokenName(p.newTok) ~= text then p.newTok = nil end
        local crafters = {}
        if p.newKind ~= "r" then
            local res = LDS:FindCrafters(text, p.newTok)
            local hit = res[1]
            for _, x in ipairs(res) do if LDS.NormText(x.name) == LDS.NormText(text) then hit = x end end
            if hit and (p.newTok or #res == 1 or LDS.NormText(hit.name) == LDS.NormText(text)) then
                crafters = hit.crafters
                if not p.newTok then p.newTok = hit.tok end
                if not p.newProf and crafters[1] then p.newProf = crafters[1].prof end
            end
        end
        -- Métier : liste selon le type (récolte : métiers de récolte seulement)
        local profs = {}
        for _, pr in ipairs(LDS.PROFESSIONS) do if p.newKind ~= "r" or LDS.GATHERING[pr] then profs[#profs + 1] = pr end end
        if not p.newProf or (p.newKind == "r" and not LDS.GATHERING[p.newProf]) then p.newProf = profs[1] end
        N.prof.text:SetText(p.newProf)
        N.prof.list = profs
        -- Destinataire : tous les artisans du métier, ou l'un de ceux qui savent le faire (ou du métier)
        local dests = { "" }
        local seen = {}
        for _, c in ipairs(crafters) do
            if not LDS:IsMe(c.name) and not seen[c.name] then dests[#dests + 1] = c.name; seen[c.name] = true end
        end
        if #crafters == 0 then
            for _, c in ipairs(LDS:ArtisansOf(p.newProf)) do if not c.me and not seen[c.name] then dests[#dests + 1] = c.name; seen[c.name] = true end end
        end
        N.dest.list = dests
        local ok = false
        for _, d in ipairs(dests) do if d == (p.newTo or "") then ok = true end end
        if not ok then p.newTo = "" end
        N.dest.text:SetText(p.newTo ~= "" and p.newTo .. (LDS:IsOnline(p.newTo) and " (en ligne)" or "") or "Tous les artisans")
        N.mats.text:SetText(p.newKind == "c" and (LDS.MATS[p.newMats] or "") or "—")
    -- Recette à apprendre : pas de quantité.
    N.qty:SetShown(p.newKind ~= "p"); if N.qty.label then N.qty.label:SetShown(p.newKind ~= "p") end
        N.mats:SetEnabled(p.newKind == "c")
        -- Qui sait faire
        if p.newKind == "r" then
            local list = LDS:ArtisansOf(p.newProf)
            local names = {}
            for i, c in ipairs(list) do if i <= 6 then names[#names + 1] = c.name .. " (" .. c.s .. ")" end end
            N.who:SetText(#names > 0 and ("En " .. p.newProf .. " : " .. table.concat(names, ", ")) or ("Personne n'a encore partagé " .. p.newProf .. "."))
        elseif #crafters > 0 then
            local names = {}
            for i, c in ipairs(crafters) do if i <= 6 then names[#names + 1] = (LDS:IsOnline(c.name) and "|cff7fd383•|r " or "") .. c.name .. " (" .. c.prof .. " " .. c.s .. ")" end end
            N.who:SetText("Sait le faire : " .. table.concat(names, ", "))
        elseif strtrim(text) ~= "" then
            N.who:SetText("Personne n'a cette recette dans les listes partagées : la demande ira à tous les artisans du métier choisi.")
        else
            N.who:SetText("")
        end
        N.send:SetEnabled(strtrim(text) ~= "")
    end
    N.obj:SetScript("OnTextChanged", function(_, user) if user then p.UpdateNew() end end)
    N.prof:SetScript("OnClick", function()
        local l = N.prof.list or LDS.PROFESSIONS
        local i = 1
        for j, v in ipairs(l) do if v == p.newProf then i = j end end
        p.newProf = l[i % #l + 1]; p.newTo = ""; p.UpdateNew()
    end)
    N.dest:SetScript("OnClick", function()
        local l = N.dest.list or { "" }
        local i = 1
        for j, v in ipairs(l) do if v == (p.newTo or "") then i = j end end
        p.newTo = l[i % #l + 1]; p.UpdateNew()
    end)
    N.mats:SetScript("OnClick", function()
        local i = 1
        for j, v in ipairs(MATS) do if v == p.newMats then i = j end end
        p.newMats = MATS[i % #MATS + 1]; p.UpdateNew()
    end)
    N.send:SetScript("OnClick", function()
        local r = LDS:CreateRequest({ kind = p.newKind, tok = p.newTok, name = N.obj:GetText(), qty = N.qty:GetText(),
                                      note = N.note:GetText(), prof = p.newProf, to = p.newTo, mats = p.newKind == "c" and p.newMats or "r" })
        if r then LDS.atelierView = "requests"; p.filter = "own"; p.page = 1; LDS:Refresh() end
    end)
    N.cancel:SetScript("OnClick", function() LDS.atelierView = "requests"; LDS:Refresh() end)

    -- Artisans --------------------------------------------------------
    local Ar = area(); p.vArtisans = Ar
    Ar.search = Input(Ar, 420, "Qui sait faire… ? (nom de l'objet, ou Maj+clic)"); Ar.search:SetPoint("TOPLEFT", 36, -20)
    Ar.search:SetScript("OnTextChanged", function(_, user) if user then LDS.atelierSearch = Ar.search:GetText(); p.searchTok = nil; LDS:Refresh() end end)
    Ar.info = Text(Ar, "body", 11, "muted"); Ar.info:SetPoint("LEFT", Ar.search, "RIGHT", 12, 0); Ar.info:SetWidth(270)
    Ar.lines = {}
    for i = 1, 12 do
        -- Ligne cliquable : un métier ouvre son catalogue (toutes les recettes connues dans la guilde).
        local l = CreateFrame("Button", nil, Ar); l:SetSize(W - 72, 22); l:SetPoint("TOPLEFT", 36, -56 - (i - 1) * 22)
        l:EnableMouse(true); l:RegisterForClicks("LeftButtonUp")
        l.hl = Fill(l, "BACKGROUND", "panel"); l.hl:SetAllPoints(); l.hl:Hide()
        l:SetScript("OnEnter", function(self)
            if self.prof then
                self.hl:Show(); ShowTip(self, self.prof, "Clique pour voir ses recettes dans la guilde, puis choisis un artisan pour ne voir que les siennes.", "ANCHOR_TOPLEFT")
            elseif self.tok then
                self.hl:Show(); ItemTip(self, self.tok, self.pick and "Clic : préparer la demande" or nil)
            end
        end)
        l:SetScript("OnLeave", function(self) self.hl:Hide(); GameTooltip:Hide() end)
        l:SetScript("OnClick", function(self)
            if self.prof then p.catProf, p.catPage, p.catWho, p.whoPage = self.prof, 1, nil, nil; LDS:Refresh()
            elseif self.pick then self.pick() end
        end)
        l.k = Text(l, "mono", 9, "accent"); l.k:SetPoint("LEFT", 0, 0); l.k:SetWidth(120); l.k:SetWordWrap(false)
        l.v = Text(l, "body", 11, "ink"); l.v:SetPoint("LEFT", 124, 0); l.v:SetWidth(470); l.v:SetWordWrap(false)
        l.b = Button(l, "Demander", 90, 20, "ghost"); l.b:SetPoint("RIGHT", 0, 0); l.b:Hide()
        l.b:SetTip("Demander", "Prépare une demande pour cet objet, adressée à ceux qui savent le faire.")
        l:Hide(); Ar.lines[i] = l
    end
    Ar.cd = Text(Ar, "body", 11, "muted"); Ar.cd:SetPoint("TOPLEFT", 36, -326); Ar.cd:SetWidth(560); Ar.cd:SetWordWrap(false)
    -- Catalogue d'un métier : choisir un artisan pour ne voir que ses recettes
    Ar.who = {}
    for i = 1, 8 do
        local b = Button(Ar, "", 80, 22, "chip"); b:Hide()
        b:SetScript("OnClick", function(self) p.catWho, p.catPage = self.who, 1; LDS:Refresh() end)
        Ar.who[i] = b
    end
    Ar.whoMore = Button(Ar, "›", 28, 22, "chip"); Ar.whoMore:Hide()
    Ar.whoMore:SetScript("OnClick", function() p.whoPage = (p.whoPageShown or 1) + 1; LDS:Refresh() end)
    Ar.whoMore:SetTip("Autres artisans", "Voir les artisans suivants de ce métier.")
    -- Retour et pages
    Ar.back = Button(Ar, "Tous les métiers", 130, 22, "ghost"); Ar.back:SetPoint("TOPRIGHT", -36, -322); Ar.back:Hide()
    Ar.back:SetScript("OnClick", function() p.catProf, p.catWho, p.whoPage = nil, nil, nil; LDS:Refresh() end)
    Ar.back:SetTip("Retour", "Revenir à la liste des métiers et de leurs artisans.")
    Ar:EnableMouseWheel(true)
    Ar:SetScript("OnMouseWheel", function(_, delta)
        if p.catProf then p.catPage = math.max(1, (p.catPage or 1) - delta); LDS:Refresh() end
    end)

    -- Mes métiers -----------------------------------------------------
    local M = area(); p.vMine = M
    M.lines = {}
    for i = 1, 6 do
        local t = Text(M, "body", 12, "ink"); t:SetPoint("TOPLEFT", 36, -8 - (i - 1) * 22); t:SetWidth(700); t:SetWordWrap(false)
        M.lines[i] = t
    end
    M.hint = Text(M, "body", 11, "muted"); M.hint:SetPoint("TOPLEFT", 36, -122); M.hint:SetWidth(700)
    M.hint:SetText("Tes métiers et tes niveaux sont lus tout seuls. Ouvre une fois la fenêtre de chaque métier pour partager tes recettes : le jeu ne les montre qu'à ce moment-là (le Secourisme n'apparaît qu'à ce moment-là aussi).")
    local ck = Text(M, "mono", 10, "muted"); ck:SetPoint("TOPLEFT", 36, -166); ck:SetText("AU CAMPEMENT")
    M.camp = Text(M, "body", 12, "ink"); M.camp:SetPoint("TOPLEFT", 36, -182); M.camp:SetWidth(700)
    local nk = Text(M, "mono", 10, "muted"); nk:SetPoint("TOPLEFT", 36, -216); nk:SetText("PROCHAINS PALIERS")
    M.next = Text(M, "body", 12, "ink"); M.next:SetPoint("TOPLEFT", 36, -232); M.next:SetWidth(700)
    M.cd = Text(M, "body", 11, "muted"); M.cd:SetPoint("TOPLEFT", 36, -272); M.cd:SetWidth(700)
    M.stats = Text(M, "body", 11, "muted"); M.stats:SetPoint("TOPLEFT", 36, -294); M.stats:SetWidth(700)

    -- Maj+clic sur un objet : il arrive dans le champ de l'Atelier qui a le focus.
    local function onLink(link)
        if not (p:IsVisible() and type(link) == "string") then return end
        local tok = LDS:TokenFromLink(link)
        if not tok then return end
        local name = link:match("%[(.-)%]") or LDS:TokenName(tok)
        if name then LDS.AtelierDB().names[tok] = LDS.AtelierDB().names[tok] or name end
        if N.obj:HasFocus() then
            N.obj:SetText(name or ""); p.newTok = tok; p.newProf = nil; p.UpdateNew()
        elseif Ar.search:HasFocus() then
            Ar.search:SetText(name or ""); LDS.atelierSearch = name; p.searchTok = tok; LDS:Refresh()
        end
    end
    if hooksecurefunc then
        if ChatEdit_InsertLink then pcall(hooksecurefunc, "ChatEdit_InsertLink", onLink) end
        if ChatFrameUtil and ChatFrameUtil.InsertLink then pcall(hooksecurefunc, ChatFrameUtil, "InsertLink", onLink) end
    end
    p.ResetNew()
end

function LDS:RefreshAtelier(p)
    local view = LDS.atelierView or "requests"
    for _, b in ipairs(p.viewBtns) do if b.view ~= "new" then b.active = b.view == view; b:Paint() end end
    p.vRequests:SetShown(view == "requests"); p.vNew:SetShown(view == "new")
    p.vArtisans:SetShown(view == "artisans"); p.vMine:SetShown(view == "mine")
    local best, n = LDS:ArtisanOfWeek()
    p.week:SetText(best and Upper("Artisan de la semaine : " .. best .. " · " .. n .. " livraison" .. (n > 1 and "s" or "")) or Upper("Aucune livraison cette semaine pour l'instant"))
    -- Compteur « pour moi » sur le bouton Demandes
    local forMe = #LDS:Requests("mine")
    p.viewBtns[1].text:SetText(forMe > 0 and ("Demandes (" .. forMe .. ")") or "Demandes")

    if view == "requests" then
        local R = p.vRequests
        for _, b in ipairs(R.filters) do b.active = b.key == p.filter; b:Paint() end
        local list = LDS:Requests(p.filter)
        local pages = math.max(1, math.ceil(#list / AT_ROWS))
        p.page = math.min(p.page or 1, pages)
        for i, row in ipairs(R.rows) do
            local r = list[(p.page - 1) * AT_ROWS + i]
            row:SetShown(r ~= nil); row.id = r and r.id
            if r then
                row.tag:SetText(Upper((LDS.REQ_KINDS[r.kind] or "Demande") .. ((r.prof and r.prof ~= "") and (" · " .. r.prof) or "")))
                row.title:SetText(reqTitle(r))
                local bits = { (r.done and ("pour " .. (r.from or "?")) or ("de " .. (r.from or "?"))) .. " · " .. LDS.Ago(r.t) }
                if not r.done then
                    if r.kind == "c" then bits[#bits + 1] = LDS.MATS[r.mats] or "" end
                    local needs = LDS:RequestNeeds(r)
                    local miss = 0
                    for _, x in ipairs(needs) do if x.missing > 0 then miss = miss + 1 end end
                    if miss > 0 then bits[#bits + 1] = "|cffff8040" .. miss .. " composant" .. (miss > 1 and "s" or "") .. " à trouver|r" end
                end
                -- Le petit mot s'ajoute s'il tient sur la ligne ; sinon il reste dans la bulle et la fiche.
                local noteTxt = (not r.done and r.note and r.note ~= "") and ("« " .. r.note .. " »") or nil
                local base = table.concat(bits, " · ")
                row.meta:SetText(noteTxt and (base .. " · " .. noteTxt) or base)
                local mw = row.meta.GetUnboundedStringWidth and row.meta:GetUnboundedStringWidth() or row.meta:GetStringWidth()
                if noteTxt and (mw or 0) > 470 then row.meta:SetText(base .. " · |cff999999petit mot (survol)|r") end
                row.tipT = (r.kind == "p" and ((LDS:RecipeWord(r.prof)) .. " : ") or ((r.qty or 1) .. "× ")) .. (r.name or "?")
                row.tipB = { (base:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) }
                if noteTxt then row.tipB[#row.tipB + 1] = noteTxt end
                row.tipB[#row.tipB + 1] = "|cffffd100Clic : la fiche de la demande.|r"
                row.state:SetText(reqStateText(r))
                local acts = reqActions(r)
                local first = acts[1]
                if first and not first[1]:find("^Écrire") then
                    row.act:Show(); row.act.text:SetText(first[1]); row.act:SetScript("OnClick", function() first[2]() end)
                else row.act:Hide() end
            end
        end
        local empty = {
            open = "Aucune demande en cours. Besoin d'un objet ? « + Nouvelle demande » : les artisans de la guilde la verront.",
            mine = "Rien pour toi pour l'instant. Les demandes adressées à toi ou à ton métier s'affichent ici.",
            own = "Tu n'as pas de demande en cours.",
            done = "Aucune livraison pour l'instant.",
        }
        R.empty:SetText(#list == 0 and (empty[p.filter] or "") or ""); R.empty:SetShown(#list == 0)
        R.prev:SetShown(pages > 1); R.next:SetShown(pages > 1); R.pageT:SetShown(pages > 1)
        R.pageT:SetText(p.page .. " / " .. pages)
    elseif view == "new" then
        p.UpdateNew()
    elseif view == "artisans" then
        local Ar = p.vArtisans
        local q = LDS.atelierSearch or ""
        if not Ar.search:HasFocus() and Ar.search:GetText() ~= q then Ar.search:SetText(q) end
        local asked = LDS:FetchMissingRecipes()
        local catalog = strtrim(q) == "" and p.catProf ~= nil
        for i, l in ipairs(Ar.lines) do
            l:Hide(); l.b:Hide(); l.prof, l.tok, l.pick = nil, nil, nil
            -- En catalogue, la rangée d'artisans prend la place de la première ligne.
            l:ClearAllPoints(); l:SetPoint("TOPLEFT", 36, (catalog and -78 or -56) - (i - 1) * 22)
        end
        for _, b in ipairs(Ar.who) do b:Hide() end
        Ar.whoMore:Hide()
        Ar.back:SetShown(catalog)
        if catalog then
            -- Catalogue d'un métier : tous ses artisans, ou un seul (ses recettes à lui).
            local prof, who = p.catProf, p.catWho
            local arts = LDS:ArtisansOf(prof)
            local whoArt
            for _, c in ipairs(arts) do if who and LDS:Key(c.name) == LDS:Key(who) then whoArt = c end end
            -- Rangée « Tous · artisan 1 · artisan 2… » découpée en pages selon la largeur
            local chips = {}
            for _, c in ipairs(arts) do
                chips[#chips + 1] = { who = c.name, label = (c.online and "|cff7fd383•|r " or "") .. LDS.Short(c.name) .. "  " .. (c.s or 0) }
            end
            local wpages, cur, used = {}, {}, 0
            local ruler = Ar.who[#Ar.who].text   -- mesure la largeur réelle de chaque puce
            ruler:SetText("Tous")
            local maxW = W - 72 - (ruler:GetStringWidth() + 28) - 40   -- place pour « Tous » et « › »
            for _, ch in ipairs(chips) do
                ruler:SetText(ch.label)
                local w = math.floor(ruler:GetStringWidth() + 22)
                if #cur > 0 and (used + w > maxW or #cur >= #Ar.who - 1) then wpages[#wpages + 1] = cur; cur, used = {}, 0 end
                cur[#cur + 1] = ch; used = used + w + 6
            end
            if #cur > 0 then wpages[#wpages + 1] = cur end
            local wp = p.whoPage
            if not wp then
                wp = 1
                for pi, pg in ipairs(wpages) do for _, ch in ipairs(pg) do if who and LDS:Key(ch.who) == LDS:Key(who) then wp = pi end end end
            end
            if wp > #wpages then wp = 1 end
            p.whoPageShown = wp
            local row = { { who = nil, label = "Tous" } }
            for _, ch in ipairs(wpages[wp] or {}) do row[#row + 1] = ch end
            local prev
            for i, ch in ipairs(row) do
                local b = Ar.who[i]
                b.who = ch.who
                b.text:SetText(ch.label)
                b:SetWidth(math.floor((b.text:GetStringWidth() or 40) + 22))
                b:ClearAllPoints()
                if prev then b:SetPoint("LEFT", prev, "RIGHT", 6, 0) else b:SetPoint("TOPLEFT", 36, -52) end
                b.active = (ch.who == nil and who == nil) or (ch.who ~= nil and who ~= nil and LDS:Key(ch.who) == LDS:Key(who))
                b:SetTip(ch.who and LDS.Short(ch.who) or "Tous les artisans",
                    ch.who and "Ne voir que les recettes de ce membre, et lui adresser la demande." or "Toutes les recettes de ce métier connues dans la guilde.")
                b:Paint(); b:Show(); prev = b
            end
            if #wpages > 1 and prev then Ar.whoMore:ClearAllPoints(); Ar.whoMore:SetPoint("LEFT", prev, "RIGHT", 6, 0); Ar.whoMore:Show() end

            local list, unknown = LDS:Catalogue(prof, who)
            LDS.atelierNeedsNames = unknown > 0
            local per = #Ar.lines - 1
            local pages = math.max(1, math.ceil(#list / per))
            p.catPage = math.min(p.catPage or 1, pages)
            local mine = who and LDS:IsMe(who)
            local nRec = #list == 0 and "aucune recette partagée" or (#list .. " recette" .. (#list > 1 and "s" or ""))
            if who then
                Ar.info:SetText((mine and "Tes recettes" or LDS.Short(who)) .. " · " .. prof .. (whoArt and (" " .. (whoArt.s or 0)) or "") .. " : " .. nRec
                    .. (unknown > 0 and (" · " .. unknown .. " en chargement") or ""))
            else
                local rares = 0
                for _, x in ipairs(list) do if x.rare then rares = rares + 1 end end
                Ar.info:SetText(prof .. " : " .. nRec .. (rares > 0 and (" · " .. rares .. " connue" .. (rares > 1 and "s" or "") .. " d'un seul membre") or "")
                    .. (unknown > 0 and (" · " .. unknown .. " en chargement") or ""))
            end
            for i, l in ipairs(Ar.lines) do
                local x = i <= per and list[(p.catPage - 1) * per + i]
                if x then
                    local c = LDS:TokenColor(x.tok)
                    l.k:SetText(""); l.v:ClearAllPoints(); l.v:SetPoint("LEFT", 0, 0); l.v:SetWidth(580)
                    local item = c and (c .. x.name .. "|r") or x.name
                    if who then
                        -- Ses recettes : qui d'autre sait le faire ?
                        local others = {}
                        for _, cr in ipairs(x.crafters) do
                            if LDS:Key(cr.name) ~= LDS:Key(who) and #others < 3 then others[#others + 1] = LDS.Short(cr.name) end
                        end
                        local more = #x.crafters - 1 - #others
                        l.v:SetText(item .. (#others == 0 and "  |cffff8040· personne d'autre ne sait le faire|r"
                            or ("  |cff999999— aussi : " .. table.concat(others, ", ") .. (more > 0 and (" +" .. more) or "") .. "|r")))
                    else
                        local names = {}
                        for j, cr in ipairs(x.crafters) do if j <= 4 then names[#names + 1] = (LDS:IsOnline(cr.name) and "|cff7fd383•|r " or "") .. cr.name end end
                        l.v:SetText(item .. "  |cff999999—|r  " .. table.concat(names, ", ") .. (#x.crafters > 4 and (" +" .. (#x.crafters - 4)) or "")
                            .. (x.rare and "  |cffff8040· rare|r" or ""))
                    end
                    l.tok = x.tok
                    if not mine then
                        -- Demande adressée à cet artisan (ou au premier qui sait le faire).
                        l.pick = function()
                            local to = (who and not mine) and who or ""
                            if to == "" then for _, cr in ipairs(x.crafters) do if not LDS:IsMe(cr.name) and to == "" then to = cr.name end end end
                            LDS.atelierView = "new"; p.ResetNew(x.tok, x.name, prof, to, "c"); LDS:Refresh()
                        end
                        l.b:Show(); l.b:SetScript("OnClick", l.pick)
                        l.b:SetTip("Demander", who and ("Prépare une demande pour cet objet, adressée à " .. LDS.Short(who) .. ".")
                            or "Prépare une demande pour cet objet, adressée à ceux qui savent le faire.")
                    end
                    l:Show()
                end
            end
            if #list == 0 then
                local l1 = Ar.lines[1]
                l1.k:SetText(""); l1.v:ClearAllPoints(); l1.v:SetPoint("LEFT", 0, 0); l1.v:SetWidth(580)
                l1.v:SetText("|cff999999" .. (who and (LDS.Short(who) .. " n'a pas encore partagé ses recettes de " .. prof .. " : il faut ouvrir une fois sa fenêtre de métier, avec l'addon 1.9 ou plus.")
                    or "Aucune recette partagée pour l'instant : les artisans doivent ouvrir une fois leur fenêtre de métier.") .. "|r")
                l1:Show()
            end
            Ar.cd:SetText(pages > 1 and ("Page " .. p.catPage .. " sur " .. pages .. " · molette pour la suite") or "")
        elseif strtrim(q) ~= "" then
            local res, unknown = LDS:FindCrafters(q, p.searchTok)
            LDS.atelierNeedsNames = unknown > 0
            Ar.info:SetText(#res == 0 and (unknown > 0 and "Chargement des noms d'objets…" or "Aucune recette trouvée.")
                or (#res .. " résultat" .. (#res > 1 and "s" or "") .. (#res > 12 and " (les 12 premiers)" or "")))
            for i, l in ipairs(Ar.lines) do
                local x = res[i]
                if x then
                    local c = LDS:TokenColor(x.tok)
                    l.k:SetText(""); l.v:ClearAllPoints(); l.v:SetPoint("LEFT", 0, 0); l.v:SetWidth(580)
                    local names = {}
                    for j, cr in ipairs(x.crafters) do if j <= 4 then names[#names + 1] = (LDS:IsOnline(cr.name) and "|cff7fd383•|r " or "") .. cr.name end end
                    l.v:SetText((c and (c .. x.name .. "|r") or x.name) .. "  |cff999999—|r  " .. table.concat(names, ", ") .. (#x.crafters > 4 and (" +" .. (#x.crafters - 4)) or ""))
                    l.b:Show()
                    l.b:SetScript("OnClick", function()
                        local to = ""
                        for _, cr in ipairs(x.crafters) do if not LDS:IsMe(cr.name) and to == "" then to = cr.name end end
                        LDS.atelierView = "new"; p.ResetNew(x.tok, x.name, x.crafters[1] and x.crafters[1].prof, to, "c"); LDS:Refresh()
                    end)
                    l:Show()
                end
            end
        else
            LDS.atelierNeedsNames = false
            local total = 0
            for i, prof in ipairs(LDS.PROFESSIONS) do
                local l = Ar.lines[i]
                local list = LDS:ArtisansOf(prof)
                total = total + #list
                l.k:SetText(Upper(prof)); l.v:ClearAllPoints(); l.v:SetPoint("LEFT", 124, 0); l.v:SetWidth(580)
                l.prof = prof
                local names = {}
                for j, c in ipairs(list) do if j <= 6 then names[#names + 1] = (c.online and "|cff7fd383•|r " or "") .. c.name .. " |cff999999" .. c.s .. "|r" end end
                -- Métiers manquants (à recruter) et métiers tenus par un seul membre, bien visibles.
                l.v:SetText(#names > 0 and (table.concat(names, "  ·  ") .. (#list > 6 and ("  +" .. (#list - 6)) or "") .. (#list == 1 and "  |cff999999(seul)|r" or ""))
                    or (LDS.SECONDARY[prof] and "personne pour l'instant : tout le monde peut l'apprendre"
                        or "|cffff8040personne dans la guilde : à recruter|r"))
                l:Show()
            end
            Ar.info:SetText(asked > 0 and "Récupération des listes de recettes…" or "|cff7fd383•|r = connecté · niveau · clic : les recettes")
        end
        if not catalog then
            local cds, bits = LDS:GuildCooldowns(), {}
            for i, c in ipairs(cds) do if i <= 5 then bits[#bits + 1] = c.name .. " (" .. c.who .. ") " .. LDS:Until(c.ready) end end
            Ar.cd:SetText(#bits > 0 and ("Recharges : " .. table.concat(bits, " · ")) or "")
        end
    elseif view == "mine" then
        local M = p.vMine
        local a = LDS.AtelierDB()
        local names = {}
        for name in pairs(a.me) do names[#names + 1] = name end
        table.sort(names)
        for i, t in ipairs(M.lines) do
            local name = names[i]
            if name then
                local e, r = a.me[name], a.myRecipes[name]
                t:SetText("|c" .. LDS:AccentHex() .. name .. "|r  ·  niveau " .. (e.s or 0) .. ((e.m or 0) > 0 and ("/" .. e.m) or "")
                    .. "  ·  " .. (r and (#r.list .. " recettes partagées") or "recettes pas encore partagées")
                    .. "  ·  lu " .. LDS.Ago(e.t))
            else
                t:SetText(i == 1 and "Aucun métier lu pour l'instant : ouvre ta fenêtre de métier une fois." or "")
            end
        end
        -- Campement : le feu (Cuisine) et l'objet de camp de chaque métier, par palier.
        local campBits, fireTxt = {}, nil
        for _, name in ipairs(names) do
            local sk = a.me[name].s or 0
            if name == "Cuisine" then fireTxt = "Tu peux allumer le feu de camp (Cuisine " .. sk .. ")"
            else
                local tier = LDS:CampTier(sk)
                if tier > 0 then campBits[#campBits + 1] = name .. " palier " .. tier .. (tier > 1 and " (avec le plan)" or "") end
            end
        end
        M.camp:SetText((fireTxt and (fireTxt .. ". ") or "Pas de feu de camp sans Cuisine. ")
            .. (#campBits > 0 and ("Ton objet de camp : " .. table.concat(campBits, " ou ") .. ".") or "Ton objet de camp arrive à 20 dans un métier."))
        -- Prochains paliers (150, 225, 300)
        local nexts = {}
        for _, name in ipairs(names) do
            local sk = a.me[name].s or 0
            for _, m in ipairs({ 140, 150, 225, 300 }) do
                if sk < m and not (m == 140 and name == "Cuisine") then
                    nexts[#nexts + 1] = name .. " " .. m .. " (+" .. (m - sk) .. (m == 140 and ", objet de camp 2" or "") .. ")"
                    break
                end
            end
        end
        M.next:SetText(#nexts > 0 and table.concat(nexts, " · ") or (#names > 0 and "Tous tes métiers sont à 300. Bravo !" or ""))
        local bits = {}
        for _, c in pairs(a.myCd) do bits[#bits + 1] = c.name .. " : " .. LDS:Until(c.ready) end
        M.cd:SetText(#bits > 0 and ("Tes recharges : " .. table.concat(bits, " · ")) or "")
        local count = LDS:CraftCounts()[LDS:MyDisplay()] or 0
        M.stats:SetText("Tes livraisons : " .. count .. (count < 10 and (" (badge Artisan à 10)") or (count < 50 and " (badge Maître artisan à 50)" or " · Maître artisan !")))
    end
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
    Tip(p.inactSw, "Inactifs seulement", "Officiers : les membres pas vus depuis 14 jours ou plus, les plus anciens d'abord.")
    p.cols = {}
    for c = 1, 2 do
        p.cols[c] = {}
        for i = 1, MEMBER_ROWS do
            local r = CreateFrame("Frame", nil, p); r:SetSize(340, 26); r:SetPoint("TOPLEFT", 36 + (c - 1) * 368, -108 - (i - 1) * 28)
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
            Tip(r, function() return r.tipT, r.tipB end, nil, "ANCHOR_RIGHT")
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

-- RECRUTEMENT ----------------------------------------------------------
local RECRUIT_BAR = 130
local function BuildRecruit(p)
    p.kicker, p.title = Header(p, "Pour faire grandir la guilde", "Recrutement", -24)
    p.info = Text(p, "mono", 10, "muted", false, "RIGHT"); p.info:SetPoint("TOPRIGHT", -36, -62); p.info:SetWidth(380)
    -- Classes des membres actifs
    local cl = Text(p, "mono", 10, "muted"); cl:SetPoint("TOPLEFT", 36, -104); cl:SetText(Upper("Classes des membres actifs"))
    p.cls = {}
    for i, c in ipairs(LDS.CLASSES) do
        local r = CreateFrame("Frame", nil, p); r:SetSize(340, 26); r:SetPoint("TOPLEFT", 36, -120 - (i - 1) * 27)
        local ln = Line(r); ln:SetPoint("BOTTOMLEFT"); ln:SetPoint("BOTTOMRIGHT")
        r.nm = Text(r, "bold", 12, "ink"); r.nm:SetPoint("LEFT", 0, 0); r.nm:SetWidth(96); r.nm:SetWordWrap(false)
        r.track = Fill(r, "ARTWORK", "line"); r.track:SetPoint("LEFT", 100, 0); r.track:SetSize(RECRUIT_BAR, 5)
        r.bar = Fill(r, "OVERLAY", "accent"); r.bar:SetPoint("LEFT", r.track, "LEFT"); r.bar:SetHeight(5)
        r.n = Text(r, "bold", 12, "ink", false, "RIGHT"); r.n:SetPoint("LEFT", 234, 0); r.n:SetWidth(26)
        r.tag = Text(r, "body", 11, "muted", false, "RIGHT"); r.tag:SetPoint("RIGHT", 0, 0); r.tag:SetWidth(76); r.tag:SetWordWrap(false)
        Tip(r, function() return r.tipT, r.tipB end, nil, "ANCHOR_RIGHT")
        r.class = c
        p.cls[i] = r
    end
    -- Métiers (d'après les membres qui ont l'addon)
    p.profHead = Text(p, "mono", 10, "muted"); p.profHead:SetPoint("TOPLEFT", 414, -104); p.profHead:SetWidth(330); p.profHead:SetWordWrap(false)
    p.profs = {}
    for i = 1, #LDS.PROFESSIONS do
        local r = CreateFrame("Frame", nil, p); r:SetSize(330, 20); r:SetPoint("TOPLEFT", 414, -120 - (i - 1) * 20)
        r.nm = Text(r, "body", 11, "ink"); r.nm:SetPoint("LEFT"); r.nm:SetWidth(150); r.nm:SetWordWrap(false)
        r.v = Text(r, "body", 11, "muted", false, "RIGHT"); r.v:SetPoint("RIGHT"); r.v:SetWidth(176); r.v:SetWordWrap(false)
        p.profs[i] = r
    end
    -- L'annonce
    local sep = Line(p); sep:SetPoint("TOPLEFT", 36, -372); sep:SetPoint("TOPRIGHT", -36, -372)
    local al = Text(p, "mono", 10, "muted"); al:SetPoint("TOPLEFT", 36, -382); al:SetText(Upper("L'annonce · mise à jour toute seule"))
    p.ad = Text(p, "body", 11, "ink"); p.ad:SetPoint("TOPLEFT", 36, -398); p.ad:SetWidth(708)
    p.post = Button(p, "Écrire dans le canal Recrutement", 250, 28); p.post:SetPoint("BOTTOMLEFT", 36, 14)
    p.post:SetScript("OnClick", function() LDS:PostRecruitAd() end)
    p.post:SetTip("Écrire l'annonce", "L'annonce s'ouvre dans ta fenêtre de discussion, dans le canal Recrutement : relis-la, puis appuie sur Entrée.")
    p.copy = Button(p, "Copier le texte", 140, 28, "ghost"); p.copy:SetPoint("BOTTOMLEFT", 296, 14)
    p.copy:SetScript("OnClick", function() LDS:ShowCopy("Annonce de recrutement", LDS:RecruitAd(), "CTRL+C, PUIS COLLE-LA DANS LE CANAL RECRUTEMENT") end)
    p.copy:SetTip("Copier le texte", "Pour la coller ailleurs : canal Commerce, Discord d'un serveur, forum…")
    p.chan = Text(p, "body", 11, "muted"); p.chan:SetPoint("BOTTOMLEFT", 450, 20); p.chan:SetWidth(294); p.chan:SetWordWrap(false)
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
    p.scale = Slider(left, "Taille de la fenêtre et du texte", .7, 1.5, .05, function() return L().scale end, function(v) L().scale = v end)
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
    local function doReset()
        LDS_DB.settings.look = CopyTable(LDS.DEFAULTS.settings.look)
        local l = L()
        p.scale.slider:SetValue(l.scale); p.alpha.slider:SetValue(l.transAlpha)
        LDS:Repaint()
    end
    reset:SetScript("OnClick", function()
        if not (StaticPopupDialogs and StaticPopup_Show) then return doReset() end
        StaticPopupDialogs["LDS_RESET_LOOK"] = StaticPopupDialogs["LDS_RESET_LOOK"] or {
            text = "Remettre l'apparence de la fenêtre comme au début ?\n(thème, couleur, police, taille, transparence, animations)",
            button1 = "Remettre", button2 = "Annuler", OnAccept = function() doReset() end,
            timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
        }
        StaticPopup_Show("LDS_RESET_LOOK")
    end)
    reset:SetTip("Réglages par défaut", "Remet l'apparence comme au début (une confirmation est demandée). Les alertes ne changent pas.")
    local where = Text(right, "body", 10, "muted"); where:SetPoint("TOPLEFT", 0, -342); where:SetWidth(320)
    where:SetText("Réglages enregistrés pour tout ton compte. Les alertes se règlent dans Sorties › Alertes. Raccourci : /lds options.")
end

------------------------------------------------------------------------
-- Rafraîchissement des données
------------------------------------------------------------------------
local DAYS = { "dim.", "lun.", "mar.", "mer.", "jeu.", "ven.", "sam." }
-- « aujourd'hui à 21h », « demain à 21h », « sam. 27 à 21h »
local function WhenText(t)
    t = LDS.Num(t, 0, 4e9)
    if not t then return "date inconnue" end
    local h = date("%Hh%M", t):gsub("h00$", "h")
    local today = date("%Y%m%d")
    if date("%Y%m%d", t) == today then return "aujourd'hui à " .. h end
    if date("%Y%m%d", t) == date("%Y%m%d", time() + 86400) then return "demain à " .. h end
    return DAYS[tonumber(date("%w", t)) + 1] .. " " .. tonumber(date("%d", t)) .. " à " .. h
end
LDS.WhenText = WhenText

function LDS:RefreshHomeNext(p)
    local db = LDS_DB
    local function set(i, k, t, tab, tipT, tipB, onClick)
        local b = p.next[i]
        b.k:SetText(Upper(k)); b.t:SetText(t); b.tab = tab; b.onClick = onClick
        b.tipTitle, b.tipBody = tipT, tipB
    end
    -- 1. Prochaine sortie
    local nextE, n = nil, 0
    for _, e in pairs(db.events or {}) do
        if (tonumber(e.time) or 0) > time() - 3600 and (not nextE or tonumber(e.time) < tonumber(nextE.time)) then nextE = e end
    end
    if nextE then
        for _ in pairs(nextE.signups or {}) do n = n + 1 end
        local places = tonumber(nextE.places)
        set(1, (nextE.type == "Camp" and "Campement · " or "Sortie · ") .. WhenText(nextE.time):gsub(" à ", " "), (nextE.title or "?") .. "  |cff999999" .. n .. (places and ("/" .. places) or "") .. " inscrit" .. (n > 1 and "s" or "") .. "|r",
            "events", nextE.title, ((nextE.place or "") ~= "" and (nextE.place .. " · ") or "") .. "Clique pour voir les sorties et t'inscrire.")
    else
        set(1, "Sorties", "Rien de prévu : propose une sortie", "events", "Sorties prévues", "Clique pour proposer une sortie.")
    end
    -- 2. Métiers
    local forMe = LDS.Requests and #LDS:Requests("mine") or 0
    local open = LDS.Requests and #LDS:Requests("open") or 0
    local mt
    if forMe > 0 then mt = "|c" .. LDS:AccentHex() .. forMe .. " demande" .. (forMe > 1 and "s" or "") .. " pour toi|r · " .. open .. " en cours"
    elseif open > 0 then mt = open .. " demande" .. (open > 1 and "s" or "") .. " en cours dans la guilde"
    else mt = "Aucune demande en cours" end
    set(3, "Métiers", mt, nil, "Métiers", forMe > 0 and "Clique pour voir les demandes qui te concernent." or "Clique pour voir les demandes, ou en faire une.",
        function()
            LDS.atelierView = "requests"
            if pages.atelier then pages.atelier.filter = forMe > 0 and "mine" or "open"; pages.atelier.page = 1 end
            ShowTab("atelier")
        end)
    -- 3. Qui est dispo ?
    local dl = LDS.Dispos and LDS:Dispos() or {}
    local dn = 0
    for _, x in ipairs(dl) do if not LDS:IsMe(x.who) then dn = dn + 1 end end
    set(2, "Qui est dispo ?", dn > 0 and (dn .. " membre" .. (dn > 1 and "s cherchent" or " cherche") .. " du monde") or "Personne : lance une annonce",
        "dispo", "Qui est dispo ?", "Clique pour voir les annonces, ou dire que tu cherches du monde.")
    -- 4. En ligne
    local names, on = {}, 0
    for _, m in ipairs((db.roster or {}).members or {}) do
        if m.online and not LDS:IsMe(m.full or m.name) then
            on = on + 1
            if #names < 3 then names[#names + 1] = (LDS.Short(m.name):match("^(%S+)")) or m.name end
        end
    end
    set(4, "En ligne", on > 0 and (table.concat(names, ", ") .. (on > 3 and (" +" .. (on - 3)) or "")) or "Personne d'autre pour l'instant",
        "members", "Membres en ligne", "Clique pour voir qui est connecté et où.")
end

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
        p.goalV:SetText(LDS:GoalText(gk, sum) .. "  |cff999999/ " .. LDS:GoalText(gk, target) .. "|r")
        local gw = math.max(2, math.min(HOME_BAR, HOME_BAR * sum / math.max(1, target)))
        if p.goalW ~= gw then p.goalW = gw; p.goalBar:SetWidth(gw); if AnimOn("Bars") then GrowBar(p.goalBar) end end
        -- Titre et prochain titre (points au total)
        local mine = LDS:CurrentStats()
        local nextT, missing, at = LDS:NextTitle(mine.ptsT)
        if nextT then
            p.titleL:SetText(Upper("Ton titre : " .. mine.title .. " · encore " .. LDS:FormatValue("pts", missing) .. " avant " .. nextT))
            p.titleBar:SetWidth(math.max(2, HOME_BAR * mine.ptsT / at))
        else
            p.titleL:SetText(Upper("Ton titre : " .. mine.title .. " · le plus haut titre de Sang !"))
            p.titleBar:SetWidth(HOME_BAR)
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
                t:SetText(i == 1 and "  Pas encore de points cette semaine : à toi de jouer !" or "")
            end
        end
        LDS:RefreshHomeNext(p)

    elseif current == "rank" and pages.rank.period == "H" then
        -- Tableau d'honneur
        local p = pages.rank
        p.segW.active, p.segT.active, p.segH.active = false, false, true; p.segW:Paint(); p.segT:Paint(); p.segH:Paint()
        for _, cb in pairs(p.cats) do cb:Hide() end
        p.help:Hide()   -- le barème chevauchait l'en-tête « Morts » du tableau d'honneur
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
                local when = date("%d/%m", s0) .. " – " .. date("%d/%m", s0 + 6 * 86400)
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
        p.help:Show()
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
                c.meta:SetText(className(e.class) .. " niv. " .. (e.level or "?") .. ((e.title and e.title ~= "") and (" · " .. e.title) or ""))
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
                local pv, camp = (e.type or "PvP") == "PvP", e.type == "Camp"
                row.pillT:SetText(camp and "CAMP" or (pv and "PVP" or "PVE"))
                local c = camp and LDS.ACCENTS.or_ or (pv and pl.accent or pl.ink)
                row.pillBg:SetVertexColor(c[1], c[2], c[3], 1)
                row.pillT.role = (pv or camp) and "white" or "ink"
                if pv or camp then row.pillT:SetTextColor(1, 1, 1) else row.pillT:SetTextColor(pl.bg[1], pl.bg[2], pl.bg[3]) end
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
                row.meta:SetText(WhenText(e.time) .. ((e.place or "") ~= "" and (" · " .. e.place) or "") .. " · proposée par " .. LDS.Short(LDS:DisplayName(e.author)))
                -- Campement : qui allume le feu et quels objets de métier les inscrits peuvent poser.
                local campLines
                if camp then
                    local names = {}
                    for whoK in pairs(e.signups) do names[#names + 1] = LDS:DisplayName(whoK) end
                    table.sort(names)
                    local plan = LDS:CampPlan(names)
                    local objs = {}
                    for _, o in ipairs(plan.objects) do objs[#objs + 1] = o.prof end
                    who = n .. " inscrit" .. (n > 1 and "s" or "") .. " · "
                        .. (plan.fire and ("feu : " .. (LDS.Short(plan.fire.who):match("^(%S+)") or plan.fire.who)) or "|cffff8040il manque un cuisinier pour le feu|r")
                        .. (#objs > 0 and (" · objets : " .. table.concat(objs, ", ")) or "")
                    campLines = { plan.fire and ("Feu de camp : " .. plan.fire.who .. " (Cuisine " .. plan.fire.s .. ")") or "Feu de camp : il faut un inscrit qui a la Cuisine." }
                    for _, o in ipairs(plan.objects) do
                        campLines[#campLines + 1] = "Objet de " .. o.prof .. " : " .. o.who .. " (" .. o.s .. ", palier " .. o.tier .. (o.tier > 1 and " avec le plan" or "") .. ")"
                    end
                    campLines[#campLines + 1] = "Un feu de base accueille 3 objets (5 ou 10 avec un feu amélioré). Chacun n'en pose qu'un."
                end
                row.meta2:SetText(who)
                -- Bulle : tous les inscrits, avec leur rôle.
                local lines = {}
                for whoK, role in pairs(e.signups) do
                    local rn = type(role) == "string" and ({ tank = "tank", heal = "soin", dps = "dégâts" })[role]
                    lines[#lines + 1] = LDS.Short(LDS:DisplayName(whoK)) .. (rn and (" · " .. rn) or "")
                end
                table.sort(lines)
                if #lines == 0 then lines[1] = "Personne pour l'instant : sois le premier !" end
                if campLines then
                    campLines[#campLines + 1] = " "
                    for _, l in ipairs(lines) do campLines[#campLines + 1] = l end
                    lines = campLines
                end
                row.tipT, row.tipB = (e.title or "Sortie") .. " · " .. n .. " inscrit" .. (n > 1 and "s" or ""), lines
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
                row.del:SetScript("OnClick", function() LDS:ConfirmDeleteEvent(e) end)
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

    elseif current == "atelier" then
        LDS:RefreshAtelier(pages.atelier)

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
                row.name:SetText(colored(d.who, d.class, true) .. ((tonumber(d.level) or 0) > 0 and ("  |cff999999niv. " .. d.level .. "|r") or "") .. (me and "  |cff999999(toi)|r" or ""))
                row.what:SetText(d.kind .. (d.note ~= "" and (" — " .. d.note) or ""))
                local left = math.max(0, math.floor((d.ends - ((GetServerTime and GetServerTime()) or time())) / 60))
                row.when:SetText(Upper("encore " .. left .. " min"))
                row.write:SetShown(not me); row.inv:SetShown(not me)
                row.write:SetScript("OnClick", function() LDS:WhisperTo(d.full or d.who) end)
                row.inv:SetScript("OnClick", function() LDS:InviteName(d.full or d.who) end)
            end
        end
        p.empty:SetShown(#list == 0)

    elseif current == "recruit" then
        local p = pages.recruit
        local nd = LDS:RecruitNeeds()
        local want, maxN = {}, 1
        for _, c in ipairs(nd.classes) do want[c] = true end
        for _, c in ipairs(LDS.CLASSES) do maxN = math.max(maxN, nd.count[c] or 0) end
        p.info:SetText(nd.loaded and Upper(nd.active .. (nd.active > 1 and " membres actifs" or " membre actif") .. " (vus ces 30 jours) sur " .. nd.total)
            or Upper("Chargement de la liste de guilde…"))
        local avgTxt = (string.format("%.1f", nd.avg):gsub("%.", ","))
        -- Les moins nombreuses en haut.
        local order = {}
        for i, c in ipairs(LDS.CLASSES) do order[i] = c end
        table.sort(order, function(a, b)
            local na, nb = nd.count[a] or 0, nd.count[b] or 0
            if na ~= nb then return na < nb end
            return LDS.CLASS_FR[a] < LDS.CLASS_FR[b]
        end)
        for i, r in ipairs(p.cls) do
            r.class = order[i]
            local n, nm = nd.count[r.class] or 0, LDS.CLASS_FR[r.class]
            r.nm:SetText(colored(nm, r.class, true))
            r.n:SetText(nd.loaded and n or "–")
            r.bar:SetShown(n > 0); r.bar:SetWidth(math.max(1, RECRUIT_BAR * n / maxN))
            r.tag:SetText(not nd.loaded and "" or (n == 0 and "|cffff8040absente|r")
                or (want[r.class] and "|cffff8040à recruter|r") or ((n >= 3 and n >= nd.avg * 1.5) and "nombreux" or ""))
            r.tipT = nm
            r.tipB = { n == 0 and "Aucun membre actif." or (n .. (n > 1 and " membres actifs." or " membre actif.")),
                "Moyenne par classe : " .. avgTxt .. ".",
                want[r.class] and "|cffff8040À recruter : dans l'annonce.|r" or "Pas besoin de la chercher en priorité." }
        end
        local _, _, count, people = LDS:ProfessionCoverage()
        local enough = people >= LDS.RECRUIT_MIN_PROFS
        p.profHead:SetText(Upper("Métiers · " .. people .. (people > 1 and " membres connus" or " membre connu") .. " (addon 1.9+)"))
        for i, r in ipairs(p.profs) do
            local prof = LDS.PROFESSIONS[i]
            local n = count[prof] or 0
            r.nm:SetText(prof)
            r.v:SetText(n == 0 and (LDS.SECONDARY[prof] and "personne · à apprendre"
                    or (enough and "|cffff8040personne · à recruter|r" or "personne pour l'instant"))
                or (n == 1 and "1 seul membre" or (n .. " membres")))
        end
        p.ad:SetText(LDS:RecruitAd(nd))
        local cid = LDS:RecruitChannel()
        p.post:SetShown(cid ~= nil)
        p.copy:ClearAllPoints(); p.copy:SetPoint("BOTTOMLEFT", cid and 296 or 36, 14)
        p.chan:ClearAllPoints(); p.chan:SetPoint("BOTTOMLEFT", cid and 450 or 190, 20); p.chan:SetWidth(cid and 294 or 554)
        p.chan:SetText(cid and ("Canal Recrutement : /" .. cid .. ". Relis, puis Entrée.")
            or "Le canal Recrutement n'existe qu'en ville : va à Orgrimmar ou copie le texte.")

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
        local colN = math.max(1, math.min(MEMBER_ROWS, math.ceil(math.min(per, #list - p.offset) / 2)))
        for c = 1, 2 do
            for i, row in ipairs(p.cols[c]) do
                local m = i <= colN and list[p.offset + (c - 1) * colN + i] or nil
                row:SetShown(m ~= nil)
                if m then
                    row.badge:SetShown(m.hasAddon and true or false)
                    row.badge.version = m.version
                    row.nm:SetText(colored(m.name, m.classFile, true))
                    if m.online then
                        row.info:SetText("niv. " .. (m.level or "?") .. " · " .. (m.class or "") .. " · " .. (m.zone or ""))
                    else
                        row.info:SetText("niv. " .. (m.level or "?") .. " · " .. (inactive and ((m.rank or "") .. " · ") or "") .. Away(m.away))
                    end
                    row:SetAlpha(m.online and 1 or .6)
                    local tb = { (m.rank or "") .. " · niv. " .. (m.level or "?") .. " · " .. (m.class or "") }
                    tb[#tb + 1] = m.online and ("En ligne · " .. (m.zone or "")) or Away(m.away)
                    local jd = LDS.JoinedDays and (LDS:JoinedDays(m.name) or LDS:JoinedDays(m.full or ""))
                    if jd then tb[#tb + 1] = jd == 0 and "Arrivé(e) aujourd'hui" or ("Dans la guilde depuis " .. jd .. " j") end
                    tb[#tb + 1] = m.hasAddon and ("Addon " .. (m.version or "installé")) or "|cff999999Pas d'addon détecté|r"
                    row.tipT, row.tipB = m.name, tb
                end
            end
        end
        p.more:SetText(p.kicker:GetText() .. (#list > per and Upper(" · Molette pour voir la suite") or ""))
        p.empty:SetShown(#list == 0)
        p.empty:SetText(not r.members and "Chargement de la liste de guilde…"
            or (inactive and "Aucun membre absent depuis 2 semaines ou plus." or "Personne n'est connecté pour l'instant."))
    end
end

-- Fiche d'un joueur (clic sur un nom du classement ou du tableau d'honneur).
local card
local function BuildCard()
    card = CreateFrame("Frame", nil, main); card:SetSize(450, 350); card:SetPoint("CENTER", 0, -14)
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
    -- Métiers du joueur, et demande de craft en un clic
    card.profs = Text(card, "body", 11, "ink", true); card.profs:SetPoint("BOTTOMLEFT", 20, 22); card.profs:SetWidth(250)
    card.ask = Button(card, "Lui demander un craft", 160, 28, "ghost", true); card.ask:SetPoint("BOTTOMRIGHT", -20, 14)
    card.ask:SetTip("Lui demander un craft", "Prépare une demande de craft adressée à ce membre, dans l'onglet Métiers.")
    -- Défi 1 contre 1
    card.duelBtn = Button(card, "Duel", 80, 28, "accent", true); card.duelBtn:SetPoint("TOPRIGHT", -46, -10)
    card.duelBtn:SetTip("Duel", "Défie ce membre : le plus de victoires PvP, de temps de jeu, de niveaux ou de points, ce soir, en 24 h ou en 7 jours.")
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
    -- Métiers (WoW Forever : 300 au maximum)
    local who = LDS:IsMe(full) and LDS:MyDisplay() or (LDS:DisplayName(full) or full)
    local pr, plist = LDS.ProfsOf and LDS:ProfsOf(who) or {}, {}
    if not next(pr) and LDS.ProfsOf then pr = LDS:ProfsOf(LDS.Short(who)) end
    for prof, sk in pairs(pr) do plist[#plist + 1] = { prof, sk } end
    table.sort(plist, function(x, y) if x[2] ~= y[2] then return x[2] > y[2] end return x[1] < y[1] end)
    local ptxt, craftProf = {}, nil
    for _, x in ipairs(plist) do
        ptxt[#ptxt + 1] = x[1] .. " " .. x[2]
        if not craftProf and not (LDS.GATHERING and LDS.GATHERING[x[1]]) then craftProf = x[1] end
    end
    card.profs:SetText(#ptxt > 0 and ("|cff999999Métiers :|r " .. table.concat(ptxt, " · ")) or "|cff999999Métiers pas encore partagés.|r")
    -- S'il a partagé ses recettes : on ouvre sa liste (on choisit l'objet) ; sinon, une demande vide pour lui.
    local rp = LDS.RecipeProfsOf and LDS:RecipeProfsOf(who) or {}
    local recProf = rp[1] and rp[1].prof
    for _, x in ipairs(rp) do if x.prof == craftProf then recProf = craftProf end end
    card.ask.text:SetText(recProf and "Voir ses recettes" or "Lui demander un craft")
    card.ask:SetTip(recProf and "Voir ses recettes" or "Lui demander un craft",
        recProf and "Ouvre la liste de ce qu'il sait fabriquer : choisis l'objet, la demande se prépare pour lui."
        or "Prépare une demande de craft adressée à ce membre (il n'a pas encore partagé ses recettes).")
    card.ask:SetShown(not mine and (craftProf ~= nil or recProf ~= nil))
    card.ask:SetScript("OnClick", function()
        card:Hide()
        local pa = pages.atelier
        if recProf and pa then
            LDS.atelierView, LDS.atelierSearch = "artisans", ""
            pa.catProf, pa.catWho, pa.catPage, pa.whoPage = recProf, who, 1, nil
        else
            LDS.atelierView = "new"
            if pa and pa.ResetNew then pa.ResetNew(nil, "", craftProf, who, "c") end
        end
        LDS:OpenTab("atelier")
    end)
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
    for i = #GROUPS, 1, -1 do
        local g = GROUPS[i]
        local b = Button(head, g.label, 80, 40, "link")
        b:SetWidth(math.max(70, (b.text:GetStringWidth() or 60) + 30))
        if prev then b:SetPoint("RIGHT", prev, "LEFT", 0, 0) else b:SetPoint("RIGHT", head, "RIGHT", -92, 0) end
        b:SetScript("OnClick", function() ShowTab(g.last or g.subs[1]) end)
        b:SetTip(g.label, g.tip, "ANCHOR_BOTTOM")
        nav[g.key], prev = b, b
    end
    local close = Button(head, "×", 30, 30, "ghost"); close:SetPoint("RIGHT", -16, 0)
    close:SetLabelSize(16)
    close:SetScript("OnClick", function() LDS:Toggle() end)
    close:SetTip("Fermer", "Touche Échap, ou /lds pour rouvrir.")
    local help = Button(head, "?", 30, 30, "ghost"); help:SetPoint("RIGHT", close, "LEFT", -6, 0)
    help:SetLabelSize(14)
    help:SetTip(function()
        local h = HELP[current] or HELP.home
        local lines = {}
        for _, l in ipairs(h[2]) do lines[#lines + 1] = l end
        lines[#lines + 1] = " "
        lines[#lines + 1] = "|cffffd100Clic : le guide complet de l'addon (lien à copier).|r"
        return "Aide · " .. h[1], lines
    end, nil, "ANCHOR_BOTTOMLEFT")
    help:SetScript("OnClick", function() LDS:ShowCopy("Guide de l'addon", LDS.SITE .. "aide/") end)

    local frameBorder = CreateFrame("Frame", nil, main); frameBorder:SetAllPoints(); frameBorder:SetFrameLevel(main:GetFrameLevel() + 20)
    Border(frameBorder, "ink")
    local runner = AnimatedBorder(main)

    local builders = { home = BuildHome, rank = BuildRank, events = BuildEvents, dispo = BuildDispo, atelier = BuildAtelier, alerts = BuildAlerts, members = BuildMembers, recruit = BuildRecruit, look = BuildLook }
    for _, t in ipairs(TABS) do builders[t[1]](NewPage(t[1], t.dark)) end
    -- Sous-onglets des catégories qui regroupent plusieurs pages (à la place du petit titre au-dessus du grand).
    for _, g in ipairs(GROUPS) do
        if #g.subs > 1 then
            for _, k in ipairs(g.subs) do
                local p = pages[k]
                if p._kicker then p._kicker:Hide() end
                local items = {}
                for _, sk in ipairs(g.subs) do items[#items + 1] = { sk, SUBLABELS[sk] or sk, SUBTIPS[sk] } end
                local seg = Segmented(p, items, p.dark, 24)
                seg:SetPoint("TOPLEFT", 32, -8)
                p.subnav = seg.btns
                for _, b in ipairs(seg.btns) do b:SetScript("OnClick", function() ShowTab(b.key) end) end
            end
        end
    end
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
    local b2 = CreateFrame("Button", nil, f, "UIPanelButtonTemplate"); b2:SetSize(200, 26); b2:SetPoint("LEFT", b1, "RIGHT", 10, 0); b2:SetText("Apparence de la fenêtre")
    b2:SetScript("OnClick", function() if SettingsPanel then HideUIPanel(SettingsPanel) end; LDS:OpenTab("look") end)
    local cat = Settings.RegisterCanvasLayoutCategory(f, "Lien du Sang")
    Settings.RegisterAddOnCategory(cat)
    LDS.settingsPanel = f
end

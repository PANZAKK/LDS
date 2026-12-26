-- Lien du Sang <LDS> — cœur de l'addon
-- Alertes PvP, sorties de guilde synchronisées, journal pour le pont Discord.

local ADDON, LDS = ...
_G.LDS = LDS

LDS.VERSION  = "1.9.0"
LDS.RELEASED = "2026-12-07"   -- date de sortie (mise à jour par la publication automatique)
LDS.WHATSNEW = "interface plus lisible, nouvel onglet Métiers (craft, recettes, campement), page Recrutement"   -- résumé pour l'annonce en guilde
LDS.PREFIX   = "LDS"
LDS.DISCORD  = "https://discord.gg/GhUZHfQtsp"
LDS.SITE     = "https://panzakk.github.io/LDS/"
LDS.RED      = { 0.784, 0.063, 0.180 }
LDS.HEX      = "ffC8102E"
LDS.MEDIA    = "Interface\\AddOns\\LienDuSang\\Media\\"
LDS.FONT     = LDS.MEDIA .. "NewRocker.ttf"
LDS.SEP      = "~"

-- Nom(s) exact(s) de la guilde en jeu. L'addon ne fonctionne que pour ses membres.
LDS.GUILD_NAMES = { "Lien du Sang" }

local ALERT_COOLDOWN = 30   -- secondes entre deux alertes envoyées
local MAX_LOG        = 200  -- entrées gardées pour le pont Discord

------------------------------------------------------------------------
-- Utilitaires
------------------------------------------------------------------------
function LDS:Print(msg)
    DEFAULT_CHAT_FRAME:AddMessage("|c" .. LDS.HEX .. "<LDS>|r " .. tostring(msg))
end

local function clean(s)
    s = tostring(s or "")
    s = s:gsub(LDS.SEP, "-"):gsub("[\r\n|]", " ")
    return strtrim(s)
end

local function short(name)
    if not name then return "?" end
    return (Ambiguate and Ambiguate(name, "short")) or name:match("^[^-]+") or name
end
LDS.Short = short

local function now() return GetServerTime and GetServerTime() or time() end

-- Nombre reçu d'un autre membre : fini et dans les bornes, sinon nil (« nan », « inf » ou 1e309 cassaient
-- l'affichage des dates et pouvaient bloquer une demande).
function LDS.Num(v, lo, hi)
    v = tonumber(v)
    if not v or v ~= v or v == math.huge or v == -math.huge then return nil end
    if (lo and v < lo) or (hi and v > hi) then return nil end
    return v
end

-- Coupe un texte à « n » octets sans casser un caractère accentué (UTF-8) en deux.
function LDS.Utf8Sub(s, n)
    s = tostring(s or "")
    if #s <= n then return s end
    s = s:sub(1, n)
    -- Retire un caractère multi-octets incomplet en fin de chaîne.
    local i = #s
    while i > 0 and s:byte(i) >= 128 and s:byte(i) < 192 do i = i - 1 end
    if i > 0 and s:byte(i) >= 192 then
        local need = s:byte(i) >= 240 and 4 or (s:byte(i) >= 224 and 3 or 2)
        if #s - i + 1 < need then s = s:sub(1, i - 1) end
    end
    return s
end

-- Enregistre un événement sans erreur s'il n'existe pas dans ce client.
function LDS.SafeRegister(frame, ...)
    for i = 1, select("#", ...) do pcall(frame.RegisterEvent, frame, (select(i, ...))) end
end

-- Valeurs « secrètes » de l'API moderne (combat, instances) : on ne les touche pas.
local function isSecret(v) return issecretvalue and issecretvalue(v) or false end

function LDS:Me()
    local n, r = UnitFullName("player")
    n = n or UnitName("player") or "?"
    r = r or (GetNormalizedRealmName and GetNormalizedRealmName()) or ""
    return n .. (r ~= "" and ("-" .. r) or "")
end

-- Identité unique d'un joueur : « nom-royaume » en minuscules, royaume ajouté s'il manque.
-- Évite les doublons « Nom » / « Nom-Royaume » (royaume pas encore connu à la connexion,
-- ou nom renvoyé par la guilde sous une autre forme).
local function myRealm()
    local r = (GetNormalizedRealmName and GetNormalizedRealmName()) or select(2, UnitFullName("player")) or ""
    return r
end
function LDS:Key(full)
    full = tostring(full or "")
    local name, realm = full:match("^([^%-]+)%-(.+)$")
    name = name or full
    if not realm or realm == "" then realm = myRealm() end
    realm = realm:gsub("[%s'%-]", "")
    return (name .. "-" .. realm):lower()
end
-- WoW Forever n'a plus de royaumes : chaque personnage a un prénom et un nom de famille.
-- UnitName ne renvoie que le prénom (« Esrash ») alors que la guilde reçoit nos messages
-- sous le nom complet (« Esrash Aktar »). On apprend cette forme grâce à l'écho de nos
-- propres messages (ils portent notre identité) et on la reconnaît ensuite comme « moi ».
local function myAliases(create)
    if not LDS_DB then return nil end
    local mine = LDS:Key(LDS:Me())
    if create then
        LDS_DB.aliases = LDS_DB.aliases or {}
        LDS_DB.aliases[mine] = LDS_DB.aliases[mine] or {}
    end
    return LDS_DB.aliases and LDS_DB.aliases[mine]
end

function LDS:IsMe(full)
    if not full or full == "" then return false end
    local k = LDS:Key(full)
    if k == LDS:Key(LDS:Me()) then return true end
    local set = myAliases(false)
    if set and set[k] then return true end
    -- Forme sans royaume enregistrée avant que le royaume soit connu.
    local myName = (UnitName("player") or ""):lower()
    local n, r = tostring(full):match("^([^%-]+)%-?(.*)$")
    return n ~= nil and n:lower() == myName and (r == nil or r == "")
end

-- Le message porte-t-il notre propre identité ? (champ ajouté à HELLO et ST en 1.4.3)
function LDS:IsMyToken(who)
    return type(who) == "string" and who ~= "" and LDS:Key(who) == LDS:Key(LDS:Me())
end

-- Retient la forme sous laquelle la guilde nous voit, puis fusionne les doublons.
function LDS:LearnAlias(sender)
    if type(sender) ~= "string" or sender == "" then return end
    LDS_DB.selfName = LDS_DB.selfName or {}
    LDS_DB.selfName[LDS:Key(LDS:Me())] = sender
    local k = LDS:Key(sender)
    if k == LDS:Key(LDS:Me()) then return end
    local set = myAliases(true)
    if set[k] then return end
    set[k] = true
    LDS:MergeDuplicates()
    if LDS.Refresh then LDS:Refresh() end
end

-- Notre nom tel que la guilde le voit (« Prénom Nom »), sinon celui du jeu.
function LDS:MyDisplay()
    local n = LDS_DB and LDS_DB.selfName and LDS_DB.selfName[LDS:Key(LDS:Me())]
    return n or LDS:Me()
end

-- Fusionne les doublons déjà enregistrés (classement et fiches de personnage).
function LDS:MergeDuplicates()
    local board = LDS_DB.board
    if board then
        local merged = {}
        for k, s in pairs(board) do
            if type(s) == "table" then
                local mine = LDS:IsMe(s.full or k)
                local full = (mine and LDS:Me()) or s.full or k
                local key = LDS:Key(full)
                local cur = merged[key]
                if not cur or (tonumber(s.t) or 0) > (tonumber(cur.t) or 0) then
                    s.full = full; s.name = short(mine and LDS:MyDisplay() or full); merged[key] = s
                end
            end
        end
        LDS_DB.board = merged
    end
    local chars = LDS_DB.chars
    if chars then
        local merged = {}
        for k, c in pairs(chars) do
            if type(c) == "table" then
                local key = LDS:IsMe(k) and LDS:Key(LDS:Me()) or LDS:Key(k)
                local cur = merged[key]
                if not cur or (tonumber(c.secT) or 0) > (tonumber(cur.secT) or 0) then merged[key] = c end
            end
        end
        LDS_DB.chars = merged
    end
end

-- Peut retirer des membres / supprimer les sorties des autres (officiers).
function LDS:CanModerate()
    if C_GuildInfo and C_GuildInfo.CanGuildRemove then
        local ok, v = pcall(C_GuildInfo.CanGuildRemove); if ok and v ~= nil then return v and true or false end
    end
    if CanGuildRemove then local ok, v = pcall(CanGuildRemove); if ok then return v and true or false end end
    return false
end

-- Message dans le canal de guilde (API moderne en priorité).
function LDS:GuildChat(text)
    local send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
    if not send then return false end
    local ok = pcall(send, text, "GUILD")
    if not ok then LDS:Print("Le jeu a refusé d'envoyer le message dans le canal de guilde ici.") end
    return ok
end

local function requestRoster()
    if C_GuildInfo and C_GuildInfo.GuildRoster then pcall(C_GuildInfo.GuildRoster)
    elseif GuildRoster then pcall(GuildRoster) end
end
LDS.RequestRoster = requestRoster

-- Fenêtre ouverte : liste de guilde redemandée et stats des autres membres réclamées
-- (au plus une demande par minute), pour afficher des chiffres frais.
local lastAsk = -120
function LDS:Freshen()
    if not (IsInGuild() and LDS:IsMember()) then return end
    requestRoster()
    if GetTime() - lastAsk >= 120 then
        lastAsk = GetTime()
        LDS:Send("STREQ")
        if LDS.QueueShare then LDS:QueueShare(0) end
    end
end

-- Historique : un même joueur toujours sous le même nom (« Prénom Nom »), et pas deux fois
-- la même entrée (ancien écho de ses propres messages).
local NAME_FIELDS = { "from", "who", "author" }
function LDS:DisplayName(name)
    if type(name) ~= "string" or name == "" then return name end
    if LDS:IsMe(name) then return LDS:MyDisplay() end
    local a, b = name:match("^([^%-%s]+)%-([^%-%s]+)$")
    if a and LDS_DB.board and LDS_DB.board[LDS:Key(a .. " " .. b)] then return a .. " " .. b end
    return name
end

local function sameEntry(x, y)
    if x.kind ~= y.kind or math.abs((tonumber(x.t) or 0) - (tonumber(y.t) or 0)) > 3 then return false end
    for _, f in ipairs(NAME_FIELDS) do if (x[f] or "") ~= (y[f] or "") then return false end end
    for _, f in ipairs({ "note", "title", "event", "text", "zone", "ex", "value" }) do
        if (x[f] or "") ~= (y[f] or "") then return false end
    end
    return true
end

function LDS:Log(kind, data)
    local log = LDS_DB.log
    if data.id then for _, d in ipairs(log) do if d.id == data.id then return end end end
    data.kind, data.t, data.id = kind, now(), (data.id or (now() .. "-" .. math.random(1000, 9999)))
    for _, f in ipairs(NAME_FIELDS) do data[f] = LDS:DisplayName(data[f]) end
    for i = #log, math.max(1, #log - 20), -1 do if sameEntry(log[i], data) then return end end
    table.insert(log, data)
    while #log > MAX_LOG do table.remove(log, 1) end
end

-- Nettoie l'historique déjà enregistré : noms uniformisés et doublons retirés.
function LDS:CleanLog()
    local out = {}
    for _, d in ipairs(LDS_DB.log or {}) do
        if type(d) == "table" then
            for _, f in ipairs(NAME_FIELDS) do d[f] = LDS:DisplayName(d[f]) end
            local dup = false
            for i = #out, math.max(1, #out - 20), -1 do if sameEntry(out[i], d) then dup = true; break end end
            if not dup then out[#out + 1] = d end
        end
    end
    LDS_DB.log = out
end

------------------------------------------------------------------------
-- Appartenance à la guilde
------------------------------------------------------------------------
-- Comparaison tolérante : sans majuscules, accents, espaces ni ponctuation.
local ACCENTS = { ["à"]="a",["â"]="a",["ä"]="a",["é"]="e",["è"]="e",["ê"]="e",["ë"]="e",["î"]="i",["ï"]="i",
    ["ô"]="o",["ö"]="o",["ù"]="u",["û"]="u",["ü"]="u",["ç"]="c",["À"]="a",["Â"]="a",["É"]="e",["È"]="e",["Ê"]="e",["Î"]="i",["Ô"]="o",["Û"]="u",["Ç"]="c" }
local function norm(s)
    s = tostring(s or "")
    for k, v in pairs(ACCENTS) do s = s:gsub(k, v) end
    return (s:lower():gsub("[^%w]", ""))
end

-- true si le personnage est dans la guilde LDS.
-- Juste après la connexion, le jeu peut ne pas encore connaître la guilde :
-- tant que ses infos ne sont pas chargées (LDS.guildReady), on ne bloque personne.
function LDS:IsMember()
    if not IsInGuild() then return not LDS.guildReady end
    local name = GetGuildInfo("player")
    if not name or isSecret(name) then return true end
    local n = norm(name)
    if n == "lds" or n:find("liendusang", 1, true) then return true end
    for _, g in ipairs(LDS.GUILD_NAMES) do
        if n == norm(g) then return true end
    end
    return false
end

function LDS:CheckMembership()
    LDS.guildReady = true
    if LDS.Refresh then LDS:Refresh() end
    if LDS:IsMember() then return end
    local me = LDS:Me()
    local today = date("%Y-%m-%d")
    LDS_DB.gateShown = LDS_DB.gateShown or {}
    LDS:Print("Cet addon est réservé aux membres de la guilde Lien du Sang. Pour nous rejoindre : |cffffffff" .. LDS.DISCORD .. "|r")
    if LDS_DB.gateShown[me] ~= today then
        LDS_DB.gateShown[me] = today
        if LDS.OpenTab then LDS:OpenTab("gate") end
    end
end

------------------------------------------------------------------------
-- Base de données
------------------------------------------------------------------------
local DEFAULTS = {
    events   = {},     -- [id] = {id,time,type,title,place,author,signups={nom=true}}
    alerts   = {},     -- dernières alertes reçues
    log      = {},     -- journal lu par le pont Discord
    roster   = {},     -- instantané du roster
    settings = {
        minimap = 225,
        alerts = {
            enabled = true,      -- recevoir les appels aux armes
            popup = true,        -- fenêtre « J'arrive / Impossible »
            sound = true,        -- son d'alerte
            center = true,       -- message au centre de l'écran
            chat = true,         -- ligne dans la fenêtre de discussion
            quietCombat = false, -- rien d'intrusif pendant un combat
            quietInstance = true,-- rien d'intrusif en donjon, raid ou champ de bataille
            events = true,       -- annonce des nouvelles sorties
            exploits = true,     -- annonce des exploits de la guilde
            craft = true,        -- demandes de l'Atelier pour moi ou mon métier
            rankNotes = true,    -- petites notifications du classement (« Zul te dépasse »…)
            welcome = true,      -- maître de guilde : message privé de bienvenue aux nouveaux membres
        },
        members = {
            showOffline = false, -- onglet Membres : afficher aussi les membres hors ligne
        },
        look = {
            theme = "papier",    -- "papier" ou "nuit"
            accent = "sang",     -- voir ACCENTS dans UI.lua (sept couleurs)
            titleFont = "rocker",-- police des titres : "rocker" (New Rocker), "pirata" (Pirata One) ou "classique"
            scale = .95,         -- taille de la fenêtre
            transparent = true,  -- voir le jeu derrière la fenêtre
            transAlpha = .20,    -- opacité du fond en mode transparent (très transparent : on voit le jeu)
            minimapButton = true,
            lock = false,
            anim = true,         -- toutes les animations
            animOpen = true,     -- ouverture et fermeture de la fenêtre
            animTabs = true,     -- changement d'onglet
            animBars = true,     -- barres et podium du classement
            animAlerts = true,   -- alertes qui apparaissent et clignotent
            animBorder = true,   -- lumière qui fait le tour de la fenêtre
            miniBar = true,      -- mini-barre à l'écran : rang de la semaine et objectif de la guilde
        },
    },
}

LDS.DEFAULTS = DEFAULTS
LDS.LOOK_VERSION = 2   -- à augmenter pour réappliquer l'apparence par défaut à tout le monde

local function applyDefaults(db, def)
    for k, v in pairs(def) do
        if db[k] == nil then
            db[k] = type(v) == "table" and CopyTable(v) or v
        elseif type(v) == "table" and type(db[k]) == "table" then
            applyDefaults(db[k], v)
        end
    end
end

------------------------------------------------------------------------
-- Communication de guilde
------------------------------------------------------------------------
-- File d'envoi. Le jeu accepte une dizaine de messages d'un coup, puis un par seconde ; il les bloque
-- aussi pendant un match PvP, une clé mythique ou un combat de boss. Les messages en trop attendent
-- leur tour (les alertes passent devant) et sont réessayés quand le jeu le permet.
local PRIORITY = { ALERT = 1, OMW = 1, DUEL = 2, DUELOK = 2, DUELNO = 2, DUELEND = 2, DISPO = 2, EVT = 2, SIGN = 2,
                   CRQ = 2, CRS = 2, CRD = 2, CRC = 2, CRM = 2, REC = 4, RECQ = 4, PROF = 4, PCD = 4 }
local REPLACE = { ST = true, HELLO = true, STREQ = true, GOAL = true }   -- seul le plus récent compte
local sendQ, tokens, lastFill, holdUntil, pumpTicker = {}, 8, 0, 0, nil

local function rawSend(msg)
    if not (C_ChatInfo and C_ChatInfo.SendAddonMessage) then return false end
    local ok, res = pcall(C_ChatInfo.SendAddonMessage, LDS.PREFIX, msg, "GUILD")
    return ok and res ~= false and not (type(res) == "number" and res ~= 0)
end

local function refill()
    local t = GetTime()
    tokens = math.min(8, tokens + (t - lastFill))
    lastFill = t
end

local function pump()
    refill()
    while #sendQ > 0 and tokens >= 1 and GetTime() >= holdUntil do
        local m = sendQ[1]
        if GetTime() - m.at > 600 then table.remove(sendQ, 1)          -- trop vieux : on abandonne
        elseif rawSend(m.msg) then table.remove(sendQ, 1); tokens = tokens - 1
        else holdUntil = GetTime() + 5; break end                       -- bloqué : on réessaie dans 5 s
    end
    if #sendQ == 0 and pumpTicker then pumpTicker:Cancel(); pumpTicker = nil end
end

local function enqueue(msg, kind)
    if REPLACE[kind] then
        for i = #sendQ, 1, -1 do if sendQ[i].kind == kind then table.remove(sendQ, i) end end
    end
    local pr = PRIORITY[kind] or 3
    local pos = #sendQ + 1
    for i = 1, #sendQ do if sendQ[i].pr > pr then pos = i; break end end
    table.insert(sendQ, pos, { msg = msg, kind = kind, pr = pr, at = GetTime() })
    while #sendQ > 80 do table.remove(sendQ) end
    if not pumpTicker and C_Timer and C_Timer.NewTicker then pumpTicker = C_Timer.NewTicker(.25, pump) end
end

-- Renvoie true si le message est parti tout de suite, "queued" s'il attend son tour, false si impossible.
function LDS:Send(...)
    if not LDS:IsMember() then return false end
    local parts = { ... }
    for i = 1, #parts do parts[i] = clean(parts[i]) end
    local msg = table.concat(parts, LDS.SEP)
    if #msg > 250 then msg = LDS.Utf8Sub(msg, 250) end
    if not (C_ChatInfo and C_ChatInfo.SendAddonMessage) then return false end
    refill()
    if #sendQ == 0 and tokens >= 1 and GetTime() >= holdUntil then
        if rawSend(msg) then tokens = tokens - 1; return true end
        holdUntil = GetTime() + 5
    end
    enqueue(msg, parts[1])
    return "queued"
end

function LDS:SendQueueSize() return #sendQ end

------------------------------------------------------------------------
-- Alertes PvP
------------------------------------------------------------------------
local lastAlert = 0

function LDS:Position()
    local zone = (GetZoneText and GetZoneText()) or (GetRealZoneText and GetRealZoneText()) or "?"
    local sub = (GetSubZoneText and GetSubZoneText()) or ""
    local exact = (GetMinimapZoneText and GetMinimapZoneText()) or ""
    local x, y = "", ""
    local mapID = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
    if mapID and C_Map.GetPlayerMapPosition then
        local ok, pos = pcall(C_Map.GetPlayerMapPosition, mapID, "player")
        if ok and pos then
            local okXY, px, py = pcall(pos.GetXY, pos)
            if not okXY then px, py = nil, nil end
            if px and py then x, y = string.format("%.1f", px * 100), string.format("%.1f", py * 100) end
        end
    end
    return zone, sub, x, y, mapID, exact
end

-- Mise en forme lisible d'un lieu d'alerte :
--   lieu exact (ex. « Rog'mar »), puis « sous-zone · zone · continent », puis les coordonnées.
local function mapName(id)
    if not (id and C_Map and C_Map.GetMapInfo) then return nil end
    local ok, info = pcall(C_Map.GetMapInfo, id)
    return ok and info or nil
end

function LDS:Place(a)
    local zone, sub, exact = a.zone or "", a.sub or "", a.exact or ""
    local main = (exact ~= "" and exact) or (sub ~= "" and sub) or (zone ~= "" and zone) or "Lieu inconnu"
    local parts, seen = {}, { [main] = true }
    local function add(v) if v and v ~= "" and not seen[v] then seen[v] = true; table.insert(parts, v) end end
    add(sub); add(zone)
    local info = mapName(tonumber(a.mapID))
    if info then
        add(info.name)
        local parent = info.parentMapID and mapName(info.parentMapID)
        if parent and parent.name then add(parent.name) end
    end
    local coords = ""
    local x, y = tonumber(a.x), tonumber(a.y)
    if x and y then coords = (string.format("%.1f · %.1f", x, y):gsub("%.(%d)", ",%1")) end
    return main, table.concat(parts, " · "), coords
end

function LDS:SendAlert(note)
    if not IsInGuild() or not LDS:IsMember() then return LDS:Print("Réservé aux membres de la guilde Lien du Sang.") end
    local t = GetTime()
    if t - lastAlert < ALERT_COOLDOWN then
        return LDS:Print(string.format("Attends encore %d s avant une nouvelle alerte.", ALERT_COOLDOWN - (t - lastAlert)))
    end
    local zone, sub, x, y, mapID, exact = LDS:Position()
    note = strtrim(note or "")
    local sent = LDS:Send("ALERT", zone, sub, x, y, mapID or "", note, exact)
    if sent then
        lastAlert = t
        local main, area = LDS:Place({ zone = zone, sub = sub, exact = exact, mapID = mapID })
        LDS:Print("|cffff4040" .. (sent == true and "Alerte envoyée à la guilde :" or "Alerte prête, elle part dès que le jeu le permet :") .. "|r "
            .. main .. (area ~= "" and (" (" .. area .. ")") or ""))
        LDS:Log("alert", { from = LDS:Me(), zone = zone, sub = sub, exact = exact, x = x, y = y, note = note })
    else
        LDS:Print("Impossible d'envoyer l'alerte ici (communications d'addon bloquées).")
    end
end

-- Clic droit sur le bouton de la minicarte : on demande confirmation avant de prévenir toute la guilde.
function LDS:ConfirmAlert()
    if not (StaticPopupDialogs and StaticPopup_Show) then return LDS:SendAlert("") end
    StaticPopupDialogs["LDS_ALERT_CONFIRM"] = StaticPopupDialogs["LDS_ALERT_CONFIRM"] or {
        text = "Prévenir toute la guilde connectée que tu es attaqué ici ?", button1 = "Prévenir la guilde", button2 = "Annuler",
        timeout = 15, whileDead = true, hideOnEscape = true, OnAccept = function() LDS:SendAlert("") end,
    }
    pcall(StaticPopup_Show, "LDS_ALERT_CONFIRM")
end

-- Vrai si les alertes intrusives (pop-up, son, centre de l'écran) doivent se taire maintenant.
function LDS:AlertsQuiet()
    local A = LDS_DB.settings.alerts
    if A.quietCombat and InCombatLockdown and InCombatLockdown() then return true end
    if A.quietInstance and IsInInstance then
        local inInst, kind = IsInInstance()
        if inInst and kind ~= "none" then return true end
    end
    return false
end

local function onAlert(sender, zone, sub, x, y, mapID, note, exact)
    local a = { from = sender, zone = zone, sub = sub, exact = exact or "", x = x, y = y, mapID = tonumber(mapID), note = note, t = now() }
    -- Toujours enregistré (historique + pont Discord), même si l'utilisateur coupe les alertes.
    table.insert(LDS_DB.alerts, 1, a)
    LDS:Log("alert", { from = sender, zone = zone, sub = sub, exact = exact or "", x = x, y = y, note = note })
    while #LDS_DB.alerts > 20 do table.remove(LDS_DB.alerts) end
    if LDS.Refresh then LDS:Refresh() end

    local A = LDS_DB.settings.alerts
    if not A.enabled then return end
    local main, area, coords = LDS:Place(a)
    local where = main .. (area ~= "" and (" (" .. area .. ")") or "") .. (coords ~= "" and (" " .. coords) or "")
    local text = short(sender) .. " est attaqué à " .. where
    if A.chat then LDS:Print("|cffff4040" .. text .. "|r" .. (note ~= "" and (" — " .. note) or "")) end
    if LDS:AlertsQuiet() then return end
    if A.center and RaidNotice_AddMessage and RaidWarningFrame then
        RaidNotice_AddMessage(RaidWarningFrame, "|c" .. LDS.HEX .. "LDS|r : " .. text, ChatTypeInfo["RAID_WARNING"])
    end
    if A.sound then PlaySound(SOUNDKIT.RAID_WARNING, "Master") end
    if A.popup and LDS.ShowAlertPopup then LDS:ShowAlertPopup(a) end
end

function LDS:OnMyWay(alert)
    if LDS.Count then LDS:Count("renfort") end
    if LDS:Send("OMW", alert.from) then
        LDS:Print("Tu as prévenu " .. short(alert.from) .. " que tu arrives.")
    end
    -- Place un point sur la carte si possible.
    local x, y = tonumber(alert.x), tonumber(alert.y)
    if alert.mapID and x and y and C_Map and C_Map.CanSetUserWaypointOnMap and C_Map.SetUserWaypoint
        and UiMapPoint and UiMapPoint.CreateFromCoordinates then
        local okCan, can = pcall(C_Map.CanSetUserWaypointOnMap, alert.mapID)
        if okCan and can then
            local okP, point = pcall(UiMapPoint.CreateFromCoordinates, alert.mapID, x / 100, y / 100)
            if okP and point then
                pcall(C_Map.SetUserWaypoint, point)
                if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then pcall(C_SuperTrack.SetSuperTrackedUserWaypoint, true) end
            end
        end
    end
end

function LDS:ShowOnMap(alert)
    local x, y, id = tonumber(alert.x), tonumber(alert.y), tonumber(alert.mapID)
    if id and x and y and C_Map and C_Map.SetUserWaypoint and UiMapPoint and UiMapPoint.CreateFromCoordinates then
        local okP, point = pcall(UiMapPoint.CreateFromCoordinates, id, x / 100, y / 100)
        if okP and point then pcall(C_Map.SetUserWaypoint, point) end
    end
    if InCombatLockdown and InCombatLockdown() then
        return LDS:Print("Carte indisponible en combat : le point a été placé, ouvre la carte après le combat.")
    end
    if OpenWorldMap and id then
        if not pcall(OpenWorldMap, id) then pcall(ToggleWorldMap) end
    elseif ToggleWorldMap then pcall(ToggleWorldMap) end
end

------------------------------------------------------------------------
-- Sorties de guilde
------------------------------------------------------------------------
-- Rôles pour les sorties avec un nombre de places (donjons, raids).
LDS.ROLES = { { id = "tank", name = "Tank", plural = "tanks" }, { id = "heal", name = "Soin", plural = "soins" }, { id = "dps", name = "Dégâts", plural = "dégâts" } }
local COMPO = { [5] = { tank = 1, heal = 1, dps = 3 }, [10] = { tank = 2, heal = 3, dps = 5 },
                [20] = { tank = 2, heal = 5, dps = 13 }, [40] = { tank = 4, heal = 10, dps = 26 } }

-- Inscrits, places, rôles pris et rôles qui manquent d'une sortie.
function LDS:EventNeeds(e)
    local n, got = 0, { tank = 0, heal = 0, dps = 0 }
    for _, v in pairs(e.signups or {}) do
        if v then n = n + 1; if got[v] then got[v] = got[v] + 1 end end
    end
    local places = tonumber(e.places)
    if not places or places <= 0 then return n, nil, got, nil end
    local want = COMPO[places] or { tank = math.max(1, math.floor(places / 10 + .5)), heal = math.max(1, math.floor(places / 4 + .5)) }
    want.dps = want.dps or math.max(0, places - want.tank - want.heal)
    local missing = { tank = math.max(0, want.tank - got.tank), heal = math.max(0, want.heal - got.heal), dps = math.max(0, want.dps - got.dps) }
    return n, places, got, missing
end

function LDS:CreateEvent(etype, title, place, when, places)
    local id = now() .. "-" .. math.random(100, 999)
    local e = { id = id, time = when, type = etype, title = clean(title), place = clean(place), author = LDS:Me(), signups = {}, places = tonumber(places) }
    e.signups[LDS:Me()] = true
    LDS_DB.events[id] = e
    if LDS.Count then LDS:Count("org") end
    LDS:BroadcastEvent(e)
    LDS:Send("SIGN", id, LDS:Me(), "1")
    LDS:Log("event", { id = "evt-" .. id, title = e.title, place = e.place, type = e.type, when = e.time, author = e.author })
    LDS:Print("Sortie publiée : " .. e.title)
    if LDS.Refresh then LDS:Refresh() end
    return e
end

function LDS:BroadcastEvent(e)
    LDS:Send("EVT", e.id, e.time, e.type, e.title, e.place, e.author, e.places or "")
end

function LDS:DeleteEvent(id)
    local e = LDS_DB.events[id]
    if not e then return end
    if not LDS:IsMe(e.author) and not LDS:CanModerate() then
        return LDS:Print("Seul l'auteur ou un officier peut supprimer cette sortie.")
    end
    LDS_DB.events[id] = nil
    LDS:Send("EVTDEL", id)
    if LDS.Refresh then LDS:Refresh() end
end

function LDS:ToggleSignup(id, role)
    local e = LDS_DB.events[id]
    if not e then return end
    local me = LDS:Me()
    local on = not e.signups[me]
    if on and e.places then
        local n, places = LDS:EventNeeds(e)
        if places and n >= places then return LDS:Print("Cette sortie est complète.") end
    end
    e.signups[me] = on and (role or true) or nil
    LDS:Send("SIGN", id, me, on and "1" or "0", on and role or "")
    if LDS.Count then LDS:Count("sign", on and 1 or -1) end
    if on then LDS:Log("signup", { event = e.title, who = me }) end
    if LDS.Refresh then LDS:Refresh() end
end

function LDS:PruneEvents()
    local limit = now() - 6 * 3600
    for id, e in pairs(LDS_DB.events) do
        if (tonumber(e.time) or 0) < limit then LDS_DB.events[id] = nil end
    end
end

------------------------------------------------------------------------
-- Réception
------------------------------------------------------------------------
local handlers = {}
LDS.handlers = handlers

handlers.ALERT = function(sender, zone, sub, x, y, mapID, note, exact)
    if LDS:IsMe(sender) then return end
    onAlert(sender, zone or "?", sub or "", x or "", y or "", mapID or "", note or "", exact or "")
end

handlers.OMW = function(sender, target)
    if LDS:IsMe(target) then
        LDS:Print("|cff40ff40" .. short(sender) .. " arrive en renfort !|r")
        if LDS_DB.settings.alerts.sound then PlaySound(SOUNDKIT.READY_CHECK, "Master") end
    end
end

handlers.EVT = function(sender, id, t, etype, title, place, author, places)
    if not id or id == "" or not title or title == "" then return end
    t = LDS.Num(t, now() - 2 * 86400, now() + 400 * 86400)
    if not t then return end
    places = LDS.Num(places, 1, 40)
    etype = (etype == "PvE" or etype == "Camp") and etype or "PvP"   -- « Camp » : campement de guilde (WoW Forever)
    LDS:HeardEvent(id)
    local e = LDS_DB.events[id]
    if e then e.places = places or e.places end
    if not e then
        LDS_DB.events[id] = { id = id, time = t, type = etype, title = title, place = place or "", author = (author and author ~= "") and author or sender, signups = {}, places = places }
        LDS:Log("event", { id = "evt-" .. id, title = title, place = place, type = etype, when = t, author = author })
        if not LDS:IsMe(sender) and LDS_DB.settings.alerts.events then LDS:Print("Nouvelle sortie : |c" .. LDS.HEX .. title .. "|r (" .. (place or "") .. ")") end
    end
    if LDS.Refresh then LDS:Refresh() end
end

handlers.EVTDEL = function(sender, id)
    if id and LDS_DB.events[id] then LDS_DB.events[id] = nil; if LDS.Refresh then LDS:Refresh() end end
end

handlers.SIGN = function(sender, id, who, on, role)
    local e = id and LDS_DB.events[id]
    if not e or not who or who == "" then return end
    if on == "1" then
        e.signups[who] = (role == "tank" or role == "heal" or role == "dps") and role or true
    else
        e.signups[who] = nil
    end
    if LDS.Refresh then LDS:Refresh() end
end

-- À la connexion d'un membre, on lui renvoie les sorties à venir. L'organisateur répond vite ; les autres
-- répondent plus tard, et seulement pour les sorties que personne n'a renvoyées entre-temps (auteur hors ligne).
local syncHeard = {}
handlers.SYNC = function(sender)
    if LDS:IsMe(sender) then return end
    local asked = GetTime()
    for _, e in pairs(LDS_DB.events) do
        if (tonumber(e.time) or 0) > now() - 3 * 3600 then
            local mine = LDS:IsMe(e.author)
            C_Timer.After(mine and math.random(1, 4) or math.random(8, 20), function()
                if not mine and (syncHeard[e.id] or 0) >= asked then return end
                if not LDS_DB.events[e.id] then return end
                LDS:BroadcastEvent(e)
                for who, v in pairs(e.signups) do LDS:Send("SIGN", e.id, who, "1", type(v) == "string" and v or "") end
            end)
        end
    end
end
function LDS:HeardEvent(id) syncHeard[id] = GetTime() end

handlers.ST = function(sender, ...)
    -- 13e champ : identité de l'expéditeur. Si c'est la nôtre, c'est l'écho de notre message.
    if LDS:IsMyToken((select(13, ...))) then LDS:LearnAlias(sender); return end
    if not LDS:IsMe(sender) then
        local v = { ... }
        LDS:NoteUser(sender, v[14])   -- 14e champ (1.4.6) : version de l'addon
        -- 15e champ (1.5.0) : heure de la mesure.
        if LDS:OnStats(sender, v[1], v[2], v[3], v[4], v[5], v[6], v[7], v[8], v[9], v[10], v[11], v[12], v[15], v[14]) then
            LDS:HeardStats(sender)
        end
    end
end

-- Stats d'un absent relayées par un autre membre (1.5.0).
handlers.RST = function(sender, who, ...)
    if LDS:IsMe(sender) or not who or who == "" or LDS:IsMe(who) then return end
    local v = { ... }
    if LDS:OnStats(who, v[1], v[2], v[3], v[4], v[5], v[6], v[7], v[8], v[9], v[10], v[11], v[12], v[13], v[14]) then
        LDS:HeardStats(who)
    end
end

-- Demande de stats : chacun répond avec les siennes, légèrement décalé pour ne pas répondre
-- tous à la même seconde. « 1 » = connexion : on relaie aussi les stats des absents.
handlers.STREQ = function(sender, full)
    if LDS:IsMe(sender) then return end
    LDS:QueueShare(1 + math.random() * 2)
    if full == "1" then
        LDS:ScheduleRelay(sender)
        if LDS.RelayExtras then LDS:RelayExtras() end
        if LDS.ResendDispo then LDS:ResendDispo() end
    end
end

handlers.MSG = function(sender, text, id) LDS:OnMessage(sender, text, id) end
handlers.EXP = function(sender, kind, value, text) LDS:OnExploit(sender, kind, value, text) end

handlers.HELLO = function(sender, version, who)
    if LDS:IsMyToken(who) then LDS:LearnAlias(sender); return end
    LDS:NoteUser(sender, version)
end

-- Membres qui ont l'addon : vus pendant cette session (avec leur version) ou présents au classement
-- depuis moins de 30 jours.
function LDS:NoteUser(sender, version)
    if not sender or sender == "" then return end
    LDS.users = LDS.users or {}
    local k = LDS:Key(sender)
    local cur = LDS.users[k]
    LDS.users[k] = (version and version ~= "" and version) or cur or true
    if LDS.CheckVersion then LDS:CheckVersion(version) end
    if not cur and LDS.Refresh then LDS:Refresh() end
end

function LDS:HasAddon(full)
    if not full or full == "" then return false end
    if LDS:IsMe(full) then return true, LDS.VERSION end
    local k = LDS:Key(full)
    local u = LDS.users and LDS.users[k]
    if u then return true, type(u) == "string" and u or nil end
    local s = LDS_DB.board and LDS_DB.board[k]
    if s and (now() - (tonumber(s.t) or 0)) < 30 * 86400 then return true, s.v end
    return false
end

------------------------------------------------------------------------
-- Roster (instantané pour le pont Discord / le site)
------------------------------------------------------------------------
function LDS:SnapshotRosterIfDirty()
    if LDS.rosterDirty or not LDS_DB.roster then LDS:SnapshotRoster() end
end

function LDS:SnapshotRoster()
    if not IsInGuild() then return end
    LDS.rosterDirty = false
    local list, online = {}, 0
    for i = 1, GetNumGuildMembers() do
        local name, rank, rankIndex, level, class, zone, _, _, isOnline, _, classFile = GetGuildRosterInfo(i)
        -- Valeurs « secrètes » (instance, combat) : on ne les garde pas, et on ne les teste surtout pas.
        local function pub(v) if isSecret(v) then return nil end return v end
        rank, rankIndex, level, class, zone, isOnline, classFile = pub(rank), pub(rankIndex), pub(level), pub(class), pub(zone), pub(isOnline), pub(classFile)
        if name and not isSecret(name) then
            if isOnline then online = online + 1 end
            -- Temps depuis la dernière connexion, en heures (membres hors ligne).
            local away
            if not isOnline and GetGuildRosterLastOnline then
                local ok, y, mo, d, h = pcall(GetGuildRosterLastOnline, i)
                if ok and (y or mo or d or h) then away = (((tonumber(y) or 0) * 12 + (tonumber(mo) or 0)) * 30 + (tonumber(d) or 0)) * 24 + (tonumber(h) or 0) end
            end
            table.insert(list, { name = short(name), full = name, rank = rank, rankIndex = rankIndex, level = level, class = class, classFile = classFile, online = isOnline and true or false, zone = zone, away = away })
        end
    end
    LDS_DB.roster = { guild = (GetGuildInfo("player")), t = now(), total = #list, online = online, members = list }
    if LDS.TrackMembers then LDS:TrackMembers(list) end
end

------------------------------------------------------------------------
-- Événements
------------------------------------------------------------------------
local f = CreateFrame("Frame")
LDS.SafeRegister(f, "ADDON_LOADED", "PLAYER_LOGIN", "CHAT_MSG_ADDON", "GUILD_ROSTER_UPDATE", "PLAYER_LOGOUT", "PLAYER_GUILD_UPDATE")

f:SetScript("OnEvent", function(_, event, ...)
    if event == "ADDON_LOADED" and ... == ADDON then
        LDS_DB = LDS_DB or {}
        -- Ancien réglage (oui/non) de la police gothique, repris avant d'appliquer les valeurs par défaut.
        local old = LDS_DB.settings and LDS_DB.settings.look
        if old and old.titleFont == nil and old.displayFont ~= nil then
            old.titleFont = (old.displayFont == false) and "classique" or "rocker"
        end
        applyDefaults(LDS_DB, DEFAULTS)
        -- Reprise des réglages de la v1.0
        local st = LDS_DB.settings
        if st.sound ~= nil then st.alerts.sound = st.sound; st.sound = nil end
        if st.popup ~= nil then st.alerts.popup = st.popup; st.popup = nil end
        -- Nouvelle apparence par défaut (1.4.0) : appliquée une fois à tous.
        if (LDS_DB.lookVersion or 0) < LDS.LOOK_VERSION then
            local keepMinimap = st.look and st.look.minimapButton
            st.look = CopyTable(DEFAULTS.settings.look)
            if keepMinimap == false then st.look.minimapButton = false end
            LDS_DB.lookVersion = LDS.LOOK_VERSION
        end
        local lk = st.look
        -- 1.6.0 : l'ancien réglage par défaut (fond papier à 80 %) était trop blanc. Ceux qui ne
        -- l'avaient pas changé passent au nouveau, très transparent.
        if not LDS_DB.alpha160 then
            LDS_DB.alpha160 = true
            if lk.transparent and math.abs((lk.transAlpha or 0) - .80) < .001 then lk.transAlpha = DEFAULTS.settings.look.transAlpha end
        end
        if not (LDS.ACCENTS and LDS.ACCENTS[lk.accent]) then lk.accent = "sang" end
        lk.alpha = nil
        lk.displayFont = nil
        if lk.titleFont ~= "rocker" and lk.titleFont ~= "pirata" and lk.titleFont ~= "classique" then lk.titleFont = "rocker" end
        if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then C_ChatInfo.RegisterAddonMessagePrefix(LDS.PREFIX) end

    elseif event == "PLAYER_LOGIN" then
        LDS:MergeDuplicates()
        LDS:CleanLog()
        LDS:PruneEvents()
        requestRoster()
        -- Laisse au jeu le temps de charger la guilde avant de décider quoi que ce soit.
        C_Timer.After(20, function() LDS:CheckMembership() end)
        C_Timer.After(8, function()
            if IsInGuild() and LDS:IsMember() then
                requestRoster()
                LDS:Send("HELLO", LDS.VERSION, LDS:Me())
                LDS:Send("SYNC")
            end
        end)
        -- La grande fenêtre n'est construite qu'à sa première ouverture (chargement plus léger).
        if LDS.BuildShell then
            local ok, err = pcall(LDS.BuildShell, LDS)
            if not ok then LDS:Print("Erreur au chargement de l'addon : " .. tostring(err)) end
        end
        LDS:Print("v" .. LDS.VERSION .. " chargé. |cffffffff/lds|r pour ouvrir, |cffffffff/lds ?|r pour les commandes.")

    elseif event == "CHAT_MSG_ADDON" then
        local prefix, text, channel, sender = ...
        if isSecret(prefix) or isSecret(text) or isSecret(channel) or isSecret(sender) then return end
        if prefix ~= LDS.PREFIX or channel ~= "GUILD" or type(text) ~= "string" or not LDS:IsMember() then return end
        -- L'addon retire les « | » avant d'envoyer : ceux qui arrivent quand même (client modifié)
        -- ne doivent pas injecter de couleurs, de liens ou d'images dans la discussion.
        if text:find("|", 1, true) then text = text:gsub("|", "/") end
        local parts = { strsplit(LDS.SEP, text) }
        local cmd = table.remove(parts, 1)
        local h = handlers[cmd]
        if h then
            local ok, err = pcall(h, sender, unpack(parts))
            if not ok and LDS.debug then LDS:Print("Message " .. tostring(cmd) .. " ignoré : " .. tostring(err)) end
        end

    elseif event == "PLAYER_GUILD_UPDATE" then
        if IsInGuild() and GetGuildInfo("player") then LDS.guildReady = true end
        if LDS.Refresh then LDS:Refresh() end

    elseif event == "GUILD_ROSTER_UPDATE" then
        if IsInGuild() and GetGuildInfo("player") then LDS.guildReady = true end
        if not IsInGuild() or not LDS:IsMember() then return end
        -- Le jeu envoie cet événement très souvent : on ne relit la liste que si la fenêtre
        -- est ouverte, au plus une fois toutes les 2 secondes. Sinon, elle est relue à l'ouverture.
        LDS.rosterDirty = true
        if LDS:WindowShown() and not LDS.rosterPending then
            LDS.rosterPending = true
            C_Timer.After(2, function()
                LDS.rosterPending = false
                LDS:SnapshotRosterIfDirty()
                if LDS.Refresh then LDS:Refresh() end
            end)
        end

    elseif event == "PLAYER_LOGOUT" then
        if IsInGuild() and LDS:IsMember() then LDS:SnapshotRoster() end
        LDS:PruneEvents()
    end
end)

------------------------------------------------------------------------
-- Commandes
------------------------------------------------------------------------
SLASH_LDS1, SLASH_LDS2 = "/lds", "/liendusang"
SlashCmdList.LDS = function(input)
    local cmd, rest = (input or ""):match("^(%S*)%s*(.-)$")
    cmd = (cmd or ""):lower()
    if not LDS:IsMember() then
        LDS:Print("Cet addon est réservé aux membres de la guilde Lien du Sang. Pour nous rejoindre : |cffffffff" .. LDS.DISCORD .. "|r")
        if LDS.OpenTab then LDS:OpenTab("gate") end
        return
    end
    if cmd == "alerte" or cmd == "sos" then
        LDS:SendAlert(rest)
    elseif cmd == "aide" or cmd == "help" or cmd == "?" or cmd == "commandes" then
        LDS:Print("/lds — ouvrir · /lds alerte [note] — appeler la guilde à l'aide · /lds msg [texte] — message guilde + Discord · /lds dispo — chercher du monde · /lds metiers [objet] — demandes de craft · /lds classement · /lds recrute · /lds honneur · /lds objectif · /lds duel · /lds inviter · /lds fleche · /lds alertes [on|off] · /lds son · /lds transparent · /lds options · /lds discord · /lds site · /lds sync")
        LDS:Print("Aide complète : " .. LDS.SITE .. "aide/")
    elseif cmd == "discord" then
        if LDS.ShowCopy then LDS:ShowCopy("Discord de la guilde", LDS.DISCORD) end
    elseif cmd == "site" then
        if LDS.ShowCopy then LDS:ShowCopy("Site de la guilde", LDS.SITE) end
    elseif cmd == "msg" or cmd == "message" then
        LDS:SendGuildMessage(rest, true, true)
    elseif cmd == "classement" or cmd == "top" then
        if LDS.OpenTab then LDS:OpenTab("rank") end
    elseif cmd == "son" then
        local A = LDS_DB.settings.alerts
        A.sound = not A.sound
        LDS:Print("Son des alertes : " .. (A.sound and "activé" or "coupé"))
        if LDS.Repaint then LDS:Repaint() end
    elseif cmd == "alertes" then
        local A = LDS_DB.settings.alerts
        if rest == "on" then A.enabled = true elseif rest == "off" then A.enabled = false else A.enabled = not A.enabled end
        LDS:Print("Alertes de la guilde : " .. (A.enabled and "activées" or "désactivées"))
        if LDS.Repaint then LDS:Repaint() end
    elseif cmd == "transparent" then
        local lk = LDS_DB.settings.look
        lk.transparent = not lk.transparent
        LDS:Print("Mode transparent : " .. (lk.transparent and "activé" or "désactivé"))
        if LDS.Repaint then LDS:Repaint() end
    elseif cmd == "options" or cmd == "apparence" then
        if LDS.OpenTab then LDS:OpenTab("look") end
    elseif cmd == "perf" then
        -- Mémoire utilisée par l'addon (pour vérifier qu'il reste léger).
        local kb
        if UpdateAddOnMemoryUsage and GetAddOnMemoryUsage then
            pcall(UpdateAddOnMemoryUsage)
            local ok, v = pcall(GetAddOnMemoryUsage, ADDON); if ok then kb = v end
        end
        local n = 0; for _ in pairs(LDS_DB.board or {}) do n = n + 1 end
        LDS:Print(string.format("Mémoire : %s · %d joueurs au classement · %d lignes de journal · fenêtre %s.",
            kb and string.format("%.0f Ko", kb) or "inconnue", n, #(LDS_DB.log or {}), LDS:WindowShown() and "ouverte" or "fermée"))
    elseif cmd == "debug" then
        LDS.debug = not LDS.debug
        LDS:Print("Mode diagnostic : " .. (LDS.debug and "activé" or "désactivé") .. " · guilde : " .. tostring(GetGuildInfo("player")) .. " · membre : " .. tostring(LDS:IsMember()))
        LDS:Print("Personnage : " .. LDS:Me() .. " · vu par la guilde : " .. LDS:MyDisplay())
    elseif cmd == "objectif" or cmd == "but" then
        LDS:GoalCommand(rest)
    elseif cmd == "duel" or cmd == "defi" or cmd == "défi" then
        LDS:DuelCommand(rest)
    elseif cmd == "dispo" then
        if LDS.DispoCommand then LDS:DispoCommand(rest) end
    elseif cmd == "atelier" or cmd == "craft" or cmd == "metiers" or cmd == "métiers" or cmd == "metier" or cmd == "métier" then
        if LDS.AtelierCommand then LDS:AtelierCommand(rest) end
    elseif cmd == "recrute" or cmd == "recrutement" or cmd == "recruter" then
        if LDS.OpenTab then LDS:OpenTab("recruit") end
    elseif cmd == "inviter" then
        -- Invite les inscrits de la prochaine sortie qu'on organise.
        local best
        for _, e in pairs(LDS_DB.events or {}) do
            if (LDS:IsMe(e.author) or LDS:CanModerate()) and (tonumber(e.time) or 0) > time() - 3 * 3600 and (not best or e.time < best.time) then best = e end
        end
        if best then LDS:InviteSignups(best.id) else LDS:Print("Aucune sortie à venir que tu organises.") end
    elseif cmd == "fleche" or cmd == "flèche" then
        -- Flèche vers la dernière alerte reçue (ou arrêt de la flèche : /lds fleche stop).
        if rest == "stop" then if LDS.StopArrow then LDS:StopArrow() end
        else
            local a = LDS_DB.alerts and LDS_DB.alerts[1]
            if a and LDS.StartArrow then LDS:StartArrow(a) else LDS:Print("Aucune alerte reçue pour l'instant.") end
        end
    elseif cmd == "honneur" or cmd == "bilan" then
        LDS:ShowRecap(true)
        if LDS.OpenHonor then LDS:OpenHonor() end
    elseif cmd == "sync" then
        LDS:Send("SYNC"); LDS:Print("Synchronisation des sorties demandée.")
    else
        if LDS.Toggle then LDS:Toggle() end
    end
end

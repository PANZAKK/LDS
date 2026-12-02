-- Lien du Sang <LDS> — cœur de l'addon
-- Alertes PvP, sorties de guilde synchronisées, journal pour le pont Discord.

local ADDON, LDS = ...
_G.LDS = LDS

LDS.VERSION  = "1.3.2"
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

function LDS:Me()
    local n, r = UnitFullName("player")
    r = r or GetNormalizedRealmName() or ""
    return n .. (r ~= "" and ("-" .. r) or "")
end

function LDS:Log(kind, data)
    local log = LDS_DB.log
    if data.id then for _, d in ipairs(log) do if d.id == data.id then return end end end
    data.kind, data.t, data.id = kind, now(), (data.id or (now() .. "-" .. math.random(1000, 9999)))
    table.insert(log, data)
    while #log > MAX_LOG do table.remove(log, 1) end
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

-- true si le personnage est dans la guilde LDS. Juste après la connexion, le jeu
-- peut ne pas encore connaître le nom de la guilde : on ne bloque pas dans ce cas.
function LDS:IsMember()
    if not IsInGuild() then return false end
    local name = GetGuildInfo("player")
    if not name then return true end
    local n = norm(name)
    if n == "lds" or n:find("liendusang", 1, true) then return true end
    for _, g in ipairs(LDS.GUILD_NAMES) do
        if n == norm(g) then return true end
    end
    return false
end

function LDS:CheckMembership()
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
        },
        look = {
            theme = "papier",    -- "papier" ou "nuit"
            accent = "sang",     -- "sang", "ecarlate" ou "bordeaux"
            displayFont = true,  -- titres en police gothique (New Rocker)
            scale = 1,
            transparent = false, -- voir le jeu derrière la fenêtre
            transAlpha = .35,    -- opacité du fond en mode transparent
            minimapButton = true,
            lock = false,
            anim = true,
        },
    },
}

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
function LDS:Send(...)
    if not LDS:IsMember() then return false end
    local parts = { ... }
    for i = 1, #parts do parts[i] = clean(parts[i]) end
    local msg = table.concat(parts, LDS.SEP)
    if #msg > 250 then msg = msg:sub(1, 250) end
    local ok, res = pcall(C_ChatInfo.SendAddonMessage, LDS.PREFIX, msg, "GUILD")
    -- Les communications d'addon peuvent être bloquées dans certaines instances.
    if not ok or res == false or (type(res) == "number" and res ~= 0) then
        return false
    end
    return true
end

------------------------------------------------------------------------
-- Alertes PvP
------------------------------------------------------------------------
local lastAlert = 0

function LDS:Position()
    local zone, sub = GetZoneText() or "?", GetSubZoneText() or ""
    local x, y = "", ""
    local mapID = C_Map.GetBestMapForUnit("player")
    if mapID then
        local ok, pos = pcall(C_Map.GetPlayerMapPosition, mapID, "player")
        if ok and pos then
            local px, py = pos:GetXY()
            if px and py then x, y = string.format("%.1f", px * 100), string.format("%.1f", py * 100) end
        end
    end
    return zone, sub, x, y, mapID
end

function LDS:SendAlert(note)
    if not IsInGuild() then return LDS:Print("Tu dois être dans une guilde.") end
    local t = GetTime()
    if t - lastAlert < ALERT_COOLDOWN then
        return LDS:Print(string.format("Attends encore %d s avant une nouvelle alerte.", ALERT_COOLDOWN - (t - lastAlert)))
    end
    local zone, sub, x, y, mapID = LDS:Position()
    if LDS:Send("ALERT", zone, sub, x, y, mapID or "", note or "") then
        lastAlert = t
        LDS:Print("|cffff4040Alerte envoyée à la guilde :|r " .. zone .. (sub ~= "" and (" · " .. sub) or ""))
        LDS:Log("alert", { from = LDS:Me(), zone = zone, sub = sub, x = x, y = y, note = note or "" })
    else
        LDS:Print("Impossible d'envoyer l'alerte ici (communications d'addon bloquées).")
    end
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

local function onAlert(sender, zone, sub, x, y, mapID, note)
    local a = { from = sender, zone = zone, sub = sub, x = x, y = y, mapID = tonumber(mapID), note = note, t = now() }
    -- Toujours enregistré (historique + pont Discord), même si l'utilisateur coupe les alertes.
    table.insert(LDS_DB.alerts, 1, a)
    LDS:Log("alert", { from = sender, zone = zone, sub = sub, x = x, y = y, note = note })
    while #LDS_DB.alerts > 20 do table.remove(LDS_DB.alerts) end
    if LDS.Refresh then LDS:Refresh() end

    local A = LDS_DB.settings.alerts
    if not A.enabled then return end
    local where = zone .. (sub ~= "" and (" · " .. sub) or "") .. (x ~= "" and (" (" .. x .. ", " .. y .. ")") or "")
    local text = short(sender) .. " est attaqué : " .. where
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
    if alert.mapID and alert.x ~= "" and C_Map.CanSetUserWaypointOnMap and C_Map.CanSetUserWaypointOnMap(alert.mapID) then
        local p = UiMapPoint.CreateFromCoordinates(alert.mapID, tonumber(alert.x) / 100, tonumber(alert.y) / 100)
        pcall(C_Map.SetUserWaypoint, p)
        if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then pcall(C_SuperTrack.SetSuperTrackedUserWaypoint, true) end
    end
end

------------------------------------------------------------------------
-- Sorties de guilde
------------------------------------------------------------------------
function LDS:CreateEvent(etype, title, place, when)
    local id = now() .. "-" .. math.random(100, 999)
    local e = { id = id, time = when, type = etype, title = clean(title), place = clean(place), author = LDS:Me(), signups = {} }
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
    LDS:Send("EVT", e.id, e.time, e.type, e.title, e.place, e.author)
end

function LDS:DeleteEvent(id)
    local e = LDS_DB.events[id]
    if not e then return end
    if e.author ~= LDS:Me() and not CanGuildRemove() then
        return LDS:Print("Seul l'auteur ou un officier peut supprimer cette sortie.")
    end
    LDS_DB.events[id] = nil
    LDS:Send("EVTDEL", id)
    if LDS.Refresh then LDS:Refresh() end
end

function LDS:ToggleSignup(id)
    local e = LDS_DB.events[id]
    if not e then return end
    local me = LDS:Me()
    local on = not e.signups[me]
    e.signups[me] = on or nil
    LDS:Send("SIGN", id, me, on and "1" or "0")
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

handlers.ALERT = function(sender, zone, sub, x, y, mapID, note)
    if sender == LDS:Me() then return end
    onAlert(sender, zone or "?", sub or "", x or "", y or "", mapID or "", note or "")
end

handlers.OMW = function(sender, target)
    if target == LDS:Me() then
        LDS:Print("|cff40ff40" .. short(sender) .. " arrive en renfort !|r")
        if LDS_DB.settings.alerts.sound then PlaySound(SOUNDKIT.READY_CHECK, "Master") end
    end
end

handlers.EVT = function(sender, id, t, etype, title, place, author)
    if not id or not title then return end
    local e = LDS_DB.events[id]
    if not e then
        LDS_DB.events[id] = { id = id, time = tonumber(t) or 0, type = etype, title = title, place = place, author = author, signups = {} }
        LDS:Log("event", { id = "evt-" .. id, title = title, place = place, type = etype, when = tonumber(t) or 0, author = author })
        if sender ~= LDS:Me() and LDS_DB.settings.alerts.events then LDS:Print("Nouvelle sortie : |c" .. LDS.HEX .. title .. "|r (" .. (place or "") .. ")") end
    end
    if LDS.Refresh then LDS:Refresh() end
end

handlers.EVTDEL = function(sender, id)
    if LDS_DB.events[id] then LDS_DB.events[id] = nil; if LDS.Refresh then LDS:Refresh() end end
end

handlers.SIGN = function(sender, id, who, on)
    local e = LDS_DB.events[id]
    if e then e.signups[who] = (on == "1") or nil; if LDS.Refresh then LDS:Refresh() end end
end

handlers.SYNC = function(sender)
    if sender == LDS:Me() then return end
    -- Chacun renvoie uniquement ses propres sorties pour limiter le trafic.
    C_Timer.After(math.random(1, 6), function()
        for _, e in pairs(LDS_DB.events) do
            if e.author == LDS:Me() then
                LDS:BroadcastEvent(e)
                for who in pairs(e.signups) do LDS:Send("SIGN", e.id, who, "1") end
            end
        end
    end)
end

handlers.ST = function(sender, ...)
    if sender ~= LDS:Me() then LDS:OnStats(sender, ...) end
end

handlers.STREQ = function(sender)
    if sender == LDS:Me() then return end
    C_Timer.After(math.random(2, 12), function() LDS:ShareStats() end)
end

handlers.MSG = function(sender, text) LDS:OnMessage(sender, text) end
handlers.EXP = function(sender, kind, value, text) LDS:OnExploit(sender, kind, value, text) end

handlers.HELLO = function(sender, version)
    LDS.members = LDS.members or {}
    LDS.members[sender] = version
end

------------------------------------------------------------------------
-- Roster (instantané pour le pont Discord / le site)
------------------------------------------------------------------------
function LDS:SnapshotRoster()
    if not IsInGuild() then return end
    local list, online = {}, 0
    for i = 1, GetNumGuildMembers() do
        local name, rank, rankIndex, level, class, zone, _, _, isOnline, _, classFile = GetGuildRosterInfo(i)
        if name then
            if isOnline then online = online + 1 end
            table.insert(list, { name = short(name), rank = rank, rankIndex = rankIndex, level = level, class = class, classFile = classFile, online = isOnline and true or false, zone = zone })
        end
    end
    LDS_DB.roster = { guild = (GetGuildInfo("player")), t = now(), total = #list, online = online, members = list }
end

------------------------------------------------------------------------
-- Événements
------------------------------------------------------------------------
local f = CreateFrame("Frame")
f:RegisterEvent("ADDON_LOADED")
f:RegisterEvent("PLAYER_LOGIN")
f:RegisterEvent("CHAT_MSG_ADDON")
f:RegisterEvent("GUILD_ROSTER_UPDATE")
f:RegisterEvent("PLAYER_LOGOUT")
f:RegisterEvent("PLAYER_GUILD_UPDATE")

f:SetScript("OnEvent", function(_, event, ...)
    if event == "ADDON_LOADED" and ... == ADDON then
        LDS_DB = LDS_DB or {}
        applyDefaults(LDS_DB, DEFAULTS)
        -- Reprise des réglages de la v1.0
        local st = LDS_DB.settings
        if st.sound ~= nil then st.alerts.sound = st.sound; st.sound = nil end
        if st.popup ~= nil then st.alerts.popup = st.popup; st.popup = nil end
        local lk = st.look
        if lk.accent ~= "sang" and lk.accent ~= "ecarlate" and lk.accent ~= "bordeaux" then lk.accent = "sang" end
        lk.alpha = nil
        C_ChatInfo.RegisterAddonMessagePrefix(LDS.PREFIX)

    elseif event == "PLAYER_LOGIN" then
        LDS:PruneEvents()
        if LDS.BuildUI then LDS:BuildUI() end
        C_Timer.After(10, function() LDS:CheckMembership() end)
        C_Timer.After(8, function()
            if LDS:IsMember() then
                C_GuildInfo.GuildRoster()
                LDS:Send("HELLO", LDS.VERSION)
                LDS:Send("SYNC")
            end
        end)
        LDS:Print("v" .. LDS.VERSION .. " chargé. |cffffffff/lds|r pour ouvrir, |cffffffff/lds ?|r pour les commandes.")

    elseif event == "CHAT_MSG_ADDON" then
        local prefix, text, channel, sender = ...
        if prefix ~= LDS.PREFIX or channel ~= "GUILD" or not LDS:IsMember() then return end
        local parts = { strsplit(LDS.SEP, text) }
        local cmd = table.remove(parts, 1)
        local h = handlers[cmd]
        if h then h(sender, unpack(parts)) end

    elseif event == "PLAYER_GUILD_UPDATE" then
        if LDS.Refresh then LDS:Refresh() end

    elseif event == "GUILD_ROSTER_UPDATE" then
        if not LDS:IsMember() then return end
        LDS:SnapshotRoster()
        if LDS.Refresh then LDS:Refresh() end

    elseif event == "PLAYER_LOGOUT" then
        LDS:SnapshotRoster()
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
    if cmd == "aide" or cmd == "help" or cmd == "sos" then
        LDS:SendAlert(rest)
    elseif cmd == "discord" then
        if LDS.ShowCopy then LDS:ShowCopy("Discord de la guilde", LDS.DISCORD) end
    elseif cmd == "site" then
        if LDS.ShowCopy then LDS:ShowCopy("Site de la guilde", LDS.SITE) end
    elseif cmd == "msg" or cmd == "message" then
        LDS:SendGuildMessage(rest, true, true)
    elseif cmd == "classement" or cmd == "top" then
        if LDS.Toggle then LDS:Toggle(); LDS:OpenTab("rank") end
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
    elseif cmd == "sync" then
        LDS:Send("SYNC"); LDS:Print("Synchronisation des sorties demandée.")
    elseif cmd == "?" or cmd == "commandes" then
        LDS:Print("/lds — ouvrir · /lds aide [note] — appeler la guilde · /lds msg [texte] — message guilde + Discord · /lds classement · /lds alertes [on|off] · /lds son · /lds transparent · /lds options · /lds discord · /lds site · /lds sync")
    else
        if LDS.Toggle then LDS:Toggle() end
    end
end

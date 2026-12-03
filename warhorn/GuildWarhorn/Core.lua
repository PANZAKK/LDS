-- Guild Warhorn — cœur de l'addon
-- Appels aux armes PvP, sorties de guilde synchronisées et classements, pour n'importe quelle guilde.
-- Tout passe par le canal d'addon de la guilde : pas de serveur, pas de site.

local ADDON, GW = ...
_G.GuildWarhorn = GW
local L = GW.L

GW.NAME     = "Guild Warhorn"
GW.VERSION  = "1.0.0"
GW.PREFIX   = "GWarhorn"
GW.MEDIA    = "Interface\\AddOns\\GuildWarhorn\\Media\\"
GW.SEP      = "~"
GW.HEX      = "ffC8102E"

local ALERT_COOLDOWN = 30   -- secondes entre deux alertes envoyées

------------------------------------------------------------------------
-- Utilitaires
------------------------------------------------------------------------
function GW:Print(msg)
    local hex = (GW.AccentHex and GW:AccentHex()) or GW.HEX
    DEFAULT_CHAT_FRAME:AddMessage("|c" .. hex .. "Guild Warhorn|r " .. tostring(msg))
end

local function clean(s)
    s = tostring(s or "")
    s = s:gsub(GW.SEP, "-"):gsub("[\r\n|]", " ")
    return strtrim(s)
end

local function short(name)
    if not name then return "?" end
    return (Ambiguate and Ambiguate(name, "short")) or name:match("^[^-]+") or name
end
GW.Short = short

local function now() return GetServerTime and GetServerTime() or time() end
GW.Now = now

-- Enregistre un événement sans erreur s'il n'existe pas dans ce client.
function GW.SafeRegister(frame, ...)
    for i = 1, select("#", ...) do pcall(frame.RegisterEvent, frame, (select(i, ...))) end
end

-- Valeurs « secrètes » de l'API moderne (combat, instances) : on ne les touche pas.
local function isSecret(v) return issecretvalue and issecretvalue(v) or false end
GW.IsSecret = isSecret

function GW:Me()
    local n, r = UnitFullName("player")
    n = n or UnitName("player") or "?"
    r = r or (GetNormalizedRealmName and GetNormalizedRealmName()) or ""
    return n .. (r ~= "" and ("-" .. r) or "")
end

local function myRealm()
    return (GetNormalizedRealmName and GetNormalizedRealmName()) or select(2, UnitFullName("player")) or ""
end

-- Identité unique d'un joueur : « nom-royaume » en minuscules, royaume ajouté s'il manque.
function GW:Key(full)
    full = tostring(full or "")
    local name, realm = full:match("^([^%-]+)%-(.+)$")
    name = name or full
    if not realm or realm == "" then realm = myRealm() end
    realm = realm:gsub("[%s'%-]", "")
    return (name .. "-" .. realm):lower()
end

-- Sur WoW Forever (sans royaume, prénom + nom de famille), le jeu peut nous nommer autrement
-- que la guilde ne nous voit. On apprend cette forme grâce à l'écho de nos propres messages.
local function myAliases(create)
    if not GuildWarhornDB then return nil end
    local mine = GW:Key(GW:Me())
    if create then
        GuildWarhornDB.aliases = GuildWarhornDB.aliases or {}
        GuildWarhornDB.aliases[mine] = GuildWarhornDB.aliases[mine] or {}
    end
    return GuildWarhornDB.aliases and GuildWarhornDB.aliases[mine]
end

function GW:IsMe(full)
    if not full or full == "" then return false end
    local k = GW:Key(full)
    if k == GW:Key(GW:Me()) then return true end
    local set = myAliases(false)
    if set and set[k] then return true end
    local myName = (UnitName("player") or ""):lower()
    local n, r = tostring(full):match("^([^%-]+)%-?(.*)$")
    return n ~= nil and n:lower() == myName and (r == nil or r == "")
end

function GW:IsMyToken(who)
    return type(who) == "string" and who ~= "" and GW:Key(who) == GW:Key(GW:Me())
end

function GW:LearnAlias(sender)
    if type(sender) ~= "string" or sender == "" then return end
    GuildWarhornDB.selfName = GuildWarhornDB.selfName or {}
    GuildWarhornDB.selfName[GW:Key(GW:Me())] = sender
    local k = GW:Key(sender)
    if k == GW:Key(GW:Me()) then return end
    local set = myAliases(true)
    if set[k] then return end
    set[k] = true
    GW:MergeDuplicates()
    if GW.Refresh then GW:Refresh() end
end

-- Notre nom tel que la guilde le voit, sinon celui du jeu.
function GW:MyDisplay()
    local n = GuildWarhornDB and GuildWarhornDB.selfName and GuildWarhornDB.selfName[GW:Key(GW:Me())]
    return n or GW:Me()
end

------------------------------------------------------------------------
-- Guilde actuelle : chaque guilde a ses propres données
------------------------------------------------------------------------
-- Les personnages d'un même compte peuvent être dans des guildes différentes :
-- classements, sorties et alertes sont rangés par guilde.
local transient = { board = {}, events = {}, alerts = {} }

function GW:GuildName()
    if not IsInGuild() then return nil end
    local name = GetGuildInfo("player")
    if isSecret(name) then return nil end
    return name
end

function GW:GuildKey()
    if not IsInGuild() then return nil end
    local name, _, _, realm = GetGuildInfo("player")
    local me = GW:Key(GW:Me())
    GuildWarhornDB.lastGuild = GuildWarhornDB.lastGuild or {}
    if name and not isSecret(name) then
        local key = (name .. "@" .. ((realm and not isSecret(realm) and realm ~= "") and realm or myRealm())):lower()
        GuildWarhornDB.lastGuild[me] = key
        return key
    end
    -- Juste après la connexion, le nom de la guilde peut manquer : on reprend le dernier connu.
    return GuildWarhornDB.lastGuild[me]
end

function GW:G()
    if not GuildWarhornDB then return transient end
    local key = GW:GuildKey()
    if not key then return transient end
    GuildWarhornDB.guilds = GuildWarhornDB.guilds or {}
    local g = GuildWarhornDB.guilds[key]
    if not g then g = { board = {}, events = {}, alerts = {} }; GuildWarhornDB.guilds[key] = g end
    g.board, g.events, g.alerts = g.board or {}, g.events or {}, g.alerts or {}
    return g
end

-- L'addon sert à toute guilde. Juste après la connexion, le jeu peut ne pas encore savoir
-- si on est dans une guilde : tant que ce n'est pas chargé (GW.guildReady), on ne bloque rien.
function GW:IsMember()
    if IsInGuild() then return true end
    return not GW.guildReady
end

-- Lien d'invitation Discord trouvé dans les infos de guilde ou le message du jour.
local function findDiscord(s)
    if type(s) ~= "string" or isSecret(s) or s == "" then return nil end
    local link = s:match("https?://[%w%.]*discord%.gg/[%w%-_]+")
        or s:match("https?://[%w%.]*discord%.com/invite/[%w%-_]+")
        or s:match("https?://[%w%.]*discordapp%.com/invite/[%w%-_]+")
        or s:match("discord%.gg/[%w%-_]+")
        or s:match("discord%.com/invite/[%w%-_]+")
    if link and not link:find("^https?://") then link = "https://" .. link end
    return link
end

function GW:Discord()
    if not IsInGuild() then return nil end
    local sources = {}
    if GetGuildInfoText then local ok, t = pcall(GetGuildInfoText); if ok then table.insert(sources, t) end end
    if GetGuildRosterMOTD then local ok, t = pcall(GetGuildRosterMOTD); if ok then table.insert(sources, t) end end
    for _, s in ipairs(sources) do
        local link = findDiscord(s)
        if link then return link end
    end
    return nil
end

function GW:MOTD()
    if not (IsInGuild() and GetGuildRosterMOTD) then return "" end
    local ok, t = pcall(GetGuildRosterMOTD)
    if not ok or type(t) ~= "string" or isSecret(t) then return "" end
    return strtrim(t)
end

-- Fusionne les doublons déjà enregistrés (classement de la guilde et fiches de personnage).
function GW:MergeDuplicates()
    for _, g in pairs(GuildWarhornDB.guilds or {}) do
        if type(g) == "table" and g.board then
            local merged = {}
            for k, s in pairs(g.board) do
                if type(s) == "table" then
                    local mine = GW:IsMe(s.full or k)
                    local full = (mine and GW:Me()) or s.full or k
                    local key = GW:Key(full)
                    local cur = merged[key]
                    if not cur or (tonumber(s.t) or 0) > (tonumber(cur.t) or 0) then
                        s.full = full; s.name = short(mine and GW:MyDisplay() or full); merged[key] = s
                    end
                end
            end
            g.board = merged
        end
    end
    local chars = GuildWarhornDB.chars
    if chars then
        local merged = {}
        for k, c in pairs(chars) do
            if type(c) == "table" then
                local key = GW:IsMe(k) and GW:Key(GW:Me()) or GW:Key(k)
                local cur = merged[key]
                if not cur or (tonumber(c.secT) or 0) > (tonumber(cur.secT) or 0) then merged[key] = c end
            end
        end
        GuildWarhornDB.chars = merged
    end
end

-- Peut supprimer les sorties des autres (officiers).
function GW:CanModerate()
    if C_GuildInfo and C_GuildInfo.CanGuildRemove then
        local ok, v = pcall(C_GuildInfo.CanGuildRemove); if ok and v ~= nil then return v and true or false end
    end
    if CanGuildRemove then local ok, v = pcall(CanGuildRemove); if ok then return v and true or false end end
    if IsGuildLeader then local ok, v = pcall(IsGuildLeader); if ok and v then return true end end
    return false
end

local function requestRoster()
    if C_GuildInfo and C_GuildInfo.GuildRoster then pcall(C_GuildInfo.GuildRoster)
    elseif GuildRoster then pcall(GuildRoster) end
end
GW.RequestRoster = requestRoster

------------------------------------------------------------------------
-- Base de données
------------------------------------------------------------------------
local DEFAULTS = {
    guilds   = {},     -- [guilde] = { board, events, alerts }
    chars    = {},     -- statistiques de chaque personnage
    settings = {
        minimap = 225,
        alerts = {
            enabled = true,      -- recevoir les appels aux armes
            popup = true,        -- fenêtre « J'arrive / Pas dispo »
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
            accent = "rouge",    -- voir GW.ACCENTS
            titleFont = "rocker",-- police des titres : "rocker" (New Rocker), "pirata" (Pirata One) ou "classique"
            scale = .95,         -- taille de la fenêtre
            transparent = true,  -- voir le jeu derrière la fenêtre
            transAlpha = .80,    -- opacité du fond en mode transparent
            minimapButton = true,
            lock = false,
            anim = true,
        },
    },
}
GW.DEFAULTS = DEFAULTS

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
function GW:Send(...)
    if not IsInGuild() then return false end
    local parts = { ... }
    for i = 1, #parts do parts[i] = clean(parts[i]) end
    local msg = table.concat(parts, GW.SEP)
    if #msg > 250 then msg = msg:sub(1, 250) end
    if not (C_ChatInfo and C_ChatInfo.SendAddonMessage) then return false end
    local ok, res = pcall(C_ChatInfo.SendAddonMessage, GW.PREFIX, msg, "GUILD")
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

function GW:Position()
    local zone = (GetZoneText and GetZoneText()) or (GetRealZoneText and GetRealZoneText()) or "?"
    local sub = (GetSubZoneText and GetSubZoneText()) or ""
    local exact = (GetMinimapZoneText and GetMinimapZoneText()) or ""
    if isSecret(zone) then zone = "?" end
    if isSecret(sub) then sub = "" end
    if isSecret(exact) then exact = "" end
    local x, y = "", ""
    local mapID = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
    if isSecret(mapID) then mapID = nil end
    if mapID and C_Map.GetPlayerMapPosition then
        local ok, pos = pcall(C_Map.GetPlayerMapPosition, mapID, "player")
        if ok and pos then
            local okXY, px, py = pcall(pos.GetXY, pos)
            if not okXY or isSecret(px) or isSecret(py) then px, py = nil, nil end
            if px and py then x, y = string.format("%.1f", px * 100), string.format("%.1f", py * 100) end
        end
    end
    return zone, sub, x, y, mapID, exact
end

local function mapName(id)
    if not (id and C_Map and C_Map.GetMapInfo) then return nil end
    local ok, info = pcall(C_Map.GetMapInfo, id)
    return ok and info or nil
end

-- Lieu d'alerte lisible : lieu exact, puis « sous-zone · zone · continent », puis les coordonnées.
function GW:Place(a)
    local zone, sub, exact = a.zone or "", a.sub or "", a.exact or ""
    local main = (exact ~= "" and exact) or (sub ~= "" and sub) or (zone ~= "" and zone) or L["Lieu inconnu"]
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
    if x and y then
        coords = string.format("%.1f · %.1f", x, y)
        if GW.LOCALE == "frFR" then coords = coords:gsub("%.(%d)", ",%1") end
    end
    return main, table.concat(parts, " · "), coords
end

function GW:SendAlert(note)
    if not IsInGuild() then return GW:Print(L["Rejoins une guilde pour appeler à l'aide."]) end
    local t = GetTime()
    if t - lastAlert < ALERT_COOLDOWN then
        return GW:Print(string.format(L["Attends encore %d s avant une nouvelle alerte."], ALERT_COOLDOWN - (t - lastAlert)))
    end
    local zone, sub, x, y, mapID, exact = GW:Position()
    note = strtrim(note or "")
    if GW:Send("ALERT", zone, sub, x, y, mapID or "", note, exact) then
        lastAlert = t
        local main, area = GW:Place({ zone = zone, sub = sub, exact = exact, mapID = mapID })
        GW:Print("|cffff4040" .. L["Alerte envoyée à la guilde :"] .. "|r " .. main .. (area ~= "" and (" (" .. area .. ")") or ""))
    else
        GW:Print(L["Impossible d'envoyer l'alerte ici (communications d'addon bloquées)."])
    end
end

-- Vrai si les alertes intrusives (fenêtre, son, centre de l'écran) doivent se taire maintenant.
function GW:AlertsQuiet()
    local A = GuildWarhornDB.settings.alerts
    if A.quietCombat and InCombatLockdown and InCombatLockdown() then return true end
    if A.quietInstance and IsInInstance then
        local inInst, kind = IsInInstance()
        if inInst and kind ~= "none" then return true end
    end
    return false
end

local function onAlert(sender, zone, sub, x, y, mapID, note, exact)
    local a = { from = sender, zone = zone, sub = sub, exact = exact or "", x = x, y = y, mapID = tonumber(mapID), note = note, t = now() }
    local alerts = GW:G().alerts
    table.insert(alerts, 1, a)
    while #alerts > 20 do table.remove(alerts) end
    if GW.Refresh then GW:Refresh() end

    local A = GuildWarhornDB.settings.alerts
    if not A.enabled then return end
    local main, area, coords = GW:Place(a)
    local where = main .. (area ~= "" and (" (" .. area .. ")") or "") .. (coords ~= "" and (" " .. coords) or "")
    local text = string.format(L["%s est attaqué à %s"], short(sender), where)
    if A.chat then GW:Print("|cffff4040" .. text .. "|r" .. (note ~= "" and (" — " .. note) or "")) end
    if GW:AlertsQuiet() then return end
    if A.center and RaidNotice_AddMessage and RaidWarningFrame then
        RaidNotice_AddMessage(RaidWarningFrame, "|c" .. GW:AccentHex() .. "Warhorn|r : " .. text, ChatTypeInfo["RAID_WARNING"])
    end
    if A.sound then PlaySound(SOUNDKIT.RAID_WARNING, "Master") end
    if A.popup and GW.ShowAlertPopup then GW:ShowAlertPopup(a) end
end

function GW:OnMyWay(alert)
    if GW.Count then GW:Count("renfort") end
    if GW:Send("OMW", alert.from) then
        GW:Print(string.format(L["Tu as prévenu %s que tu arrives."], short(alert.from)))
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

function GW:ShowOnMap(alert)
    local x, y, id = tonumber(alert.x), tonumber(alert.y), tonumber(alert.mapID)
    if id and x and y and C_Map and C_Map.SetUserWaypoint and UiMapPoint and UiMapPoint.CreateFromCoordinates then
        local okP, point = pcall(UiMapPoint.CreateFromCoordinates, id, x / 100, y / 100)
        if okP and point then pcall(C_Map.SetUserWaypoint, point) end
    end
    if InCombatLockdown and InCombatLockdown() then
        return GW:Print(L["Carte indisponible en combat : le point a été placé, ouvre la carte après le combat."])
    end
    if OpenWorldMap and id then
        if not pcall(OpenWorldMap, id) then pcall(ToggleWorldMap) end
    elseif ToggleWorldMap then pcall(ToggleWorldMap) end
end

------------------------------------------------------------------------
-- Sorties de guilde
------------------------------------------------------------------------
function GW:CreateEvent(etype, title, place, when)
    local id = now() .. "-" .. math.random(100, 999)
    local e = { id = id, time = when, type = etype, title = clean(title), place = clean(place), author = GW:Me(), signups = {} }
    e.signups[GW:Me()] = true
    GW:G().events[id] = e
    if GW.Count then GW:Count("org") end
    GW:BroadcastEvent(e)
    GW:Send("SIGN", id, GW:Me(), "1")
    GW:Print(L["Sortie publiée :"] .. " " .. e.title)
    if GW.Refresh then GW:Refresh() end
    return e
end

function GW:BroadcastEvent(e)
    GW:Send("EVT", e.id, e.time, e.type, e.title, e.place, e.author)
end

function GW:DeleteEvent(id)
    local events = GW:G().events
    local e = events[id]
    if not e then return end
    if not GW:IsMe(e.author) and not GW:CanModerate() then
        return GW:Print(L["Seul l'auteur ou un officier peut supprimer cette sortie."])
    end
    events[id] = nil
    GW:Send("EVTDEL", id)
    if GW.Refresh then GW:Refresh() end
end

function GW:ToggleSignup(id)
    local e = GW:G().events[id]
    if not e then return end
    local me = GW:Me()
    local on = not e.signups[me]
    e.signups[me] = on or nil
    GW:Send("SIGN", id, me, on and "1" or "0")
    if GW.Count then GW:Count("sign", on and 1 or -1) end
    if GW.Refresh then GW:Refresh() end
end

function GW:PruneEvents()
    local limit = now() - 6 * 3600
    for _, g in pairs(GuildWarhornDB.guilds or {}) do
        for id, e in pairs(g.events or {}) do
            if (tonumber(e.time) or 0) < limit then g.events[id] = nil end
        end
    end
end

------------------------------------------------------------------------
-- Réception
------------------------------------------------------------------------
local handlers = {}

handlers.ALERT = function(sender, zone, sub, x, y, mapID, note, exact)
    if GW:IsMe(sender) then return end
    onAlert(sender, zone or "?", sub or "", x or "", y or "", mapID or "", note or "", exact or "")
end

handlers.OMW = function(sender, target)
    if GW:IsMe(sender) then return end
    if GW:IsMe(target) then
        GW:Print("|cff40ff40" .. string.format(L["%s arrive en renfort !"], short(sender)) .. "|r")
        if GuildWarhornDB.settings.alerts.sound then PlaySound(SOUNDKIT.READY_CHECK, "Master") end
    end
end

handlers.EVT = function(sender, id, t, etype, title, place, author)
    if not id or not title then return end
    local events = GW:G().events
    if not events[id] then
        events[id] = { id = id, time = tonumber(t) or 0, type = etype, title = title, place = place, author = author, signups = {} }
        if not GW:IsMe(sender) and GuildWarhornDB.settings.alerts.events then
            GW:Print(L["Nouvelle sortie :"] .. " |c" .. GW:AccentHex() .. title .. "|r" .. ((place or "") ~= "" and (" (" .. place .. ")") or ""))
        end
    end
    if GW.Refresh then GW:Refresh() end
end

handlers.EVTDEL = function(sender, id)
    local events = GW:G().events
    if events[id] then events[id] = nil; if GW.Refresh then GW:Refresh() end end
end

handlers.SIGN = function(sender, id, who, on)
    local e = GW:G().events[id]
    if e and who and who ~= "" then e.signups[who] = (on == "1") or nil; if GW.Refresh then GW:Refresh() end end
end

handlers.SYNC = function(sender)
    if GW:IsMe(sender) then return end
    -- Chacun renvoie uniquement ses propres sorties pour limiter le trafic.
    C_Timer.After(math.random(1, 6), function()
        for _, e in pairs(GW:G().events) do
            if GW:IsMe(e.author) then
                GW:BroadcastEvent(e)
                for who in pairs(e.signups) do GW:Send("SIGN", e.id, who, "1") end
            end
        end
    end)
end

handlers.ST = function(sender, ...)
    -- 13e champ : identité de l'expéditeur. Si c'est la nôtre, c'est l'écho de notre message.
    if GW:IsMyToken((select(13, ...))) then GW:LearnAlias(sender); return end
    if not GW:IsMe(sender) then GW:OnStats(sender, ...) end
end

handlers.STREQ = function(sender)
    if GW:IsMe(sender) then return end
    C_Timer.After(math.random(2, 12), function() GW:ShareStats() end)
end

handlers.EXP = function(sender, kind, value) GW:OnExploit(sender, kind, value) end

handlers.HELLO = function(sender, version, who)
    if GW:IsMyToken(who) then GW:LearnAlias(sender); return end
    GW.users = GW.users or {}
    GW.users[GW:Key(sender)] = version or "?"
    -- Version plus récente chez un autre membre : on le signale une fois.
    if version and not GW.newerShown and GW:IsNewer(version, GW.VERSION) then
        GW.newerShown = true
        GW:Print(string.format(L["Une version plus récente (%s) est utilisée dans ta guilde. Mets l'addon à jour."], version))
    end
end

function GW:IsNewer(a, b)
    local function parts(v) local t = {}; for n in tostring(v):gmatch("%d+") do t[#t + 1] = tonumber(n) end; return t end
    local x, y = parts(a), parts(b)
    for i = 1, math.max(#x, #y) do
        local p, q = x[i] or 0, y[i] or 0
        if p ~= q then return p > q end
    end
    return false
end

------------------------------------------------------------------------
-- Roster (en mémoire, pour l'onglet Membres)
------------------------------------------------------------------------
function GW:SnapshotRoster()
    if not IsInGuild() or not GetNumGuildMembers then return end
    local list, online = {}, 0
    for i = 1, GetNumGuildMembers() do
        local name, rank, rankIndex, level, class, zone, _, _, isOnline, _, classFile = GetGuildRosterInfo(i)
        if name and not isSecret(name) then
            if isOnline then online = online + 1 end
            table.insert(list, { full = name, name = short(name), rank = rank, rankIndex = rankIndex, level = level, class = class, classFile = classFile, online = isOnline and true or false, zone = zone })
        end
    end
    GW.roster = { guild = GW:GuildName(), total = #list, online = online, members = list }
end

------------------------------------------------------------------------
-- Événements
------------------------------------------------------------------------
local f = CreateFrame("Frame")
GW.SafeRegister(f, "ADDON_LOADED", "PLAYER_LOGIN", "CHAT_MSG_ADDON", "GUILD_ROSTER_UPDATE", "PLAYER_LOGOUT", "PLAYER_GUILD_UPDATE", "GUILD_MOTD")

local function announced()
    if not IsInGuild() then return end
    requestRoster()
    GW:Send("HELLO", GW.VERSION, GW:Me())
    GW:Send("SYNC")
end

f:SetScript("OnEvent", function(_, event, ...)
    if event == "ADDON_LOADED" and ... == ADDON then
        GuildWarhornDB = GuildWarhornDB or {}
        applyDefaults(GuildWarhornDB, DEFAULTS)
        local lk = GuildWarhornDB.settings.look
        if not (GW.ACCENTS and GW.ACCENTS[lk.accent]) then lk.accent = "rouge" end
        if lk.theme ~= "papier" and lk.theme ~= "nuit" then lk.theme = "papier" end
        if lk.titleFont ~= "rocker" and lk.titleFont ~= "pirata" and lk.titleFont ~= "classique" then lk.titleFont = "rocker" end
        if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then C_ChatInfo.RegisterAddonMessagePrefix(GW.PREFIX) end

    elseif event == "PLAYER_LOGIN" then
        GW:MergeDuplicates()
        GW:PruneEvents()
        requestRoster()
        C_Timer.After(20, function()
            GW.guildReady = true
            if GW.Refresh then GW:Refresh() end
            if not IsInGuild() then
                local today, me = date("%Y-%m-%d"), GW:Me()
                GuildWarhornDB.noGuildShown = GuildWarhornDB.noGuildShown or {}
                if GuildWarhornDB.noGuildShown[me] ~= today then
                    GuildWarhornDB.noGuildShown[me] = today
                    GW:Print(L["Ton personnage n'est dans aucune guilde : l'addon s'activera dès que tu en rejoindras une."])
                end
            end
        end)
        C_Timer.After(8, announced)
        if GW.BuildUI then
            local ok, err = pcall(GW.BuildUI, GW)
            if not ok then GW:Print(L["Erreur à la création de la fenêtre :"] .. " " .. tostring(err)) end
        end
        GW:Print(string.format(L["v%s chargé. %s pour ouvrir, %s pour les commandes."], GW.VERSION, "|cffffffff/warhorn|r", "|cffffffff/warhorn help|r"))

    elseif event == "CHAT_MSG_ADDON" then
        local prefix, text, channel, sender = ...
        if isSecret(prefix) or isSecret(text) or isSecret(channel) or isSecret(sender) then return end
        if prefix ~= GW.PREFIX or channel ~= "GUILD" or type(text) ~= "string" or not IsInGuild() then return end
        local parts = { strsplit(GW.SEP, text) }
        local cmd = table.remove(parts, 1)
        local h = handlers[cmd]
        if h then
            local ok, err = pcall(h, sender, unpack(parts))
            if not ok and GW.debug then GW:Print("Message " .. tostring(cmd) .. " : " .. tostring(err)) end
        end

    elseif event == "PLAYER_GUILD_UPDATE" then
        if IsInGuild() and GetGuildInfo("player") then
            if not GW.guildReady then GW.guildReady = true end
            -- Arrivée dans une nouvelle guilde : on se présente.
            local key = GW:GuildKey()
            if key and key ~= GW.announcedGuild then GW.announcedGuild = key; C_Timer.After(3, announced) end
        end
        GW.roster = nil
        if GW.RefreshEmblems then GW:RefreshEmblems() end
        if GW.Refresh then GW:Refresh() end

    elseif event == "GUILD_ROSTER_UPDATE" or event == "GUILD_MOTD" then
        if IsInGuild() and GetGuildInfo("player") then
            GW.guildReady = true
            GW.announcedGuild = GW.announcedGuild or GW:GuildKey()
        end
        if not IsInGuild() then return end
        GW:SnapshotRoster()
        if GW.RefreshEmblems then GW:RefreshEmblems() end
        if GW.Refresh then GW:Refresh() end

    elseif event == "PLAYER_LOGOUT" then
        GW:PruneEvents()
    end
end)

------------------------------------------------------------------------
-- Commandes
------------------------------------------------------------------------
SLASH_GUILDWARHORN1, SLASH_GUILDWARHORN2 = "/warhorn", "/gwh"
SlashCmdList.GUILDWARHORN = function(input)
    local cmd, rest = (input or ""):match("^(%S*)%s*(.-)$")
    cmd = (cmd or ""):lower()
    if cmd == "help" or cmd == "aide" or cmd == "?" or cmd == "commandes" or cmd == "commands" then
        GW:Print(L["Commandes :"])
        local list = {
            { "/warhorn", L["ouvrir ou fermer la fenêtre"] },
            { "/warhorn sos [note]", L["appeler la guilde à l'aide là où tu es"] },
            { "/warhorn top", L["ouvrir le classement"] },
            { "/warhorn alerts on|off", L["activer ou couper les alertes"] },
            { "/warhorn sound", L["activer ou couper le son des alertes"] },
            { "/warhorn transparent", L["mode transparent"] },
            { "/warhorn options", L["apparence"] },
            { "/warhorn discord", L["lien Discord de la guilde"] },
            { "/warhorn sync", L["redemander les sorties"] },
        }
        for _, c in ipairs(list) do DEFAULT_CHAT_FRAME:AddMessage("  |cffffffff" .. c[1] .. "|r — " .. c[2]) end
        return
    end
    if not IsInGuild() and cmd ~= "debug" then
        GW:Print(L["Ton personnage n'est dans aucune guilde : l'addon s'activera dès que tu en rejoindras une."])
        if GW.OpenTab then GW:OpenTab("gate") end
        return
    end
    if cmd == "sos" or cmd == "alert" or cmd == "alerte" then
        GW:SendAlert(rest)
    elseif cmd == "discord" then
        local link = GW:Discord()
        if link and GW.ShowCopy then GW:ShowCopy(L["Discord de la guilde"], link)
        else GW:Print(L["Aucun lien Discord dans les infos de guilde. Un officier peut y coller le lien d'invitation."]) end
    elseif cmd == "top" or cmd == "rank" or cmd == "classement" then
        if GW.OpenTab then GW:OpenTab("rank") end
    elseif cmd == "sound" or cmd == "son" then
        local A = GuildWarhornDB.settings.alerts
        A.sound = not A.sound
        GW:Print(L["Son des alertes :"] .. " " .. (A.sound and L["activé"] or L["coupé"]))
        if GW.Repaint then GW:Repaint() end
    elseif cmd == "alerts" or cmd == "alertes" then
        local A = GuildWarhornDB.settings.alerts
        if rest == "on" then A.enabled = true elseif rest == "off" then A.enabled = false else A.enabled = not A.enabled end
        GW:Print(L["Alertes de la guilde :"] .. " " .. (A.enabled and L["activées"] or L["désactivées"]))
        if GW.Repaint then GW:Repaint() end
    elseif cmd == "transparent" then
        local lk = GuildWarhornDB.settings.look
        lk.transparent = not lk.transparent
        GW:Print(L["Mode transparent :"] .. " " .. (lk.transparent and L["activé"] or L["désactivé"]))
        if GW.Repaint then GW:Repaint() end
    elseif cmd == "options" or cmd == "look" or cmd == "apparence" then
        if GW.OpenTab then GW:OpenTab("look") end
    elseif cmd == "debug" then
        GW.debug = not GW.debug
        GW:Print("debug " .. (GW.debug and "on" or "off") .. " · " .. tostring(GW:GuildName()) .. " · " .. tostring(GW:GuildKey()))
        GW:Print(GW:Me() .. " · " .. GW:MyDisplay() .. " · Discord : " .. tostring(GW:Discord()))
    elseif cmd == "sync" then
        GW:Send("SYNC"); GW:Print(L["Synchronisation des sorties demandée."])
    else
        if GW.Toggle then GW:Toggle() end
    end
end

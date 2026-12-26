-- Lien du Sang <LDS> — statistiques et classements
-- Général (score + titres), Leveling, PvP (victoires honorables), Temps de jeu (/played) et Morts.
-- « Semaine » : depuis lundi. « Total » : depuis la création du personnage (Leveling : niveau actuel).
-- Tout est calculé en direct et partagé avec la guilde dès que ça change.

local LDS = _G.LDS

local WEEK   = 604800
local MONDAY = 345600            -- 1970-01-05 00:00 UTC était un lundi
local MAX_LEVEL_STEP = 10        -- exploit tous les 10 niveaux (+ niveau max)

LDS.POINTS = { level = 20, hk = 1, hour = 5, renfort = 10, org = 15, sign = 5 }

-- Titres selon les points du classement Général en total (depuis la création du personnage).
LDS.TITLES = {
    { 0,     "Recrue de sang" },
    { 500,   "Lame" },
    { 1500,  "Croc" },
    { 4000,  "Écorcheur" },
    { 10000, "Champion du Sang" },
}

LDS.BOARDS = {
    { key = "pts",    label = "Général",        unit = "pts" },
    { key = "lvl",    label = "Leveling",       unit = "niv." },
    { key = "hk",     label = "PvP",            unit = "VH" },
    { key = "sec",    label = "Temps de jeu",   unit = "h" },
    { key = "deaths", label = "Morts",          unit = "morts" },
}

local function now() return GetServerTime and GetServerTime() or time() end

function LDS:WeekId(t) return math.floor(((t or now()) - MONDAY) / WEEK) end

function LDS:TitleFor(points)
    local title = LDS.TITLES[1][2]
    for _, tt in ipairs(LDS.TITLES) do if points >= tt[1] then title = tt[2] end end
    return title
end

local function isSecret(v) return issecretvalue and issecretvalue(v) or false end

local function lifetimeHK()
    if not GetPVPLifetimeStats then return 0 end
    local ok, hk = pcall(GetPVPLifetimeStats)
    if not ok or isSecret(hk) then return 0 end
    return tonumber(hk) or 0
end

-- Morts depuis la création du personnage (statistique « Total des morts » du jeu), si le jeu la donne.
local function lifetimeDeaths()
    if not GetStatistic then return nil end
    local ok, v = pcall(GetStatistic, 60)
    if not ok or isSecret(v) then return nil end
    return tonumber(v)
end

-- Temps de jeu officiel (/played) : demandé une fois à la connexion, puis compté en direct.
local played = { total = nil, at = 0 }
function LDS:PlayedTotal()
    if not played.total then return nil end
    return math.floor(played.total + (GetTime() - played.at))
end

------------------------------------------------------------------------
-- Fiche du personnage
------------------------------------------------------------------------
-- Point de départ de la semaine pour les victoires : lu seulement quand le jeu a chargé les
-- stats du personnage (sinon, à la connexion, il pourrait valoir 0 et toutes les victoires à vie
-- compteraient pour la semaine).
LDS.statsReady = false

local function blank()
    return { week = LDS:WeekId(), bank = 0,
             hkStart = LDS.statsReady and lifetimeHK() or nil, lvlStart = UnitLevel("player"),
             secW = 0, secT = 0, deathsW = 0, deathsT = 0,
             renfortW = 0, renfortT = 0, orgW = 0, orgT = 0, signW = 0, signT = 0, levelsT = 0 }
end

function LDS:Char()
    local me = LDS:Key(LDS:Me())
    LDS_DB.chars = LDS_DB.chars or {}
    local c = LDS_DB.chars[me]
    if not c then c = blank(); LDS_DB.chars[me] = c end
    return c
end

-- Points : niveaux, victoires honorables, heures de jeu et activités de guilde.
function LDS:Points(levels, hk, sec, renfort, org, sign)
    local P = LDS.POINTS
    return levels * P.level + hk * P.hk + math.floor(sec / 3600) * P.hour
         + (renfort or 0) * P.renfort + (org or 0) * P.org + (sign or 0) * P.sign
end

function LDS:CurrentStats()
    local c = LDS:Char()
    local hkT = lifetimeHK()
    local level = UnitLevel("player") or 0
    local hkW = c.hkStart and math.max(0, hkT - c.hkStart) or 0
    local lvlW = math.max(0, level - (c.lvlStart or level))
    -- Temps : /played en direct ; en attendant la réponse du jeu, la dernière valeur connue.
    local pT = LDS:PlayedTotal()
    local secT, secW
    if pT and c.playedStart then
        secT, secW = pT, math.max(0, pT - c.playedStart)
    else
        secT, secW = math.max(tonumber(c.played) or 0, c.secT or 0), c.secW or 0
    end
    local deathsT = math.max(lifetimeDeaths() or 0, c.deathsT or 0)
    local deathsW = math.min(c.deathsW or 0, deathsT)
    local ptsW = LDS:Points(lvlW, hkW, secW, c.renfortW, c.orgW, c.signW)
    local ptsT = LDS:Points(math.max(0, level - 1), hkT, secT, c.renfortT, c.orgT, c.signT)
    local _, classFile = UnitClass("player")
    return {
        name = LDS.Short(LDS:MyDisplay()), full = LDS:Me(), class = classFile or "", level = level, week = c.week,
        lvlW = lvlW, hkW = hkW, hkT = hkT, secW = secW, secT = secT,
        deathsW = deathsW, deathsT = deathsT, ptsW = ptsW, ptsT = ptsT,
        title = LDS:TitleFor(ptsT), t = now(),
    }
end

-- Changement de semaine : la semaine repart de zéro (le total, lui, vient du personnage).
function LDS:CheckWeek()
    local c = LDS:Char()
    local wk = LDS:WeekId()
    if c.week == wk then return end
    c.week, c.hkStart, c.lvlStart = wk, LDS.statsReady and lifetimeHK() or nil, UnitLevel("player")
    c.playedStart = LDS:PlayedTotal()   -- inconnu juste après la connexion : fixé à la réponse du jeu
    c.secW, c.deathsW, c.renfortW, c.orgW, c.signW = 0, 0, 0, 0, 0
end

function LDS:Count(field, delta)
    LDS:CheckWeek()
    local c = LDS:Char()
    delta = delta or 1
    c[field .. "W"] = math.max(0, (c[field .. "W"] or 0) + delta)
    c[field .. "T"] = math.max(0, (c[field .. "T"] or 0) + delta)
    -- La guilde voit le changement dans la seconde qui suit.
    LDS:QueueShare(1)
    if LDS.Refresh then LDS:Refresh() end
end

------------------------------------------------------------------------
-- Partage avec la guilde
------------------------------------------------------------------------
local lastTitle
local BEAT = 60       -- battement : on vérifie chaque minute ; le temps de jeu seul n'est renvoyé que toutes les 3 minutes
local SHARE_GAP = 2   -- au plus un envoi toutes les 2 secondes (plusieurs victoires d'affilée = un seul envoi)
local lastShare, sharePending, lastSig = -SHARE_GAP, false, nil

-- Programme un envoi des stats dans « delay » secondes, sans jamais en empiler plusieurs.
function LDS:QueueShare(delay)
    if sharePending or not (IsInGuild() and LDS:IsMember()) then return end
    sharePending = true
    local wait = math.max(delay or 1, SHARE_GAP - (GetTime() - lastShare), 0)
    C_Timer.After(wait, function()
        sharePending = false
        if IsInGuild() and LDS:IsMember() then LDS:ShareStats() end
    end)
end

-- Les chiffres envoyés, sans l'heure : sert à ne rien renvoyer si rien n'a changé.
local function signature(s)
    return table.concat({ s.class, s.level, s.week, s.lvlW, s.hkW, s.hkT, math.floor(s.secW / 180), math.floor(s.secT / 180),
                          s.deathsW, s.deathsT, s.ptsW, s.ptsT }, ",")
end

function LDS:ShareStats(onlyIfChanged)
    LDS:CheckWeek()
    local s = LDS:CurrentStats()
    local sig = signature(s)
    if onlyIfChanged and sig == lastSig then return end
    lastShare, lastSig = GetTime(), sig
    s.v = LDS.VERSION
    LDS:StoreBoard(s.full, s)
    -- 15e champ (1.5.0) : heure de la mesure, pour que tout le monde garde la plus récente.
    LDS:Send("ST", s.class, s.level, s.week, s.lvlW, s.hkW, s.hkT, s.secW, s.secT, s.deathsW, s.deathsT, s.ptsW, s.ptsT, LDS:Me(), LDS.VERSION, s.t)
    -- Nouveau titre ? (seulement quand le temps de jeu officiel est connu, pour ne pas annoncer un faux titre)
    if played.total then
        if lastTitle and lastTitle ~= s.title then
            LDS:Exploit("title", s.title, "devient " .. s.title .. " !")
        end
        lastTitle = s.title
    end
    if LDS.Refresh then LDS:Refresh() end
    if LDS.QueueRankCheck then LDS:QueueRankCheck() end
end

function LDS:StoreBoard(full, s)
    LDS_DB.board = LDS_DB.board or {}
    local mine = LDS:IsMe(full)
    if mine then full = LDS:Me() end
    s.full = full
    s.name = LDS.Short(mine and LDS:MyDisplay() or full)
    s.title = LDS:TitleFor(tonumber(s.ptsT) or 0)
    LDS_DB.board[LDS:Key(full)] = s
    if LDS.RecordWeek then LDS:RecordWeek(full, s) end
end

-- Stats reçues (du joueur lui-même ou relayées) : on garde toujours la mesure la plus récente,
-- pour que tout le monde finisse avec les mêmes chiffres.
function LDS:OnStats(sender, class, level, week, lvlW, hkW, hkT, secW, secT, dW, dT, ptsW, ptsT, t, version)
    if not sender or sender == "" then return false end
    -- Chiffres reçus : finis et positifs (un message abîmé ne doit rien afficher d'absurde).
    local function n(v) return LDS.Num(v, 0, 1e10) end
    t = n(t) or now()
    if t > now() + 300 then t = now() end
    local old = LDS_DB.board and LDS_DB.board[LDS:Key(sender)]
    if type(old) == "table" and (n(old.t) or 0) > t then return false end
    LDS:StoreBoard(sender, {
        class = (type(class) == "string" and class:match("^%u+$")) and class or "", level = math.min(n(level) or 0, 200), week = n(week) or 0, lvlW = n(lvlW) or 0, hkW = n(hkW) or 0, hkT = n(hkT) or 0,
        secW = n(secW) or 0, secT = n(secT) or 0, deathsW = n(dW) or 0, deathsT = n(dT) or 0,
        ptsW = n(ptsW) or 0, ptsT = n(ptsT) or 0, t = t,
        v = (version and version ~= "" and version) or (type(old) == "table" and old.v) or nil,   -- version de l'addon du joueur
    })
    if LDS.Refresh then LDS:Refresh() end
    if LDS.QueueRankCheck then LDS:QueueRankCheck() end
    return true
end

------------------------------------------------------------------------
-- Relais : à la connexion d'un membre, ceux qui sont en ligne lui renvoient les stats des absents.
-- Chacun attend un délai au hasard et saute ce qu'un autre a déjà envoyé : peu de messages en tout.
------------------------------------------------------------------------
local RELAY_EVERY = 1.1   -- un message relayé par seconde environ (limite d'envoi du jeu)
local relayQueue, relaySince, heard = {}, {}, {}
local relayTicker

function LDS:HeardStats(full) heard[LDS:Key(full)] = GetTime() end

local function pumpRelay()
    -- Plus membre de la guilde (départ en cours de session) : on arrête de relayer.
    if not (IsInGuild() and LDS:IsMember()) then relayQueue, relaySince = {}, {} end
    while #relayQueue > 0 do
        local k = table.remove(relayQueue, 1)
        local since = relaySince[k]; relaySince[k] = nil
        local s = LDS_DB.board and LDS_DB.board[k]
        if since and type(s) == "table" and not ((heard[k] or -1) >= since) and not LDS:IsMe(s.full or k) then
            if not LDS:Send("RST", s.full or k, s.class, s.level, s.week, s.lvlW, s.hkW, s.hkT, s.secW, s.secT,
                            s.deathsW, s.deathsT, s.ptsW, s.ptsT, s.t, s.v or "") then
                table.insert(relayQueue, 1, k); relaySince[k] = since   -- envoi refusé : on réessaie au tour suivant
            end
            return
        end
    end
    if relayTicker then relayTicker:Cancel(); relayTicker = nil end
end

function LDS:ScheduleRelay(requester)
    if not (IsInGuild() and LDS:IsMember()) then return end
    local since, rk, oldest = GetTime(), LDS:Key(requester), now() - 30 * 86400
    local list = {}
    for k, s in pairs(LDS_DB.board or {}) do
        if type(s) == "table" and k ~= rk and not LDS:IsMe(s.full or k) and (tonumber(s.t) or 0) >= oldest then
            table.insert(list, k)
        end
    end
    for i = #list, 2, -1 do local j = math.random(i); list[i], list[j] = list[j], list[i] end
    C_Timer.After(3 + math.random() * 6, function()
        for _, k in ipairs(list) do
            if not relaySince[k] then relaySince[k] = since; table.insert(relayQueue, k) end
        end
        if #relayQueue > 0 and not relayTicker then relayTicker = C_Timer.NewTicker(RELAY_EVERY, pumpRelay) end
    end)
end

-- Classement trié pour une catégorie ("pts", "lvl", "hk", "sec", "deaths") et une période ("W" ou "T").
function LDS:Ranking(key, period)
    LDS:CheckWeek()
    LDS:StoreBoard(LDS:Me(), LDS:CurrentStats())   -- sa propre ligne toujours à jour
    local wk = LDS:WeekId()
    local field = (key == "lvl" and period == "T") and "level" or (key .. period)
    -- Une seule ligne par joueur, même si d'anciennes données avaient un doublon.
    local byKey = {}
    for k, s in pairs(LDS_DB.board or {}) do
        if type(s) == "table" then
            local full = s.full or k
            if LDS:IsMe(full) then full = LDS:Me() end
            local key = LDS:Key(full)
            local cur = byKey[key]
            if not cur or LDS:IsMe(full) and s == LDS_DB.board[LDS:Key(LDS:Me())] or (tonumber(s.t) or 0) > (tonumber(cur.s.t) or 0) then
                byKey[key] = { s = s, full = full }
            end
        end
    end
    local list = {}
    for _, item in pairs(byKey) do
        local s, full = item.s, item.full
        local v = tonumber(s[field]) or 0
        if period == "W" and s.week ~= wk then v = 0 end
        table.insert(list, { full = full, name = LDS.Short(LDS:IsMe(full) and LDS:MyDisplay() or full), class = s.class, value = v, title = s.title, level = s.level })
    end
    table.sort(list, function(a, b) if a.value == b.value then return a.name < b.name end return a.value > b.value end)
    return list
end

------------------------------------------------------------------------
-- Exploits et messages
------------------------------------------------------------------------
function LDS:Exploit(kind, value, text)
    if not (IsInGuild() and LDS:IsMember()) then return end
    local me = LDS:Me()
    LDS:Send("EXP", kind, value, text)
    LDS:Log("exploit", { id = "exp-" .. me .. "-" .. kind .. "-" .. tostring(value), from = me, ex = kind, value = tostring(value), text = text })
    LDS:Print("|cffffd200Exploit :|r " .. LDS.Short(LDS:MyDisplay()) .. " " .. text)
end

function LDS:OnExploit(sender, kind, value, text)
    if LDS:IsMe(sender) then return end
    LDS:Log("exploit", { id = "exp-" .. sender .. "-" .. (kind or "") .. "-" .. (value or ""), from = sender, ex = kind, value = value, text = text })
    if LDS_DB.settings.alerts.exploits then LDS:Print("|cffffd200Exploit :|r " .. LDS.Short(sender) .. " " .. (text or "")) end
end

function LDS:SendGuildMessage(text, toGuild, toDiscord)
    text = strtrim(text or "")
    if text == "" then return LDS:Print("Écris un message d'abord.") end
    if #text > 200 then text = LDS.Utf8Sub(text, 200) end
    if toGuild then LDS:GuildChat(text) end
    if toDiscord then
        local id = LDS:MyDisplay() .. "-" .. now()
        LDS:Send("MSG", text, id)
        LDS:Log("msg", { id = "msg-" .. id, from = LDS:MyDisplay(), text = text })
        LDS_DB.outbox = LDS_DB.outbox or {}
        table.insert(LDS_DB.outbox, { id = id, text = text, t = now() })
        LDS:Print("Message prévu pour Discord : il y sera posté à la prochaine mise à jour du site (une fois par jour, le soir).")
    end
end

-- Le site ne lit que la sauvegarde du maître de guilde : on renvoie nos messages pour Discord à chaque
-- connexion pendant 3 jours, pour qu'il les reçoive même s'il n'était pas en ligne au moment de l'envoi.
function LDS:ResendOutbox()
    local keep = {}
    for _, m in ipairs(LDS_DB.outbox or {}) do
        if now() - (m.t or 0) < 3 * 86400 then
            keep[#keep + 1] = m
            LDS:Send("MSG", m.text, m.id)
        end
    end
    LDS_DB.outbox = keep
end

function LDS:OnMessage(sender, text, id)
    if LDS:IsMe(sender) or not text then return end
    LDS:Log("msg", { id = "msg-" .. (id and id ~= "" and id or (sender .. "-" .. now())), from = sender, text = text })
end

------------------------------------------------------------------------
-- Événements de jeu
------------------------------------------------------------------------
local f = CreateFrame("Frame")
LDS.SafeRegister(f, "PLAYER_LOGIN", "PLAYER_LEVEL_UP", "PLAYER_DEAD", "PLAYER_PVP_KILLS_CHANGED", "TIME_PLAYED_MSG",
                 "PLAYER_GUILD_UPDATE", "GUILD_ROSTER_UPDATE")

-- Demande le /played sans l'afficher dans la discussion (les fenêtres de discussion
-- ignorent la réponse le temps qu'elle arrive).
local muted
local function unmuteChat()
    if not muted then return end
    for _, cf in ipairs(muted) do pcall(cf.RegisterEvent, cf, "TIME_PLAYED_MSG") end
    muted = nil
end
function LDS:RequestPlayed()
    if not RequestTimePlayed or muted then return end
    muted = {}
    for i = 1, (NUM_CHAT_WINDOWS or 10) do
        local cf = _G["ChatFrame" .. i]
        local ok, on = pcall(function() return cf and cf:IsEventRegistered("TIME_PLAYED_MSG") end)
        if ok and on then pcall(cf.UnregisterEvent, cf, "TIME_PLAYED_MSG"); table.insert(muted, cf) end
    end
    pcall(RequestTimePlayed)
    C_Timer.After(10, unmuteChat)   -- sécurité si le jeu ne répond pas
end

-- Les stats du jeu sont chargées : on fixe les points de départ de la semaine qui manquaient.
function LDS:StatsReady()
    if LDS.statsReady then return end
    LDS.statsReady = true
    local c = LDS:Char()
    if c.hkStart == nil then c.hkStart = lifetimeHK() end
    if c.lvlStart == nil then c.lvlStart = UnitLevel("player") end
end

-- Annonce de connexion (une fois par session) : ses stats, puis la demande de celles de toute la guilde.
function LDS:Announce()
    if LDS.announced or not (IsInGuild() and LDS:IsMember()) then return end
    LDS.announced = true
    LDS.notesFrom = GetTime() + 60   -- petites notifications une fois le classement rempli
    LDS:ShareStats()
    LDS:Send("STREQ", "1")
end

f:SetScript("OnEvent", function(_, event, arg1)
    if event == "PLAYER_GUILD_UPDATE" or event == "GUILD_ROSTER_UPDATE" then
        if not LDS.announced and LDS.statsReady then LDS:Announce() end

    elseif event == "PLAYER_LOGIN" then
        LDS:CheckWeek()
        C_Timer.After(3, function() LDS:RequestPlayed() end)
        -- Secours si le jeu ne donne pas le /played : temps connecté hors AFK, compté par minute.
        C_Timer.NewTicker(60, function()
            if not UnitIsAFK("player") then
                LDS:CheckWeek()
                local c = LDS:Char()
                c.secW, c.secT = c.secW + 60, c.secT + 60
            end
            local ch = LDS:Char(); ch.played = LDS:PlayedTotal() or ch.played
        end)
        -- Stats du jeu prêtes au plus tard 20 s après la connexion (normalement dès la réponse au /played).
        C_Timer.After(20, function() LDS:StatsReady() end)
        -- Première annonce dès que possible (stats du jeu connues, guilde chargée), puis demande
        -- des stats de tous avec relais des absents : le classement est rempli tout de suite,
        -- même à la toute première installation.
        local tries, tk = 0, nil
        tk = C_Timer.NewTicker(3, function()
            tries = tries + 1
            if (LDS.statsReady or tries >= 4) then LDS:Announce() end
            if LDS.announced or tries > 40 then tk:Cancel() end
        end)
        -- Battement : renvoie ses stats chaque minute si elles ont bougé (temps de jeu surtout).
        C_Timer.NewTicker(BEAT, function()
            if IsInGuild() and LDS:IsMember() and not sharePending then LDS:ShareStats(true) end
        end)

    elseif event == "TIME_PLAYED_MSG" then
        local total = tonumber(arg1)
        if total and not isSecret(arg1) then
            local first = not played.total
            played.total, played.at = total, GetTime()
            LDS:CheckWeek()
            local c = LDS:Char()
            -- Début de semaine inconnu (première connexion de la semaine, ou première fois avec la 1.5.0) :
            -- on garde le temps déjà compté cette semaine.
            if not c.playedStart then c.playedStart = math.max(0, total - (c.secW or 0)) end
            c.played = total
            LDS:StatsReady()
            if first then lastTitle = LDS:CurrentStats().title end
            if LDS.announced then LDS:QueueShare(1) else LDS:Announce() end
        end
        C_Timer.After(.5, unmuteChat)

    elseif event == "PLAYER_LEVEL_UP" then
        local lvl = tonumber(arg1) or UnitLevel("player") or 0
        local c = LDS:Char(); c.levelsT = (c.levelsT or 0) + 1
        local okMax, maxLvl = pcall(function() return GetMaxLevelForPlayerExpansion and GetMaxLevelForPlayerExpansion() end)
        maxLvl = (okMax and tonumber(maxLvl)) or 60
        if lvl % MAX_LEVEL_STEP == 0 or lvl == maxLvl then
            LDS:Exploit("level", lvl, lvl == maxLvl and ("atteint le niveau maximum (" .. lvl .. ") !") or ("atteint le niveau " .. lvl .. " !"))
        end
        LDS:QueueShare(1.5)   -- laisse au jeu le temps de mettre le niveau à jour

    elseif event == "PLAYER_DEAD" then
        LDS:Count("deaths")

    elseif event == "PLAYER_PVP_KILLS_CHANGED" then
        LDS:QueueShare(1)
        if LDS.Refresh then LDS:Refresh() end
    end
end)

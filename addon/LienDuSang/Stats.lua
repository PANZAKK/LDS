-- Lien du Sang <LDS> — statistiques et classements
-- Points de Sang (score général + titres), Niveaux, Victoires PvP (victoires honorables),
-- Temps de jeu (hors AFK) et Morts.

local LDS = _G.LDS

local WEEK   = 604800
local MONDAY = 345600            -- 1970-01-05 00:00 UTC était un lundi
local MAX_LEVEL_STEP = 10        -- exploit tous les 10 niveaux (+ niveau max)

LDS.POINTS = { level = 20, hk = 1, hour = 5, renfort = 10, org = 15, sign = 5 }

LDS.TITLES = {
    { 0,    "Recrue de sang" },
    { 100,  "Lame" },
    { 400,  "Croc" },
    { 1000, "Écorcheur" },
    { 2500, "Champion du Sang" },
}

LDS.BOARDS = {
    { key = "pts",    label = "Points de Sang", unit = "pts" },
    { key = "lvl",    label = "Niveaux",        unit = "niv." },
    { key = "hk",     label = "Victoires PvP",  unit = "VH" },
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

local function lifetimeHK()
    if not GetPVPLifetimeStats then return 0 end
    local ok, hk = pcall(GetPVPLifetimeStats)
    return (ok and tonumber(hk)) or 0
end

------------------------------------------------------------------------
-- Fiche du personnage
------------------------------------------------------------------------
local function blank()
    return { week = LDS:WeekId(), bank = 0,
             hkStart = lifetimeHK(), lvlStart = UnitLevel("player"),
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

function LDS:WeekPoints(c, hkW, lvlW)
    local P = LDS.POINTS
    return lvlW * P.level + hkW * P.hk + math.floor(c.secW / 3600) * P.hour
         + c.renfortW * P.renfort + c.orgW * P.org + c.signW * P.sign
end

function LDS:CurrentStats()
    local c = LDS:Char()
    local hkT = lifetimeHK()
    local level = UnitLevel("player") or 0
    local hkW = math.max(0, hkT - (c.hkStart or hkT))
    local lvlW = math.max(0, level - (c.lvlStart or level))
    local ptsW = LDS:WeekPoints(c, hkW, lvlW)
    local ptsT = (c.bank or 0) + ptsW
    local _, classFile = UnitClass("player")
    return {
        name = LDS.Short(LDS:MyDisplay()), full = LDS:Me(), class = classFile or "", level = level, week = c.week,
        lvlW = lvlW, hkW = hkW, hkT = hkT, secW = c.secW, secT = c.secT,
        deathsW = c.deathsW, deathsT = c.deathsT, ptsW = ptsW, ptsT = ptsT,
        title = LDS:TitleFor(ptsT), t = now(),
    }
end

-- Changement de semaine : on « met en banque » les points et on remet à zéro.
function LDS:CheckWeek()
    local c = LDS:Char()
    local wk = LDS:WeekId()
    if c.week == wk then return end
    local s = LDS:CurrentStats()
    c.bank = (c.bank or 0) + s.ptsW
    c.week, c.hkStart, c.lvlStart = wk, lifetimeHK(), UnitLevel("player")
    c.secW, c.deathsW, c.renfortW, c.orgW, c.signW = 0, 0, 0, 0, 0
end

function LDS:Count(field, delta)
    LDS:CheckWeek()
    local c = LDS:Char()
    delta = delta or 1
    c[field .. "W"] = math.max(0, (c[field .. "W"] or 0) + delta)
    c[field .. "T"] = math.max(0, (c[field .. "T"] or 0) + delta)
    -- La guilde voit le changement dans les secondes qui suivent.
    LDS:QueueShare(3)
    if LDS.Refresh then LDS:Refresh() end
end

------------------------------------------------------------------------
-- Partage avec la guilde
------------------------------------------------------------------------
local lastTitle
local SHARE_EVERY = 300   -- partage régulier (secondes) ; les changements partent aussitôt
local SHARE_GAP = 8       -- au plus un envoi toutes les 8 secondes
local lastShare, sharePending = -SHARE_GAP, false

-- Programme un envoi des stats dans « delay » secondes, sans jamais en empiler plusieurs.
function LDS:QueueShare(delay)
    if sharePending or not (IsInGuild() and LDS:IsMember()) then return end
    sharePending = true
    local wait = math.max(delay or 3, SHARE_GAP - (GetTime() - lastShare), 0)
    C_Timer.After(wait, function()
        sharePending = false
        if IsInGuild() and LDS:IsMember() then LDS:ShareStats() end
    end)
end

function LDS:ShareStats()
    lastShare = GetTime()
    LDS:CheckWeek()
    local s = LDS:CurrentStats()
    LDS:StoreBoard(s.full, s)
    LDS:Send("ST", s.class, s.level, s.week, s.lvlW, s.hkW, s.hkT, s.secW, s.secT, s.deathsW, s.deathsT, s.ptsW, s.ptsT, LDS:Me(), LDS.VERSION)
    -- Nouveau titre de Sang ?
    if lastTitle and lastTitle ~= s.title then
        LDS:Exploit("title", s.title, "devient " .. s.title .. " !")
    end
    lastTitle = s.title
end

function LDS:StoreBoard(full, s)
    LDS_DB.board = LDS_DB.board or {}
    local mine = LDS:IsMe(full)
    if mine then full = LDS:Me() end
    s.full = full
    s.name = LDS.Short(mine and LDS:MyDisplay() or full)
    s.title = LDS:TitleFor(tonumber(s.ptsT) or 0)
    LDS_DB.board[LDS:Key(full)] = s
end

function LDS:OnStats(sender, class, level, week, lvlW, hkW, hkT, secW, secT, dW, dT, ptsW, ptsT)
    local n = tonumber
    LDS:StoreBoard(sender, {
        class = class, level = n(level) or 0, week = n(week) or 0, lvlW = n(lvlW) or 0, hkW = n(hkW) or 0, hkT = n(hkT) or 0,
        secW = n(secW) or 0, secT = n(secT) or 0, deathsW = n(dW) or 0, deathsT = n(dT) or 0,
        ptsW = n(ptsW) or 0, ptsT = n(ptsT) or 0, t = now(),
    })
    if LDS.Refresh then LDS:Refresh() end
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
    if #text > 200 then text = text:sub(1, 200) end
    if toGuild then LDS:GuildChat(text) end
    if toDiscord then
        LDS:Send("MSG", text)
        LDS:Log("msg", { from = LDS:Me(), text = text })
        LDS:Print("Message prévu pour Discord (envoyé au prochain /reload du joueur qui fait tourner le pont).")
    end
end

function LDS:OnMessage(sender, text)
    if LDS:IsMe(sender) or not text then return end
    LDS:Log("msg", { id = "msg-" .. sender .. "-" .. now(), from = sender, text = text })
end

------------------------------------------------------------------------
-- Événements de jeu
------------------------------------------------------------------------
local f = CreateFrame("Frame")
LDS.SafeRegister(f, "PLAYER_LOGIN", "PLAYER_LEVEL_UP", "PLAYER_DEAD", "PLAYER_PVP_KILLS_CHANGED")
f:SetScript("OnEvent", function(_, event, arg1)
    if event == "PLAYER_LOGIN" then
        LDS:CheckWeek()
        lastTitle = LDS:CurrentStats().title
        -- Temps connecté (hors AFK), compté par minute.
        C_Timer.NewTicker(60, function()
            if not UnitIsAFK("player") then
                LDS:CheckWeek()
                local c = LDS:Char()
                c.secW, c.secT = c.secW + 60, c.secT + 60
            end
        end)
        -- Partage régulier avec la guilde.
        C_Timer.After(25, function() if IsInGuild() and LDS:IsMember() then LDS:ShareStats(); LDS:Send("STREQ") end end)
        C_Timer.NewTicker(SHARE_EVERY, function() LDS:QueueShare(0) end)

    elseif event == "PLAYER_LEVEL_UP" then
        local lvl = tonumber(arg1) or UnitLevel("player") or 0
        local c = LDS:Char(); c.levelsT = (c.levelsT or 0) + 1
        local okMax, maxLvl = pcall(function() return GetMaxLevelForPlayerExpansion and GetMaxLevelForPlayerExpansion() end)
        maxLvl = (okMax and tonumber(maxLvl)) or 60
        if lvl % MAX_LEVEL_STEP == 0 or lvl == maxLvl then
            LDS:Exploit("level", lvl, lvl == maxLvl and ("atteint le niveau maximum (" .. lvl .. ") !") or ("atteint le niveau " .. lvl .. " !"))
        end
        LDS:QueueShare(2)

    elseif event == "PLAYER_DEAD" then
        LDS:Count("deaths")

    elseif event == "PLAYER_PVP_KILLS_CHANGED" then
        LDS:QueueShare(3)
        if LDS.Refresh then LDS:Refresh() end
    end
end)

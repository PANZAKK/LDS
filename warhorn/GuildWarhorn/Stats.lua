-- Guild Warhorn — statistiques et classements
-- Renommée (score général + titres), Montée (niveaux), Chasseur (victoires honorables),
-- Fidèle (temps de jeu) et Lanterne rouge (morts).

local GW = _G.GuildWarhorn
local L = GW.L

local WEEK   = 604800
local MONDAY = 345600            -- 1970-01-05 00:00 UTC était un lundi
local LEVEL_STEP = 10            -- exploit tous les 10 niveaux (+ niveau max)

GW.POINTS = { level = 20, hk = 1, hour = 5, renfort = 10, org = 15, sign = 5 }

-- Seuils des titres (points au total). Les noms sont traduits à l'affichage.
GW.TITLES = {
    { 0,    "Recrue" },
    { 100,  "Soldat" },
    { 400,  "Vétéran" },
    { 1000, "Champion" },
    { 2500, "Légende" },
}

GW.BOARDS = {
    { key = "pts",    label = "Renommée" },
    { key = "lvl",    label = "Montée" },
    { key = "hk",     label = "Chasseur" },
    { key = "sec",    label = "Fidèle" },
    { key = "deaths", label = "Lanterne rouge" },
}

local now = GW.Now

function GW:WeekId(t) return math.floor(((t or now()) - MONDAY) / WEEK) end
function GW:WeekStart() return MONDAY + GW:WeekId() * WEEK end

function GW:TitleIndex(points)
    local idx = 1
    for i, tt in ipairs(GW.TITLES) do if (tonumber(points) or 0) >= tt[1] then idx = i end end
    return idx
end
function GW:TitleFor(points) return L[GW.TITLES[GW:TitleIndex(points)][2]] end

local function lifetimeHK()
    if not GetPVPLifetimeStats then return 0 end
    local ok, hk = pcall(GetPVPLifetimeStats)
    if not ok or GW.IsSecret(hk) then return 0 end
    return tonumber(hk) or 0
end

------------------------------------------------------------------------
-- Fiche du personnage
------------------------------------------------------------------------
local function blank()
    return { week = GW:WeekId(), bank = 0,
             hkStart = lifetimeHK(), lvlStart = UnitLevel("player"),
             secW = 0, secT = 0, deathsW = 0, deathsT = 0,
             renfortW = 0, renfortT = 0, orgW = 0, orgT = 0, signW = 0, signT = 0, levelsT = 0 }
end

function GW:Char()
    local me = GW:Key(GW:Me())
    GuildWarhornDB.chars = GuildWarhornDB.chars or {}
    local c = GuildWarhornDB.chars[me]
    if not c then c = blank(); GuildWarhornDB.chars[me] = c end
    return c
end

function GW:WeekPoints(c, hkW, lvlW)
    local P = GW.POINTS
    return lvlW * P.level + hkW * P.hk + math.floor((c.secW or 0) / 3600) * P.hour
         + (c.renfortW or 0) * P.renfort + (c.orgW or 0) * P.org + (c.signW or 0) * P.sign
end

function GW:CurrentStats()
    local c = GW:Char()
    local hkT = lifetimeHK()
    local level = UnitLevel("player") or 0
    local hkW = math.max(0, hkT - (c.hkStart or hkT))
    local lvlW = math.max(0, level - (c.lvlStart or level))
    local ptsW = GW:WeekPoints(c, hkW, lvlW)
    local ptsT = (c.bank or 0) + ptsW
    local _, classFile = UnitClass("player")
    return {
        name = GW.Short(GW:MyDisplay()), full = GW:Me(), class = classFile or "", level = level, week = c.week,
        lvlW = lvlW, hkW = hkW, hkT = hkT, secW = c.secW or 0, secT = c.secT or 0,
        deathsW = c.deathsW or 0, deathsT = c.deathsT or 0, ptsW = ptsW, ptsT = ptsT, t = now(),
    }
end

-- Changement de semaine : on « met en banque » les points et on remet à zéro.
function GW:CheckWeek()
    local c = GW:Char()
    local wk = GW:WeekId()
    if c.week == wk then return end
    local s = GW:CurrentStats()
    c.bank = (c.bank or 0) + s.ptsW
    c.week, c.hkStart, c.lvlStart = wk, lifetimeHK(), UnitLevel("player")
    c.secW, c.deathsW, c.renfortW, c.orgW, c.signW = 0, 0, 0, 0, 0
end

function GW:Count(field, delta)
    GW:CheckWeek()
    local c = GW:Char()
    delta = delta or 1
    c[field .. "W"] = math.max(0, (c[field .. "W"] or 0) + delta)
    c[field .. "T"] = math.max(0, (c[field .. "T"] or 0) + delta)
end

------------------------------------------------------------------------
-- Partage avec la guilde
------------------------------------------------------------------------
local lastTitle

function GW:ShareStats()
    if not IsInGuild() then return end
    GW:CheckWeek()
    local s = GW:CurrentStats()
    GW:StoreBoard(s.full, s)
    GW:Send("ST", s.class, s.level, s.week, s.lvlW, s.hkW, s.hkT, s.secW, s.secT, s.deathsW, s.deathsT, s.ptsW, s.ptsT, GW:Me())
    -- Nouveau titre ?
    local idx = GW:TitleIndex(s.ptsT)
    if lastTitle and lastTitle ~= idx then GW:Exploit("title", idx) end
    lastTitle = idx
end

function GW:StoreBoard(full, s)
    local board = GW:G().board
    local mine = GW:IsMe(full)
    if mine then full = GW:Me() end
    s.full = full
    s.name = GW.Short(mine and GW:MyDisplay() or full)
    board[GW:Key(full)] = s
end

function GW:OnStats(sender, class, level, week, lvlW, hkW, hkT, secW, secT, dW, dT, ptsW, ptsT)
    local n = tonumber
    GW:StoreBoard(sender, {
        class = class, level = n(level) or 0, week = n(week) or 0, lvlW = n(lvlW) or 0, hkW = n(hkW) or 0, hkT = n(hkT) or 0,
        secW = n(secW) or 0, secT = n(secT) or 0, deathsW = n(dW) or 0, deathsT = n(dT) or 0,
        ptsW = n(ptsW) or 0, ptsT = n(ptsT) or 0, t = now(),
    })
    if GW.Refresh then GW:Refresh() end
end

-- Classement trié pour une catégorie ("pts", "lvl", "hk", "sec", "deaths") et une période ("W" ou "T").
function GW:Ranking(key, period)
    if not IsInGuild() then return {} end
    GW:CheckWeek()
    GW:StoreBoard(GW:Me(), GW:CurrentStats())   -- sa propre ligne toujours à jour
    local wk = GW:WeekId()
    local field = (key == "lvl" and period == "T") and "level" or (key .. period)
    local board = GW:G().board
    local mineKey = GW:Key(GW:Me())
    -- Une seule ligne par joueur, même si d'anciennes données avaient un doublon.
    local byKey = {}
    for k, s in pairs(board) do
        if type(s) == "table" then
            local full = s.full or k
            local isMe = GW:IsMe(full)
            if isMe then full = GW:Me() end
            local key = GW:Key(full)
            local cur = byKey[key]
            if not cur or (isMe and s == board[mineKey]) or (not (cur.isMe and cur.s == board[mineKey]) and (tonumber(s.t) or 0) > (tonumber(cur.s.t) or 0)) then
                byKey[key] = { s = s, full = full, isMe = isMe }
            end
        end
    end
    local list = {}
    for _, item in pairs(byKey) do
        local s, full = item.s, item.full
        local v = tonumber(s[field]) or 0
        if period == "W" and s.week ~= wk then v = 0 end
        table.insert(list, { full = full, name = GW.Short(item.isMe and GW:MyDisplay() or full), class = s.class, value = v,
            title = GW:TitleFor(s.ptsT), level = s.level })
    end
    table.sort(list, function(a, b) if a.value == b.value then return a.name < b.name end return a.value > b.value end)
    return list
end

-- Membres qui ont l'addon : vus cette session ou classés dans cette guilde.
function GW:HasAddon(full)
    local k = GW:Key(full)
    if GW:IsMe(full) then return true end
    if GW.users and GW.users[k] then return true end
    local s = GW:G().board[k]
    return s ~= nil and (now() - (tonumber(s.t) or 0)) < 30 * 86400
end

------------------------------------------------------------------------
-- Exploits (envoyés sous forme de code, traduits chez chacun)
------------------------------------------------------------------------
function GW:ExploitText(kind, value)
    local v = tonumber(value) or 0
    if kind == "level" then return string.format(L["atteint le niveau %d !"], v)
    elseif kind == "maxlevel" then return string.format(L["atteint le niveau maximum (%d) !"], v)
    elseif kind == "title" then
        local t = GW.TITLES[v]
        return t and string.format(L["devient %s !"], L[t[2]]) or nil
    end
    return nil
end

function GW:Exploit(kind, value)
    if not IsInGuild() then return end
    GW:Send("EXP", kind, value)
    local text = GW:ExploitText(kind, value)
    if text then GW:Print("|cffffd200" .. L["Exploit :"] .. "|r " .. GW.Short(GW:MyDisplay()) .. " " .. text) end
end

function GW:OnExploit(sender, kind, value)
    if GW:IsMe(sender) then return end
    local text = GW:ExploitText(kind, value)
    if text and GuildWarhornDB.settings.alerts.exploits then
        GW:Print("|cffffd200" .. L["Exploit :"] .. "|r " .. GW.Short(sender) .. " " .. text)
    end
end

------------------------------------------------------------------------
-- Événements de jeu
------------------------------------------------------------------------
local f = CreateFrame("Frame")
GW.SafeRegister(f, "PLAYER_LOGIN", "PLAYER_LEVEL_UP", "PLAYER_DEAD", "PLAYER_PVP_KILLS_CHANGED")
f:SetScript("OnEvent", function(_, event, arg1)
    if event == "PLAYER_LOGIN" then
        GW:CheckWeek()
        lastTitle = GW:TitleIndex(GW:CurrentStats().ptsT)
        -- Temps de jeu (hors AFK), compté par minute.
        C_Timer.NewTicker(60, function()
            if not UnitIsAFK("player") then
                GW:CheckWeek()
                local c = GW:Char()
                c.secW, c.secT = (c.secW or 0) + 60, (c.secT or 0) + 60
            end
        end)
        -- Partage régulier avec la guilde.
        C_Timer.After(25, function() if IsInGuild() then GW:ShareStats(); GW:Send("STREQ") end end)
        C_Timer.NewTicker(600, function() if IsInGuild() then GW:ShareStats() end end)

    elseif event == "PLAYER_LEVEL_UP" then
        local lvl = tonumber(arg1) or UnitLevel("player") or 0
        local c = GW:Char(); c.levelsT = (c.levelsT or 0) + 1
        local okMax, maxLvl = pcall(function() return GetMaxLevelForPlayerExpansion and GetMaxLevelForPlayerExpansion() end)
        maxLvl = (okMax and tonumber(maxLvl)) or 60
        if lvl == maxLvl then GW:Exploit("maxlevel", lvl)
        elseif lvl % LEVEL_STEP == 0 then GW:Exploit("level", lvl) end
        C_Timer.After(2, function() if IsInGuild() then GW:ShareStats() end end)

    elseif event == "PLAYER_DEAD" then
        GW:Count("deaths")

    elseif event == "PLAYER_PVP_KILLS_CHANGED" then
        if GW.Refresh then GW:Refresh() end
    end
end)

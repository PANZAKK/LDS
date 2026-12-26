-- Lien du Sang <LDS> — vie du classement :
-- nouvelle version disponible, petites notifications, tableau d'honneur, bilan de la semaine
-- et objectif de guilde.

local LDS = _G.LDS

local WEEK, MONDAY = 604800, 345600
local KEEP_WEEKS = 12                 -- semaines gardées au tableau d'honneur
local FIELDS = { "pts", "lvl", "hk", "sec", "deaths" }

local function now() return GetServerTime and GetServerTime() or time() end
local function label(key)
    for _, b in ipairs(LDS.BOARDS) do if b.key == key then return b.label end end
    return key
end
local function gold(text) return "|cffffd200" .. text .. "|r" end
local function ord(n) return n == 1 and "1er" or (n .. "e") end

function LDS:WeekStart(wk) return MONDAY + (wk or LDS:WeekId()) * WEEK end

-- Valeur lisible : « 1 240 pts », « 12,5 h », « 37 VH »…
function LDS:FormatValue(key, v)
    v = tonumber(v) or 0
    local function group(n)
        local s = tostring(math.floor(n))
        return (s:reverse():gsub("(%d%d%d)", "%1 "):reverse():gsub("^ ", ""))
    end
    if key == "sec" then
        local int, dec = string.format("%.1f", v / 3600):match("^(%d+)%.(%d)$")
        return group(tonumber(int) or 0) .. "," .. (dec or "0") .. " h"
    end
    local unit = ({ pts = " pts", lvl = " niv.", hk = " VH", deaths = " morts" })[key] or ""
    return group(v) .. unit
end

------------------------------------------------------------------------
-- Nouvelle version disponible
------------------------------------------------------------------------
local function parts(v)
    local t = {}
    for n in tostring(v or ""):gmatch("%d+") do t[#t + 1] = tonumber(n) end
    return t
end
-- a plus récente que b ?
function LDS.NewerVersion(a, b)
    local x, y = parts(a), parts(b)
    for i = 1, math.max(#x, #y) do
        local p, q = x[i] or 0, y[i] or 0
        if p ~= q then return p > q end
    end
    return false
end

function LDS:CheckVersion(v)
    if type(v) ~= "string" or not v:match("^%d+%.%d+[%.%d]*$") or #v > 12 then return end
    if not LDS.NewerVersion(v, LDS.VERSION) then return end
    if LDS.newer and not LDS.NewerVersion(v, LDS.newer) then return end
    LDS.newer = v
    if not LDS.newerTold then
        LDS.newerTold = true
        C_Timer.After(3, function()
            LDS:Print(gold("Nouvelle version de l'addon disponible : " .. LDS.newer .. "|r (tu as " .. LDS.VERSION .. ")."
                .. " Mets-la à jour avec l'appli CurseForge ou l'installateur : |cffffffff" .. LDS.SITE .. "telecharger/|r"))
        end)
    end
    if LDS.Refresh then LDS:Refresh() end
end

------------------------------------------------------------------------
-- Tableau d'honneur : les chiffres de chaque semaine, gardés au fil de l'eau
------------------------------------------------------------------------
local function Honor()
    LDS_DB.honor = LDS_DB.honor or {}
    return LDS_DB.honor
end

-- Records de la guilde : la meilleure semaine jamais vue dans chaque catégorie (gardés pour toujours).
local function bumpRecord(wk, full, name, class, field, v)
    LDS_DB.records = LDS_DB.records or {}
    local r = LDS_DB.records[field]
    if (tonumber(v) or 0) > 0 and (not r or v > (tonumber(r.v) or 0)) then
        LDS_DB.records[field] = { v = v, full = full, n = name, c = class, wk = wk }
        return true
    end
end

function LDS:Records() return LDS_DB.records or {} end

-- Les chiffres d'une semaine ne font que monter : pour les autres, on garde le plus grand connu
-- (une donnée relayée plus ancienne ne fait rien baisser). Pour soi, la valeur actuelle.
local function record(wk, full, name, class, field, v, exact)
    local h = Honor()
    local w = h[wk]; if not w then w = { players = {} }; h[wk] = w end
    local k = LDS:Key(full)
    local p = w.players[k]; if not p then p = {}; w.players[k] = p end
    p.full, p.n = full, name or p.n or LDS.Short(full)
    if class and class ~= "" then p.c = class end
    v = tonumber(v) or 0
    if exact or v > (p[field] or 0) then
        p[field] = v
        bumpRecord(wk, full, p.n, p.c, field, v)
        return true
    end
    return false
end

function LDS:RecordWeek(full, s)
    local wk, cur = tonumber(s.week), LDS:WeekId()
    if not wk or wk > cur or wk < cur - KEEP_WEEKS then return end
    local mine = LDS:IsMe(full)
    for _, f in ipairs(FIELDS) do record(wk, full, s.name, s.class, f, s[f .. "W"], mine) end
end

-- Podium (3 premiers) d'une semaine pour une catégorie.
function LDS:HonorPodium(wk, key)
    local w = Honor()[wk]
    local list = {}
    if w then
        for _, p in pairs(w.players) do
            local v = tonumber(p[key]) or 0
            if v > 0 then list[#list + 1] = { full = p.full, name = LDS:IsMe(p.full) and LDS.Short(LDS:MyDisplay()) or p.n, class = p.c, value = v } end
        end
    end
    table.sort(list, function(a, b) if a.value == b.value then return a.name < b.name end return a.value > b.value end)
    while #list > 3 do table.remove(list) end
    return list
end

-- Semaines terminées gardées, de la plus récente à la plus ancienne.
function LDS:HonorWeeks()
    local cur, weeks = LDS:WeekId(), {}
    for wk in pairs(Honor()) do if type(wk) == "number" and wk < cur then weeks[#weeks + 1] = wk end end
    table.sort(weeks, function(a, b) return a > b end)
    return weeks
end

-- Nombre de premières places (toutes catégories sauf les morts) gagnées par un joueur.
function LDS:HonorWins(full)
    local n = 0
    for _, wk in ipairs(LDS:HonorWeeks()) do
        for _, key in ipairs({ "pts", "lvl", "hk", "sec" }) do
            local top = LDS:HonorPodium(wk, key)[1]
            if top and LDS:Key(top.full) == LDS:Key(full) then n = n + 1 end
        end
    end
    return n
end

-- Ménage du tableau d'honneur : on garde les 12 dernières semaines avec tous les joueurs
-- (courbes des fiches et du site), et les records d'avant.
function LDS:CompactHonor()
    local h, cur = Honor(), LDS:WeekId()
    -- Records : tout ce qui est déjà au tableau d'honneur compte (avant le ménage).
    for wk, w in pairs(h) do
        if type(wk) == "number" and type(w) == "table" then
            for _, p in pairs(w.players or {}) do
                for _, f in ipairs(FIELDS) do bumpRecord(wk, p.full, p.n, p.c, f, tonumber(p[f]) or 0) end
            end
        end
    end
    for wk, w in pairs(h) do
        if type(wk) ~= "number" or wk < cur - KEEP_WEEKS then h[wk] = nil end
    end
    LDS:UpdateBadges(true)
end

------------------------------------------------------------------------
-- Badges : petits succès gagnés pendant une semaine (gardés pour toujours).
------------------------------------------------------------------------
LDS.BADGES = {
    { id = "centurion",  name = "Centurion",  desc = "100 victoires PvP en une semaine" },
    { id = "marathon",   name = "Marathon",   desc = "20 h de jeu en une semaine" },
    { id = "fusee",      name = "Fusée",      desc = "5 niveaux gagnés en une semaine" },
    { id = "increvable", name = "Increvable", desc = "Une semaine entière sans mourir (5 h de jeu au moins)" },
    { id = "champion",   name = "Champion",   desc = "1er du classement Général d'une semaine" },
    { id = "pilier",     name = "Pilier",     desc = "Sur un podium 4 semaines de suite" },
    { id = "fidele",     name = "Fidèle",     desc = "4 semaines avec au moins 1 h de jeu" },
    { id = "veteran",    name = "Vétéran",    desc = "12 semaines avec au moins 1 h de jeu" },
    { id = "artisan",    name = "Artisan",    desc = "10 demandes de métier livrées" },
    { id = "maitreartisan", name = "Maître artisan", desc = "50 demandes de métier livrées" },
    { id = "maitrise",   name = "Maîtrise",   desc = "300 dans un métier" },
}
local BADGE = {}
for _, b in ipairs(LDS.BADGES) do BADGE[b.id] = b end

local function award(k, full, name, id, wk, silent)
    LDS_DB.badges = LDS_DB.badges or {}
    local mine = LDS_DB.badges[k]
    if not mine then mine = { full = full, n = name, got = {} }; LDS_DB.badges[k] = mine end
    if mine.got[id] then return end
    mine.got[id] = wk
    if silent then return end
    -- Son propre badge : annoncé à la guilde (et sur Discord), une seule fois. Gagné juste après la connexion :
    -- annoncé un peu plus tard (avant, ces badges-là n'étaient jamais annoncés).
    if LDS:IsMe(full) and LDS.Exploit then
        local text = "obtient le badge « " .. BADGE[id].name .. " » (" .. BADGE[id].desc:lower() .. ") !"
        if GetTime() >= LDS.notesFrom then LDS:Exploit("badge", id, text)
        else LDS.pendingBadges = LDS.pendingBadges or {}; table.insert(LDS.pendingBadges, { id = id, text = text }) end
    end
end

-- Badge gagné hors du tableau d'honneur (Atelier).
function LDS:AwardBadge(who, id, silent)
    if not who or who == "" or not BADGE[id] then return end
    local full = LDS:IsMe(who) and LDS:Me() or who
    award(LDS:Key(full), full, LDS.Short(LDS:IsMe(who) and LDS:MyDisplay() or who), id, LDS:WeekId(), silent)
end

function LDS:FlushBadges()
    if not LDS.pendingBadges or #LDS.pendingBadges == 0 then return end
    if GetTime() < LDS.notesFrom then
        local wait = LDS.notesFrom - GetTime()
        return C_Timer.After((wait < 3600 and wait or 60) + 2, function() LDS:FlushBadges() end)
    end
    for i, b in ipairs(LDS.pendingBadges) do
        C_Timer.After((i - 1) * 2, function() LDS:Exploit("badge", b.id, b.text) end)
    end
    LDS.pendingBadges = {}
end

local lastBadges = -math.huge
function LDS:UpdateBadges(force)
    if not force and GetTime() - lastBadges < 60 then return end
    lastBadges = GetTime()
    local h, cur = Honor(), LDS:WeekId()
    local weeks = {}
    for wk in pairs(h) do if type(wk) == "number" then weeks[#weeks + 1] = wk end end
    table.sort(weeks)
    local streak, active = {}, {}
    for _, wk in ipairs(weeks) do
        local done = wk < cur
        local onPodium = {}
        if done then
            for _, key in ipairs({ "pts", "lvl", "hk", "sec" }) do
                for rank, e in ipairs(LDS:HonorPodium(wk, key)) do
                    onPodium[LDS:Key(e.full)] = true
                    if key == "pts" and rank == 1 then award(LDS:Key(e.full), e.full, e.name, "champion", wk) end
                end
            end
        end
        for k, p in pairs(h[wk].players or {}) do
            local full, name = p.full or k, p.n
            if (tonumber(p.hk) or 0) >= 100 then award(k, full, name, "centurion", wk) end
            if (tonumber(p.sec) or 0) >= 20 * 3600 then award(k, full, name, "marathon", wk) end
            if (tonumber(p.lvl) or 0) >= 5 then award(k, full, name, "fusee", wk) end
            if done and (tonumber(p.sec) or 0) >= 5 * 3600 and (tonumber(p.deaths) or 0) == 0 then award(k, full, name, "increvable", wk) end
            if (tonumber(p.sec) or 0) >= 3600 then
                active[k] = (active[k] or 0) + 1
                if active[k] >= 4 then award(k, full, name, "fidele", wk) end
                if active[k] >= 12 then award(k, full, name, "veteran", wk) end
            end
        end
        if done then
            for k in pairs(onPodium) do
                local s = streak[k]
                streak[k] = { n = (s and s.last == wk - 1) and s.n + 1 or 1, last = wk }
                if streak[k].n >= 4 then local p = h[wk].players[k]; award(k, p and p.full or k, p and p.n, "pilier", wk) end
            end
        end
    end
end

-- Badges d'un joueur : liste de { id, name, desc, wk }.
function LDS:BadgesOf(full)
    local out, k = {}, LDS:Key(full)
    local rec = LDS_DB.badges and (LDS_DB.badges[k] or (LDS:IsMe(full) and LDS_DB.badges[LDS:Key(LDS:Me())]))
    if rec then
        for _, b in ipairs(LDS.BADGES) do
            if rec.got[b.id] then out[#out + 1] = { id = b.id, name = b.name, desc = b.desc, wk = rec.got[b.id] } end
        end
    end
    return out
end

------------------------------------------------------------------------
-- Bilan de la semaine (dans la discussion, une fois par semaine, à la première connexion)
------------------------------------------------------------------------
function LDS:ShowRecap(force)
    local last = LDS:WeekId() - 1
    if not force and LDS_DB.recapShown == last then return end
    local lines = {}
    for _, key in ipairs({ "pts", "lvl", "hk", "sec", "deaths" }) do
        local pod = LDS:HonorPodium(last, key)
        if #pod > 0 then
            local t = {}
            for i, e in ipairs(pod) do t[#t + 1] = ord(i) .. " " .. e.name .. " (" .. LDS:FormatValue(key, e.value) .. ")" end
            lines[#lines + 1] = gold(label(key)) .. " : " .. table.concat(t, ", ")
        end
    end
    if #lines == 0 then
        if force then LDS:Print("Pas encore de bilan : le premier arrive lundi, à la fin de la semaine.") end
        return
    end
    LDS_DB.recapShown = last
    local s = LDS:WeekStart(last)
    LDS:Print(gold("Bilan de la semaine du " .. date("%d/%m", s) .. " au " .. date("%d/%m", s + 6 * 86400)) .. " — tableau d'honneur dans Classement.")
    for _, l in ipairs(lines) do LDS:Print(l) end
end

------------------------------------------------------------------------
-- Petites notifications : « Zul te dépasse », « tu passes 3e », objectif atteint
------------------------------------------------------------------------
local NOTE_KEYS = { "pts", "lvl", "hk", "sec" }   -- pas les morts : être dépassé n'y est pas une mauvaise nouvelle
local NOTE_GAP = 300                               -- au plus une notification par catégorie toutes les 5 minutes
local prev, prevWeek, lastNote = {}, nil, {}
local checkPending = false
LDS.notesFrom = math.huge   -- les notifications démarrent une minute après l'annonce de connexion

local function notify(text)
    LDS:Print(gold(text))
    if not LDS:AlertsQuiet() and UIErrorsFrame and UIErrorsFrame.AddMessage then
        UIErrorsFrame:AddMessage(text, 1, .82, 0)
    end
end

function LDS:CheckRanks()
    local wk = LDS:WeekId()
    if prevWeek ~= wk then prev, prevWeek = {}, wk end
    local live = LDS_DB.settings.alerts.rankNotes ~= false and GetTime() >= LDS.notesFrom
    for _, key in ipairs(NOTE_KEYS) do
        local list = LDS:Ranking(key, "W")
        local above, pos, val = {}, nil, 0
        for i, e in ipairs(list) do
            if LDS:IsMe(e.full) then pos, val = i, e.value; break end
            if e.value > 0 then above[LDS:Key(e.full)] = e.name end
        end
        local before = prev[key]
        if live and before and pos and val > 0 and pos <= 10 and GetTime() - (lastNote[key] or -NOTE_GAP) >= NOTE_GAP then
            local passedBy, passed
            for k, name in pairs(above) do if not before.above[k] then passedBy = name end end
            for k, name in pairs(before.above) do if not above[k] then passed = name end end
            if passedBy and pos > before.pos then
                lastNote[key] = GetTime()
                notify(passedBy .. " te dépasse en " .. label(key) .. " : tu es " .. ord(pos) .. " cette semaine.")
            elseif passed and pos < before.pos then
                lastNote[key] = GetTime()
                notify("Tu dépasses " .. passed .. " en " .. label(key) .. " : tu es " .. ord(pos) .. " cette semaine !")
            end
        end
        prev[key] = { pos = pos or math.huge, above = above }
    end
    LDS:CheckGoal()
    LDS:UpdateBadges()
    if LDS.UpdateMiniBar then LDS:UpdateMiniBar() end
end

function LDS:QueueRankCheck()
    if checkPending then return end
    checkPending = true
    C_Timer.After(3, function() checkPending = false; LDS:CheckRanks() end)
end

-- Titre suivant : nom et points qui manquent (nil si titre maximum).
function LDS:NextTitle(points)
    points = tonumber(points) or 0
    for _, tt in ipairs(LDS.TITLES) do
        if points < tt[1] then return tt[2], tt[1] - points, tt[1] end
    end
end

------------------------------------------------------------------------
-- Objectif de guilde de la semaine
------------------------------------------------------------------------
LDS.GOAL_DEFAULT = { key = "pts", target = 2000 }
local VALID = { pts = true, lvl = true, hk = true, sec = true }
local GOAL_KEYS = { general = "pts", ["général"] = "pts", pts = "pts", points = "pts",
                    leveling = "lvl", niveaux = "lvl", niveau = "lvl", lvl = "lvl",
                    pvp = "hk", victoires = "hk", hk = "hk",
                    temps = "sec", heures = "sec", sec = "sec" }

-- Défi automatique : sans objectif fixé par un officier, un défi différent chaque semaine
-- (le même pour tout le monde, il dépend seulement du numéro de la semaine).
LDS.CHALLENGES = {
    { key = "pts", target = 2000 },
    { key = "hk",  target = 250 },
    { key = "lvl", target = 25 },
    { key = "sec", target = 100 * 3600 },
}
local GOAL_STEP = { pts = 50, hk = 10, lvl = 1, sec = 5 * 3600 }

-- Cible du défi : le total de la guilde la semaine d'avant + 10 %, arrondie, jamais sous le minimum
-- (même calcul que le site, scripts/sync_classement.py).
function LDS:AutoTargetFor(key, wk)
    wk = wk or LDS:WeekId()
    local minimum = 0
    for _, c in ipairs(LDS.CHALLENGES) do if c.key == key then minimum = c.target end end
    local prev = 0
    local w = Honor()[wk - 1]
    if w then for _, p in pairs(w.players or {}) do prev = prev + (tonumber(p[key]) or 0) end end
    local step = GOAL_STEP[key] or 1
    return math.ceil(math.max(minimum, prev * 1.1) / step) * step
end

-- Part de chacun dans l'objectif de la semaine : 0 à 100.
function LDS:GoalShare(full)
    local key, _, sum = LDS:Goal()
    local w = Honor()[LDS:WeekId()]
    local p = w and w.players and w.players[LDS:Key(full)]
    if not p or sum <= 0 then return 0 end
    return math.floor(100 * (tonumber(p[key]) or 0) / sum + .5)
end

-- Objectif en cours : catégorie, but, progression (somme de la guilde cette semaine), atteint ?,
-- et s'il s'agit du défi automatique.
function LDS:Goal()
    local wk = LDS:WeekId()
    local g = LDS_DB.goal
    local auto = not (g and g.wk == wk)
    if auto then
        local c = LDS.CHALLENGES[wk % #LDS.CHALLENGES + 1]
        g = { key = c.key, target = LDS:AutoTargetFor(c.key, wk) }
    end
    local sum = 0
    local w = Honor()[wk]
    if w then for _, p in pairs(w.players) do sum = sum + (tonumber(p[g.key]) or 0) end end
    return g.key, g.target, sum, sum >= g.target, auto
end

function LDS:GoalText(key, v)
    if key == "sec" then return math.floor((tonumber(v) or 0) / 3600) .. " h" end
    return (LDS:FormatValue(key, v):gsub(" niv%.$", " niveaux"):gsub(" VH$", " victoires"))
end

function LDS:CheckGoal()
    local key, target, sum, done, auto = LDS:Goal()
    local wk = LDS:WeekId()
    local quiet = LDS_DB.settings.alerts.rankNotes == false
    if done and LDS_DB.goalDone ~= wk and GetTime() >= LDS.notesFrom and not quiet then
        LDS_DB.goalDone = wk
        notify((auto and "Défi de la semaine réussi : " or "Objectif de guilde atteint : ") .. LDS:GoalText(key, target) .. " en " .. label(key) .. " !")
    elseif done and (GetTime() < LDS.notesFrom or quiet) then
        LDS_DB.goalDone = wk   -- déjà atteint avant la connexion : pas d'annonce
    end
end

function LDS:SetGoal(key, target)
    local g = { wk = LDS:WeekId(), key = key, target = target, by = LDS:Me(), t = now() }
    LDS_DB.goal = g
    LDS:Send("GOAL", g.wk, g.key, g.target, g.t)
    if LDS.Refresh then LDS:Refresh() end
end

function LDS:GoalCommand(rest)
    local cat, num = (rest or ""):lower():match("^(%S+)%s+(%d+)")
    local key, target = GOAL_KEYS[cat or ""], tonumber(num)
    if not key or not target or target <= 0 then
        local k, t, sum, _, auto = LDS:Goal()
        LDS:Print((auto and "Défi de la semaine : " or "Objectif de la semaine : ") .. LDS:GoalText(k, sum) .. " sur " .. LDS:GoalText(k, t) .. " en " .. label(k) .. ".")
        LDS:Print("Pour le changer (officiers) : /lds objectif general 2000 · leveling 40 · pvp 500 · temps 100")
        return
    end
    if not LDS:CanModerate() then return LDS:Print("Seuls les officiers peuvent changer l'objectif de la guilde.") end
    if key == "sec" then target = target * 3600 end
    LDS:SetGoal(key, target)
    LDS:Print("Nouvel objectif de la semaine : " .. LDS:GoalText(key, target) .. " en " .. label(key) .. ".")
end

------------------------------------------------------------------------
-- Messages de la guilde
------------------------------------------------------------------------
local H = LDS.handlers
local heard = {}   -- [« HOF:sem:cat » ou « GOAL:sem »] = GetTime() du dernier message entendu

H.GOAL = function(sender, wk, key, target, t)
    wk, target, t = LDS.Num(wk, 0, 1e6), LDS.Num(target, 1, 1e9), LDS.Num(t, 0, now() + 300) or 0
    if not (wk and target and target > 0) or not VALID[key or ""] then return end
    heard["GOAL:" .. wk] = GetTime()
    if wk ~= LDS:WeekId() then return end
    local g = LDS_DB.goal
    if g and g.wk == wk and (tonumber(g.t) or 0) >= t then return end
    LDS_DB.goal = { wk = wk, key = key, target = target, by = sender, t = t }
    if LDS.Refresh then LDS:Refresh() end
end

-- Podium d'une semaine passée : « HOF~semaine~catégorie~nom~classe~valeur~… » (3 joueurs au plus).
H.HOF = function(sender, wk, key, ...)
    wk = LDS.Num(wk, 0, 1e6)
    if not wk or not (VALID[key or ""] or key == "deaths") then return end
    heard["HOF:" .. wk .. ":" .. key] = GetTime()
    if wk >= LDS:WeekId() or wk < LDS:WeekId() - KEEP_WEEKS then return end
    local v = { ... }
    for i = 1, #v, 3 do
        local full, class, value = v[i], v[i + 1], LDS.Num(v[i + 2], 0, 1e10)
        if full and full ~= "" and value and not LDS:IsMe(full) then record(wk, full, LDS.Short(full), class, key, value) end
    end
end

-- À la connexion d'un membre : un seul membre (au hasard) lui envoie le podium de la semaine
-- dernière et l'objectif en cours. Les autres se taisent dès qu'ils l'entendent.
function LDS:RelayExtras()
    local since, last = GetTime(), LDS:WeekId() - 1
    local items = {}
    for _, key in ipairs(FIELDS) do
        local pod = LDS:HonorPodium(last, key)
        if #pod > 0 then items[#items + 1] = { id = "HOF:" .. last .. ":" .. key, key = key, pod = pod } end
    end
    local g = LDS_DB.goal
    if g and g.wk == LDS:WeekId() then items[#items + 1] = { id = "GOAL:" .. g.wk, goal = g } end
    if #items == 0 then return end
    C_Timer.After(4 + math.random() * 8, function()
        local i = 0
        for _, it in ipairs(items) do
            if not ((heard[it.id] or -1) >= since) then
                i = i + 1
                C_Timer.After((i - 1) * 1.2, function()
                    if (heard[it.id] or -1) >= since then return end
                    if it.goal then
                        LDS:Send("GOAL", it.goal.wk, it.goal.key, it.goal.target, it.goal.t)
                    else
                        local args = { "HOF", last, it.key }
                        for _, e in ipairs(it.pod) do
                            -- soi-même : sous le nom que la guilde voit (« Prénom Nom »)
                            args[#args + 1] = LDS:IsMe(e.full) and LDS:MyDisplay() or e.full
                            args[#args + 1] = e.class or ""; args[#args + 1] = e.value
                        end
                        LDS:Send(unpack(args))
                    end
                end)
            end
        end
    end)
end

------------------------------------------------------------------------
-- Rappel de sortie : 30 minutes avant une sortie où l'on est inscrit (ou qu'on organise).
------------------------------------------------------------------------
local REMIND_BEFORE = 30 * 60

local function signedUp(e)
    if LDS:IsMe(e.author) then return true end
    for who, on in pairs(e.signups or {}) do if on and LDS:IsMe(who) then return true end end
    return false
end

function LDS:CheckReminders()
    local t = now()
    LDS_DB.reminded = LDS_DB.reminded or {}
    for id, e in pairs(LDS_DB.events or {}) do
        local start = tonumber(e.time) or 0
        if start > t and start - t <= REMIND_BEFORE and not LDS_DB.reminded[id] and signedUp(e) then
            LDS_DB.reminded[id] = start
            local mins = math.max(1, math.floor((start - t) / 60 + .5))
            local text = "Sortie « " .. (e.title or "?") .. " » dans " .. mins .. " min"
                .. ((e.place and e.place ~= "") and (" · " .. e.place) or "") .. "."
            LDS:Print(gold(text))
            if RaidNotice_AddMessage and RaidWarningFrame and ChatTypeInfo then
                pcall(RaidNotice_AddMessage, RaidWarningFrame, "|c" .. LDS.HEX .. "LDS|r : " .. text, ChatTypeInfo["RAID_WARNING"])
            end
            if LDS_DB.settings.alerts.sound and PlaySound and SOUNDKIT then pcall(PlaySound, SOUNDKIT.READY_CHECK, "Master") end
        end
    end
    for id, st in pairs(LDS_DB.reminded) do if (tonumber(st) or 0) < t - 86400 then LDS_DB.reminded[id] = nil end end
end

------------------------------------------------------------------------
-- Fiche d'un joueur : ses chiffres, ses meilleures semaines et ses records.
------------------------------------------------------------------------
function LDS:PlayerCard(full)
    local k = LDS:Key(full)
    local mine = LDS:IsMe(full)
    if mine then LDS:Ranking("pts", "W") end   -- met ses propres chiffres à jour
    local s = LDS_DB.board and LDS_DB.board[mine and LDS:Key(LDS:Me()) or k]
    local best = {}
    for _, wk in ipairs(LDS:HonorWeeks()) do
        for _, key in ipairs(FIELDS) do
            for rank, e in ipairs(LDS:HonorPodium(wk, key)) do
                if LDS:Key(e.full) == k or (mine and LDS:IsMe(e.full)) then
                    best[#best + 1] = { wk = wk, key = key, rank = rank, value = e.value }
                end
            end
        end
    end
    table.sort(best, function(a, b) if a.rank ~= b.rank then return a.rank < b.rank end return a.wk > b.wk end)
    local recs = {}
    for key, r in pairs(LDS:Records()) do
        if LDS:Key(r.full or "") == k or (mine and LDS:IsMe(r.full)) then recs[#recs + 1] = { key = key, v = r.v, wk = r.wk } end
    end
    return {
        stats = s, wins = LDS:HonorWins(mine and LDS:Me() or full), best = best, records = recs,
        badges = LDS:BadgesOf(mine and LDS:Me() or full),
        name = s and s.name or (mine and LDS.Short(LDS:MyDisplay())) or LDS.Short(full),
    }
end

------------------------------------------------------------------------
-- Annonce d'une nouvelle version dans le chat de guilde : faite seulement par le maître de
-- guilde, à sa connexion, une seule fois par version et les premiers jours après la sortie.
------------------------------------------------------------------------
local ANNOUNCE_DAYS = 3
local lastVann = -math.huge

H.VANN = function(sender, version)
    if type(version) ~= "string" then return end
    lastVann = GetTime()
    if LDS:IsMe(sender) then return end
    if version == LDS.VERSION or LDS.NewerVersion(version, LDS.VERSION) then LDS_DB.versionAnnounced = LDS.VERSION end
end

function LDS:IsGuildMaster()
    if not IsInGuild() then return false end
    local ok, _, _, rankIndex = pcall(GetGuildInfo, "player")
    return ok and not (issecretvalue and issecretvalue(rankIndex)) and rankIndex == 0
end

-- La 1.5.1 faisait annoncer chaque officier à sa connexion. Quand un membre en 1.5.1 se connecte,
-- un membre à jour lui signale (message invisible) que l'annonce est déjà faite : il se tait.
do
    local helloOrig = H.HELLO
    H.HELLO = function(sender, version, ...)
        helloOrig(sender, version, ...)
        if version ~= "1.5.1" or LDS:IsMe(sender) then return end
        local asked = GetTime()
        C_Timer.After(2 + math.random() * 8, function()
            if lastVann >= asked then return end   -- un autre membre l'a déjà fait taire
            LDS:Send("VANN", LDS.VERSION)
        end)
    end
end

local function released()
    local y, m, d = tostring(LDS.RELEASED or ""):match("^(%d+)%-(%d+)%-(%d+)$")
    if not y then return nil end
    return time({ year = tonumber(y), month = tonumber(m), day = tonumber(d), hour = 12 })
end

function LDS:AnnounceVersion(tries)
    tries = tries or 0
    if LDS_DB.versionAnnounced == LDS.VERSION then return end
    if not (IsInGuild() and LDS:IsMember() and LDS:IsGuildMaster()) then return end
    local rel = released()
    if not rel or now() - rel > ANNOUNCE_DAYS * 86400 then LDS_DB.versionAnnounced = LDS.VERSION; return end
    -- Pas en combat ni en instance : on réessaie plus tard (10 minutes au plus).
    local inInst = IsInInstance and select(1, IsInInstance())
    if (InCombatLockdown and InCombatLockdown()) or inInst then
        if tries < 10 then C_Timer.After(60, function() LDS:AnnounceVersion(tries + 1) end) end
        return
    end
    C_Timer.After(2, function()
        if LDS_DB.versionAnnounced == LDS.VERSION then return end
        LDS_DB.versionAnnounced = LDS.VERSION
        LDS:Send("VANN", LDS.VERSION)
        LDS:GuildChat("[LDS] Nouvelle version de l'addon : " .. LDS.VERSION .. " (" .. (LDS.WHATSNEW or "nouveautés") .. ")."
            .. " Mets-la à jour avec l'appli CurseForge ou l'installateur : panzakk.github.io/LDS/telecharger, puis /reload.")
    end)
end

------------------------------------------------------------------------
-- Inviter les inscrits d'une sortie en un clic (organisateur ou officier). Au-delà de 5,
-- le groupe passe en raid dès que le premier invité l'a rejoint.
------------------------------------------------------------------------
local pendingInvites, sentInvites = {}, 0

-- Nom du personnage tel que le jeu l'attend (« Prénom-Nom » interne → « Prénom Nom »).
function LDS:CharName(who)
    if type(who) ~= "string" or who == "" or LDS:IsMe(who) then return nil end
    local a, b = who:match("^([^%-%s]+)%-([^%-%s]+)$")
    -- Majuscule simple ou accentuée (É, À… : premier octet UTF-8 entre \195 et \197).
    if a and (b:sub(1, 1):match("%u") or b:byte(1) and b:byte(1) >= 195 and b:byte(1) <= 197) then return a .. " " .. b end
    return who
end

local function invite(name)
    local fn = (C_PartyInfo and C_PartyInfo.InviteUnit) or InviteUnit
    if fn then pcall(fn, name) end
    sentInvites = sentInvites + 1
end

-- Un groupe compte 5 places (soi + 4). S'il en faut plus : on invite d'abord 4 joueurs,
-- on passe en raid dès que l'un d'eux a rejoint, puis on invite le reste.
local function pumpInvites()
    if #pendingInvites == 0 then return end
    if IsInRaid and IsInRaid() then
        while #pendingInvites > 0 do invite(table.remove(pendingInvites, 1)) end
        return
    end
    local members = (GetNumGroupMembers and GetNumGroupMembers()) or 0
    if math.max(members, 1) + sentInvites + #pendingInvites > 5 and members >= 2 then
        local conv = (C_PartyInfo and C_PartyInfo.ConvertToRaid) or ConvertToRaid
        if conv then pcall(conv) end
        return   -- la suite part quand le groupe est devenu un raid
    end
    while #pendingInvites > 0 and math.max(members, 1) + sentInvites < 5 do invite(table.remove(pendingInvites, 1)) end
end

function LDS:InviteSignups(id)
    local e = LDS_DB.events and LDS_DB.events[id]
    if not e then return end
    if not (LDS:IsMe(e.author) or LDS:CanModerate()) then return LDS:Print("Seul l'organisateur ou un officier peut inviter les inscrits.") end
    pendingInvites, sentInvites = {}, 0
    for who in pairs(e.signups or {}) do
        local n = LDS:CharName(who)
        if n then pendingInvites[#pendingInvites + 1] = n end
    end
    if #pendingInvites == 0 then return LDS:Print("Personne d'autre n'est inscrit à cette sortie.") end
    LDS:Print("Invitation des " .. #pendingInvites .. " inscrits à « " .. (e.title or "?") .. " »…")
    pumpInvites()
end

local grp = CreateFrame("Frame")
LDS.SafeRegister(grp, "GROUP_ROSTER_UPDATE")
grp:SetScript("OnEvent", function() if #pendingInvites > 0 then C_Timer.After(.5, pumpInvites) end end)

------------------------------------------------------------------------
-- Duel (défi 1 contre 1) : « le plus de victoires PvP ce soir », etc. Lancé depuis la fiche d'un joueur.
------------------------------------------------------------------------
LDS.DUEL_METRICS = { { key = "hk", name = "PvP", what = "victoires PvP" }, { key = "sec", name = "Temps de jeu", what = "temps de jeu" },
                     { key = "lvl", name = "Leveling", what = "niveaux" }, { key = "pts", name = "Général", what = "points" } }
LDS.DUEL_DURATIONS = { { id = "soir", name = "Ce soir" }, { id = "24h", name = "24 h" }, { id = "7j", name = "7 jours" } }
local DUEL_ASK_TIMEOUT = 10 * 60

local function metricOf(key) for _, m in ipairs(LDS.DUEL_METRICS) do if m.key == key then return m end end end

local function duelEnd(dur)
    local t = now()
    if dur == "24h" then return t + 86400 end
    if dur == "7j" then return t + 7 * 86400 end
    local d = date("*t", t); d.hour, d.min, d.sec = 23, 59, 0
    local e = time(d)
    return (e > t + 1800) and e or e + 86400   -- après 23 h 30 : jusqu'à demain soir
end

-- Total actuel d'un joueur dans une catégorie (soi : chiffres en direct ; les autres : dernier connu).
function LDS:TotalOf(full, key)
    local s
    if LDS:IsMe(full) then s = LDS:CurrentStats()
    else s = LDS_DB.board and LDS_DB.board[LDS:Key(full)] end
    if not s then return nil end
    if key == "lvl" then return tonumber(s.level) end
    return tonumber(s[key .. "T"])
end

local function duels() LDS_DB.duels = LDS_DB.duels or {}; return LDS_DB.duels end

function LDS:ChallengeDuel(target, key, dur)
    local m = metricOf(key)
    if not m or not target or LDS:IsMe(target) then return end
    local base = LDS:TotalOf(LDS:Me(), key)
    if not base then return LDS:Print("Tes chiffres ne sont pas encore prêts, réessaie dans un instant.") end
    local id = now() .. "-" .. math.random(100, 999)
    local d = { id = id, from = LDS:MyDisplay(), to = target, key = key, ends = duelEnd(dur), base = { from = base }, state = "ask", asked = now() }
    duels()[id] = d
    LDS:Send("DUEL", id, d.from, d.to, d.key, d.ends, base)
    LDS:Print("Duel proposé à " .. target .. " : le plus de " .. m.what .. " jusqu'à " .. date("%d/%m %Hh%M", d.ends) .. ".")
end

function LDS:AnswerDuel(id, ok)
    local d = duels()[id]
    if not d or d.state ~= "ask" then return end
    if ok then
        local base = LDS:TotalOf(LDS:Me(), d.key)
        d.base.to, d.state = base or 0, "on"
        LDS:Send("DUELOK", id, base or 0)
        LDS:Print("Duel accepté contre " .. d.from .. ". Bonne chance !")
    else
        d.state = "no"
        LDS:Send("DUELNO", id)
    end
end

-- Progression d'un défi : gain de chacun depuis le début.
function LDS:DuelScore(d)
    local a = (LDS:TotalOf(d.from, d.key) or d.base.from or 0) - (d.base.from or 0)
    local b = (LDS:TotalOf(d.to, d.key) or d.base.to or 0) - (d.base.to or 0)
    return math.max(0, a), math.max(0, b)
end

function LDS:ActiveDuels()
    local list = {}
    for _, d in pairs(duels()) do if d.state == "on" then list[#list + 1] = d end end
    table.sort(list, function(a, b) return a.ends < b.ends end)
    return list
end

-- Résultat : qui (affiché devant), suite de la phrase, phrase complète.
local function duelText(d, a, b)
    local m = metricOf(d.key)
    local fa, fb = LDS:FormatValue(d.key, a), LDS:FormatValue(d.key, b)
    if a == b then
        local rest = "et " .. d.to .. " font égalité à leur duel « " .. m.name .. " » (" .. fa .. ")."
        return d.from, rest, d.from .. " " .. rest
    end
    local w, l, fw, fl = d.from, d.to, fa, fb
    if b > a then w, l, fw, fl = d.to, d.from, fb, fa end
    local rest = "remporte son duel « " .. m.name .. " » contre " .. l .. " (" .. fw .. " contre " .. fl .. ") !"
    return w, rest, w .. " " .. rest
end

function LDS:CheckDuels()
    local t = now()
    for id, d in pairs(duels()) do
        if d.state == "ask" and t - (d.asked or t) > DUEL_ASK_TIMEOUT then d.state = "expired" end
        -- Fin du défi : le lanceur annonce le résultat ; l'adversaire seulement si le lanceur ne l'a pas fait.
        local mineFrom, mineTo = LDS:IsMe(d.from), LDS:IsMe(d.to)
        if d.state == "on" and ((mineFrom and t >= d.ends) or (mineTo and t >= d.ends + 60)) then
            d.state = "done"
            local a, b = LDS:DuelScore(d)
            local who, rest, text = duelText(d, a, b)
            if mineFrom or not d.endHeard then
                LDS:Send("DUELEND", id, a, b)
                LDS:Log("exploit", { id = "duel-" .. id, from = who, ex = "duel", value = id, text = rest })
            end
            LDS:Print("|cffffd200" .. text .. "|r")
        end
        if (d.state == "done" or d.state == "no" or d.state == "expired") and t - (d.ends or d.asked or t) > 7 * 86400 then duels()[id] = nil end
    end
end

H.DUEL = function(sender, id, from, to, key, ends, base)
    if not (id and id ~= "" and from and from ~= "" and to and to ~= "" and metricOf(key)) or LDS:IsMe(sender) then return end
    ends = LDS.Num(ends, now(), now() + 8 * 86400)
    if not ends then return end
    local d = { id = id, from = from, to = to, key = key, ends = ends, base = { from = LDS.Num(base, 0, 1e10) or 0 }, state = "ask", asked = now() }
    duels()[id] = d
    if LDS:IsMe(to) then
        local m = metricOf(key)
        local text = from .. " te propose un duel : le plus de " .. m.what .. " jusqu'à " .. date("%d/%m %Hh%M", d.ends) .. "."
        LDS:Print("|cffffd200" .. text .. "|r Réponds avec la fenêtre qui s'affiche ou /lds duel oui (ou non).")
        LDS.lastDuelAsk = id
        if StaticPopupDialogs and StaticPopup_Show then
            StaticPopupDialogs["LDS_DUEL"] = StaticPopupDialogs["LDS_DUEL"] or {
                text = "%s", button1 = "Accepter", button2 = "Refuser", timeout = 120, whileDead = true, hideOnEscape = true,
                OnAccept = function() LDS:AnswerDuel(LDS.lastDuelAsk, true) end,
                OnCancel = function(_, _, reason) if reason == "clicked" then LDS:AnswerDuel(LDS.lastDuelAsk, false) end end,
            }
            pcall(StaticPopup_Show, "LDS_DUEL", "Lien du Sang : " .. text)
        end
    end
end

H.DUELOK = function(sender, id, base)
    local d = id and duels()[id]
    if not d or d.state ~= "ask" then return end
    d.base.to, d.state = LDS.Num(base, 0, 1e10) or 0, "on"
    if LDS:IsMe(d.from) then LDS:Print("|cffffd200" .. d.to .. " accepte ton duel. Que le meilleur gagne !|r") end
end

H.DUELNO = function(sender, id)
    local d = id and duels()[id]
    if not d or d.state ~= "ask" then return end
    d.state = "no"
    if LDS:IsMe(d.from) then LDS:Print(d.to .. " refuse ton duel.") end
end

H.DUELEND = function(sender, id, a, b)
    local d = id and duels()[id]
    if not d then return end
    d.endHeard = true
    if d.state == "done" then return end
    d.state = "done"
    local who, rest, text = duelText(d, LDS.Num(a, 0, 1e10) or 0, LDS.Num(b, 0, 1e10) or 0)
    LDS:Log("exploit", { id = "duel-" .. id, from = who, ex = "duel", value = id, text = rest })
    if LDS:IsMe(d.from) or LDS:IsMe(d.to) then LDS:Print("|cffffd200" .. text .. "|r") end
end

-- Défi en cours avec ce joueur (pour sa fiche).
function LDS:DuelWith(full)
    for _, d in ipairs(LDS:ActiveDuels()) do
        if (LDS:IsMe(d.from) and LDS:Key(d.to) == LDS:Key(full)) or (LDS:IsMe(d.to) and LDS:Key(d.from) == LDS:Key(full)) then return d end
    end
end

function LDS:DuelCommand(rest)
    rest = (rest or ""):lower()
    if rest == "oui" or rest == "accepter" then return LDS:AnswerDuel(LDS.lastDuelAsk, true) end
    if rest == "non" or rest == "refuser" then return LDS:AnswerDuel(LDS.lastDuelAsk, false) end
    local list = LDS:ActiveDuels()
    if #list == 0 then return LDS:Print("Aucun duel en cours. Pour proposer un duel : clique sur un nom au classement, puis « Duel ».") end
    for _, d in ipairs(list) do
        local a, b = LDS:DuelScore(d)
        local m = metricOf(d.key)
        LDS:Print("Duel " .. m.name .. " : " .. d.from .. " " .. LDS:FormatValue(d.key, a) .. " · " .. d.to .. " " .. LDS:FormatValue(d.key, b)
            .. " · fin " .. date("%d/%m %Hh%M", d.ends))
    end
end

------------------------------------------------------------------------
-- Accueil des nouveaux : des messages privés au nouveau membre (rien dans le chat de guilde), envoyés
-- par le maître de guilde, ou par un officier s'il n'est pas connecté.
------------------------------------------------------------------------
-- Plusieurs messages courts (le jeu coupe un message privé à 255 caractères). « %s » = prénom du nouveau.
LDS.CURSEFORGE_NAME = "LDS - Lien du Sang"   -- nom exact du projet sur CurseForge
LDS.WELCOME_LINES = {
    "Bienvenue chez Lien du Sang, %s ! Ravi de t'accueillir dans la guilde.",
    "Rejoins-nous sur Discord pour les sorties, l'entraide et les annonces : discord.gg/GhUZHfQtsp",
    "Installe notre addon (alertes PvP, sorties, classement) : dans l'appli CurseForge, cherche « " .. LDS.CURSEFORGE_NAME
        .. " », ou télécharge-le sur panzakk.github.io/LDS/telecharger",
}
LDS.WELCOME = LDS.WELCOME_LINES[1]

-- Messages de bienvenue pour un nouveau (et le parrain proposé, s'il y en a un).
function LDS:WelcomeLines(newName)
    local first = (newName or ""):match("^(%S+)") or newName or ""
    local lines = {}
    for i, l in ipairs(LDS.WELCOME_LINES) do lines[i] = (l:gsub("%%s", first)) end
    local parrain = LDS.PickParrain and LDS:PickParrain(newName)
    if parrain then
        local lvl
        for _, m in ipairs((LDS_DB.roster and LDS_DB.roster.members) or {}) do if m.name == parrain then lvl = m.level end end
        lines[#lines + 1] = "Ton parrain dans la guilde : " .. parrain .. (lvl and (" (niveau " .. lvl .. ")") or "")
            .. ", connecté en ce moment. Écris-lui pour un groupe ou une question !"
        if LDS.SetParrain then LDS:SetParrain(newName, parrain) end
        LDS:Send("PARRAIN", newName, parrain)
    end
    return lines, parrain
end

local joinPattern
local function JoinPattern()
    if not joinPattern then
        local fmt = ERR_GUILD_JOIN_S   -- « %s a rejoint la guilde. » dans la langue du jeu
        if type(fmt) == "string" and fmt:find("%%s") then
            local p = fmt:gsub("([%(%)%.%+%-%*%?%[%]%^%$])", "%%%1")
            joinPattern = "^" .. p:gsub("%%s", "(.+)") .. "$"
        end
    end
    return joinPattern
end

function LDS:OnSystemMessage(msg)
    if type(msg) ~= "string" or (issecretvalue and issecretvalue(msg)) then return end
    local pat = JoinPattern()
    if not pat then return end
    local name = msg:match(pat)
    if not name or LDS:IsMe(name) then return end
    name = name:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|H.-|h", ""):gsub("|h", "")
    LDS_DB.joined = LDS_DB.joined or {}
    if not LDS_DB.joined[name] or now() - LDS_DB.joined[name] > 86400 then LDS_DB.joined[name] = now() end
    if LDS_DB.settings.alerts.welcome == false then return end
    LDS_DB.welcomed = LDS_DB.welcomed or {}
    local k = LDS:Key(name)
    if LDS_DB.welcomed[k] and now() - LDS_DB.welcomed[k] < 7 * 86400 then return end
    -- Le maître de guilde accueille ; s'il n'est pas connecté, un seul officier le fait à sa place.
    local delay = LDS:WelcomeDelay()
    if not delay then return end
    local before = LDS_DB.welcomed[k]
    C_Timer.After(delay, function()
        if LDS_DB.welcomed[k] ~= before then return end   -- déjà accueilli par quelqu'un d'autre entre-temps
        LDS_DB.welcomed[k] = now()
        LDS:Send("WELC", name)                            -- prévient les autres officiers : c'est fait
        local send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
        if not send then return end
        local lines, parrain = LDS:WelcomeLines(name)
        -- Un message toutes les 2 secondes, pour qu'ils arrivent dans l'ordre et sans être bloqués.
        for i, text in ipairs(lines) do
            C_Timer.After((i - 1) * 2, function() pcall(send, text, "WHISPER", nil, name) end)
        end
        LDS:Print("Message de bienvenue envoyé en privé à " .. name .. "." .. (parrain and (" Parrain proposé : " .. parrain .. ".") or ""))
    end)
end

-- Qui envoie la bienvenue, et quand : le maître de guilde tout de suite ; sinon les officiers connectés
-- qui ont l'addon, l'un après l'autre (rang puis nom). Le premier qui envoie prévient les autres (WELC).
local function secret(v) return issecretvalue and issecretvalue(v) end

function LDS:GuildMasterOnline()
    if not (GetNumGuildMembers and GetGuildRosterInfo) then return false end
    for i = 1, (GetNumGuildMembers() or 0) do
        local ok, name, _, rankIndex, _, _, _, _, _, online = pcall(GetGuildRosterInfo, i)
        if ok and name and not secret(name) and not secret(rankIndex) and rankIndex == 0 then return (not secret(online)) and online and true or false end
    end
    return false
end

function LDS:WelcomeDelay()
    if LDS:IsGuildMaster() then return 4 end
    if not LDS:CanModerate() or LDS:GuildMasterOnline() then return nil end
    local _, _, myRank = GetGuildInfo("player")
    myRank = (not secret(myRank) and tonumber(myRank)) or 1
    local list = {}
    for i = 1, (GetNumGuildMembers and GetNumGuildMembers() or 0) do
        local ok, name, _, rankIndex, _, _, _, _, _, online = pcall(GetGuildRosterInfo, i)
        if ok and name and not secret(name) and not secret(online) and not secret(rankIndex) and online and rankIndex >= 1 and rankIndex <= myRank
            and (LDS:IsMe(name) or LDS:HasAddon(name)) then
            list[#list + 1] = { name = LDS.Short(name), rank = rankIndex, me = LDS:IsMe(name) }
        end
    end
    table.sort(list, function(a, b) if a.rank ~= b.rank then return a.rank < b.rank end return a.name < b.name end)
    for i, e in ipairs(list) do if e.me then return 4 + i * 6 end end
    return 4 + (#list + 1) * 6
end

H.WELC = function(sender, name)
    if not name or name == "" or LDS:IsMe(sender) then return end
    LDS_DB.welcomed = LDS_DB.welcomed or {}
    LDS_DB.welcomed[LDS:Key(name)] = now()
end

------------------------------------------------------------------------
-- Événements
------------------------------------------------------------------------
local sys = CreateFrame("Frame")
LDS.SafeRegister(sys, "CHAT_MSG_SYSTEM")
sys:SetScript("OnEvent", function(_, event, msg) if event == "CHAT_MSG_SYSTEM" then LDS:OnSystemMessage(msg) end end)

local f = CreateFrame("Frame")
LDS.SafeRegister(f, "PLAYER_LOGIN")
f:SetScript("OnEvent", function()
    LDS:CompactHonor()
    -- Bilan de la semaine passée, une fois les stats de la guilde arrivées.
    C_Timer.After(45, function() if IsInGuild() and LDS:IsMember() then LDS:ShowRecap() end end)
    -- Nouvelle version : annonce dans le chat de guilde (officiers), une fois la guilde chargée.
    C_Timer.After(40, function() LDS:AnnounceVersion() end)
    -- Badges gagnés pendant la connexion : annoncés une fois les notifications ouvertes.
    C_Timer.After(70, function() LDS:FlushBadges() end)
    -- Rappels de sortie et fin des défis.
    C_Timer.NewTicker(30, function() LDS:CheckReminders(); LDS:CheckDuels() end)
    -- Mini-barre (le temps de jeu et l'objectif bougent : mise à jour chaque minute en plus des changements).
    C_Timer.After(12, function() if LDS.UpdateMiniBar then LDS:UpdateMiniBar() end end)
    C_Timer.NewTicker(60, function() if LDS.UpdateMiniBar then LDS:UpdateMiniBar() end end)
end)

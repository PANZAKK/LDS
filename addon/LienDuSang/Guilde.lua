-- Lien du Sang <LDS> · vie de la guilde : arrivées et départs, parrains des nouveaux,
-- « Qui est dispo ? » (chercher du monde maintenant) et résumé au retour d'une longue absence.
local ADDON, NS = ...
local LDS = NS
local H = LDS.handlers
local function now() return (GetServerTime and GetServerTime()) or time() end
local function gold(t) return "|cffffd200" .. t .. "|r" end

------------------------------------------------------------------------
-- Arrivées et départs : comparaison des listes de la guilde successives.
------------------------------------------------------------------------
function LDS:TrackMembers(list)
    if type(list) ~= "table" or #list == 0 then return end
    LDS_DB.joined, LDS_DB.left = LDS_DB.joined or {}, LDS_DB.left or {}
    local cur, n = {}, 0
    for _, m in ipairs(list) do if m.name then cur[m.name] = true; n = n + 1 end end
    local known = LDS_DB.knownMembers
    if not known then LDS_DB.knownMembers = cur; return end   -- première liste : on ne sait pas qui est arrivé quand
    local before = 0
    for _ in pairs(known) do before = before + 1 end
    -- Liste incomplète (noms masqués en instance, chargement en cours) : on n'en tire rien.
    if n < before * .8 then return end
    for name in pairs(cur) do
        if not known[name] then
            if not LDS_DB.joined[name] or now() - LDS_DB.joined[name] > 86400 then LDS_DB.joined[name] = now() end
            LDS_DB.left[name] = nil
        end
    end
    for name in pairs(known) do
        if not cur[name] then LDS_DB.left[name] = now() end
    end
    LDS_DB.knownMembers = cur
    -- On ne garde que 90 jours d'arrivées et de départs.
    for _, t in ipairs({ LDS_DB.joined, LDS_DB.left }) do
        for k, v in pairs(t) do if now() - (tonumber(v) or 0) > 90 * 86400 then t[k] = nil end end
    end
end

-- Arrivé il y a combien de jours (nil si inconnu).
function LDS:JoinedDays(name)
    local t = LDS_DB.joined and LDS_DB.joined[name]
    return t and math.floor((now() - t) / 86400) or nil
end

-- Rappel aux officiers : un nouveau arrivé il y a 2 et 4 semaines (a-t-il trouvé sa place ?).
function LDS:CheckNewcomers()
    if not LDS:CanModerate() then return end
    LDS_DB.newcomerNotes = LDS_DB.newcomerNotes or {}
    local lines = {}
    for name, t in pairs(LDS_DB.joined or {}) do
        local days = math.floor((now() - t) / 86400)
        for _, mark in ipairs({ 14, 28 }) do
            local key = name .. "#" .. mark
            if days >= mark and days < mark + 7 and not LDS_DB.newcomerNotes[key] and not (LDS_DB.left or {})[name] then
                LDS_DB.newcomerNotes[key] = now()
                local s = LDS_DB.board and LDS_DB.board[LDS:Key(name)]
                local info = s and ((s.level and ("niveau " .. s.level .. ", ") or "") .. LDS:FormatValue("sec", s.secW or 0) .. " de jeu cette semaine")
                    or "sans l'addon LDS"
                local par = LDS_DB.parrains and LDS_DB.parrains[name]
                lines[#lines + 1] = name .. " est arrivé il y a " .. mark .. " jours (" .. info .. (par and (", parrain : " .. par) or "") .. ")."
            end
        end
    end
    if #lines > 0 then
        LDS:Print(gold("Nouveaux membres à suivre :"))
        for _, l in ipairs(lines) do LDS:Print(l) end
    end
end

------------------------------------------------------------------------
-- Parrain : à l'arrivée d'un nouveau, le maître de guilde lui propose un membre connecté de niveau proche.
------------------------------------------------------------------------
function LDS:PickParrain(newName)
    local roster = (LDS_DB.roster and LDS_DB.roster.members) or {}
    local lvl
    for _, m in ipairs(roster) do if m.name == newName then lvl = tonumber(m.level) end end
    local best, bestGap
    for _, m in ipairs(roster) do
        if m.online and m.name ~= newName and not LDS:IsMe(m.full or m.name) and LDS:HasAddon(m.full or m.name) then
            local gap = lvl and math.abs((tonumber(m.level) or 0) - lvl) or (60 - (tonumber(m.level) or 0))
            if not best or gap < bestGap then best, bestGap = m.name, gap end
        end
    end
    return best
end

function LDS:SetParrain(newName, parrain)
    if not newName or not parrain then return end
    LDS_DB.parrains = LDS_DB.parrains or {}
    LDS_DB.parrains[newName] = parrain
end

H.PARRAIN = function(sender, newName, parrain)
    if not newName or not parrain then return end
    LDS:SetParrain(newName, parrain)
    if LDS:IsMe(parrain) then
        LDS:Print(gold("Tu es le parrain de " .. newName .. ", nouveau dans la guilde.") .. " Un petit message pour l'accueillir ? Il peut te demander de l'aide.")
        if UIErrorsFrame and UIErrorsFrame.AddMessage then UIErrorsFrame:AddMessage("Tu parraines " .. newName, 1, .82, 0) end
    end
end

------------------------------------------------------------------------
-- « Qui est dispo ? » : je cherche du monde maintenant (donjon, champ de bataille, PvP sauvage…).
------------------------------------------------------------------------
LDS.DISPO_KINDS = { "Donjon", "Champ de bataille", "PvP sauvage", "Quêtes", "Raid", "Autre" }
LDS.dispos = {}
local myDispo

local function cleanDispos()
    for id, d in pairs(LDS.dispos) do if now() >= (d.ends or 0) then LDS.dispos[id] = nil end end
    if myDispo and now() >= myDispo.ends then myDispo = nil end
end

function LDS:Dispos()
    cleanDispos()
    local list = {}
    for _, d in pairs(LDS.dispos) do list[#list + 1] = d end
    table.sort(list, function(a, b) return (a.t or 0) > (b.t or 0) end)
    return list
end

function LDS:MyDispo() cleanDispos(); return myDispo end

local function broadcast(d)
    LDS:Send("DISPO", d.id, d.kind, d.note or "", d.level or 0, d.class or "", d.ends, d.who)
end

function LDS:PostDispo(kind, note, minutes)
    kind = kind or "Autre"
    note = LDS.Utf8Sub(strtrim(note or ""), 40)
    local s = LDS.CurrentStats and LDS:CurrentStats() or {}
    local _, class = UnitClass and UnitClass("player")
    myDispo = { id = LDS:MyDisplay() .. "-" .. now(), who = LDS:MyDisplay(), kind = kind, note = note,
                level = (UnitLevel and UnitLevel("player")) or s.level or 0, class = class or s.class or "",
                t = now(), ends = now() + (minutes or 60) * 60 }
    LDS.dispos[myDispo.id] = myDispo
    broadcast(myDispo)
    LDS:Print("Annonce publiée pour " .. (minutes or 60) .. " min : " .. kind .. (note ~= "" and (" — " .. note) or "") .. ". Les membres connectés la voient dans Sorties › Qui est dispo ?")
    if LDS.Refresh then LDS:Refresh() end
end

function LDS:CancelDispo()
    if not myDispo then return end
    LDS.dispos[myDispo.id] = nil
    LDS:Send("DISPOX", myDispo.id)
    myDispo = nil
    LDS:Print("Annonce retirée.")
    if LDS.Refresh then LDS:Refresh() end
end

H.DISPO = function(sender, id, kind, note, level, class, ends, who)
    if not id or id == "" or LDS:IsMe(sender) then return end
    ends = LDS.Num(ends) or 0
    if ends <= now() or ends > now() + 3 * 3600 then return end
    local isNew = not LDS.dispos[id]
    LDS.dispos[id] = { id = id, who = (who and who ~= "" and who) or LDS.Short(sender), full = sender, kind = (kind and kind ~= "") and kind or "Autre", note = note or "",
                       level = LDS.Num(level, 0, 200) or 0, class = class or "", t = LDS.dispos[id] and LDS.dispos[id].t or now(), ends = ends }
    if isNew and LDS_DB.settings.alerts.events ~= false then
        local d = LDS.dispos[id]
        LDS:Print(gold(d.who .. " cherche du monde : " .. d.kind .. (d.note ~= "" and (" — " .. d.note) or "")) .. " (/lds dispo pour répondre)")
    end
    if LDS.Refresh then LDS:Refresh() end
end

H.DISPOX = function(sender, id)
    if id and LDS.dispos[id] then LDS.dispos[id] = nil; if LDS.Refresh then LDS:Refresh() end end
end

-- Quelqu'un se connecte : on lui renvoie notre annonce en cours.
function LDS:ResendDispo()
    cleanDispos()
    if myDispo then C_Timer.After(math.random(2, 6), function() if myDispo then broadcast(myDispo) end end) end
end

function LDS:WhisperTo(name)
    local target = (LDS.CharName and LDS:CharName(name)) or name
    -- ChatFrame_OpenChat est devenu ChatFrameUtil.OpenChat dans les clients récents.
    local open = ChatFrame_OpenChat or (ChatFrameUtil and ChatFrameUtil.OpenChat)
    if not (open and pcall(open, "/w " .. target .. " ")) then LDS:Print("Écris-lui : /w " .. target) end
end

function LDS:InviteName(name)
    local target = (LDS.CharName and LDS:CharName(name)) or name
    local fn = (C_PartyInfo and C_PartyInfo.InviteUnit) or InviteUnit
    if fn then pcall(fn, target); LDS:Print("Invitation envoyée à " .. target .. ".") end
end

------------------------------------------------------------------------
-- Recrutement : classes et métiers qui manquent, annonce prête à envoyer.
------------------------------------------------------------------------
-- Les 9 classes de WoW Forever (toutes jouables côté Horde).
LDS.CLASSES = { "DRUID", "HUNTER", "MAGE", "PALADIN", "PRIEST", "ROGUE", "SHAMAN", "WARLOCK", "WARRIOR" }
LDS.CLASS_FR = { DRUID = "Druide", HUNTER = "Chasseur", MAGE = "Mage", PALADIN = "Paladin", PRIEST = "Prêtre",
                 ROGUE = "Voleur", SHAMAN = "Chaman", WARLOCK = "Démoniste", WARRIOR = "Guerrier" }
LDS.RECRUIT_ACTIVE_H = 30 * 24   -- membre actif : vu ces 30 derniers jours
LDS.RECRUIT_MIN_PROFS = 5         -- métiers « à recruter » seulement si 5 membres au moins partagent les leurs

local function secret(v) return issecretvalue and issecretvalue(v) end

-- Membres actifs par classe. Une classe est « à recruter » si personne ne la joue,
-- ou si elle compte moins des trois quarts de la moyenne par classe.
function LDS:RecruitNeeds()
    local r = LDS_DB and LDS_DB.roster
    local count, active = {}, 0
    for _, c in ipairs(LDS.CLASSES) do count[c] = 0 end
    for _, m in ipairs(r and r.members or {}) do
        local away = tonumber(m.away)
        if m.online or not away or away < LDS.RECRUIT_ACTIVE_H then
            active = active + 1
            if count[m.classFile] then count[m.classFile] = count[m.classFile] + 1 end
        end
    end
    local avg = active / #LDS.CLASSES
    local classes = {}
    if active > 0 then
        for _, c in ipairs(LDS.CLASSES) do
            if count[c] == 0 or count[c] < avg * .75 then classes[#classes + 1] = c end
        end
        table.sort(classes, function(a, b)
            if count[a] ~= count[b] then return count[a] < count[b] end
            return LDS.CLASS_FR[a] < LDS.CLASS_FR[b]
        end)
    end
    -- Métiers : seulement si assez de membres partagent les leurs (sinon « personne » ne veut rien dire).
    local none, one, people = {}, {}, 0
    if LDS.ProfessionCoverage then
        local _
        none, one, _, people = LDS:ProfessionCoverage()
        if people < LDS.RECRUIT_MIN_PROFS then none, one = {}, {} end
    end
    return { active = active, total = r and r.total or 0, count = count, avg = avg, classes = classes,
             profs = none, rareProfs = one, profPeople = people, loaded = r ~= nil and active > 0 }
end

-- Annonce de recrutement (255 octets au plus, la limite du chat).
function LDS:RecruitAd(needs)
    needs = needs or LDS:RecruitNeeds()
    local guild = (LDS_DB and LDS_DB.roster and LDS_DB.roster.guild) or "Lien du Sang"
    if secret(guild) or type(guild) ~= "string" or guild == "" then guild = "Lien du Sang" end
    local head = "<" .. guild .. ">, guilde Horde francophone, recrute ! Tous niveaux, débutants bienvenus."
    local tail = " Entraide PvP, sorties, métiers, Discord. Chuchote-moi pour une invitation !"
    local cls = {}
    for i, c in ipairs(needs.classes) do cls[i] = LDS.CLASS_FR[c] end
    local profs = needs.profs or {}
    for nc = #cls, 0, -1 do
        for np = (nc == #cls) and #profs or 0, 0, -1 do
            local want = {}
            if nc > 0 then want[#want + 1] = table.concat(cls, ", ", 1, nc) end
            if np > 0 then want[#want + 1] = "métiers : " .. table.concat(profs, ", ", 1, np) end
            local mid = #want > 0 and (" On cherche surtout : " .. table.concat(want, " · ") .. ".") or ""
            local s = head .. mid .. tail
            if #s <= 255 then return s end
        end
    end
    return head .. tail
end

-- Numéro du canal « Recrutement de guilde » s'il est rejoint (en ville seulement).
function LDS:RecruitChannel()
    if not GetChannelName then return end
    for id = 1, 20 do
        local ok, cid, name = pcall(GetChannelName, id)
        if ok and not secret(cid) and not secret(name) and type(name) == "string" and (tonumber(cid) or 0) > 0 then
            local low = name:lower()
            if low:find("recrut", 1, true) or low:find("recruit", 1, true) then return cid, name end
        end
    end
end

-- Prépare l'annonce dans la fenêtre de discussion (il ne reste qu'à appuyer sur Entrée).
-- Sans canal de recrutement (hors des villes) : fenêtre « copier ».
function LDS:PostRecruitAd()
    local ad = LDS:RecruitAd()
    local cid = LDS:RecruitChannel()
    local open = ChatFrame_OpenChat or (ChatFrameUtil and ChatFrameUtil.OpenChat)
    if cid and open and pcall(open, "/" .. cid .. " " .. ad) then
        LDS:Print("Annonce prête dans le canal Recrutement : appuie sur Entrée pour l'envoyer.")
        return true
    end
    if LDS.ShowCopy then LDS:ShowCopy("Annonce de recrutement", ad, "CTRL+C, PUIS COLLE-LA DANS LE CANAL RECRUTEMENT") end
    return false
end

function LDS:DispoCommand(rest)
    rest = strtrim(rest or "")
    if rest == "stop" or rest == "fin" then return LDS:CancelDispo() end
    if rest == "" then if LDS.OpenTab then LDS:OpenTab("dispo") end return end
    -- « /lds dispo donjon Maraudon » : le premier mot choisit l'activité s'il en est une.
    local first, others = rest:match("^(%S+)%s*(.-)$")
    local kind
    for _, k in ipairs(LDS.DISPO_KINDS) do
        if k:lower():find(first:lower(), 1, true) == 1 then kind = k end
    end
    if kind then LDS:PostDispo(kind, others) else LDS:PostDispo("Autre", rest) end
end

------------------------------------------------------------------------
-- Retour après une longue absence : ce qui a changé.
------------------------------------------------------------------------
function LDS:WelcomeBack()
    local last = LDS_DB.lastSeenAt
    LDS_DB.lastSeenAt = now()
    if not last then return end
    local days = math.floor((now() - last) / 86400)
    if days < 14 then return end
    C_Timer.After(50, function()
        local r = LDS_DB.roster or {}
        local before = LDS_DB.lastSeenMembers
        local diff = (before and r.total) and (r.total - before) or nil
        local upcoming = 0
        for _, e in pairs(LDS_DB.events or {}) do if (tonumber(e.time) or 0) > now() then upcoming = upcoming + 1 end end
        LDS:Print(gold("Bon retour après " .. days .. " jours !") .. " La guilde compte " .. (r.total or "?") .. " membres"
            .. (diff and diff ~= 0 and (" (" .. (diff > 0 and "+" or "") .. diff .. ")") or "") .. ". "
            .. "Les podiums des semaines passées sont dans Classement › Honneur"
            .. (upcoming > 0 and (", et " .. upcoming .. " sortie(s) à venir dans Sorties › Sorties prévues.") or "."))
    end)
end

------------------------------------------------------------------------
-- Événements
------------------------------------------------------------------------
local f = CreateFrame("Frame")
LDS.SafeRegister(f, "PLAYER_LOGIN", "PLAYER_LOGOUT")
f:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGOUT" then
        LDS_DB.lastSeenAt = now()
        LDS_DB.lastSeenMembers = LDS_DB.roster and LDS_DB.roster.total
        return
    end
    LDS:WelcomeBack()
    C_Timer.After(55, function() if IsInGuild() and LDS:IsMember() then LDS:CheckNewcomers() end end)
    C_Timer.After(35, function() if IsInGuild() and LDS:IsMember() and LDS.ResendOutbox then LDS:ResendOutbox() end end)
    C_Timer.NewTicker(300, function() LDS_DB.lastSeenAt = now() end)
end)

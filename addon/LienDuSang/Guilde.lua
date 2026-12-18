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

-- Appelé par l'accueil (Social.lua) quand le maître de guilde voit arriver un nouveau.
function LDS:WelcomeText(newName)
    local parrain = LDS:PickParrain(newName)
    if parrain then
        LDS:SetParrain(newName, parrain)
        LDS:Send("PARRAIN", newName, parrain)
        return LDS.WELCOME .. " Ton parrain dans la guilde : " .. parrain .. ", n'hésite pas à lui écrire.", parrain
    end
    return LDS.WELCOME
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
    note = strtrim(note or ""):sub(1, 40)
    local s = LDS.CurrentStats and LDS:CurrentStats() or {}
    local _, class = UnitClass and UnitClass("player")
    myDispo = { id = LDS:MyDisplay() .. "-" .. now(), who = LDS:MyDisplay(), kind = kind, note = note,
                level = (UnitLevel and UnitLevel("player")) or s.level or 0, class = class or s.class or "",
                t = now(), ends = now() + (minutes or 60) * 60 }
    LDS.dispos[myDispo.id] = myDispo
    broadcast(myDispo)
    LDS:Print("Annonce publiée pour " .. (minutes or 60) .. " min : " .. kind .. (note ~= "" and (" — " .. note) or "") .. ". Les membres connectés la voient dans l'onglet Dispo.")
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
    if not id or LDS:IsMe(sender) then return end
    ends = tonumber(ends) or 0
    if ends <= now() or ends > now() + 3 * 3600 then return end
    local isNew = not LDS.dispos[id]
    LDS.dispos[id] = { id = id, who = (who and who ~= "" and who) or LDS.Short(sender), full = sender, kind = kind or "Autre", note = note or "",
                       level = tonumber(level) or 0, class = class or "", t = LDS.dispos[id] and LDS.dispos[id].t or now(), ends = ends }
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
    if ChatFrame_OpenChat then pcall(ChatFrame_OpenChat, "/w " .. target .. " ")
    else LDS:Print("Écris-lui : /w " .. target) end
end

function LDS:InviteName(name)
    local target = (LDS.CharName and LDS:CharName(name)) or name
    local fn = (C_PartyInfo and C_PartyInfo.InviteUnit) or InviteUnit
    if fn then pcall(fn, target); LDS:Print("Invitation envoyée à " .. target .. ".") end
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
            .. (upcoming > 0 and (", et " .. upcoming .. " sortie(s) à venir dans l'onglet Sorties.") or "."))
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

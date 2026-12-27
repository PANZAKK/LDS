-- Lien du Sang <LDS> · Atelier : qui sait fabriquer quoi dans la guilde, et les demandes de craft,
-- de récolte et de patrons. L'addon ne déplace aucun objet (le jeu l'interdit) : il met en relation,
-- suit chaque demande et remercie les artisans.
local ADDON, NS = ...
local LDS = NS
local H = LDS.handlers
local function now() return (GetServerTime and GetServerTime()) or time() end
local function secret(v) return issecretvalue and issecretvalue(v) end
local function gold(t) return "|cffffd200" .. t .. "|r" end

-- Les 12 métiers de WoW Forever (9 principaux + 3 secondaires), noms du jeu en français.
LDS.PROFESSIONS = { "Alchimie", "Forge", "Couture", "Enchantement", "Ingénierie", "Travail du cuir",
                    "Herboristerie", "Minage", "Dépeçage", "Cuisine", "Secourisme", "Pêche" }
LDS.GATHERING = { ["Herboristerie"] = true, ["Minage"] = true, ["Dépeçage"] = true, ["Pêche"] = true }
-- Métiers secondaires : tout le monde peut les apprendre, on ne les recrute pas.
LDS.SECONDARY = { ["Cuisine"] = true, ["Secourisme"] = true, ["Pêche"] = true }
LDS.REQ_KINDS = { c = "Craft", r = "Récolte", p = "Recette à apprendre" }
-- Le mot du jeu pour une recette à apprendre, selon le métier (« Plans : Cuirasse… », « Formule : … »).
local RECIPE_WORD = {
    ["Forge"] = { "Plans", "les plans" }, ["Couture"] = { "Patron", "le patron" }, ["Travail du cuir"] = { "Patron", "le patron" },
    ["Enchantement"] = { "Formule", "la formule" }, ["Ingénierie"] = { "Schéma", "le schéma" }, ["Secourisme"] = { "Manuel", "le manuel" },
}
-- « Plans », « les plans » (par défaut : « Recette », « la recette »).
function LDS:RecipeWord(prof)
    local w = RECIPE_WORD[prof or ""] or { "Recette", "la recette" }
    return w[1], w[2]
end
LDS.MATS = { t = "je fournis tout", p = "je fournis une partie", r = "à fournir par l'artisan" }
LDS.REQ_STATES = { open = "Ouverte", taken = "En cours", ready = "Prête", done = "Reçue", cancel = "Annulée" }

local REQ_LIFE = 14 * 86400       -- une demande non traitée disparaît au bout de 14 jours
local MAX_REQ_SENT = 3            -- au plus 3 demandes de recettes par vague, pour ne pas saturer

local function A()
    LDS_DB.atelier = LDS_DB.atelier or {}
    local a = LDS_DB.atelier
    a.me = a.me or {}             -- mes métiers : { [métier] = { s = niveau, m = max, t = date, manual = true? } }
    a.myRecipes = a.myRecipes or {} -- { [métier] = { h = empreinte, list = { jeton… }, reag = { [jeton] = { { objet, nombre }… } } } }
    a.myCd = a.myCd or {}         -- recharges : { [jeton] = { name = …, ready = date } }
    a.dir = a.dir or {}           -- annuaire : { [clé] = { name, class, t, profs = { [métier] = { s, m, n, h } }, cd = { { n, r }… } } }
    a.recipes = a.recipes or {}   -- recettes des autres : { [clé] = { [métier] = { h, total, parts, list } } }
    a.names = a.names or {}       -- noms connus des objets et des sorts : { [jeton] = nom }
    a.req = a.req or {}           -- demandes : { [id] = demande }
    a.done = a.done or {}         -- livraisons : { [id] = { by, to, kind, qty, name, t } }
    return a
end
LDS.AtelierDB = A

------------------------------------------------------------------------
-- Outils
------------------------------------------------------------------------
-- Jeton d'une recette : le numéro de l'objet fabriqué, ou « s » + numéro du sort (enchantements).
function LDS:TokenFromLink(link)
    if type(link) ~= "string" then return nil end
    local item = link:match("item:(%d+)")
    if item then return item end
    local sp = link:match("enchant:(%d+)") or link:match("spell:(%d+)")
    return sp and ("s" .. sp) or nil
end

function LDS:TokenName(tok)
    if not tok or tok == "" then return nil end
    local a = A()
    if a.names[tok] then return a.names[tok] end
    local n
    local sid = tok:match("^s(%d+)$")
    if sid then
        sid = tonumber(sid)
        if C_Spell and C_Spell.GetSpellName then local ok, v = pcall(C_Spell.GetSpellName, sid); if ok then n = v end end
        if not n and GetSpellInfo then local ok, v = pcall(GetSpellInfo, sid); if ok then n = v end end
    else
        local id = tonumber(tok)
        if id then
            if C_Item and C_Item.GetItemNameByID then local ok, v = pcall(C_Item.GetItemNameByID, id); if ok then n = v end end
            local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
            if not n and getInfo then local ok, v = pcall(getInfo, id); if ok then n = v end end
            if not n and C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
        end
    end
    if type(n) == "string" and n ~= "" and not secret(n) then a.names[tok] = n; return n end
    return nil
end

-- Couleur de qualité d'un objet (|cffxxxxxx), si le jeu la connaît.
function LDS:TokenColor(tok)
    local id = tonumber(tok or "")
    if not id then return nil end
    -- Clients récents : C_Item (GetItemInfo global peut ne plus exister).
    local ok, q
    if C_Item and C_Item.GetItemQualityByID then ok, q = pcall(C_Item.GetItemQualityByID, id) end
    if not (ok and q) then
        local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
        if not getInfo then return nil end
        local ok2, _, _, q2 = pcall(getInfo, id)
        ok, q = ok2, q2
    end
    if ok and q and not secret(q) and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q] and ITEM_QUALITY_COLORS[q].hex then
        return ITEM_QUALITY_COLORS[q].hex
    end
end

function LDS:ItemCount(id)
    id = tonumber(id); if not id then return 0 end
    local fn = (C_Item and C_Item.GetItemCount) or GetItemCount
    if not fn then return 0 end
    local ok, n = pcall(fn, id, true)
    return (ok and tonumber(n) and not secret(n)) and n or 0
end

local function hash(list)
    local h = 5381
    for _, t in ipairs(list) do
        for i = 1, #t do h = (h * 33 + t:byte(i)) % 2147483647 end
        h = (h * 33 + 44) % 2147483647
    end
    return string.format("%x", h)
end

-- Comparaison sans accents ni majuscules, pour la recherche.
local ACC = { ["à"] = "a", ["â"] = "a", ["ä"] = "a", ["é"] = "e", ["è"] = "e", ["ê"] = "e", ["ë"] = "e", ["î"] = "i", ["ï"] = "i",
              ["ô"] = "o", ["ö"] = "o", ["ù"] = "u", ["û"] = "u", ["ü"] = "u", ["ç"] = "c", ["œ"] = "oe",
              ["À"] = "a", ["Â"] = "a", ["É"] = "e", ["È"] = "e", ["Ê"] = "e", ["Î"] = "i", ["Ô"] = "o", ["Û"] = "u", ["Ç"] = "c" }
local function norm(s)
    s = tostring(s or ""):lower()
    for k, v in pairs(ACC) do s = s:gsub(k, v) end
    -- Apostrophes, tirets et ponctuation comptent comme des espaces (« barre d arcanite » trouve « Barre d'arcanite »).
    return (s:gsub("[%p%s]+", " "):gsub("^ ", ""):gsub(" $", ""))
end
LDS.NormText = norm

local function ago(t)
    local d = now() - (tonumber(t) or 0)
    if d < 3600 then return "il y a " .. math.max(1, math.floor(d / 60)) .. " min" end
    if d < 86400 then return "il y a " .. math.floor(d / 3600) .. " h" end
    return "il y a " .. math.floor(d / 86400) .. " j"
end
LDS.Ago = ago

function LDS:Until(t)
    local d = (tonumber(t) or 0) - now()
    if d <= 0 then return "disponible" end
    if d < 3600 then return "dans " .. math.max(1, math.ceil(d / 60)) .. " min" end
    if d < 2 * 86400 then return "dans " .. math.ceil(d / 3600) .. " h" end
    return "dans " .. math.floor(d / 86400) .. " j"
end

-- Membre connecté (d'après la liste de la guilde) ?
function LDS:IsOnline(name)
    for _, m in ipairs((LDS_DB.roster and LDS_DB.roster.members) or {}) do
        if m.name == name or (m.full and LDS:Key(m.full) == LDS:Key(name)) then return m.online and true or false end
    end
    return false
end

local function me() return LDS:MyDisplay() end
local function isMe(name) return name and name ~= "" and (LDS:IsMe(name) or name == me()) end

------------------------------------------------------------------------
-- Paliers de métier : 150, 225 et 300 (dans WoW Forever, chacun rapporte un point d'Héritage aux
-- métiers d'artisanat). Annoncés à la guilde quand on les franchit en jouant ; badge « Maîtrise » à 300.
------------------------------------------------------------------------
local MILESTONES = { 150, 225, 300 }
local function checkMilestone(prof, old, new)
    new = tonumber(new) or 0
    old = tonumber(old)
    -- Premier passage (installation, nouveau métier) : badge sans annonce, et rien de plus.
    if new >= 300 and LDS.AwardBadge then LDS:AwardBadge(LDS:Me(), "maitrise", old == nil or old >= 300) end
    if old == nil then return end
    local hit
    for _, m in ipairs(MILESTONES) do if old < m and new >= m then hit = m end end
    if hit and LDS.Exploit then LDS:Exploit("palier", prof .. " " .. hit, "atteint " .. hit .. " en " .. prof .. " !") end
end
LDS.CheckProfMilestone = checkMilestone

------------------------------------------------------------------------
-- 1. Mes métiers : lus dans le livre des métiers (ou à l'ouverture de la fenêtre du métier).
------------------------------------------------------------------------
function LDS:ScanProfessions()
    if not (GetProfessions and GetProfessionInfo) then return end
    local ok, p1, p2, arch, fish, cook = pcall(GetProfessions)
    if not ok then return end
    local a, seen, changed = A(), {}, false
    for _, idx in pairs({ p1, p2, arch, fish, cook }) do
        local ok2, name, _, skill, max = pcall(GetProfessionInfo, idx)
        if ok2 and type(name) == "string" and not secret(name) and not secret(skill) then
            seen[name] = true
            local e = a.me[name]
            if not e or e.s ~= skill or e.m ~= max or e.manual then
                checkMilestone(name, e and not e.manual and e.s or nil, tonumber(skill) or 0)
                a.me[name] = { s = tonumber(skill) or 0, m = tonumber(max) or 0, t = now() }
                changed = true
            end
        end
    end
    -- Métier oublié : on le retire (sauf ceux déclarés à la main, que le jeu ne montre pas forcément).
    for name, e in pairs(a.me) do
        if not seen[name] and not e.window then a.me[name] = nil; a.myRecipes[name] = nil; changed = true end
    end
    if changed then LDS:ShareProfessions() end
end

function LDS:SetManualProfession(name, level)
    if not name or name == "" then return end
    local a = A()
    level = math.max(0, math.min(300, tonumber(level) or 0))   -- WoW Forever : 300 au maximum dans chaque métier
    a.me[name] = { s = level, m = (a.me[name] and a.me[name].m) or 0, t = now(), manual = true }
    LDS:ShareProfessions()
    LDS:Print("Métier enregistré : " .. name .. " (niveau " .. level .. "). Ouvre ta fenêtre de métier pour partager aussi tes recettes.")
end

function LDS:RemoveProfession(name)
    local a = A()
    if not a.me[name] then return end
    a.me[name], a.myRecipes[name] = nil, nil
    LDS:ShareProfessions()
    LDS:Print("Métier retiré de ta liste : " .. name .. ".")
end

------------------------------------------------------------------------
-- 2. Mes recettes : lues quand j'ouvre ma fenêtre de métier (le jeu ne les montre qu'à ce moment-là).
------------------------------------------------------------------------
local function call(fn, ...)
    if not fn then return false end
    local r = { pcall(fn, ...) }
    if not r[1] then return false end
    return true, unpack(r, 2)
end

local function scanModern()
    local T = C_TradeSkillUI
    if not (T and T.GetAllRecipeIDs and T.GetRecipeInfo and T.GetBaseProfessionInfo) then return nil end
    for _, f in ipairs({ "IsTradeSkillLinked", "IsTradeSkillGuild", "IsNPCCrafting" }) do
        local ok, v = call(T[f]); if ok and v then return false end   -- métier d'un autre ou d'un PNJ : on ne lit rien
    end
    local ok, info = call(T.GetBaseProfessionInfo)
    if not ok or type(info) ~= "table" or type(info.professionName) ~= "string" or secret(info.professionName) or info.professionName == "" then return nil end
    local okIds, ids = call(T.GetAllRecipeIDs)
    if not okIds or type(ids) ~= "table" then return nil end
    local res = { prof = info.professionName, s = tonumber(info.skillLevel) or 0, m = tonumber(info.maxSkillLevel) or 0,
                  list = {}, names = {}, reag = {}, cd = {} }
    for _, rid in ipairs(ids) do
        local okR, ri = call(T.GetRecipeInfo, rid)
        if okR and type(ri) == "table" and ri.learned and type(ri.name) == "string" and not secret(ri.name) then
            local okS, sch = call(T.GetRecipeSchematic, rid, false)
            if not okS or type(sch) ~= "table" then sch = nil end
            local item = sch and tonumber(sch.outputItemID)
            if not item and T.GetRecipeItemLink then
                local okL, link = call(T.GetRecipeItemLink, rid)
                if okL and type(link) == "string" then item = tonumber(link:match("item:(%d+)")) end
            end
            local tok = item and tostring(item) or ("s" .. rid)
            if not res.names[tok] then res.list[#res.list + 1] = tok end
            res.names[tok] = ri.name
            if sch and type(sch.reagentSlotSchematics) == "table" then
                local r = {}
                for _, slot in ipairs(sch.reagentSlotSchematics) do
                    local rg = type(slot.reagents) == "table" and slot.reagents[1]
                    local q = tonumber(slot.quantityRequired) or 0
                    if rg and rg.itemID and q > 0 and slot.required ~= false then r[#r + 1] = { rg.itemID, q } end
                end
                if #r > 0 then res.reag[tok] = r end
            end
            if T.GetRecipeCooldown then
                local okC, cd = call(T.GetRecipeCooldown, rid)
                if okC and type(cd) == "number" and not secret(cd) and cd > 0 then res.cd[tok] = { name = ri.name, ready = now() + cd } end
            end
        end
    end
    return res
end

-- Anciennes fonctions des métiers (clients « Classic »), au cas où.
local function scanLegacy()
    if not (GetTradeSkillLine and GetNumTradeSkills and GetTradeSkillInfo) then return nil end
    local ok, prof, s, m = call(GetTradeSkillLine)
    if not ok or type(prof) ~= "string" or prof == "" or prof == "UNKNOWN" or secret(prof) then return nil end
    local res = { prof = prof, s = tonumber(s) or 0, m = tonumber(m) or 0, list = {}, names = {}, reag = {}, cd = {} }
    local okN, n = call(GetNumTradeSkills)
    for i = 1, (okN and tonumber(n) or 0) do
        local okI, name, kind = call(GetTradeSkillInfo, i)
        if okI and name and kind ~= "header" and kind ~= "subheader" then
            local _, link = call(GetTradeSkillItemLink, i)
            local tok = LDS:TokenFromLink(link)
            if not tok then local _, rl = call(GetTradeSkillRecipeLink, i); tok = LDS:TokenFromLink(rl) end
            if tok then
                if not res.names[tok] then res.list[#res.list + 1] = tok end
                res.names[tok] = name
                local _, nr = call(GetTradeSkillNumReagents, i)
                local r = {}
                for j = 1, (tonumber(nr) or 0) do
                    local _, rlink = call(GetTradeSkillReagentItemLink, i, j)
                    local _, _, _, count = call(GetTradeSkillReagentInfo, i, j)
                    local rid = rlink and tonumber(rlink:match("item:(%d+)"))
                    if rid and tonumber(count) then r[#r + 1] = { rid, tonumber(count) } end
                end
                if #r > 0 then res.reag[tok] = r end
                local _, cd = call(GetTradeSkillCooldown, i)
                if tonumber(cd) and cd > 0 then res.cd[tok] = { name = name, ready = now() + cd } end
            end
        end
    end
    return res
end

function LDS:ScanTradeSkill()
    local res = scanModern()
    if res == nil then res = scanLegacy() end
    if not res or #res.list == 0 then return end
    local a = A()
    table.sort(res.list)
    local h = hash(res.list)
    local old = a.myRecipes[res.prof]
    for tok, n in pairs(res.names) do a.names[tok] = n end
    -- Recharges : on garde celles déjà vues (disponibles à nouveau) et on met à jour les autres.
    for tok, c in pairs(res.cd) do a.myCd[tok] = c end
    a.myRecipes[res.prof] = { h = h, list = res.list, reag = res.reag }
    local e = a.me[res.prof]
    local changed = not old or old.h ~= h or not e or e.s ~= res.s
    if not e or e.s ~= res.s then checkMilestone(res.prof, e and not e.manual and e.s or nil, res.s) end
    a.me[res.prof] = { s = res.s, m = res.m, t = now(), window = true }
    if changed then
        LDS:ShareProfessions()
        LDS:SendRecipes(me(), res.prof)
        LDS:Print("Métiers : " .. #res.list .. " recettes de " .. res.prof .. " partagées avec la guilde.")
    elseif next(res.cd) then
        LDS:ShareCooldowns()
    end
    if LDS.Refresh then LDS:Refresh() end
end

------------------------------------------------------------------------
-- Partage : résumé de mes métiers, recharges, listes de recettes.
------------------------------------------------------------------------
local function profsEncode(profs)
    local parts = {}
    for name, e in pairs(profs) do
        local r = A().myRecipes[name]
        parts[#parts + 1] = name .. ":" .. (e.s or 0) .. ":" .. (e.m or 0) .. ":" .. (r and #r.list or 0) .. ":" .. (r and r.h or "0")
    end
    table.sort(parts)
    return table.concat(parts, ";")
end

function LDS:MyDirectoryEntry()
    local a = A()
    local profs = {}
    for name, e in pairs(a.me) do
        local r = a.myRecipes[name]
        profs[name] = { s = e.s or 0, m = e.m or 0, n = r and #r.list or 0, h = r and r.h or "0" }
    end
    local cd = {}
    for _, c in pairs(a.myCd) do cd[#cd + 1] = { n = c.name, r = c.ready } end
    local _, class = UnitClass and UnitClass("player")
    return { name = me(), class = class, t = now(), profs = profs, cd = cd }
end

function LDS:ShareProfessions()
    local a = A()
    local entry = LDS:MyDirectoryEntry()
    a.dir[LDS:Key(me())] = entry
    LDS:Send("PROF", me(), entry.class or "", entry.t, profsEncode(a.me))
    LDS:ShareCooldowns()
    if LDS.Refresh then LDS:Refresh() end
end

function LDS:ShareCooldowns()
    local a, parts = A(), {}
    -- Ma propre fiche de l'annuaire reste à jour (le site lit l'annuaire de la sauvegarde).
    a.dir[LDS:Key(me())] = LDS:MyDirectoryEntry()
    for _, c in pairs(a.myCd) do
        if (tonumber(c.ready) or 0) > now() - 7 * 86400 then parts[#parts + 1] = LDS.Utf8Sub((c.name or "?"):gsub("[|;=~]", " "), 30) .. "=" .. math.floor(c.ready) end
    end
    if #parts > 0 then LDS:Send("PCD", me(), table.concat(parts, ";")) end
end

local function decodeProfs(s)
    local profs = {}
    for part in tostring(s or ""):gmatch("[^;]+") do
        local name, sk, mx, n, h = part:match("^(.-):(%d+):(%d+):(%d+):(%w+)$")
        if name and name ~= "" then profs[name] = { s = math.min(tonumber(sk) or 0, 999), m = math.min(tonumber(mx) or 0, 999), n = math.min(tonumber(n) or 0, 5000), h = h } end
    end
    return profs
end

local heardDir, heardRec, heardReq = {}, {}, {}

H.PROF = function(sender, owner, class, t, enc)
    owner = (owner and owner ~= "") and owner or LDS.Short(sender)
    if isMe(owner) then return end
    local a, k = A(), LDS:Key(owner)
    heardDir[k] = GetTime()
    t = LDS.Num(t, 0, now() + 300) or now()
    local old = a.dir[k]
    if old and (old.t or 0) > t then return end
    a.dir[k] = { name = owner, class = (class ~= "" and class) or (old and old.class) or nil, t = t, profs = decodeProfs(enc), cd = old and old.cd or {} }
    for _, p in pairs(a.dir[k].profs) do if (p.s or 0) >= 300 and LDS.AwardBadge then LDS:AwardBadge(owner, "maitrise", true) end end
    if LDS.Refresh then LDS:Refresh() end
end

H.PCD = function(sender, owner, enc)
    if not owner or isMe(owner) then return end
    local a, k = A(), LDS:Key(owner)
    a.dir[k] = a.dir[k] or { name = owner, t = 0, profs = {} }
    local cd = {}
    for part in tostring(enc or ""):gmatch("[^;]+") do
        local n, r = part:match("^(.-)=(%d+)$")
        r = LDS.Num(r, now() - 30 * 86400, now() + 60 * 86400)
        if n and n ~= "" and r then cd[#cd + 1] = { n = n, r = r } end
    end
    a.dir[k].cd = cd
end

-- Liste de recettes envoyée en morceaux (le jeu limite un message à 255 caractères).
function LDS:SendRecipes(owner, prof)
    local a = A()
    local list, h
    if isMe(owner) then
        local r = a.myRecipes[prof]; if not r then return end
        list, h = r.list, r.h
    else
        local r = a.recipes[LDS:Key(owner)] and a.recipes[LDS:Key(owner)][prof]
        if not (r and r.list) then return end
        list, h = r.list, r.h
    end
    local chunks, cur = {}, {}
    local len = 0
    local head = #owner + #prof + #h + 24
    for _, tok in ipairs(list) do
        if len + #tok + 1 + head > 240 then chunks[#chunks + 1] = table.concat(cur, ","); cur, len = {}, 0 end
        cur[#cur + 1] = tok; len = len + #tok + 1
    end
    if #cur > 0 then chunks[#chunks + 1] = table.concat(cur, ",") end
    for i, c in ipairs(chunks) do LDS:Send("REC", owner, prof, h, i, #chunks, c) end
end

H.REC = function(sender, owner, prof, h, part, total, toks)
    if not owner or owner == "" or not prof or prof == "" or not h or h == "" or isMe(owner) then return end
    local a, k = A(), LDS:Key(owner)
    total = LDS.Num(total, 1, 40)
    part = total and LDS.Num(part, 1, total)
    if not part or part ~= math.floor(part) or total ~= math.floor(total) then return end
    heardRec[k .. "|" .. prof .. "|" .. h] = GetTime()
    a.recipes[k] = a.recipes[k] or {}
    local r = a.recipes[k][prof]
    if not r or r.h ~= h then r = { h = h, total = total, parts = {} }; a.recipes[k][prof] = r end
    if r.list then return end
    r.parts[part] = toks or ""
    for i = 1, total do if not r.parts[i] then return end end
    local list = {}
    for i = 1, total do for tok in r.parts[i]:gmatch("[^,]+") do list[#list + 1] = tok end end
    r.list, r.parts = list, nil
    if LDS.Refresh then LDS:Refresh() end
end

-- Quelqu'un veut les recettes d'un membre : le membre répond vite, sinon un autre qui les a (une seule fois).
H.RECQ = function(sender, owner, prof, h)
    if not owner or not prof then return end
    local a, asked = A(), GetTime()
    local key = LDS:Key(owner) .. "|" .. prof .. "|" .. (h or "")
    if isMe(owner) then
        local r = a.myRecipes[prof]
        if r and r.h == h then C_Timer.After(math.random(1, 3), function()
            if (heardRec[key] or 0) < asked then LDS:SendRecipes(me(), prof) end
        end) end
        return
    end
    local r = a.recipes[LDS:Key(owner)] and a.recipes[LDS:Key(owner)][prof]
    if r and r.list and r.h == h then
        C_Timer.After(math.random(6, 16), function()
            if (heardRec[key] or 0) < asked then LDS:SendRecipes(owner, prof) end
        end)
    end
end

-- Demande les listes de recettes qui manquent (quelques-unes à la fois).
local lastAsk = {}
function LDS:FetchMissingRecipes()
    local a, sent = A(), 0
    for k, e in pairs(a.dir) do
        for prof, p in pairs((not isMe(e.name)) and e.profs or {}) do
            if (p.n or 0) > 0 and p.h and p.h ~= "0" then
                local have = a.recipes[k] and a.recipes[k][prof]
                local id = k .. "|" .. prof .. "|" .. p.h
                if not (have and have.list and have.h == p.h) and GetTime() - (lastAsk[id] or -999) > 120 and sent < MAX_REQ_SENT then
                    lastAsk[id] = GetTime(); sent = sent + 1
                    LDS:Send("RECQ", e.name, prof, p.h)
                end
            end
        end
    end
    return sent
end

-- Toutes les recettes connues : { [jeton] = { { name = artisan, prof = métier, s = niveau }… } }
function LDS:RecipeIndex()
    local a, idx = A(), {}
    local function add(tok, who, prof, s)
        idx[tok] = idx[tok] or {}
        table.insert(idx[tok], { name = who, prof = prof, s = s or 0 })
    end
    for prof, r in pairs(a.myRecipes) do
        for _, tok in ipairs(r.list or {}) do add(tok, me(), prof, a.me[prof] and a.me[prof].s) end
    end
    for k, byProf in pairs(a.recipes) do
        local e = a.dir[k]
        if e and not isMe(e.name) then
            for prof, r in pairs(byProf) do
                local p = e.profs and e.profs[prof]
                -- Liste à jour seulement (un métier oublié depuis n'apparaît plus).
                if r.list and p and p.h == r.h then for _, tok in ipairs(r.list) do add(tok, e.name, prof, p.s) end end
            end
        end
    end
    return idx
end

-- « Qui sait faire… ? » : par jeton exact (Maj+clic) ou par nom (texte).
-- Renvoie { { tok, name, crafters = { … } }… } trié, et le nombre de recettes dont le nom n'est pas encore connu.
function LDS:FindCrafters(query, tok)
    local idx, out, unknown = LDS:RecipeIndex(), {}, 0
    local function sortCrafters(list)
        table.sort(list, function(x, y)
            local ox, oy = isMe(x.name) and 2 or (LDS:IsOnline(x.name) and 1 or 0), isMe(y.name) and 2 or (LDS:IsOnline(y.name) and 1 or 0)
            if ox ~= oy then return ox > oy end
            return (x.s or 0) > (y.s or 0)
        end)
        return list
    end
    if tok and tok ~= "" then
        if idx[tok] then out[1] = { tok = tok, name = LDS:TokenName(tok) or "?", crafters = sortCrafters(idx[tok]) } end
        return out, 0
    end
    local q = norm(strtrim(query or ""))
    if #q < 2 then return out, 0 end
    for t, list in pairs(idx) do
        local n = LDS:TokenName(t)
        if not n then unknown = unknown + 1
        elseif norm(n):find(q, 1, true) then out[#out + 1] = { tok = t, name = n, crafters = sortCrafters(list) } end
    end
    table.sort(out, function(x, y) return x.name < y.name end)
    return out, unknown
end

-- Artisans d'un métier, du plus haut niveau au plus bas : { { name, s, m, online } }
function LDS:ArtisansOf(prof)
    local a, out = A(), {}
    if a.me[prof] then out[#out + 1] = { name = me(), s = a.me[prof].s or 0, m = a.me[prof].m or 0, online = true, me = true } end
    for _, e in pairs(a.dir) do
        local p = e.profs and e.profs[prof]
        if p and not isMe(e.name) and now() - (e.t or 0) < 60 * 86400 then
            out[#out + 1] = { name = e.name, s = p.s or 0, m = p.m or 0, online = LDS:IsOnline(e.name), class = e.class }
        end
    end
    table.sort(out, function(x, y) if (x.s or 0) ~= (y.s or 0) then return (x.s or 0) > (y.s or 0) end return x.name < y.name end)
    return out
end

-- Recharges connues dans la guilde : { { who, name, ready } } triées.
function LDS:GuildCooldowns()
    local a, out = A(), {}
    for _, c in pairs(a.myCd) do out[#out + 1] = { who = me(), name = c.name, ready = c.ready } end
    for _, e in pairs(a.dir) do
        if not isMe(e.name) then for _, c in ipairs(e.cd or {}) do out[#out + 1] = { who = e.name, name = c.n, ready = c.r } end end
    end
    table.sort(out, function(x, y) return (x.ready or 0) < (y.ready or 0) end)
    return out
end

------------------------------------------------------------------------
-- Campement (WoW Forever) : la Cuisine allume le feu de camp ; chaque autre métier a un objet de camp,
-- palier 1 dès 20 de compétence, palier 2 dès 140 et palier 3 à 300 (ces deux-là avec un plan trouvé).
-- Un feu de base accueille 3 objets (5 ou 10 avec un feu amélioré) et chaque joueur n'en pose qu'un.
------------------------------------------------------------------------
function LDS:CampTier(s)
    s = tonumber(s) or 0
    return s >= 300 and 3 or (s >= 140 and 2 or (s >= 20 and 1 or 0))
end

-- Métiers d'un membre et leur niveau : les miens en direct, ceux des autres d'après l'annuaire.
function LDS:ProfsOf(name)
    local a, out = A(), {}
    if isMe(name) then
        for prof, e in pairs(a.me) do out[prof] = e.s or 0 end
        return out
    end
    local e = a.dir[LDS:Key(name or "")]
    if not e then for _, d in pairs(a.dir) do if d.name == name then e = d end end end
    for prof, p in pairs((e and e.profs) or {}) do out[prof] = p.s or 0 end
    return out
end

-- Qui allume le feu (le meilleur cuisinier) et quels objets peuvent être posés : un par métier et un par
-- personne, les plus hauts paliers d'abord. Renvoie { fire = { who, s } ou nil, objects = { { prof, who, s, tier } } }.
function LDS:CampPlan(names)
    local fire, cands = nil, {}
    for _, n in ipairs(names or {}) do
        for prof, s in pairs(LDS:ProfsOf(n)) do
            if prof == "Cuisine" then
                if (s or 0) >= 1 and (not fire or s > fire.s) then fire = { who = n, s = s } end
            elseif LDS:CampTier(s) > 0 then
                cands[#cands + 1] = { prof = prof, who = n, s = s, tier = LDS:CampTier(s) }
            end
        end
    end
    table.sort(cands, function(x, y) if x.tier ~= y.tier then return x.tier > y.tier end if x.s ~= y.s then return x.s > y.s end return x.prof < y.prof end)
    local usedWho, usedProf, objects = {}, {}, {}
    for _, c in ipairs(cands) do
        if not usedWho[c.who] and not usedProf[c.prof] then
            usedWho[c.who], usedProf[c.prof] = true, true
            objects[#objects + 1] = c
        end
    end
    return { fire = fire, objects = objects }
end

-- Métiers sans personne, ou avec un seul membre, dans la guilde (annuaire des 60 derniers jours).
-- 4e valeur : nombre de membres dont on connaît les métiers (avec l'addon 1.9+).
function LDS:ProfessionCoverage()
    local a, count, people = A(), {}, 0
    for _, prof in ipairs(LDS.PROFESSIONS) do count[prof] = 0 end
    if next(a.me) then people = 1 end
    for prof in pairs(a.me) do if count[prof] then count[prof] = count[prof] + 1 end end
    for _, e in pairs(a.dir) do
        if not isMe(e.name) and now() - (e.t or 0) < 60 * 86400 then
            if next(e.profs or {}) then people = people + 1 end
            for prof in pairs(e.profs or {}) do if count[prof] then count[prof] = count[prof] + 1 end end
        end
    end
    -- Manquants (personne) et fragiles (un seul) : métiers principaux seulement.
    local none, one = {}, {}
    for _, prof in ipairs(LDS.PROFESSIONS) do
        if not LDS.SECONDARY[prof] then
            if count[prof] == 0 then none[#none + 1] = prof elseif count[prof] == 1 then one[#one + 1] = prof end
        end
    end
    return none, one, count, people
end

-- Catalogue d'un métier : toutes les recettes connues dans la guilde, avec ceux qui savent les faire.
-- Renvoie { { tok, name, crafters, rare } } par ordre alphabétique, et le nombre dont le nom n'est pas encore connu.
-- only (facultatif) : les recettes d'un seul membre (nom), les autres artisans restent dans crafters.
function LDS:Catalogue(prof, only)
    local out, unknown = {}, 0
    local onlyKey = only and only ~= "" and LDS:Key(only)
    for tok, list in pairs(LDS:RecipeIndex()) do
        local who, has = {}, not onlyKey
        for _, c in ipairs(list) do
            if c.prof == prof then
                who[#who + 1] = c
                if onlyKey and LDS:Key(c.name) == onlyKey then has = true end
            end
        end
        if #who > 0 and has then
            local n = LDS:TokenName(tok)
            if n then out[#out + 1] = { tok = tok, name = n, crafters = who, rare = #who == 1 }
            else unknown = unknown + 1 end
        end
    end
    table.sort(out, function(x, y) return LDS.NormText(x.name) < LDS.NormText(y.name) end)
    return out, unknown
end

-- Métiers dont ce membre a partagé ses recettes : { { prof, n } } (le plus de recettes d'abord).
function LDS:RecipeProfsOf(who)
    local key, count = LDS:Key(who), {}
    for _, list in pairs(LDS:RecipeIndex()) do
        for _, c in ipairs(list) do
            if LDS:Key(c.name) == key then count[c.prof] = (count[c.prof] or 0) + 1 end
        end
    end
    local out = {}
    for prof, n in pairs(count) do out[#out + 1] = { prof = prof, n = n } end
    table.sort(out, function(x, y) if x.n ~= y.n then return x.n > y.n end return x.prof < y.prof end)
    return out
end

------------------------------------------------------------------------
-- 3 à 6. Demandes : craft, récolte, recette à apprendre ; composants.
------------------------------------------------------------------------
local function clip(s, n) s = tostring(s or ""):gsub("[~|]", " "); return LDS.Utf8Sub(strtrim(s), n) end

local function reqVisible(r)
    if r.state == "done" or r.state == "cancel" then return false end
    return now() - (r.t or 0) < REQ_LIFE
end
LDS.ReqVisible = reqVisible

function LDS:CreateRequest(o)
    local a = A()
    local id = string.format("%x%03d", now(), math.random(0, 999))
    local r = { id = id, kind = o.kind or "c", from = me(), to = o.to or "", prof = o.prof or "", tok = o.tok or "",
                qty = math.max(1, math.min(999, tonumber(o.qty) or 1)), mats = o.mats or "r", tip = 0,
                t = now(), u = now(), name = clip(o.name or LDS:TokenName(o.tok) or "", 40), note = clip(o.note, 60),
                state = "open", contrib = {}, need = {} }
    if r.name == "" then return LDS:Print("Indique l'objet voulu (son nom, ou Maj+clic sur l'objet).") end
    if r.kind == "r" and r.tok ~= "" and tonumber(r.tok) then r.need[r.tok] = r.qty end   -- récolte : il faut l'objet lui-même
    a.req[id] = r
    LDS:BroadcastRequest(r)
    local dest = (r.to ~= "" and r.to) or (r.prof ~= "" and ("tous les artisans en " .. r.prof)) or "toute la guilde"
    LDS:Print("Demande envoyée à " .. dest .. " : " .. r.qty .. "× " .. r.name .. ".")
    if LDS.Refresh then LDS:Refresh() end
    return r
end

function LDS:BroadcastRequest(r)
    LDS:Send("CRQ", r.id, r.kind, r.from, r.to, r.prof, r.tok, r.qty, r.mats, r.tip, r.t, r.name, r.note)
end

local function notifyNew(r)
    if r.notified or isMe(r.from) or now() - (r.t or 0) > 86400 then return end
    if LDS_DB.settings.alerts.craft == false then return end
    local a = A()
    local mine = isMe(r.to)
    local myProf = r.prof ~= "" and a.me[r.prof]
    local knows = r.tok ~= "" and LDS:RecipeIndex()[r.tok]
    local iKnow = false
    if knows then for _, c in ipairs(knows) do if isMe(c.name) then iKnow = true end end end
    if not (mine or (r.to == "" and (myProf or iKnow))) then return end
    r.notified = true
    local what = r.qty .. "× " .. r.name
    if r.kind == "p" then what = select(2, LDS:RecipeWord(r.prof)) .. " « " .. r.name .. " »" end
    local text = r.from .. (mine and " te demande : " or " cherche : ") .. what
    LDS:Print(gold(text) .. " — /lds metiers")
    if mine and StaticPopupDialogs and StaticPopup_Show and (not InCombatLockdown or not InCombatLockdown()) then
        StaticPopupDialogs["LDS_CRAFT_REQ"] = StaticPopupDialogs["LDS_CRAFT_REQ"] or {
            text = "%s", button1 = "Voir la demande", button2 = "Plus tard", timeout = 60, whileDead = true, hideOnEscape = true,
            OnAccept = function() if LDS.OpenAtelier then LDS:OpenAtelier("requests") end end,
        }
        pcall(StaticPopup_Show, "LDS_CRAFT_REQ", "Lien du Sang · Métiers\n" .. text)
    end
end

H.CRQ = function(sender, id, kind, from, to, prof, tok, qty, mats, tip, t, name, note)
    if not id or id == "" or not from or from == "" or not LDS.REQ_KINDS[kind or ""] then return end
    heardReq[id] = GetTime()
    local a = A()
    if a.req[id] or a.done[id] then return end
    t = LDS.Num(t, now() - REQ_LIFE, now() + 300)
    if not t then return end
    local r = { id = id, kind = kind, from = from, to = to or "", prof = prof or "", tok = (tok and tok:match("^s?%d+$")) and tok or "",
                qty = math.floor(LDS.Num(qty, 1, 999) or 1), mats = LDS.MATS[mats or ""] and mats or "r", tip = math.floor(LDS.Num(tip, 0, 99999) or 0),
                t = t, u = t, name = (name and name ~= "") and name or "?", note = note or "",
                state = "open", contrib = {}, need = {} }
    if r.kind == "r" and r.tok ~= "" and tonumber(r.tok) then r.need[r.tok] = r.qty end
    a.req[id] = r
    notifyNew(r)
    if LDS.Refresh then LDS:Refresh() end
end

-- Changement d'état : taken (pris en charge), ready (prête), refused (refusée par la personne visée),
-- done (reçue, confirmée par le demandeur), cancel (annulée par le demandeur).
function LDS:SetRequestState(id, state)
    local a = A()
    local r = a.req[id]
    if not r then return end
    if (state == "done" or state == "cancel") and not isMe(r.from) then return end
    if (state == "taken" or state == "ready" or state == "refused") and isMe(r.from) then return end
    local u = math.max(now(), (r.u or 0) + 1)
    LDS:ApplyState(r, state, me(), u)
    LDS:Send("CRS", id, state, me(), u)
    if state == "taken" then
        LDS:ComputeNeeds(r, true)
        LDS:Print("Tu t'occupes de : " .. r.qty .. "× " .. r.name .. " pour " .. r.from .. ". Clique « Prête » quand c'est fait.")
    elseif state == "ready" then
        LDS:Print("Prévenu : " .. r.from .. " sait que c'est prêt. Envoie-le par échange ou par courrier.")
    elseif state == "done" then
        LDS:RecordDone(r, u)
        LDS:Send("CRD", id, r.by or "", r.from, r.kind, r.qty, u, r.name)
        LDS:Print("Merci envoyé à " .. (r.by or "l'artisan") .. " !")
    end
    if LDS.Refresh then LDS:Refresh() end
end

function LDS:ApplyState(r, state, actor, u)
    -- Heure du changement : jamais dans le futur (sinon la demande serait bloquée pour toujours).
    u = LDS.Num(u, 0, now() + 300) or now()
    if not actor or actor == "" then return false end
    if u < (r.u or 0) then return false end
    if state == "done" or state == "cancel" then
        if actor ~= r.from and LDS:Key(actor) ~= LDS:Key(r.from) then return false end
        r.state = state
    elseif state == "refused" then
        r.refusedBy = actor
        r.to, r.state, r.by = "", "open", nil
    elseif state == "taken" or state == "ready" then
        r.state, r.by = state, actor
    else
        return false
    end
    r.u = u
    return true
end

H.CRS = function(sender, id, state, actor, u)
    local a = A()
    local r = id and a.req[id]
    heardReq[(id or "") .. "|" .. (state or "")] = GetTime()
    if not r then return end
    local before = r.state
    if not LDS:ApplyState(r, state, actor or LDS.Short(sender), u) then return end
    -- Prévenir le demandeur de ce qui arrive à sa demande.
    if isMe(r.from) and before ~= r.state or (isMe(r.from) and state == "refused") then
        if state == "taken" then LDS:Print(gold(actor .. " s'occupe de ta demande : " .. r.qty .. "× " .. r.name .. "."))
        elseif state == "ready" then
            LDS:Print(gold("Prête : " .. r.qty .. "× " .. r.name .. " ! " .. actor .. " te l'envoie (échange ou courrier). Clique « Reçue » quand tu l'as."))
            if UIErrorsFrame and UIErrorsFrame.AddMessage then UIErrorsFrame:AddMessage("Métiers : ta demande est prête", 1, .82, 0) end
        elseif state == "refused" then
            LDS:Print(actor .. " ne peut pas s'en occuper : ta demande est maintenant ouverte à tous" .. (r.prof ~= "" and (" les artisans en " .. r.prof) or "") .. ".")
            notifyNew(r)
        end
    elseif state == "refused" then
        r.notified = nil; notifyNew(r)
    end
    if LDS.Refresh then LDS:Refresh() end
end

-- Livraison confirmée : comptée pour l'artisan (badges, artisan de la semaine).
function LDS:RecordDone(r, u)
    local a = A()
    if a.done[r.id] then return end
    a.done[r.id] = { by = r.by or "", to = r.from, kind = r.kind, qty = r.qty, name = r.name, t = tonumber(u) or now() }
    if r.by and r.by ~= "" and r.kind ~= "p" then
        if isMe(r.by) then LDS:Print(gold(r.from .. " a bien reçu " .. r.qty .. "× " .. r.name .. ". Merci l'artisan !")) end
        LDS:CheckCraftBadges(r.by)
    end
end

H.CRD = function(sender, id, by, to, kind, qty, u, name)
    if not id or id == "" then return end
    heardReq[id .. "|done"] = GetTime()
    local a = A()
    if a.done[id] then return end
    u = LDS.Num(u, 0, now() + 300) or now()
    local r = a.req[id] or { id = id, from = to or "?", kind = LDS.REQ_KINDS[kind or ""] and kind or "c", qty = math.floor(LDS.Num(qty, 1, 999) or 1), name = (name and name ~= "") and name or "?" }
    r.by = (by ~= "" and by) or r.by
    if a.req[id] then a.req[id].state, a.req[id].u = "done", tonumber(u) or now() end
    LDS:RecordDone(r, u)
    if LDS.Refresh then LDS:Refresh() end
end

-- Composants (point 4) : calculés par l'artisan qui connaît la recette (ou à la création d'une récolte).
function LDS:ComputeNeeds(r, broadcast)
    local a = A()
    if r.kind ~= "c" or r.tok == "" then return end
    local rec
    for _, mr in pairs(a.myRecipes) do if mr.reag and mr.reag[r.tok] then rec = mr.reag[r.tok] end end
    if not rec then return end
    local parts = {}
    r.need, r.have = {}, {}
    for _, x in ipairs(rec) do
        local id, n = tostring(x[1]), x[2] * r.qty
        r.need[id] = n
        r.have[id] = math.min(n, LDS:ItemCount(x[1]))
        parts[#parts + 1] = id .. ":" .. n .. ":" .. r.have[id]
    end
    if broadcast and #parts > 0 then LDS:Send("CRM", r.id, table.concat(parts, ",")) end
end

H.CRM = function(sender, id, enc)
    local r = id and A().req[id]
    if not r then return end
    r.need, r.have = {}, {}
    for part in tostring(enc or ""):gmatch("[^,]+") do
        local item, n, h = part:match("^(%d+):(%d+):(%d+)$")
        if item and #item <= 9 then r.need[item] = math.min(tonumber(n) or 0, 99999); r.have[item] = math.min(tonumber(h) or 0, 99999) end
    end
    if LDS.Refresh then LDS:Refresh() end
end

-- Ce qui manque encore : { { item, need, missing } } (missing = 0 si tout est réuni).
function LDS:RequestNeeds(r)
    local out = {}
    for item, n in pairs(r.need or {}) do
        local got = ((r.have or {})[item] or 0)
        for _, c in pairs(r.contrib or {}) do if c.item == item then got = got + (c.n or 0) end end
        out[#out + 1] = { item = item, need = n, missing = math.max(0, n - got) }
    end
    table.sort(out, function(x, y) return x.item < y.item end)
    return out
end

function LDS:Contribute(id, item, n)
    local r = A().req[id]
    if not r then return end
    n = math.max(1, tonumber(n) or 1)
    r.contrib[me() .. "|" .. item] = { who = me(), item = item, n = n }
    LDS:Send("CRC", id, me(), item, n)
    local dest = r.by or r.from
    LDS:Print("Merci ! Envoie " .. n .. "× " .. (LDS:TokenName(item) or "cet objet") .. " à " .. dest .. " par courrier.")
    if LDS.Refresh then LDS:Refresh() end
end

H.CRC = function(sender, id, who, item, n)
    local r = id and A().req[id]
    if not r or not who or who == "" or not item or not item:match("^%d+$") then return end
    n = math.floor(LDS.Num(n, 1, 99999) or 1)
    r.contrib[who .. "|" .. item] = { who = who, item = item, n = n }
    if isMe(r.from) or isMe(r.by) then LDS:Print(who .. " fournit " .. (n or 1) .. "× " .. (LDS:TokenName(item) or "composant") .. " pour « " .. r.name .. " ».") end
    if LDS.Refresh then LDS:Refresh() end
end

-- Listes pour l'onglet : filtre = "open", "mine" (pour moi), "own" (les miennes), "done" (livrées).
function LDS:Requests(filter)
    local a, out = A(), {}
    if filter == "done" then
        for id, d in pairs(a.done) do out[#out + 1] = { id = id, done = true, by = d.by, from = d.to, kind = d.kind, qty = d.qty, name = d.name, t = d.t, state = "done" } end
        table.sort(out, function(x, y) return (x.t or 0) > (y.t or 0) end)
        return out
    end
    for _, r in pairs(a.req) do
        if reqVisible(r) then
            local forMe = isMe(r.to) or isMe(r.by) or (r.to == "" and r.prof ~= "" and a.me[r.prof]) or false
            if filter == "own" then if isMe(r.from) then out[#out + 1] = r end
            elseif filter == "mine" then if forMe and not isMe(r.from) then out[#out + 1] = r end
            else out[#out + 1] = r end
        end
    end
    table.sort(out, function(x, y) return (x.t or 0) > (y.t or 0) end)
    return out
end

------------------------------------------------------------------------
-- 7. Badges et artisan de la semaine (aucun point au classement Général).
------------------------------------------------------------------------
function LDS:CraftCounts(sinceT)
    local counts = {}
    for _, d in pairs(A().done) do
        if d.by and d.by ~= "" and d.kind ~= "p" and (not sinceT or (d.t or 0) >= sinceT) then
            counts[d.by] = (counts[d.by] or 0) + 1
        end
    end
    return counts
end

function LDS:ArtisanOfWeek(wk)
    wk = wk or LDS:WeekId()
    local start = LDS.WeekStart and LDS:WeekStart(wk) or 0
    local best, bestN = nil, 0
    local counts = {}
    for _, d in pairs(A().done) do
        local t = d.t or 0
        if d.by and d.by ~= "" and d.kind ~= "p" and t >= start and t < start + 7 * 86400 then counts[d.by] = (counts[d.by] or 0) + 1 end
    end
    for who, n in pairs(counts) do if n > bestN or (n == bestN and best and who < best) then best, bestN = who, n end end
    return best, bestN
end

function LDS:CheckCraftBadges(who)
    if not who or who == "" or not LDS.AwardBadge then return end
    local n = LDS:CraftCounts()[who] or 0
    if n >= 10 then LDS:AwardBadge(who, "artisan") end
    if n >= 50 then LDS:AwardBadge(who, "maitreartisan") end
end

------------------------------------------------------------------------
-- Relais : un membre qui se connecte reçoit l'annuaire et les demandes en cours.
------------------------------------------------------------------------
function LDS:AtelierHello()
    local a, n = A(), 0
    for _ in pairs(a.dir) do n = n + 1 end
    LDS:Send("ATSYNC", n)
end

H.ATSYNC = function(sender, count)
    if LDS:IsMe(sender) then return end
    local a, asked = A(), GetTime()
    count = tonumber(count) or 0
    -- Mon propre résumé, s'il y a quelque chose à dire.
    if next(a.me) then C_Timer.After(math.random(1, 4), function() LDS:ShareProfessions() end) end
    -- Les demandes en cours : leur auteur (ou l'artisan) répond vite, les autres plus tard s'il ne l'a pas fait.
    for id, r in pairs(a.req) do
        if reqVisible(r) then
            local mine = isMe(r.from) or isMe(r.by)
            C_Timer.After(mine and math.random(2, 6) or math.random(10, 25), function()
                if not mine and (heardReq[id] or 0) >= asked then return end
                if not (a.req[id] and reqVisible(a.req[id])) then return end
                LDS:BroadcastRequest(r)
                if r.state ~= "open" then LDS:Send("CRS", id, r.state, r.by or "", r.u) end
                if mine and r.need and next(r.need) and r.kind == "c" then
                    local parts = {}
                    for item, nn in pairs(r.need) do parts[#parts + 1] = item .. ":" .. nn .. ":" .. ((r.have or {})[item] or 0) end
                    LDS:Send("CRM", id, table.concat(parts, ","))
                end
            end)
        end
    end
    -- Livraisons de la semaine passée (pour que tout le monde compte les mêmes).
    for id, d in pairs(a.done) do
        if now() - (d.t or 0) < 7 * 86400 then
            local mine = isMe(d.to) or isMe(d.by)
            C_Timer.After(mine and math.random(3, 8) or math.random(12, 30), function()
                if not mine and (heardReq[id .. "|done"] or 0) >= asked then return end
                LDS:Send("CRD", id, d.by or "", d.to or "", d.kind or "c", d.qty or 1, d.t or now(), d.name or "?")
            end)
        end
    end
    -- L'annuaire des absents, seulement si le nouveau venu en connaît moins que nous.
    local mineCount = 0
    for _ in pairs(a.dir) do mineCount = mineCount + 1 end
    if count < mineCount then
        for k, e in pairs(a.dir) do
            if not isMe(e.name) and now() - (e.t or 0) < 60 * 86400 then
                C_Timer.After(math.random(8, 30), function()
                    if (heardDir[k] or 0) >= asked then return end
                    local enc = {}
                    for prof, p in pairs(e.profs or {}) do enc[#enc + 1] = prof .. ":" .. (p.s or 0) .. ":" .. (p.m or 0) .. ":" .. (p.n or 0) .. ":" .. (p.h or "0") end
                    table.sort(enc)
                    LDS:Send("PROF", e.name, e.class or "", e.t or 0, table.concat(enc, ";"))
                end)
            end
        end
    end
end

-- Nettoyage : demandes finies ou expirées depuis 30 jours.
function LDS:CleanAtelier()
    local a = A()
    for id, r in pairs(a.req) do
        if now() - math.max(r.u or 0, r.t or 0) > 30 * 86400 then a.req[id] = nil end
    end
end

function LDS:OpenAtelier(view, search)
    LDS.atelierView = view or LDS.atelierView or "requests"
    if search then LDS.atelierSearch = search end
    if LDS.OpenTab then LDS:OpenTab("atelier") end
end

function LDS:AtelierCommand(rest)
    rest = strtrim(rest or "")
    if rest == "" then return LDS:OpenAtelier("requests") end
    LDS:OpenAtelier("artisans", rest)
end

------------------------------------------------------------------------
-- Événements
------------------------------------------------------------------------
local f = CreateFrame("Frame")
LDS.SafeRegister(f, "PLAYER_LOGIN", "TRADE_SKILL_SHOW", "TRADE_SKILL_LIST_UPDATE", "TRADE_SKILL_DATA_SOURCE_CHANGED",
                 "SKILL_LINES_CHANGED", "GET_ITEM_INFO_RECEIVED")
local scanTimer, refreshTimer
f:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then
        A()
        LDS:CleanAtelier()
        C_Timer.After(8, function() LDS:ScanProfessions() end)
        C_Timer.After(28, function() if IsInGuild() and LDS:IsMember() then LDS:AtelierHello() end end)
        C_Timer.NewTicker(300, function() LDS:CleanAtelier() end)
    elseif event == "SKILL_LINES_CHANGED" then
        C_Timer.After(2, function() LDS:ScanProfessions() end)
    elseif event == "GET_ITEM_INFO_RECEIVED" then
        if refreshTimer then return end
        refreshTimer = true
        C_Timer.After(1, function() refreshTimer = nil; if LDS.atelierNeedsNames and LDS.Refresh then LDS:Refresh() end end)
    else
        -- Fenêtre de métier ouverte ou mise à jour : on lit les recettes (une fois la liste chargée).
        if scanTimer then return end
        scanTimer = true
        C_Timer.After(1.5, function() scanTimer = nil; LDS:ScanTradeSkill() end)
    end
end)

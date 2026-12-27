# Lien du Sang <LDS>

## 1.9.1
**EN** — Professions › Crafters: open a profession, then pick a crafter to see only the recipes they can make (with who else can make each one). Hover a recipe to see the item; click it to prepare a request already addressed to that crafter. On a player card, "See their recipes" opens that list directly. Crafters who have not shared their recipes yet get a short explanation.

**FR**
- Métiers › Artisans : les recettes de chaque artisan.
  - clique sur un métier, puis sur le nom d'un artisan (en haut de la liste) : tu ne vois plus que ce qu'il sait fabriquer, avec qui d'autre sait le faire ;
  - survole une recette pour voir la fiche de l'objet ; clique dessus (ou sur « Demander ») : la demande se prépare, déjà adressée à cet artisan, il ne reste qu'à choisir la quantité ;
  - sur la fiche d'un joueur, « Voir ses recettes » ouvre directement sa liste ;
  - un artisan qui n'a pas encore partagé ses recettes est signalé, avec la marche à suivre (ouvrir une fois sa fenêtre de métier).

## 1.9.0
**EN** — Redesigned, easier-to-read window: a tooltip on every button, a "?" button that explains the current page, larger minimum text sizes and better contrast on the transparent background, a new Home page ("What's next for you": next outing, who's looking for a group, profession requests for you, who's online), outing rows on two lines with every sign-up in a tooltip, a confirmation before deleting an outing, balanced member columns, a "window and text size" slider up to 150%, and several fixes (texts hidden or cut off, overlapping labels, characters missing from the fonts, request card left open on another tab). Full bug check: profession cooldowns of other members now arrive, malformed messages from other players can no longer break the window or lock a request, no more colour/link codes injected through guild messages, accented text is never cut in half, safer handling of the new client's "secret" values and renamed functions, outing deletion and appearance reset ask for confirmation. Professions follow WoW Forever: "Recipe to learn" requests use the game's word for each profession (plans, formula, schematic, pattern, recipe, manual); guild campsite outings show who lights the fire and which camp features the attendees can place (tiers at 20, 140 and 300); milestones 150/225/300 are announced, with a "Mastery" badge at 300; main professions nobody has are flagged for recruiting (Cooking, First Aid and Fishing are left out: anyone can learn them); a guild recipe catalogue (in game and on the website) highlights rare recipes; player cards show professions with an "Ask for a craft" button. New Members › Recruitment sub-tab (/lds recrute): classes of active members (seen in the last 30 days), the scarcest first; a class is "to recruit" when nobody plays it or it has under three quarters of the average; professions according to the addon; a recruitment message that updates itself, placed in the Guild Recruitment channel in one click when you are in a city (you read it and press Enter) or ready to copy elsewhere. The same needs appear on the website and on the Discord board. Removed: manual profession declaration, per-reagent contributions and tips; the welcome message no longer proposes a sponsor. Top tabs reorganised (Home · Ranking · Outings · Professions · Members · Settings; Outings has three sub-tabs: planned outings, who's available, alerts). New "Professions" tab (the guild workshop): a guild directory of professions and levels (read automatically, or declared by hand), the recipes of every member when they open their profession window, a "who can craft…?" search (by name or shift-click on an item), and requests: craft, gathering (ore, herbs, leather…) or wanted patterns, sent to one crafter or to everyone in the profession. The crafter accepts, marks it ready, the requester confirms receipt; missing reagents are listed and any member can provide them. Profession cooldowns (transmutes, Mooncloth…) are shared. New badges: Artisan (10 deliveries) and Master artisan (50), plus a weekly "Artisan of the week". Website: an Atelier section; Discord: new requests and deliveries (silently) and the artisan of the week on the weekly podium. Crafting gives no points in the overall ranking.

**FR**
- Interface revue, plus lisible et plus claire :
  - une bulle d'aide sur chaque bouton, et un bouton « ? » en haut à droite qui explique la page affichée (clic : le guide complet) ;
  - textes plus grands (plus rien de minuscule) et meilleur contraste sur le fond transparent ;
  - nouvel Accueil : ta semaine à gauche (défi, titre, ta course, qui n'était plus visible), « Ce qui t'attend » à droite (prochaine sortie, qui cherche du monde, demandes de métier pour toi, qui est en ligne) ;
  - sous-onglets présentés comme Semaine / Total / Honneur, partout pareil ;
  - sorties sur deux lignes (quand, où, qui organise / inscrits et rôles), tous les inscrits au survol, et confirmation avant de supprimer une sortie ;
  - membres répartis sur deux colonnes équilibrées, avec une bulle par membre (rang, dernière connexion, ancienneté, version de l'addon) ;
  - réglage « Taille de la fenêtre et du texte » jusqu'à 150 % ;
  - corrections : libellés qui se chevauchaient (Qui est dispo ?, Mes métiers), textes coupés (sorties, demandes), caractères absents des polices (flèche, point, coche), fiche d'une demande restée ouverte sur un autre onglet, mini-barre lisible.
- Métiers de WoW Forever :
  - « Recette à apprendre » remplace « Patron recherché », avec le mot du jeu selon le métier : plans (Forge), formule (Enchantement), schéma (Ingénierie), patron (Couture, Travail du cuir), recette (Alchimie, Cuisine), manuel (Secourisme) ;
  - campement de guilde : nouveau type de sortie « Camp ». L'addon montre qui allume le feu (le meilleur en Cuisine) et quels objets de camp les inscrits peuvent poser (un par personne ; palier 1 dès 20, palier 2 dès 140, palier 3 à 300 avec le plan) ;
  - paliers 150, 225 et 300 annoncés à la guilde (chacun rapporte un point d'Héritage aux métiers d'artisanat), badge « Maîtrise » à 300 ;
  - métiers manquants : les métiers principaux que personne n'a dans la guilde sont signalés « à recruter » (onglet Artisans, site et tableau Discord) ; Cuisine, Secourisme et Pêche n'y sont pas, tout le monde peut les apprendre ;
  - catalogue des recettes : clique sur un métier dans Artisans pour voir toutes ses recettes connues dans la guilde, les rares (un seul membre) signalées ; sur le site, recherche « Qui sait faire… ? » ;
  - fiche d'un joueur : ses métiers et un bouton « Lui demander un craft » ;
  - Mes métiers : ton objet de camp et tes prochains paliers ;
  - retirés pour simplifier : la déclaration d'un métier à la main (le jeu donne tes métiers), le « Je fournis » composant par composant et le pourboire.
- Recrutement (Membres › Recrutement, ou /lds recrute) :
  - les classes des membres actifs (vus ces 30 jours), les moins nombreuses en haut ; « à recruter » quand personne ne la joue ou qu'elle compte moins des trois quarts de la moyenne ;
  - les métiers d'après l'addon (seulement quand 5 membres au moins partagent les leurs) ;
  - une annonce qui se met à jour toute seule : en ville, un clic la met dans le canal Recrutement (tu la relis, puis Entrée) ; ailleurs, « Copier le texte » ;
  - les mêmes besoins sur le site (« Recrutement ouvert ») et dans le tableau Discord (« On recrute »).
- Membres : le nombre de connectés et de membres avec l'addon passe en bas de la page.
- Message de bienvenue aux nouveaux : plus de parrain proposé (trois messages : bienvenue, Discord, addon).
- Contrôle complet des bugs :
  - les recharges de métier (transmutations, étoffe lunaire…) des autres membres arrivent enfin (elles se perdaient à l'envoi) ;
  - un message abîmé ou trafiqué venu d'un autre joueur ne peut plus casser la fenêtre, afficher des chiffres absurdes ni bloquer une demande de métier ;
  - plus aucun code de couleur, lien ou image glissé dans un message de la guilde ;
  - les textes trop longs sont coupés sans abîmer les lettres accentuées ;
  - client récent : valeurs « secrètes » de la liste de guilde jamais testées, fonctions renommées prises en charge (écrire à un membre, couleur des objets) ;
  - le bouton « Barème » ne chevauche plus le tableau d'honneur, la liste des membres ne passe plus sous le bas de la fenêtre, les noms accentués s'écrivent bien en majuscules (Ø, Ñ, Æ…) ;
  - confirmation avant « Réglages par défaut » ;
  - site : tes propres métiers et recharges apparaissent même si ta fiche manquait à l'annuaire ; Discord : « 3 inscrits sur 5 places » au lieu de « 3/5 places inscrit(s) ».
- Onglets du haut revus, la fenêtre est moins chargée : Accueil · Classement · Sorties · Métiers · Membres · Réglages. « Sorties » regroupe trois sous-onglets : Sorties prévues, Qui est dispo ? et Alertes. « Réglages » remplace « Apparence ».
- Nouvel onglet « Métiers » (l'atelier de la guilde) : qui sait fabriquer quoi, et des demandes en quelques clics, avec trois sous-onglets : Demandes, Artisans et Mes métiers.
- Annuaire des métiers : métiers et niveaux de chacun, lus tout seuls (ou déclarés à la main dans « Mes métiers »).
- Recettes de chacun, partagées quand on ouvre sa fenêtre de métier, et recherche « qui sait faire… ? » par nom ou par Maj+clic sur un objet.
- Demandes de craft, de récolte (minerai, herbes, cuir…) ou de patron recherché, à un artisan précis ou à tout le métier, avec quantité, composants et pourboire. L'artisan reçoit une fenêtre, prend la demande en charge, la marque « prête », et tu confirmes la réception.
- Composants : la demande montre ce qui manque, et n'importe quel membre peut cliquer « Je fournis ».
- Recharges des métiers (transmutations, étoffe lunaire…) visibles par toute la guilde.
- Nouveaux badges : Artisan (10 livraisons) et Maître artisan (50), et un « Artisan de la semaine ». Les crafts ne rapportent pas de points au classement Général.
- Site : nouvelle section Atelier (demandes en cours, livraisons, artisans par métier). Discord : nouvelles demandes et livraisons (sans notification) et l'artisan de la semaine avec le podium.
- Commande : /lds metiers [objet] (ou /lds atelier). Réglage : « Demandes de métier » dans Sorties › Alertes. Sur le site et Discord, la section s'appelle maintenant « Métiers ».

## 1.8.0
**EN** — "Who's available?" tab to find people to play with right now; 1v1 duels from a member's card; one-click invite of everyone signed up to an outing; a sponsor (an online member close in level) proposed to each newcomer; your weekly race (players just above and below you) and your share of the weekly challenge on the home page; challenge targets now follow the guild (last week's total + 10%); two new badges (Faithful, Veteran); arrivals and departures tracked; a short summary when you come back after two weeks or more. Fixes: /lds aide now shows help (the alert is /lds alerte), right-click on the minimap button asks for confirmation, messages blocked during a PvP match are sent afterwards (alerts first), badges earned at login are announced, outings are resent by any member who knows them, the goal editor resets its number when the category changes. Website and Discord: every member listed with addon version, full player cards, outing calendar to subscribe to, a live guild board on Discord and quieter notifications.

**FR**
- Nouvel onglet « Dispo » : « je cherche du monde » pour un donjon, un champ de bataille, du PvP sauvage ou des quêtes. Les membres connectés voient l'annonce et peuvent t'écrire ou t'inviter en un clic (aussi /lds dispo donjon Maraudon).
- Duel : sur la fiche d'un membre, bouton « Duel » (le plus de victoires PvP, de temps de jeu, de niveaux ou de points, ce soir, en 24 h ou en 7 jours). Le gagnant est annoncé en jeu, sur le site et sur Discord.
- Sorties : l'organisateur ou un officier invite tous les inscrits en un clic (bouton « Inviter » ou /lds inviter). Les sorties sont renvoyées par tous ceux qui les connaissent, même si l'organisateur n'est pas connecté.
- Accueil : « Ta course » montre les joueurs juste au-dessus et juste en dessous de toi cette semaine, avec l'écart, et ta part du défi.
- Défi de la semaine : la cible suit maintenant la guilde (total de la semaine d'avant + 10 %).
- Nouveaux : un parrain (membre connecté de niveau proche) est proposé à chaque nouveau ; les officiers sont prévenus au 14e et au 28e jour.
- Deux nouveaux badges : Fidèle (4 semaines avec au moins 1 h de jeu) et Vétéran (12 semaines).
- Retour après 2 semaines ou plus : petit résumé de ce qui a changé.
- Message de bienvenue aux nouveaux revu : avec leur prénom, le Discord, le nom exact de l'addon sur CurseForge (« LDS - Lien du Sang ») et leur parrain. Si le maître de guilde n'est pas connecté, un officier l'envoie à sa place (un seul).
- Corrections : /lds aide affiche l'aide (l'alerte, c'est /lds alerte) ; le clic droit sur le bouton de la minicarte demande confirmation ; les messages bloqués pendant un match PvP partent après (les alertes en premier) ; les badges gagnés à la connexion sont annoncés ; l'éditeur d'objectif propose le bon nombre quand on change de catégorie ; impossible de créer une sortie dans le passé.
- Site et Discord : tous les membres affichés avec leur version de l'addon, fiches complètes, agenda des sorties auquel s'abonner, tableau de la guilde mis à jour sur Discord et notifications plus discrètes.

## 1.6.0
**EN** — Direction arrow to an alert (press "On my way"), an on-screen mini bar (weekly rank and guild goal), badges, outings with slots and roles (tank, healer, damage), a private welcome message from the guild master to new members, player cards (click a name), guild records (best week in each category), an automatic weekly challenge when no officer sets a goal, raid/outing reminders 30 minutes before, an inactive-members list for officers, and a much more transparent window by default. Officers can set the weekly goal from the Home tab. New versions are announced in guild chat only by the guild master. History no longer shows duplicates. Website: Hall of Fame, records and the weekly goal. Discord: achievements, new outings, reached goals and an evening summary are posted automatically.

**FR**
- Flèche de direction : « J'arrive » sur une alerte affiche une flèche qui montre où aller et la distance, jusqu'à l'arrivée (aussi avec /lds fleche).
- Mini-barre à l'écran : ton rang de la semaine et l'objectif de la guilde, sans ouvrir la fenêtre. Déplaçable, désactivable dans Apparence.
- Badges : Centurion, Marathon, Fusée, Increvable, Champion et Pilier, sur la fiche du joueur, sur le site et annoncés sur Discord.
- Sorties avec places et rôles (tank, soin, dégâts) : à l'inscription on choisit son rôle, et la sortie montre ce qui manque.
- Maître de guilde : message privé de bienvenue aux nouveaux membres, avec le lien de l'addon (rien dans le chat de guilde).
- Fiche joueur : clique sur un nom du classement ou du tableau d'honneur pour voir ses chiffres de la semaine et au total, ses meilleures semaines et ses records.
- Records de la guilde : la meilleure semaine jamais vue dans chaque catégorie, en tête du tableau d'honneur (et sur le site).
- Défi de la semaine : quand aucun officier n'a fixé d'objectif, un défi différent chaque semaine (Général, PvP, Leveling, Temps de jeu), le même pour tous.
- Rappel de sortie : 30 minutes avant une sortie où tu es inscrit, un rappel s'affiche (avec un son si les sons d'alerte sont activés).
- Officiers : bouton « Modifier l'objectif » sur l'Accueil, et interrupteur « Inactifs seulement (14 j +) » dans l'onglet Membres.
- Fenêtre beaucoup plus transparente par défaut (on voit le jeu derrière, plus de grand fond blanc). Réglable dans Apparence.
- L'annonce des nouvelles versions dans le chat de guilde n'est plus faite que par le maître de guilde, une seule fois, à sa connexion.
- Historique : plus de doublons, et chaque joueur toujours sous le même nom.
- Site : tableau d'honneur, records, objectif (ou défi) de la semaine et page de chaque joueur (12 dernières semaines, podiums, records, badges). Mis à jour toutes les heures.
- Discord : exploits, nouvelles sorties, objectif atteint et résumé du soir publiés automatiquement.

## 1.5.1
**EN** — New versions are now announced in guild chat (once, by an officer who already has the update) and on Discord.

**FR**
- Les nouvelles versions sont annoncées dans le chat de guilde (une seule fois, par un officier qui a déjà la mise à jour) et sur Discord.

## 1.5.0
**EN** — Live leaderboards: every change (kill, death, level) reaches the guild within a second or two, time played is shared every minute, the newest numbers always win, and a member who logs in also receives the stats of members who are offline, so everyone sees the same ranking, right from the first install. "Total" now counts since the character was created (official /played time, lifetime honorable kills, game death statistic, overall score recomputed), while the weekly ranking stays. New names: Overall, Leveling, PvP, Time Played, Deaths. Title thresholds rescaled for lifetime totals. Lighter: the big window is only built the first time you open it, display refreshes are grouped and nothing is drawn while it is closed. New animations, including an animated window border, each one can be turned on or off in the Look tab. New command: /lds perf. New: Hall of Fame (weekly winners, kept 12 weeks) with a Monday recap, weekly guild goal with a live progress bar (officers can change it with /lds objectif), small leaderboard notifications ("Zul passes you in PvP"), progress toward your next title, and a notice when a newer addon version exists. Fixed: some labels (such as "Montée") could stay blank the very first time the addon was launched.

**FR**
- Classement en direct : un changement (victoire, mort, niveau) arrive chez toute la guilde en une ou deux secondes, le temps de jeu est partagé chaque minute, et c'est toujours la mesure la plus récente qui gagne.
- Tout le monde voit les mêmes chiffres : à la connexion, les membres en ligne t'envoient aussi les stats des absents.
- Dès la première installation, le classement est rempli : tes stats du jeu (depuis la création du personnage) partent dès la connexion et tu reçois celles de toute la guilde.
- « Total » compte depuis la création du personnage : temps de jeu officiel (/played), victoires honorables, morts (statistique du jeu) et score Général recalculé. Le classement de la semaine ne change pas.
- Catégories renommées : Général, Leveling, PvP, Temps de jeu, Morts.
- Titres recalés sur le total depuis la création : Lame 500, Croc 1 500, Écorcheur 4 000, Champion du Sang 10 000.
- Plus léger : la grande fenêtre n'est construite qu'à sa première ouverture, et l'affichage n'est redessiné que fenêtre ouverte, en regroupant les mises à jour.
- Nouvelles animations : ouverture de la fenêtre, contour animé de la fenêtre, changement d'onglet, barres et podium du classement, alertes qui clignotent. Chacune s'active ou se coupe dans l'onglet Apparence.
- Tableau d'honneur : bouton « Honneur » du Classement, avec le 1er de chaque catégorie semaine après semaine (12 semaines gardées) ; le lundi, bilan de la semaine passée dans le chat (/lds honneur).
- Objectif de la guilde : barre commune sur l'Accueil, remplie en direct par toute la guilde (2 000 points par défaut, réglable par les officiers avec /lds objectif).
- Petites notifications : « Zul te dépasse en PvP », « Tu dépasses Zul : tu es 1er », objectif atteint (réglable dans l'onglet Alertes).
- Ton titre et les points qui manquent pour le suivant, sur l'Accueil.
- Prévient quand une version plus récente de l'addon existe.
- Nouvelle commande : /lds perf (mémoire utilisée par l'addon).
- Corrigé : au tout premier lancement de l'addon, certains libellés (comme « Montée ») pouvaient rester vides jusqu'au /reload.

## 1.4.7
**EN** — Faster updates: your stats reach the guild a few seconds after a kill, a death, a level or a sign-up (instead of every 10 minutes), and every 2 minutes otherwise. While the window is open, it refreshes every 5 seconds, the guild roster every 20 seconds, and other members are asked for their latest stats once a minute.

**FR**
- Mises à jour plus rapides : tes stats partent vers la guilde quelques secondes après une victoire, une mort, un niveau ou une inscription (au lieu de toutes les 10 minutes), et toutes les 2 minutes sinon.
- Fenêtre ouverte : affichage rafraîchi toutes les 5 secondes, liste de guilde toutes les 20 secondes, et les autres membres renvoient leurs stats à jour une fois par minute.
- Les membres répondent en 1 à 4 secondes (au lieu de 2 à 12).

## 1.4.6
**EN** — Members tab: a small emblem marks the members who have the addon (hover it to see their version), and a new "Show offline" switch lists offline members too, with when they were last seen.

**FR**
- Onglet Membres : un petit emblème indique les membres qui ont l'addon (survole-le pour voir leur version).
- Nouvel interrupteur « Afficher les hors ligne » : les membres hors ligne apparaissent aussi, grisés, avec leur dernière connexion (« vu il y a 3 j »).

## 1.4.5
**EN** — New title font: Pirata One, a very readable gothic font. Pick it in Look > Title font (New Rocker, Pirata One or Classic). Your previous choice is kept.

**FR**
- Nouvelle police des titres : Pirata One, une gothique très lisible. À choisir dans Apparence > Police des titres (New Rocker, Pirata One ou Classique).
- Ton choix précédent est conservé.

## 1.4.4
**EN** — New: pick the addon's color in the Look tab with color swatches: three reds (default), gold, green, blue or purple. In the Night theme, panels and lines follow the chosen color.

**FR**
- Nouveau : choisis la couleur de l'addon dans l'onglet Apparence, avec des pastilles : trois rouges (par défaut), or, vert, bleu ou violet.
- En thème Nuit, les panneaux et les filets suivent la couleur choisie.

## 1.4.3
**EN** — Fix: on WoW Forever (first name + surname), your own character could still appear twice in the leaderboard ("Esrash" and "Esrash Aktar"). The addon now recognises its own messages echoed back by the guild, merges the duplicate and shows your full name. Your own alerts no longer pop up on your screen.

**FR**
- Correction : sur WoW Forever (prénom + nom de famille), ton personnage pouvait encore apparaître deux fois dans le classement (« Esrash » et « Esrash Aktar »). L'addon reconnaît maintenant ses propres messages renvoyés par la guilde, fusionne le doublon et affiche ton nom complet.
- Tes propres alertes ne s'affichent plus en fenêtre sur ton écran.

## 1.4.2
**EN** — Permanent direct download link for the latest version: https://panzakk.github.io/LDS/telecharger/

**FR** — Lien de téléchargement direct et permanent de la dernière version : https://panzakk.github.io/LDS/telecharger/

## 1.4.1
**EN** — Fix: a player could appear twice in the leaderboard (name with and without realm). Each player now has a single identity; existing duplicates are merged automatically at login.

**FR**
- Correction : un joueur pouvait apparaître deux fois dans le classement (nom avec et sans royaume). Chaque joueur a maintenant une identité unique, et les doublons déjà enregistrés sont fusionnés automatiquement à la connexion.

## 1.4.0
**EN** — Redesigned incoming alert (exact place, zone, continent, coordinates and message, "Show map" button); new default look (transparent, Paper theme, Blood red); fix for the members-only screen getting stuck at login; robustness fixes for the WoW Forever client.

**FR**
- Alerte reçue redessinée : nom sur une ligne (taille ajustée), lieu exact (ex. Rog'mar), puis sous-zone, zone et continent, coordonnées et message, sans chevauchement.
- Nouveau bouton « Voir la carte » : place un point et ouvre la carte sur le lieu de l'alerte.
- Le lieu exact est aussi dans le message du chat et au centre de l'écran.
- Apparence par défaut : mode transparent, thème Papier, rouge Sang, titres gothiques, fenêtre à 95 %, fond à 80 %.
- Correction : l'addon pouvait rester bloqué sur « Réservé aux membres » quand la guilde n'était pas encore chargée à la connexion.
- Robustesse : compatibilité avec les fonctions absentes ou protégées du client, messages de guilde via l'API moderne, polices et accents vérifiés, position de la fenêtre mémorisée.
- Nouvelle commande `/lds debug` pour le diagnostic.

## 1.3.2
- Reconnaissance du nom de guilde plus tolérante (majuscules, accents, espaces, « LDS »).

## 1.3.1
- Première mise à jour publiée automatiquement sur CurseForge.
- Lien du projet CurseForge ajouté à l'addon.

## 1.3.0
- **Mode transparent** (onglet Apparence ou `/lds transparent`) : le jeu reste visible derrière la fenêtre, avec une opacité réglable de 0 à 80 %. Le texte passe en clair avec une ombre pour rester lisible.
- Thème **Nuit** revu : noir profond et rouge, sans tons bruns ni jaunes.
- Rouges d'accent : Sang, Écarlate, Bordeaux.
- Classement : 6 lignes par page, sans chevauchement avec la ligne « Toi ».

## 1.2.0
- Nouvelle interface dans le style du site : en-tête avec navigation, emblème, bande de chiffres, classement sur fond sombre avec podium et barres.
- Onglet **Apparence** : thème Papier ou Nuit, couleur d'accent (Sang, Braise, Or), police des titres, taille, opacité, bouton de minicarte, verrouillage, animations.
- Onglet **Alertes** : chacun choisit ce qu'il reçoit (alertes on/off, fenêtre, son, centre de l'écran, chat, silence en combat ou en instance, annonces de sorties et d'exploits).
- Addon réservé aux membres de la guilde : les autres joueurs voient un message avec le lien du Discord pour nous rejoindre.
- Nouvelles commandes : `/lds alertes on|off`, `/lds options`.
- Entrée dans Options > AddOns.

## 1.1.0
- Classements : Points de Sang, Montée, Chasseur, Fidèle, Lanterne rouge (semaine et total) et titres de Sang.
- Messages vers la guilde et Discord (`/lds msg`), exploits partagés.

## 1.0.0
- Appel aux armes PvP, sorties de guilde, membres en ligne, liens Discord et site.

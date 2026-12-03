# Guild Warhorn

Addon World of Warcraft (WoW Forever et Retail) pour n'importe quelle guilde : appels aux armes avec le lieu exact, sorties de guilde et classements de la semaine. Ni site ni serveur : tout passe par le canal d'addon de la guilde.

- `GuildWarhorn/` : l'addon (à copier dans `Interface/AddOns`).
- `description.md` : description CurseForge (anglais puis français).
- `CHANGELOG.md` : journal des versions.

Publication : la version est lue dans `GuildWarhorn/GuildWarhorn.toc` (ligne `## Version:`). Quand elle change sur `main`, le workflow `warhorn.yml` envoie l'addon sur CurseForge et crée une version GitHub `warhorn-vX.Y.Z`.

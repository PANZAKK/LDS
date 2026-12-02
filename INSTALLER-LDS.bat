<# : batch
@echo off
title Installation de l'addon Lien du Sang (LDS)
powershell -NoProfile -ExecutionPolicy Bypass -Command "iex ((Get-Content -LiteralPath '%~f0' -Raw))"
echo.
pause
exit /b
#>

# ---------------------------------------------------------------------------
# Installe ou met a jour l'addon Lien du Sang (LDS) pour WoW Forever.
# Telecharge la derniere version depuis GitHub et la copie dans le dossier
# Interface\AddOns du jeu. Aucune donnee n'est envoyee.
# ---------------------------------------------------------------------------
$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$Repo = 'PANZAKK/LDS'
$Fallback = 'https://github.com/PANZAKK/LDS/releases/download/v1.3.1/LienDuSang-1.3.1.zip'

function Say($t, $c = 'Gray') { Write-Host $t -ForegroundColor $c }

Say ''
Say '  LIEN DU SANG <LDS> - installation de l''addon' Red
Say '  ----------------------------------------------' DarkRed
Say ''

# 1. Trouver le dossier du jeu
$roots = New-Object System.Collections.Generic.List[string]
foreach ($k in 'HKLM:\SOFTWARE\WOW6432Node\Blizzard Entertainment\World of Warcraft',
                'HKLM:\SOFTWARE\Blizzard Entertainment\World of Warcraft') {
    try {
        $p = (Get-ItemProperty -Path $k -ErrorAction Stop).InstallPath
        if ($p) { $roots.Add((Split-Path ($p.TrimEnd('\')) -Parent)) }
    } catch {}
}
foreach ($d in (Get-PSDrive -PSProvider FileSystem | ForEach-Object { $_.Root })) {
    foreach ($sub in 'Jeux\Battle.net\World of Warcraft', 'Program Files (x86)\World of Warcraft',
                     'Program Files\World of Warcraft', 'Games\World of Warcraft', 'Jeux\World of Warcraft',
                     'World of Warcraft', 'Battle.net\World of Warcraft') {
        $roots.Add((Join-Path $d $sub))
    }
}

$wow = $null
foreach ($r in $roots) {
    if ((Test-Path (Join-Path $r '_forever_')) -or (Test-Path (Join-Path $r '_retail_'))) { $wow = $r; break }
}
if (-not $wow) {
    Say 'Je n''ai pas trouve le dossier de World of Warcraft.' Yellow
    $wow = Read-Host 'Colle ici le chemin du dossier "World of Warcraft" (celui qui contient _forever_)'
    $wow = $wow.Trim('"', ' ')
}
$flavor = if (Test-Path (Join-Path $wow '_forever_')) { '_forever_' } elseif (Test-Path (Join-Path $wow '_retail_')) { '_retail_' } else { $null }
if (-not $flavor) { Say "Dossier invalide : $wow (ni _forever_ ni _retail_ dedans)." Red; return }

$addons = Join-Path $wow "$flavor\Interface\AddOns"
New-Item -ItemType Directory -Force -Path $addons | Out-Null
Say "Jeu trouve      : $wow"
Say "Dossier addons  : $addons"

# 2. Trouver la derniere version
$url = $Fallback; $version = '1.3.1'
try {
    $rel = Invoke-RestMethod -Uri "https://api.github.com/repos/$Repo/releases/latest" -Headers @{ 'User-Agent' = 'LDS-installer' }
    $asset = $rel.assets | Where-Object { $_.name -like 'LienDuSang-*.zip' } | Select-Object -First 1
    if ($asset) { $url = $asset.browser_download_url; $version = $rel.tag_name.TrimStart('v') }
} catch { Say 'Version la plus recente introuvable, installation de la 1.3.1.' Yellow }
Say "Version         : $version"

# 3. Telecharger et installer
$tmp = Join-Path $env:TEMP "LienDuSang-$version.zip"
$tmpDir = Join-Path $env:TEMP "LienDuSang-install"
Say ''
Say 'Telechargement...'
Invoke-WebRequest -Uri $url -OutFile $tmp -UseBasicParsing
if (Test-Path $tmpDir) { Remove-Item $tmpDir -Recurse -Force }
Expand-Archive -Path $tmp -DestinationPath $tmpDir -Force
$src = Join-Path $tmpDir 'LienDuSang'
if (-not (Test-Path (Join-Path $src 'LienDuSang.toc'))) { Say 'Archive inattendue, installation annulee.' Red; return }

$dest = Join-Path $addons 'LienDuSang'
if (Test-Path $dest) { Remove-Item $dest -Recurse -Force }
Copy-Item $src $dest -Recurse -Force
Remove-Item $tmp, $tmpDir -Recurse -Force -ErrorAction SilentlyContinue

Say ''
Say "Addon Lien du Sang $version installe !" Green
Say "  -> $dest" DarkGray
Say ''
if (Get-Process -Name 'Wow*' -ErrorAction SilentlyContinue) {
    Say 'WoW est ouvert : reviens a l''ecran de selection des personnages, ou tape /reload en jeu.' Yellow
} else {
    Say 'Lance le jeu, puis tape /lds pour ouvrir l''addon.' Yellow
}
Say 'Si l''addon n''apparait pas : ecran des personnages > AddOns > coche "Lien du Sang"' DarkGray
Say '(et "Charger les addons obsoletes" si besoin).' DarkGray
Say 'Relance ce fichier a tout moment pour installer la derniere mise a jour.' DarkGray

<# : batch
@echo off
setlocal
title Installation de l'addon Lien du Sang (LDS)
set "LDS_BAT=%~f0"
powershell -NoProfile -ExecutionPolicy Bypass -Command "iex ([IO.File]::ReadAllText($env:LDS_BAT))"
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
$ProgressPreference = 'SilentlyContinue'
try { [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12 } catch {}
$Repo   = 'PANZAKK/LDS'
$Latest = 'https://github.com/PANZAKK/LDS/releases/latest/download/LienDuSang.zip'
$Log    = Join-Path $env:TEMP 'LDS-installation.log'
try { Set-Content -LiteralPath $Log -Value ("Installation LDS " + (Get-Date)) } catch {}

function Say($t, $c = 'Gray') {
    Write-Host $t -ForegroundColor $c
    try { Add-Content -LiteralPath $Log -Value $t } catch {}
}

function Find-WoW {
    $roots = New-Object System.Collections.Generic.List[string]
    foreach ($k in 'HKLM:\SOFTWARE\WOW6432Node\Blizzard Entertainment\World of Warcraft',
                    'HKLM:\SOFTWARE\Blizzard Entertainment\World of Warcraft') {
        try {
            $p = (Get-ItemProperty -Path $k -ErrorAction Stop).InstallPath
            if ($p) { $roots.Add((Split-Path ($p.TrimEnd('\')) -Parent)) }
        } catch {}
    }
    foreach ($k in 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\World of Warcraft',
                    'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\World of Warcraft') {
        try {
            $p = (Get-ItemProperty -Path $k -ErrorAction Stop).InstallLocation
            if ($p) { $roots.Add($p.TrimEnd('\')) }
        } catch {}
    }
    $drives = @()
    try { $drives = [IO.DriveInfo]::GetDrives() | Where-Object { $_.IsReady -and ($_.DriveType -eq 'Fixed' -or $_.DriveType -eq 'Removable') } | ForEach-Object { $_.RootDirectory.FullName } } catch {}
    foreach ($d in $drives) {
        foreach ($sub in 'Jeux\Battle.net\World of Warcraft', 'Program Files (x86)\World of Warcraft',
                         'Program Files\World of Warcraft', 'Games\World of Warcraft', 'Jeux\World of Warcraft',
                         'World of Warcraft', 'Battle.net\World of Warcraft', 'Program Files (x86)\Battle.net\World of Warcraft') {
            $roots.Add((Join-Path $d $sub))
        }
    }
    foreach ($flavor in '_forever_', '_retail_') {
        foreach ($r in $roots) {
            try { if (Test-Path -LiteralPath (Join-Path $r $flavor)) { return $r } } catch {}
        }
    }
    return $null
}

try {
    Say ''
    Say '  LIEN DU SANG <LDS> - installation de l''addon' Red
    Say '  ----------------------------------------------' DarkRed
    Say ''

    # 1. Trouver le dossier du jeu
    $wow = Find-WoW
    if (-not $wow) {
        Say 'Je n''ai pas trouve le dossier de World of Warcraft.' Yellow
        $wow = Read-Host 'Colle ici le chemin du dossier "World of Warcraft" (celui qui contient _forever_)'
        $wow = $wow.Trim().Trim('"').TrimEnd('\')
        if ((Split-Path $wow -Leaf) -in '_forever_', '_retail_') { $wow = Split-Path $wow -Parent }
    }
    $flavor = if (Test-Path -LiteralPath (Join-Path $wow '_forever_')) { '_forever_' } elseif (Test-Path -LiteralPath (Join-Path $wow '_retail_')) { '_retail_' } else { $null }
    if (-not $flavor) { throw "Dossier invalide : $wow (ni _forever_ ni _retail_ dedans)." }

    $addons = Join-Path $wow "$flavor\Interface\AddOns"
    New-Item -ItemType Directory -Force -Path $addons | Out-Null
    Say "Jeu trouve      : $wow"
    Say "Dossier addons  : $addons"

    # 2. Telecharger la derniere version
    $tmp    = Join-Path $env:TEMP 'LienDuSang-derniere.zip'
    $tmpDir = Join-Path $env:TEMP 'LienDuSang-install'
    Say ''
    Say 'Telechargement de la derniere version...'
    try {
        Invoke-WebRequest -Uri $Latest -OutFile $tmp -UseBasicParsing -UserAgent 'LDS-installer'
    } catch {
        Say 'Lien direct indisponible, nouvel essai par l''API GitHub...' Yellow
        $rel = Invoke-RestMethod -Uri "https://api.github.com/repos/$Repo/releases/latest" -UserAgent 'LDS-installer'
        $asset = $rel.assets | Where-Object { $_.name -like 'LienDuSang*.zip' } | Select-Object -First 1
        if (-not $asset) { throw 'Aucun fichier de l''addon trouve sur GitHub.' }
        Invoke-WebRequest -Uri $asset.browser_download_url -OutFile $tmp -UseBasicParsing -UserAgent 'LDS-installer'
    }

    # 3. Decompresser
    if (Test-Path -LiteralPath $tmpDir) { Remove-Item -LiteralPath $tmpDir -Recurse -Force }
    try {
        Expand-Archive -LiteralPath $tmp -DestinationPath $tmpDir -Force
    } catch {
        Add-Type -AssemblyName System.IO.Compression.FileSystem
        [IO.Compression.ZipFile]::ExtractToDirectory($tmp, $tmpDir)
    }
    $src = Join-Path $tmpDir 'LienDuSang'
    $toc = Join-Path $src 'LienDuSang.toc'
    if (-not (Test-Path -LiteralPath $toc)) { throw 'Archive inattendue, installation annulee.' }
    $version = '?'
    $m = Select-String -LiteralPath $toc -Pattern '^## Version:\s*(.+)$' | Select-Object -First 1
    if ($m) { $version = $m.Matches[0].Groups[1].Value.Trim() }
    Say "Version         : $version"

    # 4. Copier fichier par fichier (le jeu peut rester ouvert : rien n'est supprime d'abord)
    $dest = Join-Path $addons 'LienDuSang'
    New-Item -ItemType Directory -Force -Path $dest | Out-Null
    $srcFull  = (Get-Item -LiteralPath $src).FullName.TrimEnd('\')
    $destFull = (Get-Item -LiteralPath $dest).FullName.TrimEnd('\')
    $keep = @{}
    $failed = New-Object System.Collections.Generic.List[string]
    foreach ($f in (Get-ChildItem -LiteralPath $srcFull -Recurse -File)) {
        $rel = $f.FullName.Substring($srcFull.Length).TrimStart('\')
        $keep[$rel.ToLower()] = $true
        $target = Join-Path $destFull $rel
        $dir = Split-Path $target -Parent
        if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
        $same = $false
        if (Test-Path -LiteralPath $target) {
            try { $same = (Get-FileHash -LiteralPath $target).Hash -eq (Get-FileHash -LiteralPath $f.FullName).Hash } catch {}
        }
        if (-not $same) {
            try { Copy-Item -LiteralPath $f.FullName -Destination $target -Force } catch { $failed.Add($rel) }
        }
    }
    # Fichiers d'anciennes versions qui n'existent plus
    foreach ($f in (Get-ChildItem -LiteralPath $destFull -Recurse -File)) {
        $rel = $f.FullName.Substring($destFull.Length).TrimStart('\')
        if (-not $keep.ContainsKey($rel.ToLower())) { try { Remove-Item -LiteralPath $f.FullName -Force } catch {} }
    }
    Remove-Item -LiteralPath $tmp, $tmpDir -Recurse -Force -ErrorAction SilentlyContinue

    Say ''
    if ($failed.Count -gt 0) {
        Say "Certains fichiers n'ont pas pu etre remplaces (utilises par le jeu) :" Yellow
        foreach ($r in $failed) { Say "  - $r" DarkGray }
        Say 'Ferme World of Warcraft, puis relance ce fichier.' Yellow
    } else {
        Say "Addon Lien du Sang $version installe !" Green
        Say "  -> $dest" DarkGray
        Say ''
        if (Get-Process -Name 'Wow*' -ErrorAction SilentlyContinue) {
            Say 'WoW est ouvert : tape /reload en jeu (ou reviens a l''ecran des personnages).' Yellow
        } else {
            Say 'Lance le jeu, puis tape /lds pour ouvrir l''addon.' Yellow
        }
        Say 'Si l''addon n''apparait pas : ecran des personnages > AddOns > coche "Lien du Sang"' DarkGray
        Say '(et "Charger les addons obsoletes" si besoin).' DarkGray
        Say 'Relance ce fichier a tout moment pour installer la derniere mise a jour.' DarkGray
    }
} catch {
    Say ''
    Say ("L'installation a echoue : " + $_.Exception.Message) Red
    Say "Envoie ce message sur le Discord de la guilde. Detail : $Log" DarkGray
    try { Add-Content -LiteralPath $Log -Value ($_ | Out-String) } catch {}
}

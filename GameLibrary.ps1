# =========================================
#  GAME LIBRARY
#  Finds installed games so the Games page can show and launch them.
#  Each game is an object with:
#    Name   - title shown on the tile
#    Source - Steam / Epic / Xbox / Custom
#    Launch - whatever Start-Process needs to start the game
#    Art    - path to a cover image (or $null)
#    Image  - the loaded picture for the tile (filled in by Add-GameImages)
# =========================================

Add-Type -AssemblyName PresentationCore

# Steam entries that aren't really games
$SteamSkipPattern = 'Soundtrack|Redistributables|Dedicated Server|^SteamVR$|Creation Kit|^Proton |^Steam Linux Runtime'

# A real .NET class (not a PSCustomObject) so WPF can bind the tile picture to it
if (-not ("GameEntry" -as [type])) {
    Add-Type -TypeDefinition @"
public class GameEntry : System.ComponentModel.INotifyPropertyChanged {
    public string Name { get; set; }
    public string Source { get; set; }
    public string Launch { get; set; }
    public string Art { get; set; }
    public object Image { get; set; }

    // Tells the tile's star to redraw when a game is (un)favorited
    private bool _isFavorite;
    public bool IsFavorite {
        get { return _isFavorite; }
        set {
            if (_isFavorite == value) return;
            _isFavorite = value;
            var handler = PropertyChanged;
            if (handler != null) handler(this, new System.ComponentModel.PropertyChangedEventArgs("IsFavorite"));
        }
    }
    public event System.ComponentModel.PropertyChangedEventHandler PropertyChanged;
}
"@
}

# Problems hit during the last scan, e.g. "Xbox: <error>", so the page can show them
$script:GameScanErrors = New-Object System.Collections.Generic.List[string]

function Add-ScanError($Source, $Message) {
    $script:GameScanErrors.Add("${Source}: $Message")
}

function New-GameEntry($Name, $Source, $Launch, $Art) {
    $g = New-Object GameEntry
    $g.Name = $Name; $g.Source = $Source; $g.Launch = $Launch; $g.Art = $Art
    $g
}

# First file in a folder (searching subfolders) matching one of the names, in order of preference
function Find-ArtFile($Folder, [string[]]$Names) {
    if (-not (Test-Path $Folder)) { return $null }
    $files = Get-ChildItem $Folder -Recurse -File -Include $Names -ErrorAction SilentlyContinue
    foreach ($n in $Names) {
        $hit = $files | Where-Object { $_.Name -eq $n } | Select-Object -First 1
        if ($hit) { return $hit.FullName }
    }
    return $null
}

function Get-SteamGames {

    $steamPath = (Get-ItemProperty "HKCU:\Software\Valve\Steam" -ErrorAction SilentlyContinue).SteamPath
    if (-not $steamPath) { return }

    # Steam keeps cover art for every library game here
    $artCache = Join-Path $steamPath "appcache\librarycache"

    # Every Steam library folder is listed in libraryfolders.vdf
    $libraries = @($steamPath)
    $vdf = Join-Path $steamPath "steamapps\libraryfolders.vdf"
    if (Test-Path $vdf) {
        foreach ($m in [regex]::Matches((Get-Content -Raw $vdf), '"path"\s+"([^"]+)"')) {
            $libraries += $m.Groups[1].Value.Replace('\\', '\')
        }
    }

    $seen = @{}
    foreach ($lib in $libraries) {
        $appsDir = [IO.Path]::Combine($lib, "steamapps")
        if (-not (Test-Path $appsDir)) { continue }   # e.g. a drive that isn't plugged in

        foreach ($file in Get-ChildItem $appsDir -Filter "appmanifest_*.acf" -ErrorAction SilentlyContinue) {
            $text = Get-Content -Raw -Encoding UTF8 $file.FullName
            $id   = [regex]::Match($text, '"appid"\s+"(\d+)"').Groups[1].Value
            $name = [regex]::Match($text, '"name"\s+"([^"]+)"').Groups[1].Value
            if (-not $id -or -not $name -or $seen[$id] -or $name -match $SteamSkipPattern) { continue }
            $seen[$id] = $true

            # Prefer the tall cover, fall back to the wide header
            $art = Find-ArtFile (Join-Path $artCache $id) @("library_600x900.jpg", "library_capsule.jpg", "library_header.jpg", "header.jpg")
            New-GameEntry $name "Steam" "steam://rungameid/$id" $art
        }
    }
}

function Get-EpicGames {

    $manifests = "C:\ProgramData\Epic\EpicGamesLauncher\Data\Manifests"
    if (-not (Test-Path $manifests)) { return }

    foreach ($file in Get-ChildItem $manifests -Filter "*.item") {
        try { $m = Get-Content -Raw -Encoding UTF8 $file.FullName | ConvertFrom-Json } catch { continue }
        if ($m.AppCategories -notcontains "games" -or $m.bIsIncompleteInstall) { continue }

        # Epic doesn't keep cover art on disk, so no Art here (use the GameArt folder)
        $id = "{0}%3A{1}%3A{2}" -f $m.CatalogNamespace, $m.CatalogItemId, $m.AppName
        New-GameEntry $m.DisplayName "Epic" "com.epicgames.launcher://apps/$($id)?action=launch&silent=true" $null
    }
}

# Windows' short publisher code used in app IDs (e.g. Microsoft -> 8wekyb3d8bbwe):
# first 8 bytes of SHA-256 of the publisher name, written in base-32
function Get-PublisherId([string]$Publisher) {
    $hash = [System.Security.Cryptography.SHA256]::Create().ComputeHash([System.Text.Encoding]::Unicode.GetBytes($Publisher))
    $bits = (($hash[0..7] | ForEach-Object { [Convert]::ToString($_, 2).PadLeft(8, '0') }) -join '') + '0'
    $alphabet = '0123456789abcdefghjkmnpqrstvwxyz'
    -join (0..12 | ForEach-Object { $alphabet[[Convert]::ToInt32($bits.Substring($_ * 5, 5), 2)] })
}

# Biggest image whose name starts with one of the names (covers Logo.scale-200.png etc.), in order of preference
function Find-LogoFile([string[]]$Folders, [string[]]$Names) {
    foreach ($n in $Names) {
        foreach ($dir in $Folders | Select-Object -Unique) {
            if (-not (Test-Path -LiteralPath $dir)) { continue }
            $hit = Get-ChildItem -LiteralPath $dir -File -Filter "$n*.png" -ErrorAction SilentlyContinue |
                   Sort-Object Length -Descending | Select-Object -First 1
            if ($hit) { return $hit.FullName }
        }
    }
    return $null
}

# Folders where the Xbox app installs games. Every drive it uses has a hidden
# .GamingRoot file at its root listing them (usually just "XboxGames").
function Get-XboxGameFolders {

    foreach ($drive in Get-PSDrive -PSProvider FileSystem -ErrorAction SilentlyContinue) {
        $root = $drive.Root
        $marker = Join-Path $root ".GamingRoot"
        if (-not (Test-Path -LiteralPath $marker)) { continue }

        $found = $false
        try {
            # File layout: "RGBX", a 4-byte count, then UTF-16 folder names ending in a zero character
            $bytes = [IO.File]::ReadAllBytes($marker)
            $text = [Text.Encoding]::Unicode.GetString($bytes, 8, $bytes.Length - 8)
            foreach ($rel in $text.Split([char]0) | Where-Object { $_ }) {
                $path = Join-Path $root $rel
                if (Test-Path -LiteralPath $path) { $path; $found = $true }
            }
        } catch { }

        # Couldn't read the file: fall back to the default folder name
        if (-not $found -and (Test-Path -LiteralPath (Join-Path $root "XboxGames"))) { Join-Path $root "XboxGames" }
    }
}

function Get-XboxGames {

    # Each game folder has Content\appxmanifest.xml describing the game.
    # Everything is read straight from that file - no Windows app lookups -
    # because those lookups fail when called from inside the app window.
    # Packages actually installed for this user (left-over game folders aren't in here)
    # Stored as "<name>|<publisher code>" for instant lookups.
    # Installed package names look like  <name>_<version>_<arch>__<publisher code>
    $installedPackages = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
    $repo = [Microsoft.Win32.Registry]::ClassesRoot.OpenSubKey("Local Settings\Software\Microsoft\Windows\CurrentVersion\AppModel\Repository\Packages")
    if ($repo) {
        foreach ($p in $repo.GetSubKeyNames()) {
            $parts = $p.Split('_')
            if ($parts.Count -ge 2) { $null = $installedPackages.Add($parts[0] + "|" + $parts[-1]) }
        }
        $repo.Close()
    }

    $seen = @{}
    foreach ($folder in Get-XboxGameFolders | ForEach-Object { Get-ChildItem -LiteralPath $_ -Directory -ErrorAction SilentlyContinue }) {
        $content  = Join-Path $folder.FullName "Content"
        $manifest = Join-Path $content "appxmanifest.xml"
        if (-not (Test-Path -LiteralPath $manifest)) { continue }   # e.g. the GameSave folder

        try {
            $xml = New-Object System.Xml.XmlDocument
            $xml.Load($manifest)                                     # honours the file's encoding (keeps ® and ™ intact)
            $identity = $xml.Package.Identity
            $app = @($xml.Package.Applications.Application | Where-Object { $_ })[0]
            if (-not $app) { continue }                              # add-ons/DLC and license helpers have nothing to launch

            # App ID = <package name>_<publisher code>!<application id>
            $publisherId = Get-PublisherId $identity.Publisher
            $appId = "{0}_{1}!{2}" -f $identity.Name, $publisherId, $app.Id

            # Skip folders whose game isn't installed any more (it couldn't be launched)
            if ($installedPackages.Count -gt 0 -and
                -not $installedPackages.Contains($identity.Name + "|" + $publisherId)) { continue }
            if ($seen[$appId]) { continue }                          # same game installed on two drives
            $seen[$appId] = $true

            # Proper title from the manifest (folder names swap ":" for "-"), unless it's a resource reference
            $name = $xml.Package.Properties.DisplayName
            if (-not $name -or $name -like "ms-resource:*") { $name = $folder.Name }

            # Logo: look next to the manifest, in Resources, and wherever the manifest's own logo lives
            $square150 = $app.VisualElements.Square150x150Logo
            $folders = @($content, (Join-Path $content "Resources"))
            if ($square150) { $folders += Join-Path $content (Split-Path $square150 -Parent) }
            $names = @("Square480x480Logo", "Square310x310Logo", "Square150x150Logo")
            if ($square150) { $names += [IO.Path]::GetFileNameWithoutExtension($square150) }
            $art = Find-LogoFile $folders $names

            New-GameEntry $name "Xbox" "shell:AppsFolder\$appId" $art
        }
        catch {
            Add-ScanError "Xbox ($($folder.Name))" $_.Exception.Message
        }
    }
}

# Installed programs from the Windows "Apps & features" list
# (Reads the registry directly - much faster than Get-ItemProperty - and asks for the
#  64-bit and 32-bit lists explicitly, so it's right in 32-bit PowerShell too.)
function Get-UninstallEntries {

    $entries = @{}
    $path = "SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall"

    foreach ($hive in [Microsoft.Win32.RegistryHive]::LocalMachine, [Microsoft.Win32.RegistryHive]::CurrentUser) {
        foreach ($view in [Microsoft.Win32.RegistryView]::Registry64, [Microsoft.Win32.RegistryView]::Registry32) {
            try { $base = [Microsoft.Win32.RegistryKey]::OpenBaseKey($hive, $view) } catch { continue }
            $list = $base.OpenSubKey($path)
            if ($list) {
                foreach ($keyName in $list.GetSubKeyNames()) {
                    $k = $list.OpenSubKey($keyName)
                    if (-not $k) { continue }
                    $displayName = $k.GetValue("DisplayName")
                    if ($displayName -and -not $entries.ContainsKey($displayName)) {   # one entry per program
                        $entries[$displayName] = [PSCustomObject]@{
                            DisplayName     = $displayName
                            Publisher       = $k.GetValue("Publisher")
                            DisplayIcon     = $k.GetValue("DisplayIcon")
                            InstallLocation = $k.GetValue("InstallLocation")
                        }
                    }
                    $k.Close()
                }
                $list.Close()
            }
            $base.Close()
        }
    }

    $entries.Values
}

# DisplayIcon looks like  "C:\Game\game.exe",0  - keep just the path
function Get-ExeFromIcon($DisplayIcon) {
    if (-not $DisplayIcon) { return $null }
    $path = ($DisplayIcon -split ',')[0].Trim('"', ' ')
    if ($path -match '\.exe$' -and (Test-Path -LiteralPath $path)) { return $path }
    return $null
}

function Get-BattleNetGames($Entries) {

    # Blizzard games, but not the Battle.net app itself
    foreach ($e in $Entries | Where-Object { $_.Publisher -eq "Blizzard Entertainment" -and $_.DisplayName -ne "Battle.net" }) {
        $exe = Get-ExeFromIcon $e.DisplayIcon

        # The registered exe can be out of date after Blizzard moves files around
        # (e.g. WoW Classic Era moved to _forever_\Wow.exe), so look in the install folder
        if (-not $exe -and $e.InstallLocation -and (Test-Path -LiteralPath $e.InstallLocation)) {
            $exe = Get-ChildItem -LiteralPath $e.InstallLocation -Filter *.exe -Recurse -Depth 1 -ErrorAction SilentlyContinue |
                   Where-Object { $_.Name -notmatch 'Error|Crash|Uninstall|Launcher|Setup|Agent' } |
                   Sort-Object Length -Descending | Select-Object -First 1 -ExpandProperty FullName
        }

        if ($exe) { New-GameEntry $e.DisplayName "Battle.net" $exe $null }
    }
}

function Get-BattlestateGames($Entries) {

    $bsg = $Entries | Where-Object { $_.Publisher -eq "Battlestate Games" }

    # Tarkov and Arena have to be started from the Battlestate Games Launcher
    $launcher = $bsg | Where-Object { $_.DisplayName -like "*Launcher*" } | Select-Object -First 1
    $launcherExe = if ($launcher) { Get-ExeFromIcon $launcher.DisplayIcon }

    foreach ($e in $bsg | Where-Object { $_.DisplayName -notlike "*Launcher*" }) {
        $target = if ($launcherExe) { $launcherExe } else { Get-ExeFromIcon $e.DisplayIcon }
        if ($target) { New-GameEntry $e.DisplayName "Battlestate" $target $null }
    }
}

function Get-CustomGames($Path) {

    # CustomGames.json holds games the scan can't find, e.g.
    # [ { "Name": "My Game", "Path": "C:\\Games\\MyGame\\game.exe", "Source": "Custom", "Image": "C:\\Games\\MyGame\\cover.jpg" } ]
    # ("Source" and "Image" are optional; Source decides which filter button shows it)
    if (-not (Test-Path $Path)) { return }

    try { $items = Get-Content -Raw $Path | ConvertFrom-Json } catch { return }
    foreach ($item in @($items)) {
        if (-not ($item.Name -and $item.Path)) { continue }
        $source = if ($item.Source) { $item.Source } else { "Custom" }
        New-GameEntry $item.Name $source $item.Path $item.Image
    }
}

# An image in the GameArt folder named after the game (e.g. "Dead Island 2.jpg") wins over everything
function Get-ArtOverride($ArtFolder, $Name) {
    if (-not (Test-Path $ArtFolder)) { return $null }
    $safeName = $Name
    foreach ($c in [IO.Path]::GetInvalidFileNameChars()) { $safeName = $safeName.Replace([string]$c, "") }
    foreach ($ext in ".jpg", ".jpeg", ".png") {
        $path = Join-Path $ArtFolder ($safeName + $ext)
        if (Test-Path -LiteralPath $path) { return $path }
    }
    return $null
}

function Get-InstalledGames($CustomGamesPath, $ArtFolder) {

    $script:GameScanErrors.Clear()
    $installed = @(Get-UninstallEntries)

    $games = @(
        Get-SteamGames
        Get-EpicGames
        Get-BattleNetGames $installed
        Get-BattlestateGames $installed
        Get-XboxGames
        Get-CustomGames $CustomGamesPath
    ) | Sort-Object Name

    foreach ($g in $games) {
        $override = Get-ArtOverride $ArtFolder $g.Name
        if ($override) { $g.Art = $override }
    }

    $games
}

# Load each game's art as a small picture for its tile
function Add-GameImages($Games) {

    foreach ($g in $Games) {
        if (-not $g.Art -or -not (Test-Path -LiteralPath $g.Art)) { continue }
        try {
            $bmp = New-Object System.Windows.Media.Imaging.BitmapImage
            $bmp.BeginInit()
            $bmp.UriSource = New-Object System.Uri $g.Art
            $bmp.DecodePixelWidth = 240          # tiles are 120px wide; 2x keeps it sharp
            $bmp.CacheOption = "OnLoad"          # read now so the file isn't kept open
            $bmp.EndInit()
            $bmp.Freeze()
            $g.Image = $bmp
        } catch { }                              # a broken image just shows the name tile
    }
}

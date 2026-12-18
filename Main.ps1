# If this was started in 32-bit PowerShell, restart in 64-bit PowerShell.
# (32-bit PowerShell sees a different registry and can't look up Xbox apps.)
# (GameLauncher.exe is always 64-bit, so this only applies when running Main.ps1 directly.)
if (-not $AppFiles -and [Environment]::Is64BitOperatingSystem -and -not [Environment]::Is64BitProcess) {
    $ps64 = Join-Path $env:WINDIR "sysnative\WindowsPowerShell\v1.0\powershell.exe"
    & $ps64 -NoProfile -ExecutionPolicy Bypass -File $MyInvocation.MyCommand.Path
    exit
}

# Load WPF libraries
Add-Type -AssemblyName PresentationFramework
Add-Type -AssemblyName PresentationCore
Add-Type -AssemblyName WindowsBase

# Where the app's own files come from:
#  - GameLauncher.exe: they're packed inside the .exe, which hands them over as $AppFiles
#    (name -> text, or bytes for the icon and font), so nothing is read from the folder
#  - running Main.ps1 directly (while working on the app): the files next to this script
#  (the .exe also hands over $AppExe, its own path, and $AppArgs, its command-line arguments)
if ($AppFiles) { $ScriptDirectory = $AppFolder }
else { $ScriptDirectory = Split-Path -Parent $MyInvocation.MyCommand.Path; $AppArgs = $args }

# An app file's text (scripts, layout)
function Get-AppText($Name) {
    if ($AppFiles) { return $AppFiles[$Name] }
    [IO.File]::ReadAllText((Join-Path $ScriptDirectory $Name))
}

# Where YOUR data lives: %LOCALAPPDATA%\GameLauncher (only on this PC, only for this Windows user).
# Profiles, settings, favourites, play time, the saved game list, covers, your own covers and
# games, and logs all go here - never in the app folder. So copying the app folder to another
# computer takes none of it along: there the app starts as a first run and scans that computer.
# (The app folder holds only the program: scripts, layout, icon and Fonts.)
$DataFolder = Join-Path $env:LOCALAPPDATA "GameLauncher"
# The app used to be called Test Interface: bring its data folder along, once. (GameLauncher.exe
# has already done this; this covers running Main.ps1 directly.)
$OldDataFolder = Join-Path $env:LOCALAPPDATA "TestInterface"
function Move-DataContents([string]$From, [string]$To) {
    # Item by item, copying what can't be moved and carrying on past any file that fails
    $null = New-Item -ItemType Directory -Force $To
    foreach ($item in @(Get-ChildItem -LiteralPath $From -Force -ErrorAction SilentlyContinue)) {
        $target = Join-Path $To $item.Name
        if ($item.PSIsContainer) {
            $moved = $false
            if (-not (Test-Path -LiteralPath $target)) { try { [IO.Directory]::Move($item.FullName, $target); $moved = $true } catch { } }
            if (-not $moved) { Move-DataContents $item.FullName $target; try { [IO.Directory]::Delete($item.FullName, $false) } catch { } }
        } else {
            try { [IO.File]::Move($item.FullName, $target) } catch { try { [IO.File]::Copy($item.FullName, $target, $false) } catch { } }
        }
    }
}
if (Test-Path -LiteralPath $OldDataFolder) {
    $movedWhole = $false
    if (-not (Test-Path -LiteralPath $DataFolder)) { try { [IO.Directory]::Move($OldDataFolder, $DataFolder); $movedWhole = $true } catch { } }
    # Couldn't move it in one go, or something was left behind last time: finish item by item,
    # never overwriting what's already in the new folder
    if (-not $movedWhole) { Move-DataContents $OldDataFolder $DataFolder; try { [IO.Directory]::Delete($OldDataFolder, $false) } catch { } }
}
$null = New-Item -ItemType Directory -Force $DataFolder

# Load the game detection functions
. ([scriptblock]::Create((Get-AppText "GameLibrary.ps1")))
$CustomGamesPath = Join-Path $DataFolder "CustomGames.json"
$GameArtFolder = Join-Path $DataFolder "GameArt"
$null = New-Item -ItemType Directory -Force $GameArtFolder

# Each profile has its own Favorites.json and Settings.json (set when signing in - see Profiles.ps1)
$script:FavoritesPath = $null
$script:SettingsPath = $null

# Load the XAML file
[xml]$Xaml = Get-AppText "MainWindow.xaml"

# Create an XML reader
$Reader = New-Object System.Xml.XmlNodeReader $Xaml

# Load the WPF window
$Window = [Windows.Markup.XamlReader]::Load($Reader)

# Window / taskbar icon (the game controller in AppIcon.ico)
try {
    if ($AppFiles) {
        if ($AppFiles["AppIcon.ico"]) {
            $Window.Icon = [System.Windows.Media.Imaging.BitmapFrame]::Create([IO.MemoryStream]::new([byte[]]$AppFiles["AppIcon.ico"]))
        }
    } else {
        $AppIconPath = Join-Path $ScriptDirectory "AppIcon.ico"
        if (Test-Path $AppIconPath) { $Window.Icon = [System.Windows.Media.Imaging.BitmapFrame]::Create([Uri]$AppIconPath) }
    }
} catch { }

# -----------------------------------------
#  Title bar in the app's colours
#  Windows draws the bar at the top of the window (icon, minimise / maximise / close).
#  Windows 11 lets an app pick that bar's colour, so it's painted with the theme's window
#  background and text colours and blends in; it keeps working like a normal title bar
#  (drag, double-click, snap layouts). Windows 10 only gets a dark or light bar to match.
# -----------------------------------------

if (-not ("TitleBar" -as [type])) {
    Add-Type @"
using System;
using System.Runtime.InteropServices;
public static class TitleBar {
    [DllImport("dwmapi.dll")] static extern int DwmSetWindowAttribute(IntPtr hwnd, int attribute, ref int value, int size);
    static int ToColorRef(byte r, byte g, byte b) { return r | (g << 8) | (b << 16); }   // 0x00BBGGRR
    public static void Paint(IntPtr hwnd, byte bgR, byte bgG, byte bgB, byte textR, byte textG, byte textB) {
        if (hwnd == IntPtr.Zero) return;
        int dark = (0.299 * bgR + 0.587 * bgG + 0.114 * bgB) < 128 ? 1 : 0;
        DwmSetWindowAttribute(hwnd, 20, ref dark, 4);                     // dark mode (light buttons on a dark bar)
        int caption = ToColorRef(bgR, bgG, bgB);
        DwmSetWindowAttribute(hwnd, 35, ref caption, 4);                  // bar colour (Windows 11)
        DwmSetWindowAttribute(hwnd, 34, ref caption, 4);                  // window border, same colour (Windows 11)
        int text = ToColorRef(textR, textG, textB);
        DwmSetWindowAttribute(hwnd, 36, ref text, 4);                     // bar text colour (Windows 11)
    }
}
"@
}

# Repaint the title bar from the current window background / text colours
# (called when the window first appears and whenever the theme or a colour changes)
function Update-TitleBarColours {
    try {
        $hwnd = [System.Windows.Interop.WindowInteropHelper]::new($Window).Handle
        if ($hwnd -eq [IntPtr]::Zero) { return }        # not on screen yet - SourceInitialized does it
        $bg = $Window.Resources["BackgroundBrush"].Color
        $fg = $Window.Resources["TextBrush"].Color
        [TitleBar]::Paint($hwnd, $bg.R, $bg.G, $bg.B, $fg.R, $fg.G, $fg.B)
    } catch { }
}
$Window.Add_SourceInitialized({ Update-TitleBarColours })

# Find the Menu button
$MenuButton = $Window.FindName("MenuButton")

$SettingsPage = $Window.FindName("SettingsPage")
$SettingsBackButton = $Window.FindName("SettingsBackButton")
$ThemeSelector = $Window.FindName("ThemeSelector")

$GamesPage = $Window.FindName("GamesPage")
$GamesBackButton = $Window.FindName("GamesBackButton")
$GamesList = $Window.FindName("GamesList")
$GamesSearchBox = $Window.FindName("GamesSearchBox")
$GamesCountText = $Window.FindName("GamesCountText")
$GamesPlayButton = $Window.FindName("GamesPlayButton")
$GamesRefreshButton = $Window.FindName("GamesRefreshButton")
$GamesUninstallButton = $Window.FindName("GamesUninstallButton")
$GamesOpenFolderButton = $Window.FindName("GamesOpenFolderButton")
$GamesSelectedInfo = $Window.FindName("GamesSelectedInfo")
$GamesFilterPanel = $Window.FindName("GamesFilterPanel")

# Launcher filter buttons, and their labels before counts are added
$GamesFilterButtons = @($GamesFilterPanel.Children | Where-Object { $_ -is [System.Windows.Controls.RadioButton] })
$GamesFilterLabels = @{}
foreach ($b in $GamesFilterButtons) { $GamesFilterLabels[$b.Tag] = $b.Content }
$script:GamesFilter = "All"

$HomePage = $Window.FindName("HomePage")
$HomeGamesButton = $Window.FindName("HomeGamesButton")
$HomeSettingsButton = $Window.FindName("HomeSettingsButton")

$HomeWelcomeText = $Window.FindName("HomeWelcomeText")
$HomeNameText = $Window.FindName("HomeNameText")
$HomeSubtitleText = $Window.FindName("HomeSubtitleText")
$HomeButtonsPanel = $Window.FindName("HomeButtonsPanel")

$LoginPage = $Window.FindName("LoginPage")
$ProfileBadge = $Window.FindName("ProfileBadge")

$StatsPage = $Window.FindName("StatsPage")
$ProfilePage = $Window.FindName("ProfilePage")
foreach ($n in "StatsTotal", "StatsGamesPlayed", "StatsSessions", "StatsWeek", "StatsMonth", "StatsAverage",
               "StatsChart", "StatsLaunchers", "StatsTopGames", "StatsNote", "StatsBackButton", "HomeStatsButton") {
    Set-Variable -Name $n -Value $Window.FindName($n)
}

$GameDetailsPage = $Window.FindName("GameDetailsPage")
foreach ($n in "DetailsHero", "DetailsCover", "DetailsCoverName", "DetailsTitle", "DetailsSubtitle", "DetailsPlayingBadge", "DetailsPlayingText",
               "DetailsTotal", "DetailsLastPlayed", "DetailsSessions", "DetailsLongest", "DetailsAverage", "DetailsSourceNote",
               "DetailsChart", "DetailsFolder", "DetailsPlayButton", "DetailsFavoriteButton", "DetailsFolderButton",
               "DetailsBackButton", "DetailsUninstallButton") {
    Set-Variable -Name $n -Value $Window.FindName($n)
}

# -----------------------------------------
#  Home page greeting font
#  Put a .ttf or .otf file in the Fonts folder and the greeting uses it.
#  With no font there, it uses Bahnschrift (built into Windows).
# -----------------------------------------

$FontsFolder = Join-Path $ScriptDirectory "Fonts"
$WelcomeFontFiles = @(Get-ChildItem $FontsFolder -File -ErrorAction SilentlyContinue | Where-Object { $_.Extension -in ".ttf", ".otf" } | ForEach-Object Name)

# Packed in the .exe: WPF can only load fonts from files, so the font is copied to the data
# folder (AppFonts) each start. Fonts left there by an older version (a file Windows' font cache
# still has open can't be deleted) are ignored: only the fonts packed in this .exe are used.
if ($AppFiles) {
    $FontsFolder = Join-Path $DataFolder "AppFonts"
    $WelcomeFontFiles = @($AppFiles.Keys | Where-Object { $_ -like "Fonts/*" -and $_ -match '\.(ttf|otf)$' } | ForEach-Object { Split-Path $_ -Leaf })
    try {
        $null = New-Item -ItemType Directory -Force $FontsFolder
        Get-ChildItem $FontsFolder -File -ErrorAction SilentlyContinue | Where-Object { $_.Name -notin $WelcomeFontFiles } |
            Remove-Item -Force -ErrorAction SilentlyContinue
        foreach ($name in @($AppFiles.Keys | Where-Object { $_ -like "Fonts/*" })) {
            $target = Join-Path $FontsFolder (Split-Path $name -Leaf)
            try { [IO.File]::WriteAllBytes($target, [byte[]]$AppFiles[$name]) } catch { }   # in use from last time: same font, keep it
        }
    } catch { }
}

function Set-WelcomeFont {

    # The first font file (alphabetically) of this version's fonts - never a leftover file
    foreach ($file in $WelcomeFontFiles | Sort-Object) {
        $path = Join-Path $FontsFolder $file
        if (-not (Test-Path -LiteralPath $path)) { continue }
        try {
            # WPF can load a font straight from its file without installing it
            $family = [System.Windows.Media.Fonts]::GetFontFamilies([Uri]$path) | Select-Object -First 1
            if ($family) { $Window.Resources["WelcomeFont"] = [System.Windows.Media.FontFamily]$family; return }
        } catch { }   # unreadable font: try the next, else keep the default
    }

}

Set-WelcomeFont

# -----------------------------------------
#  Home page greeting animation
# -----------------------------------------

# Fade an element in while sliding it up from $FromY pixels below, starting after $DelayMs
function Start-FadeSlideIn($Element, [int]$DelayMs, [int]$DurationMs, [double]$FromY) {

    $ease = [System.Windows.Media.Animation.CubicEase]::new()
    $ease.EasingMode = "EaseOut"
    $begin = [TimeSpan]::FromMilliseconds($DelayMs)
    $length = [System.Windows.Duration]::new([TimeSpan]::FromMilliseconds($DurationMs))

    # Hide it first: otherwise, on a replay, it stays visible until its delay is over and then flickers
    $Element.BeginAnimation([System.Windows.UIElement]::OpacityProperty, $null)
    $Element.Opacity = 0

    $fade = [System.Windows.Media.Animation.DoubleAnimation]::new(0, 1, $length)
    $fade.BeginTime = $begin
    $fade.EasingFunction = $ease
    $Element.BeginAnimation([System.Windows.UIElement]::OpacityProperty, $fade)

    $slide = [System.Windows.Media.Animation.DoubleAnimation]::new($FromY, 0, $length)
    $slide.BeginTime = $begin
    $slide.EasingFunction = $ease
    $move = [System.Windows.Media.TranslateTransform]::new(0, $FromY)
    $Element.RenderTransform = $move
    $move.BeginAnimation([System.Windows.Media.TranslateTransform]::YProperty, $slide)
    $move    # returned so callers can add to the transform

}

# Play the greeting: "Welcome back," -> profile name (pops in) -> subtitle -> buttons
function Start-HomeAnimation {

    if ($script:CurrentProfile) {
        $HomeWelcomeText.Text = "Welcome back,"
        $HomeNameText.Text = $script:CurrentProfile.Name
    } else {
        $HomeWelcomeText.Text = "Welcome"
        $HomeNameText.Text = ""
    }

    $null = Start-FadeSlideIn $HomeWelcomeText 0 500 20

    # The name also grows from 85% to full size with a slight overshoot
    $move = Start-FadeSlideIn $HomeNameText 300 600 25
    $grow = [System.Windows.Media.ScaleTransform]::new(0.85, 0.85)
    $group = [System.Windows.Media.TransformGroup]::new()
    $group.Children.Add($grow)
    $group.Children.Add($move)
    $HomeNameText.RenderTransform = $group
    $pop = [System.Windows.Media.Animation.DoubleAnimation]::new(0.85, 1, [System.Windows.Duration]::new([TimeSpan]::FromMilliseconds(700)))
    $pop.BeginTime = [TimeSpan]::FromMilliseconds(300)
    $back = [System.Windows.Media.Animation.BackEase]::new()
    $back.EasingMode = "EaseOut"
    $back.Amplitude = 0.4
    $pop.EasingFunction = $back
    $grow.BeginAnimation([System.Windows.Media.ScaleTransform]::ScaleXProperty, $pop)
    $grow.BeginAnimation([System.Windows.Media.ScaleTransform]::ScaleYProperty, $pop)

    $null = Start-FadeSlideIn $HomeSubtitleText 750 500 15
    $null = Start-FadeSlideIn $HomeButtonsPanel 950 500 15

}

# Show one page and hide all the others
function Show-Page($Page) {

    # Leaving the Profile page in the middle of editing: ask before throwing the changes away
    if ($script:ProfileEdit -and $Page -ne $ProfilePage -and -not (Confirm-LeaveProfileEdit)) { return }

    foreach ($p in @($HomePage, $GamesPage, $SettingsPage, $LoginPage, $GameDetailsPage, $StatsPage, $ProfilePage)) {
        $p.Visibility = "Collapsed"
    }
    $Page.Visibility = "Visible"

    # The signed-in profile shows in the corner everywhere except the sign-in screen
    $ProfileBadge.Visibility = if ($Page -eq $LoginPage) { "Collapsed" } else { "Visible" }

    # Replay the greeting every time Home comes into view
    if ($Page -eq $HomePage) { Start-HomeAnimation }

}

# If the app opens straight onto Home, replay the greeting once the window is actually on screen
$Window.Add_ContentRendered({ if ($HomePage.Visibility -eq "Visible") { Start-HomeAnimation } })

# -----------------------------------------
#  Games page
# -----------------------------------------

$script:GamesLoaded = $false
$script:ScanJob = $null

# -----------------------------------------
#  Favorites (saved in the profile's Favorites.json as "Source|Name" entries)
# -----------------------------------------

$script:Favorites = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)

# Load the signed-in profile's favorites
function Read-Favorites {

    $script:Favorites.Clear()
    if (-not $script:FavoritesPath -or -not (Test-Path $script:FavoritesPath)) { return }
    try {
        # (store in a variable first: Windows PowerShell returns the whole list as one item otherwise)
        $saved = Get-Content -Raw $script:FavoritesPath | ConvertFrom-Json
        foreach ($f in $saved) { if ($f) { $null = $script:Favorites.Add([string]$f) } }
    } catch { }

}

function Get-FavoriteKey($Game) { "$($Game.Source)|$($Game.Name)" }

function Save-Favorites {
    if (-not $script:FavoritesPath) { return }    # nobody signed in
    try { ConvertTo-Json -InputObject @($script:Favorites | Sort-Object) | Set-Content -Path $script:FavoritesPath -Encoding UTF8 } catch { }
}

# Re-mark every game's star after a different profile signs in
function Update-FavoriteFlags {

    if ($script:AllGames.Count -eq 0) { return }
    foreach ($g in $script:AllGames) { $g.IsFavorite = $script:Favorites.Contains((Get-FavoriteKey $g)) }
    Update-FilterCounts
    Update-GamesFilter

}

# Star or unstar a game
function Switch-Favorite($Game) {

    if (-not $Game) { return }
    $Game.IsFavorite = -not $Game.IsFavorite
    $key = Get-FavoriteKey $Game
    if ($Game.IsFavorite) { $null = $script:Favorites.Add($key) } else { $null = $script:Favorites.Remove($key) }
    Save-Favorites

    Update-FilterCounts
    if ($script:GamesFilter -eq "Favorites") { Update-GamesFilter }   # unstarred games leave the Favorites view
    else { Update-GamesCount }

}

# Show how many games each side button has, e.g. "Steam (101)"
function Update-FilterCounts {

    # Games from launchers switched off in Settings don't count
    $hidden = @($script:Settings.HiddenLaunchers)
    $showOwned = [bool]$script:Settings.ShowNotInstalled     # count not-installed games only when they're shown
    $games = @($script:AllGames | Where-Object { $hidden -notcontains $_.Source -and ($showOwned -or $_.IsInstalled) })
    foreach ($b in $GamesFilterButtons) {
        $n = switch ($b.Tag) {
            "All"       { $games.Count }
            "Favorites" { @($games | Where-Object { $_.IsFavorite }).Count }
            "Recent"    { @($games | Where-Object { Test-RecentlyPlayed $_ }).Count }
            # always counted, even when the "Show games I own..." checkbox is off
            "NotInstalled" { @($script:AllGames | Where-Object { -not $_.IsInstalled -and $hidden -notcontains $_.Source }).Count }
            default     { $tag = $b.Tag; @($games | Where-Object { $_.Source -eq $tag }).Count }
        }
        $b.Content = "{0} ({1})" -f $GamesFilterLabels[$b.Tag], $n
    }

}

# Fill the page with the results of a scan
# -----------------------------------------
#  Play time
#  Every 15 seconds, checks which games are running (any program inside a game's
#  install folder) and adds the time to that game, for the signed-in profile
#  (Profiles\<id>\PlayTime.json). Steam's own record is shown too; for Steam
#  games the higher of the two is used, so time isn't counted twice.
# -----------------------------------------

# "Source|Name" -> record of what this app tracked:
#   Seconds, LastPlayed, FirstPlayed (Unix times), Sessions, LastSession, LongestSession (seconds),
#   Days = @{ "2026-11-20" = seconds played that day }  (last 90 days kept)
$script:PlayTime = @{}
$script:PlayTimePath = $null    # set when a profile signs in
$script:TrackableGames = @()    # installed games with a known folder
$script:TrackableFolders = [string[]]@()
$script:SessionSeconds = @{}    # "Source|Name" -> length of the session in progress

function New-PlayRecord {
    @{ Seconds = 0.0; LastPlayed = 0; FirstPlayed = 0; Sessions = 0; LastSession = 0.0; LongestSession = 0.0; Days = @{} }
}

function Read-PlayTime {
    $script:PlayTime = @{}
    $script:SessionSeconds = @{}
    if (-not $script:PlayTimePath -or -not (Test-Path $script:PlayTimePath)) { return }
    try {
        $saved = Get-Content -Raw $script:PlayTimePath | ConvertFrom-Json
        foreach ($p in $saved.PSObject.Properties) {
            $v = $p.Value
            $r = New-PlayRecord
            $r.Seconds = [double]$v.Seconds; $r.LastPlayed = [long]$v.LastPlayed; $r.FirstPlayed = [long]$v.FirstPlayed
            $r.Sessions = [int]$v.Sessions; $r.LastSession = [double]$v.LastSession; $r.LongestSession = [double]$v.LongestSession
            if ($v.Days) { foreach ($d in $v.Days.PSObject.Properties) { $r.Days[$d.Name] = [double]$d.Value } }
            $script:PlayTime[$p.Name] = $r
        }
    } catch { }
}

function Save-PlayTime {
    if (-not $script:PlayTimePath) { return }
    try {
        $cutoff = (Get-Date).AddDays(-90).ToString("yyyy-MM-dd")
        $out = [ordered]@{}
        foreach ($k in ($script:PlayTime.Keys | Sort-Object)) {
            $r = $script:PlayTime[$k]
            $days = [ordered]@{}
            foreach ($d in ($r.Days.Keys | Where-Object { $_ -ge $cutoff } | Sort-Object)) { $days[$d] = [Math]::Round($r.Days[$d]) }
            $out[$k] = [PSCustomObject]@{
                Seconds = [Math]::Round($r.Seconds); LastPlayed = $r.LastPlayed; FirstPlayed = $r.FirstPlayed
                Sessions = $r.Sessions; LastSession = [Math]::Round($r.LastSession); LongestSession = [Math]::Round($r.LongestSession)
                Days = [PSCustomObject]$days
            }
        }
        [PSCustomObject]$out | ConvertTo-Json -Depth 4 | Set-Content -Path $script:PlayTimePath -Encoding UTF8
    } catch { }
}

# A game stopped (or the app is closing while it runs): count the finished session
function Complete-PlaySession($Key) {
    if (-not $script:SessionSeconds.ContainsKey($Key)) { return }
    $length = $script:SessionSeconds[$Key]
    $script:SessionSeconds.Remove($Key)
    $r = $script:PlayTime[$Key]
    if (-not $r -or $length -le 0) { return }
    $r.Sessions++
    $r.LastSession = $length
    $r.LongestSession = [Math]::Max($r.LongestSession, $length)
}

# 45 -> "under a minute", 2700 -> "45 min", 45000 -> "12 h 30 min"
function Format-PlayDuration([double]$Seconds) {
    $minutes = [Math]::Floor($Seconds / 60)
    if ($minutes -lt 1) { return "under a minute" }
    if ($minutes -lt 60) { return "$minutes min" }
    $hours = [Math]::Floor($minutes / 60); $rest = $minutes % 60
    if ($hours -ge 100 -or $rest -eq 0) { return "{0:N0} h" -f $hours }
    return "$hours h $rest min"
}

# A folder path written the way it really is on disk ("E:\Program Files (x86)\Steam\..."):
# some launchers store paths in lower case. Each part takes the name the folder actually has;
# parts that can't be found (e.g. a disconnected drive) are kept as they are.
function Get-ExactPath($Path) {
    try { $full = [IO.Path]::GetFullPath($Path).TrimEnd('\') } catch { return $Path }
    $root = [IO.Path]::GetPathRoot($full)
    $exact = $root.ToUpper()                       # drive letter in capitals
    $parts = $full.Substring($root.Length).Split('\', [StringSplitOptions]::RemoveEmptyEntries)
    $found = $true
    foreach ($part in $parts) {
        $match = $null
        if ($found) {
            try { $match = [IO.DirectoryInfo]::new($exact).GetFileSystemInfos($part) | Select-Object -First 1 } catch { }
        }
        if ($match) { $exact = [IO.Path]::Combine($exact, $match.Name) } else { $found = $false; $exact = [IO.Path]::Combine($exact, $part) }
    }
    $exact
}

function Format-LastPlayed([long]$Unix) {
    $when = [DateTimeOffset]::FromUnixTimeSeconds($Unix).LocalDateTime
    $days = ((Get-Date).Date - $when.Date).Days
    if ($days -le 0) { return "today" }
    if ($days -eq 1) { return "yesterday" }
    if ($days -lt 7) { return "$days days ago" }
    return $when.ToString("d MMM yyyy")
}

# Work out a game's play time text from Steam's record + this app's tracking
function Update-PlayInfo($Game) {
    $t = $script:PlayTime[(Get-FavoriteKey $Game)]
    $Game.TrackedSeconds    = if ($t) { $t.Seconds } else { 0 }
    $Game.TrackedLastPlayed = if ($t) { $t.LastPlayed } else { 0 }
    $total = Get-TotalPlay $Game
    $last  = Get-LastPlay $Game

    if ($Game.IsRunning) { $Game.PlayTimeText = "Playing now  -  $(Format-PlayDuration $total) played" }
    elseif ($total -lt 1 -and $last -eq 0) { $Game.PlayTimeText = "Not played yet" }
    elseif ($total -lt 60 -and ($Game.HistoryLaunches -gt 0 -or $last -gt 0)) {
        # Only launches / a last-played date were recorded (Epic, Battle.net), not how long they lasted
        $Game.PlayTimeText = "Last played $(Format-LastPlayed $last)  -  play time not recorded"
    }
    else {
        $text = "Played $(Format-PlayDuration $total)"
        if ($last -gt 0) { $text += "  -  last played $(Format-LastPlayed $last)" }
        $Game.PlayTimeText = $text
    }
}

# Total play time and last played (Unix time) - Steam's record or this app's, whichever is higher
function Get-TotalPlay($Game) { [Math]::Max($Game.HistoryPlaySeconds, $Game.TrackedSeconds) }
function Get-LastPlay($Game)  { [Math]::Max($Game.HistoryLastPlayed, $Game.TrackedLastPlayed) }

# "Recently played" = played in the last 30 days
$RecentDays = 30
function Test-RecentlyPlayed($Game) {
    $last = Get-LastPlay $Game
    $last -gt 0 -and ([DateTimeOffset]::UtcNow.ToUnixTimeSeconds() - $last) -le ($RecentDays * 86400)
}

# Put games in the order chosen in the Sort box
function Get-SortedGames($Games) {
    $sorted = switch ($script:Settings.SortBy) {
        "MostPlayed"     { $Games | Sort-Object @{ Expression = { Get-TotalPlay $_ }; Descending = $true }, Name }
        "RecentlyPlayed" { $Games | Sort-Object @{ Expression = { Get-LastPlay $_ };  Descending = $true }, Name }
        default          { $Games | Sort-Object Name, Source }
    }
    $list = New-Object 'System.Collections.Generic.List[GameEntry]'
    foreach ($g in $sorted) { $list.Add($g) }
    , $list
}

# Re-order the tiles (they're re-added a batch at a time, like when the page first fills)
function Update-GamesOrder {
    if ($script:AllGames.Count -eq 0) { return }
    $selected = $GamesList.SelectedItem
    $script:AllGames = Get-SortedGames $script:AllGames
    $TileLoadTimer.Stop()
    $script:TileCollection = New-Object 'System.Collections.ObjectModel.ObservableCollection[GameEntry]'
    $GamesList.ItemsSource = $script:TileCollection
    $script:TilesAdded = 0
    $TileLoadTimer.Start()
    if ($selected) { $GamesList.SelectedItem = $selected }
}

# Text under the game tiles for the selected game
function Update-SelectedInfo {
    $g = $GamesList.SelectedItem
    $GamesSelectedInfo.Text = if ($g) { "$($g.Name):  $($g.PlayTimeText)" } else { "" }
}

# Play times changed (fresh Steam data, or a different profile signed in):
# update every game's text, the side-button counts, the filter and - when sorting by
# play time - the order of the tiles
function Update-AllPlayInfo {
    foreach ($g in $script:AllGames) { Update-PlayInfo $g }
    Update-SelectedInfo
    if ($GameDetailsPage.Visibility -eq "Visible") { Update-GameDetails }
    if ($StatsPage.Visibility -eq "Visible") { Update-StatsPage }
    if ($ProfilePage.Visibility -eq "Visible") { Update-ProfilePage }
    if ($script:AllGames.Count -eq 0) { return }
    Update-FilterCounts                    # e.g. "Recently played (4)"
    Update-GamesFilter
    if ($script:Settings.SortBy -ne "Name") {
        # Only rebuild the tiles if the order actually changed
        $before = @($script:AllGames | ForEach-Object { Get-FavoriteKey $_ }) -join "`n"
        $after  = @((Get-SortedGames $script:AllGames) | ForEach-Object { Get-FavoriteKey $_ }) -join "`n"
        if ($before -ne $after) { Update-GamesOrder }
    }
}

# Remember which installed games can be tracked, and the folder each runs from
function Set-TrackableGames {
    $list = @(); $folders = @()
    foreach ($g in $script:AllGames) {
        if (-not $g.IsInstalled -or -not $g.InstallFolder) { continue }
        try { $folder = [IO.Path]::GetFullPath($g.InstallFolder).TrimEnd('\') + '\' } catch { continue }
        $list += $g; $folders += $folder
    }
    $script:TrackableGames = $list
    $script:TrackableFolders = [string[]]$folders
}

$PlayClock = [Diagnostics.Stopwatch]::StartNew()
$PlayTimer = New-Object System.Windows.Threading.DispatcherTimer
$PlayTimer.Interval = [TimeSpan]::FromSeconds(15)
$PlayTimer.Add_Tick({ Update-PlayTracking })

function Update-PlayTracking {

    # Time since the last check (at most a minute, e.g. if the PC was asleep)
    $elapsed = [Math]::Min($PlayClock.Elapsed.TotalSeconds, 60)
    $PlayClock.Restart()
    if (-not $script:CurrentProfile -or $script:TrackableGames.Count -eq 0) { return }

    $running = [PlayTracker]::Running($script:TrackableFolders)
    $now = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
    $anyRunning = $false
    $startedNow = $false

    for ($i = 0; $i -lt $script:TrackableGames.Count; $i++) {
        $g = $script:TrackableGames[$i]
        if ($running[$i]) {
            $anyRunning = $true
            $key = Get-FavoriteKey $g
            if (-not $script:PlayTime.ContainsKey($key)) { $script:PlayTime[$key] = New-PlayRecord }
            $r = $script:PlayTime[$key]
            if ($g.IsRunning) {
                # Still running since the last check: add the time (to the total, this session and today)
                $r.Seconds += $elapsed
                $script:SessionSeconds[$key] = [double]$script:SessionSeconds[$key] + $elapsed
                $today = (Get-Date).ToString("yyyy-MM-dd")
                $r.Days[$today] = [double]$r.Days[$today] + $elapsed
            } else {
                # Just started: a new session (it may have just become "recently played")
                $script:SessionSeconds[$key] = 0.0
                if ($r.FirstPlayed -eq 0) { $r.FirstPlayed = $now }
                $startedNow = $true
            }
            $r.LastPlayed = $now
            $g.IsRunning = $true
            Update-PlayInfo $g
        } elseif ($g.IsRunning) {
            Complete-PlaySession (Get-FavoriteKey $g)
            $g.IsRunning = $false
            Update-PlayInfo $g
            Save-PlayTime
        }
    }

    if ($anyRunning) { Save-PlayTime }
    if ($startedNow -and $script:GamesLoaded) {
        Update-FilterCounts                                              # "Recently played (n)"
        if ($script:GamesFilter -eq "Recent") { Update-GamesFilter }
    }
    Update-SelectedInfo
    if ($GameDetailsPage.Visibility -eq "Visible") { Update-GameDetails }   # live on the details page

}

$PlayTimer.Start()
$Window.Add_Closing({
    # Games still running when the app closes: count their sessions so far
    foreach ($k in @($script:SessionSeconds.Keys)) { Complete-PlaySession $k }
    Save-PlayTime
})

# -----------------------------------------
#  Game details page
# -----------------------------------------

# Open the details page for a game (the Games page's selection follows it, so the
# Play / Open folder / Uninstall buttons act on the same game)
function Open-GameDetails($Game) {
    if (-not $Game) { Show-Info "Pick a game from the list first." "Details"; return }
    # Back returns to the page the details were opened from (Games or Stats)
    $script:DetailsReturnPage = if ($StatsPage.Visibility -eq "Visible") { $StatsPage }
                                elseif ($ProfilePage.Visibility -eq "Visible") { $ProfilePage }
                                else { $GamesPage }
    $GamesList.SelectedItem = $Game
    $script:DetailsGame = $Game
    Update-GameDetails
    Show-Page $GameDetailsPage
}

function Update-GameDetails {

    $g = $script:DetailsGame
    if (-not $g) { return }
    $r = $script:PlayTime[(Get-FavoriteKey $g)]

    # Hero banner - loaded only when the game changes
    if ($script:DetailsHeroFor -ne $g) {
        $script:DetailsHeroFor = $g
        $DetailsHero.Source = $null
        $DetailsHero.Visibility = "Collapsed"
        if ($g.HeroArt -and $g.HeroUrl -and -not (Test-Path -LiteralPath $g.HeroArt)) { Start-HeroDownload $g }   # not saved yet (Epic)
        if ($g.HeroArt -and (Test-Path -LiteralPath $g.HeroArt)) {
            try {
                $hero = [System.Windows.Media.Imaging.BitmapImage]::new()
                $hero.BeginInit()
                $hero.UriSource = [Uri]::new($g.HeroArt)
                $hero.DecodePixelWidth = 1600
                $hero.CacheOption = "OnLoad"
                $hero.EndInit()
                $hero.Freeze()
                $DetailsHero.Source = $hero
                $DetailsHero.Visibility = "Visible"
            } catch { }
        }
    }

    # Title shadow: opposite of the text colour (black behind light text, white behind dark text)
    $text = $Window.Resources["TextBrush"].Color
    $isLightText = (0.299 * $text.R + 0.587 * $text.G + 0.114 * $text.B) -gt 128
    $shadow = if ($isLightText) { [System.Windows.Media.Colors]::Black } else { [System.Windows.Media.Colors]::White }
    foreach ($tb in $DetailsTitle, $DetailsSubtitle, $DetailsSourceNote, $Window.FindName("DetailsPlayTimeHeading"), $Window.FindName("DetailsChartHeading")) {
        if ($tb -and $tb.Effect) { $tb.Effect.Color = $shadow }
    }

    # Cover and title
    $DetailsCover.Source = $g.Image
    $DetailsCoverName.Text = $g.Name
    $DetailsCoverName.Visibility = if ($g.Image) { "Collapsed" } else { "Visible" }
    $DetailsTitle.Text = $g.Name
    $launcher = switch ($g.Source) { "Epic" { "Epic Games" } "EA" { "EA app" } "RSI" { "RSI Launcher" } "Battlestate" { "Battlestate Games" } "Rockstar" { "Rockstar Games" } default { $g.Source } }
    $status = if ($g.IsInstalled) { "Installed" } else { "Not installed" }
    $fav = if ($g.IsFavorite) { "  -  " + [char]0x2605 + " Favorite" } else { "" }
    $DetailsSubtitle.Text = "$launcher  -  $status$fav"

    # Playing now?
    $key = Get-FavoriteKey $g
    if ($g.IsRunning) {
        $DetailsPlayingBadge.Visibility = "Visible"
        $DetailsPlayingText.Text = [char]0x25B6 + " Playing now  -  this session " + (Format-PlayDuration ([double]$script:SessionSeconds[$key]))
    } else { $DetailsPlayingBadge.Visibility = "Collapsed" }

    # Play time cards
    $total = Get-TotalPlay $g
    $last = Get-LastPlay $g
    $DetailsTotal.Text = if ($total -ge 60) { Format-PlayDuration $total }
                         elseif ($g.HistoryLaunches -gt 0 -or ($last -gt 0 -and $g.TrackedSeconds -lt 1)) { "Not recorded" }   # launches / a date only (Epic, Battle.net)
                         elseif ($last -gt 0) { "under 1 min" } else { "None yet" }
    # On its own here, so capitalised ("Today", "Yesterday"); mid-sentence uses stay lower case
    $DetailsLastPlayed.Text = if ($last -gt 0) { $t = Format-LastPlayed $last; $t.Substring(0, 1).ToUpper() + $t.Substring(1) } else { "Never" }
    # Sessions: from the play history found on this PC (Steam, the game's or launcher's logs)
    # or this app's tracking - whichever recorded more. Launches without a length still count.
    $appSessions = if ($r) { $r.Sessions } else { 0 }
    $foundSessions = $g.HistorySessions + $g.HistoryLaunches
    if ($foundSessions -gt $appSessions) {
        $sessions = $foundSessions; $timed = $g.HistorySessions; $sessionTime = $g.HistorySessionSeconds; $longest = $g.HistoryLongestSession
    } else {
        $sessions = $appSessions; $timed = $appSessions; $sessionTime = if ($r) { $r.Seconds } else { 0 }; $longest = if ($r) { $r.LongestSession } else { 0 }
    }
    $DetailsSessions.Text = if ($sessions -gt 0) { "{0:N0}" -f $sessions } else { "-" }
    $DetailsLongest.Text = if ($longest -ge 60) { Format-PlayDuration $longest } else { "-" }
    $DetailsAverage.Text = if ($timed -gt 0 -and $sessionTime -ge 60) { Format-PlayDuration ($sessionTime / $timed) } else { "-" }

    # Where the numbers come from
    $notes = @()
    $src = $g.HistorySource
    if ($src -eq "Steam") {
        if ($g.HistoryPlaySeconds -gt 0) { $notes += "Steam recorded $(Format-PlayDuration $g.HistoryPlaySeconds) in total" }
        if ($g.HistorySessions -gt 0) { $notes += "Steam's game log has $($g.HistorySessions) session$(if ($g.HistorySessions -ne 1) { 's' }) (used for sessions and the chart)" }
    } elseif ($src) {
        $found = @()
        if ($g.HistorySessions -gt 0) { $found += "$($g.HistorySessions) session$(if ($g.HistorySessions -ne 1) { 's' }) ($(Format-PlayDuration $g.HistorySessionSeconds))" }
        if ($g.HistoryLaunches -gt 0) { $found += "$($g.HistoryLaunches) launch$(if ($g.HistoryLaunches -ne 1) { 'es' }) (length not recorded)" }
        if ($found) { $notes += "Found in $src`: " + ($found -join " and ") }
        elseif ($g.HistoryLastPlayed -gt 0) { $notes += "Found in $src`: last played $(Format-LastPlayed $g.HistoryLastPlayed) (how long wasn't recorded)" }
    }
    if ($r -and $r.Seconds -ge 60) {
        $since = if ($r.FirstPlayed -gt 0) { " since " + [DateTimeOffset]::FromUnixTimeSeconds($r.FirstPlayed).LocalDateTime.ToString("d MMM yyyy") } else { "" }
        $notes += "this app tracked $(Format-PlayDuration $r.Seconds)$since"
    }
    $note = if ($notes) { ($notes -join "; ") + "." } else { "No play history found on this PC yet." }
    if ($src) { $note += " Where both that and this app recorded time, the higher figure is used, so nothing is counted twice." }
    else { $note += " From now on, play time for this game is tracked by this app while it's open." }
    # Launchers that keep no play time on the PC: say so, so missing hours don't look like a fault
    if ($g.Source -in "Epic", "Xbox") {
        $who = if ($g.Source -eq "Epic") { "The Epic Games Launcher" } else { "The Xbox app" }
        $note += " $who doesn't save play time on this PC, so time from before this app was used can't be shown."
    }
    $DetailsSourceNote.Text = $note

    Update-DetailsChart $r $g.HistoryDays

    # Install folder and buttons
    $DetailsFolder.Text = if (-not $g.IsInstalled) { "Not installed" }
                          elseif ($g.InstallFolder) { Get-ExactPath $g.InstallFolder }
                          else { "Unknown" }
    $DetailsPlayButton.Content = if ($g.IsInstalled) { "Play" } else { "Install" }
    $DetailsFavoriteButton.Content = if ($g.IsFavorite) { [char]0x2605 + " Unfavorite" } else { [char]0x2606 + " Add to Favorites" }
    $dim = if ($g.IsInstalled) { 1 } else { 0.4 }
    $DetailsFolderButton.Opacity = $dim; $DetailsUninstallButton.Opacity = $dim

}

# Banners that are only downloaded when you open a game's details page (Epic's wide art).
# The download runs in the background; when it's saved, the page shows it if that game is
# still open. Only Epic's own image servers are contacted.
$script:HeroDownloads = @{}      # file it's saved to -> @{ Game; Task }
$script:HeroClient = $null
$HeroTimer = New-Object System.Windows.Threading.DispatcherTimer
$HeroTimer.Interval = [TimeSpan]::FromMilliseconds(250)
$HeroTimer.Add_Tick({
    foreach ($path in @($script:HeroDownloads.Keys)) {
        $d = $script:HeroDownloads[$path]
        if (-not $d.Task.IsCompleted) { continue }
        $script:HeroDownloads.Remove($path)
        if ($d.Task.Status -eq "RanToCompletion" -and $d.Task.Result.Length -gt 0) {
            try {
                $null = New-Item -ItemType Directory -Force (Split-Path $path -Parent)
                [IO.File]::WriteAllBytes($path, $d.Task.Result)
                if ($script:DetailsGame -eq $d.Game -and $GameDetailsPage.Visibility -eq "Visible") {
                    $script:DetailsHeroFor = $null          # reload the banner
                    Update-GameDetails
                }
            } catch { }
        }
    }
    if ($script:HeroDownloads.Count -eq 0) { $HeroTimer.Stop() }
})

function Start-HeroDownload($Game) {
    $path = $Game.HeroArt
    if ($script:HeroDownloads.ContainsKey($path)) { return }       # already on its way
    try {
        $uri = [Uri]$Game.HeroUrl
        if ($uri.Scheme -ne "https" -or $uri.Host -notmatch '(^|\.)(epicgames\.com|unrealengine\.com)$') { return }
        if (-not $script:HeroClient) {
            Add-Type -AssemblyName System.Net.Http
            [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
            $script:HeroClient = New-Object System.Net.Http.HttpClient
            $script:HeroClient.Timeout = [TimeSpan]::FromSeconds(20)
        }
        # Epic's image server sends a smaller copy (the banner shows at most 1600 px wide)
        $url = if ($uri.Query) { $uri.AbsoluteUri } else { $uri.AbsoluteUri + "?w=1600&h=900&resize=1" }
        $script:HeroDownloads[$path] = @{ Game = $Game; Task = $script:HeroClient.GetByteArrayAsync($url) }
        $HeroTimer.Start()
    } catch { }
}

# A game's time per day: the higher of this app's tracking and the history found on this PC
function Get-GamePlayDays($Game) {
    $days = @{}
    $r = $script:PlayTime[(Get-FavoriteKey $Game)]
    if ($r) { foreach ($d in $r.Days.Keys) { $days[$d] = [double]$r.Days[$d] } }
    if ($Game.HistoryDays) { foreach ($d in $Game.HistoryDays.Keys) { $days[$d] = [Math]::Max([double]$days[$d], [double]$Game.HistoryDays[$d]) } }
    $days
}

# Draw a bar chart of time per day into a Grid. $DayCount days up to today; $Labels picks
# how each day is labelled ("weekday" = Mo Tu We..., "date" = 1, 2, 3... every few days)
function Show-DayChart($Grid, $PerDay, [int]$DayCount, [string]$Labels = "weekday") {

    $Grid.Children.Clear()
    $Grid.ColumnDefinitions.Clear()
    $Grid.RowDefinitions.Clear()
    $null = $Grid.RowDefinitions.Add((New-Object System.Windows.Controls.RowDefinition -Property @{ Height = "*" }))
    $null = $Grid.RowDefinitions.Add((New-Object System.Windows.Controls.RowDefinition -Property @{ Height = "Auto" }))

    $days = ($DayCount - 1)..0 | ForEach-Object { (Get-Date).Date.AddDays(-$_) }
    $values = foreach ($d in $days) { [double]$PerDay[$d.ToString("yyyy-MM-dd")] }
    $max = [Math]::Max(($values | Measure-Object -Maximum).Maximum, 1)
    $barArea = [Math]::Max(40, $Grid.Height - 30)
    $gap = if ($DayCount -gt 20) { "2,0,2,0" } else { "5,0,5,0" }

    for ($i = 0; $i -lt $days.Count; $i++) {
        $null = $Grid.ColumnDefinitions.Add((New-Object System.Windows.Controls.ColumnDefinition))

        # Bar (at least a thin line, so empty days are still visible)
        $bar = New-Object System.Windows.Controls.Border
        $bar.VerticalAlignment = "Bottom"
        $bar.Margin = $gap
        $bar.CornerRadius = "3,3,0,0"
        $bar.Height = [Math]::Max(2, $barArea * $values[$i] / $max)
        $bar.SetResourceReference([System.Windows.Controls.Border]::BackgroundProperty, $(if ($values[$i] -gt 0) { "AccentBrush" } else { "BorderBrush" }))
        [System.Windows.Controls.Grid]::SetColumn($bar, $i)
        $null = $Grid.Children.Add($bar)

        # The day's time shows as soon as the pointer is anywhere over its column (bar, gap
        # above it or label), so short and empty days are as easy to hover as tall ones
        $hit = New-Object System.Windows.Controls.Border
        $hit.Background = [System.Windows.Media.Brushes]::Transparent
        $hit.ToolTip = "{0}: {1}" -f $days[$i].ToString("ddd d MMM"), $(if ($values[$i] -gt 0) { Format-PlayDuration $values[$i] } else { "not played" })
        [System.Windows.Controls.ToolTipService]::SetInitialShowDelay($hit, 0)
        [System.Windows.Controls.ToolTipService]::SetBetweenShowDelay($hit, 0)
        [System.Windows.Controls.ToolTipService]::SetShowDuration($hit, 60000)
        $hit.Tag = $bar
        $hit.Add_MouseEnter({ $this.Tag.Opacity = 0.75 })     # light hover highlight on the bar
        $hit.Add_MouseLeave({ $this.Tag.Opacity = 1 })
        [System.Windows.Controls.Grid]::SetColumn($hit, $i)
        [System.Windows.Controls.Grid]::SetRowSpan($hit, 2)
        $null = $Grid.Children.Add($hit)

        # Label under the bar ("Today" for the last one)
        $text = if ($i -eq $days.Count - 1) { "Today" }
                elseif ($Labels -eq "date") { if (($days.Count - 1 - $i) % 5 -eq 0) { $days[$i].ToString("d MMM") } else { "" } }
                else { $days[$i].ToString("ddd").Substring(0, 2) }
        if ($text) {
            $label = New-Object System.Windows.Controls.TextBlock
            $label.Text = $text
            $label.FontSize = 10
            $label.HorizontalAlignment = "Center"
            $label.Margin = "-20,4,-20,0"
            $label.TextAlignment = "Center"
            $label.IsHitTestVisible = $false      # hovering the label counts as hovering the day
            $label.SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty, "MutedTextBrush")
            [System.Windows.Controls.Grid]::SetColumn($label, $i)
            [System.Windows.Controls.Grid]::SetRow($label, 1)
            $null = $Grid.Children.Add($label)
        }
    }

}

# Details page: last 14 days for one game
function Update-DetailsChart($Record, $HistoryDays) {
    Show-DayChart $DetailsChart (Get-GamePlayDays $script:DetailsGame) 14 "weekday"
}

# -----------------------------------------
#  Stats page: play time across all games (signed-in profile)
# -----------------------------------------

# One row: label | bar | value. Optional cover picture and click action.
function New-StatsRow($Label, [double]$Seconds, [double]$MaxSeconds, $Picture, [scriptblock]$OnClick, $Tag) {

    $row = New-Object System.Windows.Controls.Grid
    $row.Margin = "0,0,0,6"
    foreach ($w in "Auto", "230", "*", "110") { $null = $row.ColumnDefinitions.Add((New-Object System.Windows.Controls.ColumnDefinition -Property @{ Width = $w })) }

    if ($Picture) {
        $img = New-Object System.Windows.Controls.Image
        $img.Source = $Picture; $img.Width = 28; $img.Height = 42; $img.Stretch = "UniformToFill"; $img.Margin = "0,0,10,0"
        $null = $row.Children.Add($img)
    }

    $name = New-Object System.Windows.Controls.TextBlock
    $name.Text = $Label; $name.FontSize = 14; $name.VerticalAlignment = "Center"; $name.TextTrimming = "CharacterEllipsis"; $name.Margin = "0,0,10,0"
    $name.SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty, "TextBrush")
    [System.Windows.Controls.Grid]::SetColumn($name, 1)
    $null = $row.Children.Add($name)

    $track = New-Object System.Windows.Controls.Border
    $track.Height = 14; $track.CornerRadius = 7; $track.VerticalAlignment = "Center"
    $track.SetResourceReference([System.Windows.Controls.Border]::BackgroundProperty, "BorderBrush")
    $fill = New-Object System.Windows.Controls.Border
    $fill.CornerRadius = 7; $fill.HorizontalAlignment = "Left"
    $fill.SetResourceReference([System.Windows.Controls.Border]::BackgroundProperty, "AccentBrush")
    $track.Child = $fill
    # Fill width follows the track's width (worked out once it's on screen)
    $share = if ($MaxSeconds -gt 0) { $Seconds / $MaxSeconds } else { 0 }
    $track.Tag = $share
    $track.Add_SizeChanged({ param($s) $s.Child.Width = [Math]::Max(4, $s.ActualWidth * [double]$s.Tag) })
    [System.Windows.Controls.Grid]::SetColumn($track, 2)
    $null = $row.Children.Add($track)

    $value = New-Object System.Windows.Controls.TextBlock
    $value.Text = Format-PlayDuration $Seconds; $value.FontSize = 13; $value.VerticalAlignment = "Center"; $value.TextAlignment = "Right"
    $value.SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty, "SubTextBrush")
    [System.Windows.Controls.Grid]::SetColumn($value, 3)
    $null = $row.Children.Add($value)

    if ($OnClick) {
        $row.Background = [System.Windows.Media.Brushes]::Transparent   # so the whole row is clickable
        $row.Cursor = "Hand"
        $row.Tag = $Tag
        $row.ToolTip = "Open details"
        $row.Add_MouseLeftButtonUp($OnClick)
    }
    $row

}

function Update-StatsPage {

    $games = @($script:AllGames)
    $played = @($games | Where-Object { (Get-TotalPlay $_) -ge 60 })
    $total = 0.0; foreach ($g in $played) { $total += Get-TotalPlay $g }

    # Sessions: whichever source recorded more for each game (as on the details page)
    $sessions = 0
    foreach ($g in $games) {
        $r = $script:PlayTime[(Get-FavoriteKey $g)]
        $sessions += [Math]::Max($(if ($r) { $r.Sessions } else { 0 }), $g.HistorySessions + $g.HistoryLaunches)
    }

    # Time per day across all games
    $perDay = @{}
    foreach ($g in $games) {
        $d = Get-GamePlayDays $g
        foreach ($k in $d.Keys) { $perDay[$k] = [double]$perDay[$k] + $d[$k] }
    }
    $week = 0.0; $month = 0.0
    for ($i = 0; $i -lt 30; $i++) {
        $v = [double]$perDay[(Get-Date).Date.AddDays(-$i).ToString("yyyy-MM-dd")]
        $month += $v; if ($i -lt 7) { $week += $v }
    }

    $StatsTotal.Text = if ($total -ge 60) { Format-PlayDuration $total } else { "None yet" }
    $StatsGamesPlayed.Text = "{0:N0}" -f $played.Count
    $StatsSessions.Text = if ($sessions -gt 0) { "{0:N0}" -f $sessions } else { "-" }
    $StatsWeek.Text = if ($week -ge 60) { Format-PlayDuration $week } else { "-" }
    $StatsMonth.Text = if ($month -ge 60) { Format-PlayDuration $month } else { "-" }
    $StatsAverage.Text = if ($played.Count -gt 0) { Format-PlayDuration ($total / $played.Count) } else { "-" }

    Show-DayChart $StatsChart $perDay 30 "date"

    # By launcher
    $StatsLaunchers.Children.Clear()
    $byLauncher = $played | Group-Object Source | ForEach-Object {
        $sum = 0.0; foreach ($g in $_.Group) { $sum += Get-TotalPlay $g }
        $source = $_.Name; $count = $_.Count
        # (inside a switch, $_ is the value being switched - so use $source for the fallback)
        $name = switch ($source) { "Epic" { "Epic Games" } "EA" { "EA app" } "RSI" { "RSI Launcher" } "Battlestate" { "Battlestate Games" } "Rockstar" { "Rockstar Games" } default { $source } }
        [PSCustomObject]@{ Name = "$name  ($count game$(if ($count -ne 1) { 's' }))"; Seconds = $sum }
    } | Sort-Object Seconds -Descending
    $maxL = ($byLauncher | Measure-Object Seconds -Maximum).Maximum
    foreach ($l in $byLauncher) { $null = $StatsLaunchers.Children.Add((New-StatsRow $l.Name $l.Seconds $maxL $null $null $null)) }

    # Top 10 games (click to open details)
    $StatsTopGames.Children.Clear()
    $top = @($played | Sort-Object @{ Expression = { Get-TotalPlay $_ }; Descending = $true } | Select-Object -First 10)
    $maxG = if ($top) { Get-TotalPlay $top[0] } else { 0 }
    $rank = 0
    foreach ($g in $top) {
        $rank++
        $open = { param($s) Open-GameDetails $s.Tag }
        $null = $StatsTopGames.Children.Add((New-StatsRow "$rank.  $($g.Name)" (Get-TotalPlay $g) $maxG $g.Image $open $g))
    }

    $withoutLength = @($games | Where-Object { (Get-TotalPlay $_) -lt 60 -and $_.HistoryLaunches -gt 0 }).Count
    $note = "Totals use Steam's records, games' own logs and this app's tracking (the higher figure for each game, so nothing is counted twice)."
    if ($withoutLength -gt 0) { $note += " $withoutLength game$(if ($withoutLength -ne 1) { 's have' } else { ' has' }) only launch dates, without lengths, so they aren't in the totals." }
    $note += " Daily figures come from Steam's game log, game logs and this app's tracking (last 90 days)."
    $StatsNote.Text = $note

}

function Open-StatsPage {
    if (-not $script:GamesLoaded) { Start-GamesScan "cache" }
    Update-StatsPage
    Show-Page $StatsPage
}

function Show-GamesResult($ScanGames, $ScanErrors) {

    # Typed list so WPF can bind the tile pictures (see GameEntry in GameLibrary.ps1)
    $games = New-Object 'System.Collections.Generic.List[GameEntry]'
    foreach ($g in $ScanGames) {
        $g.IsFavorite = $script:Favorites.Contains((Get-FavoriteKey $g))
        $games.Add($g)
    }
    $script:GameScanErrors = @($ScanErrors)

    # Work out which tiles pass the current search/filter before any are drawn
    foreach ($g in $games) { Update-PlayInfo $g }
    $script:AllGames = Get-SortedGames $games          # in the order chosen in the Sort box
    foreach ($g in $script:AllGames) { $g.IsShown = Test-GameShown $g }
    Set-TrackableGames
    Update-PlayTracking               # mark games that are already running

    # The details page may be showing a game from the previous list: switch to the new copy
    if ($script:DetailsGame) {
        $key = Get-FavoriteKey $script:DetailsGame
        $match = $script:AllGames | Where-Object { (Get-FavoriteKey $_) -eq $key } | Select-Object -First 1
        if ($match) { $script:DetailsGame = $match; if ($GameDetailsPage.Visibility -eq "Visible") { Update-GameDetails } }
    }

    # Add the tiles a batch at a time so the window never freezes (see $TileLoadTimer)
    $TileLoadTimer.Stop()
    $script:TileCollection = New-Object 'System.Collections.ObjectModel.ObservableCollection[GameEntry]'
    $GamesList.ItemsSource = $script:TileCollection
    $script:TilesAdded = 0
    $TileLoadTimer.Start()

    Update-FilterCounts

    # Write what the scan found to GameScan.log (handy when a launcher goes missing)
    try {
        $log = @("Scan at $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') - $($games.Count) games")
        $log += $games | Group-Object Source | ForEach-Object { "  $($_.Name): $($_.Count)" }
        $log += $games | Where-Object { $_.Source -eq "Xbox" } | ForEach-Object { "  Xbox game: $($_.Name) -> $($_.Launch)" }
        $log += $script:GameScanErrors | ForEach-Object { "  ERROR $_" }
        $log | Set-Content -Path (Join-Path $DataFolder "GameScan.log") -Encoding UTF8
    } catch { }

    # Hover the game count to see any launcher that couldn't be read
    if ($script:GameScanErrors.Count -gt 0) {
        $GamesCountText.ToolTip = ($script:GameScanErrors | Select-Object -Unique) -join "`n"
    } else {
        $GamesCountText.ToolTip = $null
    }

    $script:GamesLoaded = $true
    Update-GamesCount
    if ($ProfilePage.Visibility -eq "Visible") { Update-ProfilePage }   # covers and stats arrived

}

# Every game from the last scan (the list shows these, hiding the ones that don't pass the filter)
$script:AllGames = New-Object 'System.Collections.Generic.List[GameEntry]'

# Adds 30 tiles every moment the window is idle, until all are on the page
$TileLoadTimer = New-Object System.Windows.Threading.DispatcherTimer ([System.Windows.Threading.DispatcherPriority]::Background)
$TileLoadTimer.Interval = [TimeSpan]::FromMilliseconds(1)
$TileLoadTimer.Add_Tick({
    $end = [Math]::Min($script:TilesAdded + 30, $script:AllGames.Count)
    for ($i = $script:TilesAdded; $i -lt $end; $i++) { $script:TileCollection.Add($script:AllGames[$i]) }
    $script:TilesAdded = $end
    if ($end -ge $script:AllGames.Count) { $TileLoadTimer.Stop() }
})

# Does a game pass the search box, the selected side button and the Settings choices?
function Test-GameShown($Game) {
    ($Game.Name -like "*$($GamesSearchBox.Text)*") -and
    (@($script:Settings.HiddenLaunchers) -notcontains $Game.Source) -and   # launcher switched off in Settings
    ($Game.IsInstalled -or $script:Settings.ShowNotInstalled -or $script:GamesFilter -eq "NotInstalled") -and   # owned-but-not-installed games shown?
    ($script:GamesFilter -eq "All" -or
     ($script:GamesFilter -eq "Favorites" -and $Game.IsFavorite) -or
     ($script:GamesFilter -eq "NotInstalled" -and -not $Game.IsInstalled) -or
     ($script:GamesFilter -eq "Recent" -and (Test-RecentlyPlayed $Game)) -or
     $Game.Source -eq $script:GamesFilter)
}

# Re-apply the search + launcher filter (shows/hides tiles - no rebuilding)
function Update-GamesFilter {

    if ($script:AllGames.Count -eq 0) { return }
    foreach ($g in $script:AllGames) { $g.IsShown = Test-GameShown $g }

    # Don't keep a hidden game selected
    if ($GamesList.SelectedItem -and -not $GamesList.SelectedItem.IsShown) { $GamesList.SelectedItem = $null }
    Update-GamesCount

}

function Update-GamesCount {

    $total = $script:AllGames.Count
    $shown = @($script:AllGames | Where-Object { $_.IsShown }).Count
    if ($shown -eq $total) { $GamesCountText.Text = "$total games" }
    else { $GamesCountText.Text = "$shown of $total games" }
    if ($script:RefreshNote) { $GamesCountText.Text += "  -  $script:RefreshNote" }
    elseif ($script:RefreshRunning) { $GamesCountText.Text += "  -  refreshing (play time, covers)..." }
    if ($GamesCountText.ToolTip -and -not $script:RefreshRunning) { $GamesCountText.Text += "  -  some launchers couldn't be read (hover for details)" }

}

# Scan for games on a background thread so the window never freezes.
# Loading happens in two steps, each in its own PowerShell runspace:
#   1. "cache": show the games from the last scan straight away (ArtCache\games.json)
#   2. "full":  scan every launcher again; the page only changes if something did
# Cover pictures load from small saved copies (ArtCache\Thumbs), which is much faster.
# All of this is in your data folder, so another computer never sees this PC's games.
$GameCachePath  = Join-Path $DataFolder "ArtCache\games.json"
$ThumbFolder    = Join-Path $DataFolder "ArtCache\Thumbs"
$script:ShownSignature = $null

function Start-GamesScan([string]$Mode = "full", [switch]$Deep) {

    if ($script:ScanJob) { return }   # a scan is already running

    # The quick step only makes sense when nothing is on the page yet and there's a saved list
    if ($Mode -eq "cache" -and ($script:AllGames.Count -gt 0 -or -not (Test-Path $GameCachePath))) { $Mode = "full" }
    if ($script:AllGames.Count -eq 0) { $GamesCountText.Text = "Loading games..." }

    $runspace = [runspacefactory]::CreateRunspace()
    $runspace.ApartmentState = "STA"  # WPF pictures must be created on an STA thread
    $runspace.Open()

    $ps = [powershell]::Create()
    $ps.Runspace = $runspace
    # Shared with the scan so the window can show which step it's on (see Set-ScanStage)
    $progress = [hashtable]::Synchronized(@{ Stage = "starting"; Since = [DateTime]::Now })
    $null = $ps.AddScript({
        param($LibraryCode, $CustomGamesPath, $ArtFolder, $CachePath, $ThumbFolder, $Mode, $ScanProgress, $Deep)
        . ([scriptblock]::Create($LibraryCode))
        if ($Mode -eq "cache") { $games = @(Read-GameCache $CachePath) }
        else { $games = @(Get-InstalledGames $CustomGamesPath $ArtFolder -IncludeOwned -Deep:$Deep) }   # includes owned-but-not-installed games
        Set-ScanStage "loading cover pictures"
        Add-GameImages $games $ThumbFolder   # pictures are frozen, so the window's thread can use them
        [PSCustomObject]@{ Games = $games; Errors = @($script:GameScanErrors); Mode = $Mode; Signature = (Get-GameListSignature $games); SteamInfo = $script:SteamPlaytimeInfo; NewCovers = $script:RefreshNewCovers }
    }).AddArgument((Get-AppText "GameLibrary.ps1")).AddArgument($CustomGamesPath).AddArgument($GameArtFolder).AddArgument($GameCachePath).AddArgument($ThumbFolder).AddArgument($Mode).AddArgument($progress).AddArgument([bool]$Deep)

    $script:ScanJob = @{ PowerShell = $ps; Runspace = $runspace; Handle = $ps.BeginInvoke(); Progress = $progress; Mode = $Mode; Started = [DateTime]::Now; Deep = [bool]$Deep }
    $ScanTimer.Start()

}

# A fresh scan failed while the last list is on screen: keep the list, but say so (hover the
# game count for details) and write it to GameScan.log, instead of failing silently
function Show-RefreshProblem([string]$Message) {
    $script:GameScanErrors = @($script:GameScanErrors) + "Refreshing the game list failed: $Message"
    $GamesCountText.ToolTip = ($script:GameScanErrors | Select-Object -Unique) -join "`n"
    Update-GamesCount
    try { Add-Content -Path (Join-Path $DataFolder "GameScan.log") -Value "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') ERROR refreshing the game list: $Message" -Encoding UTF8 } catch { }
}

# After every fresh scan (whether or not anything changed), GameScan.log says what it found:
# games per launcher, each step and how long it took, the RSI / Battlestate / Rockstar games
# with their cover files, and any problems. Handy when something is missing on one PC.
function Write-FreshScanLog($Games, $Errors, $Job, $SteamInfo) {
    try {
        $list = @($Games)
        $log = @("Fresh scan at $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') - $($list.Count) games ({0:N1} s)" -f ([DateTime]::Now - $Job.Started).TotalSeconds)
        $log += $list | Group-Object Source | Sort-Object Name | ForEach-Object { "  $($_.Name): $($_.Count)" }

        # Where play time came from, per launcher (to see why a game shows no / little time)
        $log += "Play time (installed games: with a recorded history / with this app's tracking / with nothing yet):"
        foreach ($grp in $list | Where-Object { $_.IsInstalled } | Group-Object Source | Sort-Object Name) {
            $hasHistory = { param($x) $x.HistoryPlaySeconds -gt 0 -or $x.HistorySessions -gt 0 -or $x.HistoryLaunches -gt 0 -or $x.HistoryLastPlayed -gt 0 }
            $hasTracked = { param($x) $t = $script:PlayTime[(Get-FavoriteKey $x)]; [bool]($t -and $t.Seconds -ge 60) }
            $withHistory = @($grp.Group | Where-Object { & $hasHistory $_ }).Count
            $withTracked = @($grp.Group | Where-Object { & $hasTracked $_ }).Count
            $nothing = @($grp.Group | Where-Object { -not (& $hasHistory $_) -and -not (& $hasTracked $_) }).Count
            $log += "  {0}: {1} games - {2} / {3} / {4}" -f $grp.Name, $grp.Count, $withHistory, $withTracked, $nothing
        }
        if ($SteamInfo) {
            $log += "  Steam's records: folder '$($SteamInfo.SteamFolder)', $($SteamInfo.Accounts) account file(s), play time for $($SteamInfo.Games) game(s)" +
                    $(if ($SteamInfo.Problem) { " - PROBLEM: $($SteamInfo.Problem)" } else { "" })
        }
        $log += "  (Epic and Xbox keep no play time on the PC: their games get time from this app's tracking, from when it's first used.)"
        $log += "Steps:"
        $log += @($Job.Progress.Steps) | Where-Object { $_ } | ForEach-Object { "  $_" }
        $log += "Battle.net / EA / RSI / Battlestate / Rockstar games:"
        foreach ($g in $list | Where-Object { $_.Source -in "Battle.net", "EA", "RSI", "Battlestate", "Rockstar" } | Sort-Object Source, Name) {
            $art = if (-not $g.Art) { "(no cover)" } elseif (Test-Path -LiteralPath $g.Art) { $g.Art } else { "$($g.Art) (file missing)" }
            $log += "  [$($g.Source)] $($g.Name) - folder: $($g.InstallFolder) - cover: $art"
            if ($g.IsInstalled) {
                $hist = if ($g.HistorySessions -or $g.HistoryLaunches) {
                    "{0} session(s), {1:n1} h, last played {2} ({3})" -f $g.HistorySessions, ($g.HistoryPlaySeconds / 3600),
                        $(if ($g.HistoryLastPlayed -gt 0) { [DateTimeOffset]::FromUnixTimeSeconds([long]$g.HistoryLastPlayed).LocalDateTime.ToString("yyyy-MM-dd") } else { "unknown" }), $g.HistorySource
                } else { "none found" }
                $log += "      play history: $hist"
            }
            if ($g.Source -eq "RSI" -and $g.Name -like "Star Citizen*") {
                foreach ($copy in Get-StarCitizenChannelFolders (Split-Path $g.InstallFolder -Leaf)) {
                    $logCount = @(Get-ChildItem (Join-Path $copy.FullName "logbackups") -File -Filter "*.log" -ErrorAction SilentlyContinue).Count +
                        [int](Test-Path -LiteralPath (Join-Path $copy.FullName "Game.log"))
                    $used = Get-StarCitizenLastUse $copy.FullName
                    $log += "      copy: $($copy.FullName) - $logCount log file(s), last used $(if ($used -gt [datetime]::MinValue) { $used.ToString('yyyy-MM-dd') } else { 'never' })"
                }
            }
        }
        $log += "Problems: " + $(if (@($Errors).Count) { "" } else { "none" })
        $log += @($Errors) | ForEach-Object { "  $_" }
        $log += "Data folder: $DataFolder"
        $log | Set-Content -Path (Join-Path $DataFolder "GameScan.log") -Encoding UTF8
    } catch { }
}

# Checks every 100 ms whether the background scan has finished
$ScanTimer = New-Object System.Windows.Threading.DispatcherTimer
$ScanTimer.Interval = [TimeSpan]::FromMilliseconds(100)
$ScanTimer.Add_Tick({

    $job = $script:ScanJob
    if ($job -and -not $job.Handle.IsCompleted) {
        # A refresh taking a while: say what it's doing (hover the game count), so a step that hangs can be seen
        $took = ([DateTime]::Now - $job.Started).TotalSeconds
        if ($job.Mode -eq "full" -and $took -gt 20 -and $script:AllGames.Count -gt 0) {
            $stepFor = [int]([DateTime]::Now - $job.Progress.Since).TotalSeconds
            $GamesCountText.ToolTip = "Checking for changes ({0:N0} s so far) - now: {1} (for {2} s)" -f $took, $job.Progress.Stage, $stepFor
        }
        return
    }
    if (-not $job) { return }
    $ScanTimer.Stop()

    $runFullScan = $false
    try {
        $result = @($job.PowerShell.EndInvoke($job.Handle))[0]
        if (-not $result) {
            $err = ($job.PowerShell.Streams.Error | Select-Object -First 1)
            if ($script:AllGames.Count -eq 0) { $GamesCountText.Text = "Couldn't load games: $err" }
            else { Show-RefreshProblem "$err" }      # keep showing the last list, but say the refresh failed
        }
        elseif ($result.Mode -eq "cache") {
            # Last scan's games: show them now, then check for changes in the background
            if (@($result.Games).Count -gt 0) {
                Show-GamesResult $result.Games @()
                $script:ShownSignature = $result.Signature
            }
            $runFullScan = $true
        }
        else {
            # Fresh scan: only redraw the page if something actually changed
            if ($result.Signature -ne $script:ShownSignature) {
                $selectedKey = if ($GamesList.SelectedItem) { Get-FavoriteKey $GamesList.SelectedItem }
                Show-GamesResult $result.Games $result.Errors
                $script:ShownSignature = $result.Signature
                if ($selectedKey) { $GamesList.SelectedItem = $script:AllGames | Where-Object { (Get-FavoriteKey $_) -eq $selectedKey } | Select-Object -First 1 }
            } else {
                # Same games - copy over Steam's latest play time, and pick up any warnings
                $fresh = @{}; foreach ($g in $result.Games) { $fresh[(Get-FavoriteKey $g)] = $g }
                foreach ($g in $script:AllGames) {
                    $f = $fresh[(Get-FavoriteKey $g)]
                    if ($f) {
                        $g.HistoryPlaySeconds = $f.HistoryPlaySeconds; $g.HistoryLastPlayed = $f.HistoryLastPlayed
                        $g.HistorySessions = $f.HistorySessions; $g.HistorySessionSeconds = $f.HistorySessionSeconds
                        $g.HistoryLongestSession = $f.HistoryLongestSession; $g.HistoryDays = $f.HistoryDays
                        $g.HistoryLaunches = $f.HistoryLaunches; $g.HistorySource = $f.HistorySource
                    }
                }
                Update-AllPlayInfo
                $script:GameScanErrors = @($result.Errors)
                $GamesCountText.ToolTip = if ($script:GameScanErrors.Count -gt 0) { ($script:GameScanErrors | Select-Object -Unique) -join "`n" } else { $null }
                Update-GamesCount
            }
            Save-GameCache $result.Games $GameCachePath      # remember for next time
            Write-FreshScanLog $result.Games $result.Errors $job $result.SteamInfo
            if ($job.Deep) {
                # Refresh button: say what it did next to the game count (for a little while)
                $n = [int]$result.NewCovers
                $script:RefreshNote = "Refreshed: play time updated, " + $(if ($n -gt 0) { "$n new cover$(if ($n -ne 1) { 's' }) found" } else { "no missing covers found" })
                Update-GamesCount
                $RefreshNoteTimer.Stop(); $RefreshNoteTimer.Start()
            }
        }
    } catch {
        if ($script:AllGames.Count -eq 0) { $GamesCountText.Text = "Couldn't load games: $($_.Exception.Message)" }
        else { Show-RefreshProblem ("$($_.Exception.Message)  (at line $($_.InvocationInfo.ScriptLineNumber): $($_.InvocationInfo.Line.Trim()))") }
    } finally {
        $job.PowerShell.Dispose()
        $job.Runspace.Dispose()
        $script:ScanJob = $null
        if ($job.Deep) { $script:RefreshRunning = $false; Update-GamesCount }
    }
    if ($runFullScan) { Start-GamesScan "full" }

})

# Open the Games page (the scan normally started already when the app opened)
function Open-GamesPage {

    Show-Page $GamesPage
    if (-not $script:GamesLoaded) { Start-GamesScan "cache" }
    $GamesSearchBox.Focus() | Out-Null

}

# Start loading as soon as the window is on screen: last scan's games first, then a fresh scan
$Window.Add_ContentRendered({ Start-GamesScan "cache" })

# Launch whichever game is selected
# Uninstall whichever game is selected.
# This app never deletes game files itself: it asks you first, then hands over to
# the game's launcher (Steam), its own uninstaller (Battle.net, Battlestate, RSI...)
# or Windows Settings (Xbox), which all ask you to confirm again.
$script:UninstallStarted = $false

function Start-SelectedUninstall {

    $game = $GamesList.SelectedItem
    if (-not $game) {
        [System.Windows.MessageBox]::Show("Pick a game from the list first.", "Uninstall") | Out-Null
        return
    }

    if (-not $game.IsInstalled) {
        [System.Windows.MessageBox]::Show("$($game.Name) isn't installed, so there's nothing to uninstall.", "Uninstall") | Out-Null
        return
    }

    $target = $game.Uninstall
    $arguments = $game.UninstallArgs
    $note = $game.UninstallNote

    # A program that should be on disk but isn't (e.g. a deleted Uninstall.exe): offer Windows Settings instead
    $isProgram = $target -and $target -notmatch '^[a-z][a-z0-9.+-]*:(?!\\)'     # not a steam:// / ms-settings: style link
    if (-not $target -or ($isProgram -and -not (Test-Path -LiteralPath $target))) {
        $useSettings = Confirm-Action ("The uninstaller for $($game.Name) couldn't be found.`n`n" +
            "Open Windows Settings > Installed apps so you can uninstall it from there?") "Uninstall $($game.Name)"
        if (-not $useSettings) { return }
        $target = "ms-settings:appsfeatures"; $arguments = $null
        $note = "Search for $($game.Name), click the three dots next to it and choose Uninstall."
    } else {
        $sure = Confirm-Action "Uninstall $($game.Name)?`n`n$note" "Uninstall $($game.Name)"
        if (-not $sure) { return }
    }

    try {
        if ($arguments) { Start-Process -FilePath $target -ArgumentList $arguments -ErrorAction Stop }
        else { Start-Process -FilePath $target -ErrorAction Stop }
        $script:UninstallStarted = $true      # rescan when you come back to this window
    } catch {
        # e.g. you said No to the Windows admin prompt
        [System.Windows.MessageBox]::Show("Couldn't start the uninstaller for $($game.Name):`n$($_.Exception.Message)", "Uninstall") | Out-Null
    }

}

# After an uninstall was started, rescan the games when you switch back to this window,
# so uninstalled games drop off the list (Refresh does the same if it's still finishing)
$Window.Add_Activated({
    if ($script:UninstallStarted) {
        $script:UninstallStarted = $false
        Start-GamesScan
    }
})

# Simple message box
function Show-Info($Message, $Title) {
    [System.Windows.MessageBox]::Show($Message, $Title) | Out-Null
}

# Open the selected game's install folder in File Explorer
# (with the game's program file highlighted, when the app knows which file it is)
function Open-SelectedGameFolder {

    $game = $GamesList.SelectedItem
    if (-not $game) { Show-Info "Pick a game from the list first." "Open file location"; return }
    if (-not $game.IsInstalled) {
        Show-Info "$($game.Name) isn't installed, so it doesn't have a file location yet." "Open file location"
        return
    }
    if (-not $game.InstallFolder -or -not (Test-Path -LiteralPath $game.InstallFolder)) {
        $where = if ($game.InstallFolder) { "`n`nExpected here:`n$($game.InstallFolder)" } else { "" }
        Show-Info "The folder for $($game.Name) couldn't be found.$where" "Open file location"
        return
    }

    try {
        # GetFullPath turns paths like "e:/program files (x86)/steam\..." into normal Windows paths
        if ($game.FileToSelect -and (Test-Path -LiteralPath $game.FileToSelect)) {
            $file = [IO.Path]::GetFullPath($game.FileToSelect)
            Start-Process -FilePath "explorer.exe" -ArgumentList "/select,`"$file`"" -ErrorAction Stop
        } else {
            $folder = [IO.Path]::GetFullPath($game.InstallFolder)
            Start-Process -FilePath "explorer.exe" -ArgumentList "`"$folder`"" -ErrorAction Stop
        }
    } catch {
        Show-Info "Couldn't open the folder for $($game.Name):`n$($_.Exception.Message)" "Open file location"
    }

}

function Start-SelectedGame {

    $game = $GamesList.SelectedItem
    if (-not $game) {
        [System.Windows.MessageBox]::Show("Pick a game from the list first.", "Games") | Out-Null
        return
    }

    # Not installed: open the launcher's install screen for it (Steam / Epic ask where to install)
    if (-not $game.IsInstalled) {
        try { Start-Process $game.InstallTarget -ErrorAction Stop }
        catch { [System.Windows.MessageBox]::Show("Couldn't open the installer for $($game.Name):`n$($_.Exception.Message)", "Install") | Out-Null }
        return
    }

    try {
        if ($game.LaunchArgs) { Start-Process -FilePath $game.Launch -ArgumentList $game.LaunchArgs -ErrorAction Stop }
        else { Start-Process $game.Launch -ErrorAction Stop }

        # Settings > Launch behaviour
        switch ($script:Settings.AfterLaunch) {
            "Minimize" { $Window.WindowState = "Minimized" }
            "Close"    { $Window.Close() }
        }
    } catch {
        [System.Windows.MessageBox]::Show("Couldn't start $($game.Name):`n$($_.Exception.Message)", "Games") | Out-Null
    }

}

# Create dropdown menu
$MainMenu = New-Object System.Windows.Controls.ContextMenu

# Home
$HomeMenuItem = New-Object System.Windows.Controls.MenuItem
$HomeMenuItem.Header = "Home"
$MainMenu.Items.Add($HomeMenuItem)

# Games
$GamesMenuItem = New-Object System.Windows.Controls.MenuItem
$GamesMenuItem.Header = "Games"
$MainMenu.Items.Add($GamesMenuItem)

# Stats
$StatsMenuItem = New-Object System.Windows.Controls.MenuItem
$StatsMenuItem.Header = "Stats"
$MainMenu.Items.Add($StatsMenuItem) | Out-Null
$StatsMenuItem.Add_Click({ Open-StatsPage })

# Profile (picture, stats, favourite games - see Profiles.ps1)
$ProfileMenuItem = New-Object System.Windows.Controls.MenuItem
$ProfileMenuItem.Header = "Profile"
$MainMenu.Items.Add($ProfileMenuItem) | Out-Null
$ProfileMenuItem.Add_Click({ Open-ProfilePage })

# Mods
$ModsMenuItem = New-Object System.Windows.Controls.MenuItem
$ModsMenuItem.Header = "Mods"
$MainMenu.Items.Add($ModsMenuItem)

# Separator
$Separator = New-Object System.Windows.Controls.Separator
$MainMenu.Items.Add($Separator)

# Settings
$SettingsMenuItem = New-Object System.Windows.Controls.MenuItem
$SettingsMenuItem.Header = "Settings"
$MainMenu.Items.Add($SettingsMenuItem)


# Quit
$QuitMenuItem = New-Object System.Windows.Controls.MenuItem
$QuitMenuItem.Header = "Quit"
$MainMenu.Items.Add($QuitMenuItem)

$MenuButton.Add_Click({

    $MainMenu.PlacementTarget = $MenuButton
    $MainMenu.Placement = "Bottom"
    $MainMenu.IsOpen = $true

})

# Menu items
$HomeMenuItem.Add_Click({ Show-Page $HomePage })
$GamesMenuItem.Add_Click({ Open-GamesPage })
$SettingsMenuItem.Add_Click({ Show-Page $SettingsPage })

# Home page shortcuts
$HomeGamesButton.Add_Click({ Open-GamesPage })

# Games page controls
$GamesSearchBox.Add_TextChanged({ Update-GamesFilter })

foreach ($b in $GamesFilterButtons) {
    $b.Add_Checked({
        param($sender)
        $script:GamesFilter = $sender.Tag
        Update-GamesFilter
        # Recently played makes most sense newest-first: switch from A-Z sorting if that's what's chosen
        if ($sender.Tag -eq "Recent" -and $script:Settings.SortBy -eq "Name") { Select-ComboTag $GamesSortSelector "RecentlyPlayed" }
    })
}
$GamesPlayButton.Add_Click({ Start-SelectedGame })
# Clicking a tile opens its details page (but not when clicking its star)
function Test-InsideStar($Element) {
    while ($Element) {
        if ($Element -is [System.Windows.Controls.Button] -and $Element.Tag -eq "FavoriteStar") { return $true }
        if ($Element -is [System.Windows.Controls.ListBoxItem]) { return $false }
        try { $Element = [System.Windows.Media.VisualTreeHelper]::GetParent($Element) } catch { return $false }
    }
    return $false
}

# The tile (ListBoxItem) a click landed on, or $null (empty space, scrollbar...)
function Get-ClickedTile($Element) {
    while ($Element) {
        if ($Element -is [System.Windows.Controls.ListBoxItem]) { return $Element }
        if ($Element -eq $GamesList) { return $null }
        try { $Element = [System.Windows.Media.VisualTreeHelper]::GetParent($Element) } catch { return $null }
    }
    return $null
}

# Only a press and release on the same tile counts as a click
$script:PressedTile = $null
$GamesList.Add_PreviewMouseLeftButtonDown({
    param($sender, $e)
    $script:PressedTile = if (Test-InsideStar $e.OriginalSource) { $null } else { Get-ClickedTile $e.OriginalSource }
})
$GamesList.Add_PreviewMouseLeftButtonUp({
    param($sender, $e)
    $tile = Get-ClickedTile $e.OriginalSource
    if ($tile -and $tile -eq $script:PressedTile -and -not (Test-InsideStar $e.OriginalSource)) {
        Open-GameDetails $tile.DataContext
    }
    $script:PressedTile = $null
})

# Clicking a tile's star adds or removes the favourite (the same list as Edit profile's)
$GamesList.AddHandler([System.Windows.Controls.Primitives.ButtonBase]::ClickEvent, [System.Windows.RoutedEventHandler]{
    param($sender, $e)
    $b = $e.OriginalSource
    if ($b -is [System.Windows.Controls.Button] -and $b.Tag -eq "FavoriteStar") {
        Switch-Favorite $b.DataContext
        $e.Handled = $true
    }
})

# Right-click menu on a tile
$GameMenu = New-Object System.Windows.Controls.ContextMenu
$GameMenuPlay = New-Object System.Windows.Controls.MenuItem
$GameMenuPlay.Header = "Play"
$GameMenuFavorite = New-Object System.Windows.Controls.MenuItem
$GameMenu.Items.Add($GameMenuPlay) | Out-Null
$GameMenu.Items.Add($GameMenuFavorite) | Out-Null
$GameMenuDetails = New-Object System.Windows.Controls.MenuItem
$GameMenuDetails.Header = "Details..."
$GameMenu.Items.Add($GameMenuDetails) | Out-Null
$GameMenuFavorite.Add_Click({ Switch-Favorite $GamesList.SelectedItem })
$GameMenuOpenFolder = New-Object System.Windows.Controls.MenuItem
$GameMenuOpenFolder.Header = "Open file location"
$GameMenu.Items.Add($GameMenuOpenFolder) | Out-Null
$GameMenu.Items.Add((New-Object System.Windows.Controls.Separator)) | Out-Null
$GameMenuUninstall = New-Object System.Windows.Controls.MenuItem
$GameMenuUninstall.Header = "Uninstall..."
$GameMenu.Items.Add($GameMenuUninstall) | Out-Null
$GamesList.ContextMenu = $GameMenu

$GamesList.Add_ContextMenuOpening({
    param($sender, $e)
    $game = $GamesList.SelectedItem
    if (-not $game) { $e.Handled = $true; return }    # right-clicked empty space: no menu
    if ($game.IsFavorite) { $GameMenuFavorite.Header = "Remove from Favorites" }
    else { $GameMenuFavorite.Header = "Add to Favorites" }
    $GameMenuPlay.Header = if ($game.IsInstalled) { "Play" } else { "Install" }
    $GameMenuUninstall.IsEnabled = $game.IsInstalled
    $GameMenuOpenFolder.IsEnabled = $game.IsInstalled
})
$GameMenuOpenFolder.Add_Click({ Open-SelectedGameFolder })
$GamesOpenFolderButton.Add_Click({ Open-SelectedGameFolder })

# The Play button turns into Install when a not-installed game is selected
$GamesList.Add_SelectionChanged({
    $game = $GamesList.SelectedItem
    $GamesPlayButton.Content = if ($game -and -not $game.IsInstalled) { "Install" } else { "Play" }
    # Dimmed (not disabled - WPF's disabled look ignores the theme); clicking it explains why
    Update-SelectedInfo
    $GamesUninstallButton.Opacity = if ($game -and -not $game.IsInstalled) { 0.4 } else { 1 }
    $GamesOpenFolderButton.Opacity = $GamesUninstallButton.Opacity
})

# Show/hide owned-but-not-installed games (saved per profile)
$GamesShowNotInstalledCheck = $Window.FindName("GamesShowNotInstalledCheck")
$GamesShowNotInstalledCheck.Add_Click({
    $script:Settings.ShowNotInstalled = [bool]$GamesShowNotInstalledCheck.IsChecked
    Save-AppSettings
    if ($GamesList.ItemsSource) { Update-FilterCounts; Update-GamesFilter }
})
$GameMenuPlay.Add_Click({ Start-SelectedGame })

# Details page: open it, and its buttons (they act on the game shown)
$GameMenuDetails.Add_Click({ Open-GameDetails $GamesList.SelectedItem })
function Select-DetailsGame { if ($script:DetailsGame) { $GamesList.SelectedItem = $script:DetailsGame } }
$DetailsPlayButton.Add_Click({ Select-DetailsGame; Start-SelectedGame })
$DetailsFolderButton.Add_Click({ Select-DetailsGame; Open-SelectedGameFolder })
$DetailsUninstallButton.Add_Click({ Select-DetailsGame; Start-SelectedUninstall })
$DetailsFavoriteButton.Add_Click({
    if (-not $script:DetailsGame) { return }
    Switch-Favorite $script:DetailsGame
    Update-GameDetails                                  # the button's text follows
})
$DetailsBackButton.Add_Click({
    if ($script:DetailsReturnPage -eq $StatsPage) { Update-StatsPage; Show-Page $StatsPage }
    elseif ($script:DetailsReturnPage -eq $ProfilePage) { Open-ProfilePage }
    else { Show-Page $GamesPage }
})

# Stats page
$HomeStatsButton.Add_Click({ Open-StatsPage })
$StatsBackButton.Add_Click({ Show-Page $HomePage })
$GameMenuUninstall.Add_Click({ Start-SelectedUninstall })
$GamesUninstallButton.Add_Click({ Start-SelectedUninstall })
# Refresh: count the time of games running right now, then scan everything again - launchers,
# play history (Steam's records and the game logs) - and search for and download covers for
# games that still have none. The game count says what it did when it's finished.
$script:RefreshNote = $null
$script:RefreshRunning = $false
$RefreshNoteTimer = New-Object System.Windows.Threading.DispatcherTimer
$RefreshNoteTimer.Interval = [TimeSpan]::FromSeconds(20)
$RefreshNoteTimer.Add_Tick({ $RefreshNoteTimer.Stop(); $script:RefreshNote = $null; Update-GamesCount })

function Start-GamesRefresh {
    if ($script:ScanJob) {
        $script:RefreshNote = "a scan is already running - try again in a moment"
        Update-GamesCount; $RefreshNoteTimer.Stop(); $RefreshNoteTimer.Start()
        return
    }
    Update-PlayTracking                  # games running right now: count their time so far
    Save-PlayTime
    $script:RefreshNote = $null
    $script:RefreshRunning = $true
    Update-GamesCount
    Start-GamesScan "full" -Deep
}
$GamesRefreshButton.Add_Click({ Start-GamesRefresh })
$HomeSettingsButton.Add_Click({ Show-Page $SettingsPage })

# Back buttons return to Home
$GamesBackButton.Add_Click({ Show-Page $HomePage })
$SettingsBackButton.Add_Click({ Show-Page $HomePage })


$QuitMenuItem.Add_Click({

    $Window.Close()

})

# Settings page logic (theme, tile size, start page, ...)
. ([scriptblock]::Create((Get-AppText "Settings.ps1")))

# Profiles and the sign-in screen (shows the sign-in screen first)
. ([scriptblock]::Create((Get-AppText "Profiles.ps1")))

# Display the window
$Window.ShowDialog()

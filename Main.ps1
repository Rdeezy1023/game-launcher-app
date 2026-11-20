# If this was started in 32-bit PowerShell, restart in 64-bit PowerShell.
# (32-bit PowerShell sees a different registry and can't look up Xbox apps.)
if ([Environment]::Is64BitOperatingSystem -and -not [Environment]::Is64BitProcess) {
    $ps64 = Join-Path $env:WINDIR "sysnative\WindowsPowerShell\v1.0\powershell.exe"
    & $ps64 -NoProfile -ExecutionPolicy Bypass -File $MyInvocation.MyCommand.Path
    exit
}

# Load WPF libraries
Add-Type -AssemblyName PresentationFramework
Add-Type -AssemblyName PresentationCore
Add-Type -AssemblyName WindowsBase

# Get the directory containing this script
$ScriptDirectory = Split-Path -Parent $MyInvocation.MyCommand.Path

# Load the game detection functions
. (Join-Path $ScriptDirectory "GameLibrary.ps1")
$CustomGamesPath = Join-Path $ScriptDirectory "CustomGames.json"
$GameArtFolder = Join-Path $ScriptDirectory "GameArt"

# Each profile has its own Favorites.json and Settings.json (set when signing in - see Profiles.ps1)
$script:FavoritesPath = $null
$script:SettingsPath = $null

# Load the XAML file
$XamlPath = Join-Path $ScriptDirectory "MainWindow.xaml"

[xml]$Xaml = Get-Content -Path $XamlPath -Raw

# Create an XML reader
$Reader = New-Object System.Xml.XmlNodeReader $Xaml

# Load the WPF window
$Window = [Windows.Markup.XamlReader]::Load($Reader)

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

# -----------------------------------------
#  Home page greeting font
#  Put a .ttf or .otf file in the Fonts folder and the greeting uses it.
#  With no font there, it uses Bahnschrift (built into Windows).
# -----------------------------------------

$FontsFolder = Join-Path $ScriptDirectory "Fonts"

function Set-WelcomeFont {

    if (-not (Test-Path $FontsFolder)) { return }
    $hasFontFile = Get-ChildItem $FontsFolder -File | Where-Object { $_.Extension -in ".ttf", ".otf" }
    if (-not $hasFontFile) { return }

    try {
        # WPF can load fonts straight from a folder without installing them
        $folderUri = [Uri]("file:///" + $FontsFolder.Replace('\', '/') + "/")
        $family = [System.Windows.Media.Fonts]::GetFontFamilies($folderUri) |
                  Sort-Object Source | Select-Object -First 1
        if ($family) { $Window.Resources["WelcomeFont"] = [System.Windows.Media.FontFamily]$family }
    } catch { }   # unreadable font: keep the default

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

    foreach ($p in @($HomePage, $GamesPage, $SettingsPage, $LoginPage)) {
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

    if (-not $GamesList.ItemsSource) { return }
    foreach ($g in $GamesList.ItemsSource) { $g.IsFavorite = $script:Favorites.Contains((Get-FavoriteKey $g)) }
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
    $games = @($GamesList.ItemsSource | Where-Object { $hidden -notcontains $_.Source })
    foreach ($b in $GamesFilterButtons) {
        $n = switch ($b.Tag) {
            "All"       { $games.Count }
            "Favorites" { @($games | Where-Object { $_.IsFavorite }).Count }
            default     { $tag = $b.Tag; @($games | Where-Object { $_.Source -eq $tag }).Count }
        }
        $b.Content = "{0} ({1})" -f $GamesFilterLabels[$b.Tag], $n
    }

}

# Fill the page with the results of a scan
function Show-GamesResult($ScanGames, $ScanErrors) {

    # Typed list so WPF can bind the tile pictures (see GameEntry in GameLibrary.ps1)
    $games = New-Object 'System.Collections.Generic.List[GameEntry]'
    foreach ($g in $ScanGames) {
        $g.IsFavorite = $script:Favorites.Contains((Get-FavoriteKey $g))
        $games.Add($g)
    }
    $script:GameScanErrors = @($ScanErrors)

    $GamesList.ItemsSource = $games
    $view = [System.Windows.Data.CollectionViewSource]::GetDefaultView($GamesList.ItemsSource)
    # A game shows if it matches the search AND the selected launcher button
    $view.Filter = [Predicate[object]]{
        param($game)
        ($game.Name -like "*$($GamesSearchBox.Text)*") -and
        (@($script:Settings.HiddenLaunchers) -notcontains $game.Source) -and   # launcher switched off in Settings
        ($script:GamesFilter -eq "All" -or
         ($script:GamesFilter -eq "Favorites" -and $game.IsFavorite) -or
         $game.Source -eq $script:GamesFilter)
    }

    Update-FilterCounts

    # Write what the scan found to GameScan.log (handy when a launcher goes missing)
    try {
        $log = @("Scan at $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') - $($games.Count) games")
        $log += $games | Group-Object Source | ForEach-Object { "  $($_.Name): $($_.Count)" }
        $log += $games | Where-Object { $_.Source -eq "Xbox" } | ForEach-Object { "  Xbox game: $($_.Name) -> $($_.Launch)" }
        $log += $script:GameScanErrors | ForEach-Object { "  ERROR $_" }
        $log | Set-Content -Path (Join-Path $ScriptDirectory "GameScan.log") -Encoding UTF8
    } catch { }

    # Hover the game count to see any launcher that couldn't be read
    if ($script:GameScanErrors.Count -gt 0) {
        $GamesCountText.ToolTip = ($script:GameScanErrors | Select-Object -Unique) -join "`n"
    } else {
        $GamesCountText.ToolTip = $null
    }

    $script:GamesLoaded = $true
    Update-GamesCount

}

# Re-apply the search + launcher filter
function Update-GamesFilter {

    if (-not $GamesList.ItemsSource) { return }
    [System.Windows.Data.CollectionViewSource]::GetDefaultView($GamesList.ItemsSource).Refresh()
    Update-GamesCount

}

function Update-GamesCount {

    $total = @($GamesList.ItemsSource).Count
    $shown = $GamesList.Items.Count
    if ($shown -eq $total) { $GamesCountText.Text = "$total games" }
    else { $GamesCountText.Text = "$shown of $total games" }
    if ($GamesCountText.ToolTip) { $GamesCountText.Text += "  -  some launchers couldn't be read (hover for details)" }

}

# Scan for games on a background thread so the window never freezes.
# The scan (and loading the cover pictures) runs in its own PowerShell runspace;
# a timer checks when it's done and then fills the page.
function Start-GamesScan {

    if ($script:ScanJob) { return }   # a scan is already running

    $GamesCountText.Text = "Loading games..."

    $runspace = [runspacefactory]::CreateRunspace()
    $runspace.ApartmentState = "STA"  # WPF pictures must be created on an STA thread
    $runspace.Open()

    $ps = [powershell]::Create()
    $ps.Runspace = $runspace
    $null = $ps.AddScript({
        param($LibraryPath, $CustomGamesPath, $ArtFolder)
        . $LibraryPath
        $games = @(Get-InstalledGames $CustomGamesPath $ArtFolder)
        Add-GameImages $games         # pictures are frozen, so the window's thread can use them
        [PSCustomObject]@{ Games = $games; Errors = @($script:GameScanErrors) }
    }).AddArgument((Join-Path $ScriptDirectory "GameLibrary.ps1")).AddArgument($CustomGamesPath).AddArgument($GameArtFolder)

    $script:ScanJob = @{ PowerShell = $ps; Runspace = $runspace; Handle = $ps.BeginInvoke() }
    $ScanTimer.Start()

}

# Checks every 100 ms whether the background scan has finished
$ScanTimer = New-Object System.Windows.Threading.DispatcherTimer
$ScanTimer.Interval = [TimeSpan]::FromMilliseconds(100)
$ScanTimer.Add_Tick({

    $job = $script:ScanJob
    if (-not $job -or -not $job.Handle.IsCompleted) { return }
    $ScanTimer.Stop()

    try {
        $result = @($job.PowerShell.EndInvoke($job.Handle))[0]
        if ($result) {
            Show-GamesResult $result.Games $result.Errors
        } else {
            $err = ($job.PowerShell.Streams.Error | Select-Object -First 1)
            $GamesCountText.Text = "Couldn't load games: $err"
        }
    } catch {
        $GamesCountText.Text = "Couldn't load games: $($_.Exception.Message)"
    } finally {
        $job.PowerShell.Dispose()
        $job.Runspace.Dispose()
        $script:ScanJob = $null
    }

})

# Open the Games page (the scan normally started already when the app opened)
function Open-GamesPage {

    Show-Page $GamesPage
    if (-not $script:GamesLoaded) { Start-GamesScan }
    $GamesSearchBox.Focus() | Out-Null

}

# Start scanning as soon as the window is on screen, so games are ready by the time you click Games
$Window.Add_ContentRendered({ Start-GamesScan })

# Launch whichever game is selected
function Start-SelectedGame {

    $game = $GamesList.SelectedItem
    if (-not $game) {
        [System.Windows.MessageBox]::Show("Pick a game from the list first.", "Games") | Out-Null
        return
    }

    try {
        Start-Process $game.Launch -ErrorAction Stop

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
    })
}
$GamesPlayButton.Add_Click({ Start-SelectedGame })
# Double-clicking a tile launches it (but not when double-clicking its star)
function Test-InsideStar($Element) {
    while ($Element) {
        if ($Element -is [System.Windows.Controls.Button] -and $Element.Tag -eq "FavoriteStar") { return $true }
        if ($Element -is [System.Windows.Controls.ListBoxItem]) { return $false }
        try { $Element = [System.Windows.Media.VisualTreeHelper]::GetParent($Element) } catch { return $false }
    }
    return $false
}
$GamesList.Add_MouseDoubleClick({
    param($sender, $e)
    if (-not (Test-InsideStar $e.OriginalSource)) { Start-SelectedGame }
})

# Clicking a tile's star (the click bubbles up from the star to the list)
$GamesList.AddHandler([System.Windows.Controls.Primitives.ButtonBase]::ClickEvent,
    [System.Windows.RoutedEventHandler]{
        param($sender, $e)
        $star = $e.OriginalSource
        if ($star.Tag -eq "FavoriteStar") {
            Switch-Favorite $star.DataContext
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
$GamesList.ContextMenu = $GameMenu

$GamesList.Add_ContextMenuOpening({
    param($sender, $e)
    $game = $GamesList.SelectedItem
    if (-not $game) { $e.Handled = $true; return }    # right-clicked empty space: no menu
    if ($game.IsFavorite) { $GameMenuFavorite.Header = "Remove from Favorites" }
    else { $GameMenuFavorite.Header = "Add to Favorites" }
})
$GameMenuPlay.Add_Click({ Start-SelectedGame })
$GameMenuFavorite.Add_Click({ Switch-Favorite $GamesList.SelectedItem })
$GamesRefreshButton.Add_Click({ Start-GamesScan })
$HomeSettingsButton.Add_Click({ Show-Page $SettingsPage })

# Back buttons return to Home
$GamesBackButton.Add_Click({ Show-Page $HomePage })
$SettingsBackButton.Add_Click({ Show-Page $HomePage })


$QuitMenuItem.Add_Click({

    $Window.Close()

})

# Settings page logic (theme, tile size, start page, ...)
. (Join-Path $ScriptDirectory "Settings.ps1")

# Profiles and the sign-in screen (shows the sign-in screen first)
. (Join-Path $ScriptDirectory "Profiles.ps1")

# Display the window
$Window.ShowDialog()

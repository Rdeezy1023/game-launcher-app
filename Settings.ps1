# =========================================
#  SETTINGS
#  Loads Settings.json, applies each setting to the window, keeps the
#  Settings page controls in sync, and saves whenever something changes.
#  Dot-sourced by Main.ps1 after the window and Games page code are set up.
#  Settings belong to the signed-in profile: $script:SettingsPath points at
#  that profile's Settings.json (set by Profiles.ps1 when signing in).
# =========================================

# What a fresh install looks like (also used by "Reset to defaults")
function Get-DefaultSettings {
    @{
        Theme           = "Dark"       # a key of $Themes
        Accent          = "Blue"       # a key of $AccentColors
        ColorOverrides  = @{}          # your own colours, e.g. @{ BackgroundBrush = "#101820" }
        WindowSize      = "Medium"     # Small / Medium / Large / Maximized
        TileSize        = "Medium"     # Small / Medium / Large
        ShowTileNames   = $false
        AfterLaunch     = "StayOpen"   # StayOpen / Minimize / Close
        StartPage       = "Home"       # Home / Games / Favorites
        HiddenLaunchers = @()          # e.g. @("Epic", "Xbox")
        DefaultFilter   = "All"        # All / Favorites / a launcher
    }
}

# Theme colours - names match the brushes in MainWindow.xaml's <Window.Resources>
$Themes = @{
    Dark = @{
        BackgroundBrush = "#0F172A"; PanelBrush = "#1E293B"; BorderBrush = "#334155"; HoverBrush = "#334155"
        TextBrush = "#F8FAFC"; SubTextBrush = "#CBD5E1"; MutedTextBrush = "#94A3B8"
        TilePlaceholderBrush = "#334155"; SecondaryButtonBrush = "#334155"
    }
    Light = @{
        BackgroundBrush = "#F1F5F9"; PanelBrush = "#FFFFFF"; BorderBrush = "#CBD5E1"; HoverBrush = "#E2E8F0"
        TextBrush = "#0F172A"; SubTextBrush = "#334155"; MutedTextBrush = "#64748B"
        TilePlaceholderBrush = "#CBD5E1"; SecondaryButtonBrush = "#64748B"
    }
    Midnight = @{
        BackgroundBrush = "#000000"; PanelBrush = "#111111"; BorderBrush = "#2A2A2A"; HoverBrush = "#1F1F1F"
        TextBrush = "#FAFAFA"; SubTextBrush = "#D4D4D4"; MutedTextBrush = "#A3A3A3"
        TilePlaceholderBrush = "#262626"; SecondaryButtonBrush = "#3F3F46"
    }
    Ocean = @{
        BackgroundBrush = "#0B1E2D"; PanelBrush = "#12324A"; BorderBrush = "#1E4A68"; HoverBrush = "#1E4A68"
        TextBrush = "#F0F9FF"; SubTextBrush = "#BAE6FD"; MutedTextBrush = "#8AB4CC"
        TilePlaceholderBrush = "#1E4A68"; SecondaryButtonBrush = "#1E4A68"
    }
    Forest = @{
        BackgroundBrush = "#0F1F17"; PanelBrush = "#163024"; BorderBrush = "#24493A"; HoverBrush = "#24493A"
        TextBrush = "#F0FDF4"; SubTextBrush = "#BBF7D0"; MutedTextBrush = "#86B89A"
        TilePlaceholderBrush = "#24493A"; SecondaryButtonBrush = "#2F5D48"
    }
    Sunset = @{
        BackgroundBrush = "#2A1215"; PanelBrush = "#3B1A1E"; BorderBrush = "#5C2A30"; HoverBrush = "#5C2A30"
        TextBrush = "#FFF7ED"; SubTextBrush = "#FED7AA"; MutedTextBrush = "#D4A28A"
        TilePlaceholderBrush = "#5C2A30"; SecondaryButtonBrush = "#6B3239"
    }
    Grape = @{
        BackgroundBrush = "#1A1028"; PanelBrush = "#261A3A"; BorderBrush = "#3B2A57"; HoverBrush = "#3B2A57"
        TextBrush = "#FAF5FF"; SubTextBrush = "#E9D5FF"; MutedTextBrush = "#B39DDB"
        TilePlaceholderBrush = "#3B2A57"; SecondaryButtonBrush = "#4C3670"
    }
    Sand = @{
        BackgroundBrush = "#FAF7F0"; PanelBrush = "#FFFFFF"; BorderBrush = "#E5DCC8"; HoverBrush = "#F0E9DA"
        TextBrush = "#292524"; SubTextBrush = "#57534E"; MutedTextBrush = "#8A817C"
        TilePlaceholderBrush = "#E5DCC8"; SecondaryButtonBrush = "#8A817C"
    }
    HighContrast = @{
        BackgroundBrush = "#000000"; PanelBrush = "#000000"; BorderBrush = "#FFFFFF"; HoverBrush = "#333333"
        TextBrush = "#FFFFFF"; SubTextBrush = "#FFFFFF"; MutedTextBrush = "#FFFF00"
        TilePlaceholderBrush = "#333333"; SecondaryButtonBrush = "#333333"
    }
}

# Colours every theme shares unless you change them
$CommonColours = @{
    ButtonTextBrush = "#FFFFFF"; PlayButtonBrush = "#16A34A"; DangerButtonBrush = "#DC2626"
    ErrorTextBrush = "#EF4444"; FavoriteStarBrush = "#FACC15"
}

# Every colour you can change in Settings > Colours, in the order they're listed
$ColourItems = @(
    @{ Key = "BackgroundBrush";      Label = "Window background" }
    @{ Key = "PanelBrush";           Label = "Panels, lists and boxes" }
    @{ Key = "BorderBrush";          Label = "Borders" }
    @{ Key = "HoverBrush";           Label = "Hover highlight" }
    @{ Key = "TextBrush";            Label = "Main text" }
    @{ Key = "SubTextBrush";         Label = "Secondary text" }
    @{ Key = "MutedTextBrush";       Label = "Faint text and hints" }
    @{ Key = "AccentBrush";          Label = "Accent (selected items)" }
    @{ Key = "GreetingBrush";        Label = "Welcome name" }
    @{ Key = "ButtonTextBrush";      Label = "Button text" }
    @{ Key = "SecondaryButtonBrush"; Label = "Secondary buttons" }
    @{ Key = "PlayButtonBrush";      Label = "Play button" }
    @{ Key = "DangerButtonBrush";    Label = "Delete button" }
    @{ Key = "ErrorTextBrush";       Label = "Error messages" }
    @{ Key = "FavoriteStarBrush";    Label = "Favourite star" }
    @{ Key = "TilePlaceholderBrush"; Label = "Tiles without a cover" }
)

$AccentColors = @{
    Blue = "#2563EB"; Purple = "#7C3AED"; Pink = "#DB2777"; Red = "#DC2626"
    Orange = "#EA580C"; Green = "#16A34A"; Teal = "#0D9488"
}

$WindowSizes = @{ Small = @(900, 600); Medium = @(1100, 750); Large = @(1400, 900) }
$TileSizes   = @{ Small = @(90, 135);  Medium = @(120, 180);  Large = @(160, 240) }

# Settings page controls
$WindowSizeSelector    = $Window.FindName("WindowSizeSelector")
$AccentPanel           = $Window.FindName("AccentPanel")
$TileSizeSelector      = $Window.FindName("TileSizeSelector")
$ShowTileNamesCheck    = $Window.FindName("ShowTileNamesCheck")
$AfterLaunchSelector   = $Window.FindName("AfterLaunchSelector")
$StartPageSelector     = $Window.FindName("StartPageSelector")
$LauncherTogglePanel   = $Window.FindName("LauncherTogglePanel")
$DefaultFilterSelector = $Window.FindName("DefaultFilterSelector")
$SettingsResetButton   = $Window.FindName("SettingsResetButton")

$AccentButtons   = @($AccentPanel.Children)
$LauncherChecks  = @($LauncherTogglePanel.Children)

# -----------------------------------------
#  Load / save
# -----------------------------------------

function Read-AppSettings {

    $settings = Get-DefaultSettings
    if ($script:SettingsPath -and (Test-Path $script:SettingsPath)) {
        try {
            $saved = Get-Content -Raw $script:SettingsPath | ConvertFrom-Json
            foreach ($key in @($settings.Keys)) {
                if ($saved.PSObject.Properties.Name -contains $key) { $settings[$key] = $saved.$key }
            }
            $settings.HiddenLaunchers = @($settings.HiddenLaunchers | Where-Object { $_ })

            # Saved colours come back as an object - turn them into a simple key -> colour table
            $overrides = @{}
            if ($saved.ColorOverrides) {
                foreach ($prop in $saved.ColorOverrides.PSObject.Properties) {
                    $hex = ConvertTo-HexColour $prop.Value
                    if ($hex) { $overrides[$prop.Name] = $hex }
                }
            }
            $settings.ColorOverrides = $overrides
        } catch { }   # unreadable file: just use the defaults
    }
    $settings

}

function Save-AppSettings {
    if (-not $script:SettingsPath) { return }     # nobody signed in
    try { $script:Settings | ConvertTo-Json | Set-Content -Path $script:SettingsPath -Encoding UTF8 } catch { }
}

# -----------------------------------------
#  Apply each setting to the window
# -----------------------------------------

function Set-ThemeBrush($Key, $Hex) {
    $colour = [System.Windows.Media.Color][System.Windows.Media.ColorConverter]::ConvertFromString($Hex)
    $brush = [System.Windows.Media.SolidColorBrush]::new($colour)   # ::new gives a plain WPF object (New-Object would wrap it)
    $brush.Freeze()
    $Window.Resources[$Key] = [System.Windows.Media.Brush]$brush    # every {DynamicResource Key} updates straight away
}

# "#1e293b", "1E293B", "#FF1E293B" -> "#1E293B"  (or $null if it isn't a colour)
function ConvertTo-HexColour($Text) {
    if (-not $Text) { return $null }
    $t = ([string]$Text).Trim().TrimStart('#')
    if ($t -match '^[0-9A-Fa-f]{8}$') { $t = $t.Substring(2) }     # drop alpha
    if ($t -match '^[0-9A-Fa-f]{3}$') { $t = -join ($t.ToCharArray() | ForEach-Object { "$_$_" }) }   # #abc -> #aabbcc
    if ($t -match '^[0-9A-Fa-f]{6}$') { return "#" + $t.ToUpper() }
    return $null
}

# The colour a part would have from the theme alone (no custom colour)
function Get-ThemeColour($Key) {
    $theme = $Themes[$script:Settings.Theme]
    if (-not $theme) { $theme = $Themes.Dark }
    switch ($Key) {
        "AccentBrush"   { $hex = $AccentColors[$script:Settings.Accent]; if ($hex) { return $hex } else { return $AccentColors.Blue } }
        "GreetingBrush" { return Get-ShownColour "AccentBrush" }    # the Welcome name follows the accent unless you change it
    }
    if ($theme[$Key]) { return $theme[$Key] }
    return $CommonColours[$Key]
}

# The colour actually shown: your custom colour if you set one, otherwise the theme's
function Get-ShownColour($Key) {
    $custom = $script:Settings.ColorOverrides[$Key]
    if ($custom) { return $custom }
    return Get-ThemeColour $Key
}

# Apply every colour (theme + accent + your custom colours) to the window
function Set-AllColours {
    foreach ($item in $ColourItems) { Set-ThemeBrush $item.Key (Get-ShownColour $item.Key) }
    if ($ColourRowControls) { Update-ColourRows }
}

# Kept so other code can call these by name
function Set-AppTheme  { Set-AllColours }
function Set-AppAccent { Set-AllColours }

function Set-AppWindowSize {
    if ($script:Settings.WindowSize -eq "Maximized") {
        $Window.WindowState = "Maximized"
        return
    }
    $size = $WindowSizes[$script:Settings.WindowSize]
    if (-not $size) { $size = $WindowSizes.Medium }
    $Window.WindowState = "Normal"
    $Window.Width = $size[0]
    $Window.Height = $size[1]
}

function Set-AppTiles {
    $size = $TileSizes[$script:Settings.TileSize]
    if (-not $size) { $size = $TileSizes.Medium }
    $Window.Resources["TileWidth"]  = [double]$size[0]
    $Window.Resources["TileHeight"] = [double]$size[1]
    $Window.Resources["TileNameVisibility"] =
        if ($script:Settings.ShowTileNames) { [System.Windows.Visibility]::Visible } else { [System.Windows.Visibility]::Collapsed }
}

# Hide the side buttons (and Default filter choices) of launchers that are switched off
function Set-AppLaunchers {

    $hidden = @($script:Settings.HiddenLaunchers)

    foreach ($b in $GamesFilterButtons) {
        $b.Visibility = if ($hidden -contains $b.Tag) { "Collapsed" } else { "Visible" }
    }
    foreach ($item in $DefaultFilterSelector.Items) {
        $item.Visibility = if ($hidden -contains $item.Tag) { "Collapsed" } else { "Visible" }
    }

    # If the selected side button was just hidden, go back to All Games
    if ($hidden -contains $script:GamesFilter) { Select-GamesFilter "All" }

    if ($GamesList.ItemsSource) { Update-FilterCounts; Update-GamesFilter }

}

# Click a side button in code
function Select-GamesFilter($Tag) {
    if (@($script:Settings.HiddenLaunchers) -contains $Tag) { $Tag = "All" }
    $button = $GamesFilterButtons | Where-Object { $_.Tag -eq $Tag } | Select-Object -First 1
    if ($button) { $button.IsChecked = $true }
}

function Set-AllSettings {
    Set-AllColours
    Set-AppWindowSize
    Set-AppTiles
    Set-AppLaunchers
}

# -----------------------------------------
#  Keep the Settings page controls showing the current settings
# -----------------------------------------

function Select-ComboTag($Combo, $Tag) {
    $item = $Combo.Items | Where-Object { $_.Tag -eq $Tag } | Select-Object -First 1
    if ($item) { $Combo.SelectedItem = $item } else { $Combo.SelectedIndex = 0 }
}

function Get-ComboTag($Combo) {
    if ($Combo.SelectedItem) { $Combo.SelectedItem.Tag } else { $null }
}

$script:SyncingSettings = $false

function Update-SettingsControls {

    $script:SyncingSettings = $true   # stop the change handlers from firing while we fill things in
    try {
        Select-ComboTag $ThemeSelector $script:Settings.Theme
        # (no swatch is ticked when you've picked your own accent colour in Colours)
        $customAccent = [bool]$script:Settings.ColorOverrides["AccentBrush"]
        foreach ($b in $AccentButtons) { $b.IsChecked = (-not $customAccent -and $b.Tag -eq $script:Settings.Accent) }
        Select-ComboTag $WindowSizeSelector $script:Settings.WindowSize
        Select-ComboTag $TileSizeSelector $script:Settings.TileSize
        $ShowTileNamesCheck.IsChecked = [bool]$script:Settings.ShowTileNames
        Select-ComboTag $AfterLaunchSelector $script:Settings.AfterLaunch
        Select-ComboTag $StartPageSelector $script:Settings.StartPage
        foreach ($c in $LauncherChecks) { $c.IsChecked = -not (@($script:Settings.HiddenLaunchers) -contains $c.Tag) }
        Select-ComboTag $DefaultFilterSelector $script:Settings.DefaultFilter
    } finally {
        $script:SyncingSettings = $false
    }

}

# -----------------------------------------
#  Settings > Colours: one row per colour (label, swatch, hex box, reset)
# -----------------------------------------

Add-Type -AssemblyName System.Windows.Forms, System.Drawing

$ColorRowsPanel    = $Window.FindName("ColorRowsPanel")
$ResetColorsButton = $Window.FindName("ResetColorsButton")
$ColourRowControls = @{}               # key -> @{ Swatch; Hex; Reset }
$script:PickerCustomColours = $null    # remembers the colour picker's custom colours between uses

function New-ColourRow($Item) {

    $row = New-Object System.Windows.Controls.StackPanel
    $row.Style = $Window.Resources["SettingRow"]

    $label = New-Object System.Windows.Controls.TextBlock
    $label.Text = $Item.Label
    $label.Style = $Window.Resources["SettingLabel"]
    $null = $row.Children.Add($label)

    $swatch = New-Object System.Windows.Controls.Button
    $swatch.Style = $Window.Resources["SwatchButtonStyle"]
    $swatch.Tag = $Item.Key
    $swatch.Add_Click({ param($sender) Select-ColourWithPicker $sender.Tag })
    $null = $row.Children.Add($swatch)

    $hex = New-Object System.Windows.Controls.TextBox
    $hex.Width = 100
    $hex.Height = 28
    $hex.Margin = "10,0,0,0"
    $hex.MaxLength = 9
    $hex.Tag = $Item.Key
    $hex.FontFamily = "Consolas"
    $hex.Add_KeyDown({ param($sender, $e) if ($e.Key -eq "Return") { Set-ColourFromHexBox $sender } })
    $hex.Add_LostFocus({ param($sender) Set-ColourFromHexBox $sender })
    $null = $row.Children.Add($hex)

    $reset = New-Object System.Windows.Controls.Button
    $reset.Style = $Window.Resources["FlatButton"]
    $reset.Tag = $Item.Key
    $reset.Margin = "8,0,0,0"
    $reset.ToolTip = "Put this back to the theme's colour"
    $resetText = New-Object System.Windows.Controls.TextBlock
    $resetText.Text = "Reset"
    $resetText.FontSize = 12
    $resetText.TextDecorations = [System.Windows.TextDecorations]::Underline
    $resetText.SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty, "MutedTextBrush")
    $reset.Content = $resetText
    $reset.Add_Click({ param($sender) Set-CustomColour $sender.Tag $null })
    $null = $row.Children.Add($reset)

    $ColourRowControls[$Item.Key] = @{ Swatch = $swatch; Hex = $hex; Reset = $reset }
    $row

}

# Show each row's current colour; "Reset" only appears on colours you've changed
function Update-ColourRows {
    foreach ($item in $ColourItems) {
        $c = $ColourRowControls[$item.Key]
        if (-not $c) { continue }
        $hex = Get-ShownColour $item.Key
        $c.Swatch.Background = [System.Windows.Media.SolidColorBrush]::new([System.Windows.Media.Color][System.Windows.Media.ColorConverter]::ConvertFromString($hex))
        if (-not $c.Hex.IsKeyboardFocused) { $c.Hex.Text = $hex }
        $c.Reset.Visibility = if ($script:Settings.ColorOverrides[$item.Key]) { "Visible" } else { "Hidden" }
    }
}

# Set (or with $null, remove) your own colour for one part, then apply and save
function Set-CustomColour($Key, $Hex) {
    if ($Hex -and $Hex -ne (Get-ThemeColour $Key)) { $script:Settings.ColorOverrides[$Key] = $Hex }
    else { $script:Settings.ColorOverrides.Remove($Key) }      # same as the theme = nothing custom
    Set-AllColours
    if ($Key -eq "AccentBrush") { Update-SettingsControls }  # untick/retick the accent swatches
    Save-AppSettings
}

function Set-ColourFromHexBox($Box) {
    $hex = ConvertTo-HexColour $Box.Text
    if ($hex) {
        if ($hex -ne (Get-ShownColour $Box.Tag)) { Set-CustomColour $Box.Tag $hex }
        $Box.Text = $hex
    } else {
        $Box.Text = Get-ShownColour $Box.Tag    # not a colour: put the old value back
    }
}

# Windows colour picker
function Select-ColourWithPicker($Key) {
    $current = [System.Drawing.ColorTranslator]::FromHtml((Get-ShownColour $Key))
    $dialog = New-Object System.Windows.Forms.ColorDialog
    $dialog.FullOpen = $true
    $dialog.Color = $current
    if ($script:PickerCustomColours) { $dialog.CustomColors = $script:PickerCustomColours }
    if ($dialog.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
        $c = $dialog.Color
        Set-CustomColour $Key ("#{0:X2}{1:X2}{2:X2}" -f $c.R, $c.G, $c.B)
    }
    $script:PickerCustomColours = $dialog.CustomColors
    $dialog.Dispose()
}

foreach ($item in $ColourItems) { $null = $ColorRowsPanel.Children.Add((New-ColourRow $item)) }

$ResetColorsButton.Add_Click({
    $script:Settings.ColorOverrides = @{}
    Set-AllColours
    Update-SettingsControls
    Save-AppSettings
})

# -----------------------------------------
#  React to changes on the Settings page (apply + save immediately)
# -----------------------------------------

$ThemeSelector.Add_SelectionChanged({
    if ($script:SyncingSettings) { return }
    $script:Settings.Theme = Get-ComboTag $ThemeSelector
    Set-AllColours; Save-AppSettings
})

foreach ($b in $AccentButtons) {
    $b.Add_Checked({
        param($sender)
        if ($script:SyncingSettings) { return }
        $script:Settings.Accent = $sender.Tag
        $script:Settings.ColorOverrides.Remove("AccentBrush")   # a swatch replaces any custom accent colour
        Set-AllColours; Save-AppSettings
    })
}

$WindowSizeSelector.Add_SelectionChanged({
    if ($script:SyncingSettings) { return }
    $script:Settings.WindowSize = Get-ComboTag $WindowSizeSelector
    Set-AppWindowSize; Save-AppSettings
})

$TileSizeSelector.Add_SelectionChanged({
    if ($script:SyncingSettings) { return }
    $script:Settings.TileSize = Get-ComboTag $TileSizeSelector
    Set-AppTiles; Save-AppSettings
})

$ShowTileNamesCheck.Add_Click({
    $script:Settings.ShowTileNames = [bool]$ShowTileNamesCheck.IsChecked
    Set-AppTiles; Save-AppSettings
})

$AfterLaunchSelector.Add_SelectionChanged({
    if ($script:SyncingSettings) { return }
    $script:Settings.AfterLaunch = Get-ComboTag $AfterLaunchSelector
    Save-AppSettings
})

$StartPageSelector.Add_SelectionChanged({
    if ($script:SyncingSettings) { return }
    $script:Settings.StartPage = Get-ComboTag $StartPageSelector
    Save-AppSettings
})

foreach ($c in $LauncherChecks) {
    $c.Add_Click({
        $script:Settings.HiddenLaunchers = @($LauncherChecks | Where-Object { -not $_.IsChecked } | ForEach-Object { $_.Tag })
        Set-AppLaunchers; Save-AppSettings
    })
}

$DefaultFilterSelector.Add_SelectionChanged({
    if ($script:SyncingSettings) { return }
    $script:Settings.DefaultFilter = Get-ComboTag $DefaultFilterSelector
    Select-GamesFilter $script:Settings.DefaultFilter
    Save-AppSettings
})

$SettingsResetButton.Add_Click({
    $script:Settings = Get-DefaultSettings
    Set-AllSettings
    Update-SettingsControls
    Save-AppSettings
})

# -----------------------------------------
#  Startup / signing in
# -----------------------------------------

# Load the signed-in profile's settings, apply them and go to its start page
function Enter-AppSettings {

    $script:Settings = Read-AppSettings
    Set-AllSettings
    Update-SettingsControls
    Select-GamesFilter $script:Settings.DefaultFilter

    switch ($script:Settings.StartPage) {
        "Games"     { Open-GamesPage }
        "Favorites" { Select-GamesFilter "Favorites"; Open-GamesPage }
        default     { Show-Page $HomePage }
    }

}

# Until someone signs in, use the defaults (the sign-in screen uses the default theme)
$script:Settings = Get-DefaultSettings
Set-AllSettings
Update-SettingsControls

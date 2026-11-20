# =========================================
#  PROFILES
#  Each person gets a profile with their own favorites and settings,
#  optionally protected by a password.
#
#  Files:
#    Profiles\profiles.json        list of profiles (name, colour, password hash)
#    Profiles\<id>\Favorites.json  that profile's favorites
#    Profiles\<id>\Settings.json   that profile's settings
#    Profiles\session.json         who is signed in, so the app reopens signed in
#
#  Passwords are never stored. Only a salted PBKDF2-SHA256 hash is kept,
#  which can check a password but can't be turned back into it.
#  Note: this is a lock on the app, not encryption - anyone with access
#  to this Windows account can still open the files above directly.
#
#  Dot-sourced by Main.ps1 last; it shows the sign-in screen.
# =========================================

$ProfilesFolder = Join-Path $ScriptDirectory "Profiles"
$ProfilesIndex  = Join-Path $ProfilesFolder "profiles.json"
$AvatarColors   = "#2563EB", "#7C3AED", "#DB2777", "#DC2626", "#EA580C", "#16A34A", "#0D9488"
$PasswordIterations = 200000

# Sign-in screen controls
$LoginTitle              = $Window.FindName("LoginTitle")
$ProfileCardsPanel       = $Window.FindName("ProfileCardsPanel")
$LoginPasswordPanel      = $Window.FindName("LoginPasswordPanel")
$LoginPasswordLabel      = $Window.FindName("LoginPasswordLabel")
$LoginPasswordBox        = $Window.FindName("LoginPasswordBox")
$LoginErrorText          = $Window.FindName("LoginErrorText")
$LoginSignInButton       = $Window.FindName("LoginSignInButton")
$LoginBackButton         = $Window.FindName("LoginBackButton")
$CreateProfilePanel      = $Window.FindName("CreateProfilePanel")
$NewProfileNameBox       = $Window.FindName("NewProfileNameBox")
$NewProfilePasswordBox   = $Window.FindName("NewProfilePasswordBox")
$NewProfileConfirmBox    = $Window.FindName("NewProfileConfirmBox")
$CreateProfileError      = $Window.FindName("CreateProfileError")
$CreateProfileButton     = $Window.FindName("CreateProfileButton")
$CreateProfileCancelButton = $Window.FindName("CreateProfileCancelButton")

# Settings > Profile controls
$SettingsProfileName         = $Window.FindName("SettingsProfileName")
$SettingsSwitchProfileButton = $Window.FindName("SettingsSwitchProfileButton")
$CurrentPasswordRow          = $Window.FindName("CurrentPasswordRow")
$CurrentPasswordBox          = $Window.FindName("CurrentPasswordBox")
$NewPasswordBox              = $Window.FindName("NewPasswordBox")
$ConfirmPasswordBox          = $Window.FindName("ConfirmPasswordBox")
$SavePasswordButton          = $Window.FindName("SavePasswordButton")
$PasswordStatusText          = $Window.FindName("PasswordStatusText")
$DeleteProfileButton         = $Window.FindName("DeleteProfileButton")

$script:CurrentProfile = $null
$script:PendingProfile = $null    # profile waiting for its password

# -----------------------------------------
#  Storage
# -----------------------------------------

function Read-Profiles {
    if (-not (Test-Path $ProfilesIndex)) { return }
    try {
        $saved = Get-Content -Raw $ProfilesIndex | ConvertFrom-Json
        foreach ($p in $saved) {
            if (-not $p.Id -or -not $p.Name) { continue }
            # make sure every profile has all the fields
            foreach ($field in "Color", "Salt", "Hash", "Iterations") {
                if (-not ($p.PSObject.Properties.Name -contains $field)) { $p | Add-Member -NotePropertyName $field -NotePropertyValue $null }
            }
            $p
        }
    } catch { }
}

function Save-Profiles {
    $null = New-Item -ItemType Directory -Force $ProfilesFolder
    ConvertTo-Json -InputObject @($script:Profiles) -Depth 3 | Set-Content -Path $ProfilesIndex -Encoding UTF8
}

function Get-ProfileFolder($Profile) { Join-Path $ProfilesFolder $Profile.Id }

# Remember who is signed in (cleared when they switch profile or delete it).
# Closing the app keeps it, so the next start goes straight into that profile.
$SessionPath = Join-Path $ProfilesFolder "session.json"

function Save-Session($Profile) {
    try {
        $null = New-Item -ItemType Directory -Force $ProfilesFolder
        @{ ProfileId = $Profile.Id } | ConvertTo-Json | Set-Content -Path $SessionPath -Encoding UTF8
    } catch { }
}

function Clear-Session {
    if (Test-Path $SessionPath) { Remove-Item $SessionPath -Force -ErrorAction SilentlyContinue }
}

# The profile that was signed in when the app last closed (or $null)
function Get-SessionProfile {
    if (-not (Test-Path $SessionPath)) { return $null }
    try {
        $id = (Get-Content -Raw $SessionPath | ConvertFrom-Json).ProfileId
        $script:Profiles | Where-Object { $_.Id -eq $id } | Select-Object -First 1
    } catch { $null }
}

$script:Profiles = New-Object System.Collections.ArrayList
foreach ($p in Read-Profiles) { $null = $script:Profiles.Add($p) }

# -----------------------------------------
#  Passwords (salted PBKDF2-SHA256)
# -----------------------------------------

function Get-PasswordHash([string]$Password, [byte[]]$Salt, [int]$Iterations) {
    $kdf = [System.Security.Cryptography.Rfc2898DeriveBytes]::new($Password, $Salt, $Iterations, [System.Security.Cryptography.HashAlgorithmName]::SHA256)
    try { $kdf.GetBytes(32) } finally { $kdf.Dispose() }
}

# Store a new password on a profile (or remove it when $Password is empty)
function Set-ProfilePassword($Profile, [string]$Password) {
    if (-not $Password) {
        $Profile.Salt = $null; $Profile.Hash = $null; $Profile.Iterations = $null
        return
    }
    $salt = New-Object byte[] 16
    $rng = [System.Security.Cryptography.RandomNumberGenerator]::Create()
    try { $rng.GetBytes($salt) } finally { $rng.Dispose() }
    $Profile.Salt       = [Convert]::ToBase64String($salt)
    $Profile.Hash       = [Convert]::ToBase64String((Get-PasswordHash $Password $salt $PasswordIterations))
    $Profile.Iterations = $PasswordIterations
}

function Test-ProfilePassword($Profile, [string]$Password) {
    if (-not $Profile.Hash) { return $true }      # no password on this profile
    try {
        $expected = [Convert]::FromBase64String($Profile.Hash)
        $actual = Get-PasswordHash $Password ([Convert]::FromBase64String($Profile.Salt)) ([int]$Profile.Iterations)
        # compare every byte (takes the same time whether or not it matches)
        $diff = $expected.Length -bxor $actual.Length
        for ($i = 0; $i -lt [Math]::Min($expected.Length, $actual.Length); $i++) { $diff = $diff -bor ($expected[$i] -bxor $actual[$i]) }
        return ($diff -eq 0)
    } catch { return $false }
}

# -----------------------------------------
#  Sign-in screen
# -----------------------------------------

function New-Brush($Hex) {
    [System.Windows.Media.SolidColorBrush]::new([System.Windows.Media.Color][System.Windows.Media.ColorConverter]::ConvertFromString($Hex))
}

# Round coloured circle with a letter in it
function New-Avatar($Letter, $Colour, $Size) {
    $circle = New-Object System.Windows.Controls.Border
    $circle.Width = $Size; $circle.Height = $Size
    $circle.CornerRadius = New-Object System.Windows.CornerRadius ($Size / 2)
    $circle.Background = New-Brush $Colour
    $circle.HorizontalAlignment = "Center"
    $text = New-Object System.Windows.Controls.TextBlock
    $text.Text = $Letter
    $text.Foreground = [System.Windows.Media.Brushes]::White
    $text.FontSize = [Math]::Round($Size * 0.42)
    $text.FontWeight = "Bold"
    $text.HorizontalAlignment = "Center"
    $text.VerticalAlignment = "Center"
    $circle.Child = $text
    $circle
}

function Get-Initial($Name) { if ($Name) { $Name.Substring(0, 1).ToUpper() } else { "?" } }

# One card on the sign-in screen. Tag = profile Id, or "new" for the Add profile card
function New-ProfileCard($Name, $Letter, $Colour, $Locked, $Tag) {

    $card = New-Object System.Windows.Controls.Button
    $card.Style = $Window.Resources["ProfileCardStyle"]
    $card.Tag = $Tag

    $stack = New-Object System.Windows.Controls.StackPanel
    $null = $stack.Children.Add((New-Avatar $Letter $Colour 80))

    $label = New-Object System.Windows.Controls.TextBlock
    $label.Text = $Name
    $label.FontSize = 24
    $label.HorizontalAlignment = "Center"
    $label.TextTrimming = "CharacterEllipsis"
    $label.MaxWidth = 125
    $label.Margin = "0,8,0,0"
    $label.SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty, "TextBrush")
    $label.SetResourceReference([System.Windows.Controls.TextBlock]::FontFamilyProperty, "WelcomeFont")   # custom font from the Fonts folder
    $null = $stack.Children.Add($label)

    if ($Locked) {
        $lock = New-Object System.Windows.Controls.TextBlock
        $lock.Text = [char]::ConvertFromUtf32(0x1F512) + " Password"    # padlock
        $lock.FontSize = 11
        $lock.HorizontalAlignment = "Center"
        $lock.Margin = "0,4,0,0"
        $lock.SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty, "MutedTextBrush")
        $null = $stack.Children.Add($lock)
    }

    $card.Content = $stack
    $card.Add_Click({ param($sender) Select-ProfileCard $sender.Tag })
    $card

}

# Show the "Who's playing?" screen with a card per profile
function Show-ProfilePicker {

    $script:PendingProfile = $null
    $LoginPasswordPanel.Visibility = "Collapsed"
    $CreateProfilePanel.Visibility = "Collapsed"
    $ProfileCardsPanel.Visibility = "Visible"

    $ProfileCardsPanel.Children.Clear()
    foreach ($p in $script:Profiles) {
        $null = $ProfileCardsPanel.Children.Add((New-ProfileCard $p.Name (Get-Initial $p.Name) $p.Color ([bool]$p.Hash) $p.Id))
    }
    $null = $ProfileCardsPanel.Children.Add((New-ProfileCard "Add profile" "+" "#64748B" $false "new"))

    $LoginTitle.Text = if ($script:Profiles.Count -eq 0) { "Create your first profile" } else { "Who's playing?" }
    Show-Page $LoginPage

}

function Select-ProfileCard($Tag) {

    if ($Tag -eq "new") { Show-CreateProfile; return }

    $profile = $script:Profiles | Where-Object { $_.Id -eq $Tag } | Select-Object -First 1
    if (-not $profile) { return }

    if (-not $profile.Hash) { Enter-Profile $profile; return }

    # Ask for the password
    $script:PendingProfile = $profile
    $ProfileCardsPanel.Visibility = "Collapsed"
    $LoginPasswordPanel.Visibility = "Visible"
    $LoginTitle.Text = $profile.Name
    $LoginPasswordLabel.Text = "Enter the password for $($profile.Name)"
    $LoginPasswordBox.Clear()
    $LoginErrorText.Text = ""
    $null = $LoginPasswordBox.Focus()

}

function Submit-LoginPassword {

    $profile = $script:PendingProfile
    if (-not $profile) { return }
    if (Test-ProfilePassword $profile $LoginPasswordBox.Password) {
        $LoginPasswordBox.Clear()
        Enter-Profile $profile
    } else {
        $LoginPasswordBox.Clear()
        $LoginErrorText.Text = "That password isn't right. Try again."
        $null = $LoginPasswordBox.Focus()
    }

}

function Show-CreateProfile {

    $ProfileCardsPanel.Visibility = "Collapsed"
    $CreateProfilePanel.Visibility = "Visible"
    $LoginTitle.Text = "New profile"
    $NewProfileNameBox.Clear(); $NewProfilePasswordBox.Clear(); $NewProfileConfirmBox.Clear()
    $CreateProfileError.Text = ""
    $null = $NewProfileNameBox.Focus()

}

function New-Profile {

    $name = $NewProfileNameBox.Text.Trim()
    $password = $NewProfilePasswordBox.Password

    if (-not $name) { $CreateProfileError.Text = "Please enter a name."; return }
    if ($script:Profiles | Where-Object { $_.Name -eq $name }) { $CreateProfileError.Text = "There's already a profile called '$name'."; return }
    if ($password -ne $NewProfileConfirmBox.Password) { $CreateProfileError.Text = "The two passwords don't match."; return }

    $profile = [PSCustomObject]@{
        Id         = [guid]::NewGuid().ToString("N").Substring(0, 12)
        Name       = $name
        Color      = $AvatarColors[$script:Profiles.Count % $AvatarColors.Count]
        Salt       = $null
        Hash       = $null
        Iterations = $null
    }
    Set-ProfilePassword $profile $password

    $isFirst = ($script:Profiles.Count -eq 0)
    $null = $script:Profiles.Add($profile)
    Save-Profiles

    # The first profile takes over the favorites/settings saved before profiles existed
    $folder = Get-ProfileFolder $profile
    $null = New-Item -ItemType Directory -Force $folder
    if ($isFirst) {
        foreach ($file in "Favorites.json", "Settings.json") {
            $old = Join-Path $ScriptDirectory $file
            if (Test-Path $old) { Move-Item $old (Join-Path $folder $file) -Force }
        }
    }

    $NewProfilePasswordBox.Clear(); $NewProfileConfirmBox.Clear()
    Enter-Profile $profile

}

# -----------------------------------------
#  Signing in / out
# -----------------------------------------

function Enter-Profile($Profile) {

    $script:CurrentProfile = $Profile
    $script:PendingProfile = $null
    Save-Session $Profile               # stay signed in next time the app opens

    $folder = Get-ProfileFolder $Profile
    $null = New-Item -ItemType Directory -Force $folder
    $script:SettingsPath  = Join-Path $folder "Settings.json"
    $script:FavoritesPath = Join-Path $folder "Favorites.json"

    # This profile's favorites
    Read-Favorites
    $GamesSearchBox.Text = ""
    Update-FavoriteFlags

    Update-ProfileDisplay

    # This profile's settings (theme, tiles, ...) and start page
    Enter-AppSettings

}

# Corner badge + Settings > Profile section
function Update-ProfileDisplay {

    $p = $script:CurrentProfile
    if (-not $p) { return }

    $badge = New-Object System.Windows.Controls.StackPanel
    $badge.Orientation = "Horizontal"
    $null = $badge.Children.Add((New-Avatar (Get-Initial $p.Name) $p.Color 28))
    $name = New-Object System.Windows.Controls.TextBlock
    $name.Text = $p.Name
    $name.FontSize = 14
    $name.FontWeight = "Bold"
    $name.VerticalAlignment = "Center"
    $name.Margin = "8,0,4,0"
    $name.SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty, "TextBrush")
    $null = $badge.Children.Add($name)
    $ProfileBadge.Content = $badge

    $SettingsProfileName.Text = $p.Name
    $CurrentPasswordRow.Visibility = if ($p.Hash) { "Visible" } else { "Collapsed" }
    $SavePasswordButton.Content = if ($p.Hash) { "Change password" } else { "Set password" }
    $CurrentPasswordBox.Clear(); $NewPasswordBox.Clear(); $ConfirmPasswordBox.Clear()
    $PasswordStatusText.Text = ""

}

function Exit-Profile {

    Clear-Session                      # signed out on purpose: ask again next time
    $script:CurrentProfile = $null
    $script:SettingsPath = $null
    $script:FavoritesPath = $null
    Read-Favorites                     # clears the previous profile's favorites
    Show-ProfilePicker

}

# -----------------------------------------
#  Settings > Profile
# -----------------------------------------

function Show-PasswordStatus($Text, $IsError) {
    $PasswordStatusText.Text = $Text
    # follows Settings > Colours (error messages / Play button green for success)
    $key = if ($IsError) { "ErrorTextBrush" } else { "PlayButtonBrush" }
    $PasswordStatusText.SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty, $key)
}

function Save-ProfilePassword {

    $p = $script:CurrentProfile
    if (-not $p) { return }

    if ($p.Hash -and -not (Test-ProfilePassword $p $CurrentPasswordBox.Password)) {
        Show-PasswordStatus "Current password isn't right." $true
        $CurrentPasswordBox.Clear()
        return
    }
    if ($NewPasswordBox.Password -ne $ConfirmPasswordBox.Password) {
        Show-PasswordStatus "The new passwords don't match." $true
        return
    }
    if (-not $p.Hash -and -not $NewPasswordBox.Password) {
        Show-PasswordStatus "Type a new password first." $true
        return
    }

    $removing = -not $NewPasswordBox.Password
    Set-ProfilePassword $p $NewPasswordBox.Password
    Save-Profiles

    Update-ProfileDisplay
    if ($removing) { Show-PasswordStatus "Password removed." $false } else { Show-PasswordStatus "Password saved." $false }

}

# Yes/No question box
function Confirm-Action($Message, $Title) {
    [System.Windows.MessageBox]::Show($Message, $Title, "YesNo", "Warning") -eq "Yes"
}

function Remove-CurrentProfile {

    $p = $script:CurrentProfile
    if (-not $p) { return }

    $sure = Confirm-Action "Delete the profile '$($p.Name)'?`n`nIts favorites and settings will be deleted too. This can't be undone." "Delete profile"
    if (-not $sure) { return }

    $script:Profiles.Remove($p)
    Save-Profiles
    $folder = Get-ProfileFolder $p
    if (Test-Path $folder) { Remove-Item $folder -Recurse -Force }

    Exit-Profile

}

# -----------------------------------------
#  Wire up buttons
# -----------------------------------------

$LoginSignInButton.Add_Click({ Submit-LoginPassword })
$LoginPasswordBox.Add_KeyDown({ param($sender, $e) if ($e.Key -eq "Return") { Submit-LoginPassword } })
$LoginBackButton.Add_Click({ Show-ProfilePicker })

$CreateProfileButton.Add_Click({ New-Profile })
$NewProfileConfirmBox.Add_KeyDown({ param($sender, $e) if ($e.Key -eq "Return") { New-Profile } })
$CreateProfileCancelButton.Add_Click({ Show-ProfilePicker })

$ProfileBadge.Add_Click({ Exit-Profile })
$SettingsSwitchProfileButton.Add_Click({ Exit-Profile })
$SavePasswordButton.Add_Click({ Save-ProfilePassword })
$DeleteProfileButton.Add_Click({ Remove-CurrentProfile })

# "Switch profile" in the main menu, just above Quit
$SwitchProfileMenuItem = New-Object System.Windows.Controls.MenuItem
$SwitchProfileMenuItem.Header = "Switch profile"
$SwitchProfileMenuItem.Add_Click({ Exit-Profile })
$MainMenu.Items.Insert($MainMenu.Items.IndexOf($QuitMenuItem), $SwitchProfileMenuItem)

# Start signed in as whoever was signed in when the app closed; otherwise show the sign-in screen
$lastProfile = Get-SessionProfile
if ($lastProfile) { Enter-Profile $lastProfile } else { Show-ProfilePicker }

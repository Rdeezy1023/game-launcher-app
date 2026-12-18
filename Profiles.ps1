# =========================================
#  PROFILES
#  Each person gets a profile with their own favorites and settings,
#  optionally protected by a password.
#
#  Files (in the data folder, %LOCALAPPDATA%\TestInterface - never in the app folder,
#  so profiles stay on this PC for this Windows user):
#    Profiles\profiles.json        list of profiles (name, colour, password hash)
#    Profiles\<id>\Favorites.json  that profile's favorites
#    Profiles\<id>\PlayTime.json   that profile's tracked play time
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

$ProfilesFolder = Join-Path $DataFolder "Profiles"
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

# The profile's own picture (Profiles\<id>\avatar.png), or $null if it hasn't got one
function Get-AvatarPath($Profile) {
    if (-not $Profile) { return $null }
    $path = Join-Path (Get-ProfileFolder $Profile) "avatar.png"
    if (Test-Path -LiteralPath $path) { return $path }
    return $null
}

# Load a picture without keeping the file open (so it can be replaced), always fresh from disk
function Read-AvatarImage($Path, [int]$PixelSize) {
    $img = [System.Windows.Media.Imaging.BitmapImage]::new()
    $img.BeginInit()
    $img.UriSource = [Uri]::new($Path)
    $img.CacheOption = "OnLoad"
    $img.CreateOptions = "IgnoreImageCache"
    if ($PixelSize -gt 0) { $img.DecodePixelWidth = $PixelSize }
    $img.EndInit(); $img.Freeze()
    $img
}

# Round avatar: the profile's picture if it has one, otherwise a coloured circle with a letter
function New-Avatar($Letter, $Colour, $Size, $Picture) {
    $circle = New-Object System.Windows.Controls.Border
    $circle.Width = $Size; $circle.Height = $Size
    $circle.CornerRadius = New-Object System.Windows.CornerRadius ($Size / 2)
    $circle.HorizontalAlignment = "Center"
    if ($Picture) {
        try {
            $brush = [System.Windows.Media.ImageBrush]::new((Read-AvatarImage $Picture ([int]($Size * 2))))
            $brush.Stretch = "UniformToFill"
            $circle.Background = $brush
            return $circle
        } catch { }      # unreadable picture: fall back to the letter
    }
    $circle.Background = New-Brush $Colour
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
function New-ProfileCard($Name, $Letter, $Colour, $Locked, $Tag, $Picture) {

    $card = New-Object System.Windows.Controls.Button
    $card.Style = $Window.Resources["ProfileCardStyle"]
    $card.Tag = $Tag

    $stack = New-Object System.Windows.Controls.StackPanel
    $null = $stack.Children.Add((New-Avatar $Letter $Colour 80 $Picture))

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
        $null = $ProfileCardsPanel.Children.Add((New-ProfileCard $p.Name (Get-Initial $p.Name) $p.Color ([bool]$p.Hash) $p.Id (Get-AvatarPath $p)))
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

    $null = $script:Profiles.Add($profile)
    Save-Profiles
    $null = New-Item -ItemType Directory -Force (Get-ProfileFolder $profile)   # a new profile starts empty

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

    Save-PlayTime                          # the previous profile's play time, if switching

    $folder = Get-ProfileFolder $Profile
    $null = New-Item -ItemType Directory -Force $folder
    $script:SettingsPath  = Join-Path $folder "Settings.json"
    $script:FavoritesPath = Join-Path $folder "Favorites.json"
    $script:PlayTimePath  = Join-Path $folder "PlayTime.json"

    # This profile's favorites and play time
    Read-Favorites
    $GamesSearchBox.Text = ""
    Update-FavoriteFlags
    Read-PlayTime
    Update-AllPlayInfo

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
    $null = $badge.Children.Add((New-Avatar (Get-Initial $p.Name) $p.Color 28 (Get-AvatarPath $p)))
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
    Save-PlayTime
    $script:PlayTimePath = $null
    $script:PlayTime = @{}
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
    if (-not $p -or -not $script:ProfileEdit) { return }      # only through Edit profile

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
    if (-not $p -or -not $script:ProfileEdit) { return }      # only through Edit profile

    $sure = Confirm-Action "Delete the profile '$($p.Name)'?`n`nIts favorites, play time, picture and settings will be deleted too. This can't be undone." "Delete profile"
    if (-not $sure) { return }

    Stop-ProfileEdit                      # the profile is going: nothing left to save
    $script:Profiles.Remove($p)
    Save-Profiles
    $folder = Get-ProfileFolder $p
    if (Test-Path $folder) { Remove-Item $folder -Recurse -Force }

    Exit-Profile

}

# -----------------------------------------
#  Profile page: picture, stats, favourite games
# -----------------------------------------

foreach ($n in "ProfileAvatarHost", "ProfilePageName", "ProfilePageSummary", "ProfileChangePictureButton", "ProfileRemovePictureButton",
               "ProfileStatTotal", "ProfileStatGames", "ProfileStatSessions", "ProfileStatMonth", "ProfileStatTopGame", "ProfileStatTopLauncher",
               "ProfileTopGames", "ProfileAddFavoriteButton", "ProfileFavoritesEmpty", "ProfileFavoritesPanel",
               "ProfileBackButton", "ProfileSwitchButton", "ProfileSecuritySection", "ProfileScroller", "SettingsOpenProfileButton",
               "ProfilePickerOverlay", "ProfilePickerSearch", "ProfilePickerList", "ProfilePickerAddButton", "ProfilePickerCloseButton", "HomeProfileButton",
               "ProfileEditButton", "ProfileEditTools", "ProfileCancelEditButton", "ProfileNameEditPanel", "ProfileNameBox", "ProfileEditError",
               "ProfileBackground", "ProfileBackgroundTools", "ProfileChangeBackgroundButton", "ProfileRemoveBackgroundButton") {
    Set-Variable -Name $n -Value $Window.FindName($n)
}

# -----------------------------------------
#  Edit mode. The Profile page only shows things until you click Edit profile; changes
#  (name, picture, favourite games) are then collected here and only saved by Save changes.
#  Cancel - or leaving the page and saying so - throws them away.
#    Name     new name
#    Picture     $null = unchanged, "" = remove it, or the path of the new (not yet saved) picture
#    Background  the same, for the background photo across the top of the page
#    Add / Remove  favourite keys ("Source|Name") to add / take out
# -----------------------------------------
$script:ProfileEdit = $null

function Get-PendingPicturePath { Join-Path (Get-ProfileFolder $script:CurrentProfile) "avatar.pending.png" }
function Get-PendingBackgroundPath { Join-Path (Get-ProfileFolder $script:CurrentProfile) "background.pending.jpg" }

# The profile's background photo (Profiles\<id>\background.jpg), or $null
function Get-BackgroundPath($Profile) {
    if (-not $Profile) { return $null }
    $path = Join-Path (Get-ProfileFolder $Profile) "background.jpg"
    if (Test-Path -LiteralPath $path) { return $path }
    return $null
}

function Start-ProfileEdit {
    $script:ProfileEdit = @{
        Name       = $script:CurrentProfile.Name
        Picture    = $null
        Background = $null
        Add     = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
        Remove  = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
    }
    $ProfileNameBox.Text = $script:CurrentProfile.Name
    Update-ProfileDisplay                  # resets the password boxes for this profile
    Update-ProfilePage
    $ProfileScroller.ScrollToTop()
    $null = $ProfileNameBox.Focus()
}

function Test-ProfileEditChanged {
    $e = $script:ProfileEdit
    if (-not $e) { return $false }
    ($ProfileNameBox.Text.Trim() -ne $script:CurrentProfile.Name) -or ($null -ne $e.Picture) -or ($null -ne $e.Background) -or $e.Add.Count -or $e.Remove.Count
}

function Stop-ProfileEdit {
    if ($script:CurrentProfile) {
        foreach ($pending in (Get-PendingPicturePath), (Get-PendingBackgroundPath)) {
            if (Test-Path -LiteralPath $pending) { Remove-Item -LiteralPath $pending -Force -ErrorAction SilentlyContinue }
        }
    }
    $script:ProfileEdit = $null
    $CurrentPasswordBox.Clear(); $NewPasswordBox.Clear(); $ConfirmPasswordBox.Clear(); $PasswordStatusText.Text = ""
    $ProfilePickerOverlay.Visibility = "Collapsed"
    $ProfileEditError.Visibility = "Collapsed"
}

function Save-ProfileEdit {
    $e = $script:ProfileEdit
    $p = $script:CurrentProfile
    if (-not $e -or -not $p) { return }

    # Name: not empty, not taken by another profile
    $name = $ProfileNameBox.Text.Trim()
    if (-not $name) { Show-ProfileEditError "Please enter a name."; return }
    if ($script:Profiles | Where-Object { $_.Id -ne $p.Id -and $_.Name -eq $name }) { Show-ProfileEditError "There's already a profile called '$name'."; return }
    if ($name -ne $p.Name) { $p.Name = $name; Save-Profiles }

    # Picture
    $avatar = Join-Path (Get-ProfileFolder $p) "avatar.png"
    if ($e.Picture -eq "") { Remove-Item -LiteralPath $avatar -Force -ErrorAction SilentlyContinue }
    elseif ($e.Picture) { Move-Item -LiteralPath $e.Picture -Destination $avatar -Force }

    # Background photo
    $background = Join-Path (Get-ProfileFolder $p) "background.jpg"
    if ($e.Background -eq "") { Remove-Item -LiteralPath $background -Force -ErrorAction SilentlyContinue }
    elseif ($e.Background) { Move-Item -LiteralPath $e.Background -Destination $background -Force }

    # Favourite games
    foreach ($g in @($script:AllGames)) {
        $key = Get-FavoriteKey $g
        if (($e.Add.Contains($key) -and -not $g.IsFavorite) -or ($e.Remove.Contains($key) -and $g.IsFavorite)) { Switch-Favorite $g }
    }

    Stop-ProfileEdit
    Update-ProfileDisplay
    Update-ProfilePage
}

function Show-ProfileEditError($Text) {
    $ProfileEditError.Text = $Text
    $ProfileEditError.Visibility = "Visible"
}

# Leaving the Profile page while editing: ask before throwing changes away. Returns $false to stay.
function Confirm-LeaveProfileEdit {
    if (-not $script:ProfileEdit) { return $true }
    if ((Test-ProfileEditChanged) -and -not (Confirm-Action "You have unsaved profile changes. Leave without saving them?" "Edit profile")) { return $false }
    Stop-ProfileEdit
    return $true
}

# Is this game a favourite, counting the changes waiting to be saved?
function Test-ShownFavorite($Game) {
    $e = $script:ProfileEdit
    if (-not $e) { return $Game.IsFavorite }
    $key = Get-FavoriteKey $Game
    if ($e.Remove.Contains($key)) { return $false }
    $Game.IsFavorite -or $e.Add.Contains($key)
}

function Open-ProfilePage {
    if (-not $script:CurrentProfile) { return }
    if (-not $script:GamesLoaded) { Start-GamesScan "cache" }     # stats and favourites come from the game list
    if ($script:ProfileEdit) { Stop-ProfileEdit }                 # always opens in view mode
    $ProfilePickerOverlay.Visibility = "Collapsed"
    Update-ProfilePage
    Show-Page $ProfilePage
}

function Update-ProfilePage {
    $p = $script:CurrentProfile
    if (-not $p) { return }
    $e = $script:ProfileEdit
    $editing = [bool]$e

    # Edit mode on/off
    $ProfileEditButton.Content = if ($editing) { "Save changes" } else { "Edit profile" }
    $ProfileEditTools.Visibility = if ($editing) { "Visible" } else { "Collapsed" }
    $ProfileNameEditPanel.Visibility = if ($editing) { "Visible" } else { "Collapsed" }
    $ProfileAddFavoriteButton.Visibility = if ($editing) { "Visible" } else { "Collapsed" }
    $ProfileSecuritySection.Visibility = if ($editing) { "Visible" } else { "Collapsed" }
    $ProfileBackgroundTools.Visibility = if ($editing) { "Visible" } else { "Collapsed" }

    # Background photo (the new one while editing)
    $bg = Get-BackgroundPath $p
    if ($editing -and $null -ne $e.Background) { $bg = if ($e.Background) { $e.Background } else { $null } }
    $ProfileBackground.Source = $null
    $ProfileBackground.Visibility = "Collapsed"
    if ($bg) {
        try { $ProfileBackground.Source = Read-AvatarImage $bg 2560; $ProfileBackground.Visibility = "Visible" } catch { }
    }
    $ProfileRemoveBackgroundButton.Visibility = if ($bg) { "Visible" } else { "Collapsed" }
    # Name/summary shadow: opposite of the text colour (dark behind light text, light behind dark text)
    $text = $Window.Resources["TextBrush"].Color
    $shadow = if ((0.299 * $text.R + 0.587 * $text.G + 0.114 * $text.B) -gt 128) { [System.Windows.Media.Colors]::Black } else { [System.Windows.Media.Colors]::White }
    foreach ($tb in $ProfilePageName, $ProfilePageSummary) { if ($tb.Effect) { $tb.Effect.Color = $shadow } }
    if (-not $editing) { $ProfileEditError.Visibility = "Collapsed" }

    # Header (shows the new picture while editing)
    $picture = Get-AvatarPath $p
    if ($editing -and $null -ne $e.Picture) { $picture = if ($e.Picture) { $e.Picture } else { $null } }
    $ProfileAvatarHost.Content = New-Avatar (Get-Initial $p.Name) $p.Color 120 $picture
    $ProfilePageName.Text = $p.Name
    $ProfileRemovePictureButton.Visibility = if ($picture) { "Visible" } else { "Collapsed" }

    $games = @($script:AllGames)
    $installed = @($games | Where-Object { $_.IsInstalled }).Count
    $favourites = @($games | Where-Object { Test-ShownFavorite $_ })
    $ProfilePageSummary.Text = if ($games.Count) {
        "{0:N0} installed games  -  {1:N0} favourite{2}" -f $installed, $favourites.Count, $(if ($favourites.Count -ne 1) { "s" })
    } else { "Loading your games..." }

    # Stats (the same figures as the Stats page)
    $played = @($games | Where-Object { (Get-TotalPlay $_) -ge 60 })
    $total = 0.0; foreach ($g in $played) { $total += Get-TotalPlay $g }
    $sessions = 0
    foreach ($g in $games) {
        $r = $script:PlayTime[(Get-FavoriteKey $g)]
        $sessions += [Math]::Max($(if ($r) { $r.Sessions } else { 0 }), $g.HistorySessions + $g.HistoryLaunches)
    }
    $month = 0.0
    $from = (Get-Date).Date.AddDays(-29).ToString("yyyy-MM-dd")
    foreach ($g in $games) { $d = Get-GamePlayDays $g; foreach ($k in $d.Keys) { if ($k -ge $from) { $month += [double]$d[$k] } } }
    $top = @($played | Sort-Object @{ Expression = { Get-TotalPlay $_ }; Descending = $true } | Select-Object -First 5)
    $launcher = $played | Group-Object Source | ForEach-Object {
        $sum = 0.0; foreach ($g in $_.Group) { $sum += Get-TotalPlay $g }
        [PSCustomObject]@{ Source = $_.Name; Seconds = $sum }
    } | Sort-Object Seconds -Descending | Select-Object -First 1

    $ProfileStatTotal.Text    = if ($total -ge 60) { Format-PlayDuration $total } else { "None yet" }
    $ProfileStatGames.Text    = "{0:N0}" -f $played.Count
    $ProfileStatSessions.Text = if ($sessions -gt 0) { "{0:N0}" -f $sessions } else { "-" }
    $ProfileStatMonth.Text    = if ($month -ge 60) { Format-PlayDuration $month } else { "-" }
    $ProfileStatTopGame.Text  = if ($top) { $top[0].Name } else { "-" }
    $ProfileStatTopGame.ToolTip = if ($top) { $top[0].Name } else { $null }
    $ProfileStatTopLauncher.Text = if ($launcher) {
        $src = $launcher.Source
        switch ($src) { "Epic" { "Epic Games" } "EA" { "EA app" } "RSI" { "RSI Launcher" } "Battlestate" { "Battlestate Games" } "Rockstar" { "Rockstar Games" } default { $src } }
    } else { "-" }

    # Most played (top 5; click one to open its details)
    $ProfileTopGames.Children.Clear()
    $maxG = if ($top) { Get-TotalPlay $top[0] } else { 0 }
    $rank = 0
    foreach ($g in $top) {
        $rank++
        $open = { param($s) Open-GameDetails $s.Tag }
        $null = $ProfileTopGames.Children.Add((New-StatsRow "$rank.  $($g.Name)" (Get-TotalPlay $g) $maxG $g.Image $open $g))
    }

    Update-ProfileFavorites $favourites
}

# One favourite: its cover (click for details) with a small x to take it out of favourites
function New-FavoriteTile($Game) {
    $tile = New-Object System.Windows.Controls.Grid
    $tile.Width = 120; $tile.Height = 180; $tile.Margin = "0,0,12,12"; $tile.Cursor = "Hand"
    $tile.ToolTip = "$($Game.Name) - click for details"
    $tile.Tag = $Game

    $back = New-Object System.Windows.Controls.Border
    $back.CornerRadius = 6
    $back.SetResourceReference([System.Windows.Controls.Border]::BackgroundProperty, "TilePlaceholderBrush")
    if ($Game.Image) {
        $brush = [System.Windows.Media.ImageBrush]::new($Game.Image); $brush.Stretch = "UniformToFill"
        $back.Background = $brush
        if (-not $Game.IsInstalled) { $back.Opacity = 0.55 }      # faded like on the Games page
    } else {
        $name = New-Object System.Windows.Controls.TextBlock
        $name.Text = $Game.Name; $name.TextWrapping = "Wrap"; $name.TextAlignment = "Center"
        $name.VerticalAlignment = "Center"; $name.Margin = "8"; $name.FontWeight = "Bold"
        $name.SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty, "TextBrush")
        $back.Child = $name
    }
    $null = $tile.Children.Add($back)

    # The x only appears in edit mode, and only marks it for removal (saved by Save changes)
    if ($script:ProfileEdit) {
        $remove = New-Object System.Windows.Controls.Button
        $remove.Content = [char]0x2715       # x
        $remove.Width = 26; $remove.Height = 26; $remove.Padding = "0"; $remove.FontSize = 12
        $remove.HorizontalAlignment = "Right"; $remove.VerticalAlignment = "Top"; $remove.Margin = "0,6,6,0"
        $remove.ToolTip = "Remove from favourites"
        $remove.SetResourceReference([System.Windows.Controls.Control]::BackgroundProperty, "DangerButtonBrush")
        $remove.SetResourceReference([System.Windows.Controls.Control]::ForegroundProperty, "ButtonTextBrush")
        $remove.Tag = $Game
        $remove.Add_Click({
            param($s, $e)
            $e.Handled = $true
            $key = Get-FavoriteKey $s.Tag
            if (-not $script:ProfileEdit.Add.Remove($key)) { $null = $script:ProfileEdit.Remove.Add($key) }
            Update-ProfilePage
        })
        $null = $tile.Children.Add($remove)
    }

    # Clicking the cover opens the game's details (not while editing - that would leave the page)
    if (-not $script:ProfileEdit) {
        $tile.Add_MouseLeftButtonUp({ param($s, $e) Open-GameDetails $s.Tag })
    } else { $tile.Cursor = "Arrow"; $tile.ToolTip = $Game.Name }
    $tile
}

function Update-ProfileFavorites($Favourites) {
    $ProfileFavoritesPanel.Children.Clear()
    foreach ($g in @($Favourites) | Sort-Object Name) { if ($g) { $null = $ProfileFavoritesPanel.Children.Add((New-FavoriteTile $g)) } }
    $ProfileFavoritesEmpty.Visibility = if ($ProfileFavoritesPanel.Children.Count) { "Collapsed" } else { "Visible" }
}

# Choose a picture for the profile: cropped to a square from its middle and made 256 x 256.
# While editing it's kept as avatar.pending.png; Save changes makes it the profile's picture
# (avatar.png). The original file isn't touched.
function Set-ProfilePicture {
    $p = $script:CurrentProfile
    if (-not $p -or -not $script:ProfileEdit) { return }
    $dialog = New-Object Microsoft.Win32.OpenFileDialog
    $dialog.Title = "Choose a profile picture"
    $dialog.Filter = "Pictures (*.jpg, *.png, *.bmp, *.gif)|*.jpg;*.jpeg;*.png;*.bmp;*.gif|All files (*.*)|*.*"
    if (-not $dialog.ShowDialog($Window)) { return }
    try {
        $src = [System.Windows.Media.Imaging.BitmapImage]::new()
        $src.BeginInit(); $src.UriSource = [Uri]::new($dialog.FileName); $src.CacheOption = "OnLoad"; $src.EndInit()
        $side = [Math]::Min($src.PixelWidth, $src.PixelHeight)
        $square = [System.Windows.Media.Imaging.CroppedBitmap]::new($src, [System.Windows.Int32Rect]::new([int](($src.PixelWidth - $side) / 2), [int](($src.PixelHeight - $side) / 2), $side, $side))
        $scale = 256.0 / $side
        $small = [System.Windows.Media.Imaging.TransformedBitmap]::new($square, [System.Windows.Media.ScaleTransform]::new($scale, $scale))
        $enc = [System.Windows.Media.Imaging.PngBitmapEncoder]::new()
        $enc.Frames.Add([System.Windows.Media.Imaging.BitmapFrame]::Create($small))
        $folder = Get-ProfileFolder $p
        $null = New-Item -ItemType Directory -Force $folder
        $pending = Get-PendingPicturePath
        $fs = [IO.File]::Create($pending); try { $enc.Save($fs) } finally { $fs.Dispose() }
        $script:ProfileEdit.Picture = $pending
    } catch {
        [System.Windows.MessageBox]::Show("That picture couldn't be used:`n$($_.Exception.Message)", "Profile picture") | Out-Null
        return
    }
    Update-ProfilePage
}

# Choose a background photo. The whole photo is kept (the page shows as much as fits, centred);
# a large one is made smaller (at most 2560 x 1600). Kept as background.pending.jpg until
# Save changes (then background.jpg).
function Set-ProfileBackground {
    $p = $script:CurrentProfile
    if (-not $p -or -not $script:ProfileEdit) { return }
    $dialog = New-Object Microsoft.Win32.OpenFileDialog
    $dialog.Title = "Choose a background photo"
    $dialog.Filter = "Pictures (*.jpg, *.png, *.bmp, *.gif)|*.jpg;*.jpeg;*.png;*.bmp;*.gif|All files (*.*)|*.*"
    if (-not $dialog.ShowDialog($Window)) { return }
    try {
        $src = [System.Windows.Media.Imaging.BitmapImage]::new()
        $src.BeginInit(); $src.UriSource = [Uri]::new($dialog.FileName); $src.CacheOption = "OnLoad"; $src.EndInit()
        $final = $src
        $scale = [Math]::Min(1.0, [Math]::Min(2560.0 / $src.PixelWidth, 1600.0 / $src.PixelHeight))
        if ($scale -lt 1) { $final = [System.Windows.Media.Imaging.TransformedBitmap]::new($src, [System.Windows.Media.ScaleTransform]::new($scale, $scale)) }
        $enc = [System.Windows.Media.Imaging.JpegBitmapEncoder]::new(); $enc.QualityLevel = 90
        $enc.Frames.Add([System.Windows.Media.Imaging.BitmapFrame]::Create($final))
        $null = New-Item -ItemType Directory -Force (Get-ProfileFolder $p)
        $pending = Get-PendingBackgroundPath
        $fs = [IO.File]::Create($pending); try { $enc.Save($fs) } finally { $fs.Dispose() }
        $script:ProfileEdit.Background = $pending
    } catch {
        [System.Windows.MessageBox]::Show("That photo couldn't be used:`n$($_.Exception.Message)", "Background photo") | Out-Null
        return
    }
    Update-ProfilePage
}

# Marks the background for removal (saved by Save changes)
function Remove-ProfileBackground {
    if (-not $script:ProfileEdit) { return }
    $pending = Get-PendingBackgroundPath
    if (Test-Path -LiteralPath $pending) { Remove-Item -LiteralPath $pending -Force -ErrorAction SilentlyContinue }
    $script:ProfileEdit.Background = if (Get-BackgroundPath $script:CurrentProfile) { "" } else { $null }
    Update-ProfilePage
}

# Marks the picture for removal (saved by Save changes; you get the coloured letter back)
function Remove-ProfilePicture {
    if (-not $script:ProfileEdit) { return }
    $pending = Get-PendingPicturePath
    if (Test-Path -LiteralPath $pending) { Remove-Item -LiteralPath $pending -Force -ErrorAction SilentlyContinue }
    $script:ProfileEdit.Picture = if (Get-AvatarPath $script:CurrentProfile) { "" } else { $null }
    Update-ProfilePage
}

# "Add a favourite" picker: every game that isn't a favourite yet, searchable
function Show-FavoritePicker {
    $ProfilePickerSearch.Text = ""
    Update-FavoritePicker
    $ProfilePickerOverlay.Visibility = "Visible"
    $null = $ProfilePickerSearch.Focus()
}

function Update-FavoritePicker {
    $text = $ProfilePickerSearch.Text.Trim()
    $list = New-Object 'System.Collections.Generic.List[GameEntry]'
    foreach ($g in $script:AllGames | Where-Object { -not (Test-ShownFavorite $_) -and (-not $text -or $_.Name -like "*$text*") } | Sort-Object @{ Expression = { -not $_.IsInstalled } }, Name) {
        $list.Add($g)
    }
    $ProfilePickerList.ItemsSource = $list
}

# Adds the picked game to the favourites waiting to be saved
function Add-PickedFavorite {
    $g = $ProfilePickerList.SelectedItem
    if (-not $g -or -not $script:ProfileEdit) { return }
    $key = Get-FavoriteKey $g
    if (-not $script:ProfileEdit.Remove.Remove($key)) { $null = $script:ProfileEdit.Add.Add($key) }
    Update-ProfilePage
    Update-FavoritePicker                 # it leaves the list; pick another or close
}

# -----------------------------------------
#  Wire up buttons
# -----------------------------------------

$ProfileChangePictureButton.Add_Click({ Set-ProfilePicture })
$ProfileChangeBackgroundButton.Add_Click({ Set-ProfileBackground })
$ProfileRemoveBackgroundButton.Add_Click({ Remove-ProfileBackground })
$ProfileRemovePictureButton.Add_Click({ Remove-ProfilePicture })
$ProfileAddFavoriteButton.Add_Click({ Show-FavoritePicker })
$ProfilePickerAddButton.Add_Click({ Add-PickedFavorite })
$ProfilePickerList.Add_MouseDoubleClick({ Add-PickedFavorite })
$ProfilePickerCloseButton.Add_Click({ $ProfilePickerOverlay.Visibility = "Collapsed" })
$ProfilePickerSearch.Add_TextChanged({ Update-FavoritePicker })
$ProfileEditButton.Add_Click({ if ($script:ProfileEdit) { Save-ProfileEdit } else { Start-ProfileEdit } })
$ProfileCancelEditButton.Add_Click({ Stop-ProfileEdit; Update-ProfilePage })
$ProfileNameBox.Add_KeyDown({ param($sender, $e) if ($e.Key -eq "Return") { Save-ProfileEdit } })
$ProfileBackButton.Add_Click({ if (Confirm-LeaveProfileEdit) { Show-Page $HomePage } })
$ProfileSwitchButton.Add_Click({ if (Confirm-LeaveProfileEdit) { Exit-Profile } })
$SettingsOpenProfileButton.Add_Click({ Open-ProfilePage })
$HomeProfileButton.Add_Click({ Open-ProfilePage })

$LoginSignInButton.Add_Click({ Submit-LoginPassword })
$LoginPasswordBox.Add_KeyDown({ param($sender, $e) if ($e.Key -eq "Return") { Submit-LoginPassword } })
$LoginBackButton.Add_Click({ Show-ProfilePicker })

$CreateProfileButton.Add_Click({ New-Profile })
$NewProfileConfirmBox.Add_KeyDown({ param($sender, $e) if ($e.Key -eq "Return") { New-Profile } })
$CreateProfileCancelButton.Add_Click({ Show-ProfilePicker })

$ProfileBadge.Add_Click({ Open-ProfilePage })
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

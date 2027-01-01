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
        UseThemeAccent  = $false       # true: a colour-combination theme's own accent instead of Accent
        ColorOverrides  = @{}          # your own colours, e.g. @{ BackgroundBrush = "#101820" }
        WindowSize      = "Medium"     # Small / Medium / Large / Maximized
        TileSize        = "Medium"     # Small / Medium / Large
        ShowTileNames   = $false
        AfterLaunch     = "StayOpen"   # StayOpen / Minimize / Close
        StartPage       = "Home"       # Home / Games / Favorites
        HiddenLaunchers = @()          # e.g. @("Epic", "Xbox")
        ShowNotInstalled = $true       # show games you own but haven't installed (Games page checkbox)
        SortBy          = "Name"       # Name / MostPlayed / RecentlyPlayed (Games page Sort box)
        DefaultFilter   = "All"        # All / Favorites / a launcher
        CheckForUpdates = $true        # look for a newer version on GitHub at start-up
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

    # ----- Colour-combination themes -----
    # These also bring their own accent (selected buttons) and Welcome-name colours, so the
    # combination is part of the theme. Picking an accent swatch afterwards still replaces it.

    # Dark
    Cyberpunk = @{
        BackgroundBrush = "#0D0221"; PanelBrush = "#1A0B3B"; BorderBrush = "#3A1C71"; HoverBrush = "#2B1259"
        TextBrush = "#F5F3FF"; SubTextBrush = "#E0C3FC"; MutedTextBrush = "#A98BD4"
        TilePlaceholderBrush = "#3A1C71"; SecondaryButtonBrush = "#3A1C71"
        AccentBrush = "#E11D74"; GreetingBrush = "#05D9E8"
    }
    Synthwave = @{
        BackgroundBrush = "#1B1035"; PanelBrush = "#2A1B4E"; BorderBrush = "#47307A"; HoverBrush = "#3A2766"
        TextBrush = "#FFF5FB"; SubTextBrush = "#FBC7E8"; MutedTextBrush = "#B892C9"
        TilePlaceholderBrush = "#47307A"; SecondaryButtonBrush = "#47307A"
        AccentBrush = "#D61F73"; GreetingBrush = "#FFB703"
    }
    Nightshade = @{
        BackgroundBrush = "#181825"; PanelBrush = "#24243A"; BorderBrush = "#3A3A5A"; HoverBrush = "#30304C"
        TextBrush = "#F4F4FB"; SubTextBrush = "#D4D4EE"; MutedTextBrush = "#9A9AC0"
        TilePlaceholderBrush = "#3A3A5A"; SecondaryButtonBrush = "#3A3A5A"
        AccentBrush = "#7C5CE0"; GreetingBrush = "#F472B6"
    }
    Arctic = @{
        BackgroundBrush = "#1F2530"; PanelBrush = "#2B3342"; BorderBrush = "#3E4859"; HoverBrush = "#3A4354"
        TextBrush = "#ECEFF4"; SubTextBrush = "#D0D7E2"; MutedTextBrush = "#9AA5B8"
        TilePlaceholderBrush = "#3E4859"; SecondaryButtonBrush = "#4C566A"
        AccentBrush = "#3B78B5"; GreetingBrush = "#88C0D0"
    }
    Royal = @{
        BackgroundBrush = "#0B1033"; PanelBrush = "#141B4D"; BorderBrush = "#26307A"; HoverBrush = "#1F2766"
        TextBrush = "#EEF2FF"; SubTextBrush = "#C7D2FE"; MutedTextBrush = "#8C96D0"
        TilePlaceholderBrush = "#26307A"; SecondaryButtonBrush = "#26307A"
        AccentBrush = "#4F46E5"; GreetingBrush = "#FACC15"
    }
    DeepSea = @{
        BackgroundBrush = "#021B2B"; PanelBrush = "#06293F"; BorderBrush = "#0E4060"; HoverBrush = "#0B3652"
        TextBrush = "#E6FFFA"; SubTextBrush = "#B2F5EA"; MutedTextBrush = "#78AFBA"
        TilePlaceholderBrush = "#0E4060"; SecondaryButtonBrush = "#0E4060"
        AccentBrush = "#0F766E"; GreetingBrush = "#2DD4BF"
    }
    EmeraldGold = @{
        BackgroundBrush = "#052E24"; PanelBrush = "#0A3D31"; BorderBrush = "#155E4B"; HoverBrush = "#11503F"
        TextBrush = "#ECFDF5"; SubTextBrush = "#C6F0DC"; MutedTextBrush = "#86BFA8"
        TilePlaceholderBrush = "#155E4B"; SecondaryButtonBrush = "#155E4B"
        AccentBrush = "#047857"; GreetingBrush = "#FBBF24"
    }
    Toxic = @{
        BackgroundBrush = "#0A0F0A"; PanelBrush = "#121A12"; BorderBrush = "#1F331F"; HoverBrush = "#1A2B1A"
        TextBrush = "#F0FFF0"; SubTextBrush = "#C8F7C5"; MutedTextBrush = "#86B086"
        TilePlaceholderBrush = "#1F331F"; SecondaryButtonBrush = "#2A422A"
        AccentBrush = "#4D7C0F"; GreetingBrush = "#A3E635"
    }
    Crimson = @{
        BackgroundBrush = "#14080A"; PanelBrush = "#220E12"; BorderBrush = "#3D1A20"; HoverBrush = "#33151A"
        TextBrush = "#FFF1F2"; SubTextBrush = "#FECDD3"; MutedTextBrush = "#C68C95"
        TilePlaceholderBrush = "#3D1A20"; SecondaryButtonBrush = "#4A2028"
        AccentBrush = "#BE123C"; GreetingBrush = "#FB7185"
    }
    Ember = @{
        BackgroundBrush = "#18181B"; PanelBrush = "#27272A"; BorderBrush = "#3F3F46"; HoverBrush = "#333338"
        TextBrush = "#FAFAFA"; SubTextBrush = "#D4D4D8"; MutedTextBrush = "#A1A1AA"
        TilePlaceholderBrush = "#3F3F46"; SecondaryButtonBrush = "#3F3F46"
        AccentBrush = "#C2410C"; GreetingBrush = "#FB923C"
    }
    Coffee = @{
        BackgroundBrush = "#1C1410"; PanelBrush = "#2A1F18"; BorderBrush = "#45342A"; HoverBrush = "#3A2C23"
        TextBrush = "#FAF3EB"; SubTextBrush = "#E6D3BF"; MutedTextBrush = "#AE9684"
        TilePlaceholderBrush = "#45342A"; SecondaryButtonBrush = "#4A3A2E"
        AccentBrush = "#A35A1F"; GreetingBrush = "#E8B76A"
    }
    RoseGold = @{
        BackgroundBrush = "#1F1416"; PanelBrush = "#2E1E21"; BorderBrush = "#4A3236"; HoverBrush = "#3D282C"
        TextBrush = "#FFF5F5"; SubTextBrush = "#F5D0C5"; MutedTextBrush = "#BC9C95"
        TilePlaceholderBrush = "#4A3236"; SecondaryButtonBrush = "#4A3236"
        AccentBrush = "#A8574B"; GreetingBrush = "#E8B4A0"
    }

    # Light
    Mint = @{
        BackgroundBrush = "#F0FDF4"; PanelBrush = "#FFFFFF"; BorderBrush = "#BBF7D0"; HoverBrush = "#DCFCE7"
        TextBrush = "#052E16"; SubTextBrush = "#166534"; MutedTextBrush = "#4D7C5F"
        TilePlaceholderBrush = "#BBF7D0"; SecondaryButtonBrush = "#4D7C5F"
        AccentBrush = "#15803D"; GreetingBrush = "#0F766E"
    }
    Sky = @{
        BackgroundBrush = "#F0F9FF"; PanelBrush = "#FFFFFF"; BorderBrush = "#BAE6FD"; HoverBrush = "#E0F2FE"
        TextBrush = "#0C2A43"; SubTextBrush = "#075985"; MutedTextBrush = "#4B7A99"
        TilePlaceholderBrush = "#BAE6FD"; SecondaryButtonBrush = "#4B7A99"
        AccentBrush = "#0369A1"; GreetingBrush = "#0284C7"
    }
    Lavender = @{
        BackgroundBrush = "#F5F3FF"; PanelBrush = "#FFFFFF"; BorderBrush = "#DDD6FE"; HoverBrush = "#EDE9FE"
        TextBrush = "#2E1065"; SubTextBrush = "#5B21B6"; MutedTextBrush = "#7C6AA8"
        TilePlaceholderBrush = "#DDD6FE"; SecondaryButtonBrush = "#7C6AA8"
        AccentBrush = "#7C3AED"; GreetingBrush = "#9333EA"
    }
    Peach = @{
        BackgroundBrush = "#FFF7ED"; PanelBrush = "#FFFFFF"; BorderBrush = "#FED7AA"; HoverBrush = "#FFEDD5"
        TextBrush = "#431407"; SubTextBrush = "#9A3412"; MutedTextBrush = "#A1643F"
        TilePlaceholderBrush = "#FED7AA"; SecondaryButtonBrush = "#A1643F"
        AccentBrush = "#C2410C"; GreetingBrush = "#DB2777"
    }
    Bubblegum = @{
        BackgroundBrush = "#FDF2F8"; PanelBrush = "#FFFFFF"; BorderBrush = "#FBCFE8"; HoverBrush = "#FCE7F3"
        TextBrush = "#500724"; SubTextBrush = "#9D174D"; MutedTextBrush = "#A35C7E"
        TilePlaceholderBrush = "#FBCFE8"; SecondaryButtonBrush = "#A35C7E"
        AccentBrush = "#DB2777"; GreetingBrush = "#7C3AED"
    }
    Lemon = @{
        BackgroundBrush = "#FEFCE8"; PanelBrush = "#FFFFFF"; BorderBrush = "#FDE68A"; HoverBrush = "#FEF9C3"
        TextBrush = "#422006"; SubTextBrush = "#854D0E"; MutedTextBrush = "#8F6B3A"
        TilePlaceholderBrush = "#FDE68A"; SecondaryButtonBrush = "#8F6B3A"
        AccentBrush = "#A16207"; GreetingBrush = "#EA580C"
    }

    # More dark
    Aurora = @{
        BackgroundBrush = "#0B1320"; PanelBrush = "#13213A"; BorderBrush = "#24395E"; HoverBrush = "#1C2E4E"
        TextBrush = "#EAF6FF"; SubTextBrush = "#B9E3F0"; MutedTextBrush = "#86A9C4"
        TilePlaceholderBrush = "#24395E"; SecondaryButtonBrush = "#24395E"
        AccentBrush = "#7C3AED"; GreetingBrush = "#34D399"
    }
    Galaxy = @{
        BackgroundBrush = "#0A0A1F"; PanelBrush = "#15153A"; BorderBrush = "#2A2A63"; HoverBrush = "#20204E"
        TextBrush = "#F3F0FF"; SubTextBrush = "#D6CCFF"; MutedTextBrush = "#9A92CF"
        TilePlaceholderBrush = "#2A2A63"; SecondaryButtonBrush = "#2A2A63"
        AccentBrush = "#6D28D9"; GreetingBrush = "#E879F9"
    }
    Sapphire = @{
        BackgroundBrush = "#071330"; PanelBrush = "#0C1F4A"; BorderBrush = "#1C3570"; HoverBrush = "#142B60"
        TextBrush = "#F0F5FF"; SubTextBrush = "#C9D8F5"; MutedTextBrush = "#91A6CE"
        TilePlaceholderBrush = "#1C3570"; SecondaryButtonBrush = "#1C3570"
        AccentBrush = "#1D4ED8"; GreetingBrush = "#CBD5E1"
    }
    Tropical = @{
        BackgroundBrush = "#04201F"; PanelBrush = "#0A302E"; BorderBrush = "#17504C"; HoverBrush = "#124341"
        TextBrush = "#F0FFFD"; SubTextBrush = "#B6F0E6"; MutedTextBrush = "#82BAB1"
        TilePlaceholderBrush = "#17504C"; SecondaryButtonBrush = "#17504C"
        AccentBrush = "#DB2777"; GreetingBrush = "#FDE047"
    }
    Volcano = @{
        BackgroundBrush = "#120A08"; PanelBrush = "#1F1210"; BorderBrush = "#3B201A"; HoverBrush = "#2E1914"
        TextBrush = "#FFF4EC"; SubTextBrush = "#FFD2B8"; MutedTextBrush = "#C69684"
        TilePlaceholderBrush = "#3B201A"; SecondaryButtonBrush = "#4A2A22"
        AccentBrush = "#B91C1C"; GreetingBrush = "#F97316"
    }
    Matrix = @{
        BackgroundBrush = "#000000"; PanelBrush = "#0A140A"; BorderBrush = "#143214"; HoverBrush = "#0F240F"
        TextBrush = "#D9FFD9"; SubTextBrush = "#9CF59C"; MutedTextBrush = "#62AD62"
        TilePlaceholderBrush = "#143214"; SecondaryButtonBrush = "#1C401C"
        AccentBrush = "#15803D"; GreetingBrush = "#22C55E"
    }
    Arcade = @{
        BackgroundBrush = "#101024"; PanelBrush = "#1C1C3C"; BorderBrush = "#33335E"; HoverBrush = "#28284E"
        TextBrush = "#FFFDF0"; SubTextBrush = "#FDE68A"; MutedTextBrush = "#ABA67E"
        TilePlaceholderBrush = "#33335E"; SecondaryButtonBrush = "#33335E"
        AccentBrush = "#DC2626"; GreetingBrush = "#FACC15"
    }
    Camo = @{
        BackgroundBrush = "#1A1D14"; PanelBrush = "#262A1D"; BorderBrush = "#3E4430"; HoverBrush = "#333926"
        TextBrush = "#F4F5EC"; SubTextBrush = "#D9DDC2"; MutedTextBrush = "#A6AB8D"
        TilePlaceholderBrush = "#3E4430"; SecondaryButtonBrush = "#3E4430"
        AccentBrush = "#5B6B2E"; GreetingBrush = "#D4B160"
    }
    Wine = @{
        BackgroundBrush = "#1A0A14"; PanelBrush = "#2A1121"; BorderBrush = "#4A1F3A"; HoverBrush = "#3B182E"
        TextBrush = "#FFF0F7"; SubTextBrush = "#F5C6DD"; MutedTextBrush = "#C290AB"
        TilePlaceholderBrush = "#4A1F3A"; SecondaryButtonBrush = "#4A1F3A"
        AccentBrush = "#9D174D"; GreetingBrush = "#F0ABFC"
    }
    Steel = @{
        BackgroundBrush = "#111418"; PanelBrush = "#1B2026"; BorderBrush = "#2E353E"; HoverBrush = "#262C34"
        TextBrush = "#F1F4F7"; SubTextBrush = "#CDD5DE"; MutedTextBrush = "#94A0AE"
        TilePlaceholderBrush = "#2E353E"; SecondaryButtonBrush = "#3A424D"
        AccentBrush = "#0E7490"; GreetingBrush = "#67E8F9"
    }

    # More light
    CottonCandy = @{
        BackgroundBrush = "#FDF4FF"; PanelBrush = "#FFFFFF"; BorderBrush = "#F5D0FE"; HoverBrush = "#FAE8FF"
        TextBrush = "#3B0764"; SubTextBrush = "#86198F"; MutedTextBrush = "#966AA0"
        TilePlaceholderBrush = "#F5D0FE"; SecondaryButtonBrush = "#966AA0"
        AccentBrush = "#A21CAF"; GreetingBrush = "#0284C7"
    }
    Seafoam = @{
        BackgroundBrush = "#F0FDFA"; PanelBrush = "#FFFFFF"; BorderBrush = "#99F6E4"; HoverBrush = "#CCFBF1"
        TextBrush = "#042F2E"; SubTextBrush = "#115E59"; MutedTextBrush = "#4F807A"
        TilePlaceholderBrush = "#99F6E4"; SecondaryButtonBrush = "#4F807A"
        AccentBrush = "#0F766E"; GreetingBrush = "#0E7490"
    }
    Latte = @{
        BackgroundBrush = "#FAF5EF"; PanelBrush = "#FFFFFF"; BorderBrush = "#E7D7C4"; HoverBrush = "#F3E8DA"
        TextBrush = "#2B1D14"; SubTextBrush = "#6B4A33"; MutedTextBrush = "#8C6F5A"
        TilePlaceholderBrush = "#E7D7C4"; SecondaryButtonBrush = "#8C6F5A"
        AccentBrush = "#9A5B2E"; GreetingBrush = "#B45309"
    }
    CherryBlossom = @{
        BackgroundBrush = "#FFF5F7"; PanelBrush = "#FFFFFF"; BorderBrush = "#FBCFD9"; HoverBrush = "#FFE4EA"
        TextBrush = "#4C0519"; SubTextBrush = "#9F1239"; MutedTextBrush = "#A15C6E"
        TilePlaceholderBrush = "#FBCFD9"; SecondaryButtonBrush = "#A15C6E"
        AccentBrush = "#BE123C"; GreetingBrush = "#DB2777"
    }
    Cloud = @{
        BackgroundBrush = "#F4F6F8"; PanelBrush = "#FFFFFF"; BorderBrush = "#D5DCE3"; HoverBrush = "#E7ECF0"
        TextBrush = "#1F2933"; SubTextBrush = "#3E4C59"; MutedTextBrush = "#66788A"
        TilePlaceholderBrush = "#D5DCE3"; SecondaryButtonBrush = "#66788A"
        AccentBrush = "#2F6FAB"; GreetingBrush = "#4A7FB0"
    }
    Citrus = @{
        BackgroundBrush = "#F7FEE7"; PanelBrush = "#FFFFFF"; BorderBrush = "#D9F99D"; HoverBrush = "#ECFCCB"
        TextBrush = "#1A2E05"; SubTextBrush = "#3F6212"; MutedTextBrush = "#5F7A3C"
        TilePlaceholderBrush = "#D9F99D"; SecondaryButtonBrush = "#5F7A3C"
        AccentBrush = "#4D7C0F"; GreetingBrush = "#EA580C"
    }
}

# The themes in the order the Theme box lists them: key, name shown, and a heading row before a group
$ThemeList = @(
    @{ Group = "Classic" }
    @{ Key = "Dark";         Name = "Dark" }
    @{ Key = "Light";        Name = "Light" }
    @{ Key = "Midnight";     Name = "Midnight (black)" }
    @{ Key = "Ocean";        Name = "Ocean" }
    @{ Key = "Forest";       Name = "Forest" }
    @{ Key = "Sunset";       Name = "Sunset" }
    @{ Key = "Grape";        Name = "Grape" }
    @{ Key = "Sand";         Name = "Sand (light)" }
    @{ Key = "HighContrast"; Name = "High contrast" }
    @{ Group = "Dark colour combinations" }
    @{ Key = "Cyberpunk";    Name = "Cyberpunk (pink + cyan)" }
    @{ Key = "Synthwave";    Name = "Synthwave (magenta + gold)" }
    @{ Key = "Nightshade";   Name = "Nightshade (violet + pink)" }
    @{ Key = "Arctic";       Name = "Arctic (steel + frost)" }
    @{ Key = "Royal";        Name = "Royal (indigo + gold)" }
    @{ Key = "DeepSea";      Name = "Deep sea (teal + aqua)" }
    @{ Key = "EmeraldGold";  Name = "Emerald (green + gold)" }
    @{ Key = "Toxic";        Name = "Toxic (black + lime)" }
    @{ Key = "Crimson";      Name = "Crimson (black + red)" }
    @{ Key = "Ember";        Name = "Ember (graphite + orange)" }
    @{ Key = "Coffee";       Name = "Coffee (brown + caramel)" }
    @{ Key = "RoseGold";     Name = "Rose gold" }
    @{ Key = "Aurora";       Name = "Aurora (violet + green)" }
    @{ Key = "Galaxy";       Name = "Galaxy (purple + orchid)" }
    @{ Key = "Sapphire";     Name = "Sapphire (blue + silver)" }
    @{ Key = "Tropical";     Name = "Tropical (teal + pink + yellow)" }
    @{ Key = "Volcano";      Name = "Volcano (red + orange)" }
    @{ Key = "Matrix";       Name = "Matrix (black + green)" }
    @{ Key = "Arcade";       Name = "Arcade (navy + red + yellow)" }
    @{ Key = "Camo";         Name = "Camo (olive + sand)" }
    @{ Key = "Wine";         Name = "Wine (plum + pink)" }
    @{ Key = "Steel";        Name = "Steel (gunmetal + cyan)" }
    @{ Group = "Light colour combinations" }
    @{ Key = "Mint";         Name = "Mint" }
    @{ Key = "Sky";          Name = "Sky" }
    @{ Key = "Lavender";     Name = "Lavender" }
    @{ Key = "Peach";        Name = "Peach (orange + pink)" }
    @{ Key = "Bubblegum";    Name = "Bubblegum (pink + purple)" }
    @{ Key = "Lemon";        Name = "Lemon (yellow + orange)" }
    @{ Key = "CottonCandy";  Name = "Cotton candy (orchid + blue)" }
    @{ Key = "Seafoam";      Name = "Seafoam" }
    @{ Key = "Latte";        Name = "Latte (cream + brown)" }
    @{ Key = "CherryBlossom"; Name = "Cherry blossom" }
    @{ Key = "Cloud";        Name = "Cloud (grey + blue)" }
    @{ Key = "Citrus";       Name = "Citrus (lime + orange)" }
)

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
$GamesSortSelector     = $Window.FindName("GamesSortSelector")
$SettingsResetButton   = $Window.FindName("SettingsResetButton")

# Fill the Theme box from $ThemeList: each theme shows a strip of its colours
# (background, panels, accent, Welcome name) next to its name, under group headings
function New-ThemeSwatch($Hex) {
    $b = [System.Windows.Controls.Border]::new()
    $b.Width = 14; $b.Height = 14; $b.CornerRadius = [System.Windows.CornerRadius]::new(3); $b.Margin = "0,0,3,0"
    $b.Background = [System.Windows.Media.SolidColorBrush]::new([System.Windows.Media.ColorConverter]::ConvertFromString($Hex))
    $b.BorderThickness = [System.Windows.Thickness]::new(1)
    $b.BorderBrush = [System.Windows.Media.SolidColorBrush]::new([System.Windows.Media.Color]::FromArgb(90, 128, 128, 128))
    $b
}
$ThemeSelector.Items.Clear()
foreach ($t in $ThemeList) {
    $item = [System.Windows.Controls.ComboBoxItem]::new()
    if ($t.Group) {
        $item.Content = $t.Group
        $item.IsEnabled = $false
        $item.FontWeight = "Bold"; $item.FontSize = 11
    } else {
        $theme = $Themes[$t.Key]
        $row = [System.Windows.Controls.StackPanel]::new(); $row.Orientation = "Horizontal"
        # Classic themes use the accent swatch you pick, so they only show their own two colours
        $colours = @($theme.BackgroundBrush, $theme.PanelBrush)
        if ($theme.AccentBrush) { $colours += $theme.AccentBrush; $colours += $theme.GreetingBrush }
        foreach ($hex in $colours) { $null = $row.Children.Add((New-ThemeSwatch $hex)) }
        if (-not $theme.AccentBrush) { $row.Children[$row.Children.Count - 1].Margin = "0,0,37,0" }   # keep the names lined up
        $label = [System.Windows.Controls.TextBlock]::new(); $label.Text = $t.Name; $label.Margin = "5,0,0,0"; $label.VerticalAlignment = "Center"
        $null = $row.Children.Add($label)
        $item.Content = $row
        $item.Tag = $t.Key
    }
    $null = $ThemeSelector.Items.Add($item)
}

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
    if ($Key -in "BackgroundBrush", "TextBrush") { Update-TitleBarColours }   # the title bar follows the window colours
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
        "AccentBrush" {
            # Colour-combination themes use their own accent until you pick a swatch
            if ($script:Settings.UseThemeAccent -and $theme.AccentBrush) { return $theme.AccentBrush }
            $hex = $AccentColors[$script:Settings.Accent]; if ($hex) { return $hex } else { return $AccentColors.Blue }
        }
        "GreetingBrush" {
            if ($theme.GreetingBrush) { return $theme.GreetingBrush }   # part of a colour-combination theme
            return Get-ShownColour "AccentBrush"                        # otherwise the Welcome name follows the accent
        }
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
    # Started minimised (Start with Windows): stay minimised; the size applies when it's opened
    $minimized = $Window.WindowState -eq "Minimized"
    $script:MaximizeOnRestore = $minimized -and $script:Settings.WindowSize -eq "Maximized"
    if ($script:Settings.WindowSize -eq "Maximized") {
        if (-not $minimized) { $Window.WindowState = "Maximized" }
        return
    }
    $size = $WindowSizes[$script:Settings.WindowSize]
    if (-not $size) { $size = $WindowSizes.Medium }
    if (-not $minimized) { $Window.WindowState = "Normal" }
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
        # (no swatch is ticked when you've picked your own accent colour in Colours, or the
        # theme's own accent is in use)
        $customAccent = [bool]$script:Settings.ColorOverrides["AccentBrush"] -or
                        ($script:Settings.UseThemeAccent -and $Themes[$script:Settings.Theme].AccentBrush)
        foreach ($b in $AccentButtons) { $b.IsChecked = (-not $customAccent -and $b.Tag -eq $script:Settings.Accent) }
        Select-ComboTag $WindowSizeSelector $script:Settings.WindowSize
        Select-ComboTag $TileSizeSelector $script:Settings.TileSize
        $ShowTileNamesCheck.IsChecked = [bool]$script:Settings.ShowTileNames
        Select-ComboTag $AfterLaunchSelector $script:Settings.AfterLaunch
        Select-ComboTag $StartPageSelector $script:Settings.StartPage
        foreach ($c in $LauncherChecks) { $c.IsChecked = -not (@($script:Settings.HiddenLaunchers) -contains $c.Tag) }
        Select-ComboTag $DefaultFilterSelector $script:Settings.DefaultFilter
        $Window.FindName("GamesShowNotInstalledCheck").IsChecked = [bool]$script:Settings.ShowNotInstalled
        Select-ComboTag $GamesSortSelector $script:Settings.SortBy
        $CheckForUpdatesCheck.IsChecked = [bool]$script:Settings.CheckForUpdates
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
    $tag = Get-ComboTag $ThemeSelector
    if (-not $tag) { return }                     # a group heading
    $script:Settings.Theme = $tag
    # Colour-combination themes bring their own accent; classic themes use your swatch (kept in Accent)
    $script:Settings.UseThemeAccent = [bool]$Themes[$tag].AccentBrush
    Set-AllColours; Save-AppSettings
    Update-SettingsControls                       # untick / tick the accent swatches to match
})

foreach ($b in $AccentButtons) {
    $b.Add_Checked({
        param($sender)
        if ($script:SyncingSettings) { return }
        $script:Settings.Accent = $sender.Tag
        $script:Settings.UseThemeAccent = $false                # a swatch replaces the theme's own accent...
        $script:Settings.ColorOverrides.Remove("AccentBrush")   # ...and any custom accent colour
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

# -----------------------------------------
#  Settings > Launch behaviour > Start with Windows
#  An entry in this Windows user's start-up list (HKCU\...\CurrentVersion\Run), pointing at this
#  GameLauncher.exe. Windows is the record of whether it's on, so it holds for every profile on
#  this PC, and turning it off in Task Manager's Startup apps shows here as off.
#  Only GameLauncher.exe can be started this way (not Main.ps1 while working on the app).
# -----------------------------------------
$RunKeyPath      = "Software\Microsoft\Windows\CurrentVersion\Run"
$ApprovedKeyPath = "Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\Run"
$RunValueName    = "GameLauncher"
$MinimizedArg    = "--minimized"
$AutoStartCheck          = $Window.FindName("AutoStartCheck")
$AutoStartMinimizedCheck = $Window.FindName("AutoStartMinimizedCheck")
$AutoStartNote           = $Window.FindName("AutoStartNote")

function Get-RegistryValue($Path, $Name) {
    $k = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey($Path)
    if (-not $k) { return $null }
    try { $k.GetValue($Name) } finally { $k.Close() }
}

# The start-up command, or $null when the app doesn't start with Windows
function Get-AutoStart {
    $cmd = Get-RegistryValue $RunKeyPath $RunValueName
    if (-not $cmd) { return $null }
    # Turned off in Task Manager > Startup apps (first byte odd = disabled)
    $approved = Get-RegistryValue $ApprovedKeyPath $RunValueName
    if ($approved -is [byte[]] -and $approved.Length -gt 0 -and ($approved[0] -band 1)) { return $null }
    $cmd
}

function Set-AutoStart([bool]$On, [bool]$Minimized) {
    $k = [Microsoft.Win32.Registry]::CurrentUser.CreateSubKey($RunKeyPath)
    try {
        if ($On) { $k.SetValue($RunValueName, "`"$AppExe`"" + $(if ($Minimized) { " $MinimizedArg" } else { "" }), [Microsoft.Win32.RegistryValueKind]::String) }
        else { $k.DeleteValue($RunValueName, $false) }
    } finally { $k.Close() }
    # Clear a "disabled in Task Manager" mark, so turning it on here really turns it on
    $a = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey($ApprovedKeyPath, $true)
    if ($a) { try { $a.DeleteValue($RunValueName, $false) } finally { $a.Close() } }
}

function Update-AutoStartControls {
    $cmd = Get-AutoStart
    $AutoStartCheck.IsChecked = [bool]$cmd
    $AutoStartMinimizedCheck.IsChecked = [bool]$cmd -and "$cmd" -like "*$MinimizedArg*"
    $AutoStartMinimizedCheck.IsEnabled = [bool]$cmd
    if (-not $AppExe) {
        $AutoStartCheck.IsEnabled = $false
        $AutoStartNote.Text = "Only available in GameLauncher.exe."
    } elseif ($cmd -and "$cmd" -notlike "*$AppExe*") {
        $AutoStartNote.Text = "Windows starts a copy in another folder. Untick and tick this again to use this one."
    } else {
        $AutoStartNote.Text = "Play time is tracked only while this app is open, so starting it with Windows means no session is missed."
    }
}

function Save-AutoStartChoice {
    try {
        Set-AutoStart ([bool]$AutoStartCheck.IsChecked) ([bool]$AutoStartMinimizedCheck.IsChecked)
    } catch {
        [System.Windows.MessageBox]::Show("Windows didn't allow changing the start-up setting:`n`n$($_.Exception.Message)", "Start with Windows") | Out-Null
    }
    Update-AutoStartControls
}
$AutoStartCheck.Add_Click({ if (-not $AutoStartCheck.IsChecked) { $AutoStartMinimizedCheck.IsChecked = $false }; Save-AutoStartChoice })
$AutoStartMinimizedCheck.Add_Click({ Save-AutoStartChoice })

# The app used to be called Test Interface: replace its start-up entry with one under the new
# name, pointing at this exe, keeping whether it was on, minimised or turned off in Task Manager
if ($AppExe) {
    try {
        $oldCmd = Get-RegistryValue $RunKeyPath "TestInterface"
        if ($oldCmd) {
            $oldApproved = Get-RegistryValue $ApprovedKeyPath "TestInterface"
            if (-not (Get-RegistryValue $RunKeyPath $RunValueName)) {
                Set-AutoStart $true ("$oldCmd" -like "*$MinimizedArg*")
                if ($oldApproved -is [byte[]]) {
                    $a = [Microsoft.Win32.Registry]::CurrentUser.CreateSubKey($ApprovedKeyPath)
                    try { $a.SetValue($RunValueName, $oldApproved, [Microsoft.Win32.RegistryValueKind]::Binary) } finally { $a.Close() }
                }
            }
            $k = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey($RunKeyPath, $true)
            if ($k) { try { $k.DeleteValue("TestInterface", $false) } finally { $k.Close() } }
            $a = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey($ApprovedKeyPath, $true)
            if ($a) { try { $a.DeleteValue("TestInterface", $false) } finally { $a.Close() } }
        }
    } catch { }
}

# This exe was moved since it was set to start with Windows: point the entry at it
if ($AppExe) {
    $cmd = Get-AutoStart
    if ($cmd -and "$cmd" -match '^"([^"]+)"' -and -not (Test-Path -LiteralPath $Matches[1])) {
        try { Set-AutoStart $true ("$cmd" -like "*$MinimizedArg*") } catch { }
    }
}
Update-AutoStartControls

# Started by Windows with --minimized: open on the taskbar, not in front of everything
if (@($AppArgs) -contains $MinimizedArg) {
    $Window.WindowState = "Minimized"
    $Window.ShowActivated = $false
    $script:MaximizeOnRestore = $script:Settings.WindowSize -eq "Maximized"
    $Window.Add_StateChanged({
        if ($script:MaximizeOnRestore -and $Window.WindowState -eq "Normal") {
            $script:MaximizeOnRestore = $false
            $Window.WindowState = "Maximized"
        }
    })
}

# -----------------------------------------
#  Update notice
#  Asks GitHub for the newest published release and, if it's newer than this version, shows a
#  notice at the top of the window. Nothing is downloaded or installed: Download opens the
#  release page in the browser. Runs after signing in (so each profile's own setting decides)
#  and once a day while the app stays open. Only a plain web request is sent, with no details
#  about the PC, the profile or the games.
# -----------------------------------------
$LatestReleaseApi  = "https://api.github.com/repos/Rdeezy1023/game-launcher-app/releases/latest"
$LatestReleasePage = "https://github.com/Rdeezy1023/game-launcher-app/releases/latest"
$CheckForUpdatesCheck = $Window.FindName("CheckForUpdatesCheck")
$UpdateStatusText     = $Window.FindName("UpdateStatusText")
$UpdateNotice         = $Window.FindName("UpdateNotice")
$UpdateNoticeText     = $Window.FindName("UpdateNoticeText")

# "v1.9", "Version 1.9" or "1.9.0" -> 1.9.0, so they compare as equal. $null if it isn't a version.
function ConvertTo-AppVersion([string]$Text) {
    if ($Text -notmatch '^\s*(?:v|Version )?(\d{1,5})\.(\d{1,5})(?:\.(\d{1,5}))?\s*$') { return $null }
    [version]::new([int]$Matches[1], [int]$Matches[2], [int]$Matches[3])
}
$AppVersion = ConvertTo-AppVersion $Window.FindName("VersionText").Text

$script:UpdateJob = $null
$script:UpdateCheckedAt = [DateTime]::MinValue
$script:UpdateNewest = $null          # newest version on GitHub, once known
$script:UpdateHidden = $false         # Later was clicked

function Update-UpdateNotice {
    $newer = $script:UpdateNewest -and $AppVersion -and $script:UpdateNewest -gt $AppVersion
    $on = [bool]$script:Settings.CheckForUpdates
    if ($newer) { $UpdateNoticeText.Text = "Version $($script:UpdateNewest) is available" }
    $UpdateNotice.Visibility = if ($newer -and $on -and -not $script:UpdateHidden) { "Visible" } else { "Collapsed" }
    $UpdateStatusText.Text =
        if (-not $on) { "Off: the app doesn't contact GitHub to look for new versions." }
        elseif ($script:UpdateJob) { "Checking for a new version..." }
        elseif ($newer) { "Version $($script:UpdateNewest) is available on the GitHub page." }
        elseif ($script:UpdateNewest) { "You have the latest version." }
        elseif ($script:UpdateCheckedAt -gt [DateTime]::MinValue) { "Couldn't check for a new version. The app tries again the next time it starts." }
        else { "" }
}

# Ask GitHub on a background thread, so a slow connection never holds up the window
function Start-UpdateCheck {
    if (-not $script:Settings.CheckForUpdates -or $script:UpdateJob) { Update-UpdateNotice; return }
    if (([DateTime]::Now - $script:UpdateCheckedAt).TotalHours -lt 23) { Update-UpdateNotice; return }   # e.g. switching profile
    $script:UpdateCheckedAt = [DateTime]::Now
    $ps = [powershell]::Create()
    $null = $ps.AddScript({
        param($Url)
        [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
        $request = [Net.HttpWebRequest]::Create($Url)
        $request.UserAgent = "GameLauncher"          # GitHub refuses requests without one
        $request.Accept = "application/vnd.github+json"
        $request.Timeout = 15000
        $request.ReadWriteTimeout = 15000
        $response = $request.GetResponse()
        try {
            $reader = [IO.StreamReader]::new($response.GetResponseStream())
            ($reader.ReadToEnd() | ConvertFrom-Json).tag_name
        } finally { $response.Close() }
    }).AddArgument($LatestReleaseApi)
    $script:UpdateJob = @{ PowerShell = $ps; Handle = $ps.BeginInvoke() }
    $UpdateTimer.Start()
    Update-UpdateNotice
}

$UpdateTimer = New-Object System.Windows.Threading.DispatcherTimer
$UpdateTimer.Interval = [TimeSpan]::FromMilliseconds(250)
$UpdateTimer.Add_Tick({
    $job = $script:UpdateJob
    if ($job -and -not $job.Handle.IsCompleted) { return }
    $UpdateTimer.Stop()
    if (-not $job) { return }
    $script:UpdateJob = $null
    # Offline, or GitHub didn't answer: no notice, just a line on the Settings page
    try {
        $newest = ConvertTo-AppVersion (@($job.PowerShell.EndInvoke($job.Handle))[0])
        if ($newest) { $script:UpdateNewest = $newest }
    } catch { }
    $job.PowerShell.Dispose()
    Update-UpdateNotice
})

# The app can stay open for days (Start with Windows), so look again once a day
$UpdateDailyTimer = New-Object System.Windows.Threading.DispatcherTimer
$UpdateDailyTimer.Interval = [TimeSpan]::FromHours(24)
$UpdateDailyTimer.Add_Tick({ if ($script:SettingsPath) { Start-UpdateCheck } })
$UpdateDailyTimer.Start()

$Window.FindName("UpdateDownloadButton").Add_Click({
    try { Start-Process $LatestReleasePage }
    catch { [System.Windows.MessageBox]::Show("Your browser couldn't be opened. The download page is:`n`n$LatestReleasePage", "New version") | Out-Null }
})
$Window.FindName("UpdateLaterButton").Add_Click({ $script:UpdateHidden = $true; Update-UpdateNotice })
$CheckForUpdatesCheck.Add_Click({
    $script:Settings.CheckForUpdates = [bool]$CheckForUpdatesCheck.IsChecked
    $script:UpdateHidden = $false
    Save-AppSettings
    Start-UpdateCheck
})

# Settings > Application: open the data folder (%LOCALAPPDATA%\GameLauncher)
$Window.FindName("DataFolderText").Text = $DataFolder
$Window.FindName("OpenDataFolderButton").Add_Click({ Start-Process -FilePath "explorer.exe" -ArgumentList "`"$DataFolder`"" })

# Games page Sort box
$GamesSortSelector.Add_SelectionChanged({
    if ($script:SyncingSettings) { return }
    $script:Settings.SortBy = Get-ComboTag $GamesSortSelector
    Save-AppSettings
    Update-GamesOrder
})

$SettingsResetButton.Add_Click({
    $script:Settings = Get-DefaultSettings
    Set-AllSettings
    Update-SettingsControls
    Save-AppSettings
    Start-UpdateCheck
})

# -----------------------------------------
#  Startup / signing in
# -----------------------------------------

# Load the signed-in profile's settings, apply them and go to its start page
function Enter-AppSettings {

    $script:Settings = Read-AppSettings
    Set-AllSettings
    Update-SettingsControls
    Update-GamesOrder                       # this profile's sort order (and play times)
    Select-GamesFilter $script:Settings.DefaultFilter

    switch ($script:Settings.StartPage) {
        "Games"     { Open-GamesPage }
        "Favorites" { Select-GamesFilter "Favorites"; Open-GamesPage }
        default     { Show-Page $HomePage }
    }

    Start-UpdateCheck

}

# Until someone signs in, use the defaults (the sign-in screen uses the default theme)
$script:Settings = Get-DefaultSettings
Set-AllSettings
Update-SettingsControls

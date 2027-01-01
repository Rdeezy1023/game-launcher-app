# Game Launcher

**Version 1.9** · see [CHANGELOG.md](CHANGELOG.md) for what's new in each version.

A Windows desktop app (PowerShell + WPF) that brings all your PC games together in one place: Steam, Epic Games, the EA app, Xbox, Battle.net, Battlestate Games, the Rockstar Games Launcher, the RSI Launcher and any game you add yourself. It shows them as cover-art tiles, launches, installs and uninstalls them, and tracks how long you play, with a separate profile for each person who uses the PC.

![Game Launcher's Games page: cover tiles from Steam, the RSI Launcher, Rockstar, Battle.net and more, recently played first, with gold stars on favourites and a filter button for each launcher](https://raw.githubusercontent.com/Rdeezy1023/game-launcher-app/main/docs/screenshot-games.png)

<img src="https://raw.githubusercontent.com/Rdeezy1023/game-launcher-app/main/docs/screenshot-signin.png" width="440" alt="Game Launcher's sign-in screen: Who's playing? with a profile picture for each person and Add profile">

*The Games page, and the "Who's playing?" sign-in screen with a profile for each person who uses the PC.*

## Download

**[Download the latest version](https://github.com/Rdeezy1023/game-launcher-app/releases/latest)** from the Releases page. The current version, 1.9.0, can also be [downloaded directly as a zip](https://github.com/Rdeezy1023/game-launcher-app/releases/download/v1.9.0/GameLauncher-1.9.0.zip) (0.2 MB).

1. Unzip it anywhere.
2. Double-click **`GameLauncher.exe`** (named `TestInterface.exe` in version 1.7.0 and earlier). Nothing to install.

Windows may show "Windows protected your PC", because the app isn't code-signed. Click **More info**, then **Run anyway**.

---

## Contents

- [Download](#download)
- [Requirements](#requirements)
- [Running the app](#running-the-app)
- [Features](#features)
- [Where your games come from](#where-your-games-come-from)
- [Play time and history](#play-time-and-history)
- [Using the app on another computer](#using-the-app-on-another-computer)
- [Customising](#customising)
- [Files and folders](#files-and-folders)
- [Privacy and security](#privacy-and-security)
- [Troubleshooting](#troubleshooting)
- [Known limitations](#known-limitations)
- [Reporting bugs and suggestions](#reporting-bugs-and-suggestions)
- [License](#license)

---

## Requirements

- Windows 10 or 11
- Windows PowerShell 5.1 (built into Windows)
- .NET Framework 4.7.2 or later (built into current Windows)

Nothing needs installing. If the app is started in 32-bit PowerShell, it restarts itself in 64-bit PowerShell automatically.

## Running the app

**Double-click `GameLauncher.exe`.** It opens without a console window, shows the game-controller icon on the taskbar, and only one copy runs at a time (starting it again while it's open does nothing). The whole app (scripts, layout, icon and font) is packed inside the `.exe`, so it works on its own in any folder. A desktop or Start menu shortcut to the `.exe` works fine.

While working on the app, you can run the loose files in the app folder directly from PowerShell instead:

```powershell
powershell -ExecutionPolicy Bypass -File .\Main.ps1
```

The first start after an update takes a few seconds longer while the app makes small copies of the cover pictures. After that, your games appear in about 2–3 seconds.

## Building the .exe

`GameLauncher.exe` runs the app's scripts inside itself using the Windows PowerShell 5.1 engine built into Windows, so it needs no console window and no execution-policy changes. The build **packs the scripts, `MainWindow.xaml`, `AppIcon.ico` and the font in `Fonts` inside the `.exe`** as ordinary, readable resources. At start-up they're read from the `.exe` and never written to disk as scripts, and the `.exe` ignores any loose files next to it.

**Rebuild after every change** to the `.ps1`, `.xaml`, icon or font files: the `.exe` only contains the files as they were when it was built. (Running `Main.ps1` directly always uses the current loose files.)

The files are deliberately not scrambled or compressed, so antivirus programs can read what the `.exe` runs. Up to 1.8.0 they were scrambled, and Microsoft Defender sometimes removed the app as a suspected trojan.

```powershell
powershell -ExecutionPolicy Bypass -File .\Build\Build.ps1
```

- Uses the C# compiler included with .NET Framework 4 (nothing to download).
- Stamps the `.exe` with the version shown on the Settings page (`Version x.y` in `MainWindow.xaml`).
- Makes `AppIcon.ico` if it's missing. Delete it to regenerate it, or replace it with your own `.ico`, then rebuild.

**Zip for sharing:** add `-Zip` to also create `GameLauncher-<version>.zip`, ready to unzip and run on another computer. It contains just **`GameLauncher.exe`, `README.md`, `CHANGELOG.md` and `LICENSE`**: no scripts, layout, font or build files (they're inside the `.exe`). None of your data is in the app folder, so none of it can end up in the zip.

**Font:** the Home greeting uses **Kaushan Script** by Impallari Type, from `Fonts`. It's free under the SIL Open Font License 1.1 (`Fonts\OFL.txt`), which allows sharing it and packing it into the `.exe`. To use another font, put its `.ttf` or `.otf` in `Fonts` instead (only one font file there) and rebuild. Check its licence allows sharing before you share the app. Without a font file, the greeting uses Bahnschrift, built into Windows.

```powershell
powershell -ExecutionPolicy Bypass -File .\Build\Build.ps1 -Zip
```

If the `.exe` hits a problem, details are saved to `Launcher.log` in your data folder.

---

## Features

### Profiles and sign-in
- A **"Who's playing?"** screen with a card for each profile.
- Each profile has its **own favourites, settings and play time**.
- Profiles live **on this computer only, for this Windows user** (see [Using the app on another computer](#using-the-app-on-another-computer)).
- **Optional password** per profile. Passwords are never stored; only a salted PBKDF2-SHA256 hash is kept.
- **Stays signed in** when you close and reopen the app. Choosing **Switch profile** (corner badge, Menu or Settings) signs out on purpose, so the profile screen appears next time.
- Create profiles from the sign-in screen. A profile's name, picture and password, and deleting it, are changed through **Edit profile** on the Profile page. Favourites can be changed there or on the Games page.

### Home page
- An animated, centred **"Welcome back, *name*"** greeting in a custom font (see [Customising](#customising)). It replays every time you return to Home.
- Shortcut buttons for **Games**, **Stats** and **Settings**.

### Games page
- **Cover-art tiles** for every game, with search.
- **Side list filters:** All Games, ★ Favorites, Not installed, Recently played (last 30 days), plus one button per launcher (Steam, Epic Games, EA app, Battle.net, RSI Launcher, Battlestate Games, Rockstar Games, Xbox). Each shows a count.
- **Sort:** Name (A–Z), Most played, Recently played.
- **"Show games I own but haven't installed"** checkbox. Those games appear faded with a *Not installed* label.
- **Favourites:** a gold ★ on a tile marks a favourite. Hover over a tile and click the ☆ in its corner to add it, or click the gold ★ to remove it. The right-click menu has **Add to Favorites** / **Remove from Favorites** too. Favourites can also be changed through **Edit profile** on the Profile page; it's the same list.
- **Click a tile** to open its details page.
- **Buttons:** Play (or Install), Refresh, Open folder, Back, Uninstall.
- **Right-click menu:** Play/Install, Details, Open file location, Uninstall.
- A green **▶ Playing** badge appears on a tile while that game is running.

### Game details page
- Large cover, title, launcher and installed status, with a clear **banner** of the game's art across the top. Shadows and a soft panel keep the text over it readable. Banners come from:
  - **Steam:** Steam's hero picture.
  - **Epic:** Epic's wide art, downloaded the first time you open that game's details page, then kept in `ArtCache\Epic`.
  - **Xbox:** the Microsoft Store's banner.
  - **Battlestate:** the Battlestate launcher's own key art, cut to banner shape and kept in `ArtCache\Banners`.
  - **Any game:** your own `GameArt` image (see below).
- **Play time cards:** total play time, last played, sessions, longest session, average session.
- A **"Last 14 days"** chart of play time per day.
- A note explaining where the numbers came from.
- Install folder, plus Play/Install, Favourite, Open folder, Uninstall and Back.
- Updates live while the game is running.

### Profile page
Open it from **Menu › Profile**, the **Profile** button on Home, or by clicking your name in the top-right corner. It opens as a view; nothing on it can be changed until you click **Edit profile**.
- **Edit profile:** shows the editing tools. Your changes are only saved when you click **Save changes**; **Cancel** throws them away. Leaving the page while editing asks first.
  - **Name:** rename the profile (not empty, and not the same as another profile).
  - **Change background** puts a photo of your choice behind the whole Profile page, with a light tint in your theme's colour so text stays readable. The whole photo is kept (a large one is made smaller, up to 2560 x 1600) and always shown in full, centred, at any window size: it's never zoomed in or cut off. Any space around it is filled with a blurred copy of the same photo. Once saved, a copy is kept in your profile's folder (`background.jpg`). **Remove background** takes it off again.
  - **Change picture** lets you pick any image (JPG, PNG, BMP, GIF). It's cropped to a square from the middle, and once saved a small copy is kept in your profile's folder; your original file isn't touched. The picture replaces the coloured letter everywhere: the corner badge, the sign-in screen and the Profile page. **Remove picture** brings the letter back.
  - **Favourite games:** **+ Add favourite** opens a searchable list of your games (installed ones first), and the **x** on a tile takes it out. The same favourites can also be changed on the Games page and on a game's details page.
  - **Password:** set, change or remove it (the current password is needed to change or remove one). **Save password** applies it straight away.
  - **Delete this profile** (asks first; removes its favourites, play time, picture and settings).
- **Stats:** total play time, games played, sessions, last 30 days, most played game and favourite launcher, plus your top 5 most played games (click one for its details).
- **Favourite games:** your favourites as cover tiles; click one for its details. They're marked with a gold ★ on the Games page.
- **Switch profile** is on this page too. Settings › Profile has a button that opens this page.

### Stats page
- **Totals:** total play time, games played, sessions, last 7 days, last 30 days, average per game.
- **Last 30 days** chart across all games.
- **By launcher:** time per launcher with bars.
- **Most played:** your top 10 with covers. Click one to open its details.

### Installing, uninstalling and folders
- **Install** a game you own but haven't installed: opens Steam's or Epic's own install screen, or the game's page in Battle.net.
- **Uninstall:** asks you first, then hands over to the game's launcher or uninstaller, which asks again. The app never deletes game files itself.
  - Steam: Steam's uninstall prompt
  - Battle.net, Battlestate, Rockstar and custom games: the game's own uninstaller
  - Star Citizen: opens the RSI Launcher (Settings › Games › Uninstall)
  - Epic: opens the Epic launcher (Epic doesn't let other apps uninstall)
  - Xbox: opens Windows Settings › Installed apps
- **Open file location:** opens the game's install folder in File Explorer, with the program file highlighted when known.
- After an uninstall, the list rescans when you switch back to the app.

### Settings (saved per profile)
- **Profile:** signed-in name, set / change / remove password, delete profile, switch profile.
- **Appearance:** 43 themes, each shown with a strip of its colours, accent colour, window size.
  - **Classic:** Dark, Light, Midnight, Ocean, Forest, Sunset, Grape, Sand, High contrast. These use the accent swatch you pick.
  - **Dark colour combinations:** Cyberpunk, Synthwave, Nightshade, Arctic, Royal, Deep sea, Emerald, Toxic, Crimson, Ember, Coffee, Rose gold, Aurora, Galaxy, Sapphire, Tropical, Volcano, Matrix, Arcade, Camo, Wine, Steel.
  - **Light colour combinations:** Mint, Sky, Lavender, Peach, Bubblegum, Lemon, Cotton candy, Seafoam, Latte, Cherry blossom, Cloud, Citrus.
  - Colour-combination themes bring their own accent and Welcome-name colours. Picking an accent swatch replaces the theme's accent; switching back to a classic theme brings back the swatch you had.
- **Colours:** change any of 16 interface colours with a colour picker or hex code, each with its own Reset.
- **Game tiles:** tile size, show names under covers.
- **Launch behaviour:** after starting a game (stay open / minimise / close), page shown at startup.
  - **Start with Windows:** opens the app when you sign in to Windows, optionally minimised on the taskbar, so play time tracking never misses a session.
    - It's added to your Windows user's start-up list, the same one shown in Task Manager › Startup apps. Turning it off there also shows as off here.
    - It applies to every profile on this PC. **Reset to defaults** doesn't change it.
    - If you move `GameLauncher.exe`, the entry follows the next time you open it.
- **Launchers:** show or hide each launcher (hides its games everywhere), default filter on the Games page.
- **Application:** version, and **Open my data folder** (where your profiles, `GameArt` and `CustomGames.json` are).
  - **Tell me when a new version is available** (on by default, saved per profile). When there's a newer release, a notice appears at the top of the window. **Download** opens the release page in your browser, and **Later** hides the notice until the app next starts. The app never downloads or installs an update itself: close it, then replace `GameLauncher.exe` with the new one.
- **Reset to defaults.**

---

## Where your games come from

The app scans your PC in the background each time it starts, and when you press **Refresh**.

**Refresh** does a fuller pass than the start-up scan:
1. Saves the play time tracker's current figures, then rescans every launcher's play time and history.
2. Looks online for covers that are still missing, and downloads the ones it finds:
   - Steam games use their own Steam number.
   - Other games are looked up by name on the Steam store and the Microsoft Store. A cover is used only when the name matches exactly.
   - Xbox games the Store had no cover for are tried again.
   - Test and beta branches (for example "Starbound - Unstable", "(Beta)", "PTR") use the main game's cover, since stores publish none for them.
3. Shows what it did next to the game count, for example "Refreshed: play time updated, 2 new covers found".

Found covers are kept in `ArtCache\Steam` and `ArtCache\Search`, so later starts reuse them. Your own `GameArt` images always come first.

| Launcher | Installed games | Games you own but haven't installed | Cover art |
|---|---|---|---|
| **Steam** | `steamapps\appmanifest_*.acf` in every Steam library | Steam's app cache (`appcache\appinfo.vdf` + `librarycache`) | Steam's local library cache |
| **Epic Games** | Epic launcher manifests (`ProgramData\Epic\...\Manifests`) | Epic's library file (`catcache.bin`) | Downloaded once from Epic's image servers, kept in `ArtCache\Epic` |
| **Xbox** | Each drive's `.GamingRoot` folders (e.g. `C:\`, `D:\`, `E:\XboxGames`), read from each game's `appxmanifest.xml` | — | The same game's Steam or Epic cover if you have one, otherwise the Microsoft Store's poster and banner (downloaded once, kept in `ArtCache\Xbox`); the game's own logo if neither exists |
| **EA app** | Games the EA app installed (their uninstaller is in `Common Files\EAInstaller`) | Every game installed through EA / Origin on this PC (`HKLM\SOFTWARE\WOW6432Node\Origin Games` and `C:\ProgramData\EA Desktop\InstallData`). EA Play subscription titles are left out. Install opens the EA app. | The same game's official cover and banner from Steam or the Microsoft Store, downloaded once (kept in `ArtCache\EA`) |
| **Battle.net** | Windows "Apps & features" list | Battle.net's settings file (`%APPDATA%\Battle.net\Battle.net.config`), which lists every game played or installed through Battle.net on this PC | The same game's official cover and banner from Steam or the Microsoft Store (Diablo III and IV, Call of Duty titles, Overwatch 2), downloaded once (kept in `ArtCache\BattleNet`). World of Warcraft (and Classic / Classic Era), StarCraft II, Hearthstone, Diablo Immortal, StarCraft: Remastered, Warcraft III: Reforged and Warcraft Rumble covers are made from Blizzard's official logos; Diablo II: Resurrected and Heroes of the Storm use their Microsoft Store covers, Call of Duty: Vanguard and Crash Bandicoot 4 their Steam covers. Otherwise the `GameArt` folder |
| **Battlestate Games** | Windows "Apps & features" list | — | Made from the Battlestate launcher's own artwork and logos (kept in `ArtCache\Covers`) |
| **Rockstar Games** | The launcher's registry keys and the "Apps & features" list; games start through the Rockstar Games Launcher | — | The cover and banner Rockstar publishes on Steam's image server, downloaded once (kept in `ArtCache\Rockstar`) |
| **RSI Launcher** | The **RSI Launcher** itself (from "Apps & features"), and **Star Citizen**, found in the launcher's library folder (`StarCitizen\<channel>\Bin64\StarCitizen.exe`, one entry per channel such as LIVE or PTU; a channel installed in more than one library shows once, using the copy played most recently, and its play time counts every copy's logs). Play opens the RSI Launcher, which signs you in. | — | Made from the RSI Launcher's own artwork (kept in `ArtCache\Covers`) |
| **Custom** | `CustomGames.json` | — | `GameArt` folder |

Notes:
- Xbox folders whose game is no longer installed for your account are skipped.
- Steam DLC, tools, soundtracks and test builds are left out.
- Steam rewrites its app cache only when it closes, so games added to your library since then show up after you close Steam once and press **Refresh**.

## Play time and history

Play time comes from several places. For each game, the **higher** figure is used, so time is never counted twice.

1. **This app's tracker.** Every 15 seconds while the app is open (even minimised), it checks which games are running: any program inside a game's install folder. This works however you start the game. It records total time, sessions and time per day for the signed-in profile.
2. **Steam:** total hours and last played (`localconfig.vdf`, read for every Steam account that has signed in on this PC; for each game the highest hours and latest date are used), plus every session from Steam's game log (`logs\gameprocess_log.txt`). Steam only knows hours for games played while signed in on a PC that synced them, so a game played only on another PC may show less until Steam updates this PC's records.
3. **Games' and launchers' own logs:**
   - **Battlestate Games titles:** a log folder per session (full history)
   - **Rockstar Games Launcher:** each game it starts and when it closes (`Documents\Rockstar Games\Launcher\launcher*.log`)
   - **Star Citizen:** each channel's game logs and backups
   - **World of Warcraft:** latest session only
   - **Battle.net:** the last-played date of every game in Battle.net's settings file (installed or not; no lengths)
   - **Unreal Engine 4/5 games:** timestamped session logs
   - **Unreal Engine 3 games:** "log file opened/closed" times in `Documents\My Games`
   - **Unity games:** last played dates only (no lengths)
   - **Epic launcher:** launch dates only (no lengths)

Games that leave no records (most Xbox games and some Epic games) are tracked by the app from the moment you start using it. **Epic and Xbox don't save play time on the PC at all**, so their games can't show time from before the app was used; the details page says so.

**If play time looks wrong on a PC,** open `GameScan.log` (Settings › Application › Open my data folder). After each scan it lists, per launcher, how many installed games have a recorded history, how many have this app's tracking and how many have nothing yet, plus what was found in Steam's records (folder, account files, number of games with play time).

## Using the app on another computer

The app folder contains **only the program**. Everything personal is kept in **your data folder** on this PC, for your Windows user only:

```
%LOCALAPPDATA%\GameLauncher      (e.g. C:\Users\<you>\AppData\Local\GameLauncher)
```

Before the app was renamed, this folder was `%LOCALAPPDATA%\TestInterface`. The first time `GameLauncher.exe` starts, it moves that folder to the new name, so all your data carries over.

So when you copy the app folder (or the zip from `Build.ps1 -Zip`) to someone else's computer, **none of your information goes with it**: no profiles, passwords, settings, favourites, play time, game list, covers, custom games or logs.

On the other computer, the app behaves exactly like **a first run**:
1. "Create your first profile".
2. A full scan of **that computer's** launchers and games.
3. Play time and history from **that computer's** Steam records and game logs, plus whatever the app tracks there from then on.

Your own data stays on your PC, untouched. Each Windows user on a shared PC also gets their own separate data. **Settings › Application › Open my data folder** opens it.

---

---

## Customising

Your own covers and games are part of your data, so they're in your data folder. Use **Settings › Application › Open my data folder** to get there.

### Cover art – `GameArt` folder
Put a `.jpg`, `.jpeg` or `.png` in `GameArt` (in your data folder), named exactly like the game, to replace its cover. Characters Windows doesn't allow in file names (such as `:`) are simply left out:

| Game name | File name |
|---|---|
| `My Game 2` | `My Game 2.jpg` |
| `My Game: Special Edition` | `My Game Special Edition.png` |

Press **Refresh** afterwards. Portrait images around 600 × 900 look best.

**Details-page banner:** add a wide image named like the game plus ` hero` (e.g. `My Game 2 hero.jpg`) and it's shown across the top of that game's details page, replacing any other banner. Wide images around 1920 × 620 look best.

### Adding games yourself – `CustomGames.json`
For games the scan can't find, create or edit `CustomGames.json` in your data folder:

```json
[
  {
    "Name": "My Game",
    "Path": "C:\\Games\\MyGame\\game.exe",
    "Image": "C:\\Games\\MyGame\\cover.jpg"
  },
  {
    "Name": "RSI Launcher",
    "Path": "C:\\Path\\To\\RSI Launcher.exe",
    "Source": "RSI"
  }
]
```

- `Name` and `Path` are required. Use double backslashes in paths.
- `Source` is optional (default `Custom`) and decides which side button shows the game. Use `RSI` for the RSI Launcher button. Star Citizen and the RSI Launcher are found automatically. A game you add here with the same name as an automatic one replaces it.
- `Image` is optional. A file in `GameArt` works too.

### Welcome font – `Fonts` folder
The font is part of the app's look, so it stays in the **app folder**. Put a `.ttf` or `.otf` file in `Fonts` and rebuild: it's used for the Home greeting and the sign-in screen headings. With no font there, Bahnschrift (built into Windows) is used. (The `.exe` copies its packed font to `AppFonts` in your data folder each time it starts, because Windows can only load fonts from files.)

### Colours and themes
Settings › Appearance and Settings › Colours. Colours are saved per profile. The window's title bar follows the **Window background** and text colours, so it blends in with the app. On Windows 10 it only switches between dark and light.

---

## Files and folders

### Program files
The shared app is just `GameLauncher.exe`. The other files are its source, in your working copy only, and they're packed into the `.exe` when you build it.

| File | What it does |
|---|---|
| `GameLauncher.exe` | The whole app, with everything below packed inside (no console window) |
| `AppIcon.ico` | The app's icon (executable, window and taskbar) |
| `Build\Build.ps1` | Builds `GameLauncher.exe` (and optionally a zip) |
| `Build\Launcher.cs` | Source code of `GameLauncher.exe` |
| `Build\New-AppIcon.ps1` | Makes `AppIcon.ico` |
| `Main.ps1` | Starts the app; the Games, details, Stats and Home pages; play time tracking; loading and launching |
| `MainWindow.xaml` | The window layout, styles and theme colours |
| `GameLibrary.ps1` | Finds games, covers and play history for every launcher (includes small compiled C# helpers) |
| `Settings.ps1` | The Settings page: themes, colours, tiles, launchers, saving and loading |
| `Profiles.ps1` | Profiles, sign-in screen, passwords, staying signed in |
| `Fonts\` | Font for the welcome greeting and sign-in headings |

### Your data – `%LOCALAPPDATA%\GameLauncher` (this PC and Windows user only)
| File / folder | What's in it |
|---|---|
| `Profiles\profiles.json` | List of profiles (names, colours, password hashes) |
| `Profiles\session.json` | Who is signed in |
| `Profiles\<id>\Settings.json` | That profile's settings |
| `Profiles\<id>\Favorites.json` | That profile's favourites |
| `Profiles\<id>\PlayTime.json` | That profile's tracked play time, sessions and time per day (last 90 days) |
| `Profiles\<id>\avatar.png` | That profile's picture (256 x 256), if one was chosen |
| `Profiles\<id>\background.jpg` | That profile's background photo (up to 2560 x 1600), if one was chosen |
| `CustomGames.json` | Games you added yourself |
| `GameArt\` | Your own cover images |

### Generated, also in your data folder (safe to delete; rebuilt automatically)
| File / folder | What's in it |
|---|---|
| `ArtCache\games.json` | The last scan, so the Games page fills in instantly |
| `ArtCache\Thumbs\` | Small copies of covers, for fast loading |
| `ArtCache\Epic\` | Epic covers downloaded from Epic's servers |
| `ArtCache\Xbox\` | Xbox covers and banners downloaded from the Microsoft Store |
| `ArtCache\Banners\` | Banners cut from launcher art on your PC (Battlestate games) |
| `GameScan.log` | What the last fresh scan found: games per launcher, each step and how long it took, the RSI / Battlestate / Rockstar games with their cover files, and any problems |
| `Launcher.log` | Only appears if `GameLauncher.exe` ran into a problem |
| `AppFonts\` | The welcome font, copied out of the `.exe` each time it starts |

---

## Privacy and security

- **Everything stays on your PC**, in your own Windows user's data folder. Copying or sharing the app folder never includes it. The app uses the internet for two things: looking for a new version, and downloading cover images, once each, for games that have no cover on your PC:
  - **New version check:** after you sign in, and once a day while the app stays open, it asks GitHub (`api.github.com`) for the newest release. The request carries only the app's name, nothing about you, your PC or your games, though GitHub sees your IP address, as any website does. Turn it off in **Settings › Application**.
  - **Epic games:** from Epic's own image servers (`epicgames.com` / `unrealengine.com`). Banners are only downloaded when you open a game's details page.
  - **Rockstar games:** from Steam's image server (`cdn.cloudflare.steamstatic.com`), where Rockstar publishes them. The app sends only the game's Steam number.
  - **Battle.net and EA games:** from Steam's image server or the Microsoft Store (whichever has the game). The logos for Blizzard-only games (WoW, StarCraft, Hearthstone, Diablo Immortal, Warcraft) come from Blizzard's own image server (`blz-contentstack-images.akamaized.net`).
  - **Xbox games:** from Microsoft's Store catalogue (`displaycatalog.mp.microsoft.com`, images from `store-images.s-microsoft.com`). The app sends only the game's package name.
  - **Refresh's cover search** (only when you press **Refresh**, and only for games still without a cover): the game's name is sent to the Steam store's search (`store.steampowered.com`) and the Microsoft Store's search (`displaycatalog.mp.microsoft.com`). Covers come from those stores' image servers.
- **Passwords** are stored only as salted PBKDF2-SHA256 hashes (200,000 iterations). The password itself is never saved.
- A profile password is a **lock on the app, not encryption**. Anyone with access to your Windows account can still open the files in your data folder's `Profiles\`.
- While a password-protected profile **stays signed in**, anyone opening the app gets in. Use **Switch profile** to lock it.
- The play time tracker only reads **which programs are running** (their file paths). It reads nothing else from them.
- Uninstalling always goes through the game's own launcher or uninstaller, after you confirm.
- **Found a security problem?** Please don't post its details in a public issue. See [SECURITY.md](https://github.com/Rdeezy1023/game-launcher-app/blob/main/SECURITY.md).

---

## Troubleshooting

| Problem | What to do |
|---|---|
| `GameLauncher.exe` shows an error or doesn't open | Open `Launcher.log` in your data folder (`%LOCALAPPDATA%\GameLauncher`); if it says the app's files are missing, rebuild it with `Build\Build.ps1` |
| A launcher's games are missing | Hover over the game count on the Games page for any error, or open `GameScan.log` in your data folder |
| New Steam library games don't appear | Close Steam completely once (it then saves its cache), then press **Refresh** |
| A game's cover is missing | Press **Refresh** to search for it online. If it's still missing (or wrong), add your own image to `GameArt` (see [Customising](#customising)) |
| Covers or the list look out of date | Press **Refresh**, or delete the `ArtCache` folder in your data folder and restart |
| Start completely fresh on this PC | Close the app and delete `%LOCALAPPDATA%\GameLauncher` (this removes all profiles, settings, favourites and play time) |
| Play time isn't counting | The app must be open (minimised is fine). Turn on **Settings › Start with Windows** so it always is. Make sure the game's install folder is known: check **Open folder** |
| Forgot a profile password | In your data folder, remove that profile's `Hash`/`Salt` values from `Profiles\profiles.json`, or delete its entry |

---

## Known limitations

- **Xbox** and **Battle.net** owned-but-not-installed games can't be shown; those launchers keep your library online only.
- **Epic** doesn't allow other apps to uninstall its games, so the app opens the Epic launcher instead.
- Play time from before you started using the app is only available where a game or launcher left logs (see [Play time and history](#play-time-and-history)).
- **Unity games** and **Epic launches** only provide dates, not session lengths.
- Steam's app cache format is undocumented; a future Steam update could reduce the not-installed Steam games shown.

## Reporting bugs and suggestions

Found a bug, or have an idea? [Open an issue](https://github.com/Rdeezy1023/game-launcher-app/issues/new). See [CONTRIBUTING.md](https://github.com/Rdeezy1023/game-launcher-app/blob/main/CONTRIBUTING.md) for what to include and how to keep personal information out of logs. Code contributions (pull requests) aren't accepted at the moment.

## License

Copyright © 2026 Rodney Easterling. All rights reserved. You may view the source here and download and run the released app for your own personal use, but not copy, change or redistribute it without permission. See [LICENSE](https://github.com/Rdeezy1023/game-launcher-app/blob/main/LICENSE) for the full terms.

The greeting font, Kaushan Script, is not covered by this: it's licensed separately under the SIL Open Font License 1.1 (`Fonts\OFL.txt`).

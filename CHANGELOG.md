# Changelog

All notable changes to the app, newest first. Each version lists **Added**, **Changed**, **Removed** and **Fixed** where relevant. Versions 1.0 to 1.7 were released as **Test Interface** (`TestInterface.exe`); their entries keep the names used at the time.

| Version | Date | Highlights |
|---|---|---|
| [1.9](#19--2027-01-01) | 2027-01-01 | A notice when a new version is available |
| [1.8.1](#181--2027-01-01) | 2027-01-01 | App files no longer scrambled inside the `.exe`, after Microsoft Defender removed 1.8.0 as a suspected trojan |
| [1.8](#18--2026-12-18) | 2026-12-18 | Renamed to Game Launcher (`GameLauncher.exe`); favourites can be changed on the Games page again |
| [1.7](#17--2026-11-29) | 2026-11-29 | Refresh updates play time and finds missing covers online; Star Citizen on two drives merged; publisher details |
| [1.6](#16--2026-11-20) | 2026-11-20 | Rockstar Games Launcher games; whole app packed into the `.exe`; 34 new themes |
| [1.5](#15--2026-11-20) | 2026-11-20 | All personal data kept outside the app folder; a copied app starts like a first run |
| [1.4](#14--2026-11-20) | 2026-11-20 | Favourites and tracked play time kept per computer (replaced in 1.5) |
| [1.3](#13--2026-11-20) | 2026-11-20 | Packaged as `TestInterface.exe` with an icon and a build script |
| [1.2](#12--2026-11-20) | 2026-11-20 | Play time tracking, game details page, Stats page, play history from launcher and game logs, faster loading, rounded buttons |
| [1.1](#11--2026-11-19) | 2026-11-19 | Owned-but-not-installed games, uninstall, open file location, themes and colours, custom font, more covers |
| [1.0](#10--2026-11-18) | 2026-11-18 | First release: game detection, cover tiles, launcher filters, favourites, settings, profiles |

---

## 1.9 – 2027-01-01

### Added
- **New version notice:** after you sign in, and once a day while it stays open, the app asks GitHub for the newest release. If there's a newer one, a notice at the top of the window offers **Download** (opens the release page in your browser) or **Later** (hides it until the app next starts). Nothing is downloaded or installed automatically.
- **Settings › Application › Tell me when a new version is available** turns the check off for your profile. The line below it says whether you have the latest version.

---

## 1.8.1 – 2027-01-01

### Changed
- **The app's files are stored openly inside `GameLauncher.exe`** instead of compressed and scrambled. Microsoft Defender had removed 1.8.0 as a suspected trojan (`Bearfoos.A!ml`, `Wacatac.B!ml`); hidden scripts run from memory are a likely reason. The `.exe` is larger as a result (about 640 KB instead of 210 KB). Nothing else in the app changed.

---

## 1.8 – 2026-12-18

### Added
- **Favourite games from the Games page again**, as well as through Edit profile (both change the same list):
  - Hover over a tile and click the ☆ in its top-right corner to add it to your favourites; click a favourite's gold ★ to remove it. Clicking the star doesn't open the game's details.
  - The right-click menu on a tile has **Add to Favorites** / **Remove from Favorites**.
  - A game's details page has the **Add to Favorites** / **Unfavorite** button again.

### Changed
- Settings › Application shows **Version 1.8**.
- **Renamed from Test Interface to Game Launcher.** The program is now `GameLauncher.exe`, the zip is `GameLauncher-<version>.zip`, and the app's name on the Home and Settings pages and in the file's details is Game Launcher.
- **Your data moves along by itself:** the data folder is now `%LOCALAPPDATA%\GameLauncher`. The first time the renamed app starts, it moves the old `%LOCALAPPDATA%\TestInterface` folder there, with all profiles, settings, favourites, play time and covers. If Windows won't let it move (a file in it is open), it copies it and leaves the old folder in place.
- **Start with Windows carries over:** an old "TestInterface" start-up entry is replaced with a "GameLauncher" one pointing at the new program, keeping whether it starts minimised and whether it was turned off in Task Manager.
- The old and new programs can't run at the same time, so the data is never moved while the old app is using it.

---

## 1.7 – 2026-11-29

### Added
- **Refresh does more:**
  - It first saves the play time tracker's current figures, then rescans every launcher's play time and history.
  - It looks online for any game that still has no cover, and downloads the cover when it finds one:
    - Steam games use their own Steam number.
    - Other games are looked up by name on the Steam store and the Microsoft Store. A cover is used only when the name matches exactly.
    - Xbox games the Store had no cover for before are tried again.
  - The game count shows "refreshing (play time, covers)..." while it runs, then what it did, for example "Refreshed: play time updated, 2 new covers found".
  - Found covers are kept in `ArtCache\Steam` and `ArtCache\Search`. Later starts reuse them without downloading.
- **Test and beta branches use the main game's cover:** stores publish no pictures for branches such as "Starbound - Unstable", "(Beta)", "Public Test Server", "PTR" or "Playtest". They now take the main game's cover and banner: from your library if the main game is in it, otherwise found by Refresh.
- **Publisher details:** `TestInterface.exe` lists Rodney Easterling as its company and copyright holder (Properties › Details). The bottom of the Settings page shows the publisher and copyright too.
- `GameScan.log` lists each Battle.net / EA / RSI / Battlestate / Rockstar game's play history, and every Star Citizen install folder.
- **Covers for more Battle.net games**, whether you own them or not:
  - **Hearthstone, Diablo Immortal, StarCraft: Remastered, Warcraft III: Reforged and Warcraft Rumble:** made from each game's official logo on Blizzard's site.
  - **Heroes of the Storm:** its Microsoft Store cover and banner.
  - **Call of Duty: Vanguard and Crash Bandicoot 4:** their Steam covers and banners.
  - More of the names Battle.net's settings file uses for Hearthstone and Heroes of the Storm are recognised.
- **Start with Windows** (Settings › Launch behaviour): opens the app when you sign in to Windows, optionally minimised on the taskbar, so play time tracking is always running.
  - It uses your Windows user's start-up list, so it also appears in Task Manager › Startup apps, and turning it off there shows here.
  - If `TestInterface.exe` is moved, the entry is pointed at its new place the next time it opens.

### Changed
- Settings › Application shows **Version 1.7**.
- **New greeting font: Kaushan Script** (SIL Open Font License, `Fonts\OFL.txt`), a free brush script that may be shared. It replaces Awesome, which is licensed for personal use only, so the app can be shared and published openly. The app now uses only the font packed in its own `.exe`, even if an older version's font is still in the data folder's `AppFonts`.

### Fixed
- The details page's **Last played** shows "Today" and "Yesterday" with a capital letter.
- The details page's note on where the play time came from (e.g. "Steam recorded ...") sits on a solid panel with brighter text, so it's easy to read over a bright banner. The launcher and status line under the title ("Steam - Installed") sits on a solid pill for the same reason.
- The play time note says "1 session", not "1 sessions".
- **Bar charts** (a game's last 14 days, the Stats page's 30 days): a day's time shows the moment you hover anywhere over its column, including the day label and empty days, and stays up while you hover. The bar dims slightly to show which day it is.
- The details page's **Installed in** shows the folder the way it's really written on disk (e.g. `E:\Program Files (x86)\Steam\...`), with a capital drive letter, instead of the all-lower-case form some launchers store.
- **Star Citizen installed in two places** (for example an old copy on C: and the current one on D:) now shows as one game, instead of two tiles with the same name whose play time got mixed up. The tile uses the copy played most recently. Its play time counts the logs of every copy, and a log copied along with a moved install counts once.

---

## 1.6 – 2026-11-20

### Added
- **Rockstar Games Launcher games:** installed games are found from the launcher's registry keys and the Windows "Apps & features" list. They start through the Rockstar Games Launcher, and support uninstall (the game's own uninstaller) and Open file location.
- **Play history from the Rockstar Games Launcher's logs:** each launch and when the game closed. Launches of a game's Steam copy stay with Steam.
- **Rockstar Games** side button, Settings › Launchers checkbox and default filter option.
- **34 new preset themes** (43 in all), in groups in the Theme box, each with a strip of its colours:
  - **Dark colour combinations:** Cyberpunk, Synthwave, Nightshade, Arctic, Royal, Deep sea, Emerald, Toxic, Crimson, Ember, Coffee, Rose gold, Aurora, Galaxy, Sapphire, Tropical, Volcano, Matrix, Arcade, Camo, Wine, Steel.
  - **Light colour combinations:** Mint, Sky, Lavender, Peach, Bubblegum, Lemon, Cotton candy, Seafoam, Latte, Cherry blossom, Cloud, Citrus.
  - These bring their own accent and Welcome-name colours. Picking an accent swatch still replaces the theme's accent, and returning to a classic theme brings back your swatch.
  - Every theme was checked for readable text and button contrast.
- **Covers and banners for Xbox games:** Xbox games that only had a small square logo now get a proper cover.
  - If you have the same game on Steam or Epic, that cover (and banner) is used.
  - Otherwise the app looks up the game's official poster and wide banner in Microsoft's Store catalogue. Each is downloaded once and kept in `ArtCache\Xbox`, and games installed later are covered automatically.
  - Your own `GameArt` images still take priority.
- **Built-in covers that work on any PC**, without the `GameArt` folder (your own `GameArt` images still come first):
  - **Escape from Tarkov and Arena:** made from the Battlestate launcher's key art and logos.
  - **Star Citizen and the RSI Launcher:** made from the RSI Launcher's own backgrounds and logo.
  - **Rockstar games** (GTA III, Vice City, San Andreas, GTA V, RDR2 and more): the cover and banner Rockstar publishes on Steam's image server, downloaded once.
- **Profile page** (Menu › Profile, the Profile button on Home, or click your name in the corner):
  - **Background photo** behind the whole Profile page, changed or removed through Edit profile. The whole photo is always shown in full, at any window size (never zoomed in or cut off), with a blurred copy of it filling the space around it and a light tint so text stays readable.
  - **Profile picture** from any image you choose, cropped to a square and saved in your profile's folder. It replaces the letter circle on the corner badge, the sign-in screen and the Profile page.
  - **Stats:** total play time, games played, sessions, last 30 days, most played game, favourite launcher and your top 5.
  - **Favourite games** as cover tiles, with **+ Add favourite** (a searchable list of your games) and an **x** on each tile to remove it.
  - Switch profile and Profile settings buttons.
  - **Everything about a profile is changed only through Edit profile:**
    - The password and **Delete this profile** moved there from Settings › Profile, which now has an **Open Profile page** button.
    - The ★ on game tiles only marks favourites now (it can't be clicked).
    - The right-click menu's and details page's favourite options were removed.
  - **Edit profile:** the page is view-only until you click it. Then you can rename the profile, change or remove the picture, and add or remove favourite games; nothing is saved until **Save changes** (**Cancel** throws it away, and leaving the page asks first).
- **More reliable Steam play time on other PCs:**
  - Every Steam account that has signed in on the PC is read, not just the last one; each game uses the highest hours and latest date.
  - Steam's settings file is now read by following its real structure, so games whose records Steam nests more deeply are no longer skipped.
  - The file is read even while Steam has it open.
- **Battle.net:**
  - **Last-played dates** for every Battle.net game, installed or not, from Battle.net's settings file. Games with only a date show "play time not recorded" instead of "played under a minute".
  - **StarCraft II** (and similar games whose registered program is a small starter in a side folder) is now tracked while it runs: the app watches the whole install folder.
- A fresh scan that found the same games now also updates where each game's play history came from (the details page note could show an old source).
- **`GameScan.log` shows where play time came from:** per launcher, games with a recorded history / with this app's tracking / with nothing yet, plus what was found in Steam's records.
- The details page now says when a launcher (Epic, Xbox) keeps no play time on the PC, so earlier hours can't be shown.
- Removed the **Details** button from the Games page: clicking a tile opens its details (right-click › Details still works too).
- Clicking your name in the corner now opens the Profile page. **Switch profile** is on the Profile page, in the Menu and in Settings.
- **EA app games:**
  - **Installed:** games the EA app installed (e.g. SimCity, Peggle), with Play, Open file location and Uninstall (the game's own EA uninstaller).
  - **Owned but not installed:** every game installed through EA / Origin on this PC (Battlefield, Command & Conquer, Need for Speed and more). EA Play subscription titles are left out. **Install** opens the EA app.
  - Official covers and banners from the same game's Steam or Microsoft Store page, downloaded once (kept in `ArtCache\EA`).
  - New **EA app** side button, Settings › Launchers checkbox and default-filter option.
- **Battle.net games you own but haven't installed:** taken from Battle.net's settings file, which lists every game played or installed through Battle.net on this PC (Diablo, Call of Duty, World of Warcraft, Overwatch and more).
  - They show faded, like Steam and Epic games you haven't installed.
  - **Install** opens the game's page in Battle.net.
  - **Covers and banners:** the official ones from the same game's Steam page (Diablo IV, Call of Duty, Overwatch 2) or Microsoft Store page (Diablo III, Modern Warfare (2019), Black Ops titles). Downloaded once, kept in `ArtCache\BattleNet`.
  - **World of Warcraft Classic / Classic Era:** a cover made from Blizzard's official WoW Classic logo, downloaded once from Blizzard's own site.
  - **World of Warcraft** and **StarCraft II:** covers made from Blizzard's official logos. **Diablo II: Resurrected:** its Microsoft Store cover and banner.
- **The RSI Launcher is found automatically** (no `CustomGames.json` entry needed). An entry you add yourself with the same name replaces it.
- **Clearer refresh problems:**
  - If refreshing the game list fails while the last list is on screen, the game count says so (hover for details) instead of failing silently.
  - A refresh taking longer than 20 seconds shows which step it's on.
  - `GameScan.log` now records every fresh scan in detail.
- **Star Citizen under RSI Launcher:** found automatically in the RSI Launcher's library folder, one entry per channel (LIVE, PTU, ...).
  - Play opens the RSI Launcher, which signs you in. Uninstall opens it too.
  - Open file location highlights `StarCitizen.exe`.
  - Play history comes from that channel's game logs. When Star Citizen is listed, the RSI Launcher's own tile no longer counts Star Citizen's time, so it isn't shown twice.
- **More details-page banners:**
  - **Epic games:** Epic's wide art, downloaded the first time you open a game's details page (not for your whole library at once), then kept in `ArtCache\Epic`.
  - **Battlestate games** (Escape from Tarkov, Arena): the Battlestate launcher's own key art, cut to banner shape. Nothing is downloaded.
- Banners show **clear and bright**. The title, headings and source note have shadows or a soft panel behind them, so they stay readable over busy art.
- The Battlestate banners are cut around the characters.
- **Title bar in the app's colours:** the bar at the top of the window (icon, minimise / maximise / close) takes the theme's window background and text colours and changes along with the theme or custom colours. Windows 10 gets a matching dark or light bar.
- **Details-page banners from `GameArt`:** an image named `<game> hero.jpg` (or `.png`) becomes the banner on that game's details page, for any launcher.

### Changed
- **The whole app is packed inside `TestInterface.exe`:** scripts, window layout, icon and font are compressed and scrambled inside the `.exe` and unpacked into memory at start-up. The `.exe` works on its own in any folder and ignores loose files next to it, so the shared scripts can't be casually opened or edited. Rebuild after changing any app file.
- The zip from `Build.ps1 -Zip` contains only `TestInterface.exe`, `README.md` and `CHANGELOG.md`.
- The `.exe` copies its packed font to `AppFonts` in the data folder at start-up (Windows loads fonts only from files).
- Settings › Application shows **Version 1.6**.

---

## 1.5 – 2026-11-20

### Changed
- **All personal data now lives in `%LOCALAPPDATA%\TestInterface`**, on the current PC and for the current Windows user only: profiles, passwords, settings, favourites, play time, the saved game list, cover copies, downloaded covers, `GameArt`, `CustomGames.json` and logs. The app folder holds only the program.
- **A copied app folder starts like a first run** on another computer: no profiles, then a full scan of that computer's launchers, games and play history.
- Existing data was moved to the data folder once. The app never reads data from the app folder.
- The zip from `Build.ps1 -Zip` contains the program only.
- `TestInterface.exe` writes `Launcher.log` to the data folder.
- Settings › Application shows **Version 1.5**.

### Added
- **Settings › Application › Open my data folder** button.

### Removed
- The per-computer subfolders and per-computer saved game list from 1.4 (no longer needed).
- Adopting old favourites/settings files left in the app folder from before profiles existed.

---

## 1.4 – 2026-11-20

### Changed
- Favourites and tracked play time stored per computer, so a copied app folder started them fresh on another PC. (Superseded by 1.5.)
- The saved game list stored per computer.
- Settings › Application shows **Version 1.4**.

---

## 1.3 – 2026-11-20

### Added
- **`TestInterface.exe`:** starts the app with no console window by running the scripts inside itself (Windows PowerShell 5.1 engine). Only one copy runs at a time; problems are written to `Launcher.log`.
- **App icon** (`AppIcon.ico`): a game controller on a rounded square, used for the `.exe`, the window and the taskbar.
- **Build script** (`Build\Build.ps1`): compiles the `.exe` with the C# compiler included in Windows and stamps it with the app's version. `-Zip` creates a shareable zip.
- `Build\Launcher.cs` (the `.exe`'s source) and `Build\New-AppIcon.ps1` (makes the icon).

### Changed
- Settings › Application shows **Version 1.3**.

---

## 1.2 – 2026-11-20

### Added
- **Stats page** (Menu › Stats, or Stats on Home): total play time, games played, sessions, last 7 and 30 days, average per game, a 30-day chart, time per launcher and a clickable top 10.
- **Play history from game engine logs** for Epic and Xbox games: Unreal Engine (timed sessions), Unreal Engine 3 / `Documents\My Games` (timed sessions) and Unity (last played dates). Games installed from both Steam and another launcher use Steam's records only.
- **Play history from other launchers and games:** Battlestate Games titles (per-session logs), Star Citizen (game logs, under the RSI Launcher entry), World of Warcraft (latest session) and Epic launcher launches (dates only).
- **Steam hero banner** across the top of the details page; the title shadow adapts to light and dark themes.
- **Day-by-day history from Steam's game log** (`gameprocess_log.txt`): sessions, longest/average session and the 14-day chart for Steam games.
- **Game details page:** cover, launcher, play time cards (total, last played, sessions, longest, average), 14-day chart, install folder, and Play / Favourite / Open folder / Uninstall / Back. Opens from a tile click, the Details button or the right-click menu.
- **Session and daily tracking:** sessions, longest/last session, first played and time per day (90 days kept).
- **Recently played** side button (last 30 days) and a **Sort** box (Name, Most played, Recently played), saved per profile.
- **Play time tracker:** checks every 15 seconds which games are running and adds the time for the signed-in profile; imports Steam's recorded hours; shows a ▶ Playing badge, hover text and an info line.
- **Faster loading:** small cover copies, covers decoded in parallel, and the last scan remembered so games appear straight away while a fresh scan checks for changes.
- `README.md` and `CHANGELOG.md`.

### Changed
- **Rounded buttons** everywhere, with hover and pressed shading and a keyboard focus outline; side-list buttons rounded to match.
- **Clicking a tile** opens its details page (previously double-click launched the game).
- Play history from every source feeds the same totals, sorting and charts.
- Details page **Back** returns to the page it was opened from (Games or Stats).
- Games page bottom row gained a **Details** button; side-list buttons made slightly shorter so all ten fit.
- Settings › Application shows **Version 1.2**.

### Fixed
- **Recently played** count showing 0 after start-up: counts, filter and play-time sorting now refresh when new play data arrives.
- Steam's game log couldn't be read while Steam was running.
- Launch-only games no longer show "Played under a minute"; they say play time wasn't recorded.
- Some launcher rows on the Stats page had no name.
- Menu button text clipped by the rounded style.
- Steam folders shown with mixed slashes on the details page.

---

## 1.1 – 2026-11-19

### Added
- **Cover art for games without covers**, built from images already on the PC (launcher key art and logos, game package images, Steam covers of a game's main version), or added by the user in `GameArt`.
- **Covers for installed Epic games**, from Epic's library file (downloaded once from Epic's image servers).
- **Open file location** (button and right-click) for installed games, highlighting the program file when known.
- **Not installed** side button, also available as a default filter.
- **Games you own but haven't installed** from Steam (app cache) and Epic (library file), shown faded with an **Install** action and a "Show games I own but haven't installed" checkbox.
- **Uninstall** (button and right-click), handing over to Steam, the game's own uninstaller, the Epic launcher or Windows Settings after confirming.
- **Colours:** 9 preset themes and 16 customisable interface colours (colour picker, hex codes, per-colour Reset, Reset all).
- **Custom font** for the welcome greeting and sign-in headings, loaded from the `Fonts` folder.

### Changed
- Welcome greeting **centred and enlarged**; long names shrink to fit.
- Search and filtering made fast with hundreds of tiles (tiles are hidden/shown instead of rebuilt); tiles load in batches so the window doesn't freeze.
- Unavailable Uninstall/Open folder buttons are dimmed instead of turning white.
- Side list scrolls in the Small window size.

### Fixed
- Game names showing through faded covers.
- Steam paths with forward slashes not opening correctly in File Explorer.
- Games with a missing uninstaller or install folder now show a clear message.

---

## 1.0 – 2026-11-18

### Added
- **Animated Home greeting:** "Welcome back," and the signed-in profile's name fade and slide in, replaying each time Home appears.
- **Stay signed in** between app restarts (cleared by Switch profile or deleting the profile).
- **Profiles:** "Who's playing?" sign-in screen, optional passwords (salted PBKDF2-SHA256), separate favourites and settings per profile, corner badge, Switch profile, Settings › Profile.
- **Settings page:** theme, accent colour, window size, tile size, names under covers, after-launch behaviour, start page, show/hide launchers, default filter, Reset to defaults.
- **Favourites:** star on each tile, right-click menu, ★ Favorites side button.
- **Xbox games on every drive**, found via each drive's `.GamingRoot` file; folders for games no longer installed are skipped.
- **Launcher filter buttons** (All, Steam, Epic, Battle.net, RSI Launcher, Battlestate, Xbox) with counts; Battle.net and Battlestate games detected.
- **Custom games** via `CustomGames.json`, with optional cover and launcher grouping.
- **Cover-art tiles** instead of a text list (Steam library cache, Xbox logos, `GameArt` overrides).
- **Game detection:** Steam (all libraries), Epic, Xbox and custom games, with search, launching and Refresh.
- **Home page**, **Games page** and Menu navigation.
- Background scanning so the window never freezes; `GameScan.log`.

### Changed
- Window enlarged to fit the tile grid.
- The game list loads in the background as soon as the app starts.

### Fixed
- Xbox games not detected: detection now reads each game's `appxmanifest.xml` directly instead of Windows app lookups.
- Duplicate entries when started in 32-bit PowerShell: the app relaunches as 64-bit and de-duplicates the installed-programs list.
- Games whose registered program file had moved not being found.
- Scan speed: the registry is read directly and Xbox install checks are faster.

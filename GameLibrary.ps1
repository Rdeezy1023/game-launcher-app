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

# A real .NET class (not a PSCustomObject) so WPF can bind the tile picture to it,
# plus CoverLoader, which loads all the cover pictures quickly (see Add-GameImages)
if (-not ("GameEntry" -as [type])) {
    $wpfAssemblies = @(
        [System.Windows.Media.Imaging.BitmapImage].Assembly.Location,   # PresentationCore
        [System.Windows.Freezable].Assembly.Location,                   # WindowsBase
        [System.Windows.Markup.IUriContext].Assembly.Location           # System.Xaml
    )
    Add-Type -ReferencedAssemblies $wpfAssemblies -TypeDefinition @"
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Runtime.InteropServices;
using System.Security.Cryptography;
using System.Text;
using System.Windows.Media.Imaging;

// Lists the program files of everything running, so the play time tracker can tell which
// games are open. Uses the "limited information" access level, which also works for games
// running as administrator or protected by anti-cheat (reading the path only, nothing else).
public static class PlayTracker {
    [DllImport("kernel32.dll", SetLastError = true)]
    static extern IntPtr OpenProcess(uint access, bool inherit, int processId);
    [DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
    static extern bool QueryFullProcessImageName(IntPtr process, int flags, StringBuilder name, ref int size);
    [DllImport("kernel32.dll")]
    static extern bool CloseHandle(IntPtr handle);
    const uint QueryLimitedInformation = 0x1000;

    public static string[] RunningPaths() {
        var paths = new List<string>();
        foreach (var p in Process.GetProcesses()) {
            try {
                IntPtr h = OpenProcess(QueryLimitedInformation, false, p.Id);
                if (h == IntPtr.Zero) continue;
                try {
                    var sb = new StringBuilder(1024);
                    int size = sb.Capacity;
                    if (QueryFullProcessImageName(h, 0, sb, ref size)) paths.Add(sb.ToString());
                } finally { CloseHandle(h); }
            } catch { }
            finally { p.Dispose(); }
        }
        return paths.ToArray();
    }

    // For each game folder (ending in "\"), is any running program inside it?
    public static bool[] Running(string[] folders) {
        var paths = RunningPaths();
        var result = new bool[folders.Length];
        for (int i = 0; i < folders.Length; i++) {
            if (string.IsNullOrEmpty(folders[i])) continue;
            foreach (var p in paths) {
                if (p.StartsWith(folders[i], StringComparison.OrdinalIgnoreCase)) { result[i] = true; break; }
            }
        }
        return result;
    }
}

// Loads cover pictures. The first time, each cover is shrunk and saved as a small copy in
// the thumbnail folder; after that the small copy is loaded instead (much faster).
public static class CoverLoader {
    public static object[] Load(string[] arts, string thumbFolder) {
        var images = new object[arts.Length];
        if (!string.IsNullOrEmpty(thumbFolder)) Directory.CreateDirectory(thumbFolder);
        // Several pictures at once, one per processor core (frozen pictures work across threads)
        System.Threading.Tasks.Parallel.For(0, arts.Length, i => {
            using (var md5 = MD5.Create()) {
                try {
                    string art = arts[i];
                    if (string.IsNullOrEmpty(art) || !File.Exists(art)) return;
                    string thumb = null;
                    if (!string.IsNullOrEmpty(thumbFolder)) {
                        // The name includes the original's size and date, so a changed cover gets a new copy
                        var info = new FileInfo(art);
                        string key = info.FullName.ToLowerInvariant() + "|" + info.Length + "|" + info.LastWriteTimeUtc.Ticks;
                        var sb = new StringBuilder();
                        foreach (byte b in md5.ComputeHash(Encoding.UTF8.GetBytes(key))) sb.Append(b.ToString("x2"));
                        thumb = Path.Combine(thumbFolder, sb + ".jpg");
                    }
                    bool haveThumb = thumb != null && File.Exists(thumb);

                    var bmp = new BitmapImage();
                    bmp.BeginInit();
                    bmp.UriSource = new Uri(haveThumb ? thumb : art);
                    if (!haveThumb) bmp.DecodePixelWidth = 320;          // 2x the largest tile, so it stays sharp
                    bmp.CacheOption = BitmapCacheOption.OnLoad;          // read now so the file isn't kept open
                    bmp.EndInit();
                    bmp.Freeze();                                        // usable from the window's thread
                    images[i] = bmp;

                    if (thumb != null && !haveThumb) {
                        var encoder = new JpegBitmapEncoder { QualityLevel = 88 };
                        encoder.Frames.Add(BitmapFrame.Create(bmp));
                        using (var stream = File.Create(thumb)) encoder.Save(stream);
                    }
                } catch { }                                              // a broken image just shows the name tile
            }
        });
        return images;
    }
}

public class GameEntry : System.ComponentModel.INotifyPropertyChanged {
    public string Name { get; set; }
    public string Source { get; set; }
    public string Launch { get; set; }
    public string LaunchArgs { get; set; }      // arguments for Launch, if it needs any (Rockstar)
    public string Art { get; set; }
    public object Image { get; set; }

    // How to uninstall: a program/URI to start, its arguments, and a note shown before starting it
    public string Uninstall { get; set; }
    public string UninstallArgs { get; set; }
    public string UninstallNote { get; set; }

    // Games you own but haven't installed: IsInstalled is false and InstallTarget
    // opens the launcher's install screen. ArtUrl is a cover to download (Epic).
    private bool _isInstalled = true;
    public bool IsInstalled { get { return _isInstalled; } set { _isInstalled = value; } }
    public string InstallTarget { get; set; }
    public string ArtUrl { get; set; }

    // Where the game is installed (for "Open file location"); FileToSelect is highlighted in it if set
    public string InstallFolder { get; set; }
    public string FileToSelect { get; set; }

    // Wide banner picture for the details page (Steam's library_hero.jpg), if there is one
    public string HeroArt { get; set; }
    // Where to download HeroArt from when the details page opens, if it isn't saved yet (Epic)
    public string HeroUrl { get; set; }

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
    // Play time. Steam's own record (from Steam's files) and the time this app tracked;
    // PlayTimeText is what the tile/info bar shows, IsRunning shows a "Playing" badge.
    public double HistoryPlaySeconds { get; set; }
    public long HistoryLastPlayed { get; set; }          // Unix time (seconds)
    public double TrackedSeconds { get; set; }
    public long TrackedLastPlayed { get; set; }        // Unix time (seconds)

    // Play history found on this PC (Steam's records, or a game's / launcher's own logs):
    // sessions with a known length, time per day, plus launches whose length wasn't recorded
    public int HistorySessions { get; set; }
    public double HistorySessionSeconds { get; set; }
    public double HistoryLongestSession { get; set; }
    public System.Collections.Hashtable HistoryDays { get; set; }   // "2026-11-18" -> seconds
    public int HistoryLaunches { get; set; }                        // launches without a length (Epic)
    public string HistorySource { get; set; }                       // e.g. "Steam", "Tarkov's game logs"

    private string _playTimeText;
    public string PlayTimeText {
        get { return _playTimeText; }
        set { if (_playTimeText == value) return; _playTimeText = value; Notify("PlayTimeText"); }
    }
    private bool _isRunning;
    public bool IsRunning {
        get { return _isRunning; }
        set { if (_isRunning == value) return; _isRunning = value; Notify("IsRunning"); }
    }
    void Notify(string property) {
        var handler = PropertyChanged;
        if (handler != null) handler(this, new System.ComponentModel.PropertyChangedEventArgs(property));
    }

    // Whether the tile passes the current search/filter. Tiles are hidden instead of
    // removed, which is much faster than rebuilding hundreds of tiles on every keystroke.
    private bool _isShown = true;
    public bool IsShown {
        get { return _isShown; }
        set {
            if (_isShown == value) return;
            _isShown = value;
            var handler = PropertyChanged;
            if (handler != null) handler(this, new System.ComponentModel.PropertyChangedEventArgs("IsShown"));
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

# A game you own but haven't installed
function New-OwnedGameEntry($Name, $Source, $InstallTarget, $Art) {
    $g = New-GameEntry $Name $Source $null $Art
    $g.IsInstalled = $false
    $g.InstallTarget = $InstallTarget
    $g
}

# A game started from a program file: its folder is the file location, with the file highlighted
function Set-FileLocation($Game, $ProgramPath) {
    if ($ProgramPath -and $ProgramPath -notmatch '^[a-z][a-z0-9.+-]*:(?!\\)') {   # a real path, not a link
        $Game.InstallFolder = Split-Path $ProgramPath -Parent
        $Game.FileToSelect = $ProgramPath
    }
    $Game
}

# Give a game an uninstall method
function Set-GameUninstall($Game, $Target, $Arguments, $Note) {
    $Game.Uninstall = $Target; $Game.UninstallArgs = $Arguments; $Game.UninstallNote = $Note
    $Game
}

# '"C:\x\Uninstall.exe" /allusers' -> @("C:\x\Uninstall.exe", "/allusers")
function Split-CommandLine([string]$CommandLine) {
    $c = $CommandLine.Trim()
    if ($c.StartsWith('"')) {
        $end = $c.IndexOf('"', 1)
        if ($end -gt 0) { return @($c.Substring(1, $end - 1), $c.Substring($end + 1).Trim()) }
    }
    if ($c -match '^(.+?\.exe)\s*(.*)$') { return @($Matches[1], $Matches[2]) }
    return @($c, "")
}

# Use a program's own uninstaller from the Windows "Apps & features" list
function Set-UninstallFromEntry($Game, $Entry) {
    if (-not $Entry -or -not $Entry.UninstallString) { return $Game }
    $parts = Split-CommandLine $Entry.UninstallString
    Set-GameUninstall $Game $parts[0] $parts[1] "Its uninstaller will open so you can confirm."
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
            $game = New-GameEntry $name "Steam" "steam://rungameid/$id" $art
            $game.HeroArt = Find-ArtFile (Join-Path $artCache $id) @("library_hero.jpg")
            $installDir = [regex]::Match($text, '"installdir"\s+"([^"]+)"').Groups[1].Value
            if ($installDir) { $game.InstallFolder = [IO.Path]::Combine($appsDir, "common", $installDir) }
            Set-GameUninstall $game "steam://uninstall/$id" $null "Steam will ask you to confirm."
        }
    }
}

# -----------------------------------------
#  Owned but not installed: Steam
#  Steam keeps cover art for every game in your library in appcache\librarycache\<id>,
#  and the games' names in appcache\appinfo.vdf (a binary file). Steam writes that file
#  when it closes, so while Steam runs only an older copy may exist - games added since
#  then show up after Steam has been closed once.
# -----------------------------------------

if (-not ("SteamAppInfo" -as [type])) {
    Add-Type -TypeDefinition @"
using System;
using System.Collections.Generic;
using System.IO;
using System.Text;

// Reads names and types from Steam's appinfo.vdf (binary key/value format, v27-v29)
public static class SteamAppInfo {
    public class App { public uint Id; public string Name; public string Type; }

    static string ReadText(BinaryReader r) {
        var bytes = new List<byte>();
        byte b;
        while ((b = r.ReadByte()) != 0) bytes.Add(b);
        return Encoding.UTF8.GetString(bytes.ToArray());
    }

    public static List<App> Read(string path) {
        var apps = new List<App>();
        using (var fs = new FileStream(path, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete))
        using (var r = new BinaryReader(fs)) {
            uint magic = r.ReadUInt32();
            r.ReadUInt32();                                   // universe
            string[] keys = null;
            if ((magic & 0xFF) >= 0x29) {                      // v29+: key names live in a table at the end
                long tableAt = r.ReadInt64();
                long back = fs.Position;
                fs.Position = tableAt;
                uint count = r.ReadUInt32();
                keys = new string[count];
                for (int i = 0; i < count; i++) keys[i] = ReadText(r);
                fs.Position = back;
            }
            while (fs.Position < fs.Length) {
                uint id = r.ReadUInt32();
                if (id == 0) break;
                uint size = r.ReadUInt32();
                long next = fs.Position + size;
                fs.Position += 60;                            // state, timestamps, token, hashes, change number
                var app = new App { Id = id };
                try { Walk(r, keys, "", app); } catch { }
                apps.Add(app);
                fs.Position = next;
            }
        }
        return apps;
    }

    static void Walk(BinaryReader r, string[] keys, string path, App app) {
        while (true) {
            byte type = r.ReadByte();
            if (type == 0x08) return;                          // end of section
            string key = keys != null ? keys[r.ReadInt32()] : ReadText(r);
            string full = path + "/" + key;
            switch (type) {
                case 0x00: Walk(r, keys, full, app); break;    // section
                case 0x01: {                                   // text
                    string value = ReadText(r);
                    if (full == "/appinfo/common/name") app.Name = value;
                    else if (full == "/appinfo/common/type") app.Type = value;
                    break;
                }
                case 0x02: case 0x04: case 0x06: r.ReadInt32(); break;
                case 0x03: r.ReadSingle(); break;
                case 0x07: case 0x0A: r.ReadUInt64(); break;
                default: throw new InvalidDataException("Unknown value type " + type);
            }
        }
    }
}
"@
}

# Reads Steam's text key/value files (localconfig.vdf) properly: follows the { } nesting, so a
# game's record is read however deeply Steam nests things inside it.
if (-not ("SteamLocalConfig" -as [type])) {
    Add-Type -TypeDefinition @"
using System;
using System.Collections.Generic;
using System.Text;

public static class SteamLocalConfig {
    // app id -> { Playtime minutes, LastPlayed unix time } for every "<appid>" { ... } block found
    // under an "apps" block, at any depth
    public static Dictionary<string, long[]> Read(string text) {
        var result = new Dictionary<string, long[]>();
        var stack = new List<string>();       // keys of the blocks we're inside
        string pendingKey = null;             // a key waiting for its value or block
        int i = 0, n = text.Length;
        while (i < n) {
            char c = text[i];
            if (c == '"') {
                var sb = new StringBuilder();
                i++;
                while (i < n && text[i] != '"') {
                    if (text[i] == '\\' && i + 1 < n) { i++; }
                    sb.Append(text[i]); i++;
                }
                i++;
                string token = sb.ToString();
                if (pendingKey == null) { pendingKey = token; }
                else {
                    // key "value" pair
                    if (stack.Count >= 2) {
                        string app = stack[stack.Count - 1];
                        if (IsDigits(app) && HasAppsAncestor(stack)) {
                            long v;
                            if (long.TryParse(token, out v)) {
                                long[] rec;
                                if (!result.TryGetValue(app, out rec)) { rec = new long[2]; result[app] = rec; }
                                if (string.Equals(pendingKey, "Playtime", StringComparison.OrdinalIgnoreCase)) rec[0] = v;
                                else if (string.Equals(pendingKey, "LastPlayed", StringComparison.OrdinalIgnoreCase)) rec[1] = v;
                            }
                        }
                    }
                    pendingKey = null;
                }
            } else if (c == '{') {
                stack.Add(pendingKey ?? ""); pendingKey = null; i++;
            } else if (c == '}') {
                if (stack.Count > 0) stack.RemoveAt(stack.Count - 1);
                pendingKey = null; i++;
            } else if (c == '/' && i + 1 < n && text[i + 1] == '/') {
                while (i < n && text[i] != '\n') i++;      // comment
            } else { i++; }
        }
        // keep only games that have a play time or a last-played date
        var keep = new Dictionary<string, long[]>();
        foreach (var kv in result) if (kv.Value[0] > 0 || kv.Value[1] > 0) keep[kv.Key] = kv.Value;
        return keep;
    }
    static bool IsDigits(string s) { if (string.IsNullOrEmpty(s)) return false; foreach (char ch in s) if (ch < '0' || ch > '9') return false; return true; }
    static bool HasAppsAncestor(List<string> stack) {
        for (int k = stack.Count - 2; k >= 0; k--) if (string.Equals(stack[k], "apps", StringComparison.OrdinalIgnoreCase)) return true;
        return false;
    }
}
"@
}

# What the last Steam play time read found (for GameScan.log)
$script:SteamPlaytimeInfo = $null

# Steam's own play time record: userdata\<account>\config\localconfig.vdf lists, per game,
# "Playtime" (minutes) and "LastPlayed" (Unix time). Every Steam account that has signed in on
# this PC is read; for each game the highest play time and latest date are kept (so it doesn't
# matter which account was used last). Returns app id -> @{ Minutes; LastPlayed }
function Get-SteamPlaytimes {
    $result = @{}
    $script:SteamPlaytimeInfo = [ordered]@{ SteamFolder = $null; Accounts = 0; Games = 0; Problem = $null }
    $steamPath = (Get-ItemProperty "HKCU:\Software\Valve\Steam" -ErrorAction SilentlyContinue).SteamPath
    if (-not $steamPath) { $script:SteamPlaytimeInfo.Problem = "Steam's folder isn't registered (HKCU\Software\Valve\Steam\SteamPath)"; return $result }
    $script:SteamPlaytimeInfo.SteamFolder = $steamPath
    $configs = @(Get-ChildItem (Join-Path $steamPath "userdata") -Directory -ErrorAction SilentlyContinue |
                 ForEach-Object { Get-Item (Join-Path $_.FullName "config\localconfig.vdf") -ErrorAction SilentlyContinue } |
                 Where-Object { $_ })
    $script:SteamPlaytimeInfo.Accounts = $configs.Count
    if ($configs.Count -eq 0) { $script:SteamPlaytimeInfo.Problem = "No account files found in $steamPath\userdata"; return $result }
    foreach ($config in $configs) {
        try {
            $text = Read-SharedText $config.FullName          # Steam may have it open
            $apps = [SteamLocalConfig]::Read($text)
            foreach ($id in $apps.Keys) {
                $minutes = [double]$apps[$id][0]; $last = [long]$apps[$id][1]
                if ($result.ContainsKey($id)) {
                    $result[$id].Minutes = [Math]::Max($result[$id].Minutes, $minutes)
                    $result[$id].LastPlayed = [Math]::Max($result[$id].LastPlayed, $last)
                } else {
                    $result[$id] = @{ Minutes = $minutes; LastPlayed = $last }
                }
            }
        } catch { Add-ScanError "Steam play time" "$($config.FullName): $($_.Exception.Message)" }
    }
    $script:SteamPlaytimeInfo.Games = $result.Count
    $result
}

# -----------------------------------------
#  Play history: a record of sessions (start/end) from logs found on this PC
# -----------------------------------------

function New-PlayHistory { @{ Sessions = 0; Seconds = 0.0; Longest = 0.0; Days = @{}; Launches = 0; LastPlayed = [datetime]::MinValue } }

# Add one session (local start/end times). Sessions over 20 hours are skipped -
# that only happens when a stop wasn't recorded (e.g. a crash).
function Add-PlaySession($History, [datetime]$Start, [datetime]$End) {
    $length = ($End - $Start).TotalSeconds
    if ($length -le 0 -or $length -gt 20 * 3600) { return }
    $History.Sessions++
    $History.Seconds += $length
    $History.Longest = [Math]::Max($History.Longest, $length)
    if ($End -gt $History.LastPlayed) { $History.LastPlayed = $End }

    # Split the session over the days it covers (only the last 90 days are kept)
    $keepFrom = (Get-Date).Date.AddDays(-90)
    $t = $Start
    while ($t -lt $End) {
        $nextDay = $t.Date.AddDays(1)
        $partEnd = if ($End -lt $nextDay) { $End } else { $nextDay }
        if ($t.Date -ge $keepFrom) {
            $day = $t.ToString("yyyy-MM-dd")
            $History.Days[$day] = [double]$History.Days[$day] + ($partEnd - $t).TotalSeconds
        }
        $t = $partEnd
    }
}

# A launch whose length wasn't recorded
function Add-PlayLaunch($History, [datetime]$When) {
    $History.Launches++
    if ($When -gt $History.LastPlayed) { $History.LastPlayed = $When }
}

# Read a file Windows or a game may still have open
function Read-SharedText($Path) {
    $stream = [IO.FileStream]::new($Path, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::ReadWrite -bor [IO.FileShare]::Delete)
    try { $reader = [IO.StreamReader]::new($stream); $reader.ReadToEnd() } finally { $stream.Dispose() }
}

# The last few KB of a (possibly large) file, as lines
function Read-FileTail($Path, [int]$Bytes = 8192) {
    $stream = [IO.FileStream]::new($Path, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::ReadWrite -bor [IO.FileShare]::Delete)
    try {
        if ($stream.Length -gt $Bytes) { $null = $stream.Seek(-$Bytes, [IO.SeekOrigin]::End) }
        $reader = [IO.StreamReader]::new($stream)
        $reader.ReadToEnd() -split "`r?`n"
    } finally { $stream.Dispose() }
}

$InvariantCulture = [Globalization.CultureInfo]::InvariantCulture

# Escape from Tarkov (and Arena) write a folder per session in <game>\Logs:
#   log_2026.10.17_16-16-46_<version>\...application_000.log
# The folder name is the start; the last line of the application log is the end.
function Get-TarkovHistory($InstallFolder) {
    $h = New-PlayHistory
    $logs = Join-Path $InstallFolder "Logs"
    if (-not (Test-Path $logs)) { return $h }
    foreach ($dir in Get-ChildItem $logs -Directory -Filter "log_*" -ErrorAction SilentlyContinue) {
        if ($dir.Name -notmatch '^log_(\d{4}\.\d\d\.\d\d_\d\d-\d\d-\d\d)') { continue }
        $start = [datetime]::ParseExact($Matches[1], "yyyy.MM.dd_HH-mm-ss", $InvariantCulture)
        $end = $null
        foreach ($f in Get-ChildItem $dir.FullName -File -Filter "*application*.log" -ErrorAction SilentlyContinue) {
            foreach ($line in (Read-FileTail $f.FullName)) {
                if ($line -match '^(\d{4}-\d\d-\d\d \d\d:\d\d:\d\d)') {
                    $t = [datetime]::ParseExact($Matches[1], "yyyy-MM-dd HH:mm:ss", $InvariantCulture)
                    if (-not $end -or $t -gt $end) { $end = $t }
                }
            }
        }
        if ($end) { Add-PlaySession $h $start $end }
    }
    $h
}

# Star Citizen keeps Game.log (latest session) and logbackups\*.log (earlier ones).
# Lines start with UTC times like <2025-10-31T04:16:15.113Z>: first = start, last = end.
# $ChannelFolder: just that channel (e.g. ...\StarCitizen\LIVE), including its copies in other
# libraries (e.g. an old install on another drive); otherwise every channel under $RsiFolder\StarCitizen.
# A log found in two copies (a moved or copied install) counts once.
function Get-StarCitizenHistory($RsiFolder, $ChannelFolder) {
    $h = New-PlayHistory
    if ($ChannelFolder) {
        $channels = @(Get-Item -LiteralPath $ChannelFolder -ErrorAction SilentlyContinue) + @(Get-StarCitizenChannelFolders (Split-Path $ChannelFolder -Leaf))
    } else {
        $scRoot = Join-Path $RsiFolder "StarCitizen"
        if (-not (Test-Path $scRoot)) { return $h }
        $channels = @(Get-ChildItem $scRoot -Directory -ErrorAction SilentlyContinue)
    }
    $seenFolders = @{}
    $files = foreach ($channel in $channels | Where-Object { $_ }) {   # LIVE, PTU, ...
        $key = $channel.FullName.ToLower().TrimEnd('\')
        if ($seenFolders[$key]) { continue }
        $seenFolders[$key] = $true
        Get-Item (Join-Path $channel.FullName "Game.log") -ErrorAction SilentlyContinue
        Get-ChildItem (Join-Path $channel.FullName "logbackups") -File -Filter "*.log" -ErrorAction SilentlyContinue
    }
    $seenSessions = @{}
    foreach ($f in $files) {
        if (-not $f) { continue }
        try {
            $stamps = [regex]::Matches((Read-SharedText $f.FullName), '(?m)^<(\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d)')
            if ($stamps.Count -lt 2) { continue }
            $first = $stamps[0].Groups[1].Value
            if ($seenSessions[$first]) { continue }
            $seenSessions[$first] = $true
            $start = [datetime]::SpecifyKind([datetime]::ParseExact($first, "yyyy-MM-ddTHH:mm:ss", $InvariantCulture), "Utc").ToLocalTime()
            $end = [datetime]::SpecifyKind([datetime]::ParseExact($stamps[$stamps.Count - 1].Groups[1].Value, "yyyy-MM-ddTHH:mm:ss", $InvariantCulture), "Utc").ToLocalTime()
            Add-PlaySession $h $start $end
        } catch { }
    }
    $h
}

# World of Warcraft keeps logs for its latest session only (Logs\Client.log):
#   "11/16 22:24:35.289  Client Initialize."  ...  "11/17 01:21:07.866  Client Destroy"
# The lines have no year, so it comes from the file's date.
function Get-WowHistory($InstallFolder) {
    $h = New-PlayHistory
    $log = Join-Path $InstallFolder "Logs\Client.log"
    if (-not (Test-Path $log)) { return $h }
    try {
        $fileDate = (Get-Item $log).LastWriteTime
        $times = foreach ($line in ((Read-SharedText $log) -split "`r?`n")) {
            if ($line -match '^(\d\d/\d\d \d\d:\d\d:\d\d)') {
                $t = [datetime]::ParseExact("$($fileDate.Year)/$($Matches[1])", "yyyy/MM/dd HH:mm:ss", $InvariantCulture)
                if ($t -gt $fileDate.AddDays(1)) { $t = $t.AddYears(-1) }    # e.g. a December session in a January file
                $t
            }
        }
        if (@($times).Count -ge 2) { Add-PlaySession $h $times[0] $times[-1] }
    } catch { }
    $h
}

# The Epic launcher logs each game it launches (but not when the game closes):
#   [2026.11.19-03.24.43:996][920]FCommunityPortalLaunchAppTask: Launching app 'D:/Epic Games/Borderlands2/...exe'
# Times are UTC. Returns install folder (lower case, ending in \) -> list of launch times.
function Get-EpicLaunches {
    $result = @{}
    $logFolder = Join-Path $env:LOCALAPPDATA "EpicGamesLauncher\Saved\Logs"
    if (-not (Test-Path $logFolder)) { return $result }
    foreach ($f in Get-ChildItem $logFolder -File -Filter "*.log" -ErrorAction SilentlyContinue) {
        try {
            foreach ($m in [regex]::Matches((Read-SharedText $f.FullName), "\[(\d{4}\.\d\d\.\d\d-\d\d\.\d\d\.\d\d):\d+\]\[\s*\d+\]FCommunityPortalLaunchAppTask: Launching app '([^']+)'")) {
                $when = [datetime]::SpecifyKind([datetime]::ParseExact($m.Groups[1].Value, "yyyy.MM.dd-HH.mm.ss", $InvariantCulture), "Utc").ToLocalTime()
                $exe = $m.Groups[2].Value.Replace('/', '\').ToLower()
                if (-not $result.ContainsKey($exe)) { $result[$exe] = New-Object System.Collections.Generic.List[datetime] }
                $result[$exe].Add($when)
            }
        } catch { }
    }
    $result
}

# -----------------------------------------
#  Game engine logs (for Epic / Xbox games with no other history)
#  Found by looking where Unreal and Unity games normally write their logs.
# -----------------------------------------

# Unreal Engine 4/5 logs (<Project>\Saved\Logs\*.log): lines start with UTC times like
#   [2023.04.24-02.25.47:300][  0]...   first line = start, last line = end
function Add-UnrealLogHistory($History, $LogFolder) {
    foreach ($f in Get-ChildItem $LogFolder -File -Filter "*.log" -ErrorAction SilentlyContinue) {
        try {
            $stamps = [regex]::Matches((Read-SharedText $f.FullName), '(?m)^\[(\d{4}\.\d\d\.\d\d-\d\d\.\d\d\.\d\d):\d+\]')
            if ($stamps.Count -lt 2) { continue }
            $start = [datetime]::SpecifyKind([datetime]::ParseExact($stamps[0].Groups[1].Value, "yyyy.MM.dd-HH.mm.ss", $InvariantCulture), "Utc").ToLocalTime()
            $end = [datetime]::SpecifyKind([datetime]::ParseExact($stamps[$stamps.Count - 1].Groups[1].Value, "yyyy.MM.dd-HH.mm.ss", $InvariantCulture), "Utc").ToLocalTime()
            Add-PlaySession $History $start $end
        } catch { }
    }
}

# Unreal Engine 3 logs (Documents\My Games\<Game>\...\Logs\*.log):
#   "Log: Log file open, 11/18/26 22:25:20"  ...  "Log: Log file closed, 11/18/26 22:26:37"   (local time)
function Add-Unreal3LogHistory($History, $Folder) {
    foreach ($f in Get-ChildItem $Folder -Recurse -File -Filter "*.log" -ErrorAction SilentlyContinue) {
        try {
            $text = Read-SharedText $f.FullName
            $open = [regex]::Match($text, 'Log file open, (\d\d/\d\d/\d\d \d\d:\d\d:\d\d)')
            $closed = [regex]::Matches($text, 'Log file closed, (\d\d/\d\d/\d\d \d\d:\d\d:\d\d)')
            if (-not $open.Success -or $closed.Count -eq 0) { continue }
            $start = [datetime]::ParseExact($open.Groups[1].Value, "MM/dd/yy HH:mm:ss", $InvariantCulture)
            $end = [datetime]::ParseExact($closed[$closed.Count - 1].Groups[1].Value, "MM/dd/yy HH:mm:ss", $InvariantCulture)
            Add-PlaySession $History $start $end
        } catch { }
    }
}

# Unity logs (AppData\LocalLow\<Company>\<Product>\Player.log and Player-prev.log) have no
# times inside, and their creation dates aren't reliable - but the last-modified date is when
# that session ended. So these count as launches (a date, without a length).
function Add-UnityLogHistory($History, $Folder) {
    foreach ($f in Get-ChildItem $Folder -File -Filter "Player*.log" -ErrorAction SilentlyContinue) {
        if ($f.Name -notmatch '^Player(-prev)?\.log$') { continue }
        Add-PlayLaunch $History $f.LastWriteTime
    }
}

function Get-NormalizedName($Name) { ($Name -replace '[^A-Za-z0-9]', '').ToLower() }

# Look for a game's engine logs and read them. Returns @{ History; Source } or $null.
function Get-EngineLogHistory($Game) {
    $root = $Game.InstallFolder
    $local = $env:LOCALAPPDATA
    $localLow = Join-Path (Split-Path $local -Parent) "LocalLow"
    $myGames = Join-Path ([Environment]::GetFolderPath("MyDocuments")) "My Games"
    $h = New-PlayHistory
    $kinds = @()

    # Unreal 4/5: a folder in the install with "Binaries" in it is the project; its logs are in
    # <project>\Saved\Logs, either in AppData\Local or inside the install folder
    foreach ($proj in Get-ChildItem $root -Directory -Depth 1 -ErrorAction SilentlyContinue) {
        if ($proj.Name -in "Engine", "Shaders" -or -not (Test-Path (Join-Path $proj.FullName "Binaries"))) { continue }
        foreach ($logs in (Join-Path $local "$($proj.Name)\Saved\Logs"), (Join-Path $proj.FullName "Saved\Logs")) {
            if (Test-Path $logs) { $before = $h.Sessions; Add-UnrealLogHistory $h $logs; if ($h.Sessions -gt $before) { $kinds += "Unreal" } }
        }
    }

    # Unity: <Name>_Data\app.info holds "Company" and "Product" - the folder in AppData\LocalLow
    foreach ($data in Get-ChildItem $root -Directory -Depth 1 -Filter "*_Data" -ErrorAction SilentlyContinue) {
        $info = Join-Path $data.FullName "app.info"
        if (-not (Test-Path $info)) { continue }
        $lines = @(Get-Content $info -TotalCount 2)
        if ($lines.Count -lt 2) { continue }
        $folder = Join-Path $localLow (Join-Path $lines[0].Trim() $lines[1].Trim())
        if (Test-Path $folder) { $before = $h.Launches; Add-UnityLogHistory $h $folder; if ($h.Launches -gt $before) { $kinds += "Unity" } }
    }

    # Unreal 3 and others: Documents\My Games\<game name>
    if (Test-Path $myGames) {
        $want = Get-NormalizedName $Game.Name
        foreach ($dir in Get-ChildItem $myGames -Directory -ErrorAction SilentlyContinue) {
            if ((Get-NormalizedName $dir.Name) -ne $want) { continue }
            $before = $h.Sessions; Add-Unreal3LogHistory $h $dir.FullName; if ($h.Sessions -gt $before) { $kinds += "Unreal 3" }
        }
    }

    if ($h.Sessions -eq 0 -and $h.Launches -eq 0) { return $null }
    $source = if ($h.Sessions -gt 0) { "the game's own log files" } else { "the game's log files (dates only - Unity games don't record how long they ran)" }
    @{ History = $h; Source = $source }
}

# Fill a game's History* fields from a history record
function Set-GameHistory($Game, $History, $Source) {
    if ($History.Sessions -eq 0 -and $History.Launches -eq 0) { return }
    $Game.HistorySessions = $History.Sessions
    $Game.HistorySessionSeconds = $History.Seconds
    $Game.HistoryLongestSession = $History.Longest
    $Game.HistoryDays = $History.Days
    $Game.HistoryLaunches = $History.Launches
    $Game.HistorySource = $Source
    if ($Game.HistoryPlaySeconds -lt $History.Seconds) { $Game.HistoryPlaySeconds = $History.Seconds }
    if ($History.LastPlayed -gt [datetime]::MinValue) {
        $last = ([DateTimeOffset]$History.LastPlayed).ToUnixTimeSeconds()
        if ($last -gt $Game.HistoryLastPlayed) { $Game.HistoryLastPlayed = $last }
    }
}

# History for games from the other launchers, from their logs on this PC
function Add-OtherPlatformHistory($Games) {
    $epicLaunches = $null
    $rockstarHistories = $null
    foreach ($g in $Games) {
        if (-not $g.IsInstalled -or -not $g.InstallFolder) { continue }
        try {
            switch ($g.Source) {
                "Battlestate" { Set-GameHistory $g (Get-TarkovHistory $g.InstallFolder) "the game's own logs" }
                "RSI" {
                    if (Test-Path -LiteralPath (Join-Path $g.InstallFolder "Bin64\StarCitizen.exe")) {
                        # Star Citizen itself (one entry per channel): that channel's logs
                        Set-GameHistory $g (Get-StarCitizenHistory $null $g.InstallFolder) "Star Citizen's game logs"
                    } elseif (-not ($Games | Where-Object { $_.Source -eq "RSI" -and $_.Name -like "Star Citizen*" })) {
                        # Only the RSI Launcher is listed: give it Star Citizen's time
                        Set-GameHistory $g (Get-StarCitizenHistory (Split-Path $g.InstallFolder -Parent)) "Star Citizen's game logs"
                    }
                }
                "Battle.net"  { Set-GameHistory $g (Get-WowHistory $g.InstallFolder) "the game's own logs (latest session only)" }
                "Rockstar" {
                    if ($null -eq $rockstarHistories) { $rockstarHistories = Get-RockstarHistories }
                    $h = $rockstarHistories[$g.InstallFolder.TrimEnd('\').ToLower()]
                    if ($h) { Set-GameHistory $g $h "the Rockstar Games Launcher's logs" }
                }
                "Epic" {
                    if ($null -eq $epicLaunches) { $epicLaunches = Get-EpicLaunches }
                    $folder = ([IO.Path]::GetFullPath($g.InstallFolder).TrimEnd('\') + '\').ToLower()
                    $h = New-PlayHistory
                    foreach ($exe in $epicLaunches.Keys) { if ($exe.StartsWith($folder)) { foreach ($t in $epicLaunches[$exe]) { Add-PlayLaunch $h $t } } }
                    Set-GameHistory $g $h "the Epic launcher's log (launches only)"
                }
            }
        } catch { Add-ScanError "Play history ($($g.Name))" $_.Exception.Message }
    }

    # Battle.net games (installed or not): Battle.net's settings file records when each game was
    # last played ("Games" > <product code> > "LastPlayed"). Used as the last-played date when it's
    # newer than anything else found; it has no lengths, so play time stays as it was.
    try {
        $config = Join-Path $env:APPDATA "Battle.net\Battle.net.config"
        if (Test-Path -LiteralPath $config) {
            $bnGames = (Get-Content -Raw -LiteralPath $config | ConvertFrom-Json).Games
            $lastByName = @{}
            if ($bnGames) {
                foreach ($code in $bnGames.PSObject.Properties.Name) {
                    $info = $BattleNetProducts[$code]; $when = [long]$bnGames.$code.LastPlayed
                    if (-not $info -or $when -le 0) { continue }
                    $key = Get-NormalizedName $info[0]
                    if ($when -gt [long]$lastByName[$key]) { $lastByName[$key] = $when }
                }
            }
            foreach ($g in $Games | Where-Object { $_.Source -eq "Battle.net" }) {
                $when = [long]$lastByName[(Get-NormalizedName $g.Name)]
                if ($when -gt $g.HistoryLastPlayed) {
                    $g.HistoryLastPlayed = $when
                    if (-not $g.HistorySource) { $g.HistorySource = "Battle.net's records (last played date only)" }
                }
            }
        }
    } catch { Add-ScanError "Battle.net play dates" $_.Exception.Message }

    # Epic / Xbox games without timed sessions yet: look for the game engine's own logs.
    # Skipped when the same game is also installed from Steam - both copies usually share one
    # log folder, and Steam's records are better (so the time isn't shown twice).
    $steamNames = @{}
    foreach ($g in $Games) { if ($g.Source -eq "Steam" -and $g.IsInstalled) { $steamNames[(Get-NormalizedName $g.Name)] = $true } }
    foreach ($g in $Games) {
        if (-not $g.IsInstalled -or -not $g.InstallFolder -or $g.Source -notin "Epic", "Xbox") { continue }
        if ($g.HistorySessions -gt 0 -or $steamNames[(Get-NormalizedName $g.Name)]) { continue }
        if (-not (Test-Path -LiteralPath $g.InstallFolder)) { continue }
        try {
            $found = Get-EngineLogHistory $g
            if ($found) {
                # Timed sessions from the game replace launch-only records (e.g. Epic's) of the same play
                if ($found.History.Sessions -gt 0 -or $g.HistoryLaunches -eq 0) { Set-GameHistory $g $found.History $found.Source }
            }
        } catch { Add-ScanError "Play history ($($g.Name))" $_.Exception.Message }
    }
}

# Steam's game log (logs\gameprocess_log.txt) notes every time a game starts and stops:
#   "[2026-11-18 20:31:05] AppID 251570 adding PID 1234 as a tracked process ..."   (start)
#   "[2026-11-18 22:16:24] Remove 251570 from running list"                          (stop)
# Returns app id -> @{ Sessions; Seconds; Longest; Days = @{ "yyyy-MM-dd" = seconds } }
# (Days only for the last 90 days.)
function Get-SteamSessions {
    $result = @{}
    $steamPath = (Get-ItemProperty "HKCU:\Software\Valve\Steam" -ErrorAction SilentlyContinue).SteamPath
    if (-not $steamPath) { return $result }
    $logFiles = @("gameprocess_log.previous.txt", "gameprocess_log.txt") | ForEach-Object { Join-Path $steamPath "logs\$_" } | Where-Object { Test-Path $_ }
    if (-not $logFiles) { return $result }

    $culture = [Globalization.CultureInfo]::InvariantCulture
    $keepFrom = (Get-Date).Date.AddDays(-90)
    $open = @{}            # app id -> start time of the session in progress
    try {
        foreach ($file in $logFiles) {
            # Steam keeps the log open while it writes to it, so open it shared
            $stream = [IO.FileStream]::new($file, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::ReadWrite -bor [IO.FileShare]::Delete)
            $reader = [IO.StreamReader]::new($stream)
            $lines = $reader.ReadToEnd() -split "`r?`n"
            $reader.Dispose(); $stream.Dispose()
            foreach ($line in $lines) {
                if ($line.Length -lt 30 -or $line[0] -ne '[') { continue }
                if ($line -match '^\[(\d{4}-\d\d-\d\d \d\d:\d\d:\d\d)\] AppID (\d+) adding PID') {
                    if (-not $open.ContainsKey($Matches[2])) { $open[$Matches[2]] = [datetime]::ParseExact($Matches[1], "yyyy-MM-dd HH:mm:ss", $culture) }
                }
                elseif ($line -match '^\[(\d{4}-\d\d-\d\d \d\d:\d\d:\d\d)\] Remove (\d+) from running list') {
                    $id = $Matches[2]
                    if (-not $open.ContainsKey($id)) { continue }
                    $start = $open[$id]; $open.Remove($id)
                    $end = [datetime]::ParseExact($Matches[1], "yyyy-MM-dd HH:mm:ss", $culture)
                    $length = ($end - $start).TotalSeconds
                    if ($length -le 0 -or $length -gt 20 * 3600) { continue }   # missing stop line (e.g. Steam crashed): skip

                    if (-not $result.ContainsKey($id)) { $result[$id] = New-PlayHistory }
                    Add-PlaySession $result[$id] $start $end
                }
            }
        }
    } catch { Add-ScanError "Steam game log" $_.Exception.Message }
    $result
}

function Get-SteamOwnedGames($InstalledIds) {

    $steamPath = (Get-ItemProperty "HKCU:\Software\Valve\Steam" -ErrorAction SilentlyContinue).SteamPath
    if (-not $steamPath) { return }
    $appcache = Join-Path $steamPath "appcache"
    $artCache = Join-Path $appcache "librarycache"
    if (-not (Test-Path $artCache)) { return }

    # appinfo.vdf, or the newest copy Steam left behind while rewriting it
    $infoFile = Get-ChildItem $appcache -File -Filter "appinfo.vdf*" -ErrorAction SilentlyContinue |
                Where-Object Length -gt 0 | Sort-Object LastWriteTime -Descending | Select-Object -First 1
    if (-not $infoFile) { Add-ScanError "Steam (not installed)" "Steam's appinfo cache wasn't found - close Steam once so it saves it"; return }

    try { $apps = [SteamAppInfo]::Read($infoFile.FullName) }
    catch { Add-ScanError "Steam (not installed)" $_.Exception.Message; return }
    $byId = @{}
    foreach ($a in $apps) { $byId[[string]$a.Id] = $a }

    $installed = @{}
    foreach ($id in $InstalledIds) { $installed[[string]$id] = $true }

    # Every folder in librarycache is something in your library
    foreach ($folder in Get-ChildItem $artCache -Directory -ErrorAction SilentlyContinue) {
        $id = $folder.Name
        if ($installed[$id]) { continue }
        $app = $byId[$id]
        if (-not $app -or -not $app.Name -or $app.Type -ne "game") { continue }   # skip DLC, tools, soundtracks...
        if ($app.Name -match $SteamSkipPattern) { continue }

        $art = Find-ArtFile $folder.FullName @("library_600x900.jpg", "library_capsule.jpg", "library_header.jpg", "header.jpg")
        $game = New-OwnedGameEntry $app.Name "Steam" "steam://install/$id" $art
        $game.HeroArt = Find-ArtFile $folder.FullName @("library_hero.jpg")
        $game
    }
}

# -----------------------------------------
#  Owned but not installed: Epic
#  The Epic launcher keeps your whole library in Data\Catalog\catcache.bin
#  (base64-encoded JSON), including links to each game's cover art.
# -----------------------------------------

# Epic's library file: every game in your Epic library, with cover links
function Read-EpicCatalog {
    $catalogFile = "C:\ProgramData\Epic\EpicGamesLauncher\Data\Catalog\catcache.bin"
    if (-not (Test-Path $catalogFile)) { return }
    try {
        $json = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String((Get-Content -Raw $catalogFile))) | ConvertFrom-Json
        foreach ($item in $json) { $item }
    } catch { Add-ScanError "Epic library" "Couldn't read Epic's library file: $($_.Exception.Message)" }
}

# Point a game at its Epic cover: the saved copy if there is one, otherwise where to download it from
function Set-EpicCover($Game, $CatalogItem, $ArtCacheFolder) {
    # Details-page banner: Epic's wide art. Only downloaded when you open the game's details
    # page (see Start-HeroDownload in Main.ps1); HeroArt is where it's saved.
    $wide = @($CatalogItem.keyImages | Where-Object { $_.type -in "DieselGameBoxWide", "DieselGameBox", "OfferImageWide" } |
              Sort-Object { @("DieselGameBoxWide", "DieselGameBox", "OfferImageWide").IndexOf($_.type) })
    if ($wide -and $wide[0].url -and -not $Game.HeroArt) {
        $Game.HeroArt = Join-Path $ArtCacheFolder "$($CatalogItem.id) hero.jpg"
        $Game.HeroUrl = $wide[0].url
    }

    $cached = Join-Path $ArtCacheFolder "$($CatalogItem.id).jpg"
    if (Test-Path -LiteralPath $cached) { $Game.Art = $cached; return }
    # Tall box art first (fits the tiles), then the wide version
    $cover = @($CatalogItem.keyImages | Where-Object { $_.type -eq "DieselGameBoxTall" }) +
             @($CatalogItem.keyImages | Where-Object { $_.type -eq "DieselGameBox" })
    if ($cover -and $cover[0].url) { $Game.ArtUrl = $cover[0].url; $Game.Art = $cached }   # Art = where it will be saved
}

# -----------------------------------------
#  Covers made from a launcher's own artwork (Battlestate, RSI), so these games have a cover
#  on any PC without the GameArt folder. Saved once in ArtCache\Covers.
# -----------------------------------------

# Draw a 600 x 900 cover: a portrait slice of a wide background picture (centred at $CenterX,
# 0..1 across it), darkened at the top and bottom, with a logo picture and/or a title
function New-LauncherCover($Background, [double]$CenterX, $Logo, [double]$LogoWidth, [double]$LogoTop, $Title, $Subtitle, $Out) {
    $W = 600; $H = 900
    $bg = [System.Windows.Media.Imaging.BitmapImage]::new()
    $bg.BeginInit(); $bg.UriSource = [Uri]::new($Background); $bg.CacheOption = "OnLoad"; $bg.EndInit()
    $dv = [System.Windows.Media.DrawingVisual]::new(); $dc = $dv.RenderOpen()
    $dc.PushClip([System.Windows.Media.RectangleGeometry]::new([System.Windows.Rect]::new(0, 0, $W, $H)))
    $scale = [Math]::Max($H / $bg.PixelHeight, $W / $bg.PixelWidth)
    $dw = $bg.PixelWidth * $scale; $dh = $bg.PixelHeight * $scale
    $x = [Math]::Min(0, [Math]::Max($W - $dw, $W / 2 - $dw * $CenterX))
    $dc.DrawImage($bg, [System.Windows.Rect]::new($x, ($H - $dh) / 2, $dw, $dh))
    $grad = [System.Windows.Media.LinearGradientBrush]::new(); $grad.StartPoint = "0,0"; $grad.EndPoint = "0,1"
    foreach ($st in @(@(0, 170), @(0.45, 60), @(0.68, 150), @(1, 235))) {
        $grad.GradientStops.Add([System.Windows.Media.GradientStop]::new([System.Windows.Media.Color]::FromArgb($st[1], 6, 8, 14), $st[0]))
    }
    $dc.DrawRectangle($grad, $null, [System.Windows.Rect]::new(0, 0, $W, $H))
    $y = $LogoTop
    if ($Logo) {
        $lw = $LogoWidth; $lh = $lw * $Logo.PixelHeight / $Logo.PixelWidth
        $dc.DrawImage($Logo, [System.Windows.Rect]::new(($W - $lw) / 2, $y, $lw, $lh)); $y += $lh + 30
    }
    $face = [System.Windows.Media.Typeface]::new([System.Windows.Media.FontFamily]::new("Bahnschrift"), "Normal", "Bold", "Condensed")
    if ($Title) {
        $t = [System.Windows.Media.FormattedText]::new($Title, [Globalization.CultureInfo]::InvariantCulture, "LeftToRight", $face, 64, [System.Windows.Media.Brushes]::White, 1.0)
        $t.MaxTextWidth = $W - 60; $t.TextAlignment = "Center"
        $dc.DrawText($t, [System.Windows.Point]::new(30, $y)); $y += $t.Height + 10
    }
    if ($Subtitle) {
        $t = [System.Windows.Media.FormattedText]::new($Subtitle, [Globalization.CultureInfo]::InvariantCulture, "LeftToRight", $face, 26, [System.Windows.Media.SolidColorBrush]::new([System.Windows.Media.Color]::FromRgb(160, 205, 255)), 1.0)
        $t.MaxTextWidth = $W - 60; $t.TextAlignment = "Center"
        $dc.DrawText($t, [System.Windows.Point]::new(30, $y))
    }
    $dc.Pop(); $dc.Close()
    $bmp = [System.Windows.Media.Imaging.RenderTargetBitmap]::new($W, $H, 96, 96, [System.Windows.Media.PixelFormats]::Pbgra32); $bmp.Render($dv)
    $enc = [System.Windows.Media.Imaging.JpegBitmapEncoder]::new(); $enc.QualityLevel = 90
    $enc.Frames.Add([System.Windows.Media.Imaging.BitmapFrame]::Create($bmp))
    $null = New-Item -ItemType Directory -Force (Split-Path $Out -Parent)
    $fs = [IO.File]::Create($Out); try { $enc.Save($fs) } finally { $fs.Dispose() }
}

function Read-ImageFile($Path) {
    $b = [System.Windows.Media.Imaging.BitmapImage]::new()
    $b.BeginInit(); $b.UriSource = [Uri]::new($Path); $b.CacheOption = "OnLoad"; $b.EndInit(); $b
}

function Add-LauncherCovers($Games, $CoverFolder) {
    $version = 2      # bump to remake every cover after changing the design
    foreach ($g in $Games) {
        if ($g.Art -and (Test-Path -LiteralPath $g.Art)) { continue }     # has a cover (including your GameArt)
        try {
            $out = Join-Path $CoverFolder ("{0} {1} v{2}.jpg" -f $g.Source, (Get-NormalizedName $g.Name), $version)
            if (Test-Path -LiteralPath $out) { $g.Art = $out; continue }
            switch ($g.Source) {
                "Battlestate" {
                    # Battlestate launcher: Content\img\main_art.jpg / arena_art.jpg and the game's logo
                    $img = Join-Path (Split-Path $g.Launch -Parent) "Content\img"
                    $isArena = $g.Name -match 'Arena'
                    $bgFile = Join-Path $img $(if ($isArena) { "arena_art.jpg" } else { "main_art.jpg" })
                    $logoFile = Join-Path $img $(if ($isArena) { "arena_logo.png" } else { "eft_logo.png" })
                    if (-not (Test-Path -LiteralPath $bgFile)) { continue }
                    $logo = if (Test-Path -LiteralPath $logoFile) { Read-ImageFile $logoFile }
                    $title = if ($logo) { $null } else { $g.Name.ToUpper() }
                    New-LauncherCover $bgFile $(if ($isArena) { 0.5 } else { 0.62 }) $logo 470 560 $title $null $out
                    $g.Art = $out
                }
                "RSI" {
                    # RSI Launcher: its backgrounds in resources\app.asar.unpacked\app\assets\images and its RSI logo
                    $root = if ($g.Launch -and (Test-Path -LiteralPath $g.Launch)) { Split-Path $g.Launch -Parent }
                    if (-not $root) { continue }
                    $images = Join-Path $root "resources\app.asar.unpacked\app\assets\images"
                    if ($g.Name -like "Star Citizen*") {
                        $bgFile = Join-Path $images "sc_bg_fallback_stanton.jpg"
                        if (-not (Test-Path -LiteralPath $bgFile)) { $bgFile = Join-Path $images "sc_bg_fallback.jpg" }
                        if (-not (Test-Path -LiteralPath $bgFile)) { continue }
                        $sub = if ($g.Name -match '\((.+)\)') { "$($Matches[1]) CHANNEL" } else { "ROBERTS SPACE INDUSTRIES" }
                        New-LauncherCover $bgFile 0.5 $null 0 600 "STAR CITIZEN" $sub $out
                    } else {
                        $bgFile = Join-Path $images "sc_bg_fallback.jpg"
                        $icon = Join-Path $root "uninstallerIcon.ico"
                        if (-not (Test-Path -LiteralPath $bgFile)) { continue }
                        $logo = $null
                        if (Test-Path -LiteralPath $icon) {
                            $fs = [IO.File]::OpenRead($icon)
                            try { $logo = [System.Windows.Media.Imaging.BitmapDecoder]::Create($fs, "None", "OnLoad").Frames | Sort-Object PixelWidth -Descending | Select-Object -First 1 } finally { $fs.Dispose() }
                        }
                        New-LauncherCover $bgFile 0.78 $logo 260 230 "RSI LAUNCHER" "ROBERTS SPACE INDUSTRIES" $out
                    }
                    $g.Art = $out
                }
            }
        } catch { Add-ScanError "Covers ($($g.Name))" $_.Exception.Message }
    }
}

# Rockstar Games Launcher titles: the cover and banner Rockstar publishes on Steam's image server
# (store pages of the same games). Downloaded once, kept in ArtCache\Rockstar.
$RockstarSteamApps = @{
    gta3unreal = 1546970; gtavcunreal = 1546990; gtasaunreal = 1547000
    gta5 = 271590; gta5_gen9 = 3240220; rdr2 = 1174180; gta4 = 12210
    lanoire = 110800; mp3 = 204100; bully = 12200
}
function Add-RockstarCovers($Games, $CacheFolder) {
    $want = @()
    foreach ($g in $Games) {
        if ($g.Source -ne "Rockstar") { continue }
        $hasArt = $g.Art -and (Test-Path -LiteralPath $g.Art); $hasHero = $g.HeroArt -and (Test-Path -LiteralPath $g.HeroArt)
        if ($hasArt -and $hasHero) { continue }
        if ("$($g.UninstallArgs)" -notmatch '-uninstall=(\w+)' -or -not $RockstarSteamApps[$Matches[1]]) { continue }
        $id = $RockstarSteamApps[$Matches[1]]
        foreach ($pick in @(@{ File = "library_600x900_2x.jpg"; Name = "$id.jpg"; Hero = $false; Need = -not $hasArt },
                            @{ File = "library_hero.jpg"; Name = "$id hero.jpg"; Hero = $true; Need = -not $hasHero })) {
            if (-not $pick.Need) { continue }
            $path = Join-Path $CacheFolder $pick.Name
            if (Test-Path -LiteralPath $path) { if ($pick.Hero) { $g.HeroArt = $path } else { $g.Art = $path }; continue }
            $want += [PSCustomObject]@{ Game = $g; Url = "https://cdn.cloudflare.steamstatic.com/steam/apps/$id/$($pick.File)"; Path = $path; Hero = $pick.Hero }
        }
    }
    if ($want.Count -eq 0) { return }
    try {
        $null = New-Item -ItemType Directory -Force $CacheFolder
        Add-Type -AssemblyName System.Net.Http
        [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
        $client = New-Object System.Net.Http.HttpClient; $client.Timeout = [TimeSpan]::FromSeconds(20)
        foreach ($w in $want) { $w | Add-Member -NotePropertyName Task -NotePropertyValue $client.GetByteArrayAsync($w.Url) }
        try { $null = [System.Threading.Tasks.Task]::WaitAll([System.Threading.Tasks.Task[]]@($want.Task), [TimeSpan]::FromSeconds(30)) } catch { }
        $failed = 0
        foreach ($w in $want) {
            if ($w.Task.Status -eq "RanToCompletion" -and $w.Task.Result.Length -gt 0) {
                [IO.File]::WriteAllBytes($w.Path, $w.Task.Result)
                if ($w.Hero) { $w.Game.HeroArt = $w.Path } else { $w.Game.Art = $w.Path }
            } elseif (-not $w.Hero) { $failed++ }
        }
        $client.Dispose()
        if ($failed -gt 0) { Add-ScanError "Rockstar covers" "$failed cover(s) couldn't be downloaded - they'll be tried again next time" }
    } catch { Add-ScanError "Rockstar covers" $_.Exception.Message }
}

# Battle.net games: Battle.net keeps no labelled covers on the PC, so the official covers come
# from the same game's Steam page or Microsoft Store page (whichever has it). Downloaded once,
# kept in ArtCache\BattleNet as <name>.jpg / <name> hero.jpg.
$BattleNetCoverSources = @{
    "Diablo III"                          = @{ Store = "BZ84XLQBRHTG" }   # Diablo III: Eternal Collection
    "Diablo IV"                           = @{ Steam = 2344520 }
    "Call of Duty"                        = @{ Steam = 1938090 }
    "Call of Duty: Modern Warfare (2019)" = @{ Store = "9NVQBQ3F6W9W" }   # Modern Warfare - Digital Standard Edition
    "Overwatch 2"                         = @{ Steam = 2357570 }
    "Call of Duty: Black Ops Cold War"    = @{ Store = "9N863WLSHZGV" }
    "Call of Duty: Black Ops 4"           = @{ Store = "BZJWV056VNPB" }
    # EA app games (names as the EA scan lists them)
    "Battlefield 2042"                                    = @{ Steam = 1517290 }
    "Command & Conquer 3: Tiberium Wars and Kane's Wrath" = @{ Steam = 24790 }
    "Command & Conquer 4 Tiberian Twilight"               = @{ Steam = 47700 }
    "Command & Conquer Red Alert 3 and Uprising"          = @{ Steam = 17480 }
    "Need for Speed Unbound Palace Edition"               = @{ Steam = 1846380 }
    "Need for Speed Unbound"                              = @{ Steam = 1846380 }
    "Peggle"                                              = @{ Steam = 3480 }
    "Peggle Deluxe"                                       = @{ Steam = 3480 }
    "SimCity"                                             = @{ Store = "9NHMC3SJBGZK" }   # SimCity: Complete Edition
    "SimCity: Complete Edition"                           = @{ Store = "9NHMC3SJBGZK" }
    "Battlefield 1"                                       = @{ Steam = 1238840 }
    "Battlefield V"                                       = @{ Steam = 1238810 }
    "Apex Legends"                                        = @{ Steam = 1172470 }
    "Mass Effect Legendary Edition"                       = @{ Steam = 1328670 }
    # Not on Steam or the Store: a cover made from Blizzard's official logo (from Blizzard's own site)
    "World of Warcraft Classic Era"       = @{ Logo = "https://blz-contentstack-images.akamaized.net/v3/assets/blt9c12f249ac15c7ec/blt8b3f311b12c5b391/6a9222612437ed42f9d486c2/wow-classic.png"; Subtitle = "ERA" }
    "World of Warcraft Classic"           = @{ Logo = "https://blz-contentstack-images.akamaized.net/v3/assets/blt9c12f249ac15c7ec/blt8b3f311b12c5b391/6a9222612437ed42f9d486c2/wow-classic.png" }
    "World of Warcraft"                   = @{ Logo = "https://blz-contentstack-images.akamaized.net/v3/assets/blt9c12f249ac15c7ec/blt72d80cd6c38f4fb6/6a9224dc9b942e1a81f741e5/midnight-logo-homepage.png" }
    "StarCraft II"                        = @{ Logo = "https://blz-contentstack-images.akamaized.net/v3/assets/blt9c12f249ac15c7ec/blt2f9554037b40a4de/69644b1df4fa3fa5af01a31f/logo.webp?format=png" }
    "Diablo II: Resurrected"              = @{ Store = "9NQSX9D0HPRK" }   # Infernal Edition
    "Heroes of the Storm"                 = @{ Store = "9PBRN7JS4XPC" }
    "Call of Duty: Vanguard"              = @{ Steam = 1985820 }
    "Crash Bandicoot 4: It's About Time"  = @{ Steam = 1378990 }
    # Blizzard-only games: covers made from the official logos on each game's Blizzard site
    "Hearthstone"            = @{ Logo = "https://blz-contentstack-images.akamaized.net/v3/assets/bltc965041283bac56c/bltce748775e32f8c04/5f0769f35d2ae808119fb2dd/homepage_logo.png" }
    "Diablo Immortal"        = @{ Logo = "https://blz-contentstack-images.akamaized.net/v3/assets/blt9c12f249ac15c7ec/bltd356262dab2b6ab9/69b32f617ebce30008884ecb/di-logo-640.png" }
    "StarCraft: Remastered"  = @{ Logo = "https://blz-contentstack-images.akamaized.net/v3/assets/blt9c12f249ac15c7ec/blt1ff010bc61d5b9eb/6aa1fbadf8f124a920bcba58/logo.png"; Subtitle = "REMASTERED" }
    "StarCraft"              = @{ Logo = "https://blz-contentstack-images.akamaized.net/v3/assets/blt9c12f249ac15c7ec/blt1ff010bc61d5b9eb/6aa1fbadf8f124a920bcba58/logo.png"; Subtitle = "REMASTERED" }   # its name in "Apps & features"
    "Warcraft III: Reforged" = @{ Logo = "https://blz-contentstack-images.akamaized.net/v3/assets/blt9c12f249ac15c7ec/bltd8ce6d824cae2111/6aa881722c0580f8cc27401a/rebirth_mobile_logo.png" }
    "Warcraft III"           = @{ Logo = "https://blz-contentstack-images.akamaized.net/v3/assets/blt9c12f249ac15c7ec/bltd8ce6d824cae2111/6aa881722c0580f8cc27401a/rebirth_mobile_logo.png" }
    "Warcraft Rumble"        = @{ Logo = "https://blz-contentstack-images.akamaized.net/v3/assets/blt7dfe5c83c8dfe10f/blta47423b964dee8f9/64a5dd370204a75e932022a1/RumbleLogo_enus.png" }
}

# A 600 x 900 cover from a logo with a see-through background: the logo in the middle of a deep
# blue backdrop with a warm glow at the bottom, and an optional word under it (e.g. "ERA")
function New-LogoCover($LogoFile, $Subtitle, $Out) {
    $W = 600; $H = 900
    $logo = Read-ImageFile $LogoFile
    $dv = [System.Windows.Media.DrawingVisual]::new(); $dc = $dv.RenderOpen()
    $bg = [System.Windows.Media.RadialGradientBrush]::new(); $bg.Center = "0.5,0.42"; $bg.GradientOrigin = "0.5,0.42"; $bg.RadiusX = 0.9; $bg.RadiusY = 0.7
    foreach ($st in @(@(0, 34, 78, 140), @(0.45, 14, 34, 70), @(1, 4, 8, 18))) { $bg.GradientStops.Add([System.Windows.Media.GradientStop]::new([System.Windows.Media.Color]::FromRgb($st[1], $st[2], $st[3]), $st[0])) }
    $dc.DrawRectangle($bg, $null, [System.Windows.Rect]::new(0, 0, $W, $H))
    $glow = [System.Windows.Media.RadialGradientBrush]::new(); $glow.Center = "0.5,1"; $glow.GradientOrigin = "0.5,1"; $glow.RadiusX = 0.8; $glow.RadiusY = 0.45
    $glow.GradientStops.Add([System.Windows.Media.GradientStop]::new([System.Windows.Media.Color]::FromArgb(110, 230, 160, 60), 0))
    $glow.GradientStops.Add([System.Windows.Media.GradientStop]::new([System.Windows.Media.Color]::FromArgb(0, 230, 160, 60), 1))
    $dc.DrawRectangle($glow, $null, [System.Windows.Rect]::new(0, 0, $W, $H))
    $lw = 540; $lh = $lw * $logo.PixelHeight / $logo.PixelWidth; $top = ($H - $lh) / 2 - 40
    $dc.DrawImage($logo, [System.Windows.Rect]::new(($W - $lw) / 2, $top, $lw, $lh))
    if ($Subtitle) {
        $face = [System.Windows.Media.Typeface]::new([System.Windows.Media.FontFamily]::new("Georgia"), "Normal", "Bold", "Normal")
        $t = [System.Windows.Media.FormattedText]::new($Subtitle, [Globalization.CultureInfo]::InvariantCulture, "LeftToRight", $face, 34, [System.Windows.Media.SolidColorBrush]::new([System.Windows.Media.Color]::FromRgb(245, 225, 170)), 1.0)
        $dc.DrawText($t, [System.Windows.Point]::new(($W - $t.Width) / 2, $top + $lh + 26))
    }
    $dc.Close()
    $bmp = [System.Windows.Media.Imaging.RenderTargetBitmap]::new($W, $H, 96, 96, [System.Windows.Media.PixelFormats]::Pbgra32); $bmp.Render($dv)
    $enc = [System.Windows.Media.Imaging.JpegBitmapEncoder]::new(); $enc.QualityLevel = 90
    $enc.Frames.Add([System.Windows.Media.Imaging.BitmapFrame]::Create($bmp))
    $fs = [IO.File]::Create($Out); try { $enc.Save($fs) } finally { $fs.Dispose() }
}
# (Also used for EA app games: Add-BattleNetCovers $games $folder "EA")
function Add-BattleNetCovers($Games, $CacheFolder, $Source = "Battle.net") {
    $want = @()          # what to download: game, url, file, banner?
    $storeIds = @{}      # Store product id -> games that need its pictures
    $logoNeeds = @()     # covers to draw from a logo once it's downloaded
    foreach ($g in $Games) {
        if ($g.Source -ne $Source) { continue }
        $src = $BattleNetCoverSources[$g.Name]
        if (-not $src) { continue }
        $hasArt = $g.Art -and (Test-Path -LiteralPath $g.Art); $hasHero = $g.HeroArt -and (Test-Path -LiteralPath $g.HeroArt)
        $base = Join-Path $CacheFolder (Get-NormalizedName $g.Name)
        $coverFile = "$base.jpg"; $heroFile = "$base hero.jpg"
        if (-not $hasArt -and (Test-Path -LiteralPath $coverFile)) { $g.Art = $coverFile; $hasArt = $true }
        if (-not $hasHero -and (Test-Path -LiteralPath $heroFile)) { $g.HeroArt = $heroFile; $hasHero = $true }
        if ($src.Logo) {
            # Cover made from a logo: download the logo once, then draw the cover (no banner)
            if ($hasArt) { continue }
            # named after Blizzard's id for the image (the folder before the file name), as file names repeat ("logo.webp")
            $segments = ([Uri]$src.Logo).Segments
            $logoFile = Join-Path $CacheFolder ("logo " + $segments[$segments.Count - 2].Trim('/') + ".png")
            $logoNeeds += [PSCustomObject]@{ Game = $g; Logo = $logoFile; Subtitle = $src.Subtitle; Cover = $coverFile }
            if (-not (Test-Path -LiteralPath $logoFile) -and -not ($want | Where-Object { $_.Path -eq $logoFile })) {
                $want += [PSCustomObject]@{ Game = $null; Url = $src.Logo; Path = $logoFile; Hero = $false }
            }
            continue
        }
        if ($hasArt -and $hasHero) { continue }
        if ($src.Steam) {
            if (-not $hasArt)  { $want += [PSCustomObject]@{ Game = $g; Url = "https://cdn.cloudflare.steamstatic.com/steam/apps/$($src.Steam)/library_600x900_2x.jpg"; Path = $coverFile; Hero = $false } }
            if (-not $hasHero) { $want += [PSCustomObject]@{ Game = $g; Url = "https://cdn.cloudflare.steamstatic.com/steam/apps/$($src.Steam)/library_hero.jpg"; Path = $heroFile; Hero = $true } }
        } elseif ($src.Store) {
            if (-not $storeIds[$src.Store]) { $storeIds[$src.Store] = @() }
            $storeIds[$src.Store] += [PSCustomObject]@{ Game = $g; Cover = $coverFile; Hero = $heroFile; NeedArt = -not $hasArt; NeedHero = -not $hasHero }
        }
    }
    if ($want.Count -eq 0 -and $storeIds.Count -eq 0 -and $logoNeeds.Count -eq 0) { return }
    try {
        $null = New-Item -ItemType Directory -Force $CacheFolder
        Add-Type -AssemblyName System.Net.Http
        [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
        $client = New-Object System.Net.Http.HttpClient; $client.Timeout = [TimeSpan]::FromSeconds(20)

        # Microsoft Store: one catalogue request for every product, then its poster and hero art
        if ($storeIds.Count -gt 0) {
            $url = "https://displaycatalog.mp.microsoft.com/v7.0/products?bigIds=$(@($storeIds.Keys) -join ',')&market=US&languages=en-us"
            $task = $client.GetStringAsync($url)
            try { $null = $task.Wait([TimeSpan]::FromSeconds(20)) } catch { }
            if ($task.Status -eq "RanToCompletion") {
                foreach ($p in (ConvertFrom-Json $task.Result).Products) {
                    $images = $p.LocalizedProperties[0].Images
                    $poster = $images | Where-Object { $_.ImagePurpose -eq "Poster" } | Select-Object -First 1
                    $hero   = $images | Where-Object { $_.ImagePurpose -eq "SuperHeroArt" } | Select-Object -First 1
                    foreach ($need in @($storeIds[$p.ProductId])) {
                        if ($need.NeedArt -and $poster) { $want += [PSCustomObject]@{ Game = $need.Game; Url = "https:" + ($poster.Uri -replace '^https?:', '') + "?w=600&h=900"; Path = $need.Cover; Hero = $false } }
                        if ($need.NeedHero -and $hero) { $want += [PSCustomObject]@{ Game = $need.Game; Url = "https:" + ($hero.Uri -replace '^https?:', '') + "?w=1920"; Path = $need.Hero; Hero = $true } }
                    }
                }
            } else { Add-ScanError "$Source covers" "The Microsoft Store couldn't be reached - covers will be tried again next time" }
        }

        # Only these image servers are used: Steam's, the Microsoft Store's and Blizzard's own site
        $want = @($want | Where-Object { ([Uri]$_.Url).Host -in "cdn.cloudflare.steamstatic.com", "store-images.s-microsoft.com", "blz-contentstack-images.akamaized.net" })
        foreach ($w in $want) { $w | Add-Member -NotePropertyName Task -NotePropertyValue $client.GetByteArrayAsync($w.Url) -Force }
        if ($want.Count -gt 0) { try { $null = [System.Threading.Tasks.Task]::WaitAll([System.Threading.Tasks.Task[]]@($want.Task), [TimeSpan]::FromSeconds(40)) } catch { } }
        $failed = 0
        foreach ($w in $want) {
            if ($w.Task.Status -eq "RanToCompletion" -and $w.Task.Result.Length -gt 0) {
                [IO.File]::WriteAllBytes($w.Path, $w.Task.Result)
                if (-not $w.Game) { continue }                     # a logo - its cover is drawn below
                if ($w.Hero) { $w.Game.HeroArt = $w.Path } else { $w.Game.Art = $w.Path }
            } elseif (-not $w.Hero) { $failed++ }
        }
        $client.Dispose()
        foreach ($n in $logoNeeds) {
            if (-not (Test-Path -LiteralPath $n.Logo)) { continue }
            try { New-LogoCover $n.Logo $n.Subtitle $n.Cover; $n.Game.Art = $n.Cover } catch { Add-ScanError "$Source covers" "Couldn't make the cover for $($n.Game.Name): $($_.Exception.Message)" }
        }
        if ($failed -gt 0) { Add-ScanError "$Source covers" "$failed cover(s) couldn't be downloaded - they'll be tried again next time" }
    } catch { Add-ScanError "$Source covers" $_.Exception.Message }
}

# Battlestate games: the Battlestate launcher ships each game's key art (Content\img\main_art.jpg
# for Escape from Tarkov, arena_art.jpg for Arena). The top part, where the characters are, is cut
# out as a wide banner and saved once in ArtCache\Banners - nothing is downloaded.
function Add-BattlestateBanners($Games, $BannerFolder) {
    foreach ($g in $Games) {
        if ($g.Source -ne "Battlestate" -or $g.HeroArt -or -not $g.Launch) { continue }
        $img = Join-Path (Split-Path $g.Launch -Parent) "Content\img"
        $source = Join-Path $img $(if ($g.Name -match 'Arena') { "arena_art.jpg" } else { "main_art.jpg" })
        if (-not (Test-Path -LiteralPath $source)) { continue }
        $banner = Join-Path $BannerFolder ("Battlestate " + (Get-NormalizedName $g.Name) + ".jpg")
        try {
            # (made again if the launcher's art changes, or if it was made by an older version of this code)
            $bannerVersion = 2
            $marker = "$banner.v$bannerVersion"
            if (-not (Test-Path -LiteralPath $banner) -or -not (Test-Path -LiteralPath $marker) -or
                (Get-Item -LiteralPath $source).LastWriteTime -gt (Get-Item -LiteralPath $banner).LastWriteTime) {
                Get-ChildItem -LiteralPath $BannerFolder -Filter "$(Split-Path $banner -Leaf).v*" -ErrorAction SilentlyContinue | Remove-Item -Force -ErrorAction SilentlyContinue
                $null = New-Item -ItemType Directory -Force $BannerFolder
                $bmp = [System.Windows.Media.Imaging.BitmapImage]::new()
                $bmp.BeginInit(); $bmp.UriSource = [Uri]::new($source); $bmp.CacheOption = "OnLoad"; $bmp.EndInit()
                $w = $bmp.PixelWidth
                $h = [Math]::Min([int]($w / 3.1), $bmp.PixelHeight)                  # same shape as Steam's banners
                $top = [Math]::Min([int]($bmp.PixelHeight * 0.12), $bmp.PixelHeight - $h)   # around the characters
                $crop = [System.Windows.Media.Imaging.CroppedBitmap]::new($bmp, [System.Windows.Int32Rect]::new(0, $top, $w, $h))
                $enc = [System.Windows.Media.Imaging.JpegBitmapEncoder]::new(); $enc.QualityLevel = 90
                $enc.Frames.Add([System.Windows.Media.Imaging.BitmapFrame]::Create($crop))
                $fs = [IO.File]::Create($banner); try { $enc.Save($fs) } finally { $fs.Dispose() }
                $null = New-Item -ItemType File -Force $marker
            }
            $g.HeroArt = $banner
        } catch { Add-ScanError "Banners ($($g.Name))" $_.Exception.Message }
    }
}

# Covers for Epic games you have installed (Epic only keeps their covers online)
function Add-EpicInstalledCovers($Games, $Catalog, $ArtCacheFolder) {
    $byAppName = @{}
    foreach ($item in $Catalog) {
        foreach ($r in $item.releaseInfo) { if ($r.appId -and -not $byAppName[$r.appId]) { $byAppName[$r.appId] = $item } }
    }
    foreach ($g in $Games) {
        if ($g.Art -or $g.Launch -notmatch '%3A([^%?]+)\?action') { continue }    # already has a picture
        $item = $byAppName[$Matches[1]]
        if ($item) { Set-EpicCover $g $item $ArtCacheFolder }
    }
}

function Get-EpicOwnedGames($InstalledAppNames, $ArtCacheFolder, $Catalog) {

    $json = $Catalog
    if (-not $json) { return }

    $installed = @{}
    foreach ($n in $InstalledAppNames) { $installed[$n] = $true }
    $seen = @{}

    foreach ($item in $json) {
        $paths = foreach ($c in $item.categories) { [string]$c.path }
        if ($paths -notcontains "games") { continue }
        if ($item.mainGameItem -and $item.mainGameItem.id) { continue }                 # DLC / add-ons
        if ($item.title -match 'Test Environment|Public Testing|Beta$') { continue }     # test builds
        $appName = @($item.releaseInfo | ForEach-Object { $_.appId } | Where-Object { $_ })[0]
        if (-not $appName -or $installed[$appName] -or $seen[$appName]) { continue }
        $seen[$appName] = $true

        $game = New-OwnedGameEntry $item.title "Epic" ("com.epicgames.launcher://apps/{0}%3A{1}%3A{2}?action=install" -f $item.namespace, $item.id, $appName) $null

        Set-EpicCover $game $item $ArtCacheFolder
        $game
    }
}

# Download Epic covers that aren't saved yet (all at once, in parallel). Only Epic's own
# image servers are contacted, and each cover is downloaded once, then kept in ArtCache.
function Save-EpicCovers($Games, $ArtCacheFolder) {

    $wanted = @($Games | Where-Object { $_.ArtUrl -and -not (Test-Path -LiteralPath $_.Art) })
    if ($wanted.Count -eq 0) { return }
    $null = New-Item -ItemType Directory -Force $ArtCacheFolder

    try {
        Add-Type -AssemblyName System.Net.Http
        [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
        $client = New-Object System.Net.Http.HttpClient
        $client.Timeout = [TimeSpan]::FromSeconds(20)

        $jobs = @()
        foreach ($g in $wanted) {
            $uri = [Uri]$g.ArtUrl
            if ($uri.Scheme -ne "https" -or $uri.Host -notmatch '(^|\.)(epicgames\.com|unrealengine\.com)$') { continue }
            # Epic's image server can send a smaller version (covers show at most 160 x 240)
            $small = if ($uri.Query) { $g.ArtUrl } else { $g.ArtUrl + "?w=360&h=480&resize=1" }
            $jobs += [PSCustomObject]@{ Game = $g; Task = $client.GetByteArrayAsync($small) }
        }
        if ($jobs.Count -gt 0) {
            try { $null = [System.Threading.Tasks.Task]::WaitAll([System.Threading.Tasks.Task[]]@($jobs.Task), [TimeSpan]::FromSeconds(30)) } catch { }
        }
        $failed = 0
        foreach ($j in $jobs) {
            if ($j.Task.Status -eq "RanToCompletion" -and $j.Task.Result.Length -gt 0) { [IO.File]::WriteAllBytes($j.Game.Art, $j.Task.Result) }
            else { $failed++ }
        }
        $client.Dispose()
        if ($failed -gt 0) { Add-ScanError "Epic covers" "$failed cover(s) couldn't be downloaded - they'll be tried again next time" }
    } catch {
        Add-ScanError "Epic covers" $_.Exception.Message
    }

    # Anything that didn't download shows as a name tile for now
    foreach ($g in $wanted) { if (-not (Test-Path -LiteralPath $g.Art)) { $g.Art = $null } }

}

function Get-EpicGames {

    $manifests = "C:\ProgramData\Epic\EpicGamesLauncher\Data\Manifests"
    if (-not (Test-Path $manifests)) { return }

    foreach ($file in Get-ChildItem $manifests -Filter "*.item") {
        try { $m = Get-Content -Raw -Encoding UTF8 $file.FullName | ConvertFrom-Json } catch { continue }
        if ($m.AppCategories -notcontains "games" -or $m.bIsIncompleteInstall) { continue }

        # Epic doesn't keep cover art on disk, so no Art here (use the GameArt folder)
        $id = "{0}%3A{1}%3A{2}" -f $m.CatalogNamespace, $m.CatalogItemId, $m.AppName
        $game = New-GameEntry $m.DisplayName "Epic" "com.epicgames.launcher://apps/$($id)?action=launch&silent=true" $null
        $game.InstallFolder = $m.InstallLocation
        # Epic doesn't let other apps uninstall its games, so open the launcher and say where to click
        Set-GameUninstall $game "com.epicgames.launcher://store" $null ("Epic doesn't let other apps uninstall its games, so the Epic Games Launcher will open.`n`n" +
            "Go to Library, click the three dots under $($m.DisplayName) and choose Uninstall.")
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

            $game = New-GameEntry $name "Xbox" "shell:AppsFolder\$appId" $art
            $game.InstallFolder = $content       # C:\XboxGames\<game>\Content
            # Xbox games are uninstalled through Windows Settings
            Set-GameUninstall $game "ms-settings:appsfeatures" $null ("Windows Settings will open on Installed apps.`n`n" +
                "Search for $name, click the three dots next to it and choose Uninstall.")
        }
        catch {
            Add-ScanError "Xbox ($($folder.Name))" $_.Exception.Message
        }
    }
}

# An Xbox game whose picture is only a small square logo from its package (not a cover)
function Test-XboxLogoArt($Game) {
    $Game.Source -eq "Xbox" -and $Game.IsInstalled -and
        (-not $Game.Art -or (Split-Path $Game.Art -Leaf) -match 'logo')
}

# "Frostpunk 2: PC Edition" / "Minecraft Legends - Windows" / "Crimson Skies®" -> the plain game name, normalised
function Get-XboxBaseName($Name) {
    Get-NormalizedName ($Name -replace '[®™©]', '' -replace '\s*[-:–]\s*(PC Edition|Windows( Edition)?|for Windows( 10)?)\s*$', '' -replace '\s+PC Edition\s*$', '')
}

# Xbox games that are also in your Steam or Epic library: use that cover (and banner) instead of the logo
function Add-XboxCoversFromOtherLaunchers($Games) {
    $covers = @{}
    foreach ($g in $Games) {
        if ($g.Source -in "Steam", "Epic" -and $g.Art -and (Test-Path -LiteralPath $g.Art)) {
            $k = Get-XboxBaseName $g.Name
            if (-not $covers.ContainsKey($k) -or ($g.HeroArt -and -not $covers[$k].HeroArt)) { $covers[$k] = $g }
        }
    }
    foreach ($g in $Games) {
        if (-not (Test-XboxLogoArt $g)) { continue }
        $match = $covers[(Get-XboxBaseName $g.Name)]
        if ($match) {
            $g.Art = $match.Art
            if (-not $g.HeroArt -and $match.HeroArt) { $g.HeroArt = $match.HeroArt }
        }
    }
}

# Covers for Xbox games from Microsoft's own Store catalogue: the Store's 2:3 poster for the
# tile and its wide hero art for the details-page banner. Looked up by the game's package
# name, downloaded once and kept in ArtCache\Xbox (<package>.jpg / <package> hero.jpg).
# Only Microsoft's servers are contacted, and only for games still showing a logo.
function Add-XboxStoreCovers($Games, $CacheFolder, [switch]$Retry) {

    $want = @($Games | Where-Object { Test-XboxLogoArt $_ })
    if ($want.Count -eq 0) { return }
    $null = New-Item -ItemType Directory -Force $CacheFolder

    # Saved already? (".none" = the Store has no poster for it, so don't ask every scan)
    $lookups = @()
    foreach ($g in $want) {
        $pfn = $g.Launch -replace '^shell:AppsFolder\\', '' -replace '!.*$', ''
        if (-not $pfn -or $pfn -notmatch '^[\w.\-]+_\w+$') { continue }
        $cover = Get-ChildItem -LiteralPath $CacheFolder -File -Filter "$pfn.*" -ErrorAction SilentlyContinue | Where-Object { $_.Extension -ne ".none" } | Select-Object -First 1
        $hero  = Get-ChildItem -LiteralPath $CacheFolder -File -Filter "$pfn hero.*" -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($cover) { $g.Art = $cover.FullName; if ($hero -and -not $g.HeroArt) { $g.HeroArt = $hero.FullName }; continue }
        # (Refresh asks again, in case the Store has added a poster since)
        if (-not $Retry -and (Test-Path -LiteralPath (Join-Path $CacheFolder "$pfn.none"))) { continue }
        $lookups += [PSCustomObject]@{ Game = $g; Pfn = $pfn }
    }
    if ($lookups.Count -eq 0) { return }

    try {
        Add-Type -AssemblyName System.Net.Http
        [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
        $client = New-Object System.Net.Http.HttpClient
        $client.Timeout = [TimeSpan]::FromSeconds(20)

        # 1. Ask the Store catalogue about every game at once
        foreach ($l in $lookups) {
            $url = "https://displaycatalog.mp.microsoft.com/v7.0/products/lookup?alternateId=PackageFamilyName&value=$([Uri]::EscapeDataString($l.Pfn))&market=US&languages=en-us&fieldsTemplate=details"
            $l | Add-Member -NotePropertyName Task -NotePropertyValue $client.GetStringAsync($url)
        }
        try { $null = [System.Threading.Tasks.Task]::WaitAll([System.Threading.Tasks.Task[]]@($lookups.Task), [TimeSpan]::FromSeconds(30)) } catch { }

        # 2. Download each poster (600 x 900) and hero art (1920 wide) - Microsoft's image server resizes them
        $downloads = @()
        $failed = 0
        foreach ($l in $lookups) {
            if ($l.Task.Status -ne "RanToCompletion") { $failed++; continue }
            $images = @()
            try { $images = @((ConvertFrom-Json $l.Task.Result).Products | Select-Object -First 1 | ForEach-Object { $_.LocalizedProperties[0].Images }) } catch { }
            $poster = $images | Where-Object { $_.ImagePurpose -eq "Poster" } | Select-Object -First 1
            $hero   = $images | Where-Object { $_.ImagePurpose -eq "SuperHeroArt" } | Select-Object -First 1
            if (-not $poster) { $null = New-Item -ItemType File -Force (Join-Path $CacheFolder "$($l.Pfn).none"); continue }
            foreach ($pick in @(@{ Image = $poster; Suffix = ""; Size = "?w=600&h=900" }, @{ Image = $hero; Suffix = " hero"; Size = "?w=1920" })) {
                if (-not $pick.Image) { continue }
                $uri = [Uri]("https:" + ($pick.Image.Uri -replace '^https?:', ''))
                if ($uri.Host -ne "store-images.s-microsoft.com") { continue }
                $downloads += [PSCustomObject]@{ Game = $l.Game; Name = $l.Pfn + $pick.Suffix; IsHero = [bool]$pick.Suffix; Task = $client.GetByteArrayAsync($uri.AbsoluteUri + $pick.Size) }
            }
        }
        if ($downloads.Count -gt 0) {
            try { $null = [System.Threading.Tasks.Task]::WaitAll([System.Threading.Tasks.Task[]]@($downloads.Task), [TimeSpan]::FromSeconds(60)) } catch { }
        }
        foreach ($d in $downloads) {
            if ($d.Task.Status -ne "RanToCompletion" -or $d.Task.Result.Length -eq 0) { if (-not $d.IsHero) { $failed++ }; continue }
            $bytes = $d.Task.Result
            $ext = if ($bytes[0] -eq 0x89 -and $bytes[1] -eq 0x50) { ".png" } else { ".jpg" }
            $path = Join-Path $CacheFolder ($d.Name + $ext)
            [IO.File]::WriteAllBytes($path, $bytes)
            if ($d.IsHero) { if (-not $d.Game.HeroArt) { $d.Game.HeroArt = $path } } else { $d.Game.Art = $path }
        }
        $client.Dispose()
        if ($failed -gt 0) { Add-ScanError "Xbox covers" "$failed cover(s) couldn't be downloaded - they'll be tried again next time" }
    } catch {
        Add-ScanError "Xbox covers" $_.Exception.Message
    }
}

# -----------------------------------------
#  Missing covers (Refresh). Games that still have no cover after everything above:
#   - Steam games: the cover (and banner) straight from Steam's image server, by app id.
#     Steam only keeps pictures on the PC for games it has shown recently.
#   - Any other game: searched by name in the Steam store, then the Microsoft Store. A result is
#     only used when its name is exactly the game's name, so another game's art can't slip in.
#  Found covers are kept in ArtCache\Steam (Steam games) and ArtCache\Search (others), so later
#  scans use them without searching. Searching / downloading only happens when $Download is set
#  (the Refresh button); normal scans just pick up what was saved.
#  Returns how many new covers were downloaded.
# -----------------------------------------
function Get-PlainName($Name) { Get-NormalizedName ($Name -replace '[™®©]', '' -replace '&', ' and ') }

# The main game's name for a test / beta branch ("Starbound - Unstable" -> "Starbound"), else $null.
# Stores publish no pictures for these branches, so they use the main game's cover.
$VariantSuffix = '\s*(?:[-–:]\s*|\(\s*)(?:Unstable|Beta|Open Beta|Public Beta|Public Test(?: Server| Realm)?|PTS|PTR|Test Server|Testing|Playtest|Experimental|Nightly|Preview)\s*\)?\s*$'
function Get-BaseGameName($Name) {
    $base = "$Name" -replace $VariantSuffix, ''
    if ($base -and $base -ne $Name) { $base.Trim() } else { $null }
}

function Add-MissingCovers($Games, $CacheRoot, [switch]$Download) {
    $steamFolder = Join-Path $CacheRoot "Steam"
    $searchFolder = Join-Path $CacheRoot "Search"
    $missing = @($Games | Where-Object { -not $_.Art -or -not (Test-Path -LiteralPath $_.Art) })

    # Test / beta branches: the main game's cover when the library has it
    $byName = @{}
    foreach ($g in $Games) { if ($g.Art -and (Test-Path -LiteralPath $g.Art)) { $byName[(Get-PlainName $g.Name)] = $g } }
    foreach ($g in $missing) {
        $base = Get-BaseGameName $g.Name
        if ($base -and $byName.ContainsKey((Get-PlainName $base))) {
            $main = $byName[(Get-PlainName $base)]
            $g.Art = $main.Art
            if (-not $g.HeroArt -and $main.HeroArt) { $g.HeroArt = $main.HeroArt }
        }
    }
    $missing = @($missing | Where-Object { -not $_.Art })

    $toSearch = @()
    $want = @()          # downloads: Game, Urls (tried in turn), Path, Hero
    foreach ($g in $missing) {
        $base = Get-BaseGameName $g.Name
        if ($base) {
            # Branch whose main game isn't in the library: search for the main game by name
            $cover = Join-Path $searchFolder ((Get-PlainName $base) + ".jpg")
            $hero = $cover -replace '\.jpg$', ' hero.jpg'
            if (Test-Path -LiteralPath $cover) { $g.Art = $cover; if (-not $g.HeroArt -and (Test-Path -LiteralPath $hero)) { $g.HeroArt = $hero }; continue }
            if ($Download) { $toSearch += [PSCustomObject]@{ Game = $g; Path = $cover; Name = $base } }
            continue
        }
        if ($g.Source -eq "Steam") {
            $link = if ($g.IsInstalled) { $g.Launch } else { $g.InstallTarget }
            if ("$link" -notmatch '(\d+)$') { continue }
            $id = $Matches[1]
            $cover = Join-Path $steamFolder "$id.jpg"; $hero = Join-Path $steamFolder "$id hero.jpg"
            if (Test-Path -LiteralPath $cover) { $g.Art = $cover; if (-not $g.HeroArt -and (Test-Path -LiteralPath $hero)) { $g.HeroArt = $hero }; continue }
            if (-not $Download) { continue }
            $want += [PSCustomObject]@{ Game = $g; Path = $cover; Hero = $false
                Urls = @("https://cdn.cloudflare.steamstatic.com/steam/apps/$id/library_600x900_2x.jpg",
                         "https://shared.cloudflare.steamstatic.com/store_item_assets/steam/apps/$id/library_600x900_2x.jpg",
                         "https://cdn.cloudflare.steamstatic.com/steam/apps/$id/library_600x900.jpg") }
            if (-not $g.HeroArt) {
                $want += [PSCustomObject]@{ Game = $g; Path = $hero; Hero = $true
                    Urls = @("https://cdn.cloudflare.steamstatic.com/steam/apps/$id/library_hero.jpg",
                             "https://shared.cloudflare.steamstatic.com/store_item_assets/steam/apps/$id/library_hero.jpg") }
            }
        } else {
            $cover = Join-Path $searchFolder ((Get-PlainName $g.Name) + ".jpg")
            $hero = $cover -replace '\.jpg$', ' hero.jpg'
            if (Test-Path -LiteralPath $cover) { $g.Art = $cover; if (-not $g.HeroArt -and (Test-Path -LiteralPath $hero)) { $g.HeroArt = $hero }; continue }
            if ($Download -and (Get-PlainName $g.Name)) { $toSearch += [PSCustomObject]@{ Game = $g; Path = $cover; Name = $g.Name } }
        }
    }
    if ($want.Count -eq 0 -and $toSearch.Count -eq 0) { return 0 }

    $added = 0
    try {
        $null = New-Item -ItemType Directory -Force $steamFolder, $searchFolder
        Add-Type -AssemblyName System.Net.Http
        [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
        $client = New-Object System.Net.Http.HttpClient; $client.Timeout = [TimeSpan]::FromSeconds(20)

        # Search by name (at most 40 games per Refresh, so it never takes long)
        $searches = @($toSearch | Select-Object -First 40)
        foreach ($s in $searches) {
            $term = [Uri]::EscapeDataString(($s.Name -replace '[™®©]', ''))
            $s | Add-Member -NotePropertyName Steam -NotePropertyValue $client.GetStringAsync("https://store.steampowered.com/api/storesearch/?cc=us&l=en&term=$term") -Force
            $s | Add-Member -NotePropertyName Store -NotePropertyValue $client.GetStringAsync("https://displaycatalog.mp.microsoft.com/v7.0/productFamilies/autosuggest?market=US&languages=en-US&productFamilyNames=Games&query=$term") -Force
        }
        if ($searches) { try { $null = [System.Threading.Tasks.Task]::WaitAll([System.Threading.Tasks.Task[]](@($searches.Steam) + @($searches.Store)), [TimeSpan]::FromSeconds(30)) } catch { } }
        $storeIds = @{}
        foreach ($s in $searches) {
            $want_name = Get-PlainName $s.Name
            $steamHit = $null
            if ($s.Steam.Status -eq "RanToCompletion") {
                try { $steamHit = (ConvertFrom-Json $s.Steam.Result).items | Where-Object { (Get-PlainName $_.name) -eq $want_name } | Select-Object -First 1 } catch { }
            }
            if ($steamHit) {
                $id = $steamHit.id
                $want += [PSCustomObject]@{ Game = $s.Game; Path = $s.Path; Hero = $false
                    Urls = @("https://cdn.cloudflare.steamstatic.com/steam/apps/$id/library_600x900_2x.jpg",
                             "https://shared.cloudflare.steamstatic.com/store_item_assets/steam/apps/$id/library_600x900_2x.jpg") }
                if (-not $s.Game.HeroArt) {
                    $want += [PSCustomObject]@{ Game = $s.Game; Path = ($s.Path -replace '\.jpg$', ' hero.jpg'); Hero = $true
                        Urls = @("https://cdn.cloudflare.steamstatic.com/steam/apps/$id/library_hero.jpg",
                                 "https://shared.cloudflare.steamstatic.com/store_item_assets/steam/apps/$id/library_hero.jpg") }
                }
                continue
            }
            if ($s.Store.Status -eq "RanToCompletion") {
                try {
                    $hit = (ConvertFrom-Json $s.Store.Result).Results | ForEach-Object { $_.Products } | Where-Object { (Get-PlainName $_.Title) -eq $want_name } | Select-Object -First 1
                    if ($hit) { $storeIds[$hit.ProductId] = $s }
                } catch { }
            }
        }
        # Microsoft Store matches: their posters
        if ($storeIds.Count) {
            $task = $client.GetStringAsync("https://displaycatalog.mp.microsoft.com/v7.0/products?bigIds=$(@($storeIds.Keys) -join ',')&market=US&languages=en-us")
            try { $null = $task.Wait([TimeSpan]::FromSeconds(20)) } catch { }
            if ($task.Status -eq "RanToCompletion") {
                foreach ($p in (ConvertFrom-Json $task.Result).Products) {
                    $poster = $p.LocalizedProperties[0].Images | Where-Object { $_.ImagePurpose -eq "Poster" } | Select-Object -First 1
                    $s = $storeIds[$p.ProductId]
                    if ($poster -and $s) { $want += [PSCustomObject]@{ Game = $s.Game; Path = $s.Path; Hero = $false; Urls = @("https:" + ($poster.Uri -replace '^https?:', '') + "?w=600&h=900") } }
                }
            }
        }

        # Download: each picture tries its addresses in turn until one works
        $allowed = "cdn.cloudflare.steamstatic.com", "shared.cloudflare.steamstatic.com", "store-images.s-microsoft.com"
        $round = 0
        $pending = @($want)
        while ($pending.Count -and $round -lt 3) {
            $tries = @()
            foreach ($w in $pending) {
                if ($round -ge $w.Urls.Count) { continue }
                $url = $w.Urls[$round]
                if (([Uri]$url).Host -notin $allowed) { continue }
                $tries += [PSCustomObject]@{ Want = $w; Task = $client.GetByteArrayAsync($url) }
            }
            if (-not $tries) { break }
            try { $null = [System.Threading.Tasks.Task]::WaitAll([System.Threading.Tasks.Task[]]@($tries.Task), [TimeSpan]::FromSeconds(40)) } catch { }
            $pending = @()
            foreach ($t in $tries) {
                if ($t.Task.Status -eq "RanToCompletion" -and $t.Task.Result.Length -gt 1000) {
                    [IO.File]::WriteAllBytes($t.Want.Path, $t.Task.Result)
                    if ($t.Want.Hero) { $t.Want.Game.HeroArt = $t.Want.Path } else { $t.Want.Game.Art = $t.Want.Path; $added++ }
                } else { $pending += $t.Want }
            }
            $round++
        }
        $client.Dispose()
    } catch { Add-ScanError "Missing covers" $_.Exception.Message }
    return $added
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
                            UninstallString = $k.GetValue("UninstallString")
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

        if ($exe) {
            $game = Set-FileLocation (Set-UninstallFromEntry (New-GameEntry $e.DisplayName "Battle.net" $exe $null) $e) $exe
            # Some games' registered program is a small starter in a side folder (StarCraft II:
            # Support\SC2Switcher.exe) while the game itself runs from elsewhere in its folder. Use the
            # whole install folder then, so the play tracker sees the game running.
            if (((Split-Path (Split-Path $exe -Parent) -Leaf) -match '^Support(64)?$' -or (Split-Path $exe -Leaf) -match 'Switcher|Launcher') -and
                $e.InstallLocation -and (Test-Path -LiteralPath $e.InstallLocation)) {
                $game.InstallFolder = $e.InstallLocation.TrimEnd('\')
            }
            $game
        }
    }
}

# Battle.net games you own but haven't installed. Battle.net keeps no full library on the PC,
# but its settings file (%APPDATA%\Battle.net\Battle.net.config, "Games") lists every game
# played or installed through it on this PC - so those are games you own. Install opens the
# game's page in Battle.net (battlenet://<code>), where you can install it.
# Product code -> name and the code Battle.net's links use
$BattleNetProducts = @{
    diablo3 = @("Diablo III", "D3");                 fenris = @("Diablo IV", "Fen")
    osi = @("Diablo II: Resurrected", "OSI");        anbs = @("Diablo Immortal", "ANBS")
    wow = @("World of Warcraft", "WoW");             wow_classic = @("World of Warcraft Classic", "WoWC")
    wow_classic_era = @("World of Warcraft Classic Era", "WoWC"); wowf = @("World of Warcraft Classic Era", "WoWC")
    prometheus = @("Overwatch 2", "Pro");            hs_beta = @("Hearthstone", "WTCG")
    wtcg = @("Hearthstone", "WTCG");                 hs = @("Hearthstone", "WTCG")
    heroes = @("Heroes of the Storm", "Hero");       hero = @("Heroes of the Storm", "Hero")
    s1 = @("StarCraft: Remastered", "S1")
    s2 = @("StarCraft II", "S2");                    w3 = @("Warcraft III: Reforged", "W3")
    rtro = @("Blizzard Arcade Collection", "RTRO");  gryphon = @("Warcraft Rumble", "GRY")
    odin = @("Call of Duty: Modern Warfare (2019)", "ODIN"); auks = @("Call of Duty", "AUKS")
    viper = @("Call of Duty: Black Ops 4", "VIPR");  zeus = @("Call of Duty: Black Ops Cold War", "ZEUS")
    lazarus = @("Call of Duty: Modern Warfare 2 Campaign Remastered", "LAZR"); fore = @("Call of Duty: Vanguard", "FORE")
    wlby = @("Crash Bandicoot 4: It's About Time", "WLBY")
}
function Get-BattleNetOwnedGames($InstalledGames) {
    $config = Join-Path $env:APPDATA "Battle.net\Battle.net.config"
    if (-not (Test-Path -LiteralPath $config)) { return }
    try { $games = (Get-Content -Raw -LiteralPath $config | ConvertFrom-Json).Games } catch { Add-ScanError "Battle.net" "Couldn't read Battle.net's settings file: $($_.Exception.Message)"; return }
    if (-not $games) { return }
    $have = @{}
    foreach ($g in @($InstalledGames)) { if ($g) { $have[(Get-NormalizedName $g.Name)] = $true } }
    $added = @{}
    foreach ($code in $games.PSObject.Properties.Name) {
        $info = $BattleNetProducts[$code]
        if (-not $info) { continue }                                   # the launcher itself, betas, unknown codes
        $key = Get-NormalizedName $info[0]
        if ($have[$key] -or $added[$key]) { continue }                 # installed already, or listed under another code
        $added[$key] = $true
        New-OwnedGameEntry $info[0] "Battle.net" "battlenet://$($info[1])" $null
    }
}

# EA app (formerly Origin).
#  - Installed: games the EA app installs have their uninstaller in Common Files\EAInstaller\<game>
#    ("Apps & features"), with the game's program as the icon. They're started directly (the
#    game hands over to the EA app itself).
#  - Owned but not installed: the EA app keeps no full library on the PC, but every game ever
#    installed through EA / Origin here is listed in HKLM\SOFTWARE\WOW6432Node\Origin Games
#    (DisplayName) and C:\ProgramData\EA Desktop\InstallData (one folder per game), so those are
#    games you own. EA Play subscription titles are left out (they aren't owned). Install opens
#    the EA app, which has no link to a particular game's page.
function Get-EAAppExe {
    $exe = (Get-ItemProperty "HKLM:\SOFTWARE\Electronic Arts\EA Desktop" -ErrorAction SilentlyContinue).DesktopAppPath
    if ($exe -and (Test-Path -LiteralPath $exe)) { return $exe }
    return $null
}

function Get-EAGames($Entries) {
    foreach ($e in $Entries | Where-Object { "$($_.UninstallString)" -match '\\EAInstaller\\' }) {
        $exe = Get-ExeFromIcon $e.DisplayIcon
        if (-not $exe -and $e.InstallLocation -and (Test-Path -LiteralPath $e.InstallLocation)) {
            $exe = Get-ChildItem -LiteralPath $e.InstallLocation -Filter *.exe -Recurse -Depth 2 -ErrorAction SilentlyContinue |
                   Where-Object { $_.Name -notmatch 'unins|cleanup|crash|setup|redist|touchup|activation' } |
                   Sort-Object Length -Descending | Select-Object -First 1 -ExpandProperty FullName
        }
        if (-not $exe) { continue }
        $name = $e.DisplayName -replace '[\u2122\u00AE]', ''
        $game = Set-FileLocation (Set-UninstallFromEntry (New-GameEntry $name "EA" $exe $null) $e) $exe
        if ($e.InstallLocation) { $game.InstallFolder = $e.InstallLocation.TrimEnd('\') }
        $game
    }
}

# Short folder names in EA Desktop\InstallData -> the game's full name
$EAFolderNames = @{
    "Command and Conquer 3 TW and KW" = "Command & Conquer 3: Tiberium Wars and Kane's Wrath"
    "Peggle Deluxe"                   = "Peggle Deluxe"
}
function Get-EAOwnedGames($HaveGames) {
    $eaApp = Get-EAAppExe
    if (-not $eaApp) { return }

    # Names from the registry (proper titles), then InstallData folders that aren't covered by them
    $names = New-Object System.Collections.Generic.List[string]
    foreach ($k in Get-ChildItem "HKLM:\SOFTWARE\WOW6432Node\Origin Games" -ErrorAction SilentlyContinue) {
        $n = (Get-ItemProperty $k.PSPath -ErrorAction SilentlyContinue).DisplayName
        if ($n) { $names.Add(($n -replace '[\u2122\u00AE]', '').Trim()) }
    }
    $fromRegistry = @($names | ForEach-Object { Get-NormalizedName ($_ -replace '&', ' and ') })
    foreach ($d in Get-ChildItem "C:\ProgramData\EA Desktop\InstallData" -Directory -ErrorAction SilentlyContinue) {
        $short = Get-NormalizedName ($d.Name -replace '&', ' and ')
        # already named in the registry (e.g. "PGA Tour" is "EA SPORTS PGA TOUR EA Play Pro Edition" there)
        if ($fromRegistry | Where-Object { $_.Contains($short) -or $short.Contains($_) }) { continue }
        $names.Add($(if ($EAFolderNames[$d.Name]) { $EAFolderNames[$d.Name] } else { $d.Name }))
    }

    # Installed games (any launcher) count as "have it"
    $have = @($HaveGames | Where-Object { $_ -and $_.IsInstalled } | ForEach-Object { Get-NormalizedName ($_.Name -replace '&', ' and ') })
    $kept = New-Object System.Collections.Generic.List[string]
    foreach ($n in $names | Where-Object { $_ -notmatch 'EA Play' } | Sort-Object Length) {
        $key = Get-NormalizedName ($n -replace '&', ' and ')
        if ($have | Where-Object { $key.StartsWith($_) -or $_.StartsWith($key) }) { continue }   # installed (or its edition is)
        if ($kept | Where-Object { $key.StartsWith($_) }) { continue }                          # an add-on / pack of a listed game
        $kept.Add($key)
        New-OwnedGameEntry $n "EA" $eaApp $null
    }
}

function Get-BattlestateGames($Entries) {

    $bsg = $Entries | Where-Object { $_.Publisher -eq "Battlestate Games" }

    # Tarkov and Arena have to be started from the Battlestate Games Launcher
    $launcher = $bsg | Where-Object { $_.DisplayName -like "*Launcher*" } | Select-Object -First 1
    $launcherExe = if ($launcher) { Get-ExeFromIcon $launcher.DisplayIcon }

    foreach ($e in $bsg | Where-Object { $_.DisplayName -notlike "*Launcher*" }) {
        $target = if ($launcherExe) { $launcherExe } else { Get-ExeFromIcon $e.DisplayIcon }
        if ($target) {
            $game = Set-UninstallFromEntry (New-GameEntry $e.DisplayName "Battlestate" $target $null) $e
            $game.InstallFolder = $e.InstallLocation    # the game's folder (it's started through the launcher)
            $game
        }
    }
}

# Rockstar Games Launcher. Each installed game has a key under
#   HKLM\SOFTWARE\WOW6432Node\Rockstar Games\<name>   (value InstallFolder)
# and an "Apps & features" entry from publisher "Rockstar Games" with the game's exe as its icon.
# Games are started through the launcher (they need it to sign in):
#   Launcher.exe -launchTitleInFolder "<game folder>"
function Get-RockstarGames($Entries) {

    $root = "HKLM:\SOFTWARE\WOW6432Node\Rockstar Games"
    $notGames = "Launcher", "Rockstar Games Launcher", "Rockstar Games SDK", "Rockstar Games Social Club", "Social Club", "Steam"

    $launcherFolder = (Get-ItemProperty (Join-Path $root "Launcher") -ErrorAction SilentlyContinue).InstallFolder
    $launcherExe = $null
    if ($launcherFolder) {
        foreach ($name in "Launcher.exe", "LauncherPatcher.exe") {
            $p = Join-Path $launcherFolder $name
            if (Test-Path -LiteralPath $p) { $launcherExe = $p; break }
        }
    }

    # Install folder (lower case) -> @{ Name; Folder; Entry }
    $found = [ordered]@{}
    foreach ($key in Get-ChildItem $root -ErrorAction SilentlyContinue) {
        if ($notGames -contains $key.PSChildName) { continue }
        $folder = (Get-ItemProperty $key.PSPath -ErrorAction SilentlyContinue).InstallFolder
        if (-not $folder -or -not (Test-Path -LiteralPath $folder)) { continue }   # empty keys are left over from Steam copies
        $found[$folder.TrimEnd('\').ToLower()] = @{ Name = $key.PSChildName; Folder = $folder.TrimEnd('\'); Entry = $null }
    }
    foreach ($e in $Entries | Where-Object { $_.Publisher -eq "Rockstar Games" -and $notGames -notcontains $_.DisplayName }) {
        $folder = if ($e.InstallLocation) { $e.InstallLocation.TrimEnd('\') }
        if (-not $folder -or -not (Test-Path -LiteralPath $folder)) { continue }
        $k = $folder.ToLower()
        if ($found.Contains($k)) { $found[$k].Entry = $e; $found[$k].Name = $e.DisplayName }   # "GTA III - DE" -> full name
        else { $found[$k] = @{ Name = $e.DisplayName; Folder = $folder; Entry = $e } }
    }

    foreach ($item in $found.Values) {
        $exe = if ($item.Entry) { Get-ExeFromIcon $item.Entry.DisplayIcon }
        if (-not $exe) {
            # No registered exe: the biggest program in the folder (skipping helpers)
            $exe = Get-ChildItem -LiteralPath $item.Folder -Filter *.exe -Recurse -Depth 4 -ErrorAction SilentlyContinue |
                   Where-Object { $_.Name -notmatch 'uninstall|crash|setup|redist|launcher|helper|report' } |
                   Sort-Object Length -Descending | Select-Object -First 1 -ExpandProperty FullName
        }
        if (-not $launcherExe -and -not $exe) { continue }

        $game = if ($launcherExe) { New-GameEntry $item.Name "Rockstar" $launcherExe $null } else { New-GameEntry $item.Name "Rockstar" $exe $null }
        if ($launcherExe) { $game.LaunchArgs = "-launchTitleInFolder `"$($item.Folder)`"" }
        $game.InstallFolder = $item.Folder
        if ($exe) { $game.FileToSelect = $exe }
        $null = Set-UninstallFromEntry $game $item.Entry
        $game
    }
}

# The Rockstar Games Launcher logs each game it starts and when it closes
# (Documents\Rockstar Games\Launcher\launcher*.log, local times):
#   [2026-01-12 10:10:55.361] ... [gamelaunch] Launch Folder: C:\...\GTA III - Definitive Edition
#   [2026-01-12 10:10:57.713] ... [gamelaunch] Launching game...
#   [2026-01-12 20:14:03.835] ... [gamelaunch] Game exited with code 0x0 (0)
# Returns game folder (lower case, no trailing \) -> history. Launches of Steam copies are
# keyed by their Steam folder, so they never match a Rockstar install.
function Get-RockstarHistories {
    $result = @{}
    $logFolder = Join-Path ([Environment]::GetFolderPath("MyDocuments")) "Rockstar Games\Launcher"
    if (-not (Test-Path $logFolder)) { return $result }
    foreach ($f in Get-ChildItem $logFolder -File -Filter "launcher*.log" -ErrorAction SilentlyContinue) {
        try {
            $folder = $null; $start = $null; $startFolder = $null
            foreach ($line in ((Read-SharedText $f.FullName) -split "`r?`n")) {
                if ($line -notmatch '^\[(\d{4}-\d\d-\d\d \d\d:\d\d:\d\d)\.\d+\].*\[gamelaunch\]\s*(.*)$') { continue }
                $when = [datetime]::ParseExact($Matches[1], "yyyy-MM-dd HH:mm:ss", $InvariantCulture)
                $msg = $Matches[2]
                if ($msg -match '^Launch Folder:\s*(.+)$') { $folder = $Matches[1].Trim().TrimEnd('\').ToLower() }
                elseif ($msg -like "Launching game*" -and $folder) {
                    if ($start) { if (-not $result[$startFolder]) { $result[$startFolder] = New-PlayHistory }; Add-PlayLaunch $result[$startFolder] $start }
                    $start = $when; $startFolder = $folder
                }
                elseif ($msg -like "Game exited*" -and $start) {
                    if (-not $result[$startFolder]) { $result[$startFolder] = New-PlayHistory }
                    Add-PlaySession $result[$startFolder] $start $when
                    $start = $null
                }
            }
            # Launched, but the log ended before the game closed: a launch without a length
            if ($start) { if (-not $result[$startFolder]) { $result[$startFolder] = New-PlayHistory }; Add-PlayLaunch $result[$startFolder] $start }
        } catch { }
    }
    $result
}

# RSI Launcher (Roberts Space Industries): Star Citizen. The launcher's own settings are encrypted,
# so the game is found by its folders: <library>\StarCitizen\<channel>\Bin64\StarCitizen.exe,
# where the library is normally the folder the RSI Launcher is installed in
# (C:\Program Files\Roberts Space Industries) and the channels are LIVE, PTU, EPTU, ...
# Star Citizen has to be started from the launcher (it signs you in), so Play opens the launcher.
function Get-RsiGames($Entries) {

    # The launcher: from "Apps & features", else its usual place on any drive
    $launcherExe = $null
    foreach ($e in $Entries | Where-Object { $_.DisplayName -like "RSI Launcher*" }) {
        foreach ($hint in $e.InstallLocation, $e.DisplayIcon, $e.UninstallString) {
            if (-not $hint) { continue }
            $folder = (Split-CommandLine ([string]$hint))[0]
            if ($folder -match '\.(exe|ico)$') { $folder = Split-Path $folder -Parent }
            $exe = Join-Path $folder "RSI Launcher.exe"
            if (Test-Path -LiteralPath $exe) { $launcherExe = $exe; break }
        }
        if ($launcherExe) { break }
    }
    if (-not $launcherExe) {
        foreach ($p in Get-RsiRoots) {
            if (Test-Path -LiteralPath (Join-Path $p "RSI Launcher\RSI Launcher.exe")) { $launcherExe = Join-Path $p "RSI Launcher\RSI Launcher.exe"; break }
        }
    }
    $script:RsiLauncherRoot = if ($launcherExe) { Split-Path (Split-Path $launcherExe -Parent) -Parent } else { $null }

    # The RSI Launcher itself gets a tile too (Get-InstalledGames drops it if CustomGames.json has one)
    if ($launcherExe) { Set-FileLocation (New-GameEntry "RSI Launcher" "RSI" $launcherExe $null) $launcherExe }

    # One entry per channel (LIVE, PTU, ...). A channel can be installed in more than one library
    # (e.g. an old copy on C: and the current one on D:): the entry uses the copy played most
    # recently, and its play history counts the logs of every copy.
    $byChannel = [ordered]@{}
    foreach ($channel in Get-StarCitizenChannelFolders) {
        $c = $channel.Name.ToUpper()
        if (-not $byChannel.Contains($c)) { $byChannel[$c] = @() }
        $byChannel[$c] += $channel
    }
    foreach ($c in $byChannel.Keys) {
        $channel = $byChannel[$c] | Sort-Object { Get-StarCitizenLastUse $_.FullName } -Descending | Select-Object -First 1
        $exe = Join-Path $channel.FullName "Bin64\StarCitizen.exe"
        $name = if ($channel.Name -eq "LIVE") { "Star Citizen" } else { "Star Citizen ($($channel.Name))" }
        $target = if ($launcherExe) { $launcherExe } else { $exe }
        $game = New-GameEntry $name "RSI" $target $null
        $game.InstallFolder = $channel.FullName
        $game.FileToSelect = $exe
        if ($launcherExe) {
            $null = Set-GameUninstall $game $launcherExe $null ("Star Citizen is uninstalled from the RSI Launcher, which will open now.`n`n" +
                "Go to Settings > Games, pick the $($channel.Name) channel and choose Uninstall.")
        }
        $game
    }
}

# Folders that may hold an RSI library (the launcher's own folder first, once Get-RsiGames has run)
function Get-RsiRoots {
    $roots = @()
    if ($script:RsiLauncherRoot) { $roots += $script:RsiLauncherRoot }
    foreach ($drive in Get-PSDrive -PSProvider FileSystem -ErrorAction SilentlyContinue) {
        foreach ($rel in "Program Files\Roberts Space Industries", "Roberts Space Industries", "Games\Roberts Space Industries") {
            $p = Join-Path $drive.Root $rel
            if (Test-Path -LiteralPath $p) { $roots += $p }
        }
    }
    $roots | Select-Object -Unique
}

# Every installed Star Citizen channel folder (<library>\StarCitizen\<channel> with Bin64\StarCitizen.exe)
# $Channel: only folders of that channel (e.g. "LIVE")
function Get-StarCitizenChannelFolders($Channel) {
    $seen = @{}
    foreach ($root in Get-RsiRoots) {
        foreach ($folder in Get-ChildItem -LiteralPath (Join-Path $root "StarCitizen") -Directory -ErrorAction SilentlyContinue) {
            if ($Channel -and $folder.Name -ne $Channel) { continue }
            if (-not (Test-Path -LiteralPath (Join-Path $folder.FullName "Bin64\StarCitizen.exe"))) { continue }
            $key = $folder.FullName.ToLower().TrimEnd('\')
            if ($seen[$key]) { continue }
            $seen[$key] = $true
            $folder
        }
    }
}

# When a Star Citizen copy was last played: its Game.log, else the game itself
function Get-StarCitizenLastUse($Folder) {
    foreach ($f in (Join-Path $Folder "Game.log"), (Join-Path $Folder "Bin64\StarCitizen.exe")) {
        $item = Get-Item -LiteralPath $f -ErrorAction SilentlyContinue
        if ($item) { return $item.LastWriteTime }
    }
    [datetime]::MinValue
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
        Set-FileLocation (New-GameEntry $item.Name $source $item.Path $item.Image) $item.Path
    }
}

# An image in the GameArt folder named after the game (e.g. "Dead Island 2.jpg") wins over everything.
# With -Suffix " hero", finds the details-page banner instead (e.g. "Dead Island 2 hero.jpg").
function Get-ArtOverride($ArtFolder, $Name, $Suffix = "") {
    if (-not (Test-Path $ArtFolder)) { return $null }
    $safeName = $Name + $Suffix
    foreach ($c in [IO.Path]::GetInvalidFileNameChars()) { $safeName = $safeName.Replace([string]$c, "") }
    foreach ($ext in ".jpg", ".jpeg", ".png") {
        $path = Join-Path $ArtFolder ($safeName + $ext)
        if (Test-Path -LiteralPath $path) { return $path }
    }
    return $null
}

# Which step a scan is on. The window shows it (hover the game count) if a refresh takes long,
# so a step that hangs can be seen. $ScanProgress is a shared table passed in by Main.ps1.
function Set-ScanStage([string]$Stage) {
    $progress = Get-Variable -Name ScanProgress -ValueOnly -ErrorAction SilentlyContinue
    if (-not $progress) { return }
    # Remember how long the previous step took (written to GameScan.log after a fresh scan)
    if ($progress.Stage -and $progress.Since) {
        if (-not $progress.Steps) { $progress.Steps = New-Object System.Collections.ArrayList }
        $null = $progress.Steps.Add(("{0,-38} {1,6:N1} s" -f $progress.Stage, ([DateTime]::Now - $progress.Since).TotalSeconds))
    }
    $progress.Stage = $Stage; $progress.Since = [DateTime]::Now
}

# -Deep (the Refresh button): also asks the Store again for Xbox posters it had none for, and
# searches for and downloads covers for games that still have none (see Add-MissingCovers)
$script:RefreshNewCovers = 0

function Get-InstalledGames($CustomGamesPath, $ArtFolder, [switch]$IncludeOwned, [switch]$Deep) {

    $script:GameScanErrors.Clear()
    $script:RefreshNewCovers = 0
    Set-ScanStage "installed programs list"
    $installed = @(Get-UninstallEntries)

    Set-ScanStage "Steam games"
    $steamInstalled = @(Get-SteamGames)
    Set-ScanStage "Epic games"
    $epicInstalled  = @(Get-EpicGames)

    # Epic covers come from Epic's library file (for installed and not-installed games)
    $epicArtCache = Join-Path (Split-Path $ArtFolder -Parent) "ArtCache\Epic"
    Set-ScanStage "Epic library file"
    $epicCatalog = @(Read-EpicCatalog)
    Add-EpicInstalledCovers $epicInstalled $epicCatalog $epicArtCache

    # Games you own but haven't installed (Steam + Epic keep your library on this PC)
    $owned = @()
    if ($IncludeOwned) {
        Set-ScanStage "games you own but haven't installed"
        $steamIds  = $steamInstalled | ForEach-Object { if ($_.Launch -match '(\d+)$') { $Matches[1] } }
        $epicNames = $epicInstalled  | ForEach-Object { if ($_.Launch -match '%3A([^%?]+)\?action') { $Matches[1] } }
        $owned = @(Get-SteamOwnedGames $steamIds) + @(Get-EpicOwnedGames $epicNames $epicArtCache $epicCatalog)
    }

    # Download any Epic covers that aren't saved yet (once; they're kept in ArtCache\Epic)
    Set-ScanStage "downloading Epic covers"
    Save-EpicCovers (@($epicInstalled) + @($owned)) $epicArtCache

    Set-ScanStage "Battle.net games"; $bnet = @(Get-BattleNetGames $installed)
    if ($IncludeOwned) { $bnet += @(Get-BattleNetOwnedGames $bnet) }
    Set-ScanStage "EA games"; $ea = @(Get-EAGames $installed)
    Set-ScanStage "Battlestate games"; $bsg = @(Get-BattlestateGames $installed)
    Set-ScanStage "Rockstar games"; $rockstar = @(Get-RockstarGames $installed)
    Set-ScanStage "RSI games"; $rsi = @(Get-RsiGames $installed)
    Set-ScanStage "Xbox games"; $xbox = @(Get-XboxGames)
    Set-ScanStage "custom games"; $custom = @(Get-CustomGames $CustomGamesPath)
    # A game you added yourself in CustomGames.json replaces the automatic entry with the same name
    $customNames = @{}; foreach ($c in $custom) { $customNames[$c.Name.ToLower()] = $true }
    $rsi = @($rsi | Where-Object { -not $customNames[$_.Name.ToLower()] })
    if ($IncludeOwned) {
        Set-ScanStage "EA games you own but haven't installed"
        $ea += @(Get-EAOwnedGames (@($steamInstalled) + @($epicInstalled) + @($bnet) + @($ea) + @($xbox) + @($rockstar) + @($custom)))
    }
    $games = @(
        $steamInstalled
        $epicInstalled
        $owned
        $ea
        $bnet
        $bsg
        $rockstar
        $rsi
        $xbox
        $custom
    ) | Sort-Object Name

    # Steam's recorded play time (totals + game log sessions) for Steam games (installed or not)
    Set-ScanStage "Steam play time"
    $steamTimes = Get-SteamPlaytimes
    $steamSessions = Get-SteamSessions
    Set-ScanStage "covers from GameArt"

    foreach ($g in $games) {
        $override = Get-ArtOverride $ArtFolder $g.Name
        if ($override) { $g.Art = $override }
        $hero = Get-ArtOverride $ArtFolder $g.Name " hero"
        if ($hero) { $g.HeroArt = $hero }

        if ($g.Source -eq "Steam") {
            $link = if ($g.IsInstalled) { $g.Launch } else { $g.InstallTarget }
            if ($link -match '(\d+)$') {
                $appId = $Matches[1]
                if ($steamTimes.ContainsKey($appId)) {
                    $t = $steamTimes[$appId]
                    $g.HistoryPlaySeconds = $t.Minutes * 60
                    $g.HistoryLastPlayed = $t.LastPlayed
                }
                if ($steamSessions.ContainsKey($appId)) {
                    $s = $steamSessions[$appId]
                    $g.HistorySessions = $s.Sessions
                    $g.HistorySessionSeconds = $s.Seconds
                    $g.HistoryLongestSession = $s.Longest
                    $g.HistoryDays = $s.Days
                }
                if ($g.HistoryPlaySeconds -gt 0 -or $g.HistorySessions -gt 0) { $g.HistorySource = "Steam" }
            }
        }

        # Games added in CustomGames.json: use the matching uninstaller from "Apps & features"
        # if there is one (e.g. "RSI Launcher" matches "RSI Launcher 2.19.2")
        if (-not $g.Uninstall -and $g.IsInstalled) {
            $entry = $installed | Where-Object { $_.UninstallString -and ($_.DisplayName -eq $g.Name -or $_.DisplayName -like "$($g.Name) *") } | Select-Object -First 1
            $null = Set-UninstallFromEntry $g $entry
        }
    }

    # Xbox games showing only a small logo: a cover from the same game in Steam / Epic,
    # otherwise the Microsoft Store's poster (downloaded once, kept in ArtCache\Xbox).
    # Your own GameArt images were applied above, so they always win.
    Set-ScanStage "Xbox covers"
    Add-XboxCoversFromOtherLaunchers $games
    Add-XboxStoreCovers $games (Join-Path (Split-Path $ArtFolder -Parent) "ArtCache\Xbox") -Retry:$Deep

    # Banners for Battlestate games, from the Battlestate launcher's own art
    Set-ScanStage "Battlestate banners"
    Add-BattlestateBanners $games (Join-Path (Split-Path $ArtFolder -Parent) "ArtCache\Banners")

    # Covers for games no launcher keeps one for (your GameArt images still come first):
    # Battlestate and RSI covers made from their launchers' artwork, Rockstar covers from Steam's image server
    Set-ScanStage "Rockstar covers"
    Add-RockstarCovers $games (Join-Path (Split-Path $ArtFolder -Parent) "ArtCache\Rockstar")
    Set-ScanStage "Battle.net covers"
    Add-BattleNetCovers $games (Join-Path (Split-Path $ArtFolder -Parent) "ArtCache\BattleNet")
    Set-ScanStage "EA covers"
    Add-BattleNetCovers $games (Join-Path (Split-Path $ArtFolder -Parent) "ArtCache\EA") "EA"
    Set-ScanStage "launcher covers (Battlestate, RSI)"
    Add-LauncherCovers $games (Join-Path (Split-Path $ArtFolder -Parent) "ArtCache\Covers")

    # Games still without a cover: saved ones from an earlier Refresh; Refresh also searches
    Set-ScanStage $(if ($Deep) { "searching for missing covers" } else { "saved covers for the rest" })
    $script:RefreshNewCovers = Add-MissingCovers $games (Join-Path (Split-Path $ArtFolder -Parent) "ArtCache") -Download:$Deep

    # Play history for the other launchers' games, from logs on this PC
    Set-ScanStage "play history from logs"
    Add-OtherPlatformHistory $games
    Set-ScanStage "done"

    $games
}

# Load each game's art as a small picture for its tile
# Covers are shown at most 160 px wide, but the originals are up to 600 x 900 (or bigger).
# The first time a cover is loaded, a small copy is saved in ArtCache\Thumbs; after that the
# small copy is loaded instead. A new or changed cover gets a new small copy automatically
# (its name includes the original's size and date). Several covers load at once.
function Add-GameImages($Games, $ThumbFolder) {

    # The picture loading itself is done by CoverLoader (compiled C#, at the top of this file)
    $list = @($Games)
    $arts = [string[]]@($list | ForEach-Object { [string]$_.Art })
    $images = [CoverLoader]::Load($arts, [string]$ThumbFolder)
    for ($i = 0; $i -lt $list.Count; $i++) { if ($images[$i]) { $list[$i].Image = $images[$i] } }

}

# -----------------------------------------
#  Remember the last scan, so the Games page can fill in straight away
#  next time while a fresh scan runs in the background.
# -----------------------------------------

$GameCacheFields = "Name", "Source", "Launch", "LaunchArgs", "Art", "Uninstall", "UninstallArgs", "UninstallNote",
                   "IsInstalled", "InstallTarget", "InstallFolder", "FileToSelect",
                   "HistoryPlaySeconds", "HistoryLastPlayed", "HistorySessions", "HistorySessionSeconds", "HistoryLongestSession",
                   "HistoryLaunches", "HistorySource",
                   "HeroArt", "HeroUrl"

function Save-GameCache($Games, $Path) {
    try {
        $rows = foreach ($g in $Games) {
            $row = [ordered]@{}
            foreach ($f in $GameCacheFields) { $row[$f] = $g.$f }
            if ($g.HistoryDays) { $row["HistoryDays"] = [PSCustomObject]$g.HistoryDays }
            [PSCustomObject]$row
        }
        $null = New-Item -ItemType Directory -Force (Split-Path $Path -Parent)
        ConvertTo-Json -InputObject @($rows) -Depth 3 -Compress | Set-Content -Path $Path -Encoding UTF8
    } catch { }
}

function Read-GameCache($Path) {
    if (-not (Test-Path $Path)) { return }
    try { $rows = Get-Content -Raw $Path | ConvertFrom-Json } catch { return }
    foreach ($row in $rows) {
        $g = New-Object GameEntry
        foreach ($f in $GameCacheFields) { if ($null -ne $row.$f) { $g.$f = $row.$f } }
        if ($row.HistoryDays) {
            $days = New-Object System.Collections.Hashtable
            foreach ($d in $row.HistoryDays.PSObject.Properties) { $days[$d.Name] = [double]$d.Value }
            $g.HistoryDays = $days
        }
        $g
    }
}

# A short fingerprint of a game list, to tell whether a fresh scan changed anything
function Get-GameListSignature($Games) {
    (@($Games | ForEach-Object { "{0}|{1}|{2}|{3}|{4}|{5}" -f $_.Source, $_.Name, $_.IsInstalled, $_.Art, $_.Launch, $_.HeroArt }) | Sort-Object) -join "`n"
}

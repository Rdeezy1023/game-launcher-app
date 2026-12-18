# Builds TestInterface.exe in the app folder, with the app's scripts, layout, icon and font
# packed inside it. Run it again after changing any of those files - the .exe doesn't read
# the loose files.
#
#   powershell -ExecutionPolicy Bypass -File .\Build\Build.ps1          # build the .exe
#   powershell -ExecutionPolicy Bypass -File .\Build\Build.ps1 -Zip     # ...and a zip to share
#
# Uses the C# compiler that comes with Windows (.NET Framework 4) - nothing to download.
# The version number comes from MainWindow.xaml ("Version x.y" on the Settings page).
param([switch]$Zip)

$ErrorActionPreference = "Stop"
$buildDir = $PSScriptRoot
$appDir   = Split-Path $buildDir -Parent
$exe      = Join-Path $appDir "TestInterface.exe"
$icon     = Join-Path $appDir "AppIcon.ico"

# The C# compiler and the Windows PowerShell 5.1 engine (both come with Windows)
$csc = Join-Path $env:WINDIR "Microsoft.NET\Framework64\v4.0.30319\csc.exe"
if (-not (Test-Path $csc)) { $csc = Join-Path $env:WINDIR "Microsoft.NET\Framework\v4.0.30319\csc.exe" }
if (-not (Test-Path $csc)) { throw "The C# compiler (csc.exe) from .NET Framework 4 wasn't found." }
$engine = Get-ChildItem (Join-Path $env:WINDIR "Microsoft.NET\assembly\GAC_MSIL\System.Management.Automation") -Recurse -Filter "System.Management.Automation.dll" |
          Select-Object -First 1 -ExpandProperty FullName
if (-not $engine) { throw "The Windows PowerShell engine (System.Management.Automation.dll) wasn't found." }

# Version from the Settings page text
$xaml = Get-Content -Raw (Join-Path $appDir "MainWindow.xaml")
$version = if ($xaml -match 'Text="Version (\d+\.\d+(?:\.\d+)?)"') { $Matches[1] } else { "1.0" }
if ($version.Split('.').Count -eq 2) { $version += ".0" }

# Icon (made once; delete AppIcon.ico to make a new one)
if (-not (Test-Path $icon)) {
    & (Join-Path $env:WINDIR "System32\WindowsPowerShell\v1.0\powershell.exe") -NoProfile -ExecutionPolicy Bypass -File (Join-Path $buildDir "New-AppIcon.ps1") -Output $icon
}

# Pack the app's files into one blob that goes inside the .exe:
#   [file count] then per file [name][length][bytes], gzip-compressed, then scrambled with a
#   key that's new for every build. (Scrambling stops casual reading/editing - it isn't encryption.)
$appFiles = @("Main.ps1", "GameLibrary.ps1", "Settings.ps1", "Profiles.ps1", "MainWindow.xaml", "AppIcon.ico" | ForEach-Object { Join-Path $appDir $_ })
$fontsDir = Join-Path $appDir "Fonts"
if (Test-Path $fontsDir) { $appFiles += @(Get-ChildItem $fontsDir -File | Where-Object { $_.Extension -in ".ttf", ".otf" } | ForEach-Object FullName) }

$raw = New-Object IO.MemoryStream
$gz = New-Object IO.Compression.GZipStream($raw, [IO.Compression.CompressionMode]::Compress)
$writer = New-Object IO.BinaryWriter($gz, [Text.Encoding]::UTF8)
$writer.Write([int]$appFiles.Count)
foreach ($f in $appFiles) {
    if (-not (Test-Path $f)) { throw "Missing app file: $f" }
    $name = $f.Substring($appDir.Length).TrimStart('\').Replace('\', '/')    # e.g. "Main.ps1", "Fonts/Awesome.otf"
    $bytes = [IO.File]::ReadAllBytes($f)
    $writer.Write([string]$name); $writer.Write([int]$bytes.Length); $writer.Write($bytes)
}
$writer.Dispose()
$packed = $raw.ToArray()
$keyText = -join ((1..32) | ForEach-Object { [char](Get-Random -Minimum 65 -Maximum 91) })
$key = [Text.Encoding]::ASCII.GetBytes($keyText)
for ($i = 0; $i -lt $packed.Length; $i++) { $packed[$i] = $packed[$i] -bxor $key[$i % $key.Length] }
$pak = Join-Path $env:TEMP "TestInterface-app.pak"
[IO.File]::WriteAllBytes($pak, $packed)

# Put the version and key into the launcher source and compile it with the packed files inside
$source = Join-Path $env:TEMP "TestInterface-Launcher.cs"
(Get-Content -Raw (Join-Path $buildDir "Launcher.cs")).Replace("__VERSION__", $version).Replace("__PACKKEY__", $keyText) | Set-Content $source -Encoding UTF8

Write-Host "Building TestInterface.exe (version $version, $($appFiles.Count) app files packed inside)..."
& $csc /nologo /target:winexe /platform:x64 /optimize+ /out:$exe /win32icon:$icon `
       /reference:$engine /reference:System.Windows.Forms.dll "/resource:$pak,app.pak" $source
$ok = $LASTEXITCODE -eq 0
Remove-Item $source, $pak -ErrorAction SilentlyContinue    # the key only ever lives inside the .exe
if (-not $ok) { throw "The compiler reported errors (see above)." }
Write-Host "Built: $exe ($([Math]::Round((Get-Item $exe).Length / 1KB)) KB)"

# Optional zip for sharing: the program only. Your data (profiles, settings, favourites,
# play time, covers, your own games and logs) lives in %LOCALAPPDATA%\TestInterface,
# not in the app folder, so it's never included.
if ($Zip) {
    $name = "TestInterface-$version"
    $staging = Join-Path $env:TEMP $name
    $zipPath = Join-Path $appDir "$name.zip"
    if (Test-Path $staging) { Remove-Item $staging -Recurse -Force }
    New-Item -ItemType Directory $staging | Out-Null

    # Just the .exe (everything else is packed inside it) and the two documents
    foreach ($f in "TestInterface.exe", "README.md", "CHANGELOG.md", "LICENSE") { $p = Join-Path $appDir $f; if (Test-Path $p) { Copy-Item $p $staging } }

    if (Test-Path $zipPath) { Remove-Item $zipPath -Force }
    Compress-Archive -Path (Join-Path $staging "*") -DestinationPath $zipPath
    Remove-Item $staging -Recurse -Force
    Write-Host "Zip: $zipPath ($([Math]::Round((Get-Item $zipPath).Length / 1MB, 1)) MB) - program only, none of your data"
}

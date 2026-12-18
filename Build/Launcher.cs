// GameLauncher.exe - the whole app in one program file.
//
// The app's scripts, window layout, icon and font are packed inside this .exe (scrambled and
// compressed by Build\Build.ps1), so the shared app is just this file and nobody can casually
// open or change the scripts. At start-up they're unpacked into memory - never written to disk
// as scripts - and run with the Windows PowerShell 5.1 engine that comes with Windows.
// Because the app runs inside this .exe, the taskbar shows its icon, there's no console window,
// and no execution-policy settings are needed.
//
// Built by Build\Build.ps1. If something goes wrong, details are written to
// Launcher.log in the data folder (%LOCALAPPDATA%\GameLauncher) and a message is shown.

using System;
using System.Collections;
using System.IO;
using System.IO.Compression;
using System.Management.Automation;
using System.Management.Automation.Runspaces;
using System.Reflection;
using System.Text;
using System.Threading;
using System.Windows.Forms;

[assembly: AssemblyTitle("Game Launcher")]
[assembly: AssemblyDescription("Game launcher for Steam, Epic, Xbox, Battle.net, Battlestate, Rockstar and more")]
[assembly: AssemblyProduct("Game Launcher")]
[assembly: AssemblyCompany("Rodney Easterling")]
[assembly: AssemblyCopyright("Copyright © 2026 Rodney Easterling")]
[assembly: AssemblyVersion("__VERSION__.0")]
[assembly: AssemblyFileVersion("__VERSION__.0")]
[assembly: AssemblyInformationalVersion("__VERSION__")]

static class Launcher
{
    // Must match the key in Build.ps1
    static readonly byte[] Key = Encoding.ASCII.GetBytes("__PACKKEY__");

    // Unpack the app files: unscramble, decompress, then read [name][length][bytes] records.
    // Text files (.ps1 / .xaml) become strings, everything else stays as bytes.
    static Hashtable ReadAppFiles()
    {
        var files = new Hashtable(StringComparer.OrdinalIgnoreCase);
        using (Stream res = Assembly.GetExecutingAssembly().GetManifestResourceStream("app.pak"))
        {
            if (res == null) return null;
            var packed = new byte[res.Length];
            int read = 0;
            while (read < packed.Length) read += res.Read(packed, read, packed.Length - read);
            for (int i = 0; i < packed.Length; i++) packed[i] ^= Key[i % Key.Length];

            using (var gz = new GZipStream(new MemoryStream(packed), CompressionMode.Decompress))
            using (var reader = new BinaryReader(gz, Encoding.UTF8))
            {
                int count = reader.ReadInt32();
                for (int n = 0; n < count; n++)
                {
                    string name = reader.ReadString();
                    byte[] data = reader.ReadBytes(reader.ReadInt32());
                    string ext = Path.GetExtension(name).ToLowerInvariant();
                    if (ext == ".ps1" || ext == ".xaml") files[name] = new UTF8Encoding(false).GetString(data).TrimStart((char)0xFEFF);   // drop a byte-order mark
                    else files[name] = data;
                }
            }
        }
        return files;
    }

    // Move the old data folder to the new name.
    static void MoveOldDataFolder(string oldFolder, string newFolder)
    {
        if (!Directory.Exists(oldFolder)) return;
        if (!Directory.Exists(newFolder))
        {
            try { Directory.Move(oldFolder, newFolder); return; } catch { }
        }
        // Windows wouldn't move it in one go (usually because one file in it is open, such as a
        // font), or a file was left behind last time: move everything item by item, copying what
        // can't be moved, and carry on past any single file that fails. Nothing already in the new
        // folder is overwritten. Whatever couldn't be moved stays in the old folder and is tried
        // again at the next start; the old folder is removed once it's empty.
        MoveContents(oldFolder, newFolder);
        try { Directory.Delete(oldFolder, false); } catch { }
    }

    static void MoveContents(string from, string to)
    {
        try { Directory.CreateDirectory(to); } catch { return; }
        string[] files, dirs;
        try { files = Directory.GetFiles(from); } catch { files = new string[0]; }
        try { dirs = Directory.GetDirectories(from); } catch { dirs = new string[0]; }
        foreach (string file in files)
        {
            string target = Path.Combine(to, Path.GetFileName(file));
            try { File.Move(file, target); }
            catch { try { File.Copy(file, target, false); } catch { } }
        }
        foreach (string dir in dirs)
        {
            string target = Path.Combine(to, Path.GetFileName(dir));
            bool moved = false;
            if (!Directory.Exists(target)) { try { Directory.Move(dir, target); moved = true; } catch { } }
            if (!moved) { MoveContents(dir, target); try { Directory.Delete(dir, false); } catch { } }
        }
    }

    [STAThread]   // WPF windows need a single-threaded apartment
    static int Main(string[] args)
    {
        string folder = AppDomain.CurrentDomain.BaseDirectory;
        string localAppData = Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData);
        // Logs go in the user's data folder, never the app folder (which may be copied to other PCs)
        string dataFolder = Path.Combine(localAppData, "GameLauncher");
        string logPath = Path.Combine(dataFolder, "Launcher.log");

        // Only one copy of the app at a time (a second start just exits quietly). The name is the
        // one used before the app was renamed, so an old TestInterface.exe and the new
        // GameLauncher.exe can't run at the same time either.
        bool firstCopy;
        using (var mutex = new Mutex(true, "TestInterface-GameLauncher", out firstCopy))
        {
            if (!firstCopy) return 0;

            // The app used to be called Test Interface: bring its data folder along, once
            MoveOldDataFolder(Path.Combine(localAppData, "TestInterface"), dataFolder);
            try { Directory.CreateDirectory(dataFolder); } catch { }

            try
            {
                Hashtable appFiles = ReadAppFiles();
                if (appFiles == null || !appFiles.ContainsKey("Main.ps1"))
                    throw new InvalidOperationException("The app's files are missing from GameLauncher.exe. Rebuild it with Build\\Build.ps1.");

                // A PowerShell session on this (STA) thread, allowed to run the app's scripts
                var session = InitialSessionState.CreateDefault();
                session.ExecutionPolicy = Microsoft.PowerShell.ExecutionPolicy.Bypass;
                session.ApartmentState = ApartmentState.STA;
                session.ThreadOptions = PSThreadOptions.UseCurrentThread;

                using (Runspace runspace = RunspaceFactory.CreateRunspace(session))
                {
                    runspace.ApartmentState = ApartmentState.STA;
                    runspace.ThreadOptions = PSThreadOptions.UseCurrentThread;
                    runspace.Open();
                    runspace.SessionStateProxy.Path.SetLocation(folder);
                    // The scripts read their files from $AppFiles instead of from the folder
                    runspace.SessionStateProxy.SetVariable("AppFiles", appFiles);
                    runspace.SessionStateProxy.SetVariable("AppFolder", folder.TrimEnd('\\'));
                    // Its own path (for Start with Windows) and command line (e.g. --minimized)
                    runspace.SessionStateProxy.SetVariable("AppExe", Application.ExecutablePath);
                    runspace.SessionStateProxy.SetVariable("AppArgs", args);

                    using (PowerShell ps = PowerShell.Create())
                    {
                        ps.Runspace = runspace;
                        ps.AddScript((string)appFiles["Main.ps1"]);
                        ps.Invoke();          // returns when the app's window closes

                        // Problems the scripts reported (not fatal) go to Launcher.log
                        if (ps.Streams.Error.Count > 0)
                        {
                            var sb = new StringBuilder();
                            sb.AppendLine("Run at " + DateTime.Now + " - messages from the app's scripts:");
                            foreach (ErrorRecord e in ps.Streams.Error)
                            {
                                sb.AppendLine("  " + e.ToString());
                                if (e.InvocationInfo != null) sb.AppendLine("    at " + e.InvocationInfo.PositionMessage.Replace("\n", "\n    "));
                            }
                            File.WriteAllText(logPath, sb.ToString());
                        }
                        else if (File.Exists(logPath))
                        {
                            File.Delete(logPath);   // clean run: no old log lying around
                        }
                    }
                }
                return 0;
            }
            catch (Exception ex)
            {
                try { File.WriteAllText(logPath, "Run at " + DateTime.Now + " - the app stopped with an error:\n" + ex); } catch { }
                MessageBox.Show("The app stopped with an error:\n\n" + ex.Message +
                                "\n\nDetails were saved to:\n" + logPath,
                                "Game Launcher", MessageBoxButtons.OK, MessageBoxIcon.Error);
                return 2;
            }
        }
    }
}

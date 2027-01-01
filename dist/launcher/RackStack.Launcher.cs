// RackStack.exe: runs RackStack.ps1 in Windows PowerShell's own console host.
//
// This program does one thing: it gives the script to the same engine and the
// same console that powershell.exe uses. It has no PowerShell of its own, does
// nothing else, and writes nothing to disk.
//
// There are two forms of it, both built from this file:
//
//   - In RackStack.zip it's the starter, and the script is the RackStack.ps1
//     next to it. The starter is the same file in every release. Only the
//     script changes, and everybody can read that.
//   - RackStack.exe on its own has the script inside, as plain text in a
//     resource. It's the same script as the .ps1 in the same release.
//
// Build: csc.exe from the .NET Framework 4 that is part of Windows. There's no
// other compiler, wrapper, or packer. See README.md next to this file.

using System;
using System.Collections.Generic;
using System.IO;
using System.Reflection;
using System.Runtime.CompilerServices;
using System.Text.RegularExpressions;
using System.Management.Automation.Language;
using System.Management.Automation.Runspaces;
using Microsoft.PowerShell;

[assembly: AssemblyTitle("RackStack - Windows Server configuration toolkit")]
[assembly: AssemblyDescription("Menu-driven configuration and automation for Windows Server hosts.")]
[assembly: AssemblyProduct("RackStack")]
[assembly: AssemblyCompany("TheAbider")]
[assembly: AssemblyCopyright("Copyright (c) 2026 TheAbider")]
[assembly: AssemblyVersion(RackStack.Launcher.Version)]
[assembly: AssemblyFileVersion(RackStack.Launcher.Version)]
[assembly: AssemblyInformationalVersion(RackStack.Launcher.Version)]

namespace RackStack
{
    internal static class Launcher
    {
        // The build puts the real one here. The starter has a date, because it
        // belongs to no release.
        internal const string Version = "0.0.0.0";

        // The name of the resource, and of the file next to the starter
        private const string ScriptName = "RackStack.ps1";

        private static int Main(string[] args)
        {
            string script;
            try
            {
                script = ReadEmbeddedScript() ?? File.ReadAllText(Path.Combine(AppDomain.CurrentDomain.BaseDirectory, ScriptName));
            }
            catch (Exception ex)
            {
                Console.Error.WriteLine("RackStack can't start: " + ex.Message);
                Console.Error.WriteLine();
                Console.Error.WriteLine("This program needs the file " + ScriptName + " in the same folder. Both are in RackStack.zip.");
                Console.Error.WriteLine("If you opened it right from the zip file, unpack that first.");
                Console.Error.WriteLine("https://github.com/TheAbider/RackStack/releases/latest");
                if (args.Length == 0 && Environment.UserInteractive && !Console.IsInputRedirected)
                {
                    // Probably a double-click, and the window would be gone before anybody can read it. In a task,
                    // nobody would press Enter.
                    Console.Error.WriteLine();
                    Console.Error.WriteLine("Press Enter to close this window.");
                    Console.ReadLine();
                }
                return 2;
            }

            // The host joins everything after -Command with spaces, so the script
            // becomes one script block, and the arguments follow it as they would
            // after "& { ... }" at a PowerShell prompt.
            var psArgs = new List<string>
            {
                "-NoLogo",
                "-NoProfile",
                "-ExecutionPolicy", "Bypass",
                "-Command", "& {" + Environment.NewLine + script + Environment.NewLine + "}"
            };

            try
            {
                foreach (string a in args) psArgs.Add(QuoteForCommand(a));
                return Start(psArgs.ToArray());
            }
            catch (FileNotFoundException ex)
            {
                Console.Error.WriteLine("RackStack needs Windows PowerShell 5.1 (Windows Management Framework 5.1), and it isn't here.");
                Console.Error.WriteLine(ex.Message);
                return 3;
            }
        }

        // This one and QuoteForCommand stand on their own, because Windows looks for
        // PowerShell when they start. In Main, that would be too early to catch the error.
        [MethodImpl(MethodImplOptions.NoInlining)]
        private static int Start(string[] psArgs)
        {
            return ConsoleShell.Start(RunspaceConfiguration.Create(), string.Empty, string.Empty, psArgs);
        }

        private static string ReadEmbeddedScript()
        {
            using (Stream s = Assembly.GetExecutingAssembly().GetManifestResourceStream(ScriptName))
            {
                if (s == null) return null;
                using (var r = new StreamReader(s, true)) { return r.ReadToEnd(); }
            }
        }

        // The name of a parameter (-Silent, or the front part of -Config:x) has to stay bare, or PowerShell takes
        // it for a value. Everything else goes into single quotes, and the ones inside are doubled. PowerShell
        // does that itself, because it knows all five: the curly ones, U+2018 to U+201B, end a text just like '.
        [MethodImpl(MethodImplOptions.NoInlining)]
        private static string QuoteForCommand(string a)
        {
            string name = Regex.Match(a, @"^-(\?\z|[A-Za-z]+(:|\z))").Value;
            string value = a.Substring(name.Length);
            if (name != "" && value == "") return name;
            return name + "'" + CodeGeneration.EscapeSingleQuotedStringContent(value) + "'";
        }
    }
}

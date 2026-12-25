// BMPCC OG HDMI Menu - "Install HDMI Menu.exe".
// Does exactly what "Install HDMI Menu.bat" does: starts files\installer.ps1 in a hidden PowerShell.
// The manifest asks for administrator permission up front (prompt names this .exe), so PowerShell starts
// elevated and installer.ps1 skips its own prompt (which would name "Windows PowerShell").
// Build: tools\build_launcher.ps1 (uses the C# compiler that ships with Windows, .NET Framework 4).
using System;
using System.Diagnostics;
using System.IO;
using System.Reflection;
using System.Windows.Forms;

[assembly: AssemblyTitle("BMPCC OG HDMI Menu installer")]
[assembly: AssemblyProduct("BMPCC OG HDMI Menu")]
[assembly: AssemblyDescription("Starts the BMPCC OG HDMI Menu installer window")]
[assembly: AssemblyVersion("1.1.0.0")]
[assembly: AssemblyFileVersion("1.1.0.0")]

static class Launcher
{
    [STAThread]
    static int Main()
    {
        string dir = AppDomain.CurrentDomain.BaseDirectory;
        string script = Path.Combine(Path.Combine(dir, "files"), "installer.ps1");
        if (!File.Exists(script))
        {
            MessageBox.Show(
                "The installer files were not found.\n\n" +
                "Unzip the whole download first, then double-click \"Install HDMI Menu\" in the unzipped folder.",
                "BMPCC HDMI Menu", MessageBoxButtons.OK, MessageBoxIcon.Warning);
            return 1;
        }
        var psi = new ProcessStartInfo();
        psi.FileName = "powershell.exe";
        psi.Arguments = "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File \"" + script + "\"";
        psi.UseShellExecute = false;
        psi.CreateNoWindow = true;
        psi.WorkingDirectory = dir;
        try
        {
            Process.Start(psi);
        }
        catch (Exception e)
        {
            MessageBox.Show("Could not start PowerShell:\n\n" + e.Message,
                "BMPCC HDMI Menu", MessageBoxButtons.OK, MessageBoxIcon.Error);
            return 1;
        }
        return 0;
    }
}

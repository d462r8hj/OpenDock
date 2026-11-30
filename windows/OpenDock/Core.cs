// Verbindung zum OpenDock-Kern (opendock.exe api … / job …).
using System;
using System.Diagnostics;
using System.IO;
using System.Text.Json.Nodes;
using System.Threading.Tasks;

namespace OpenDock;

public static class Core
{
    public static string Path
    {
        get
        {
            var env = Environment.GetEnvironmentVariable("OPENDOCK_CORE");
            if (!string.IsNullOrEmpty(env) && File.Exists(env)) return env;
            var dir = AppContext.BaseDirectory;
            foreach (var c in new[] { "opendock.exe", @"..\opendock.exe", @"..\..\..\..\..\..\target\release\opendock.exe" })
            {
                var p = System.IO.Path.GetFullPath(System.IO.Path.Combine(dir, c));
                if (File.Exists(p)) return p;
            }
            return "opendock.exe";
        }
    }

    static ProcessStartInfo Info(string verb, string[] args)
    {
        var psi = new ProcessStartInfo(Path) { RedirectStandardOutput = true, RedirectStandardError = true, RedirectStandardInput = true, UseShellExecute = false, CreateNoWindow = true };
        psi.ArgumentList.Add(verb);
        foreach (var a in args) psi.ArgumentList.Add(a);
        psi.StandardOutputEncoding = System.Text.Encoding.UTF8;
        return psi;
    }

    /// Abfrage, gibt das JSON zurück (oder wirft mit der Fehlermeldung des Kerns).
    public static async Task<JsonNode?> Api(string[] args, string? stdin = null)
    {
        using var p = Process.Start(Info("api", args))!;
        if (stdin != null) await p.StandardInput.WriteAsync(stdin);
        p.StandardInput.Close();
        var outText = await p.StandardOutput.ReadToEndAsync();
        var err = await p.StandardError.ReadToEndAsync();
        await p.WaitForExitAsync();
        if (p.ExitCode != 0) throw new Exception(string.IsNullOrWhiteSpace(err) ? $"Kern beendet mit {p.ExitCode}" : err.Trim());
        return JsonNode.Parse(outText);
    }

    /// Lange Aufgabe mit Fortschritt; gibt (ok, Meldung) zurück.
    public static async Task<(bool, string)> Job(string[] args, Action<double?, string> progress)
    {
        using var p = Process.Start(Info("job", args))!;
        p.StandardInput.Close();
        (bool, string) result = (false, "Aufgabe ohne Ergebnis beendet");
        string? line;
        while ((line = await p.StandardOutput.ReadLineAsync()) != null)
        {
            JsonNode? o;
            try { o = JsonNode.Parse(line); } catch { continue; }
            if (o?["type"]?.GetValue<string>() == "done")
                result = (o["ok"]?.GetValue<bool>() ?? false, o["message"]?.GetValue<string>() ?? "");
            else
                progress(o?["progress"] is JsonValue v ? v.GetValue<double>() : null, o?["line"]?.GetValue<string>() ?? "");
        }
        await p.WaitForExitAsync();
        return result;
    }

    /// Apple-USB-Treiber dürfen nicht mitgeliefert werden; wir prüfen nur, ob sie da sind.
    public static bool AppleDriverInstalled()
    {
        try
        {
            using var p = Process.Start(new ProcessStartInfo("sc.exe", "query \"Apple Mobile Device Service\"") { RedirectStandardOutput = true, UseShellExecute = false, CreateNoWindow = true })!;
            var s = p.StandardOutput.ReadToEnd();
            p.WaitForExit();
            if (s.Contains("RUNNING") || s.Contains("STOPPED")) return true;
        }
        catch { }
        // Neuere „Apple-Geräte“-App installiert einen anders benannten Dienst
        return Directory.Exists(Environment.ExpandEnvironmentVariables(@"%ProgramFiles%\Common Files\Apple\Mobile Device Support"));
    }

    public static string Bytes(double b) => b >= 1e9 ? $"{b / 1e9:0.0} GB" : $"{b / 1e6:0.0} MB";
    public static string Date(JsonNode? n) => DateTime.TryParse(n?.ToString(), out var d) ? d.ToString("dd.MM.yy, HH:mm") : "–";
}

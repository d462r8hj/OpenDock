// OpenDock – Windows-Oberfläche (WinUI 3). GPL-3.0-or-later.
using System;
using System.Linq;
using Microsoft.UI.Xaml;

namespace OpenDock;

public partial class App : Application
{
    private MainWindow? _window;

    public App() => InitializeComponent();

    protected override void OnLaunched(LaunchActivatedEventArgs args)
    {
        var argv = Environment.GetCommandLineArgs();
        var i = Array.IndexOf(argv, "--screenshot");
        string? shot = i >= 0 ? (i + 1 < argv.Length ? argv[i + 1] : "screenshot.png") : null;
        _window = new MainWindow(shot);
        if (shot == null) _window.Activate();
        else _window.ShowInBackground();   // ohne Fokus und hinter anderen Fenstern
    }
}

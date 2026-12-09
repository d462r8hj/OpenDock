// Einrichtung beim ersten Start (Windows): Werkzeuge und Treiber, Ablageort, iPhone verbinden, Automatik.
using System;
using System.Linq;
using System.Text.Json.Nodes;
using System.Threading.Tasks;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;

namespace OpenDock;

public sealed partial class MainWindow
{
    static readonly string[] ObTitles = { "Willkommen", "Gerätewerkzeuge", "Ablageort", "iPhone verbinden", "Automatik", "Fertig" };
    DispatcherTimer? _obTimer;
    JsonNode? _obCfg;

    void ShowOnboarding(int step)
    {
        _obStep = Math.Clamp(step, 0, ObTitles.Length - 1);
        OnboardingPanel.Visibility = Visibility.Visible;
        Nav.Visibility = Visibility.Collapsed;   // Seite dahinter für Tastatur und Screenreader ausblenden
        Banner.IsOpen = false;
        if (ObSteps.Items.Count == 0) foreach (var t in ObTitles) ObSteps.Items.Add(t);
        ObSteps.SelectionChanged -= ObSteps_SelectionChanged;
        ObSteps.SelectedIndex = _obStep;
        ObSteps.SelectionChanged += ObSteps_SelectionChanged;
        ObTitle.Text = ObTitles[_obStep];
        ObCount.Text = $"Schritt {_obStep + 1} von {ObTitles.Length}";
        ObBack.Visibility = _obStep == 0 ? Visibility.Collapsed : Visibility.Visible;
        ObNext.Content = _obStep == 0 ? "Los geht’s" : (_obStep == ObTitles.Length - 1 ? "OpenDock öffnen" : "Weiter");
        BuildStep();
        // Während der Geräte- und Werkzeugschritte regelmäßig neu prüfen
        _obTimer ??= new DispatcherTimer { Interval = TimeSpan.FromSeconds(3) };
        _obTimer.Tick -= ObTimer_Tick;
        _obTimer.Tick += ObTimer_Tick;
        if (_obStep is 1 or 3) _obTimer.Start(); else _obTimer.Stop();
    }

    async void ObTimer_Tick(object? sender, object e) => await Refresh();

    TextBlock Text(string s, double size = 15, double opacity = 1) => new() { Text = s, FontSize = size, Opacity = opacity, TextWrapping = TextWrapping.Wrap };

    async void BuildStep()
    {
        ObBody.Children.Clear();
        var devices = _state?["devices"]?.AsArray() ?? new JsonArray();
        switch (_obStep)
        {
            case 0:
                ObBody.Children.Add(Text("OpenDock sichert dein iPhone oder iPad – per Kabel oder im WLAN – und bewahrt die Daten deiner Apps laufend in Versionen auf. Alles bleibt auf deinem Rechner oder NAS."));
                foreach (var (t, d) in new[] {
                    ("Vollständige Backups", "Nach dem ersten Backup werden nur noch Änderungen übertragen."),
                    ("App-Daten laufend sichern", "Für einzelne oder alle Apps entsteht nach jedem Backup eine neue Version."),
                    ("Täglich automatisch im WLAN", "Sobald das iPhone im selben Netz ist – auch ohne geöffnetes Fenster."),
                    ("Regeln zur Weiterverarbeitung", "Fotos, Chats, Kontakte und App-Daten automatisch ablegen.") })
                {
                    var sp = new StackPanel { Padding = new Thickness(16), Background = (Microsoft.UI.Xaml.Media.Brush)Application.Current.Resources["CardBrush"], CornerRadius = new CornerRadius(6) };
                    sp.Children.Add(new TextBlock { Text = t, FontWeight = Microsoft.UI.Text.FontWeights.SemiBold });
                    sp.Children.Add(Text(d, 13, 0.7));
                    ObBody.Children.Add(sp);
                }
                break;
            case 1:
                ObBody.Children.Add(Text("OpenDock nutzt die freien libimobiledevice-Werkzeuge (Ordner „tools“ neben OpenDockUI.exe oder im PATH) und Apples USB-Treiber."));
                foreach (var t in _state?["tools"]?.AsArray() ?? new JsonArray())
                {
                    var found = t!["found"]!.GetValue<bool>();
                    ObBody.Children.Add(Text((found ? "✔ " : "✖ ") + t["name"] + (found ? "   " + t["path"] : "   nicht gefunden"), 14));
                }
                var driver = Core.AppleDriverInstalled();
                ObBody.Children.Add(Text((driver ? "✔ " : "✖ ") + "Apple-USB-Treiber", 14));
                if (!driver)
                {
                    var link = new HyperlinkButton { Content = "App „Apple-Geräte“ im Microsoft Store öffnen", NavigateUri = new Uri("ms-windows-store://pdp/?ProductId=9NP83LWLPZ9K") };
                    ObBody.Children.Add(new InfoBar { IsOpen = true, IsClosable = false, Severity = InfoBarSeverity.Warning, Message = "Der Treiber darf aus Lizenzgründen nicht mitgeliefert werden.", ActionButton = link });
                }
                break;
            case 2:
                _obCfg ??= await Core.Api(new[] { "config" });
                ObBody.Children.Add(Text("Hier legt OpenDock Backups und App-Daten-Versionen ab. Ein externes Laufwerk oder eine NAS-Freigabe ist ideal."));
                var path = Text(_obCfg?["backup_root"]?.ToString() ?? "", 14);
                var choose = new Button { Content = "Auswählen …" };
                choose.Click += async (_, _) =>
                {
                    var p = await PickFolder();
                    if (p == null || _obCfg == null) return;
                    _obCfg["backup_root"] = p;
                    await Core.Api(new[] { "set-config" }, _obCfg.ToJsonString());
                    path.Text = p;
                };
                ObBody.Children.Add(path);
                ObBody.Children.Add(choose);
                break;
            case 3:
                ObBody.Children.Add(Text("1. iPhone per USB anschließen   2. Entsperren   3. Auf dem iPhone „Vertrauen“ tippen und den Gerätecode eingeben."));
                if (devices.Count == 0)
                {
                    ObBody.Children.Add(new ProgressRing { IsActive = true, HorizontalAlignment = HorizontalAlignment.Left });
                    ObBody.Children.Add(Text("Warte auf ein Gerät …", 14, 0.7));
                }
                foreach (var d in devices)
                {
                    var row = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 14 };
                    row.Children.Add(Text($"{d!["name"]} – {d["model"]}, iOS {d["ios"]}", 15));
                    var pair = new Button { Content = "Koppeln", Tag = d["udid"]!.ToString() };
                    pair.Click += async (s, _) => await RunJob("Koppeln", new[] { "pair", (string)((Button)s).Tag });
                    row.Children.Add(pair);
                    ObBody.Children.Add(row);
                }
                break;
            case 4:
                _obCfg ??= await Core.Api(new[] { "config" });
                var sch = _obCfg!["schedule"]!;
                var daily = new CheckBox { Content = "Täglich automatisch sichern", IsChecked = sch["interval_hours"]!.GetValue<int>() == 24 };
                var wifi = new CheckBox { Content = "Nur im WLAN (nicht per USB)", IsChecked = sch["wifi_only"]!.GetValue<bool>() };
                var scope = new ComboBox { Header = "App-Daten laufend sichern", ItemsSource = new[] { "Alle Apps", "Später auswählen", "Aus" }, SelectedIndex = 0 };
                var save = new Button { Content = "Übernehmen" };
                save.Click += async (_, _) =>
                {
                    sch["interval_hours"] = daily.IsChecked == true ? 24 : 168;
                    sch["wifi_only"] = wifi.IsChecked == true;
                    await Core.Api(new[] { "set-config" }, _obCfg.ToJsonString());
                    if (scope.SelectedIndex != 1)
                        foreach (var d in devices) await Core.Api(new[] { "set-scope", d!["udid"]!.ToString(), scope.SelectedIndex == 0 ? "all" : "none" });
                };
                foreach (var c in new UIElement[] { daily, wifi, scope, save }) ObBody.Children.Add(c);
                break;
            case 5:
                ObBody.Children.Add(new InfoBar
                {
                    IsOpen = true, IsClosable = false,
                    Severity = devices.Count > 0 ? InfoBarSeverity.Success : InfoBarSeverity.Informational,
                    Message = devices.Count > 0 ? $"{devices[0]!["name"]} ist eingerichtet." : "Noch kein Gerät verbunden – OpenDock erkennt es, sobald du es anschließt.",
                });
                ObBody.Children.Add(Text("Für Backups ohne geöffnetes Fenster: opendock.exe daemon (z. B. über die Aufgabenplanung) oder der Docker-Container.", 13, 0.7));
                break;
        }
    }

    void ObSteps_SelectionChanged(object sender, SelectionChangedEventArgs e)
    {
        if (ObSteps.SelectedIndex >= 0 && ObSteps.SelectedIndex != _obStep) ShowOnboarding(ObSteps.SelectedIndex);
    }

    void ObBack_Click(object sender, RoutedEventArgs e) => ShowOnboarding(_obStep - 1);

    async void ObNext_Click(object sender, RoutedEventArgs e)
    {
        if (_obStep < ObTitles.Length - 1) { ShowOnboarding(_obStep + 1); return; }
        await FinishOnboarding();
    }

    async void ObSkip_Click(object sender, RoutedEventArgs e) => await FinishOnboarding();

    async Task FinishOnboarding()
    {
        _obTimer?.Stop();
        OnboardingPanel.Visibility = Visibility.Collapsed;
        Nav.Visibility = Visibility.Visible;
        await Core.Api(new[] { "finish-onboarding" });
        await Refresh(autoOpen: true);
    }
}

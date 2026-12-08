// Hauptfenster der Windows-Oberfläche.
using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;
using System.Runtime.InteropServices.WindowsRuntime;
using System.Text.Json.Nodes;
using System.Threading.Tasks;
using Microsoft.UI;
using Microsoft.UI.Windowing;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Media;
using Microsoft.UI.Xaml.Media.Imaging;
using Windows.Graphics.Imaging;
using Windows.Storage.Pickers;
using Windows.Storage.Streams;

namespace OpenDock;

public record KV(string Key, string Value);
public record ChatVm(int Id, string Title, string Sub);
public record MessageVm(string Text, HorizontalAlignment Align, Brush Brush);
public record AppVm(string Bundle, string Name, bool Tracked);
public record VersionVm(string File, string Text);
public record DeviceVm(string Udid, string Name, string Sub, string Caption, Thickness Border, string Dir);

public sealed partial class MainWindow : Window
{
    readonly string? _shot;
    JsonNode? _state;
    JsonNode? _device;
    List<AppVm> _apps = new();
    string _section = "devices";
    bool _onboardingChecked;
    int _obStep;

    public MainWindow(string? screenshot)
    {
        _shot = screenshot;
        InitializeComponent();
        ExtendsContentIntoTitleBar = true;
        AppWindow.Resize(new Windows.Graphics.SizeInt32(1440, 900));
        Nav.SelectedItem = DevicesItem;
        Root.Loaded += async (_, _) =>
        {
            var page = Environment.GetEnvironmentVariable("OPENDOCK_PAGE") ?? "";
            await Refresh(autoOpen: page is "" or "overview" or "messages" or "appdata");
            if (page == "messages") DevicePivot.SelectedIndex = 1;
            if (page == "appdata") DevicePivot.SelectedIndex = 2;
            if (_shot != null) await Capture(_shot);
        };
    }

    // ---------- Bildschirmfoto (--screenshot) ----------

    [DllImport("user32.dll")] static extern bool SetWindowPos(IntPtr hWnd, IntPtr after, int x, int y, int cx, int cy, uint flags);

    public void ShowInBackground()
    {
        AppWindow.Show(false);                         // zeigen, aber nicht aktivieren
        var hwnd = WinRT.Interop.WindowNative.GetWindowHandle(this);
        SetWindowPos(hwnd, new IntPtr(1), 0, 0, 0, 0, 0x0001 | 0x0002 | 0x0010); // HWND_BOTTOM, ohne Größe/Position/Aktivierung
    }

    async Task Capture(string path)
    {
        await Task.Delay(2500);                        // ≈120 Bilder
        var rtb = new RenderTargetBitmap();
        await rtb.RenderAsync(Root);
        var pixels = await rtb.GetPixelsAsync();
        Directory.CreateDirectory(Path.GetDirectoryName(Path.GetFullPath(path))!);
        using var stream = new InMemoryRandomAccessStream();
        var enc = await BitmapEncoder.CreateAsync(BitmapEncoder.PngEncoderId, stream);
        enc.SetPixelData(BitmapPixelFormat.Bgra8, BitmapAlphaMode.Premultiplied, (uint)rtb.PixelWidth, (uint)rtb.PixelHeight, 96, 96, pixels.ToArray());
        await enc.FlushAsync();
        var bytes = new byte[stream.Size];
        stream.Seek(0);
        await stream.ReadAsync(bytes.AsBuffer(), (uint)stream.Size, InputStreamOptions.None);
        await File.WriteAllBytesAsync(path, bytes);
        Application.Current.Exit();
    }

    // ---------- Daten ----------

    async Task Refresh(bool autoOpen = false)
    {
        try { _state = await Core.Api(new[] { "state" }); }
        catch (Exception e) { ShowBanner("OpenDock-Kern nicht erreichbar: " + e.Message, InfoBarSeverity.Error); return; }
        var devices = _state?["devices"]?.AsArray() ?? new JsonArray();
        DevicesItem.Content = $"Geräte ({devices.Count})";
        BackupsItem.Content = $"Datensicherungen ({_state?["backups"]?.AsArray().Count ?? 0})";
        var missing = _state?["tools_missing"]?.AsArray().Count ?? 0;
        if (missing > 0)
            ShowBanner("Die Gerätewerkzeuge (libimobiledevice) fehlen. Bitte in den Ordner „tools“ neben OpenDockUI.exe legen oder in den PATH aufnehmen.", InfoBarSeverity.Warning);
        else if (!Core.AppleDriverInstalled())
            ShowBanner("Für USB-Verbindungen fehlt der Apple-Gerätetreiber. Bitte die App „Apple-Geräte“ aus dem Microsoft Store oder iTunes installieren (darf aus Lizenzgründen nicht mitgeliefert werden).", InfoBarSeverity.Informational);
        else if (devices.Count == 0)
            ShowBanner("Kein Gerät verbunden. iPhone per USB anschließen, entsperren und „Vertrauen“ tippen.", InfoBarSeverity.Informational);
        else
            Banner.IsOpen = false;
        if (!_onboardingChecked)
        {
            _onboardingChecked = true;
            if (_state?["onboarding_done"]?.GetValue<bool>() != true) { ShowOnboarding(0); return; }
        }
        if (OnboardingPanel.Visibility == Visibility.Visible) { ShowOnboarding(_obStep); return; }
        ShowSection(_section);
        if (autoOpen && devices.Count == 1) await OpenDevice(devices[0]!);
    }

    void ShowBanner(string text, InfoBarSeverity sev) { Banner.Message = text; Banner.Severity = sev; Banner.IsOpen = true; }

    void ShowSection(string s)
    {
        _section = s;
        DevicePanel.Visibility = Visibility.Collapsed;
        DeviceGrid.Visibility = s is "devices" or "backups" or "discover" ? Visibility.Visible : Visibility.Collapsed;
        TextPanel.Visibility = s is "automation" or "headless" ? Visibility.Visible : Visibility.Collapsed;
        if (s == "backups")
            DeviceGrid.ItemsSource = (_state?["backups"]?.AsArray() ?? new JsonArray()).Select(b => new DeviceVm(b!["udid"]!.ToString(), b["device_name"]!.ToString(), "iOS " + b["ios"], "Datensicherung - " + Core.Date(b["last_backup"]), new Thickness(0), b["dir"]!.ToString())).ToList();
        else
            DeviceGrid.ItemsSource = (_state?["devices"]?.AsArray() ?? new JsonArray()).Select(d => new DeviceVm(d!["udid"]!.ToString(), d["name"]!.ToString(), $"{d["model"]} - iOS {d["ios"]}", d["conn"]!.ToString(), new Thickness(1), "")).ToList();
        if (s == "automation") BuildAutomation();
        if (s == "headless") BuildHeadless();
    }

    async Task OpenDevice(JsonNode d)
    {
        _device = d;
        var udid = d["udid"]!.ToString();
        DeviceGrid.Visibility = Visibility.Collapsed;
        TextPanel.Visibility = Visibility.Collapsed;
        DevicePanel.Visibility = Visibility.Visible;
        DevName.Text = d["name"]?.ToString();
        DevSub.Text = $"{d["model"]} - iOS {d["ios"]}";
        InfoList.ItemsSource = new List<KV>
        {
            new("Status", "Verbindung über " + d["conn"]),
            new("Telefonnummer", d["phone"]?.ToString() ?? "–"),
            new("Letzte Datensicherung", Core.Date(d["last_backup"])),
            new("Modell", d["model"]?.ToString() ?? ""),
            new("Betriebssystem", $"iOS {d["ios"]} ({d["build"]})"),
            new("Seriennummer", d["serial"]?.ToString() ?? ""),
            new("Gerätekennung (UDID)", udid),
            new("WLAN-Adresse", d["wifi_mac"]?.ToString() ?? ""),
            new("App-Daten-Versionen", $"{d["app_versions"]} ({d["apps_tracked"]} Apps)"),
            new("Letztes Ergebnis", d["last_result"]?.ToString() ?? "–"),
        };
        double total = d["total_bytes"]?.GetValue<double>() ?? 1, free = d["free_bytes"]?.GetValue<double>() ?? 0;
        StorageBar.Maximum = Math.Max(total, 1);
        StorageBar.Value = total - free;
        StorageText.Text = $"{Core.Bytes(total - free)} von {Core.Bytes(total)} belegt";
        BatteryText.Text = d["battery"] is JsonValue bv ? $"{bv}%" + (d["charging"]?.GetValue<bool>() == true ? " · lädt" : "") : "–";

        try
        {
            var content = await Core.Api(new[] { "content", udid });
            ChatList.ItemsSource = content?["chats"]?.AsArray().Select(c => new ChatVm(c!["id"]!.GetValue<int>(), c["title"]!.ToString(), $"{c["count"]} Nachrichten · {Core.Date(c["last"])}")).ToList();
            if (ChatList.Items.Count > 0) ChatList.SelectedIndex = 0;
        }
        catch (Exception e) { ShowBanner(e.Message, InfoBarSeverity.Informational); }
        try
        {
            _apps = (await Core.Api(new[] { "apps", udid }))?.AsArray().Select(a => new AppVm(a!["bundle"]!.ToString(), a["name"]!.ToString(), a["tracked"]!.GetValue<bool>())).ToList() ?? new();
            AppList.ItemsSource = _apps;
            if (_apps.Count > 0) AppList.SelectedIndex = 0;
        }
        catch { AppList.ItemsSource = null; }
    }

    // ---------- Ereignisse ----------

    void Nav_SelectionChanged(NavigationView sender, NavigationViewSelectionChangedEventArgs args)
    {
        if (args.IsSettingsSelected) { ShowSection("automation"); return; }
        if (args.SelectedItem is NavigationViewItem i && i.Tag is string tag) ShowSection(tag);
    }

    async void DeviceGrid_ItemClick(object sender, ItemClickEventArgs e)
    {
        if (e.ClickedItem is not DeviceVm vm) return;
        if (_section == "backups") { Windows.System.Launcher.LaunchFolderPathAsync(vm.Dir).AsTask().Wait(0); return; }
        var d = _state?["devices"]?.AsArray().FirstOrDefault(x => x!["udid"]!.ToString() == vm.Udid);
        if (d != null) await OpenDevice(d);
    }

    void Close_Click(object sender, RoutedEventArgs e) => ShowSection("devices");

    async void ChatList_SelectionChanged(object sender, SelectionChangedEventArgs e)
    {
        if (ChatList.SelectedItem is not ChatVm c || _device == null) return;
        var msgs = await Core.Api(new[] { "messages", _device["udid"]!.ToString(), c.Id.ToString() });
        var me = new SolidColorBrush(ColorHelper.FromArgb(255, 41, 133, 255));
        var other = new SolidColorBrush(ColorHelper.FromArgb(255, 77, 77, 77));
        MessageList.ItemsSource = msgs?.AsArray().Select(m => m!["from_me"]!.GetValue<bool>()
            ? new MessageVm(m["text"]!.ToString(), HorizontalAlignment.Right, me)
            : new MessageVm(m["text"]!.ToString(), HorizontalAlignment.Left, other)).ToList();
    }

    async void AppList_SelectionChanged(object sender, SelectionChangedEventArgs e)
    {
        if (AppList.SelectedItem is not AppVm a || _device == null) return;
        var v = await Core.Api(new[] { "versions", _device["udid"]!.ToString(), a.Bundle });
        VersionList.ItemsSource = v?.AsArray().Select(x => new VersionVm(x!["file"]!.ToString(),
            $"{Core.Date(x["created"])}   ·   {x["files"]} Dateien   ·   {Core.Bytes(x["total_bytes"]!.GetValue<double>())}   ·   +{x["added"]} ~{x["changed"]} −{x["removed"]}")).ToList();
    }

    async void AppCheck_Click(object sender, RoutedEventArgs e)
    {
        if (sender is not CheckBox cb || cb.Tag is not string bundle || _device == null) return;
        var list = _apps.Where(a => a.Bundle == bundle ? cb.IsChecked == true : a.Tracked).Select(a => a.Bundle).ToList();
        await Core.Api(new[] { "set-scope", _device["udid"]!.ToString(), list.Count == 0 ? "none" : string.Join(",", list) });
        _apps = _apps.Select(a => a.Bundle == bundle ? a with { Tracked = cb.IsChecked == true } : a).ToList();
    }

    async Task<string?> PickFolder()
    {
        var picker = new FolderPicker();
        picker.FileTypeFilter.Add("*");
        WinRT.Interop.InitializeWithWindow.Initialize(picker, WinRT.Interop.WindowNative.GetWindowHandle(this));
        return (await picker.PickSingleFolderAsync())?.Path;
    }

    async void VersionList_ItemClick(object sender, ItemClickEventArgs e)
    {
        if (e.ClickedItem is not VersionVm v || _device == null) return;
        var dest = await PickFolder();
        if (dest != null) await RunJob("App-Daten wiederherstellen", new[] { "export-version", _device["udid"]!.ToString(), v.File, dest });
    }

    async void Job_Click(object sender, RoutedEventArgs e)
    {
        if (sender is not Button b || b.Tag is not string kind || _device == null) return;
        await RunJob(b.Content?.ToString() ?? kind, new[] { kind, _device["udid"]!.ToString() });
    }

    async Task RunJob(string title, string[] args)
    {
        StatusBar.Visibility = Visibility.Visible;
        JobTitle.Text = title;
        JobProgress.IsIndeterminate = true;
        var (ok, msg) = await Core.Job(args, (p, line) => DispatcherQueue.TryEnqueue(() =>
        {
            if (p is double v) { JobProgress.IsIndeterminate = false; JobProgress.Value = v * 100; }
            JobLine.Text = line;
        }));
        JobProgress.IsIndeterminate = false;
        JobProgress.Value = 100;
        JobLine.Text = (ok ? "✔ " : "✖ ") + msg;
        await Refresh();
    }

    // ---------- Regeln & Headless (einfache Formulare) ----------

    async void BuildAutomation()
    {
        TextStack.Children.Clear();
        TextStack.Children.Add(new TextBlock { Text = "Regeln & Zeitplan", FontSize = 24 });
        JsonNode? cfg;
        try { cfg = await Core.Api(new[] { "config" }); } catch { return; }
        var s = cfg!["schedule"]!;
        var interval = new NumberBox { Header = "Sichern alle (Stunden)", Value = s["interval_hours"]!.GetValue<double>(), Minimum = 1, Maximum = 720, SpinButtonPlacementMode = NumberBoxSpinButtonPlacementMode.Inline, Width = 260, HorizontalAlignment = HorizontalAlignment.Left };
        var wifi = new CheckBox { Content = "Nur im WLAN automatisch sichern", IsChecked = s["wifi_only"]!.GetValue<bool>() };
        var charging = new CheckBox { Content = "Nur während das Gerät lädt", IsChecked = s["require_charging"]!.GetValue<bool>() };
        var save = new Button { Content = "Speichern" };
        save.Click += async (_, _) =>
        {
            s["interval_hours"] = (int)interval.Value;
            s["wifi_only"] = wifi.IsChecked == true;
            s["require_charging"] = charging.IsChecked == true;
            await Core.Api(new[] { "set-config" }, cfg.ToJsonString());
            ShowBanner("Gespeichert – gilt auch für den Headless-Dienst.", InfoBarSeverity.Success);
        };
        foreach (var c in new UIElement[] { interval, wifi, charging, save }) TextStack.Children.Add(c);
        TextStack.Children.Add(new TextBlock { Text = "Regeln nach jedem Backup", FontSize = 18, Margin = new Thickness(0, 16, 0, 0) });
        foreach (var r in (await Core.Api(new[] { "rules" }))?.AsArray() ?? new JsonArray())
            TextStack.Children.Add(new CheckBox { Content = $"{r!["name"]}  ·  {r["label"]}", IsChecked = r["enabled"]!.GetValue<bool>(), IsEnabled = false });
        TextStack.Children.Add(new TextBlock { Text = "Regeln bearbeiten: config.json (Pfad unter „Headless & Docker“) – dieselbe Datei nutzen macOS- und Linux-Oberfläche.", Opacity = 0.7, TextWrapping = TextWrapping.Wrap });
    }

    void BuildHeadless()
    {
        TextStack.Children.Clear();
        TextStack.Children.Add(new TextBlock { Text = "Headless & Docker", FontSize = 24 });
        TextStack.Children.Add(new TextBlock { TextWrapping = TextWrapping.Wrap, Text = "Der Dienst sucht regelmäßig nach Geräten und sichert jedes iPhone einmal täglich, sobald es im WLAN ist – mit App-Daten-Versionen und Regeln." });
        TextStack.Children.Add(new TextBox { IsReadOnly = true, AcceptsReturn = true, FontFamily = new FontFamily("Consolas"),
            Text = "opendock.exe daemon            (dauerhaft)\r\nopendock.exe daemon --once     (z. B. per Aufgabenplanung)\r\n\r\nDocker (Linux-Host empfohlen):\r\ncd docker && docker compose up -d --build" });
        TextStack.Children.Add(new TextBlock { Text = "Konfiguration: " + _state?["config_path"], Opacity = 0.7 });
    }
}

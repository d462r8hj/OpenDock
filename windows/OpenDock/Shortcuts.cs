// Tastenkürzel nach Windows-Gewohnheit und die Übersicht dazu (F1).
using System;
using System.Linq;
using System.Threading.Tasks;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Input;
using Windows.System;

namespace OpenDock;

public sealed partial class MainWindow
{
    static readonly (string Keys, string What)[] ShortcutList =
    {
        ("F5 / Strg+R", "Geräte und Datensicherungen aktualisieren"),
        ("Strg+B", "Geöffnetes Gerät sichern"),
        ("Strg+1 … 4", "Geräte, Datensicherungen, Regeln & Zeitplan, Headless & Docker"),
        ("Strg+,", "Einstellungen (Regeln & Zeitplan)"),
        ("Esc", "Geräteansicht schließen"),
        ("F1", "Diese Übersicht"),
    };

    void AddShortcuts()
    {
        void Add(VirtualKey key, VirtualKeyModifiers mod, Action action)
        {
            var a = new KeyboardAccelerator { Key = key, Modifiers = mod };
            a.Invoked += (_, e) =>
            {
                // in Dialogen und während der Einrichtung nichts dahinter auslösen
                if (OnboardingPanel.Visibility == Visibility.Visible && key != VirtualKey.F1) return;
                e.Handled = true;
                action();
            };
            Root.KeyboardAccelerators.Add(a);
        }
        Add(VirtualKey.F5, VirtualKeyModifiers.None, () => _ = Refresh(autoOpen: false));
        Add(VirtualKey.R, VirtualKeyModifiers.Control, () => _ = Refresh(autoOpen: false));
        Add(VirtualKey.B, VirtualKeyModifiers.Control, () => _ = BackupShortcut());
        Add(VirtualKey.Number1, VirtualKeyModifiers.Control, () => Nav.SelectedItem = DevicesItem);
        Add(VirtualKey.Number2, VirtualKeyModifiers.Control, () => Nav.SelectedItem = BackupsItem);
        Add(VirtualKey.Number3, VirtualKeyModifiers.Control, () => SelectNav("automation"));
        Add(VirtualKey.Number4, VirtualKeyModifiers.Control, () => SelectNav("headless"));
        Add((VirtualKey)188, VirtualKeyModifiers.Control, () => Nav.SelectedItem = Nav.SettingsItem); // Strg+,
        Add(VirtualKey.Escape, VirtualKeyModifiers.None, () => { if (DevicePanel.Visibility == Visibility.Visible) ShowSection(_section is "devices" or "backups" or "discover" ? _section : "devices"); });
        Add(VirtualKey.F1, VirtualKeyModifiers.None, () => _ = ShowShortcuts());
        // Kürzel nicht in jedem Tooltip wiederholen – sie stehen in F1 und an den Schaltflächen
        Root.KeyboardAcceleratorPlacementMode = KeyboardAcceleratorPlacementMode.Hidden;
    }

    void SelectNav(string tag)
    {
        var item = Nav.MenuItems.OfType<NavigationViewItem>().FirstOrDefault(i => i.Tag as string == tag);
        if (item != null) Nav.SelectedItem = item;
    }

    async Task BackupShortcut()
    {
        var udid = _device?["udid"]?.ToString();
        if (DevicePanel.Visibility != Visibility.Visible || udid == null)
        {
            var devices = _state?["devices"]?.AsArray();
            if (devices is { Count: 1 }) udid = devices[0]!["udid"]!.ToString();
            else { ShowBanner(devices is { Count: > 1 } ? "Bitte zuerst ein Gerät öffnen." : "Kein Gerät verbunden.", InfoBarSeverity.Informational); return; }
        }
        await RunJob("Sichern", new[] { "backup", udid });
    }

    async Task ShowShortcuts()
    {
        var grid = new Grid { ColumnSpacing = 24, RowSpacing = 8 };
        grid.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
        grid.ColumnDefinitions.Add(new ColumnDefinition());
        for (int i = 0; i < ShortcutList.Length; i++)
        {
            grid.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
            var k = new TextBlock { Text = ShortcutList[i].Keys, FontWeight = Microsoft.UI.Text.FontWeights.SemiBold };
            var w = new TextBlock { Text = ShortcutList[i].What, TextWrapping = TextWrapping.Wrap };
            Grid.SetRow(k, i); Grid.SetRow(w, i); Grid.SetColumn(w, 1);
            grid.Children.Add(k); grid.Children.Add(w);
        }
        await new ContentDialog { XamlRoot = Root.XamlRoot, Title = "Tastenkürzel", Content = grid, CloseButtonText = "Schließen", DefaultButton = ContentDialogButton.Close }.ShowAsync();
    }
}

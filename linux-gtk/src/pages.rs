//! Pages without an open device: device and backup grid, discover, rules, headless, onboarding.

use crate::core::{api, err, J};
use crate::ui;
use crate::{win, Section};
use adw::prelude::*;
use serde_json::{json, Value};

/// Grid of connected devices or of the backups on disk.
pub fn grid(backups: bool) -> gtk::Widget {
    let w = win();
    let items = if backups { w.state.borrow().app.a("backups") } else { w.devices() };
    if items.is_empty() {
        let s = adw::StatusPage::builder()
            .icon_name(if backups { "drive-harddisk-symbolic" } else { "phone-symbolic" })
            .title(if backups { "Noch keine Datensicherungen" } else { "Kein Gerät verbunden" })
            .description(if backups { "Backups erscheinen hier, sobald ein Gerät gesichert wurde." } else { "iPhone oder iPad per USB anschließen, entsperren und „Vertrauen“ tippen. Im WLAN gekoppelte Geräte erscheinen automatisch." })
            .vexpand(true)
            .build();
        return s.upcast();
    }
    let flow = gtk::FlowBox::builder().selection_mode(gtk::SelectionMode::None).column_spacing(24).row_spacing(24).homogeneous(true).max_children_per_line(6).margin_top(32).margin_bottom(32).margin_start(32).margin_end(32).valign(gtk::Align::Start).build();
    for it in items {
        let b = gtk::Box::new(gtk::Orientation::Vertical, 6);
        b.set_margin_top(18);
        b.set_margin_bottom(18);
        b.set_margin_start(18);
        b.set_margin_end(18);
        b.append(&ui::phone_art(backups));
        if backups {
            let l = gtk::Label::new(Some(&format!("Datensicherung – {}", it.s("last_backup").chars().take(10).collect::<String>())));
            l.add_css_class("dim-label");
            b.append(&l);
        }
        let name = if it.s("name").is_empty() { it.s("device_name") } else { it.s("name") };
        let t = gtk::Label::new(Some(&name));
        t.add_css_class("title-3");
        t.set_margin_top(8);
        b.append(&t);
        if !backups {
            let l = gtk::Label::new(Some(&format!("{} – iOS {}", it.s("model"), it.s("ios"))));
            l.add_css_class("dim-label");
            b.append(&l);
        }
        let btn = gtk::Button::builder().child(&b).width_request(240).build();
        btn.add_css_class("flat");
        btn.update_property(&[gtk::accessible::Property::Label(&name)]);
        let (udid, dir) = (it.s("udid"), it.s("dir"));
        btn.connect_clicked(move |_| {
            if backups {
                let _ = gtk::gio::AppInfo::launch_default_for_uri(&format!("file://{dir}"), gtk::gio::AppLaunchContext::NONE);
            } else {
                win().open(&udid);
            }
        });
        flow.append(&btn);
    }
    gtk::ScrolledWindow::builder().child(&flow).vexpand(true).hscrollbar_policy(gtk::PolicyType::Never).build().upcast()
}

pub fn discover() -> gtk::Widget {
    let (scroll, col) = ui::page(760);
    let groups: [(&str, &[(&str, &str, &str)]); 3] = [
        ("Schnelle Aktionen", &[
            ("Backup", "Neues Backup erstellen – danach werden App-Daten versioniert.", "document-save-symbolic"),
            ("App-Daten laufend sichern", "Einzelne oder alle Apps nach jedem Backup als neue Version ablegen.", "document-open-recent-symbolic"),
        ]),
        ("Medien und Kommunikation", &[
            ("Fotos", "Fotos und Videos durchstöbern und exportieren.", "image-x-generic-symbolic"),
            ("Nachrichten", "Nachrichten durchstöbern und als CSV exportieren.", "mail-unread-symbolic"),
            ("Kontakte", "Adressbuch als vCard exportieren.", "avatar-default-symbolic"),
        ]),
        ("Andere Daten", &[
            ("Regeln & Zeitplan", "Tägliche Backups im WLAN und Weiterverarbeitung.", "preferences-system-symbolic"),
            ("Headless & Docker", "Unbeaufsichtigt auf Server, NAS oder Raspberry Pi sichern.", "network-server-symbolic"),
        ]),
    ];
    for (head, rows) in groups {
        let g = adw::PreferencesGroup::builder().title(head).build();
        for (t, d, icon) in rows {
            let t2 = t.to_string();
            g.add(&ui::action_row(t, d, icon, move || {
                let w = win();
                if t2.starts_with("Regeln") {
                    w.show_section(Section::Automation);
                } else if t2.starts_with("Headless") {
                    w.show_section(Section::Headless);
                } else if let Some(d) = w.devices().first() {
                    let tab = match t2.as_str() {
                        "Backup" => 0,
                        _ => 1,
                    };
                    w.open(&d.s("udid"));
                    w.state.borrow_mut().device_tab = tab;
                    w.state.borrow_mut().data_tab = if t2.starts_with("App-Daten") { 1 } else if t2 == "Kontakte" { 2 } else { 0 };
                    w.rebuild();
                } else {
                    w.toast("Bitte zuerst ein Gerät anschließen.");
                }
            }));
        }
        col.append(&g);
    }
    scroll.upcast()
}

pub fn headless() -> gtk::Widget {
    let (scroll, col) = ui::page(760);
    let w = win();
    let alive = w.state.borrow().app["daemon"].b("alive");
    let status = adw::ActionRow::builder().use_markup(false).title(if alive { "Der Headless-Dienst läuft." } else { "Der Headless-Dienst läuft gerade nicht." }).build();
    status.add_prefix(&gtk::Image::from_icon_name(if alive { "emblem-ok-symbolic" } else { "dialog-information-symbolic" }));
    let l = ui::list();
    l.append(&status);
    col.append(&l);
    col.append(&ui::label("Der Dienst sucht regelmäßig nach Geräten. Ist ein iPhone im selben WLAN und das letzte Backup älter als das Intervall, sichert er es, legt App-Daten-Versionen an und führt die Regeln aus."));
    col.append(&ui::title("Als systemd-Dienst (Benutzer)", "title-4"));
    col.append(&ui::mono("systemctl --user enable --now opendock.service\njournalctl --user -fu opendock"));
    col.append(&ui::title("Als Docker-Container", "title-4"));
    col.append(&ui::mono("cd docker\ndocker compose up -d --build\ndocker compose logs -f opendock"));
    scroll.upcast()
}

fn save_config(cfg: &Value) {
    let r = api(&["set-config"], Some(&cfg.to_string()));
    if let Some(e) = err(&r) {
        win().toast(&e);
    }
}

/// Change the configuration (read fresh from the core) and save it.
fn edit_config(change: impl FnOnce(&mut Value)) {
    let mut cfg = api(&["config"], None);
    if let Some(e) = err(&cfg) {
        win().toast(&e);
        return;
    }
    change(&mut cfg);
    save_config(&cfg);
}

fn spin(title: &str, min: f64, max: f64, value: f64, f: impl Fn(f64) + 'static) -> adw::SpinRow {
    let r = adw::SpinRow::with_range(min, max, 1.0);
    r.set_title(title);
    r.set_value(value);
    r.connect_value_notify(move |s| f(s.value()));
    r
}

fn switch(title: &str, on: bool, f: impl Fn(bool) + 'static) -> adw::SwitchRow {
    let r = adw::SwitchRow::builder().title(title).active(on).build();
    r.connect_active_notify(move |s| f(s.is_active()));
    r
}

pub fn automation() -> gtk::Widget {
    let (scroll, col) = ui::page(820);
    let cfg = api(&["config"], None);
    if let Some(e) = err(&cfg) {
        col.append(&ui::label(&e));
        return scroll.upcast();
    }
    let s = &cfg["schedule"];
    let g = adw::PreferencesGroup::builder().title("Zeitplan").build();
    g.add(&spin("Sichern alle (Stunden)", 1.0, 720.0, s.n("interval_hours"), |v| edit_config(|c| c["schedule"]["interval_hours"] = json!(v as u64))));
    g.add(&spin("Zeitfenster ab (Uhr)", 0.0, 23.0, s.n("window_start"), |v| edit_config(|c| c["schedule"]["window_start"] = json!(v as u64))));
    g.add(&spin("bis (Uhr, gleich = ganztägig)", 0.0, 23.0, s.n("window_end"), |v| edit_config(|c| c["schedule"]["window_end"] = json!(v as u64))));
    g.add(&switch("Nur im WLAN (USB nicht automatisch)", s.b("wifi_only"), |on| edit_config(|c| c["schedule"]["wifi_only"] = json!(on))));
    g.add(&switch("Nur während das Gerät lädt", s.b("require_charging"), |on| edit_config(|c| c["schedule"]["require_charging"] = json!(on))));
    col.append(&g);

    let kinds = api(&["rule-kinds"], None).as_array().cloned().unwrap_or_default();
    let labels: Vec<String> = kinds.iter().map(|k| k.s("label")).collect();
    let refs: Vec<&str> = labels.iter().map(|s| s.as_str()).collect();
    let rules = adw::PreferencesGroup::builder().title("Regeln nach jedem Backup").description("Gelten für die Oberfläche und den Headless-Dienst.").build();
    let add_box = gtk::Box::new(gtk::Orientation::Horizontal, 6);
    let kind = gtk::DropDown::from_strings(&refs);
    kind.update_property(&[gtk::accessible::Property::Label("Art der Regel")]);
    let add = gtk::Button::builder().icon_name("list-add-symbolic").tooltip_text("Regel hinzufügen").build();
    let k2 = kind.clone();
    add.connect_clicked(move |_| {
        if let Some(k) = kinds.get(k2.selected() as usize).cloned() {
            edit_config(|c| {
                if !c["rules"].is_array() {
                    c["rules"] = json!([]);
                }
                c["rules"].as_array_mut().unwrap().push(json!({ "name": k.s("label"), "enabled": true, "devices": [], "action": k["action"] }));
            });
            win().rebuild();
        }
    });
    add_box.append(&kind);
    add_box.append(&add);
    rules.set_header_suffix(Some(&add_box));
    let list = cfg.a("rules");
    if list.is_empty() {
        rules.add(&adw::ActionRow::builder().use_markup(false).title("Noch keine Regeln").build());
    }
    for (i, r) in list.iter().enumerate() {
        let exp = adw::ExpanderRow::builder().use_markup(false).title(r.s("name")).subtitle(r["action"].s("type")).build();
        let on = gtk::Switch::builder().active(r.b("enabled")).valign(gtk::Align::Center).tooltip_text("Regel aktiv").build();
        on.connect_active_notify(move |s| {
            let a = s.is_active();
            edit_config(|c| c["rules"][i]["enabled"] = json!(a));
        });
        exp.add_prefix(&on);
        let del = gtk::Button::builder().icon_name("user-trash-symbolic").tooltip_text("Regel löschen").valign(gtk::Align::Center).build();
        del.add_css_class("flat");
        del.connect_clicked(move |_| {
            edit_config(|c| {
                if let Some(a) = c["rules"].as_array_mut() {
                    if i < a.len() {
                        a.remove(i);
                    }
                }
            });
            win().rebuild();
        });
        exp.add_suffix(&del);
        let name = adw::EntryRow::builder().title("Name").text(r.s("name")).show_apply_button(true).build();
        name.connect_apply(move |e| {
            let t = e.text().to_string();
            edit_config(|c| c["rules"][i]["name"] = json!(t));
            win().rebuild();
        });
        exp.add_row(&name);
        if r["action"].get("dest").is_some() {
            let dest = adw::EntryRow::builder().title("Ziel").text(r["action"].s("dest")).show_apply_button(true).build();
            dest.connect_apply(move |e| {
                let t = e.text().to_string();
                edit_config(|c| c["rules"][i]["action"]["dest"] = json!(t));
            });
            let pick = gtk::Button::builder().icon_name("folder-open-symbolic").tooltip_text("Zielordner wählen").valign(gtk::Align::Center).build();
            pick.add_css_class("flat");
            pick.connect_clicked(move |_| {
                ui::choose_folder("Zielordner", move |d| {
                    edit_config(|c| c["rules"][i]["action"]["dest"] = json!(d));
                    win().rebuild();
                })
            });
            dest.add_suffix(&pick);
            exp.add_row(&dest);
        }
        if r["action"].get("command").is_some() {
            let cmd = adw::EntryRow::builder().title("Befehl").text(r["action"].s("command")).show_apply_button(true).build();
            cmd.add_css_class("monospace");
            cmd.connect_apply(move |e| {
                let t = e.text().to_string();
                edit_config(|c| c["rules"][i]["action"]["command"] = json!(t));
            });
            exp.add_row(&cmd);
        }
        rules.add(&exp);
    }
    col.append(&rules);
    scroll.upcast()
}

const STEPS: [(&str, &str); 6] = [
    ("Willkommen", "emoji-people-symbolic"),
    ("Gerätewerkzeuge", "applications-utilities-symbolic"),
    ("Ablageort", "folder-symbolic"),
    ("iPhone verbinden", "phone-symbolic"),
    ("Automatik", "document-open-recent-symbolic"),
    ("Fertig", "emblem-ok-symbolic"),
];

fn finish_onboarding() {
    let _ = api(&["finish-onboarding"], None);
    let w = win();
    w.state.borrow_mut().onboarding = false;
    w.refresh();
}

fn set_step(i: usize) {
    let w = win();
    w.state.borrow_mut().onboarding_step = i;
    w.refresh();
}

pub fn onboarding() -> gtk::Widget {
    let w = win();
    let step = w.state.borrow().onboarding_step.min(STEPS.len() - 1);
    let app = w.state.borrow().app.clone();
    let devices = app.a("devices");
    let cfg = api(&["config"], None);
    let root = gtk::Box::new(gtk::Orientation::Horizontal, 0);

    // steps on the left
    let side = gtk::Box::new(gtk::Orientation::Vertical, 4);
    side.set_width_request(260);
    for m in [&side] {
        m.set_margin_top(24);
        m.set_margin_bottom(24);
        m.set_margin_start(18);
        m.set_margin_end(18);
    }
    side.append(&ui::title("OpenDock einrichten", "title-3"));
    let steps = gtk::ListBox::new();
    steps.add_css_class("navigation-sidebar");
    steps.set_margin_top(12);
    for (i, (t, icon)) in STEPS.iter().enumerate() {
        let b = gtk::Box::new(gtk::Orientation::Horizontal, 10);
        b.set_margin_top(6);
        b.set_margin_bottom(6);
        b.append(&gtk::Image::from_icon_name(if i < step { "emblem-ok-symbolic" } else { icon }));
        b.append(&gtk::Label::new(Some(t)));
        let r = gtk::ListBoxRow::builder().child(&b).build();
        r.update_property(&[gtk::accessible::Property::Label(t)]);
        steps.append(&r);
        if i == step {
            steps.select_row(Some(&r));
        }
    }
    steps.connect_row_activated(|_, r| set_step(r.index() as usize));
    side.append(&steps);
    let spacer = gtk::Box::new(gtk::Orientation::Vertical, 0);
    spacer.set_vexpand(true);
    side.append(&spacer);
    let skip = gtk::Button::with_label("Einrichtung überspringen");
    skip.add_css_class("flat");
    skip.connect_clicked(|_| finish_onboarding());
    side.append(&skip);
    root.append(&side);
    root.append(&gtk::Separator::new(gtk::Orientation::Vertical));

    let main = gtk::Box::new(gtk::Orientation::Vertical, 18);
    main.set_hexpand(true);
    for m in [&main] {
        m.set_margin_top(32);
        m.set_margin_bottom(24);
        m.set_margin_start(40);
        m.set_margin_end(40);
    }
    main.append(&ui::title(STEPS[step].0, "title-1"));
    let body = gtk::Box::new(gtk::Orientation::Vertical, 12);
    body.set_vexpand(true);
    match step {
        0 => {
            body.append(&ui::label("OpenDock sichert dein iPhone oder iPad – per Kabel oder im WLAN – und bewahrt die Daten deiner Apps laufend in Versionen auf. Alles bleibt auf deinem Rechner oder NAS."));
            let l = ui::list();
            for (t, v) in [
                ("Vollständige Backups", "nach dem ersten nur noch Änderungen"),
                ("App-Daten laufend", "pro App eine neue Version nach jedem Backup"),
                ("Täglich im WLAN", "auch ohne geöffnetes Fenster (Dienst oder Docker)"),
                ("Regeln", "Fotos, Chats, Kontakte und App-Daten automatisch ablegen"),
            ] {
                l.append(&adw::ActionRow::builder().use_markup(false).title(t).subtitle(v).build());
            }
            body.append(&l);
        }
        1 => {
            body.append(&ui::label("OpenDock nutzt die freien libimobiledevice-Werkzeuge und den Systemdienst usbmuxd. Flatpak und AppImage bringen die Werkzeuge mit; usbmuxd kommt aus deiner Distribution."));
            let l = ui::list();
            for t in app.a("tools") {
                let found = t.b("found");
                let r = adw::ActionRow::builder().use_markup(false).title(t.s("name")).subtitle(if found { t.s("path") } else { "nicht gefunden".into() }).build();
                r.add_prefix(&gtk::Image::from_icon_name(if found { "emblem-ok-symbolic" } else { "dialog-error-symbolic" }));
                l.append(&r);
            }
            let usb = app.b("usb_service");
            let r = adw::ActionRow::builder().use_markup(false).title("USB-Dienst usbmuxd").subtitle(if usb { "läuft" } else { "läuft nicht" }).build();
            r.add_prefix(&gtk::Image::from_icon_name(if usb { "emblem-ok-symbolic" } else { "dialog-error-symbolic" }));
            l.append(&r);
            body.append(&l);
            if !app.a("tools_missing").is_empty() || !usb {
                body.append(&ui::dim("usbmuxd einmalig im Terminal installieren:"));
                body.append(&ui::mono("Ubuntu/Debian/Mint:  sudo apt install usbmuxd\nFedora:  sudo dnf install usbmuxd\nArch/Omarchy:  sudo pacman -S usbmuxd"));
                body.append(&ui::dim("Danach iPhone anschließen und OpenDock neu starten."));
            }
            let row = gtk::Box::new(gtk::Orientation::Horizontal, 8);
            row.append(&ui::button("Werkzeug-Ordner wählen …", || ui::choose_folder("Ordner mit den Gerätewerkzeugen", |d| {
                edit_config(|c| c["tools_dir"] = json!(d));
                win().refresh();
            })));
            row.append(&ui::button("Erneut prüfen", || win().refresh()));
            body.append(&row);
        }
        2 => {
            body.append(&ui::label("Hier legt OpenDock Backups und App-Daten-Versionen ab. Ein externes Laufwerk oder eine NAS-Freigabe ist ideal."));
            let l = ui::list();
            let r = adw::ActionRow::builder().use_markup(false).title("Ablageort").subtitle(cfg.s("backup_root")).build();
            r.add_prefix(&gtk::Image::from_icon_name("folder-symbolic"));
            let b = gtk::Button::builder().label("Auswählen …").valign(gtk::Align::Center).build();
            b.connect_clicked(|_| ui::choose_folder("Ablageort wählen", |d| {
                edit_config(|c| c["backup_root"] = json!(d));
                win().refresh();
            }));
            r.add_suffix(&b);
            l.append(&r);
            body.append(&l);
        }
        3 => {
            body.append(&ui::label("1. iPhone per USB anschließen   2. Entsperren   3. Auf dem iPhone „Vertrauen“ tippen und den Gerätecode eingeben."));
            if devices.is_empty() {
                let b = gtk::Box::new(gtk::Orientation::Horizontal, 10);
                let sp = gtk::Spinner::new();
                sp.start();
                b.append(&sp);
                b.append(&ui::dim("Warte auf ein Gerät …"));
                body.append(&b);
            } else {
                let l = ui::list();
                for d in &devices {
                    let r = adw::ActionRow::builder().use_markup(false).title(d.s("name")).subtitle(format!("{}, iOS {}", d.s("model"), d.s("ios"))).build();
                    r.add_prefix(&gtk::Image::from_icon_name("phone-symbolic"));
                    let udid = d.s("udid");
                    let b = gtk::Button::builder().label("Koppeln").valign(gtk::Align::Center).build();
                    b.connect_clicked(move |_| win().run("Koppeln", vec!["pair".into(), udid.clone()]));
                    r.add_suffix(&b);
                    l.append(&r);
                }
                body.append(&l);
            }
        }
        4 => {
            let s = &cfg["schedule"];
            let g = adw::PreferencesGroup::new();
            g.add(&switch("Täglich automatisch sichern", s.n("interval_hours") as u64 == 24, |on| edit_config(|c| c["schedule"]["interval_hours"] = json!(if on { 24 } else { 168 }))));
            g.add(&switch("Nur im WLAN (nicht per USB)", s.b("wifi_only"), |on| edit_config(|c| c["schedule"]["wifi_only"] = json!(on))));
            g.add(&switch("Nur während das iPhone lädt", s.b("require_charging"), |on| edit_config(|c| c["schedule"]["require_charging"] = json!(on))));
            let scope = adw::ComboRow::builder().title("App-Daten laufend sichern").model(&gtk::StringList::new(&["Alle Apps", "Später auswählen", "Aus"])).selected(1).build();
            let devs = devices.clone();
            scope.connect_selected_notify(move |c| {
                let i = c.selected();
                if i != 1 {
                    for d in &devs {
                        let _ = api(&["set-scope", &d.s("udid"), if i == 0 { "all" } else { "none" }], None);
                    }
                }
            });
            g.add(&scope);
            body.append(&g);
            if let Some(d) = devices.first() {
                let udid = d.s("udid");
                body.append(&ui::button("WLAN-Verbindung einschalten", move || win().run("WLAN einschalten", vec!["wifi".into(), udid.clone()])));
            }
        }
        _ => {
            let l = ui::list();
            let r = adw::ActionRow::builder().use_markup(false)
                .title(match devices.first() {
                    Some(d) => format!("{} ist eingerichtet.", d.s("name")),
                    None => "Noch kein Gerät verbunden – OpenDock erkennt es, sobald du es anschließt.".into(),
                })
                .build();
            r.add_prefix(&gtk::Image::from_icon_name(if devices.is_empty() { "dialog-information-symbolic" } else { "emblem-ok-symbolic" }));
            l.append(&r);
            body.append(&l);
            body.append(&ui::dim("Für Backups ohne geöffnetes Fenster:"));
            body.append(&ui::mono("systemctl --user enable --now opendock.service"));
            if let Some(d) = devices.first() {
                let udid = d.s("udid");
                let b = ui::button("Erstes Backup jetzt starten", move || {
                    finish_onboarding();
                    win().run("Backup", vec!["backup".into(), udid.clone()]);
                });
                b.add_css_class("suggested-action");
                body.append(&b);
            }
        }
    }
    main.append(&adw::Clamp::builder().maximum_size(760).tightening_threshold(760).child(&body).halign(gtk::Align::Start).vexpand(true).build());

    let nav = gtk::Box::new(gtk::Orientation::Horizontal, 12);
    if step > 0 {
        nav.append(&ui::button("Zurück", move || set_step(step - 1)));
    }
    let gap = gtk::Box::new(gtk::Orientation::Horizontal, 0);
    gap.set_hexpand(true);
    nav.append(&gap);
    nav.append(&ui::dim(&format!("Schritt {} von {}", step + 1, STEPS.len())));
    let next = gtk::Button::with_label(if step == STEPS.len() - 1 { "OpenDock öffnen" } else if step == 0 { "Los geht’s" } else { "Weiter" });
    next.add_css_class("suggested-action");
    next.connect_clicked(move |_| if step == STEPS.len() - 1 { finish_onboarding() } else { set_step(step + 1) });
    nav.append(&next);
    main.append(&nav);
    let scroll = gtk::ScrolledWindow::builder().child(&main).hexpand(true).hscrollbar_policy(gtk::PolicyType::Never).build();
    root.append(&scroll);
    root.upcast()
}

pub fn shortcuts() {
    let rows = [
        ("F5 / Strg+R", "Aktualisieren"),
        ("Strg+1 … 5", "Entdecken, Geräte, Datensicherungen, Regeln, Headless"),
        ("Escape", "Gerät schließen"),
        ("F1", "Tastenkürzel"),
        ("Strg+Q / Strg+W", "Beenden"),
    ];
    let l = ui::list();
    for (k, t) in rows {
        let r = adw::ActionRow::builder().use_markup(false).title(t).build();
        let kl = gtk::Label::new(Some(k));
        kl.add_css_class("dim-label");
        r.add_suffix(&kl);
        l.append(&r);
    }
    l.set_margin_top(12);
    l.set_margin_bottom(12);
    l.set_margin_start(12);
    l.set_margin_end(12);
    let view = adw::ToolbarView::new();
    view.add_top_bar(&adw::HeaderBar::new());
    view.set_content(Some(&l));
    adw::Dialog::builder().title("Tastenkürzel").content_width(460).child(&view).build().present(Some(&win().window));
}

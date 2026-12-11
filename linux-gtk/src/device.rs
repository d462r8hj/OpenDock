//! Device view: column with the device on the left; overview, data, tools and settings on the right.

use crate::core::{api, err, J};
use crate::ui;
use crate::win;
use adw::prelude::*;
use serde_json::{json, Value};

const TABS: [(&str, &str); 4] = [
    ("Übersicht", "dialog-information-symbolic"),
    ("Daten", "folder-symbolic"),
    ("Werkzeuge", "applications-utilities-symbolic"),
    ("Einstellungen", "preferences-system-symbolic"),
];

fn run(title: &str, args: &[&str], udid: &str) {
    let mut a: Vec<String> = vec![args[0].to_string(), udid.to_string()];
    a.extend(args[1..].iter().map(|s| s.to_string()));
    win().run(title, a);
}

pub fn page(d: &Value) -> gtk::Widget {
    let w = win();
    let tab = w.state.borrow().device_tab.min(TABS.len() - 1);
    let root = gtk::Box::new(gtk::Orientation::Horizontal, 0);

    let side = gtk::Box::new(gtk::Orientation::Vertical, 4);
    side.set_width_request(260);
    for m in [&side] {
        m.set_margin_top(28);
        m.set_margin_bottom(18);
        m.set_margin_start(18);
        m.set_margin_end(18);
    }
    side.append(&ui::phone_art(false));
    let name = gtk::Label::new(Some(&d.s("name")));
    name.add_css_class("title-2");
    name.set_margin_top(12);
    name.set_wrap(true);
    side.append(&name);
    let sub = gtk::Label::new(Some(&format!("{} – iOS {}", d.s("model"), d.s("ios"))));
    sub.add_css_class("dim-label");
    side.append(&sub);
    let battery = if d["battery"].is_null() { String::new() } else { format!("{} % · ", d.s("battery")) };
    let conn = gtk::Label::new(Some(&format!("{battery}{}", d.s("conn"))));
    conn.add_css_class("dim-label");
    side.append(&conn);
    let tabs = gtk::ListBox::new();
    tabs.add_css_class("navigation-sidebar");
    tabs.set_margin_top(24);
    tabs.update_property(&[gtk::accessible::Property::Label("Geräteansicht")]);
    for (i, (t, icon)) in TABS.iter().enumerate() {
        let b = gtk::Box::new(gtk::Orientation::Horizontal, 10);
        b.set_margin_top(6);
        b.set_margin_bottom(6);
        b.append(&gtk::Image::from_icon_name(icon));
        b.append(&gtk::Label::new(Some(t)));
        let r = gtk::ListBoxRow::builder().child(&b).build();
        r.update_property(&[gtk::accessible::Property::Label(t)]);
        tabs.append(&r);
        if i == tab {
            tabs.select_row(Some(&r));
        }
    }
    tabs.connect_row_activated(|_, r| {
        let w = win();
        w.state.borrow_mut().device_tab = r.index() as usize;
        w.rebuild();
    });
    side.append(&tabs);
    root.append(&side);
    root.append(&gtk::Separator::new(gtk::Orientation::Vertical));

    let body: gtk::Widget = match tab {
        0 => overview(d),
        1 => data(d),
        2 => tools(d),
        _ => settings(d),
    };
    body.set_hexpand(true);
    root.append(&body);
    root.upcast()
}

fn overview(d: &Value) -> gtk::Widget {
    let (scroll, col) = ui::page(1100);
    let row = gtk::Box::new(gtk::Orientation::Horizontal, 18);
    let left = gtk::Box::new(gtk::Orientation::Vertical, 18);
    left.set_hexpand(true);
    let g = adw::PreferencesGroup::builder().title("Gerätedaten").build();
    for (t, v) in [
        ("Status", format!("Verbindung über {}", d.s("conn"))),
        ("Telefonnummer", d.s("phone")),
        ("Letzte Datensicherung", ui::date(&d.s("last_backup"))),
        ("Modell", d.s("model")),
        ("Betriebssystem", format!("iOS {} ({})", d.s("ios"), d.s("build"))),
        ("Seriennummer", d.s("serial")),
        ("Gerätekennung (UDID)", d.s("udid")),
        ("WLAN-Adresse", d.s("wifi_mac")),
        ("App-Daten-Versionen", format!("{} ({} Apps)", d.s("app_versions"), d.s("apps_tracked"))),
        ("Letztes Ergebnis", d.s("last_result")),
    ] {
        g.add(&ui::info_row(t, &v));
    }
    left.append(&g);
    let total = d.n("total_bytes");
    let used = total - d.n("free_bytes");
    let s = adw::PreferencesGroup::builder().title("Speicherplatz").build();
    let bar = gtk::LevelBar::builder().min_value(0.0).max_value(total.max(1.0)).value(used.max(0.0)).height_request(12).build();
    bar.update_property(&[gtk::accessible::Property::Label("Belegter Speicher")]);
    let b = gtk::Box::new(gtk::Orientation::Vertical, 6);
    b.append(&bar);
    b.append(&ui::dim(&format!("{} von {:.0} GB belegt", ui::gb(used), total / 1e9)));
    s.add(&b);
    left.append(&s);
    row.append(&left);

    let udid = d.s("udid");
    let q = adw::PreferencesGroup::builder().title("Schnelle Aktionen").build();
    q.set_width_request(320);
    q.set_valign(gtk::Align::Start);
    let l = ui::list();
    let acts: [(&str, &str, &str, &[&str]); 6] = [
        ("Sichern", "document-save-symbolic", "Backup", &["backup"]),
        ("App-Daten versionieren", "document-open-recent-symbolic", "App-Daten", &["process"]),
        ("Alle Daten exportieren", "document-send-symbolic", "Regeln", &["rules"]),
        ("WLAN einschalten", "network-wireless-symbolic", "WLAN", &["wifi"]),
        ("Koppeln (USB)", "network-wired-symbolic", "Koppeln", &["pair"]),
        ("Apps verwalten", "view-app-grid-symbolic", "", &[]),
    ];
    for (t, icon, job, args) in acts {
        let u = udid.clone();
        l.append(&ui::action_row(t, "", icon, move || {
            if args.is_empty() {
                let w = win();
                w.state.borrow_mut().device_tab = 1;
                w.state.borrow_mut().data_tab = 3;
                w.rebuild();
            } else {
                run(job, args, &u);
            }
        }));
    }
    let u = udid.clone();
    l.append(&ui::action_row("Backup wiederherstellen", "Überschreibt das Gerät", "edit-undo-symbolic", move || confirm_restore(&u)));
    q.add(&l);
    row.append(&q);
    col.append(&row);
    scroll.upcast()
}

fn confirm_restore(udid: &str) {
    let d = adw::AlertDialog::new(Some("Backup wiederherstellen?"), Some("Das Gerät wird mit dem letzten Backup überschrieben und startet neu."));
    d.add_responses(&[("cancel", "Abbrechen"), ("restore", "Wiederherstellen")]);
    d.set_response_appearance("restore", adw::ResponseAppearance::Destructive);
    d.set_close_response("cancel");
    let u = udid.to_string();
    d.connect_response(Some("restore"), move |_, _| run("Wiederherstellung", &["restore"], &u));
    d.present(Some(&win().window));
}

fn tools(d: &Value) -> gtk::Widget {
    let (scroll, col) = ui::page(820);
    let udid = d.s("udid");
    let l = ui::list();
    let rows: [(&str, &str, &str, &str); 5] = [
        ("Sichern", "Alle Daten des Geräts sichern", "document-save-symbolic", "backup"),
        ("App-Daten versionieren", "Aus dem letzten Backup neue Versionen anlegen", "document-open-recent-symbolic", "process"),
        ("Alle Daten exportieren", "Regeln jetzt ausführen", "document-send-symbolic", "rules"),
        ("Koppeln", "Vertrauensstellung per USB herstellen", "network-wired-symbolic", "pair"),
        ("WLAN-Verbindung einschalten", "Für tägliche Backups ohne Kabel", "network-wireless-symbolic", "wifi"),
    ];
    for (t, sub, icon, cmd) in rows {
        let u = udid.clone();
        l.append(&ui::action_row(t, sub, icon, move || run(t, &[cmd], &u)));
    }
    let u = udid.clone();
    l.append(&ui::action_row("App installieren", "Eine .ipa-Datei auf das Gerät bringen", "list-add-symbolic", move || {
        let f = gtk::FileFilter::new();
        f.set_name(Some("iOS-App (.ipa)"));
        f.add_suffix("ipa");
        let store = gtk::gio::ListStore::new::<gtk::FileFilter>();
        store.append(&f);
        let dlg = gtk::FileDialog::builder().title("App installieren").filters(&store).build();
        let u = u.clone();
        dlg.open(Some(&win().window), gtk::gio::Cancellable::NONE, move |r| {
            if let Some(p) = r.ok().and_then(|f| f.path()) {
                run("App installieren", &["install", &p.to_string_lossy()], &u);
            }
        });
    }));
    col.append(&l);
    scroll.upcast()
}

fn edit_device(udid: &str, change: impl FnOnce(&mut Value)) {
    let mut cfg = api(&["config"], None);
    if let Some(e) = err(&cfg) {
        win().toast(&e);
        return;
    }
    if let Some(list) = cfg["devices"].as_array_mut() {
        if let Some(dev) = list.iter_mut().find(|x| x.s("udid") == udid) {
            change(dev);
        }
    }
    let r = api(&["set-config"], Some(&cfg.to_string()));
    if let Some(e) = err(&r) {
        win().toast(&e);
    }
}

fn settings(d: &Value) -> gtk::Widget {
    let (scroll, col) = ui::page(760);
    let udid = d.s("udid");
    let g = adw::PreferencesGroup::builder().title("Sicherung").build();
    let auto = adw::SwitchRow::builder().title("Automatische Backups").subtitle("täglich sichern").active(d.b("auto_backup")).build();
    let u = udid.clone();
    auto.connect_active_notify(move |s| {
        let on = s.is_active();
        edit_device(&u, |dev| dev["auto_backup"] = json!(on));
    });
    g.add(&auto);
    g.add(&ui::info_row("Backup-Verschlüsselung", if d["backup"].b("encrypted") { "aktiv" } else { "aus" }));
    let pw = adw::PasswordEntryRow::builder().title(if d.b("has_password") { "Backup-Passwort (gespeichert, neu eingeben zum Ändern)" } else { "Backup-Passwort" }).show_apply_button(true).build();
    let u = udid.clone();
    pw.connect_apply(move |e| {
        let t = e.text().to_string();
        edit_device(&u, |dev| dev["backup_password"] = json!(t));
        e.set_text("");
        win().refresh();
    });
    g.add(&pw);
    g.add(&ui::info_row("Speicherort", &win().state.borrow().app.s("backup_root")));
    col.append(&g);
    scroll.upcast()
}

// ---------------------------------------------------------------- data tabs

const DATA_TABS: [&str; 5] = ["Nachrichten", "App-Daten", "Kontakte", "Apps", "Dateisystem"];

fn data(d: &Value) -> gtk::Widget {
    let udid = d.s("udid");
    let tab = win().state.borrow().data_tab.min(DATA_TABS.len() - 1);
    let root = gtk::Box::new(gtk::Orientation::Vertical, 0);
    let stack = adw::ViewStack::new();
    let content = api(&["content", &udid], None);
    let content = if err(&content).is_some() { Value::Null } else { content };
    let apps = api(&["apps", &udid], None).as_array().cloned().unwrap_or_default();
    stack.add_titled_with_icon(&messages(&udid, &content), Some("0"), DATA_TABS[0], "mail-unread-symbolic");
    stack.add_titled_with_icon(&app_data(&udid, &apps), Some("1"), DATA_TABS[1], "document-open-recent-symbolic");
    stack.add_titled_with_icon(&contacts(&content), Some("2"), DATA_TABS[2], "avatar-default-symbolic");
    stack.add_titled_with_icon(&app_list(&udid, &apps), Some("3"), DATA_TABS[3], "view-app-grid-symbolic");
    stack.add_titled_with_icon(&filesystem(&udid, &content), Some("4"), DATA_TABS[4], "folder-symbolic");
    stack.set_visible_child_name(&tab.to_string());
    stack.connect_visible_child_name_notify(|s| {
        if let Some(n) = s.visible_child_name().and_then(|n| n.parse::<usize>().ok()) {
            win().state.borrow_mut().data_tab = n;
        }
    });
    let switcher = adw::ViewSwitcher::builder().stack(&stack).policy(adw::ViewSwitcherPolicy::Wide).margin_top(6).margin_bottom(6).build();
    root.append(&switcher);
    root.append(&gtk::Separator::new(gtk::Orientation::Horizontal));
    stack.set_vexpand(true);
    root.append(&stack);
    root.upcast()
}

fn empty(icon: &str, title: &str, text: &str) -> gtk::Widget {
    adw::StatusPage::builder().icon_name(icon).title(title).description(text).vexpand(true).build().upcast()
}

fn messages(udid: &str, content: &Value) -> gtk::Widget {
    let chats = content.a("chats");
    if chats.is_empty() {
        return empty("mail-unread-symbolic", "Keine Nachrichten", "Nachrichten erscheinen nach dem ersten Backup.");
    }
    let paned = gtk::Paned::new(gtk::Orientation::Horizontal);
    let list = gtk::ListBox::new();
    list.add_css_class("navigation-sidebar");
    for c in &chats {
        let b = gtk::Box::new(gtk::Orientation::Horizontal, 10);
        b.set_margin_top(6);
        b.set_margin_bottom(6);
        b.append(&adw::Avatar::new(36, Some(&c.s("title")), true));
        let t = gtk::Box::new(gtk::Orientation::Vertical, 2);
        let n = gtk::Label::builder().label(c.s("title")).xalign(0.0).ellipsize(gtk::pango::EllipsizeMode::End).build();
        n.add_css_class("heading");
        t.append(&n);
        t.append(&ui::dim(&format!("{} Nachrichten", c.s("count"))));
        b.append(&t);
        let r = gtk::ListBoxRow::builder().child(&b).build();
        r.set_widget_name(&c.s("id"));
        list.append(&r);
    }
    let bubbles = gtk::Box::new(gtk::Orientation::Vertical, 6);
    for m in [&bubbles] {
        m.set_margin_top(12);
        m.set_margin_bottom(12);
        m.set_margin_start(16);
        m.set_margin_end(16);
    }
    let show = {
        let bubbles = bubbles.clone();
        let udid = udid.to_string();
        move |id: &str| {
            ui::clear(&bubbles);
            let msgs = api(&["messages", &udid, id], None).as_array().cloned().unwrap_or_default();
            for m in msgs {
                let mine = m.b("from_me");
                let l = gtk::Label::builder().label(m.s("text")).wrap(true).xalign(0.0).max_width_chars(60).selectable(true).build();
                let frame = gtk::Box::new(gtk::Orientation::Vertical, 0);
                frame.append(&l);
                frame.add_css_class("card");
                if mine {
                    frame.add_css_class("accent-bubble");
                }
                l.set_margin_top(8);
                l.set_margin_bottom(8);
                l.set_margin_start(12);
                l.set_margin_end(12);
                frame.set_halign(if mine { gtk::Align::End } else { gtk::Align::Start });
                bubbles.append(&frame);
            }
        }
    };
    show(&chats[0].s("id"));
    list.select_row(list.row_at_index(0).as_ref());
    list.connect_row_activated(move |_, r| show(&r.widget_name()));
    paned.set_start_child(Some(&gtk::ScrolledWindow::builder().child(&list).width_request(300).hscrollbar_policy(gtk::PolicyType::Never).build()));
    paned.set_end_child(Some(&gtk::ScrolledWindow::builder().child(&bubbles).hexpand(true).build()));
    paned.set_resize_start_child(false);
    paned.upcast()
}

fn app_data(udid: &str, apps: &[Value]) -> gtk::Widget {
    let paned = gtk::Paned::new(gtk::Orientation::Horizontal);
    let left = gtk::Box::new(gtk::Orientation::Vertical, 6);
    left.set_width_request(340);
    let bar = gtk::Box::new(gtk::Orientation::Horizontal, 6);
    for m in [&bar] {
        m.set_margin_top(8);
        m.set_margin_start(8);
        m.set_margin_end(8);
    }
    let u = udid.to_string();
    bar.append(&ui::button("Alle Apps", move || {
        let _ = api(&["set-scope", &u, "all"], None);
        win().rebuild();
    }));
    let u = udid.to_string();
    bar.append(&ui::button("Keine", move || {
        let _ = api(&["set-scope", &u, "none"], None);
        win().rebuild();
    }));
    let u = udid.to_string();
    bar.append(&ui::button("Jetzt sichern", move || run("Backup", &["backup"], &u)));
    left.append(&bar);

    let right = gtk::Box::new(gtk::Orientation::Vertical, 8);
    for m in [&right] {
        m.set_margin_top(16);
        m.set_margin_bottom(16);
        m.set_margin_start(20);
        m.set_margin_end(20);
    }
    let show = {
        let right = right.clone();
        let udid = udid.to_string();
        move |bundle: &str| {
            ui::clear(&right);
            right.append(&ui::title(bundle, "title-3"));
            let versions = api(&["versions", &udid, bundle], None).as_array().cloned().unwrap_or_default();
            if versions.is_empty() {
                right.append(&ui::dim("Noch keine Version – sie entsteht beim nächsten Backup."));
                return;
            }
            right.append(&ui::dim("Eine Version anklicken, um ihre Dateien in einen Ordner zu holen."));
            let l = ui::list();
            for v in versions {
                let sub = format!("{} Dateien · {:.1} MB · +{} ~{} −{}", v.s("files"), v.n("total_bytes") / 1e6, v.s("added"), v.s("changed"), v.s("removed"));
                let (u, file) = (udid.clone(), v.s("file"));
                l.append(&ui::action_row(&ui::date(&v.s("created")), &sub, "document-open-recent-symbolic", move || {
                    let (u, file) = (u.clone(), file.clone());
                    ui::choose_folder("Zielordner für die App-Daten", move |dest| run("App-Daten wiederherstellen", &["export-version", &file, &dest], &u));
                }));
            }
            right.append(&l);
        }
    };
    let list = gtk::ListBox::new();
    list.add_css_class("navigation-sidebar");
    for a in apps {
        let b = gtk::Box::new(gtk::Orientation::Horizontal, 8);
        let check = gtk::CheckButton::builder().active(a.b("tracked")).tooltip_text("App-Daten laufend sichern").build();
        check.update_property(&[gtk::accessible::Property::Label(&format!("{} laufend sichern", a.s("name")))]);
        let t = gtk::Box::new(gtk::Orientation::Vertical, 0);
        t.append(&gtk::Label::builder().label(a.s("name")).xalign(0.0).ellipsize(gtk::pango::EllipsizeMode::End).build());
        let bl = ui::dim(&a.s("bundle"));
        bl.add_css_class("caption");
        t.append(&bl);
        b.append(&check);
        b.append(&t);
        b.set_margin_top(4);
        b.set_margin_bottom(4);
        let all = apps.to_vec();
        let (u, bundle) = (udid.to_string(), a.s("bundle"));
        check.connect_toggled(move |c| {
            let on = c.is_active();
            let list: Vec<String> = all.iter().filter(|x| if x.s("bundle") == bundle { on } else { x.b("tracked") }).map(|x| x.s("bundle")).collect();
            let scope = if list.is_empty() { "none".to_string() } else { list.join(",") };
            let _ = api(&["set-scope", &u, &scope], None);
        });
        let r = gtk::ListBoxRow::builder().child(&b).build();
        r.set_widget_name(&a.s("bundle"));
        list.append(&r);
    }
    let histories = api(&["histories", udid], None).as_array().cloned().unwrap_or_default();
    if let Some(h) = histories.first() {
        show(&h.s("bundle"));
    } else if let Some(a) = apps.first() {
        show(&a.s("bundle"));
    } else {
        right.append(&ui::dim("Keine Apps gefunden – sie erscheinen, sobald das Gerät verbunden und gekoppelt ist."));
    }
    list.connect_row_activated(move |_, r| show(&r.widget_name()));
    left.append(&gtk::ScrolledWindow::builder().child(&list).vexpand(true).hscrollbar_policy(gtk::PolicyType::Never).build());
    paned.set_start_child(Some(&left));
    paned.set_end_child(Some(&gtk::ScrolledWindow::builder().child(&right).hexpand(true).build()));
    paned.set_resize_start_child(false);
    paned.upcast()
}

fn contacts(content: &Value) -> gtk::Widget {
    let list = content.a("contacts");
    if list.is_empty() {
        return empty("avatar-default-symbolic", "Keine Kontakte", "Kontakte erscheinen nach dem ersten Backup.");
    }
    let (scroll, col) = ui::page(1000);
    let l = ui::list();
    for c in list {
        let full = format!("{} {}", c.s("first"), c.s("last")).trim().to_string();
        let name = if full.is_empty() { c.s("org") } else { full };
        let phones: Vec<String> = c.a("phones").iter().filter_map(|p| p.as_str().map(String::from)).collect();
        let mails: Vec<String> = c.a("emails").iter().filter_map(|p| p.as_str().map(String::from)).collect();
        let r = adw::ActionRow::builder().use_markup(false).title(&name).subtitle([phones.join(", "), mails.join(", ")].iter().filter(|s| !s.is_empty()).cloned().collect::<Vec<_>>().join("  ·  ")).build();
        r.add_prefix(&adw::Avatar::new(32, Some(&name), true));
        l.append(&r);
    }
    col.append(&l);
    scroll.upcast()
}

fn app_list(udid: &str, apps: &[Value]) -> gtk::Widget {
    if apps.is_empty() {
        return empty("view-app-grid-symbolic", "Keine Apps", "Die Liste erscheint, sobald das Gerät verbunden und gekoppelt ist.");
    }
    let (scroll, col) = ui::page(1000);
    let l = ui::list();
    for a in apps {
        let r = adw::ActionRow::builder().use_markup(false).title(a.s("name")).subtitle(format!("Version {} · {:.0} MB Daten", a.s("version"), a.n("data_bytes") / 1e6)).build();
        let (u, bundle, name) = (udid.to_string(), a.s("bundle"), a.s("name"));
        let b = gtk::Button::builder().label("Entfernen").valign(gtk::Align::Center).build();
        b.connect_clicked(move |_| {
            let d = adw::AlertDialog::new(Some(&format!("„{name}“ entfernen?")), Some("Die App und ihre Daten werden vom Gerät gelöscht."));
            d.add_responses(&[("cancel", "Abbrechen"), ("remove", "Entfernen")]);
            d.set_response_appearance("remove", adw::ResponseAppearance::Destructive);
            d.set_close_response("cancel");
            let (u, bundle) = (u.clone(), bundle.clone());
            d.connect_response(Some("remove"), move |_, _| run("App entfernen", &["uninstall", &bundle], &u));
            d.present(Some(&win().window));
        });
        r.add_suffix(&b);
        l.append(&r);
    }
    col.append(&l);
    scroll.upcast()
}

fn filesystem(udid: &str, content: &Value) -> gtk::Widget {
    let domains = content.a("domains");
    if domains.is_empty() {
        return empty("folder-symbolic", "Kein Backup", "Die Bereiche des Dateisystems erscheinen nach dem ersten Backup.");
    }
    let (scroll, col) = ui::page(1000);
    col.append(&ui::dim("Einen Bereich anklicken, um ihn in einen Ordner zu exportieren."));
    let l = ui::list();
    for dm in domains {
        let (u, name) = (udid.to_string(), dm.s("name"));
        l.append(&ui::action_row(&dm.s("name"), &format!("{} Dateien", dm.s("count")), "folder-symbolic", move || {
            let (u, name) = (u.clone(), name.clone());
            ui::choose_folder("Bereich exportieren nach …", move |dest| run("Bereich exportieren", &["export-domain", &name, &dest], &u));
        }));
    }
    col.append(&l);
    scroll.upcast()
}

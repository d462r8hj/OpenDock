//! OpenDock – Linux-Oberfläche mit GTK 4 / libadwaita. GPL-3.0-or-later.
//!
//! Spricht mit dem Kern über `opendock api …` und `opendock job …` (wie die Qt-Oberfläche).
//! opendock-gtk [--screenshot bild.png]; OPENDOCK_PAGE wählt die Startseite
//! (discover, devices, backups, automation, headless, onboarding, overview, messages, appdata, tools, settings).

mod core;
mod device;
mod pages;
mod ui;

use crate::core::{api, err, job, JobEvent, J};
use adw::prelude::*;
use serde_json::Value;
use std::cell::{Cell, OnceCell, RefCell};
use std::rc::Rc;

#[derive(Clone, Copy, PartialEq)]
pub enum Section {
    Discover,
    Devices,
    Backups,
    Automation,
    Headless,
}

pub struct State {
    pub app: Value,
    pub section: Section,
    /// UDID of the open device
    pub device: Option<String>,
    pub device_tab: usize,
    pub data_tab: usize,
    pub onboarding: bool,
    pub onboarding_step: usize,
    pub running: bool,
}

pub struct Win {
    pub window: adw::ApplicationWindow,
    pub state: RefCell<State>,
    sidebar: gtk::ListBox,
    content: gtk::Box,
    title: adw::WindowTitle,
    banner: adw::Banner,
    status: gtk::Box,
    spinner: gtk::Spinner,
    status_label: gtk::Label,
    progress: gtk::ProgressBar,
    status_line: gtk::Label,
    back: gtk::Button,
    backup_button: gtk::Button,
    filling: Cell<bool>,
}

thread_local! {
    static WIN: OnceCell<Rc<Win>> = const { OnceCell::new() };
}

pub fn win() -> Rc<Win> {
    WIN.with(|w| w.get().expect("window exists").clone())
}

impl Win {
    pub fn devices(&self) -> Vec<Value> {
        self.state.borrow().app.a("devices")
    }

    pub fn open_device(&self) -> Option<Value> {
        let st = self.state.borrow();
        let udid = st.device.clone()?;
        st.app.a("devices").into_iter().find(|d| d.s("udid") == udid)
    }

    /// Read the state from the core and rebuild the window.
    pub fn refresh(&self) {
        let s = api(&["state"], None);
        if let Some(e) = err(&s) {
            self.show_result(&e);
        } else {
            let mut st = self.state.borrow_mut();
            st.app = s;
            if let Some(u) = st.device.clone() {
                if !st.app.a("devices").iter().any(|d| d.s("udid") == u) {
                    st.device = None;
                }
            }
        }
        self.rebuild();
    }

    pub fn rebuild(&self) {
        self.fill_sidebar();
        ui::clear(&self.content);
        let (onboarding, section, device) = {
            let st = self.state.borrow();
            (st.onboarding, st.section, st.device.clone())
        };
        let page: gtk::Widget = if onboarding {
            pages::onboarding()
        } else if let Some(d) = self.open_device().filter(|_| device.is_some()) {
            device::page(&d)
        } else {
            match section {
                Section::Discover => pages::discover(),
                Section::Devices => pages::grid(false),
                Section::Backups => pages::grid(true),
                Section::Automation => pages::automation(),
                Section::Headless => pages::headless(),
            }
        };
        page.set_vexpand(true);
        self.content.append(&page);
        let title = if onboarding {
            "Einrichtung".to_string()
        } else if let Some(d) = self.open_device() {
            d.s("name")
        } else {
            match section {
                Section::Discover => "Entdecken",
                Section::Devices => "Geräte",
                Section::Backups => "Datensicherungen",
                Section::Automation => "Regeln & Zeitplan",
                Section::Headless => "Headless & Docker",
            }
            .to_string()
        };
        self.title.set_title(&title);
        self.back.set_visible(self.open_device().is_some() && !onboarding);
        let st = self.state.borrow();
        self.backup_button.set_sensitive(!st.app.a("devices").is_empty() && !st.running);
        // hint banner as in the Qt front end
        let missing = !st.app.a("tools_missing").is_empty();
        let usb_off = st.app["usb_service"] == Value::Bool(false);
        let none = st.app.get("devices").is_some() && st.app.a("devices").is_empty();
        if !onboarding && (missing || usb_off || none) {
            self.banner.set_title(if missing {
                "Die Gerätewerkzeuge fehlen. Das Paket bringt sie mit (Flatpak/AUR); sonst libimobiledevice, usbmuxd und ideviceinstaller installieren."
            } else if usb_off {
                "Der USB-Dienst usbmuxd läuft nicht – bitte über die Einrichtung prüfen."
            } else {
                "Kein Gerät verbunden. iPhone per USB anschließen, entsperren und „Vertrauen“ tippen."
            });
            self.banner.set_revealed(true);
        } else {
            self.banner.set_revealed(false);
        }
    }

    fn fill_sidebar(&self) {
        self.filling.set(true);
        ui::clear_list(&self.sidebar);
        let st = self.state.borrow();
        let devices = st.app.a("devices").len();
        let backups = st.app.a("backups").len();
        let rows: [(&str, &str, Option<usize>, Section); 5] = [
            ("Entdecken", "starred-symbolic", None, Section::Discover),
            ("Geräte", "phone-symbolic", Some(devices), Section::Devices),
            ("Datensicherungen", "drive-harddisk-symbolic", Some(backups), Section::Backups),
            ("Regeln & Zeitplan", "preferences-system-symbolic", None, Section::Automation),
            ("Headless & Docker", "network-server-symbolic", None, Section::Headless),
        ];
        let mut pick = None;
        for (i, (label, icon, count, section)) in rows.iter().enumerate() {
            if i == 3 {
                let h = gtk::Label::builder().label("Automatik").xalign(0.0).margin_top(12).margin_start(8).build();
                h.add_css_class("heading");
                h.add_css_class("dim-label");
                self.sidebar.append(&gtk::ListBoxRow::builder().child(&h).selectable(false).activatable(false).build());
            }
            let b = gtk::Box::new(gtk::Orientation::Horizontal, 10);
            b.set_margin_top(6);
            b.set_margin_bottom(6);
            b.append(&gtk::Image::from_icon_name(icon));
            b.append(&gtk::Label::builder().label(*label).xalign(0.0).hexpand(true).build());
            if let Some(n) = count {
                let c = gtk::Label::new(Some(&n.to_string()));
                c.add_css_class("dim-label");
                b.append(&c);
            }
            let row = gtk::ListBoxRow::builder().child(&b).build();
            row.set_widget_name(&format!("{i}"));
            row.update_property(&[gtk::accessible::Property::Label(label)]);
            if !st.onboarding && st.device.is_none() && st.section == *section {
                pick = Some(row.clone());
            }
            self.sidebar.append(&row);
        }
        // connected devices under their own heading
        if devices > 0 {
            let h = gtk::Label::builder().label("Verbunden").xalign(0.0).margin_top(12).margin_start(8).build();
            h.add_css_class("heading");
            h.add_css_class("dim-label");
            self.sidebar.append(&gtk::ListBoxRow::builder().child(&h).selectable(false).activatable(false).build());
            for d in st.app.a("devices") {
                let b = gtk::Box::new(gtk::Orientation::Horizontal, 10);
                b.set_margin_top(6);
                b.set_margin_bottom(6);
                b.append(&gtk::Image::from_icon_name("phone-symbolic"));
                b.append(&gtk::Label::builder().label(d.s("name")).xalign(0.0).hexpand(true).ellipsize(gtk::pango::EllipsizeMode::End).build());
                let row = gtk::ListBoxRow::builder().child(&b).build();
                row.set_widget_name(&format!("dev:{}", d.s("udid")));
                if st.device.as_deref() == Some(d.s("udid").as_str()) {
                    pick = Some(row.clone());
                }
                self.sidebar.append(&row);
            }
        }
        match pick {
            Some(r) => self.sidebar.select_row(Some(&r)),
            None => self.sidebar.unselect_all(),
        }
        self.filling.set(false);
    }

    pub fn show_section(&self, s: Section) {
        {
            let mut st = self.state.borrow_mut();
            st.section = s;
            st.device = None;
            st.onboarding = false;
        }
        self.rebuild();
    }

    pub fn open(&self, udid: &str) {
        {
            let mut st = self.state.borrow_mut();
            st.device = Some(udid.to_string());
            st.device_tab = 0;
        }
        self.rebuild();
    }

    pub fn show_result(&self, text: &str) {
        self.status.set_visible(true);
        self.spinner.set_visible(false);
        self.progress.set_visible(false);
        self.status_line.set_visible(false);
        self.status_label.set_label(text);
    }

    /// Start a long task (backup, export …) and show its progress at the bottom.
    pub fn run(&self, title: &str, args: Vec<String>) {
        if self.state.borrow().running {
            self.toast("Es läuft schon eine Aufgabe.");
            return;
        }
        self.state.borrow_mut().running = true;
        self.backup_button.set_sensitive(false);
        self.status.set_visible(true);
        self.spinner.set_visible(true);
        self.spinner.set_spinning(true);
        self.status_label.set_label(title);
        self.progress.set_visible(false);
        self.status_line.set_visible(true);
        self.status_line.set_label("");
        let rx = job(args);
        let title = title.to_string();
        gtk::glib::timeout_add_local(std::time::Duration::from_millis(100), move || {
            let w = win();
            while let Ok(ev) = rx.try_recv() {
                match ev {
                    JobEvent::Progress(p, line) => {
                        w.progress.set_visible(p >= 0.0);
                        if p >= 0.0 {
                            w.progress.set_fraction(p.clamp(0.0, 1.0));
                        }
                        w.status_line.set_label(&line);
                    }
                    JobEvent::Done(ok, msg) => {
                        w.state.borrow_mut().running = false;
                        w.spinner.set_spinning(false);
                        w.show_result(&format!("{} {title}: {msg}", if ok { "✔" } else { "✖" }));
                        w.refresh();
                        return gtk::glib::ControlFlow::Break;
                    }
                }
            }
            gtk::glib::ControlFlow::Continue
        });
    }

    pub fn toast(&self, text: &str) {
        self.show_result(text);
    }
}

fn load_css() {
    let provider = gtk::CssProvider::new();
    let pick = |p: &gtk::CssProvider| {
        let sm = adw::StyleManager::default();
        p.load_from_string(match (sm.is_dark(), sm.is_high_contrast()) {
            (false, false) => include_str!("../data/style.css"),
            (true, false) => include_str!("../data/style-dark.css"),
            (false, true) => include_str!("../data/style-hc.css"),
            (true, true) => include_str!("../data/style-hc-dark.css"),
        });
    };
    pick(&provider);
    let extra = gtk::CssProvider::new();
    extra.load_from_string(".accent-bubble { background: @accent_bg_color; color: @accent_fg_color; }");
    if let Some(d) = gtk::gdk::Display::default() {
        gtk::style_context_add_provider_for_display(&d, &extra, gtk::STYLE_PROVIDER_PRIORITY_APPLICATION + 1);
        gtk::style_context_add_provider_for_display(&d, &provider, gtk::STYLE_PROVIDER_PRIORITY_APPLICATION);
    }
    let sm = adw::StyleManager::default();
    let p2 = provider.clone();
    sm.connect_dark_notify(move |_| pick(&p2));
    sm.connect_high_contrast_notify(move |_| pick(&provider));
}

fn build(app: &adw::Application, shot: Option<String>) {
    load_css();
    let window = adw::ApplicationWindow::builder().application(app).title("OpenDock").default_width(1440).default_height(900).width_request(900).height_request(600).build();
    let title = adw::WindowTitle::new("OpenDock", "");
    let sidebar = gtk::ListBox::new();
    sidebar.add_css_class("navigation-sidebar");
    sidebar.update_property(&[gtk::accessible::Property::Label("Bereiche")]);

    let side_view = adw::ToolbarView::new();
    let side_header = adw::HeaderBar::new();
    side_header.set_title_widget(Some(&adw::WindowTitle::new("OpenDock", "")));
    side_view.add_top_bar(&side_header);
    side_view.set_content(Some(&gtk::ScrolledWindow::builder().child(&sidebar).hscrollbar_policy(gtk::PolicyType::Never).build()));

    let header = adw::HeaderBar::new();
    header.set_title_widget(Some(&title));
    let back = gtk::Button::builder().icon_name("go-previous-symbolic").tooltip_text("Schließen").build();
    back.connect_clicked(|_| {
        let w = win();
        w.state.borrow_mut().device = None;
        w.rebuild();
    });
    header.pack_start(&back);
    let backup_button = gtk::Button::builder().label("Jetzt sichern").tooltip_text("Backup des Geräts starten").build();
    backup_button.add_css_class("suggested-action");
    backup_button.connect_clicked(|_| {
        let w = win();
        let d = w.open_device().or_else(|| w.devices().into_iter().next());
        if let Some(d) = d {
            w.run("Backup", vec!["backup".into(), d.s("udid")]);
        }
    });
    let refresh = gtk::Button::builder().icon_name("view-refresh-symbolic").tooltip_text("Aktualisieren (F5)").action_name("win.refresh").build();
    let menu = gtk::gio::Menu::new();
    menu.append(Some("Einrichtung öffnen"), Some("win.onboarding"));
    menu.append(Some("Tastenkürzel"), Some("win.shortcuts"));
    menu.append(Some("Über OpenDock"), Some("win.about"));
    let menu_button = gtk::MenuButton::builder().icon_name("open-menu-symbolic").menu_model(&menu).tooltip_text("Hauptmenü").primary(true).build();
    header.pack_end(&menu_button);
    header.pack_end(&refresh);
    header.pack_end(&backup_button);

    let content = gtk::Box::new(gtk::Orientation::Vertical, 0);
    let banner = adw::Banner::builder().button_label("Einrichtung öffnen").build();
    banner.connect_button_clicked(|_| {
        let _ = WidgetExt::activate_action(&win().window, "win.onboarding", None);
    });
    let status = gtk::Box::new(gtk::Orientation::Horizontal, 10);
    status.set_margin_top(6);
    status.set_margin_bottom(6);
    status.set_margin_start(12);
    status.set_margin_end(12);
    status.set_visible(false);
    let spinner = gtk::Spinner::new();
    let status_label = gtk::Label::builder().xalign(0.0).ellipsize(gtk::pango::EllipsizeMode::End).build();
    let progress = gtk::ProgressBar::builder().width_request(220).valign(gtk::Align::Center).build();
    let status_line = gtk::Label::builder().xalign(0.0).hexpand(true).ellipsize(gtk::pango::EllipsizeMode::End).build();
    status_line.add_css_class("dim-label");
    status.append(&spinner);
    status.append(&status_label);
    status.append(&progress);
    status.append(&status_line);
    status.update_property(&[gtk::accessible::Property::Label("Aufgabe")]);

    let main = gtk::Box::new(gtk::Orientation::Vertical, 0);
    main.append(&banner);
    main.append(&content);
    main.append(&gtk::Separator::new(gtk::Orientation::Horizontal));
    main.append(&status);
    let content_view = adw::ToolbarView::new();
    content_view.add_top_bar(&header);
    content_view.set_content(Some(&main));

    let split = adw::NavigationSplitView::new();
    split.set_sidebar(Some(&adw::NavigationPage::new(&side_view, "OpenDock")));
    split.set_content(Some(&adw::NavigationPage::new(&content_view, "Inhalt")));
    split.set_min_sidebar_width(220.0);
    split.set_max_sidebar_width(280.0);
    window.set_content(Some(&split));

    let start = std::env::var("OPENDOCK_PAGE").unwrap_or_default();
    let section = match start.as_str() {
        "discover" => Section::Discover,
        "backups" => Section::Backups,
        "automation" => Section::Automation,
        "headless" => Section::Headless,
        _ => Section::Devices,
    };
    let device_tab = match start.as_str() {
        "messages" | "appdata" | "data2" | "data3" | "data4" => 1,
        "tools" => 2,
        "settings" => 3,
        _ => 0,
    };
    let w = Rc::new(Win {
        window: window.clone(),
        state: RefCell::new(State { app: Value::Null, section, device: None, device_tab, data_tab: match start.as_str() { "appdata" => 1, "data2" => 2, "data3" => 3, "data4" => 4, _ => 0 }, onboarding: start == "onboarding", onboarding_step: 0, running: false }),
        sidebar: sidebar.clone(),
        content,
        title,
        banner,
        status,
        spinner,
        status_label,
        progress,
        status_line,
        back,
        backup_button,
        filling: Cell::new(false),
    });
    WIN.with(|c| {
        let _ = c.set(w.clone());
    });
    sidebar.connect_row_activated(|_, row| {
        let w = win();
        if w.filling.get() {
            return;
        }
        let key = row.widget_name().to_string();
        if let Some(u) = key.strip_prefix("dev:") {
            if w.state.borrow().device.as_deref() != Some(u) {
                let u = u.to_string();
                gtk::glib::idle_add_local_once(move || win().open(&u));
            }
            return;
        }
        let s = match key.as_str() {
            "0" => Section::Discover,
            "1" => Section::Devices,
            "2" => Section::Backups,
            "3" => Section::Automation,
            _ => Section::Headless,
        };
        let same = {
            let st = w.state.borrow();
            st.section == s && st.device.is_none() && !st.onboarding
        };
        if !same {
            gtk::glib::idle_add_local_once(move || win().show_section(s));
        }
    });
    actions(&window);

    // first start: onboarding; one device: open it directly (as the Qt front end does)
    let s = api(&["state"], None);
    {
        let mut st = w.state.borrow_mut();
        if err(&s).is_none() {
            if !s.b("onboarding_done") {
                st.onboarding = true;
            }
            let devs = s.a("devices");
            if devs.len() == 1 && ["", "overview", "messages", "appdata", "tools", "settings", "data2", "data3", "data4"].contains(&start.as_str()) {
                st.device = Some(devs[0].s("udid"));
            }
        }
        st.app = s.clone();
    }
    if let Some(e) = err(&s) {
        w.show_result(&e);
    }
    w.rebuild();
    // notice devices being plugged in or out
    gtk::glib::timeout_add_seconds_local(5, || {
        let w = win();
        if !w.state.borrow().running {
            let before: Vec<String> = w.devices().iter().map(|d| d.s("udid")).collect();
            let now = api(&["state"], None);
            if err(&now).is_none() {
                let after: Vec<String> = now.a("devices").iter().map(|d| d.s("udid")).collect();
                if before != after {
                    w.refresh();
                }
            }
        }
        gtk::glib::ControlFlow::Continue
    });

    if let Some(path) = shot {
        gtk::glib::timeout_add_local_once(std::time::Duration::from_millis(1800), move || {
            let w = win();
            let target: gtk::Widget = match w.window.visible_dialog() {
                Some(d) => d.child().unwrap_or_else(|| d.upcast()),
                None => w.window.clone().upcast(),
            };
            match ui::widget_png(&target, &path) {
                Ok(()) => println!("wrote {path}"),
                Err(e) => eprintln!("screenshot failed: {e}"),
            }
            w.window.application().unwrap().quit();
        });
    }
    window.present();
}

type Handler = Box<dyn Fn()>;

fn actions(window: &adw::ApplicationWindow) {
    let app = window.application().unwrap();
    let add = |name: &str, accels: &[&str], f: Handler| {
        let a = gtk::gio::SimpleAction::new(name, None);
        a.connect_activate(move |_, _| f());
        window.add_action(&a);
        if !accels.is_empty() {
            app.set_accels_for_action(&format!("win.{name}"), accels);
        }
    };
    add("refresh", &["F5", "<Control>r"], Box::new(|| win().refresh()));
    add("onboarding", &[], Box::new(|| {
        let w = win();
        let _ = api(&["reset-onboarding"], None);
        {
            let mut st = w.state.borrow_mut();
            st.onboarding = true;
            st.onboarding_step = 0;
        }
        w.rebuild();
    }));
    add("close-device", &["Escape"], Box::new(|| {
        let w = win();
        let open = w.state.borrow().device.is_some();
        if open {
            w.state.borrow_mut().device = None;
            w.rebuild();
        }
    }));
    add("quit", &["<Control>q", "<Control>w"], Box::new(|| win().window.close()));
    add("shortcuts", &["F1", "<Control>question"], Box::new(pages::shortcuts));
    add("about", &[], Box::new(|| {
        let a = adw::AboutDialog::builder()
            .application_name("OpenDock")
            .application_icon("org.opendock.OpenDock")
            .version(env!("CARGO_PKG_VERSION"))
            .comments("Freie Geräteverwaltung und Backups für iPhone und iPad")
            .license_type(gtk::License::Gpl30)
            .website("https://github.com/d462r8hj/OpenDock")
            .build();
        a.present(Some(&win().window));
    }));
    // Ctrl+1…5: areas
    for (i, s) in [Section::Discover, Section::Devices, Section::Backups, Section::Automation, Section::Headless].into_iter().enumerate() {
        add(&format!("section-{}", i + 1), &[&format!("<Control>{}", i + 1)], Box::new(move || win().show_section(s)));
    }
}

fn main() -> gtk::glib::ExitCode {
    let mut shot = None;
    let mut args = std::env::args().skip(1);
    while let Some(a) = args.next() {
        if a == "--screenshot" {
            shot = args.next();
        }
    }
    let app = adw::Application::builder().application_id("org.opendock.OpenDock").flags(gtk::gio::ApplicationFlags::NON_UNIQUE).build();
    app.connect_activate(move |app| build(app, shot.clone()));
    app.run_with_args::<&str>(&[])
}

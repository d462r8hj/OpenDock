//! Small building blocks shared by the pages.

use adw::prelude::*;
use std::f64::consts::PI;

pub fn clear(b: &gtk::Box) {
    while let Some(c) = b.first_child() {
        b.remove(&c);
    }
}

pub fn clear_list(l: &gtk::ListBox) {
    while let Some(c) = l.first_child() {
        l.remove(&c);
    }
}

/// A scrolling page with a centred column of the given maximum width.
pub fn page(max_width: i32) -> (gtk::ScrolledWindow, gtk::Box) {
    let column = gtk::Box::new(gtk::Orientation::Vertical, 18);
    column.set_margin_top(24);
    column.set_margin_bottom(24);
    column.set_margin_start(24);
    column.set_margin_end(24);
    let clamp = adw::Clamp::builder().maximum_size(max_width).tightening_threshold(max_width).child(&column).build();
    let scroll = gtk::ScrolledWindow::builder().child(&clamp).hscrollbar_policy(gtk::PolicyType::Never).vexpand(true).build();
    (scroll, column)
}

pub fn label(text: &str) -> gtk::Label {
    gtk::Label::builder().label(text).xalign(0.0).wrap(true).build()
}

pub fn dim(text: &str) -> gtk::Label {
    let l = label(text);
    l.add_css_class("dim-label");
    l
}

pub fn title(text: &str, class: &str) -> gtk::Label {
    let l = gtk::Label::builder().label(text).xalign(0.0).wrap(true).build();
    l.add_css_class(class);
    l
}

pub fn mono(text: &str) -> gtk::Box {
    let l = gtk::Label::builder().label(text).xalign(0.0).selectable(true).wrap(true).margin_top(10).margin_bottom(10).margin_start(14).margin_end(14).build();
    l.add_css_class("monospace");
    let b = gtk::Box::new(gtk::Orientation::Vertical, 0);
    b.add_css_class("card");
    b.append(&l);
    b
}

pub fn button(text: &str, f: impl Fn() + 'static) -> gtk::Button {
    let b = gtk::Button::with_label(text);
    b.set_halign(gtk::Align::Start);
    b.connect_clicked(move |_| f());
    b
}

/// A clickable card row with icon, title and subtitle.
pub fn action_row(title: &str, subtitle: &str, icon: &str, f: impl Fn() + 'static) -> adw::ActionRow {
    let r = adw::ActionRow::builder().use_markup(false).activatable(true).build();
    r.set_title(title);
    r.set_subtitle(subtitle);
    r.add_prefix(&gtk::Image::from_icon_name(icon));
    r.add_suffix(&gtk::Image::from_icon_name("go-next-symbolic"));
    r.connect_activated(move |_| f());
    r
}

/// Info row with a bold value (read-only).
pub fn info_row(title: &str, value: &str) -> adw::ActionRow {
    let r = adw::ActionRow::builder().use_markup(false).title(title).build();
    let v = gtk::Label::builder().label(if value.is_empty() { "–" } else { value }).selectable(true).ellipsize(gtk::pango::EllipsizeMode::Middle).build();
    v.add_css_class("heading");
    r.add_suffix(&v);
    r
}

pub fn list() -> gtk::ListBox {
    let l = gtk::ListBox::new();
    l.add_css_class("boxed-list");
    l.set_selection_mode(gtk::SelectionMode::None);
    l
}

/// Ask for a folder, then call `then` with its path.
pub fn choose_folder(title: &str, then: impl Fn(String) + 'static) {
    let d = gtk::FileDialog::builder().title(title).modal(true).build();
    d.select_folder(Some(&crate::win().window), gtk::gio::Cancellable::NONE, move |r| {
        if let Some(p) = r.ok().and_then(|f| f.path()) {
            then(p.to_string_lossy().to_string());
        }
    });
}

/// Schematic phone (own drawing, as in the other front ends).
pub fn phone_art(dashed: bool) -> gtk::DrawingArea {
    let a = gtk::DrawingArea::builder().content_width(110).content_height(224).halign(gtk::Align::Center).build();
    a.set_draw_func(move |_, cr, w, h| {
        let (w, h) = (w as f64, h as f64);
        let rr = |x: f64, y: f64, w: f64, h: f64, r: f64| {
            cr.new_sub_path();
            cr.arc(x + w - r, y + r, r, -PI / 2.0, 0.0);
            cr.arc(x + w - r, y + h - r, r, 0.0, PI / 2.0);
            cr.arc(x + r, y + h - r, r, PI / 2.0, PI);
            cr.arc(x + r, y + r, r, PI, 1.5 * PI);
            cr.close_path();
        };
        if dashed {
            cr.set_source_rgb(0.54, 0.59, 0.66);
            cr.set_line_width(1.5);
            cr.set_dash(&[6.0, 4.0], 0.0);
            rr(1.0, 1.0, w - 2.0, h - 2.0, 24.0);
            let _ = cr.stroke();
            cr.set_dash(&[], 0.0);
        }
        let m = if dashed { 7.0 } else { 0.0 };
        cr.set_source_rgb(0.12, 0.12, 0.13);
        rr(m, m, w - 2.0 * m, h - 2.0 * m, 22.0);
        let _ = cr.fill();
        let (sx, sy, sw, sh) = (m + 5.0, m + 5.0, w - 2.0 * m - 10.0, h - 2.0 * m - 10.0);
        let g = gtk::cairo::LinearGradient::new(0.0, sy, 0.0, sy + sh);
        g.add_color_stop_rgb(0.0, 0.35, 0.55, 0.85);
        g.add_color_stop_rgb(0.45, 0.95, 0.62, 0.32);
        g.add_color_stop_rgb(0.6, 0.23, 0.2, 0.22);
        g.add_color_stop_rgb(1.0, 0.55, 0.45, 0.28);
        let _ = cr.set_source(&g);
        rr(sx, sy, sw, sh, 18.0);
        let _ = cr.fill();
        cr.set_source_rgb(0.0, 0.0, 0.0);
        rr(w / 2.0 - 17.0, sy + 3.0, 34.0, 9.0, 4.5);
        let _ = cr.fill();
        cr.set_source_rgb(1.0, 1.0, 1.0);
        let layout = pangocairo_layout(cr, "9:41", 24.0);
        let (_, ext) = layout.pixel_extents();
        cr.move_to(w / 2.0 - ext.width() as f64 / 2.0, sy + 20.0);
        pangocairo::functions::show_layout(cr, &layout);
    });
    a.set_accessible_role(gtk::AccessibleRole::Img);
    a.update_property(&[gtk::accessible::Property::Label("Gerät")]);
    a
}

fn pangocairo_layout(cr: &gtk::cairo::Context, text: &str, size: f64) -> gtk::pango::Layout {
    let layout = pangocairo::functions::create_layout(cr);
    let mut fd = gtk::pango::FontDescription::from_string("Sans");
    fd.set_absolute_size(size * gtk::pango::SCALE as f64);
    layout.set_font_description(Some(&fd));
    layout.set_text(text);
    layout
}

/// Draw a widget into a PNG file (screenshot test mode).
pub fn widget_png(widget: &gtk::Widget, path: &str) -> Result<(), String> {
    let paintable = gtk::WidgetPaintable::new(Some(widget));
    let (w, h) = (widget.width() as f64, widget.height() as f64);
    if w < 1.0 || h < 1.0 {
        return Err("nothing to draw".into());
    }
    let snap = gtk::Snapshot::new();
    paintable.snapshot(&snap, w, h);
    let node = snap.to_node().ok_or("nothing rendered")?;
    let renderer = widget.native().and_then(|n| n.renderer()).ok_or("no renderer")?;
    renderer.render_texture(&node, None).save_to_png(path).map_err(|e| e.to_string())
}

pub fn gb(bytes: f64) -> String {
    format!("{:.1} GB", bytes / 1e9)
}

pub fn date(s: &str) -> String {
    if s.is_empty() {
        "–".into()
    } else {
        s.replace('T', " ").chars().take(16).collect()
    }
}

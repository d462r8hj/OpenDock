// Farben und Bausteine im Stil eines dunklen macOS-Geräteverwaltungsprogramms.
import SwiftUI

enum Palette {
    static let window = Color(red: 0.106, green: 0.129, blue: 0.161)      // Hintergrund
    static let sidebar = Color(red: 0.118, green: 0.141, blue: 0.173)     // Gerätespalte
    static let card = Color(red: 0.165, green: 0.196, blue: 0.235)        // Karten
    static let cardHover = Color(red: 0.196, green: 0.231, blue: 0.275)
    static let selection = Color(red: 0.208, green: 0.247, blue: 0.298)
    static let text = Color(white: 0.93)
    static let secondary = Color(red: 0.55, green: 0.60, blue: 0.67)
    static let section = Color(red: 0.55, green: 0.62, blue: 0.71)
    static let line = Color.white.opacity(0.07)
    static let accent = Color(red: 0.16, green: 0.52, blue: 1.0)
}

struct SectionLabel: View {
    var text: String
    var trailing: String? = nil
    var action: (() -> Void)? = nil
    var body: some View {
        HStack {
            Text(text.uppercased()).font(.system(size: 12, weight: .medium)).foregroundStyle(Palette.section)
            Spacer()
            if let trailing {
                Button(trailing) { action?() }.buttonStyle(.plain).foregroundStyle(Palette.accent).font(.system(size: 13))
            }
        }
    }
}

struct Card<Content: View>: View {
    var padding: CGFloat = 18
    @ViewBuilder var content: Content
    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 6).fill(Palette.card))
    }
}

/// Breite Aktionskarte mit Symbol, Titel und Beschreibung (Entdecken, Werkzeuge).
struct ActionCard: View {
    var symbol: String
    var color: Color
    var title: String
    var subtitle: String
    var action: () -> Void
    @State private var hover = false
    var body: some View {
        Button(action: action) {
            HStack(spacing: 16) {
                Image(systemName: symbol)
                    .font(.system(size: 24, weight: .regular))
                    .foregroundStyle(color)
                    .frame(width: 34)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.system(size: 15, weight: .semibold)).foregroundStyle(Palette.text)
                    Text(subtitle).font(.system(size: 12.5)).foregroundStyle(Palette.secondary).lineLimit(2)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 18)
            .frame(maxWidth: .infinity, minHeight: 70, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 5).fill(hover ? Palette.cardHover : Palette.card))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
    }
}

/// Symbol-Kachel der Datenleiste (Fotos, Nachrichten, …).
struct IconTile: View {
    var symbol: String
    var color: Color
    var title: String
    var selected = false
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                RoundedRectangle(cornerRadius: 12)
                    .fill(selected ? Palette.selection : Palette.card)
                    .frame(width: 54, height: 54)
                    .overlay(Image(systemName: symbol).font(.system(size: 24)).foregroundStyle(color))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(selected ? Palette.accent : .clear, lineWidth: 1.5))
                Text(title).font(.system(size: 12, weight: .medium)).foregroundStyle(Palette.text).lineLimit(1)
            }
            .frame(width: 78)
        }
        .buttonStyle(.plain)
    }
}

/// Eigene, schematische Gerätedarstellung (keine Herstellergrafik).
struct PhoneArt: View {
    var width: CGFloat = 92
    var dashed = false
    var body: some View {
        let h = width * 2.05
        ZStack {
            RoundedRectangle(cornerRadius: width * 0.2)
                .fill(Color(white: 0.12))
                .overlay(RoundedRectangle(cornerRadius: width * 0.2).stroke(Color(white: 0.45), lineWidth: 1.2))
            Wallpaper()
                .clipShape(RoundedRectangle(cornerRadius: width * 0.16))
                .padding(width * 0.045)
            VStack(spacing: 0) {
                Capsule().fill(.black).frame(width: width * 0.3, height: width * 0.085).padding(.top, width * 0.08)
                Text("9:41").font(.system(size: width * 0.25, weight: .medium)).foregroundStyle(.white.opacity(0.92)).padding(.top, width * 0.06)
                Spacer()
                Capsule().fill(.white.opacity(0.8)).frame(width: width * 0.32, height: 2.5).padding(.bottom, width * 0.06)
            }
        }
        .frame(width: width, height: h)
        .padding(dashed ? 6 : 0)
        .overlay {
            if dashed {
                RoundedRectangle(cornerRadius: width * 0.18).strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [4, 3])).foregroundStyle(Palette.secondary)
            }
        }
        .shadow(color: .black.opacity(0.35), radius: 8, y: 4)
    }
}

struct Wallpaper: View {
    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height
            ZStack {
                LinearGradient(colors: [Color(red: 0.35, green: 0.55, blue: 0.85), Color(red: 0.95, green: 0.62, blue: 0.32), Color(red: 0.98, green: 0.78, blue: 0.45)],
                               startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.62))
                Path { p in
                    p.move(to: CGPoint(x: 0, y: h * 0.62))
                    p.addLine(to: CGPoint(x: w * 0.25, y: h * 0.52))
                    p.addLine(to: CGPoint(x: w * 0.45, y: h * 0.58))
                    p.addLine(to: CGPoint(x: w * 0.72, y: h * 0.48))
                    p.addLine(to: CGPoint(x: w, y: h * 0.57))
                    p.addLine(to: CGPoint(x: w, y: h))
                    p.addLine(to: CGPoint(x: 0, y: h))
                }
                .fill(LinearGradient(colors: [Color(red: 0.22, green: 0.20, blue: 0.24), Color(red: 0.12, green: 0.11, blue: 0.12)], startPoint: .top, endPoint: .bottom))
                Path { p in
                    p.move(to: CGPoint(x: 0, y: h * 0.8))
                    p.addQuadCurve(to: CGPoint(x: w, y: h * 0.74), control: CGPoint(x: w * 0.5, y: h * 0.68))
                    p.addLine(to: CGPoint(x: w, y: h))
                    p.addLine(to: CGPoint(x: 0, y: h))
                }
                .fill(Color(red: 0.55, green: 0.45, blue: 0.28).opacity(0.75))
            }
        }
    }
}

struct DeviceStatusIcons: View {
    var device: DeviceItem
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: device.charging ? "battery.100.bolt" : "battery.75")
            Image(systemName: device.conn == "USB" ? "cable.connector" : "wifi")
            Image(systemName: "info.circle")
        }
        .font(.system(size: 12))
        .foregroundStyle(Palette.secondary)
    }
}

struct Badge: View {
    var text: String
    var body: some View {
        Text(text).font(.system(size: 11, weight: .medium)).foregroundStyle(Palette.secondary)
            .padding(.horizontal, 6).padding(.vertical, 1)
            .background(Capsule().fill(Color.white.opacity(0.08)))
    }
}

struct CodeBlock: View {
    var title: String
    var text: String
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title).font(.system(size: 11)).foregroundStyle(Palette.secondary)
                Spacer()
                Button("Kopieren") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(text, forType: .string)
                }.controlSize(.small)
            }
            Text(text).font(.system(size: 12, design: .monospaced)).foregroundStyle(Palette.text).textSelection(.enabled)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 6).fill(Color.black.opacity(0.35)))
    }
}

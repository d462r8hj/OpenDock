// Eigenes App-Symbol (blaues Quadrat, Telefon mit Sicherungspfeilen). Wird beim Start ins Dock
// gesetzt und kann für das Programmpaket als PNG ausgegeben werden: OpenDockUI --export-icon icon.png
import AppKit
import SwiftUI

struct AppIconView: View {
    var size: CGFloat = 1024
    var body: some View {
        let s = size
        ZStack {
            // macOS-Raster: Inhalt 824 px von 1024, abgerundet
            RoundedRectangle(cornerRadius: s * 0.185, style: .continuous)
                .fill(LinearGradient(colors: [Color(red: 0.24, green: 0.60, blue: 1.0), Color(red: 0.08, green: 0.27, blue: 0.70)],
                                     startPoint: .top, endPoint: .bottom))
                .frame(width: s * 0.805, height: s * 0.805)
                .shadow(color: .black.opacity(0.28), radius: s * 0.02, y: s * 0.012)
            // Telefon
            RoundedRectangle(cornerRadius: s * 0.065, style: .continuous)
                .fill(Color(red: 0.10, green: 0.13, blue: 0.17))
                .frame(width: s * 0.33, height: s * 0.56)
                .overlay(
                    RoundedRectangle(cornerRadius: s * 0.05, style: .continuous)
                        .fill(LinearGradient(colors: [Color(red: 0.36, green: 0.56, blue: 0.86), Color(red: 0.96, green: 0.63, blue: 0.33)],
                                             startPoint: .top, endPoint: .bottom))
                        .padding(s * 0.016)
                )
                .overlay(alignment: .top) {
                    Capsule().fill(Color.black).frame(width: s * 0.1, height: s * 0.026).padding(.top, s * 0.034)
                }
            // Sicherungspfeile
            Image(systemName: "arrow.triangle.2.circlepath")
                .font(.system(size: s * 0.2, weight: .bold))
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.35), radius: s * 0.01)
                .offset(y: s * 0.04)
        }
        .frame(width: s, height: s)
    }
}

enum AppIcon {
    @MainActor static func image(size: CGFloat = 1024) -> NSImage? {
        let r = ImageRenderer(content: AppIconView(size: size))
        r.scale = 1
        return r.nsImage
    }

    @MainActor static func exportPNG(to path: String) -> Bool {
        let r = ImageRenderer(content: AppIconView(size: 1024))
        r.scale = 1
        guard let cg = r.cgImage else { return false }
        let rep = NSBitmapImageRep(cgImage: cg)
        guard let png = rep.representation(using: .png, properties: [:]) else { return false }
        return (try? png.write(to: URL(fileURLWithPath: path))) != nil
    }
}

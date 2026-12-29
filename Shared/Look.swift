import SwiftUI
import UIKit

/// The admin's look: black, white, one quiet grey, thin lines, and one signal colour for what needs me.
extension Color {
    private init(_ dark: UInt32, _ light: UInt32) {
        func c(_ v: UInt32) -> UIColor { UIColor(red: Double(v >> 16 & 255) / 255, green: Double(v >> 8 & 255) / 255, blue: Double(v & 255) / 255, alpha: 1) }
        self.init(uiColor: UIColor { $0.userInterfaceStyle == .light ? c(light) : c(dark) })
    }
    static let paper = Color(0x000000, 0xF4F4F4)
    static let panel = Color(0x0D0D0D, 0xFFFFFF)
    static let ink = Color(0xFFFFFF, 0x000000)
    static let quiet = Color(0x8E8E8E, 0x6E6E6E)
    static let line = Color(0x262626, 0xE3E3E3)
    static let soft = Color(0x181818, 0xEEEEEE)
    static let signal = Color(0xFF5533, 0xE8401C)
    static let signalSoft = Color(0x2A120C, 0xFDEBE6)
    static let good = Color(0x4FD18B, 0x12804A)
    static let bad = Color(0xFF5A4E, 0xD3302A)
}

/// Archivo, the site's typeface. Headlines are set wide.
enum Archivo {
    private static let weight = 2003265652, width = 2003072104
    static func font(_ size: CGFloat, _ wght: CGFloat, wide: Bool) -> Font {
        let d = UIFontDescriptor(fontAttributes: [
            .name: "ArchivoRoman-Thin",
            UIFontDescriptor.AttributeName(rawValue: kCTFontVariationAttribute as String): [weight: wght, width: wide ? 118 : 100],
        ])
        return Font(UIFont(descriptor: d, size: size))
    }
}

private struct Typed: ViewModifier {
    @ScaledMetric(relativeTo: .body) private var scale: CGFloat = 1
    let size: CGFloat, weight: CGFloat, wide: Bool
    func body(content: Content) -> some View {
        // Headlines grow a little less than body text, so they still fit.
        content.font(Archivo.font(size * (size > 20 ? min(scale, 1.35) : scale), weight, wide: wide))
    }
}
extension View {
    func type(_ size: CGFloat = 16, _ weight: CGFloat = 400, wide: Bool = false) -> some View { modifier(Typed(size: size, weight: weight, wide: wide)) }
}

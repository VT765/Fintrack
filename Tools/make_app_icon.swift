// Renders the Fintrack app icon (1024×1024) in its three appearances, using the same
// `Coin` the splash screen spins. Run from the repo root:
//
//   xcrun swiftc -swift-version 6 -default-isolation MainActor -parse-as-library -o /tmp/make_app_icon \
//     Tools/make_app_icon.swift Fintrack/DesignSystem/{Palette,Coin}.swift \
//     && /tmp/make_app_icon Fintrack/Assets.xcassets/AppIcon.appiconset

import AppKit
import SwiftUI

// The app has these in Theme.swift, which needs iOS.
extension Color {
    init(_ rgb: RGB, opacity: Double = 1) { self.init(.sRGB, red: rgb.r, green: rgb.g, blue: rgb.b, opacity: opacity) }
}

private enum Appearance: String, CaseIterable {
    case standard = "AppIcon", dark = "AppIcon-Dark", tinted = "AppIcon-Tinted"
}

private struct Icon: View {
    let appearance: Appearance

    var body: some View {
        ZStack {
            switch appearance {
            case .standard: Color(RGB(Palette.background))
            // iOS puts its own ground under a dark icon.
            case .dark: Color.clear
            // Drawn in greys on black; iOS adds the colour.
            case .tinted: Color.black
            }
            // The rings of the dial behind the amount on the Add screen.
            ForEach(0..<4, id: \.self) { i in
                Circle().stroke(Color(RGB(Palette.text), opacity: 0.36 * pow(0.62, Double(i))), lineWidth: 5)
                    .frame(width: 840 + CGFloat(i) * 140, height: 840 + CGFloat(i) * 140)
            }
            Coin(angle: 34).frame(width: 820, height: 820)
        }
        .frame(width: 1024, height: 1024)
    }
}

@main
struct MakeAppIcon {
    static func main() throws {
        let folder = URL(fileURLWithPath: CommandLine.arguments.dropFirst().first ?? ".")
        for appearance in Appearance.allCases {
            let renderer = ImageRenderer(content: Icon(appearance: appearance))
            renderer.isOpaque = appearance != .dark
            guard let image = renderer.cgImage,
                  let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else { fatalError("could not draw \(appearance)") }
            let file = folder.appendingPathComponent(appearance.rawValue + ".png")
            try png.write(to: file)
            print("wrote \(file.path) \(image.width)×\(image.height)")
        }
    }
}

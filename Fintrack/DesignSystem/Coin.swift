import SwiftUI

/// The app's coin: a flat white face with a black ₹ and a thick ridged edge that shows as
/// it turns. The splash spins it, About shows it, and `Tools/make_app_icon.swift` draws
/// the app icon with it.
@Animatable
struct Coin: View {
    /// Degrees turned around its upright axis. 0 is face on.
    var angle: Double

    var body: some View {
        Canvas { ctx, size in
            let metal = RGB(Palette.text), ink = RGB(Palette.ink)
            let r = min(size.width, size.height) * 0.45
            let c = CGPoint(x: size.width / 2, y: size.height / 2)
            let turn = angle * .pi / 180
            let open = CGFloat(abs(cos(turn)))
            // The face we see sits this far to one side, the one behind as far to the other.
            let near = r * 0.19 * CGFloat(sin(turn)) * (cos(turn) < 0 ? -1 : 1)

            func disc(at x: CGFloat, scale: CGFloat = 1) -> Path {
                let w = max(r * open * scale, 0.4)
                return Path(ellipseIn: CGRect(x: c.x + x - w, y: c.y - r * scale, width: w * 2, height: r * scale * 2))
            }

            // The edge: all there is between the two faces, with ridges across it. It is a
            // layer of its own, so that the ridges stop where the edge does.
            var ridges = Path()
            for step in -11...11 {
                let a = Double(step) * 7.6 * .pi / 180
                let x = (near > 0 ? -1 : 1) * r * open * CGFloat(cos(a)), y = r * CGFloat(sin(a))
                ridges.move(to: CGPoint(x: c.x - near + x, y: c.y + y))
                ridges.addLine(to: CGPoint(x: c.x + near + x, y: c.y + y))
            }
            ctx.drawLayer { layer in
                let edge = GraphicsContext.Shading.color(Color(metal.shaded(0.62)))
                layer.fill(disc(at: -near), with: edge)
                layer.fill(Path(CGRect(x: c.x - abs(near), y: c.y - r, width: abs(near) * 2, height: r * 2)), with: edge)
                layer.blendMode = .sourceAtop
                layer.stroke(ridges, with: .color(Color(metal.shaded(0.3))), lineWidth: r * 0.03)
            }

            // The face, a touch darker the further it turns away.
            ctx.fill(disc(at: near), with: .color(Color(metal.shaded(0.86 + 0.14 * Double(open)))))
            ctx.stroke(disc(at: near, scale: 0.83), with: .color(Color(ink, opacity: 0.85)), lineWidth: r * 0.028)
            let rupee = ctx.resolve(Text("₹").font(.system(size: r * 1.08, weight: .semibold).width(.expanded)).foregroundStyle(Color(ink)))
            ctx.translateBy(x: c.x + near, y: c.y)
            ctx.scaleBy(x: open, y: 1)
            ctx.draw(rupee, at: .zero, anchor: .center)
        }
        .accessibilityHidden(true)
    }
}

#Preview {
    HStack { ForEach([0.0, 35, 65, 90, 150], id: \.self) { Coin(angle: $0).frame(width: 64, height: 64) } }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(RGB(Palette.background)))
}

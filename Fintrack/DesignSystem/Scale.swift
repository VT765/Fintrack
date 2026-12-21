import SwiftUI

/// How big Fintrack draws things, for every phone and every text size.
///
/// Sizes in the code are written for the largest iPhone (440 × 956 points).
/// Two factors adjust them:
/// - **Screen**: smaller phones get proportionally smaller sizes, so the Add
///   page fits an iPhone SE as well as a Pro Max.
/// - **Text size**: the user's iOS text size (Settings → Display & Brightness →
///   Text Size) makes things larger or smaller, within limits that keep the
///   keypad on screen.
nonisolated enum UIScale {
    static let referenceSize = CGSize(width: 440, height: 956)
    /// Fintrack's overall size relative to the numbers in the code: a touch
    /// compact, so it doesn't look zoomed in.
    static let base: CGFloat = 0.92
    static let screenRange: ClosedRange<CGFloat> = 0.74...0.95

    /// The screen factor for a window of `size`.
    static func screen(_ size: CGSize) -> CGFloat {
        guard size.width > 0, size.height > 0 else { return 1 }
        let byWidth = size.width / referenceSize.width
        let byHeight = size.height / referenceSize.height
        let factor = base * min(byWidth, byHeight)
        return min(max(factor, screenRange.lowerBound), screenRange.upperBound)
    }

    /// The text-size factor: 1 at iOS's default ("Large").
    static func text(_ size: DynamicTypeSize) -> CGFloat {
        switch size {
        case .xSmall: 0.86
        case .small: 0.9
        case .medium: 0.95
        case .large: 1
        case .xLarge: 1.07
        case .xxLarge: 1.14
        case .xxxLarge: 1.22
        default: 1.3   // accessibility sizes: larger, but the screen still fits
        }
    }
}

extension EnvironmentValues {
    /// The screen factor, set once at the root from the window size.
    @Entry var screenScale: CGFloat = 1
}

/// Reads the window size and passes the screen factor down.
private struct ScreenScaleReader: ViewModifier {
    func body(content: Content) -> some View {
        GeometryReader { geo in
            let full = CGSize(width: geo.size.width + geo.safeAreaInsets.leading + geo.safeAreaInsets.trailing,
                              height: geo.size.height + geo.safeAreaInsets.top + geo.safeAreaInsets.bottom)
            content.environment(\.screenScale, UIScale.screen(full))
        }
    }
}

extension View {
    /// Put this on the app's root view.
    func readsScreenScale() -> some View { modifier(ScreenScaleReader()) }

    /// A fixed-size system font that follows the screen and the user's text size.
    func scaledFont(_ size: CGFloat, weight: Font.Weight = .regular,
                    design: Font.Design = .default) -> some View {
        modifier(ScaledFont(size: size, weight: weight, design: design))
    }
}

private struct ScaledFont: ViewModifier {
    let size: CGFloat
    let weight: Font.Weight
    let design: Font.Design
    @Environment(\.screenScale) private var screen
    @Environment(\.dynamicTypeSize) private var typeSize

    func body(content: Content) -> some View {
        content.font(.system(size: size * screen * UIScale.text(typeSize), weight: weight, design: design))
    }
}

/// A length (frame, padding, icon size) that follows the screen and text size.
///
///     @Scaled private var keyHeight: CGFloat = 48
@propertyWrapper
struct Scaled: DynamicProperty {
    @Environment(\.screenScale) private var screen
    @Environment(\.dynamicTypeSize) private var typeSize
    private let base: CGFloat

    init(wrappedValue: CGFloat) { base = wrappedValue }

    var wrappedValue: CGFloat { (base * screen * UIScale.text(typeSize)).rounded() }
}

extension View {
    /// `frame` with fixed sizes that follow the screen and text size.
    func scaledFrame(width: CGFloat? = nil, height: CGFloat? = nil, minHeight: CGFloat? = nil) -> some View {
        modifier(ScaledFrame(width: width, height: height, minHeight: minHeight))
    }
}

private struct ScaledFrame: ViewModifier {
    let width: CGFloat?
    let height: CGFloat?
    let minHeight: CGFloat?
    @Environment(\.screenScale) private var screen
    @Environment(\.dynamicTypeSize) private var typeSize

    func body(content: Content) -> some View {
        let f = screen * UIScale.text(typeSize)
        content
            .frame(width: width.map { ($0 * f).rounded() }, height: height.map { ($0 * f).rounded() })
            .frame(minHeight: minHeight.map { ($0 * f).rounded() })
    }
}

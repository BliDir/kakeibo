import SwiftUI

// Shared layout and components (UI-01), in the Quiet Paper style (issue 114): hairlines instead
// of filled cards, serif titles and amounts, ink buttons and one vermilion stamp. Use these
// instead of one-off paddings, corner radii or button looks.

// MARK: - Spacing and shape

/// The spacing steps. Use these for stack spacing and padding.
enum Spacing {
    static let xs: CGFloat = 8
    static let s: CGFloat = 12
    static let m: CGFloat = 16
    static let l: CGFloat = 24
}

/// Corner radii, always drawn continuous.
enum Radius {
    /// Cards and grouped rows.
    static let card: CGFloat = 14
    /// The entry tiles (Scan / Photo / Manual).
    static let tile: CGFloat = 12
    /// Buttons, banners and tiles inside a box.
    static let control: CGFloat = 10
    /// Inputs and small chips.
    static let chip: CGFloat = 8
}

/// The smallest tap target, in points.
let minimumTapTarget: CGFloat = 44

extension View {
    /// The shared horizontal screen inset: 20 pt, or 16 pt on narrower screens.
    func screenInset() -> some View {
        modifier(ScreenInset())
    }

    /// A paper box: `Theme.surface` with a hairline border, 16 pt padding by default.
    func card(padding: CGFloat = Spacing.m) -> some View {
        self.padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .paperBox()
    }

    /// The box's fill and hairline, for content that sets its own padding.
    func paperBox(radius: CGFloat = Radius.card, fill: Color = Theme.surface, border: Color = Theme.border) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return background(fill, in: shape).overlay(shape.strokeBorder(border))
    }

    /// A hairline under a section of the page.
    func ruledBelow() -> some View {
        overlay(alignment: .bottom) { Hairline() }
    }
}

private struct ScreenInset: ViewModifier {
    @State private var width: CGFloat = 402

    func body(content: Content) -> some View {
        content
            .padding(.horizontal, Self.inset(forWidth: width))
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    }

    /// 20 pt from 390 pt wide (iPhone 12 and later), 16 pt below.
    static func inset(forWidth width: CGFloat) -> CGFloat {
        width >= 390 ? 20 : Spacing.m
    }
}

/// The 1 pt line between sections and rows.
struct Hairline: View {
    var body: some View {
        Rectangle().fill(Theme.divider).frame(height: 1).accessibilityHidden(true)
    }
}

/// The dashed line under a day's header in the activity list.
struct DashedLine: View {
    var body: some View {
        Line().stroke(Theme.borderStrong, style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
            .frame(height: 1)
            .accessibilityHidden(true)
    }

    private struct Line: Shape {
        func path(in rect: CGRect) -> Path {
            Path { $0.move(to: CGPoint(x: 0, y: rect.midY)); $0.addLine(to: CGPoint(x: rect.maxX, y: rect.midY)) }
        }
    }
}

/// A thin bar on a track, clamped to 0...1. Decorative: say the figure in text beside it.
struct ThinBar: View {
    let fraction: Double
    let color: Color
    var height: CGFloat = 4

    var body: some View {
        GeometryReader { proxy in
            Capsule().fill(Theme.track)
                .overlay(alignment: .leading) {
                    Capsule().fill(color).frame(width: proxy.size.width * min(max(fraction, 0), 1))
                }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}

// MARK: - Header

/// A page header: an optional uppercase eyebrow, a large title, an optional subtitle, and
/// trailing actions (icon buttons) that move under the title at the accessibility sizes.
struct ScreenHeader<Trailing: View>: View {
    let eyebrow: LocalizedStringKey?
    let title: LocalizedStringKey
    let subtitle: LocalizedStringKey?
    @ViewBuilder let trailing: Trailing

    init(_ title: LocalizedStringKey, eyebrow: LocalizedStringKey? = nil, subtitle: LocalizedStringKey? = nil,
         @ViewBuilder trailing: () -> Trailing = { EmptyView() }) {
        self.title = title
        self.eyebrow = eyebrow
        self.subtitle = subtitle
        self.trailing = trailing()
    }

    var body: some View {
        AdaptiveStack(spacing: Spacing.s) {
            VStack(alignment: .leading, spacing: 4) {
                if let eyebrow { Text(eyebrow).eyebrow() }
                Text(title)
                    .font(.pageTitle)
                    .foregroundStyle(Theme.text)
                    .accessibilityAddTraits(.isHeader)
                if let subtitle {
                    Text(subtitle).font(.subheadline).foregroundStyle(Theme.secondaryText)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            HStack(spacing: Spacing.xs) { trailing }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.bottom, Spacing.s)
        .ruledBelow()
    }
}

// MARK: - Tag

/// A small code-like label on a soft vermilion fill ("Manual", ".csv"), on amber for something
/// to check ("2 to check"), or quiet ("All clear").
struct Tag: View {
    enum Tone {
        case accent, warning, quiet

        var text: Color {
            switch self {
            case .accent: Theme.accent
            case .warning: Theme.warningText
            case .quiet: Theme.secondaryText
            }
        }

        var fill: Color {
            switch self {
            case .accent: Theme.accentTint
            case .warning: Theme.warningFill
            case .quiet: Theme.track
            }
        }
    }

    let text: Text
    var tone: Tone = .accent

    init(_ key: LocalizedStringKey, tone: Tone = .accent) { text = Text(key); self.tone = tone }
    init(verbatim: String, tone: Tone = .accent) { text = Text(verbatim: verbatim); self.tone = tone }

    var body: some View {
        text
            .font(.codeTag)
            .foregroundStyle(tone.text)
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(tone.fill, in: Capsule())
            .overlay(Capsule().strokeBorder(tone == .warning ? Theme.warning.opacity(0.4) : Theme.border))
    }
}

// MARK: - Buttons

/// The outline of every button.
private let buttonShape = RoundedRectangle(cornerRadius: Radius.control, style: .continuous)

/// Solid ink button for the main action of a screen (Save, a principal confirmation). At least
/// 50 pt tall; the label wraps at large text sizes instead of being cut off. Disabled: a paper
/// grey fill with secondary text, which stays readable (dimming did not).
struct PrimaryButtonStyle: ButtonStyle {
    /// Stretch to the available width (sheet save bars) or hug the label (floating actions).
    var fullWidth = false

    func makeBody(configuration: Configuration) -> some View {
        Styled(configuration: configuration, fullWidth: fullWidth)
    }

    private struct Styled: View {
        let configuration: Configuration
        let fullWidth: Bool
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            configuration.label
                .font(.button)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 24)
                .padding(.vertical, 12)
                .frame(maxWidth: fullWidth ? .infinity : nil, minHeight: 50)
                .foregroundStyle(isEnabled ? Theme.onInk : Theme.secondaryText)
                .background(isEnabled ? Theme.ink : Theme.track, in: buttonShape)
                // Pressed: an overlay on the fill only; the label stays fully opaque.
                .overlay(buttonShape.fill(Theme.stamp.opacity(configuration.isPressed ? 0.25 : 0)))
                .contentShape(buttonShape)
        }
    }
}

/// Secondary actions (Export, Replace, Keep): paper with a hairline border.
struct SecondaryButtonStyle: ButtonStyle {
    var fullWidth = false

    func makeBody(configuration: Configuration) -> some View {
        Styled(configuration: configuration, fullWidth: fullWidth)
    }

    private struct Styled: View {
        let configuration: Configuration
        let fullWidth: Bool
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            configuration.label
                .font(.button)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
                .frame(maxWidth: fullWidth ? .infinity : nil, minHeight: 48)
                .foregroundStyle(isEnabled ? Theme.text : Theme.secondaryText)
                .paperBox(radius: Radius.control, fill: configuration.isPressed ? Theme.track : Theme.surface,
                          border: Theme.borderStrong)
                .contentShape(buttonShape)
        }
    }
}

/// One way to add an expense: an icon with a small code in the corner, over its name. The main
/// one (Scan) is the vermilion stamp, the others are paper. At the accessibility sizes a tile is
/// a full-width row. The code is decoration, so VoiceOver skips it.
struct ActionTileStyle: ButtonStyle {
    var isStamp = false

    func makeBody(configuration: Configuration) -> some View {
        Styled(configuration: configuration, isStamp: isStamp)
    }

    private struct Styled: View {
        let configuration: Configuration
        let isStamp: Bool
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            let shape = RoundedRectangle(cornerRadius: Radius.tile, style: .continuous)
            configuration.label
                .padding(.horizontal, 12)
                .padding(.vertical, 11)
                .frame(maxWidth: .infinity, minHeight: 72, maxHeight: .infinity, alignment: .leading)
                .foregroundStyle(!isEnabled ? Theme.secondaryText : isStamp ? Theme.onStamp : Theme.text)
                .background(!isEnabled ? Theme.track : isStamp ? Theme.stamp : Theme.surface, in: shape)
                .overlay(shape.strokeBorder(isStamp && isEnabled ? Color.clear : Theme.borderStrong))
                .overlay(shape.fill(Color.black.opacity(configuration.isPressed ? 0.1 : 0)))
                .contentShape(shape)
        }
    }
}

/// The inside of an action tile; see `ActionTileStyle`.
struct ActionTileLabel: View {
    let title: LocalizedStringKey
    let systemImage: String
    /// "OCR", "LIB" or "KEY": the same in every language.
    let code: String
    @Environment(\.isAccessibilityTextSize) private var isAccessibilityTextSize

    var body: some View {
        if isAccessibilityTextSize {
            HStack(spacing: Spacing.xs) { icon; name }
                .fixedSize(horizontal: false, vertical: true)
        } else {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                HStack(spacing: 4) {
                    icon
                    Spacer(minLength: 0)
                    Text(verbatim: code).font(.codeTag).accessibilityHidden(true)
                }
                name.lineLimit(2).minimumScaleFactor(0.8)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var icon: some View {
        Image(systemName: systemImage).font(.body.weight(.semibold)).accessibilityHidden(true)
    }

    private var name: some View { Text(title).font(.subheadline.weight(.semibold)) }
}

/// A round icon button with a hairline (masthead, page headers, previous and next). The circle is
/// 34 pt, the tap area 44 pt.
struct CircleButtonStyle: ButtonStyle {
    /// Without the circle (the masthead's month arrows).
    var isPlain = false

    func makeBody(configuration: Configuration) -> some View {
        Styled(configuration: configuration, isPlain: isPlain)
    }

    private struct Styled: View {
        let configuration: Configuration
        let isPlain: Bool
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            configuration.label
                .font(.footnote.weight(.semibold))
                // The circle does not grow, so neither does the icon past it; a long press
                // shows it large at the accessibility sizes.
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .accessibilityShowsLargeContentViewer()
                .foregroundStyle(isEnabled ? Theme.text : Theme.pending)
                .frame(minWidth: 34, minHeight: 34)
                .background(configuration.isPressed ? Theme.track : Color.clear, in: Circle())
                .overlay(Circle().strokeBorder(isPlain ? Color.clear : Theme.borderStrong))
                .frame(minWidth: minimumTapTarget, minHeight: minimumTapTarget)
                .contentShape(Rectangle())
        }
    }
}

/// Small choices under an amount ("+¥500", "¥200k").
struct ChipButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.footnote.weight(.semibold).monospacedDigit())
            .foregroundStyle(Theme.text)
            .padding(.horizontal, 4)
            .frame(maxWidth: .infinity, minHeight: minimumTapTarget)
            .paperBox(radius: Radius.chip, fill: configuration.isPressed ? Theme.track : Theme.field)
            .contentShape(Rectangle())
    }
}

/// Destructive actions keep their own meaning: red text on no fill (Delete, Remove), or a
/// solid red button when `filled` (the confirm button of a delete panel). Never ink.
struct DestructiveButtonStyle: ButtonStyle {
    var filled = false
    var fullWidth = true

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.button)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .frame(maxWidth: fullWidth ? .infinity : nil, minHeight: filled ? 50 : 48)
            .foregroundStyle(filled ? Theme.onDestructive : Theme.destructive)
            .background(filled ? Theme.destructive : Color.clear, in: buttonShape)
            .overlay(buttonShape.fill(Color.black.opacity(configuration.isPressed ? (filled ? 0.14 : 0.06) : 0)))
            .contentShape(buttonShape)
    }
}

/// A text-only action in the accent color ("Edit", "Close"), with a 44 pt tap target.
struct TextButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Theme.accent)
            .padding(.horizontal, 6)
            .frame(minWidth: minimumTapTarget, minHeight: minimumTapTarget)
            // Pressed: a soft highlight behind the label; the label itself stays fully opaque.
            .background(Theme.accentTint.opacity(configuration.isPressed ? 1 : 0), in: Capsule())
            .contentShape(Rectangle())
    }
}

extension ButtonStyle where Self == PrimaryButtonStyle {
    static var primary: PrimaryButtonStyle { PrimaryButtonStyle() }
}

extension ButtonStyle where Self == SecondaryButtonStyle {
    static var secondary: SecondaryButtonStyle { SecondaryButtonStyle() }
}

// MARK: - Brand

/// The Kakeibo wordmark: ink-green lettering in light mode, the ivory reverse (as on the app
/// icon) in dark mode, from the same asset. Needs no plate behind it.
struct BrandLogo: View {
    var maxWidth: CGFloat = 180

    var body: some View {
        Image("KakeiboLogo")
            .resizable()
            .scaledToFit()
            .frame(maxWidth: maxWidth)
            .accessibilityLabel(Text(verbatim: "Kakeibo"))
            .accessibilityAddTraits(.isImage)
    }
}

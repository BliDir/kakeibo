import KakeiboCore
import SwiftUI

/// The spending face beside the budget gauge (issue 114): happy below 80%, worried from 80%
/// through 100%, frustrated over budget. `SpendingMood` (Core) decides; this only draws it.
/// VoiceOver reads the state in words, and the gauge's status line says it on screen too.
struct SpendingFace: View {
    let mood: SpendingMood
    @ScaledMetric(relativeTo: .title2) private var size: CGFloat = 34

    var body: some View {
        FaceLines(mood: mood)
            .stroke(color, style: StrokeStyle(lineWidth: size * 0.06, lineCap: .round, lineJoin: .round))
            .background(fill, in: Circle())
            .overlay(Circle().strokeBorder(color, lineWidth: size * 0.05))
            .frame(width: min(size, 64), height: min(size, 64))
            .accessibilityElement()
            .accessibilityLabel(Text(label))
            .accessibilityAddTraits(.isImage)
            .accessibilityIdentifier("budget.face")
    }

    private var color: Color {
        switch mood {
        case .happy: Theme.success
        case .worried: Theme.warningText
        case .frustrated: Theme.destructive
        }
    }

    private var fill: Color {
        switch mood {
        case .happy: Theme.surface
        case .worried: Theme.warningFill
        case .frustrated: Theme.destructiveFill
        }
    }

    private var label: LocalizedStringKey {
        switch mood {
        case .happy: "budget.face.happy"
        case .worried: "budget.face.worried"
        case .frustrated: "budget.face.frustrated"
        }
    }
}

/// Eyes, brows and mouth on a unit square.
private struct FaceLines: Shape {
    let mood: SpendingMood

    func path(in rect: CGRect) -> Path {
        func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + x * rect.width, y: rect.minY + y * rect.height)
        }
        var path = Path()
        func line(_ from: CGPoint, _ to: CGPoint) { path.move(to: from); path.addLine(to: to) }
        func curve(_ from: CGPoint, _ to: CGPoint, _ control: CGPoint) {
            path.move(to: from)
            path.addQuadCurve(to: to, control: control)
        }
        switch mood {
        case .happy:
            // Closed, smiling eyes and a wide smile.
            curve(at(0.27, 0.43), at(0.41, 0.43), at(0.34, 0.33))
            curve(at(0.59, 0.43), at(0.73, 0.43), at(0.66, 0.33))
            curve(at(0.29, 0.60), at(0.71, 0.60), at(0.50, 0.86))
        case .worried:
            // Brows raised in the middle, open eyes, a small uneven mouth.
            line(at(0.25, 0.34), at(0.39, 0.28))
            line(at(0.75, 0.34), at(0.61, 0.28))
            line(at(0.35, 0.44), at(0.35, 0.47))
            line(at(0.65, 0.44), at(0.65, 0.47))
            curve(at(0.35, 0.70), at(0.50, 0.69), at(0.42, 0.62))
            curve(at(0.50, 0.69), at(0.65, 0.68), at(0.58, 0.76))
        case .frustrated:
            // Brows down in the middle, narrow eyes, a frown.
            line(at(0.24, 0.29), at(0.41, 0.38))
            line(at(0.76, 0.29), at(0.59, 0.38))
            line(at(0.35, 0.47), at(0.35, 0.50))
            line(at(0.65, 0.47), at(0.65, 0.50))
            curve(at(0.32, 0.74), at(0.68, 0.74), at(0.50, 0.55))
        }
        return path
    }
}

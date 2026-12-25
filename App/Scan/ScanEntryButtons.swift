import KakeiboScan
import SwiftUI

/// The ledger's three ways to add an expense, as Quiet Paper action tiles: Scan (the vermilion
/// stamp, the main action), Photo and Manual (paper). Scan opens the VisionKit document camera,
/// Photo the system photo picker, Manual an empty review form. They sit side by side, and stack
/// at the accessibility text sizes. Without a document camera (the simulator) Scan stays visible
/// but disabled, with a hint to choose a photo instead.
struct ScanEntryButtons: View {
    let session: ScanSession
    let onManual: () -> Void

    @State private var cameraRequested = false
    @State private var photoRequested = false
    @Environment(\.isAccessibilityTextSize) private var isAccessibilityTextSize

    #if DEBUG
    /// `KAKEIBO_SCAN_TILE=1` shows Scan as on a real iPhone, for screenshots on the simulator.
    private let cameraAvailable = DocumentCameraView.isAvailable
        || ProcessInfo.processInfo.environment["KAKEIBO_SCAN_TILE"] == "1"
    #else
    private let cameraAvailable = DocumentCameraView.isAvailable
    #endif

    var body: some View {
        Group {
            if isAccessibilityTextSize {
                VStack(spacing: Spacing.xs) { tiles }
            } else {
                HStack(spacing: Spacing.xs) { tiles }
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .scanSources(session: session, cameraRequested: $cameraRequested,
                     photoRequested: $photoRequested, onManual: onManual)
    }

    @ViewBuilder private var tiles: some View {
        Button { cameraRequested = true } label: {
            ActionTileLabel(title: "scan.action.scan.short", systemImage: "doc.viewfinder", code: "OCR")
        }
        .buttonStyle(ActionTileStyle(isStamp: true))
        .disabled(!cameraAvailable)
        .accessibilityLabel(Text("scan.action.scan"))
        .accessibilityHint(cameraAvailable ? Text(verbatim: "") : Text("scan.camera.unavailable"))
        .accessibilityIdentifier("scan.camera")

        Button { photoRequested = true } label: {
            ActionTileLabel(title: "scan.action.photo.short", systemImage: "photo", code: "LIB")
        }
        .buttonStyle(ActionTileStyle())
        .accessibilityLabel(Text("scan.action.photo"))
        .accessibilityIdentifier("scan.photo")

        Button(action: onManual) {
            ActionTileLabel(title: "scan.action.manual", systemImage: "pencil", code: "KEY")
        }
        .buttonStyle(ActionTileStyle())
        .accessibilityLabel(Text("ledger.add"))
        .accessibilityIdentifier("ledger.add")
    }
}

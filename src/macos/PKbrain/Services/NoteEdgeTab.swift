import AppKit
import SwiftUI

extension NSScreen {
    var noteDisplayID: UInt32 {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0
    }

    static func atNotePointer(_ point: NSPoint) -> NSScreen? {
        screens.first { $0.frame.contains(point) } ?? main
    }
}

/// A separate, tab-sized window keeps the space between docked notes clickable.
final class NoteEdgeTab: NSPanel {
    var onDrop: ((NSPoint, CGFloat) -> Void)?
    var onOpen: (() -> Void)?
    private var start: NSPoint?
    private var startFrame = NSRect.zero
    private var dragged = false

    init(document: NoteDocument, side: NoteEdgePlacement.Side) {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        hidesOnDeactivate = false
        isMovable = false
        isReleasedWhenClosed = false
        // Keep individual tabs reachable above the optional full-length edge deck.
        level = .init(rawValue: NSWindow.Level.floating.rawValue + 1)
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        contentView = NSHostingView(rootView: NoteEdgePaper(document: document, side: side) { [weak self] in
            self?.onOpen?()
        })
    }

    override func animationResizeTime(_ newFrame: NSRect) -> TimeInterval { 0.22 }

    func slide(to frame: NSRect) {
        setFrame(frame, display: true, animate: !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
    }

    override func sendEvent(_ event: NSEvent) {
        let point = NSEvent.mouseLocation
        switch event.type {
        case .leftMouseDown:
            orderFrontRegardless()
            start = point
            startFrame = frame
            dragged = false
        case .leftMouseDragged:
            guard let start else { return }
            let dx = point.x - start.x, dy = point.y - start.y
            guard dragged || hypot(dx, dy) >= 4 else { return }
            dragged = true
            guard let screen = NSScreen.atNotePointer(point) else { return }
            let area = screen.visibleFrame
            let x = min(max(startFrame.minX + dx, area.minX), area.maxX - frame.width)
            let y = min(max(startFrame.minY + dy, area.minY), area.maxY - frame.height)
            setFrameOrigin(NSPoint(x: x, y: y))
        case .leftMouseUp:
            guard start != nil else { return }
            start = nil
            if dragged { onDrop?(point, frame.midY) } else { onOpen?() }
        default:
            super.sendEvent(event)
        }
    }
}

private struct NoteEdgePaper: View {
    @ObservedObject var document: NoteDocument
    let side: NoteEdgePlacement.Side
    let open: () -> Void

    var body: some View {
        let title = document.title.isEmpty ? localizedString("untitled") : document.title
        GeometryReader { geo in
            HStack(spacing: 0) {
                if side == .left { preview }
                Text(title.uppercased())
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(0.7)
                    .lineLimit(1)
                    .frame(width: max(1, geo.size.height - 16), height: 32)
                    .rotationEffect(.degrees(side == .left ? 90 : -90))
                    .frame(width: 32, height: geo.size.height)
                if side == .right { preview }
            }
        }
        .foregroundStyle(document.theme.autoTextColorColor)
        .background(document.theme.backgroundColor)
        .clipShape(RoundedRectangle(cornerRadius: 9))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityHint(localizedString("edge_tab_hint"))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { open() }
        .help(localizedString("edge_tab_hint"))
    }

    private var preview: some View {
        Text(document.content)
            .padding(.horizontal, 12)
            .frame(minWidth: 0, maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .clipped()
    }
}

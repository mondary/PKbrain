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
    var onDock: ((NoteEdgePlacement.Side) -> Void)?
    private var start: NSPoint?
    private var startFrame = NSRect.zero
    private var dragged = false

    init(document: NoteDocument, side: NoteEdgePlacement.Side) {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        hidesOnDeactivate = false
        isMovable = false
        isReleasedWhenClosed = false
        // Keep individual tabs reachable above the optional full-length edge deck.
        level = .init(rawValue: NSWindow.Level.floating.rawValue + 1)
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        contentView = NSHostingView(rootView: NoteEdgePaper(
            document: document,
            side: side,
            open: { [weak self] in self?.onOpen?() },
            dock: { [weak self] side in self?.onDock?(side) }
        ))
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
    let dock: (NoteEdgePlacement.Side) -> Void

    // The paper is wider than what the screen shows. Its edge side slides
    // under the display, so only the inward rounded corners are visible and
    // the cut at the screen boundary stays straight.
    private let pageWidth = NoteEdgeGeom.pageWidth
    private let visibleWidth = NoteEdgeGeom.visibleWidth
    private let underlap = NoteEdgeGeom.underlap
    private let shadowMargin = NoteEdgeGeom.shadowMargin
    private let pageHeight = NoteEdgeGeom.pageHeight
    private let radius = NoteEdgeGeom.cornerRadius

    private var title: String {
        document.title.isEmpty ? localizedString("untitled") : document.title
    }

    var body: some View {
        GeometryReader { geo in
            let height = min(pageHeight, max(60, geo.size.height - 20))
            HStack(spacing: 0) {
                if side == .right {
                    Color.clear.frame(width: shadowMargin)
                }
                paper(height: height)
                if side == .left {
                    Color.clear.frame(width: shadowMargin)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityHint(localizedString("edge_tab_hint"))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { open() }
        .help(localizedString("edge_tab_hint"))
        .contextMenu {
            Button(localizedString("detach_note")) { open() }
            Divider()
            if side == .left {
                Button(localizedString("dock_note_right")) { dock(.right) }
            } else {
                Button(localizedString("dock_note_left")) { dock(.left) }
            }
        }
    }

    private func paper(height: CGFloat) -> some View {
        let edge = underlap / pageWidth
        let anchor = UnitPoint(x: side == .left ? edge : 1 - edge, y: 0.5)
        return ZStack {
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(document.theme.backgroundColor)
                .shadow(color: .black.opacity(0.3), radius: 6, x: side == .left ? 4 : -4, y: 2)

            Text(title.uppercased())
                .font(.system(size: 10, weight: .semibold))
                .tracking(0.7)
                .lineLimit(1)
                .truncationMode(.tail)
                .foregroundStyle(document.theme.autoTextColorColor)
                .frame(width: max(20, height - 18), height: visibleWidth)
                .rotationEffect(.degrees(side == .left ? 90 : -90))
                .frame(width: visibleWidth, height: height)
                // Centre the label in the visible slice, not under the screen.
                .offset(x: side == .left ? underlap / 2 : -underlap / 2)
        }
        .frame(width: pageWidth, height: height)
        .rotationEffect(.degrees(side == .left ? -10 : 10), anchor: anchor)
    }
}

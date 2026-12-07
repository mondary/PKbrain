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
    var onDrop: ((NSPoint, NSRect) -> Void)?
    var onOpen: (() -> Void)?
    var onDock: ((NoteEdgePlacement.Side) -> Void)?
    private var start: NSPoint?
    private var startFrame = NSRect.zero
    private var dragged = false
    var isDragging = false
    var isSliding = false

    init(document: NoteDocument, side: NoteEdgePlacement.Side) {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        hidesOnDeactivate = false
        isMovable = false
        isReleasedWhenClosed = false
        isFloatingPanel = true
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

    /// The window manager enumerates Accessibility windows; a floating-panel
    /// subrole keeps these stickers out of "center all windows" / tiling.
    override func accessibilitySubrole() -> NSAccessibility.Subrole? {
        .floatingWindow
    }

    override func animationResizeTime(_ newFrame: NSRect) -> TimeInterval { 0.22 }

    func slide(to frame: NSRect) {
        isSliding = true
        setFrame(frame, display: true, animate: !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
            self?.isSliding = false
        }
    }

    override func sendEvent(_ event: NSEvent) {
        let point = NSEvent.mouseLocation
        switch event.type {
        case .leftMouseDown:
            orderFrontRegardless()
            start = point
            startFrame = frame
            dragged = false
            isDragging = true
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
            isDragging = false
            if dragged { onDrop?(point, frame) } else { onOpen?() }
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

    private let pageLong = NoteEdgeGeom.pageLong
    private let pageShort = NoteEdgeGeom.pageShort
    private let underlap = NoteEdgeGeom.underlap
    private let shadowMargin = NoteEdgeGeom.shadowMargin
    private let radius = NoteEdgeGeom.cornerRadius

    private var isVertical: Bool { side.isVertical }

    private var title: String {
        document.title.isEmpty ? localizedString("untitled") : document.title
    }

    var body: some View {
        GeometryReader { geo in
            let long = min(pageLong, max(60, (isVertical ? geo.size.height : geo.size.width) - 20))
            if isVertical {
                HStack(spacing: 0) {
                    if side == .right { Color.clear.frame(width: shadowMargin) }
                    paper(long: long)
                    if side == .left { Color.clear.frame(width: shadowMargin) }
                }
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                VStack(spacing: 0) {
                    if side == .bottom { Color.clear.frame(height: shadowMargin) }
                    paper(long: long)
                    if side == .top { Color.clear.frame(height: shadowMargin) }
                }
                .padding(.horizontal, 10)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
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
            ForEach(NoteEdgePlacement.Side.allCases.filter { $0 != side }, id: \.self) { other in
                Button(dockTitle(for: other)) { dock(other) }
            }
        }
    }

    private func paper(long: CGFloat) -> some View {
        let width = isVertical ? pageShort : long
        let height = isVertical ? long : pageShort
        let anchor: UnitPoint
        let rotation: Double
        switch side {
        case .left:
            anchor = UnitPoint(x: underlap / pageShort, y: 0.5)
            rotation = -10
        case .right:
            anchor = UnitPoint(x: 1 - underlap / pageShort, y: 0.5)
            rotation = 10
        case .bottom:
            anchor = UnitPoint(x: 0.5, y: 1 - underlap / pageShort)
            rotation = 10
        case .top:
            anchor = UnitPoint(x: 0.5, y: underlap / pageShort)
            rotation = -10
        }

        return ZStack {
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(document.theme.backgroundColor)
                .shadow(color: .black.opacity(0.3), radius: 6, x: shadowX, y: shadowY)

            label(long: long)
        }
        .frame(width: width, height: height)
        .rotationEffect(.degrees(rotation), anchor: anchor)
    }

    @ViewBuilder
    private func label(long: CGFloat) -> some View {
        let text = Text(title.uppercased())
            .font(.system(size: 10, weight: .semibold))
            .tracking(0.7)
            .lineLimit(1)
            .truncationMode(.tail)
            .foregroundStyle(document.theme.autoTextColorColor)

        if isVertical {
            text
                .frame(width: max(20, long - 18), height: pageShort)
                .rotationEffect(.degrees(side == .left ? 90 : -90))
                .frame(width: pageShort, height: long)
                // Centre the label in the visible slice, not under the screen.
                .offset(x: side == .left ? underlap / 2 : -underlap / 2)
        } else {
            text
                .frame(width: max(20, long - 18), height: pageShort)
                .frame(width: long, height: pageShort)
                .offset(y: side == .bottom ? -underlap / 2 : underlap / 2)
        }
    }

    private var shadowX: CGFloat {
        switch side {
        case .left: 4
        case .right: -4
        case .bottom, .top: 0
        }
    }

    private var shadowY: CGFloat {
        switch side {
        case .bottom: 4
        case .top: -4
        case .left, .right: 2
        }
    }

    private func dockTitle(for side: NoteEdgePlacement.Side) -> String {
        switch side {
        case .left: localizedString("dock_note_left")
        case .right: localizedString("dock_note_right")
        case .bottom: localizedString("dock_note_bottom")
        case .top: localizedString("dock_note_top")
        }
    }
}

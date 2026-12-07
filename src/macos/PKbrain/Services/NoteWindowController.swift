import AppKit
import Combine
import SwiftUI

final class NoteWindowController: NSWindowController, NSWindowDelegate {
    let noteDocument: NoteDocument

    private let onDocumentChanged: () -> Void
    private let onBecameKey: (UUID) -> Void
    private var cancellables: Set<AnyCancellable> = []
    private var isClosingProgrammatically = false
    private var doubleClickMonitor: Any?
    private let allowsDocking: Bool
    private let settings: AppSettings
    private var edgeTab: NoteEdgeTab?
    private var moveTimer: Timer?
    var siblingPlacements: (() -> [NoteEdgePlacement])?

    var presentationIsVisible: Bool {
        edgeTab?.isVisible ?? (window?.isVisible == true && window?.isMiniaturized == false)
    }

    init(
        document: NoteDocument,
        settings: AppSettings,
        onNew: @escaping () -> Void,
        onDelete: @escaping () -> Void,
        onArchive: @escaping () -> Void = {},
        onDock: @escaping (NoteEdgePlacement.Side) -> Void = { _ in },
        onSave: @escaping () -> Void,
        onShowEmoji: @escaping () -> Void,
        onShowList: @escaping () -> Void,
        mode: NoteViewMode = .normal,
        onRestoreFromTrash: (() -> Void)? = nil,
        onDeletePermanently: (() -> Void)? = nil,
        onRestoreFromArchive: (() -> Void)? = nil,
        onMoveArchivedToTrash: (() -> Void)? = nil,
        onBecameKey: @escaping (UUID) -> Void = { _ in },
        onDocumentChanged: @escaping () -> Void
    ) {
        self.noteDocument = document
        self.onDocumentChanged = onDocumentChanged
        self.onBecameKey = onBecameKey
        self.settings = settings
        allowsDocking = mode == .normal

        let rootView = NoteView(
            document: document,
            settings: settings,
            onNew: onNew,
            onDelete: onDelete,
            onArchive: onArchive,
            onDock: onDock,
            onSave: onSave,
            onShowEmoji: onShowEmoji,
            onShowList: onShowList,
            mode: mode,
            onRestoreFromTrash: onRestoreFromTrash,
            onDeletePermanently: onDeletePermanently,
            onRestoreFromArchive: onRestoreFromArchive,
            onMoveArchivedToTrash: onMoveArchivedToTrash
        )

        let hostingController = NSHostingController(rootView: rootView)
        let requestedSize = NSSize(
            width: CGFloat(document.package().width),
            height: CGFloat(document.package().height)
        )
        let requestedRect = NSRect(
            x: 0,
            y: 0,
            width: requestedSize.width,
            height: requestedSize.height
        )

        let window = NoteWindow(
            contentRect: requestedRect,
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )

        window.title = document.windowTitle
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = true
        window.minSize = NSSize(width: 240, height: 240)
        window.backgroundColor = document.theme.backgroundNSColor
        window.contentViewController = hostingController

        if let savedPosition = document.position {
            let savedFrame = NSRect(
                x: savedPosition.x,
                y: savedPosition.y,
                width: document.size.width,
                height: document.size.height
            )
            window.setFrame(Self.constrainedFrame(savedFrame), display: false)
        } else {
            window.setContentSize(requestedSize)
            if settings.randomizeNewNotePosition {
                Self.positionWindowRandomly(window, requestedSize: requestedSize)
            } else {
                window.center()
            }
        }

        super.init(window: window)

        window.delegate = self
        noteDocument.updateFrame(window.frame)

        document.onChange = { [weak self] in
            self?.syncWindowFromDocument()
            self?.onDocumentChanged()
        }

        document.$theme
            .sink { [weak window] theme in
                window?.backgroundColor = theme.backgroundNSColor
            }
            .store(in: &cancellables)

        document.$pinned
            .sink { [weak self] pinned in
                self?.applyPinned(pinned)
            }
            .store(in: &cancellables)

        applyPinned(document.pinned)
        installDoubleClickDock()
        NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)
            .sink { [weak self] _ in
                guard let self, self.edgeTab?.isVisible == true else { return }
                self.showEdgeTab()
            }
            .store(in: &cancellables)
    }

    required init?(coder: NSCoder) {
        nil
    }

    deinit {
        if let doubleClickMonitor {
            NSEvent.removeMonitor(doubleClickMonitor)
        }
    }

    func windowDidResize(_ notification: Notification) {
        guard let window else { return }
        noteDocument.updateFrame(window.frame)
    }

    override func showWindow(_ sender: Any?) {
        super.showWindow(sender)
        DispatchQueue.main.async { [weak self] in
            guard let self, let content = self.window?.contentView else { return }
            let textView = Self.firstTextView(in: content)
            let length = textView.map { ($0.string as NSString).length } ?? -1
            Self.writeDebugTrace(
                "showWindow « \(self.noteDocument.title) » document=\(self.noteDocument.content.count) NSTextView=\(length) windowVisible=\(self.window?.isVisible ?? false) frame=\(self.window?.frame ?? .zero) tvFrame=\(textView?.frame ?? .zero) tvHidden=\(textView?.isHidden ?? true) tvAlpha=\(textView?.alphaValue ?? -1) scroll=\(textView?.enclosingScrollView?.frame ?? .zero) contentBounds=\(content.bounds)"
            )
        }
    }

    static func writeDebugTrace(_ message: String) {
        let line = "\(Date()) \(message)\n"
        let url = URL(fileURLWithPath: "/tmp/pkbrain-display.log")
        if let handle = try? FileHandle(forWritingTo: url) {
            handle.seekToEndOfFile()
            handle.write(line.data(using: .utf8) ?? Data())
            try? handle.close()
        } else {
            try? line.data(using: .utf8)?.write(to: url)
        }
    }

    private static func firstTextView(in view: NSView) -> NSTextView? {
        if let textView = view as? NSTextView { return textView }
        for subview in view.subviews {
            if let found = firstTextView(in: subview) { return found }
        }
        return nil
    }

    func windowDidMove(_ notification: Notification) {
        guard let window else { return }
        noteDocument.updateFrame(window.frame)
    }

    func windowWillMove(_ notification: Notification) {
        guard allowsDocking, edgeTab == nil, moveTimer == nil,
              NSEvent.pressedMouseButtons & 1 != 0, let original = window?.frame else { return }
        // AppKit runs its own title-bar tracking loop. Commit only on release,
        // so moving past an edge or across displays never docks mid-drag.
        let timer = Timer(timeInterval: 0.04, repeats: true) { [weak self] timer in
            guard NSEvent.pressedMouseButtons & 1 == 0 else { return }
            timer.invalidate()
            self?.moveTimer = nil
            let point = NSEvent.mouseLocation
            guard let self, let window = self.window, window.isVisible, window.frame != original,
                  let screen = NSScreen.atNotePointer(point),
                  let side = Self.nearEdge(point, of: screen, margin: 20) else { return }
            let center = side.isVertical ? point.y : point.x
            self.dock(side, on: screen, center: center)
        }
        moveTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    /// Title bar: double-click left/right half to dock on that side. Bottom
    /// action bar: double-click its centre to dock at the bottom of the screen.
    private func installDoubleClickDock() {
        doubleClickMonitor = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { [weak self] event in
            guard let self, self.allowsDocking, event.window === self.window,
                  event.clickCount == 2, let content = self.window?.contentView,
                  let window = self.window, let screen = window.screen ?? NSScreen.main
            else { return event }
            let location = event.locationInWindow

            if location.y >= content.bounds.height - 44 {
                let side: NoteEdgePlacement.Side = location.x < content.bounds.midX ? .left : .right
                self.dock(side, on: screen, center: window.frame.midY)
                return nil
            }

            if !self.settings.hideActionBar,
               location.y <= 44,
               location.x > content.bounds.width * 0.33,
               location.x < content.bounds.width * 0.67 {
                self.dock(.bottom, on: screen, center: window.frame.midX)
                return nil
            }

            return event
        }
    }

    private static func nearEdge(_ point: NSPoint, of screen: NSScreen, margin: CGFloat) -> NoteEdgePlacement.Side? {
        let area = screen.visibleFrame
        if point.x <= area.minX + margin { return .left }
        if point.x >= area.maxX - margin { return .right }
        if point.y <= area.minY + margin { return .bottom }
        if point.y >= area.maxY - margin { return .top }
        return nil
    }

    func dock(_ side: NoteEdgePlacement.Side, on screen: NSScreen, center: CGFloat) {
        guard allowsDocking, let window else { return }
        var placement = NoteEdgePlacement(side: side, fraction: 0, displayID: screen.noteDisplayID)
        placement.place(center: center, in: screen.visibleFrame)
        placement = adjustedPlacement(placement, in: screen.visibleFrame)
        let start = edgeTab?.frame ?? window.frame
        let wasFree = noteDocument.edgePlacement == nil
        if noteDocument.edgePlacement?.side != side {
            edgeTab?.orderOut(nil)
            edgeTab = nil
        }
        noteDocument.edgePlacement = placement
        let tab = tabForPlacement(placement)
        tab.setFrame(start, display: false)
        tab.orderFrontRegardless()
        window.orderOut(nil)
        (window as? NoteWindow)?.accessibilitySubroleOverride = .floatingWindow
        tab.slide(to: placement.tabFrame(in: screen.visibleFrame))
        if wasFree { notifyDeck() }
    }

    /// Tabs on the same edge shingle slightly (about 5% of their visible
    /// length) instead of sitting edge-to-edge or covering each other.
    private func adjustedPlacement(_ placement: NoteEdgePlacement, in area: CGRect) -> NoteEdgePlacement {
        let vertical = placement.side.isVertical
        let siblings = (siblingPlacements?() ?? [])
            .filter { $0.side == placement.side && $0.displayID == placement.displayID }
            .map { $0.tabFrame(in: area) }
        guard !siblings.isEmpty else { return placement }

        let frame = placement.tabFrame(in: area)
        let edgeLength = vertical ? frame.height : frame.width
        let panelPadding = max(0, edgeLength - NoteEdgeGeom.pageLong)
        let allowedOverlap = panelPadding + NoteEdgeGeom.pageLong * 0.05

        func overlapLength(_ lhs: CGRect, _ rhs: CGRect) -> CGFloat {
            let intersection = lhs.intersection(rhs)
            guard !intersection.isNull else { return 0 }
            return vertical ? intersection.height : intersection.width
        }

        func collides(_ candidate: CGRect) -> Bool {
            siblings.contains { overlapLength($0, candidate) > allowedOverlap + 0.5 }
        }

        if !collides(frame) { return placement }

        let requested = vertical ? frame.midY : frame.midX
        var candidates: [CGFloat] = [requested]
        for sibling in siblings {
            let minEdge = vertical ? sibling.minY : sibling.minX
            let maxEdge = vertical ? sibling.maxY : sibling.maxX
            candidates.append(minEdge - edgeLength / 2 + allowedOverlap)
            candidates.append(maxEdge + edgeLength / 2 - allowedOverlap)
        }

        var best = placement
        var bestOverlap = CGFloat.greatestFiniteMagnitude
        for center in candidates.sorted(by: { abs($0 - requested) < abs($1 - requested) }) {
            var candidate = placement
            candidate.place(center: center, in: area)
            let candidateFrame = candidate.tabFrame(in: area)
            if !collides(candidateFrame) { return candidate }
            let overlap = siblings.map { overlapLength($0, candidateFrame) }.max() ?? 0
            if overlap < bestOverlap {
                bestOverlap = overlap
                best = candidate
            }
        }
        return best
    }

    private func tabForPlacement(_ placement: NoteEdgePlacement) -> NoteEdgeTab {
        if let edgeTab { return edgeTab }
        let tab = NoteEdgeTab(document: noteDocument, side: placement.side)
        tab.onOpen = { [weak self] in self?.detachToCenter() }
        tab.onDock = { [weak self] side in
            guard let self, let placement = self.noteDocument.edgePlacement,
                  let screen = NSScreen.screens.first(where: { $0.noteDisplayID == placement.displayID })
                      ?? NSScreen.main
            else { return }
            let center: CGFloat
            if side.isVertical {
                center = self.edgeTab?.frame.midY ?? self.window?.frame.midY ?? screen.visibleFrame.midY
            } else {
                center = self.edgeTab?.frame.midX ?? self.window?.frame.midX ?? screen.visibleFrame.midX
            }
            self.dock(side, on: screen, center: center)
        }
        tab.onDrop = { [weak self] point, panelFrame in
            guard let self, let screen = NSScreen.atNotePointer(point) else { return }
            if let side = Self.nearEdge(point, of: screen, margin: 66) {
                let center = side.isVertical ? panelFrame.midY : panelFrame.midX
                self.dock(side, on: screen, center: center)
            } else {
                self.detachToCenter(on: screen)
            }
        }
        // External window managers (PKwindowsManagement) can still move the
        // tab through Accessibility. Snap it back to its edge placement.
        NotificationCenter.default.publisher(for: NSWindow.didMoveNotification, object: tab)
            .sink { [weak self, weak tab] _ in
                guard let self, let tab, tab === self.edgeTab,
                      !tab.isDragging, !tab.isSliding,
                      let placement = self.noteDocument.edgePlacement,
                      let screen = self.placementScreen(placement) else { return }
                let expected = placement.tabFrame(in: screen.visibleFrame)
                let frame = tab.frame
                if abs(frame.minX - expected.minX) > 0.5 || abs(frame.minY - expected.minY) > 0.5 {
                    tab.setFrame(expected, display: true)
                }
            }
            .store(in: &cancellables)
        edgeTab = tab
        return tab
    }

    private func placementScreen(_ placement: NoteEdgePlacement) -> NSScreen? {
        NSScreen.screens.first { $0.noteDisplayID == placement.displayID } ?? NSScreen.main
    }

    func showEdgeTab() {
        guard allowsDocking, let placement = noteDocument.edgePlacement,
              let screen = placementScreen(placement) else { return }
        let tab = tabForPlacement(placement)
        tab.setFrame(placement.tabFrame(in: screen.visibleFrame), display: true)
        tab.orderFrontRegardless()
    }

    func detachToCenter(on screen: NSScreen? = nil) {
        guard let placement = noteDocument.edgePlacement, let window,
              let area = (screen ?? placementScreen(placement))?.visibleFrame else { return }
        let size = NSSize(width: min(window.frame.width, area.width), height: min(window.frame.height, area.height))
        let target = NSRect(x: area.midX - size.width / 2, y: area.midY - size.height / 2,
                            width: size.width, height: size.height)
        if edgeTab?.isVisible == true { edgeTab?.slide(to: target) }
        window.setFrame(target, display: true)
        noteDocument.edgePlacement = nil
        (window as? NoteWindow)?.accessibilitySubroleOverride = .standardWindow
        if !noteDocument.pinned { window.level = .floating }
        window.makeKeyAndOrderFront(nil)
        window.orderFrontRegardless()
        edgeTab?.orderOut(nil)
        edgeTab = nil
        NSApp.activate(ignoringOtherApps: true)
        notifyDeck()
    }

    func hidePresentation() {
        window?.orderOut(nil)
        edgeTab?.orderOut(nil)
    }

    private func notifyDeck() {
        NotificationCenter.default.post(name: .pkbrainNoteEdgeChanged, object: noteDocument.id)
    }

    func windowDidBecomeKey(_ notification: Notification) {
        noteDocument.isFocused = true
        if !noteDocument.pinned {
            window?.level = .floating
        }
        onBecameKey(noteDocument.id)
    }

    func windowDidResignKey(_ notification: Notification) {
        noteDocument.isFocused = false
        if !noteDocument.pinned {
            window?.level = .normal
        }
    }

    func windowDidMiniaturize(_ notification: Notification) {
        NotificationCenter.default.post(name: .pkbrainNoteDeckRestore, object: noteDocument.id)
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        guard !isClosingProgrammatically else {
            return true
        }

        sender.orderOut(nil)
        NotificationCenter.default.post(name: .pkbrainNoteDeckRestore, object: noteDocument.id)
        onDocumentChanged()
        return false
    }

    func closeForRemoval() {
        moveTimer?.invalidate()
        edgeTab?.orderOut(nil)
        edgeTab = nil
        isClosingProgrammatically = true
        window?.delegate = nil
        close()
    }

    private func syncWindowFromDocument() {
        window?.title = noteDocument.windowTitle
        window?.backgroundColor = noteDocument.theme.backgroundNSColor
    }

    private func applyPinned(_ pinned: Bool) {
        guard let window else { return }
        window.level = pinned || window.isKeyWindow ? .floating : .normal
        if pinned {
            window.collectionBehavior.insert(.canJoinAllSpaces)
        } else {
            window.collectionBehavior.remove(.canJoinAllSpaces)
        }
    }

    private static func constrainedFrame(_ frame: NSRect) -> NSRect {
        let visibleFrames = NSScreen.screens.map(\.visibleFrame)

        if visibleFrames.contains(where: { visibleFrame in
            let intersection = visibleFrame.intersection(frame)
            return intersection.width >= 120 && intersection.height >= 120
        }) {
            return frame
        }

        guard let visibleFrame = NSScreen.main?.visibleFrame ?? visibleFrames.first else {
            return frame
        }

        let width = min(max(frame.width, 240), visibleFrame.width)
        let height = min(max(frame.height, 240), visibleFrame.height)
        let x = (visibleFrame.midX - width / 2).clamped(to: visibleFrame.minX...(visibleFrame.maxX - width))
        let y = (visibleFrame.midY - height / 2).clamped(to: visibleFrame.minY...(visibleFrame.maxY - height))

        return NSRect(x: x, y: y, width: width, height: height)
    }

    private static func positionWindowRandomly(_ window: NSWindow, requestedSize: NSSize) {        let visibleFrame = window.screen?.visibleFrame ?? NSScreen.main?.visibleFrame
        guard let visibleFrame else {
            window.center()
            return
        }

        let padding: CGFloat = 18
        let minX = visibleFrame.minX + padding
        let maxX = max(minX, visibleFrame.maxX - requestedSize.width - padding)
        let minY = visibleFrame.minY + padding
        let maxY = max(minY, visibleFrame.maxY - requestedSize.height - padding)

        // Bias towards the center, but allow wider spread like overlapping post-its.
        let centerX = (minX + maxX) / 2
        let centerY = (minY + maxY) / 2
        let rangeX = (maxX - minX) / 2
        let rangeY = (maxY - minY) / 2

        let dx = CGFloat.random(in: -rangeX...rangeX)
        let dy = CGFloat.random(in: -rangeY...rangeY)
        let x = (centerX + dx).clamped(to: minX...maxX)
        let y = (centerY + dy).clamped(to: minY...maxY)

        window.setFrameOrigin(NSPoint(x: x, y: y))
    }
}

/// The note window can hide its Accessibility subrole while docked, so the
/// window manager's "center all windows" ignores a note that is only a tab.
final class NoteWindow: NSWindow {
    var accessibilitySubroleOverride: NSAccessibility.Subrole?

    override func accessibilitySubrole() -> NSAccessibility.Subrole? {
        accessibilitySubroleOverride ?? super.accessibilitySubrole()
    }
}

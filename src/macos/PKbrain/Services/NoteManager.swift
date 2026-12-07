import AppKit
import Combine

final class NoteManager {
    private let settings: AppSettings
    private let storage: NoteStorage
    private var controllers: [UUID: NoteWindowController] = [:]
    private var orderedNoteIDs: [UUID] = []
    private var archived: [NoteData] = []
    private var trash: [TrashedNote] = []
    private var saveWorkItem: DispatchWorkItem?
    private var latestTheme: NoteTheme = .blueberry
    private let maxVersionsPerNote = 25
    private var lastFocusedNoteID: UUID?
    private var widgetSelectionObserver: AnyCancellable?
    /// Vrai si des fichiers de notes existent sur disque mais n'ont pas pu être
    /// chargés : empêche une sauvegarde vide de les écraser.
    private var didFailToLoadStoredNotes = false

    var onShowList: (() -> Void)?

    var storageURL: URL {
        storage.storageURL
    }

    var areAllNotesVisible: Bool {
        !controllers.isEmpty && orderedControllers().allSatisfy(\.presentationIsVisible)
    }

    init(settings: AppSettings, storage: NoteStorage? = nil) {
        self.settings = settings
        self.storage = storage ?? NoteStorage(storageDirectoryOverride: settings.storageDirectoryURL)
        widgetSelectionObserver = settings.$widgetNoteIDs
            .dropFirst()
            .debounce(for: .milliseconds(200), scheduler: DispatchQueue.main)
            .sink { [weak self] _ in self?.publishWidgets() }
    }

    func launch() {
        let state = storage.loadState()
        trash = state.trash
        archived = state.notes.filter(\.isArchived)
        let loadedNotes = state.notes.filter { !$0.isArchived }

        if loadedNotes.isEmpty && archived.isEmpty {
            didFailToLoadStoredNotes = storage.hasMarkdownNotesOnDisk
            if didFailToLoadStoredNotes {
                NSLog("PKbrain: des notes existent sur disque mais n'ont pas pu être chargées; aucun nouvel état vide ne sera sauvegardé")
            } else {
                createNote(NoteData(theme: .blueberry), activate: true, scheduleSave: true)
            }
        } else {
            let lastEditedID = loadedNotes.max(by: {
                ($0.updatedAt ?? .distantPast) < ($1.updatedAt ?? .distantPast)
            })?.id
            let reopenNotes = settings.reopenNotesOnLaunch
            loadedNotes.forEach { note in
                createNote(
                    note,
                    activate: false,
                    scheduleSave: false,
                    initiallyVisible: (reopenNotes || note.edgePlacement != nil) && note.isOpen
                )
            }
            lastFocusedNoteID = lastEditedID
        }
        publishWidgets()
    }

    func createNote() {
        let note = RandomContent.newNoteData(skipping: latestTheme)
        var data = note
        data.updatedAt = Date()
        createNote(data, activate: true, scheduleSave: true)
    }

    func createNote(prefillContent: String, activate: Bool = true) {
        let base = RandomContent.newNoteData(skipping: latestTheme)
        let note = NoteData(
            title: base.title,
            theme: base.theme,
            content: prefillContent,
            monospace: base.monospace,
            fontFamily: base.fontFamily,
            zoom: base.zoom,
            width: base.width,
            height: base.height,
            x: base.x,
            y: base.y,
            macFrameVersion: base.macFrameVersion,
            versions: base.versions,
            pinned: base.pinned,
            updatedAt: Date()
        )
        createNote(note, activate: activate, scheduleSave: true)
    }

    func createNote(
        _ data: NoteData,
        activate: Bool = true,
        scheduleSave: Bool = true,
        initiallyVisible: Bool = true
    ) {
        var activeData = data
        activeData.isArchived = false
        latestTheme = activeData.theme
        let document = NoteDocument(data: activeData)
        let controller = NoteWindowController(
            document: document,
            settings: settings,
            onNew: { [weak self] in self?.createNote() },
            onDelete: { [weak self, weak document] in
                guard let document else { return }
                self?.deleteNote(documentID: document.id)
            },
            onArchive: { [weak self, weak document] in
                guard let document else { return }
                self?.archiveNote(documentID: document.id)
            },
            onDock: { [weak self, id = document.id] side in self?.dockNote(id, side: side) },
            onSave: { [weak self] in self?.saveNow() },
            onShowEmoji: { NSApp.orderFrontCharacterPalette(nil) },
            onShowList: { [weak self] in self?.onShowList?() },
            onBecameKey: { [weak self] id in
                self?.lastFocusedNoteID = id
            },
            onDocumentChanged: { [weak self, weak document] in
                guard let document else { return }
                self?.latestTheme = document.theme
                self?.scheduleSave()
            }
        )

        document.onVersionSuggested = { [weak self, weak document] in
            guard let document else { return }
            self?.appendVersion(for: document)
        }

        controller.siblingPlacements = { [weak self] in
            self?.orderedControllers()
                .filter { $0.noteDocument.id != document.id }
                .compactMap { $0.noteDocument.edgePlacement } ?? []
        }

        controllers[document.id] = controller
        orderedNoteIDs.append(document.id)
        if initiallyVisible && document.edgePlacement != nil {
            controller.showEdgeTab()
        } else if initiallyVisible {
            controller.showWindow(nil)
        }

        if activate && document.edgePlacement == nil {
            if !initiallyVisible {
                controller.showWindow(nil)
            }
            controller.window?.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            lastFocusedNoteID = document.id
        }

        if scheduleSave {
            self.scheduleSave()
        }
    }

    private func dockNote(_ id: UUID, side: NoteEdgePlacement.Side) {
        guard let controller = controllers[id], let window = controller.window,
              let screen = window.screen ?? NSScreen.main else { return }
        let center = side.isVertical ? window.frame.midY : window.frame.midX
        controller.dock(side, on: screen, center: center)
    }

    /// Stick every active note to the same screen edge, spread along it.
    func stickAllNotes(to side: NoteEdgePlacement.Side) {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        let area = screen.visibleFrame
        let controllers = orderedControllers()
        guard !controllers.isEmpty else { return }

        let vertical = side.isVertical
        let panelLong = min(NoteEdgeGeom.panelLong, vertical ? area.height : area.width)
        let usable = max(0, (vertical ? area.height : area.width) - panelLong)
        let count = CGFloat(controllers.count)

        for (index, controller) in controllers.enumerated() {
            let center: CGFloat
            if vertical {
                center = area.minY + panelLong / 2 + usable * (CGFloat(index) + 0.5) / count
            } else {
                center = area.minX + panelLong / 2 + usable * (CGFloat(index) + 0.5) / count
            }
            controller.dock(side, on: screen, center: center)
        }
        scheduleSave()
    }

    func showAllNotes() {
        if controllers.isEmpty {
            if archived.isEmpty {
                createNote(NoteData(theme: .blueberry), activate: true, scheduleSave: true)
            }
            return
        }

        orderedControllers().forEach { controller in
            if controller.noteDocument.edgePlacement != nil {
                controller.showEdgeTab()
                return
            }
            controller.showWindow(nil)
            controller.window?.deminiaturize(nil)
            controller.window?.orderFront(nil)
        }

        orderedControllers().first { $0.noteDocument.edgePlacement == nil }?.window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        scheduleSave()
    }

    func hideAllNotes(keepingEdgeTabs: Bool = true) {
        orderedControllers().forEach { controller in
            if !keepingEdgeTabs || controller.noteDocument.edgePlacement == nil {
                controller.hidePresentation()
            }
        }
        scheduleSave()
    }

    func deleteActiveNote() {
        guard let controller = activeController() else {
            return
        }

        deleteNote(documentID: controller.noteDocument.id)
    }

    func deleteNote(documentID: UUID) {
        guard let controller = controllers.removeValue(forKey: documentID) else {
            return
        }

        orderedNoteIDs.removeAll { $0 == documentID }
        var data = controller.noteDocument.package()
        data.edgePlacement = nil
        trash.insert(TrashedNote(note: data), at: 0)
        controller.closeForRemoval()
        saveNow()
    }

    func archiveNote(documentID: UUID) {
        guard let controller = controllers.removeValue(forKey: documentID) else { return }
        orderedNoteIDs.removeAll { $0 == documentID }

        var note = controller.noteDocument.package()
        note.edgePlacement = nil
        note.isArchived = true
        note.isOpen = false
        archived.removeAll { $0.id == note.id }
        archived.insert(note, at: 0)
        if lastFocusedNoteID == documentID {
            lastFocusedNoteID = orderedNoteIDs.first
        }

        controller.closeForRemoval()
        saveNow()
    }

    func focusNote(documentID: UUID) {
        guard let controller = controllers[documentID] else {
            NSLog("PKbrain: focusNote — contrôleur introuvable pour %@", documentID.uuidString)
            return
        }
        NSLog("PKbrain: focusNote — %@ (%d chars)", controller.noteDocument.title, controller.noteDocument.content.count)
        NoteWindowController.writeDebugTrace("focusNote « \(controller.noteDocument.title) » document=\(controller.noteDocument.content.count) chars")

        if controller.noteDocument.edgePlacement != nil {
            controller.detachToCenter()
        } else {
            controller.showWindow(nil)
        }
        controller.window?.deminiaturize(nil)
        controller.window?.makeKeyAndOrderFront(nil)
        controller.window?.orderFrontRegardless()
        NSApp.activate(ignoringOtherApps: true)
        lastFocusedNoteID = documentID
        scheduleSave()
    }

    func focusLastFocusedNote() {
        guard let id = lastFocusedNoteID else {
            createNote()
            return
        }
        focusNote(documentID: id)
    }

    func menuEntries(excludingEdgeTabs: Bool = false) -> [NoteMenuEntry] {
        orderedControllers().compactMap { controller in
            if excludingEdgeTabs && controller.noteDocument.edgePlacement != nil { return nil }
            return NoteMenuEntry(
                id: controller.noteDocument.id,
                title: controller.noteDocument.title.isEmpty ? "Untitled" : controller.noteDocument.title,
                theme: controller.noteDocument.theme,
                preview: controller.noteDocument.content,
                edgeSide: controller.noteDocument.edgePlacement?.side
            )
        }
    }

    var documents: [NoteDocument] {
        orderedControllers().map { $0.noteDocument }
    }

    func toggleListForActiveNote() {
        activeController()?.noteDocument.toggleList()
    }

    func toggleMonospaceForActiveNote() {
        guard let document = activeController()?.noteDocument else {
            return
        }

        document.monospace.toggle()
    }

    func togglePinForActiveNote() {
        guard let document = activeController()?.noteDocument else {
            return
        }
        document.pinned.toggle()
    }

    func zoomActiveNote(by delta: Int) {
        guard let document = activeController()?.noteDocument else {
            return
        }

        if delta > 0 {
            document.zoomIn()
        } else {
            document.zoomOut()
        }
    }

    func resetZoomForActiveNote() {
        activeController()?.noteDocument.resetZoom()
    }

    func scheduleSave() {
        saveWorkItem?.cancel()

        let workItem = DispatchWorkItem { [weak self] in
            self?.saveNow()
        }

        saveWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(900), execute: workItem)
    }

    func saveNow() {
        saveWorkItem?.cancel()
        saveWorkItem = nil

        let notePayload: [NoteData] = orderedControllers().map { controller in
            var data = controller.noteDocument.package()
            data.isOpen = data.edgePlacement == nil ? controller.window?.isVisible ?? true : controller.presentationIsVisible
            return data
        }
        let archivePayload = archived.map { archivedNote -> NoteData in
            var note = archivedNote
            note.isArchived = true
            note.isOpen = false
            return note
        }

        if notePayload.isEmpty && archivePayload.isEmpty && didFailToLoadStoredNotes {
            NSLog("PKbrain: sauvegarde annulée : les notes stockées n'ont pas pu être chargées")
            return
        }

        let state = SavedState(
            notes: notePayload + archivePayload,
            trash: trash
        )
        storage.saveState(state)
        NoteWidgetPublisher.publish(notes: notePayload, allowedIDs: settings.widgetNoteIDs)
    }

    private func publishWidgets() {
        NoteWidgetPublisher.publish(
            notes: orderedControllers().map { $0.noteDocument.package() },
            allowedIDs: settings.widgetNoteIDs
        )
    }

    var trashedNotes: [TrashedNote] {
        trash
    }

    var archivedNotes: [NoteData] {
        archived.sorted { ($0.updatedAt ?? .distantPast) > ($1.updatedAt ?? .distantPast) }
    }

    func trashedNote(id: UUID) -> TrashedNote? {
        trash.first(where: { $0.id == id })
    }

    func archivedNote(id: UUID) -> NoteData? {
        archived.first(where: { $0.id == id })
    }

    func restoreFromTrash(_ trashedID: UUID) {
        guard let index = trash.firstIndex(where: { $0.id == trashedID }) else { return }
        let item = trash.remove(at: index)
        createNote(item.note, activate: true, scheduleSave: true)
        saveNow()
    }

    func restoreFromArchive(_ archivedID: UUID) {
        guard let index = archived.firstIndex(where: { $0.id == archivedID }) else { return }
        var note = archived.remove(at: index)
        note.isArchived = false
        note.isOpen = true
        createNote(note, activate: true, scheduleSave: true)
        saveNow()
    }

    func moveArchivedToTrash(_ archivedID: UUID) {
        guard let index = archived.firstIndex(where: { $0.id == archivedID }) else { return }
        var note = archived.remove(at: index)
        note.isArchived = false
        note.isOpen = false
        trash.insert(TrashedNote(note: note), at: 0)
        saveNow()
    }

    func deletePermanently(_ trashedID: UUID) {
        trash.removeAll { $0.id == trashedID }
        saveNow()
    }

    private func appendVersion(for document: NoteDocument) {
        let version = NoteVersion(
            date: Date(),
            title: document.title,
            content: document.content,
            theme: document.theme,
            monospace: document.monospace,
            fontFamily: document.fontFamily,
            zoom: document.zoom
        )

        if let last = document.versions.last,
           last.title == version.title,
           last.content == version.content,
           last.theme == version.theme,
           last.monospace == version.monospace,
           last.fontFamily == version.fontFamily,
           last.zoom == version.zoom
        {
            return
        }

        document.versions.append(version)
        if document.versions.count > maxVersionsPerNote {
            document.versions.removeFirst(document.versions.count - maxVersionsPerNote)
        }

        scheduleSave()
    }

    private func activeController() -> NoteWindowController? {
        if let keyWindow = NSApp.keyWindow,
           let controller = controllers.values.first(where: { $0.window === keyWindow }) {
            return controller
        }

        if let mainWindow = NSApp.mainWindow,
           let controller = controllers.values.first(where: { $0.window === mainWindow }) {
            return controller
        }

        return orderedControllers().first
    }

    private func orderedControllers() -> [NoteWindowController] {
        orderedNoteIDs.compactMap { controllers[$0] }
    }
}

struct NoteMenuEntry {
    let id: UUID
    let title: String
    let theme: NoteTheme
    var preview: String = ""
    var edgeSide: NoteEdgePlacement.Side?
}

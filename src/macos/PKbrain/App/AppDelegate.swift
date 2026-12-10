import AppKit
import Combine
import Carbon.HIToolbox

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let settings = AppSettings()
    private lazy var manager = NoteManager(settings: settings)
    private var notesListWindowController: NotesListWindowController?
    private var whatsNewWindowController: WhatsNewWindowController?
    private var commandPaletteWindowController: CommandPaletteWindowController?
    private var clipboardWindowController: ClipboardWindowController?
    private var statusMenuController: StatusMenuController?
    private var edgeNotesDeck: EdgeDeckManager?
    private var notesStuckToEdges = false
    private var cancellables: Set<AnyCancellable> = []
    private var globalHotKeyNewRef: EventHotKeyRef?
    private var globalHotKeyLastRef: EventHotKeyRef?
    private var globalHotKeyClipboardDrawerRef: EventHotKeyRef?
    private var globalHotKeyClipboardWindowRef: EventHotKeyRef?
    private var globalHotKeyClipboardWindowFallbackRef: EventHotKeyRef?
    private var globalHotKeyShowAllNotesRef: EventHotKeyRef?
    private var globalHotKeyScreenshotOCRRef: EventHotKeyRef?
    private var globalHotKeyHandlerRef: EventHandlerRef?
    private var globalShowAllNotesMonitor: Any?
    private var lastShowAllNotesToggleTime: TimeInterval = 0
    private weak var toggleAllNotesMenuItem: NSMenuItem?
    private var lastExternalApplication: NSRunningApplication?
    private lazy var autoBackupService = AutoBackupService(
        settings: settings,
        sourceDirectoryProvider: { [weak self] in self?.manager.storageURL.deletingLastPathComponent() },
        prepareForBackup: { [weak self] in
            self?.manager.saveNow()
            self?.clipboard.saveNow()
        }
    )
    private lazy var clipboard = ClipboardManager(
        persistence: ClipboardPersistence(baseDirectory: manager.storageURL.deletingLastPathComponent())
    )
    private lazy var screenshotOCRService = ScreenshotOCRService(settings: settings)
    func applicationDidFinishLaunching(_ notification: Notification) {
        FontRegistrar.registerBundledFonts()
        ensureApplicationIconForDirectRuns()
        observeSettings()
        buildMainMenu()
        UpdaterManager.shared.start()
        manager.onShowList = { [weak self] in self?.showNotesList(nil) }
        manager.launch()
        buildStatusMenu()
        edgeNotesDeck = EdgeDeckManager(
            entriesProvider: { [weak self] in self?.manager.menuEntries(excludingEdgeTabs: true) ?? [] },
            onNoteSelected: { [weak self] noteID in
                NSApp.activate(ignoringOtherApps: true)
                self?.manager.focusNote(documentID: noteID)
            },
            onNewNote: { [weak self] in
                NSApp.activate(ignoringOtherApps: true)
                self?.manager.createNote()
            }
        )
        edgeNotesDeck?.setActiveSides(settings.activeDeckSides)
        edgeNotesDeck?.setVisible(settings.edgeDeckVisible)
        edgeNotesDeck?.rebuild()
        registerGlobalHotKey()
        donateSpotlightActivities()
        clipboard.start()
        _ = autoBackupService
        observeActiveApplications()
        handleLaunchArguments()
        NSApp.activate(ignoringOtherApps: true)
        presentWhatsNewIfNeeded()
    }

    /// Affiche automatiquement les Nouveautés au premier lancement après une
    /// mise à jour. La comparaison porte sur la version de base (sans suffixe
    /// -dev) pour ne pas rouvrir la fenêtre à chaque build Dev du même cycle.
    private func presentWhatsNewIfNeeded() {
        guard !ProcessInfo.processInfo.arguments.contains("--open-settings") else { return }

        let installedVersion = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        guard !installedVersion.isEmpty else { return }

        let baseVersion = installedVersion.split(separator: "-").first.map(String.init) ?? installedVersion
        let key = "last-launched-base-version"
        let previous = UserDefaults.standard.string(forKey: key)
        UserDefaults.standard.set(baseVersion, forKey: key)

        // Première installation : pas de fenêtre. Mise à jour : on affiche.
        let hasLaunchedBefore = UserDefaults.standard.bool(forKey: "SUHasLaunchedBefore")
        let isUpdate = (previous != nil && previous != baseVersion)
            || (previous == nil && hasLaunchedBefore)
        guard isUpdate, WhatsNewProvider.section(for: baseVersion) != nil else { return }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
            guard let self else { return }
            if self.whatsNewWindowController == nil {
                self.whatsNewWindowController = WhatsNewWindowController(version: installedVersion)
            }
            self.whatsNewWindowController?.showWindow(nil)
            self.whatsNewWindowController?.window?.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    /// Arguments de lancement (QA/script) : `--open-settings [section]`
    /// ouvre la fenêtre PKclipboard directement en mode Réglages sur la
    /// section demandée (about, support, library, general, shortcuts…).
    private func handleLaunchArguments() {
        let args = ProcessInfo.processInfo.arguments
        guard let flag = args.firstIndex(of: "--open-settings") else { return }
        let raw = args.indices.contains(flag + 1) ? args[flag + 1] : "general"
        let aliases: [String: PKSettingsSection] = [
            "general": .general,
            "shortcuts": .shortcuts,
            "lab": .lab,
            "stickies": .stickies,
            "clipboard": .clipboard,
            "pkclipboard": .clipboard,
            "drawer": .drawer,
            "library": .library,
            "support": .support,
            "about": .about,
        ]
        let section = aliases[raw.lowercased()] ?? PKSettingsSection(rawValue: raw) ?? .general
        DispatchQueue.main.async {
            self.showClipboardWindowSettings(nil, section: section)
        }
    }

    private func observeActiveApplications() {
        if let frontmost = NSWorkspace.shared.frontmostApplication {
            rememberExternalApplication(frontmost)
        }

        NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didActivateApplicationNotification)
            .compactMap { notification in
                notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            }
            .sink { [weak self] app in
                self?.rememberExternalApplication(app)
            }
            .store(in: &cancellables)
    }

    private func rememberExternalApplication(_ app: NSRunningApplication) {
        guard app.processIdentifier != ProcessInfo.processInfo.processIdentifier else { return }
        lastExternalApplication = app
    }

    private func clipboardTargetApp(_ candidate: NSRunningApplication?) -> NSRunningApplication? {
        if let candidate,
           candidate.processIdentifier != ProcessInfo.processInfo.processIdentifier
        {
            return candidate
        }
        return lastExternalApplication
    }

    private func ensureApplicationIconForDirectRuns() {
        // When launched via `swift run`, the process can miss bundle icon metadata
        // and appear blank in Cmd+Tab. Provide a deterministic fallback icon.
        if NSApp.applicationIconImage.size.width > 0, NSApp.applicationIconImage.size.height > 0 {
            return
        }

        let candidates = [
            Bundle.main.url(forResource: "PKbrain", withExtension: "icns"),
            Bundle.main.url(forResource: "PKbrainStatus", withExtension: "png"),
            URL(fileURLWithPath: #filePath)
                .deletingLastPathComponent() // App
                .deletingLastPathComponent() // PKbrain
                .deletingLastPathComponent() // macos
                .deletingLastPathComponent() // PKbrainOS
                .deletingLastPathComponent() // repo root
                .appendingPathComponent("submodules/jorts/data/icons/default/hicolor/512.png")
        ].compactMap { $0 }

        for url in candidates {
            if let image = NSImage(contentsOf: url), image.size.width > 0, image.size.height > 0 {
                NSApp.applicationIconImage = image
                return
            }
        }
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        // Enables Raycast / Alfred / scripts via: open "pkbrain://new"
        for url in urls {
            handleExternalURL(url)
        }
    }

    func application(
        _ application: NSApplication,
        continue userActivity: NSUserActivity,
        restorationHandler: @escaping ([any NSUserActivityRestoring]) -> Void
    ) -> Bool {
        // Enables Spotlight suggestions / Siri predictions when the activity is donated.
        if handleExternalUserActivity(userActivity) {
            return true
        }
        return false
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        // Clic sur l'icône du Dock : bascule unique. Notes toutes visibles →
        // on masque ; sinon on affiche tout (y compris les notes réduites).
        performAllNotesToggle()
        return true
    }

    /// Clic droit sur l'icône du Dock : même bascule, avec un libellé aligné
    /// sur le menu Fenêtre et le menu de la barre des menus.
    func applicationDockMenu(_ sender: NSApplication) -> NSMenu? {
        let dockMenu = NSMenu()
        let isVisible = manager.areAllNotesVisible
        let item = NSMenuItem(
            title: localizedString(isVisible ? "hide_all_notes" : "show_all_notes"),
            action: #selector(toggleAllNotesFromDock(_:)),
            keyEquivalent: ""
        )
        item.target = self
        if let symbol = NSImage(systemSymbolName: isVisible ? "eye.slash" : "eye", accessibilityDescription: nil) {
            symbol.isTemplate = true
            symbol.size = NSSize(width: 16, height: 16)
            item.image = symbol
        }
        dockMenu.addItem(item)
        dockMenu.addItem(stickAllNotesMenuItem())
        dockMenu.addItem(.separator())
        let updateItem = NSMenuItem(
            title: localizedString("about.checkForUpdates"),
            action: #selector(checkForUpdatesFromDock(_:)),
            keyEquivalent: ""
        )
        updateItem.target = self
        dockMenu.addItem(updateItem)
        return dockMenu
    }

    @objc private func toggleAllNotesFromDock(_ sender: Any?) {
        performAllNotesToggle()
    }

    private func stickAllNotesMenuItem() -> NSMenuItem {
        let item = NSMenuItem(title: localizedString("stick_all_notes"), action: nil, keyEquivalent: "")
        let submenu = NSMenu()
        for side in [NoteEdgePlacement.Side.top, .bottom, .left, .right] {
            let title: String = switch side {
            case .top: localizedString("position_top")
            case .bottom: localizedString("position_bottom")
            case .left: localizedString("position_left")
            case .right: localizedString("position_right")
            }
            let sub = NSMenuItem(title: title, action: #selector(stickAllNotes(_:)), keyEquivalent: "")
            sub.target = self
            sub.representedObject = side.rawValue
            submenu.addItem(sub)
        }
        item.submenu = submenu
        if let symbol = NSImage(systemSymbolName: "pin.fill", accessibilityDescription: nil) {
            symbol.isTemplate = true
            symbol.size = NSSize(width: 16, height: 16)
            item.image = symbol
        }
        return item
    }

    @objc private func stickAllNotes(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let side = NoteEdgePlacement.Side(rawValue: raw) else { return }
        manager.stickAllNotes(to: side)
    }

    @MainActor @objc private func checkForUpdatesFromDock(_ sender: Any?) {
        UpdaterManager.shared.checkForUpdates()
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        manager.saveNow()
        return .terminateNow
    }

    /// About ouvre l'onglet À propos des Réglages (pattern PKmonitor) :
    /// versions Stable/Dev, crédits des inspirations et Ko-fi y vivent.
    @objc private func showAbout(_ sender: Any?) {
        showClipboardWindowSettings(sender, section: .about)
    }

    @objc private func newNote(_ sender: Any?) {
        manager.createNote()
    }

    private func registerGlobalHotKey() {
        // Global shortcuts.
        // Warning: these can conflict with some input source / system shortcuts.
        let signature = OSType("JRTS".fourCharCodeValue)
        let focusLastShortcut = settings.shortcut(for: .focusLastNoteGlobal)
        let newNoteShortcut = settings.shortcut(for: .newNoteGlobal)
        let clipboardDrawerShortcut = settings.shortcut(for: .showClipboardDrawer)
        let clipboardWindowShortcut = settings.shortcut(for: .showClipboardWindow)
        let showAllNotesShortcut = settings.shortcut(for: .showAllNotes)
        // Focus last note (or create if none)
        let newID = EventHotKeyID(signature: signature, id: 1)
        let focusStatus = RegisterEventHotKey(
            keyCode(for: focusLastShortcut.key),
            focusLastShortcut.modifier.carbonFlags,
            newID,
            GetApplicationEventTarget(),
            0,
            &globalHotKeyNewRef
        )
        if focusStatus != noErr { globalHotKeyNewRef = nil }

        // New note
        let lastID = EventHotKeyID(signature: signature, id: 2)
        let newStatus = RegisterEventHotKey(
            keyCode(for: newNoteShortcut.key),
            newNoteShortcut.modifier.carbonFlags,
            lastID,
            GetApplicationEventTarget(),
            0,
            &globalHotKeyLastRef
        )
        if newStatus != noErr { globalHotKeyLastRef = nil }

        // Clipboard drawer (configurable global shortcut).
        let clipboardID = EventHotKeyID(signature: signature, id: 3)
        let clipboardStatus = RegisterEventHotKey(
            keyCode(for: clipboardDrawerShortcut.key),
            clipboardDrawerShortcut.modifier.carbonFlags,
            clipboardID,
            GetApplicationEventTarget(),
            0,
            &globalHotKeyClipboardDrawerRef
        )
        if clipboardStatus != noErr {
            NSLog("PKbrain: failed to register clipboard drawer shortcut (status %d)", clipboardStatus)
            globalHotKeyClipboardDrawerRef = nil
        } else {
            NSLog("PKbrain: registered clipboard drawer shortcut")
        }

        // Clipboard standard window (configurable global shortcut)
        let clipboardWindowID = EventHotKeyID(signature: signature, id: 4)
        let clipboardWindowStatus = RegisterEventHotKey(
            keyCode(for: clipboardWindowShortcut.key),
            clipboardWindowShortcut.modifier.carbonFlags,
            clipboardWindowID,
            GetApplicationEventTarget(),
            0,
            &globalHotKeyClipboardWindowRef
        )
        if clipboardWindowStatus != noErr { globalHotKeyClipboardWindowRef = nil }

        // Fallback hardcoded global shortcut to guarantee immediate availability.
        // Cmd+Option+V.
        let clipboardWindowFallbackID = EventHotKeyID(signature: signature, id: 5)
        let fallbackStatus = RegisterEventHotKey(
            UInt32(kVK_ANSI_V),
            UInt32(cmdKey | optionKey),
            clipboardWindowFallbackID,
            GetApplicationEventTarget(),
            0,
            &globalHotKeyClipboardWindowFallbackRef
        )
        if fallbackStatus != noErr { globalHotKeyClipboardWindowFallbackRef = nil }

        // Show / hide all notes (configurable global shortcut).
        let showAllNotesID = EventHotKeyID(signature: signature, id: 6)
        let showAllNotesStatus = RegisterEventHotKey(
            keyCode(for: showAllNotesShortcut.key),
            showAllNotesShortcut.modifier.carbonFlags,
            showAllNotesID,
            GetApplicationEventTarget(),
            0,
            &globalHotKeyShowAllNotesRef
        )
        if showAllNotesStatus != noErr {
            NSLog("PKbrain: failed to register global show/hide shortcut (status %d)", showAllNotesStatus)
            globalHotKeyShowAllNotesRef = nil
        } else {
            NSLog("PKbrain: registered global show/hide shortcut")
        }

        // Screenshot OCR (configurable global shortcut).
        let screenshotOCRShortcut = settings.shortcut(for: .screenshotOCR)
        let screenshotOCRID = EventHotKeyID(signature: signature, id: 7)
        let screenshotOCRStatus = RegisterEventHotKey(
            keyCode(for: screenshotOCRShortcut.key),
            screenshotOCRShortcut.modifier.carbonFlags,
            screenshotOCRID,
            GetApplicationEventTarget(),
            0,
            &globalHotKeyScreenshotOCRRef
        )
        if screenshotOCRStatus != noErr { globalHotKeyScreenshotOCRRef = nil }

        installGlobalHotKeyHandlerIfNeeded()
        installGlobalShowAllNotesMonitor(shortcut: showAllNotesShortcut)
    }

    private func unregisterGlobalHotKeys() {
        if let globalHotKeyNewRef {
            UnregisterEventHotKey(globalHotKeyNewRef)
            self.globalHotKeyNewRef = nil
        }
        if let globalHotKeyLastRef {
            UnregisterEventHotKey(globalHotKeyLastRef)
            self.globalHotKeyLastRef = nil
        }
        if let globalHotKeyClipboardDrawerRef {
            UnregisterEventHotKey(globalHotKeyClipboardDrawerRef)
            self.globalHotKeyClipboardDrawerRef = nil
        }
        if let globalHotKeyClipboardWindowRef {
            UnregisterEventHotKey(globalHotKeyClipboardWindowRef)
            self.globalHotKeyClipboardWindowRef = nil
        }
        if let globalHotKeyClipboardWindowFallbackRef {
            UnregisterEventHotKey(globalHotKeyClipboardWindowFallbackRef)
            self.globalHotKeyClipboardWindowFallbackRef = nil
        }
        if let globalHotKeyShowAllNotesRef {
            UnregisterEventHotKey(globalHotKeyShowAllNotesRef)
            self.globalHotKeyShowAllNotesRef = nil
        }
        if let globalHotKeyScreenshotOCRRef {
            UnregisterEventHotKey(globalHotKeyScreenshotOCRRef)
            self.globalHotKeyScreenshotOCRRef = nil
        }
        if let globalShowAllNotesMonitor {
            NSEvent.removeMonitor(globalShowAllNotesMonitor)
            self.globalShowAllNotesMonitor = nil
        }
    }

    private func installGlobalShowAllNotesMonitor(shortcut: KeyboardShortcutSetting) {
        guard globalShowAllNotesMonitor == nil else { return }
        let expectedKeyCode = UInt16(keyCode(for: shortcut.key))
        let expectedModifiers = shortcut.modifier.flags.intersection(.deviceIndependentFlagsMask)

        // Carbon hot keys are the primary mechanism. This monitor is a fallback
        // for recent macOS versions where RegisterEventHotKey may report success
        // but fail to dispatch while another application is active.
        globalShowAllNotesMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard event.keyCode == expectedKeyCode,
                  event.modifierFlags.intersection(.deviceIndependentFlagsMask) == expectedModifiers
            else { return }
            NSLog("PKbrain: received monitored show/hide shortcut")
            DispatchQueue.main.async {
                self?.toggleAllNotesVisibility()
            }
        }
    }

    private func installGlobalHotKeyHandlerIfNeeded() {
        guard globalHotKeyHandlerRef == nil else { return }
        var eventType = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let handler: EventHandlerUPP = { _, eventRef, userData in
            guard let userData else { return noErr }
            let delegate = Unmanaged<AppDelegate>.fromOpaque(userData).takeUnretainedValue()
            delegate.handleGlobalHotKey(eventRef)
            return noErr
        }
        InstallEventHandler(
            GetApplicationEventTarget(),
            handler,
            1,
            &eventType,
            UnsafeMutableRawPointer(Unmanaged.passUnretained(self).toOpaque()),
            &globalHotKeyHandlerRef
        )
    }

    private func keyCode(for key: String) -> UInt32 {
        switch key.lowercased() {
        case "space": return UInt32(kVK_Space)
        case "0": return UInt32(kVK_ANSI_0)
        case "1": return UInt32(kVK_ANSI_1)
        case "2": return UInt32(kVK_ANSI_2)
        case "3": return UInt32(kVK_ANSI_3)
        case "4": return UInt32(kVK_ANSI_4)
        case "5": return UInt32(kVK_ANSI_5)
        case "6": return UInt32(kVK_ANSI_6)
        case "7": return UInt32(kVK_ANSI_7)
        case "8": return UInt32(kVK_ANSI_8)
        case "9": return UInt32(kVK_ANSI_9)
        case "[": return UInt32(kVK_ANSI_LeftBracket)
        case "]": return UInt32(kVK_ANSI_RightBracket)
        case "a": return UInt32(kVK_ANSI_A)
        case "b": return UInt32(kVK_ANSI_B)
        case "c": return UInt32(kVK_ANSI_C)
        case "d": return UInt32(kVK_ANSI_D)
        case "e": return UInt32(kVK_ANSI_E)
        case "f": return UInt32(kVK_ANSI_F)
        case "g": return UInt32(kVK_ANSI_G)
        case "h": return UInt32(kVK_ANSI_H)
        case "i": return UInt32(kVK_ANSI_I)
        case "j": return UInt32(kVK_ANSI_J)
        case "k": return UInt32(kVK_ANSI_K)
        case "l": return UInt32(kVK_ANSI_L)
        case "m": return UInt32(kVK_ANSI_M)
        case "n": return UInt32(kVK_ANSI_N)
        case "o": return UInt32(kVK_ANSI_O)
        case "p": return UInt32(kVK_ANSI_P)
        case "q": return UInt32(kVK_ANSI_Q)
        case "r": return UInt32(kVK_ANSI_R)
        case "s": return UInt32(kVK_ANSI_S)
        case "t": return UInt32(kVK_ANSI_T)
        case "u": return UInt32(kVK_ANSI_U)
        case "v": return UInt32(kVK_ANSI_V)
        case "w": return UInt32(kVK_ANSI_W)
        case "x": return UInt32(kVK_ANSI_X)
        case "y": return UInt32(kVK_ANSI_Y)
        case "z": return UInt32(kVK_ANSI_Z)
        default: return UInt32(kVK_Space)
        }
    }

    private func handleGlobalHotKey(_ event: EventRef?) {
        guard let event else { return }
        let frontmostAppBeforeHandling = NSWorkspace.shared.frontmostApplication
        let keyWindowBeforeHandling = NSApp.keyWindow
        let firstResponderBeforeHandling = keyWindowBeforeHandling?.firstResponder
        var hotKeyID = EventHotKeyID()
        let status = GetEventParameter(
            event,
            EventParamName(kEventParamDirectObject),
            EventParamType(typeEventHotKeyID),
            nil,
            MemoryLayout<EventHotKeyID>.size,
            nil,
            &hotKeyID
        )
        guard status == noErr else { return }
        guard hotKeyID.signature == OSType("JRTS".fourCharCodeValue) else { return }

        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            switch hotKeyID.id {
            case 1:
                self.manager.focusLastFocusedNote()
            case 2:
                self.manager.createNote()
            case 3:
                self.showClipboard(
                    targetApp: self.clipboardTargetApp(frontmostAppBeforeHandling),
                    targetWindow: keyWindowBeforeHandling,
                    targetResponder: firstResponderBeforeHandling
                )
            case 4:
                self.showClipboardWindow(targetApp: self.clipboardTargetApp(frontmostAppBeforeHandling))
            case 5:
                self.showClipboardWindow(targetApp: self.clipboardTargetApp(frontmostAppBeforeHandling))
            case 6:
                NSLog("PKbrain: received global show/hide shortcut")
                self.toggleAllNotesVisibility()
            case 7:
                self.screenshotOCRService.start()
            default:
                break
            }
        }
    }

    @objc private func saveAll(_ sender: Any?) {
        manager.saveNow()
    }

    @objc private func showAllNotes(_ sender: Any?) {
        // ⌘⌥A must always toggle, matching the global hotkey. When the app is
        // focused the menu key equivalent fires alongside the hotkey; if this
        // only "showed", it would immediately re-open the notes the hotkey just
        // hid. Both paths go through the debounced toggle.
        toggleAllNotesVisibility()
    }

    private func toggleAllNotesVisibility() {
        // A single physical key press can be observed by both Carbon and the
        // global NSEvent fallback. Coalesce those callbacks into one toggle.
        let now = ProcessInfo.processInfo.systemUptime
        guard now - lastShowAllNotesToggleTime > 0.25 else { return }
        lastShowAllNotesToggleTime = now
        performAllNotesToggle()
    }

    /// Bascule réelle, sans anti-rebond : le Dock et son menu contextuel
    /// n'ont pas de doublon d'événement à fusionner.
    private func performAllNotesToggle() {
        if manager.areAllNotesVisible {
            manager.hideAllNotes()
        } else {
            manager.showAllNotes()
        }
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        // Keep the Window menu label in sync with the actual state so ⌘⌥A
        // reads as "Hide all notes" when the notes are currently shown.
        guard let item = toggleAllNotesMenuItem, menu === item.menu else { return }
        let showHideKey = manager.areAllNotesVisible ? "hide_all_notes" : "show_all_notes"
        item.title = localizedString(showHideKey)
    }

    @objc private func showPreferences(_ sender: Any?) {
        showClipboardWindowSettings(sender)
    }

    private func showClipboardWindowSettings(_ sender: Any?, section: PKSettingsSection = .general) {
        if clipboardWindowController == nil {
            clipboardWindowController = ClipboardWindowController(
                manager: manager,
                settings: settings,
                clipboard: clipboard,
                onShowPreferences: { [weak self] in self?.showPreferences(nil) },
                onOpenFinder: { [weak self] in
                    guard let self else { return }
                    NSWorkspace.shared.activateFileViewerSelecting([self.manager.storageURL])
                },
                onRunBackupNow: { [weak self] in self?.autoBackupService.performBackupNow() }
            )
        }
        clipboardWindowController?.showStandardClipboardSettings(section: section)
    }

    private func restartForLanguageChange() {
        manager.saveNow()

        let alert = NSAlert()
        alert.messageText = "Language Changed"
        alert.informativeText = "PKbrain needs to restart to apply the language change."
        alert.alertStyle = .informational
        alert.addButton(withTitle: "Restart Now")
        alert.addButton(withTitle: "Later")

        let response = alert.runModal()

        if response == .alertFirstButtonReturn {
            restartApp(nil)
        }
    }

    @objc private func closeCurrentNoteWindow(_ sender: Any?) {
        NSApp.keyWindow?.performClose(sender)
    }

    @objc private func deleteCurrentNote(_ sender: Any?) {
        manager.deleteActiveNote()
    }

    @objc private func toggleCurrentList(_ sender: Any?) {
        manager.toggleListForActiveNote()
    }

    @objc private func toggleCurrentMonospace(_ sender: Any?) {
        manager.toggleMonospaceForActiveNote()
    }

    @objc private func zoomIn(_ sender: Any?) {
        manager.zoomActiveNote(by: 20)
    }

    @objc private func zoomOut(_ sender: Any?) {
        manager.zoomActiveNote(by: -20)
    }

    @objc private func zoomDefault(_ sender: Any?) {
        manager.resetZoomForActiveNote()
    }

    @objc private func showCharacterPalette(_ sender: Any?) {
        NSApp.orderFrontCharacterPalette(sender)
    }

    @objc private func restartApp(_ sender: Any?) {
        manager.saveNow()

        let bundlePath = Bundle.main.bundlePath
        let pid = ProcessInfo.processInfo.processIdentifier

        // Détaché : ce helper attend la mort de ce processus, puis relance
        // l'app. `open` direct ne marche pas — LaunchServices réactive
        // l'instance mourante au lieu d'en lancer une nouvelle, et l'app
        // quitte sans jamais se relancer.
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/bin/sh")
        task.arguments = ["-c", """
        for _ in $(seq 1 150); do
            kill -0 \(pid) 2>/dev/null || break
            sleep 0.1
        done
        exec /usr/bin/open -n "\(bundlePath)"
        """]
        task.standardOutput = FileHandle.nullDevice
        task.standardError = FileHandle.nullDevice
        do {
            try task.run()
        } catch {
            NSLog("PKbrainMac: relaunch impossible (helper): %@", error.localizedDescription)
            return
        }

        NSApp.terminate(nil)
    }

    @objc private func showNotesList(_ sender: Any?) {
        if notesListWindowController == nil {
            notesListWindowController = NotesListWindowController(
                manager: manager,
                settings: settings,
                onShowPreferences: { [weak self] in self?.showPreferences(nil) },
                onNoteSelected: { [weak self] noteID in
                    self?.manager.focusNote(documentID: noteID)
                }
            )
        }

        notesListWindowController?.showWindow(nil)
        notesListWindowController?.window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    @objc private func showClipboard(_ sender: Any?) {
        manager.hideAllNotes()
        showClipboard(
            targetApp: clipboardTargetApp(NSWorkspace.shared.frontmostApplication),
            targetWindow: NSApp.keyWindow,
            targetResponder: NSApp.keyWindow?.firstResponder
        )
    }

    @objc private func showClipboardWindow(_ sender: Any?) {
        showClipboardWindow(targetApp: clipboardTargetApp(NSWorkspace.shared.frontmostApplication))
    }

    private func showClipboardWindow(targetApp: NSRunningApplication?) {
        if clipboardWindowController == nil {
            clipboardWindowController = ClipboardWindowController(
                manager: manager,
                settings: settings,
                clipboard: clipboard,
                onShowPreferences: { [weak self] in self?.showPreferences(nil) },
                onOpenFinder: { [weak self] in
                    guard let self else { return }
                    NSWorkspace.shared.activateFileViewerSelecting([self.manager.storageURL])
                },
                onRunBackupNow: { [weak self] in self?.autoBackupService.performBackupNow() }
            )
        }
        clipboardWindowController?.showStandardClipboardWindow(targetApp: targetApp)
    }

    private func showClipboard(targetApp: NSRunningApplication?, targetWindow: NSWindow?, targetResponder: NSResponder?) {
        if clipboardWindowController == nil {
            clipboardWindowController = ClipboardWindowController(
                manager: manager,
                settings: settings,
                clipboard: clipboard,
                onShowPreferences: { [weak self] in self?.showPreferences(nil) },
                onOpenFinder: { [weak self] in
                    guard let self else { return }
                    NSWorkspace.shared.activateFileViewerSelecting([self.manager.storageURL])
                },
                onRunBackupNow: { [weak self] in self?.autoBackupService.performBackupNow() }
            )
        }
        clipboardWindowController?.toggle(
            targetApp: targetApp,
            targetWindow: targetWindow,
            targetResponder: targetResponder
        )
    }

    private func observeSettings() {
        settings.$shortcuts
            .dropFirst()
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.buildMainMenu()
                self?.buildStatusMenu()
                self?.unregisterGlobalHotKeys()
                self?.registerGlobalHotKey()
            }
            .store(in: &cancellables)

        settings.$clipboardMaxItems
            .combineLatest(settings.$clipboardMaxAgeDays, settings.$clipboardSourceMode, settings.$clipboardSourceList)
            .receive(on: RunLoop.main)
            .sink { [weak self] maxItems, maxDays, mode, list in
                self?.clipboard.setConfig(maxItems: maxItems, maxAgeDays: maxDays, sourceMode: mode, sourceList: list)
            }
            .store(in: &cancellables)

        settings.$edgeDeckVisible
            .dropFirst()
            .receive(on: RunLoop.main)
            .sink { [weak self] visible in
                self?.edgeNotesDeck?.setVisible(visible)
            }
            .store(in: &cancellables)

        settings.$edgeDeckLeft
            .combineLatest(settings.$edgeDeckRight, settings.$edgeDeckBottom)
            .dropFirst()
            .receive(on: RunLoop.main)
            .sink { [weak self] _, _, _ in
                self?.edgeNotesDeck?.setActiveSides(self?.settings.activeDeckSides ?? DeckSide.allCases)
            }
            .store(in: &cancellables)
    }

    private func buildMainMenu() {
        let mainMenu = NSMenu()
        NSApp.mainMenu = mainMenu

        let appMenuItem = NSMenuItem()
        mainMenu.addItem(appMenuItem)
        let appMenu = NSMenu()
        appMenuItem.submenu = appMenu
        appMenu.addItem(menuItem(localizedString("about_pkbrain"), action: #selector(showAbout(_:)), key: ""))
        appMenu.addItem(.separator())
        appMenu.addItem(menuItem(localizedString("preferences"), action: #selector(showPreferences(_:)), shortcut: .preferences))
        appMenu.addItem(.separator())

        let servicesItem = NSMenuItem(title: localizedString("services"), action: nil, keyEquivalent: "")
        let servicesMenu = NSMenu(title: localizedString("services"))
        servicesItem.submenu = servicesMenu
        appMenu.addItem(servicesItem)
        NSApp.servicesMenu = servicesMenu

        appMenu.addItem(.separator())
        appMenu.addItem(NSMenuItem(title: localizedString("hide_pkbrain"), action: #selector(NSApplication.hide(_:)), keyEquivalent: "h"))
        let hideOthers = NSMenuItem(
            title: localizedString("hide_others"),
            action: #selector(NSApplication.hideOtherApplications(_:)),
            keyEquivalent: "h"
        )
        hideOthers.keyEquivalentModifierMask = [.command, .option]
        appMenu.addItem(hideOthers)
        appMenu.addItem(NSMenuItem(title: localizedString("show_all"), action: #selector(NSApplication.unhideAllApplications(_:)), keyEquivalent: ""))
        appMenu.addItem(.separator())
        appMenu.addItem(NSMenuItem(title: localizedString("quit_pkbrain"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))

        let fileMenuItem = NSMenuItem()
        mainMenu.addItem(fileMenuItem)
        let fileMenu = NSMenu(title: localizedString("file"))
        fileMenuItem.submenu = fileMenu
        fileMenu.addItem(menuItem(localizedString("new_sticky_note"), action: #selector(newNote(_:)), shortcut: .newStickyNote))
        fileMenu.addItem(menuItem(localizedString("save_all_notes"), action: #selector(saveAll(_:)), shortcut: .saveAllNotes))
        fileMenu.addItem(.separator())
        fileMenu.addItem(menuItem(localizedString("close_note_window"), action: #selector(closeCurrentNoteWindow(_:)), shortcut: .closeNoteWindow))
        fileMenu.addItem(menuItem(localizedString("delete_sticky_note"), action: #selector(deleteCurrentNote(_:)), shortcut: .deleteStickyNote))

        let editMenuItem = NSMenuItem()
        mainMenu.addItem(editMenuItem)
        let editMenu = NSMenu(title: localizedString("edit"))
        editMenuItem.submenu = editMenu
        editMenu.addItem(responderItem(localizedString("undo"), action: Selector(("undo:")), key: "z"))
        editMenu.addItem(responderItem(localizedString("redo"), action: Selector(("redo:")), key: "Z"))
        editMenu.addItem(.separator())
        editMenu.addItem(responderItem(localizedString("cut"), action: #selector(NSText.cut(_:)), key: "x"))
        editMenu.addItem(responderItem(localizedString("copy"), action: #selector(NSText.copy(_:)), key: "c"))
        editMenu.addItem(responderItem(localizedString("paste"), action: #selector(NSText.paste(_:)), key: "v"))
        editMenu.addItem(responderItem(localizedString("select_all"), action: #selector(NSText.selectAll(_:)), key: "a"))
        editMenu.addItem(.separator())
        editMenu.addItem(responderItem(localizedString("bold"), action: Selector(("toggleBoldface:")), key: "b"))
        editMenu.addItem(.separator())
        editMenu.addItem(menuItem(localizedString("toggle_list"), action: #selector(toggleCurrentList(_:)), key: ""))
        editMenu.addItem(menuItem(localizedString("emoji_symbols"), action: #selector(showCharacterPalette(_:)), shortcut: .emojiSymbols))

        let noteMenuItem = NSMenuItem()
        mainMenu.addItem(noteMenuItem)
        let noteMenu = NSMenu(title: localizedString("shortcut_group_note"))
        noteMenuItem.submenu = noteMenu
        noteMenu.addItem(menuItem(localizedString("toggle_monospace"), action: #selector(toggleCurrentMonospace(_:)), shortcut: .toggleMonospace))
        noteMenu.addItem(.separator())
        noteMenu.addItem(menuItem(localizedString("zoom_in"), action: #selector(zoomIn(_:)), shortcut: .zoomIn))
        noteMenu.addItem(menuItem(localizedString("zoom_out"), action: #selector(zoomOut(_:)), shortcut: .zoomOut))
        noteMenu.addItem(menuItem(localizedString("actual_size"), action: #selector(zoomDefault(_:)), shortcut: .actualSize))

        let windowMenuItem = NSMenuItem()
        mainMenu.addItem(windowMenuItem)
        let windowMenu = NSMenu(title: localizedString("window"))
        windowMenuItem.submenu = windowMenu
        let toggleAllNotesItem = menuItem(localizedString("show_all_notes"), action: #selector(showAllNotes(_:)), shortcut: .showAllNotes)
        windowMenu.addItem(toggleAllNotesItem)
        self.toggleAllNotesMenuItem = toggleAllNotesItem
        windowMenu.addItem(stickAllNotesMenuItem())
        windowMenu.delegate = self
        windowMenu.addItem(menuItem(localizedString("show_notes_list"), action: #selector(showNotesList(_:)), shortcut: .showNotesList))
        windowMenu.addItem(menuItem(localizedString("clipboard"), action: #selector(showClipboard(_:)), shortcut: .showClipboardDrawer))
        windowMenu.addItem(menuItem(localizedString("show_clipboard_window"), action: #selector(showClipboardWindow(_:)), shortcut: .showClipboardWindow))
        windowMenu.addItem(menuItem(localizedString("screenshot_ocr"), action: #selector(runScreenshotOCR(_:)), shortcut: .screenshotOCR))
        windowMenu.addItem(.separator())
        windowMenu.addItem(menuItem(localizedString("command_palette"), action: #selector(showCommandPalette(_:)), key: "k", modifiers: [.command]))
        windowMenu.addItem(.separator())
        windowMenu.addItem(responderItem(localizedString("minimize"), action: #selector(NSWindow.miniaturize(_:)), key: "m"))
        windowMenu.addItem(responderItem(localizedString("zoom"), action: #selector(NSWindow.performZoom(_:)), key: ""))
        NSApp.windowsMenu = windowMenu
    }

    private func toggleStuckNotes() {
        notesStuckToEdges.toggle()
        edgeNotesDeck?.setScattered(notesStuckToEdges)
        if notesStuckToEdges {
            manager.hideAllNotes(keepingEdgeTabs: true)
        } else {
            manager.showAllNotes()
        }
    }

    @objc private func runScreenshotOCR(_ sender: Any?) {
        screenshotOCRService.start()
    }

    @objc private func showCommandPalette(_ sender: Any?) {
        if commandPaletteWindowController == nil {
            commandPaletteWindowController = CommandPaletteWindowController(manager: manager)
        }
        commandPaletteWindowController?.showWindow(sender)
    }

    private func buildStatusMenu() {
        statusMenuController = StatusMenuController(
            manager: manager,
            onNewNote: { [weak self] in self?.manager.createNote() },
            onShowAllNotes: { [weak self] in self?.manager.showAllNotes() },
            onHideAllNotes: { [weak self] in self?.manager.hideAllNotes() },
            onSaveAllNotes: { [weak self] in self?.manager.saveNow() },
            onShowSettings: { [weak self] in self?.showPreferences(nil) },
            onShowAbout: { [weak self] in self?.showAbout(nil) },
            onRestart: { [weak self] in self?.restartApp(nil) },
            onShowList: { [weak self] in self?.showNotesList(nil) },
            onShowClipboard: { [weak self] in self?.showClipboard(nil) },
            onShowClipboardWindow: { [weak self] in self?.showClipboardWindow(nil) },
            onScreenshotOCR: { [weak self] in self?.screenshotOCRService.start() },
            onStickNotesToEdges: { [weak self] in self?.toggleStuckNotes() },
            isStuckToEdges: { [weak self] in self?.notesStuckToEdges ?? false },
            onQuit: { NSApp.terminate(nil) },
            onCheckForUpdates: {
                Task { @MainActor in
                    UpdaterManager.shared.refreshAvailableVersions()
                    UpdaterManager.shared.checkForUpdates()
                }
            },
            settings: settings
        )
    }

    private func menuItem(_ title: String, action: Selector, shortcut actionShortcut: ShortcutAction) -> NSMenuItem {
        let shortcut = settings.shortcut(for: actionShortcut)
        return menuItem(title, action: action, key: shortcut.normalizedKey, modifiers: shortcut.modifier.flags)
    }

    private func menuItem(
        _ title: String,
        action: Selector,
        key: String,
        modifiers: NSEvent.ModifierFlags = [.command]
    ) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.keyEquivalentModifierMask = modifiers
        item.target = self
        return item
    }

    private func responderItem(_ title: String, action: Selector, key: String) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = nil
        return item
    }

    // MARK: - External Automation (URL Scheme + Spotlight/Raycast/Alfred)

    private enum ExternalAction: String {
        case new
        case last
        case list
        case clipboard
    }

    private func handleExternalURL(_ url: URL) {
        // Expected:
        // - pkbrain://new
        // - pkbrain://last
        // - pkbrain://list
        guard url.scheme?.lowercased() == "pkbrain" else { return }

        if url.host?.lowercased() == "note" {
            guard let id = UUID(uuidString: url.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))) else { return }
            DispatchQueue.main.async { [weak self] in
                self?.manager.focusNote(documentID: id)
            }
            return
        }

        let parsedAction = externalAction(from: url)
        guard let action = parsedAction else { return }
        DispatchQueue.main.async { [weak self] in
            self?.performExternalAction(action)
        }
    }

    private func externalAction(from url: URL) -> ExternalAction? {
        let host = (url.host ?? "").trimmingCharacters(in: CharacterSet(charactersIn: "/")).lowercased()
        let path = url.path.trimmingCharacters(in: CharacterSet(charactersIn: "/")).lowercased()
        let pathComponents = path.split(separator: "/").map(String.init)

        // Support x-callback style: pkbrain://x-callback-url/new
        var candidates: [String] = []
        candidates.append(host)
        candidates.append(path)
        candidates.append(contentsOf: pathComponents)

        if let components = URLComponents(url: url, resolvingAgainstBaseURL: false) {
            for item in components.queryItems ?? [] {
                let key = item.name.lowercased()
                guard key == "action" || key == "cmd" else { continue }
                if let value = item.value?.lowercased() {
                    candidates.append(value)
                }
            }
        }

        for token in candidates {
            switch token {
            case "new", "newnote", "new_note", "new-note", "create", "create-note", "create_note":
                return .new
            case "last", "lastnote", "last_note", "last-note", "reopen-last", "reopen_last":
                return .last
            case "list", "noteslist", "notes_list", "notes-list", "show-list", "show_list":
                return .list
            case "clipboard", "clip", "pasteboard":
                return .clipboard
            default:
                continue
            }
        }
        return nil
    }

    private func handleExternalUserActivity(_ activity: NSUserActivity) -> Bool {
        // Activity types are declared in Info.plist (generated) and donated at launch.
        let type = activity.activityType.lowercased()
        if type.hasSuffix(".newnote") || type.hasSuffix(".new_note") {
            performExternalAction(.new)
            return true
        }
        if type.hasSuffix(".lastnote") || type.hasSuffix(".last_note") {
            performExternalAction(.last)
            return true
        }
        if type.hasSuffix(".noteslist") || type.hasSuffix(".notes_list") {
            performExternalAction(.list)
            return true
        }
        if type.hasSuffix(".clipboard") {
            performExternalAction(.clipboard)
            return true
        }
        return false
    }

    private func performExternalAction(_ action: ExternalAction) {
        switch action {
        case .new:
            NSApp.activate(ignoringOtherApps: true)
            manager.createNote()
        case .last:
            NSApp.activate(ignoringOtherApps: true)
            manager.focusLastFocusedNote()
        case .list:
            NSApp.activate(ignoringOtherApps: true)
            showNotesList(nil)
        case .clipboard:
            showClipboard(
                targetApp: clipboardTargetApp(NSWorkspace.shared.frontmostApplication),
                targetWindow: NSApp.keyWindow,
                targetResponder: NSApp.keyWindow?.firstResponder
            )
        }
    }

    private func donateSpotlightActivities() {
        // Donated activities make Spotlight/Raycast/Alfred suggestions possible. Raycast/Alfred
        // can also call us via the URL scheme, which is more deterministic.
        let bundleID = Bundle.main.bundleIdentifier ?? "io.github.mondary.pkbrain"

        let activities: [(id: String, titleKey: String)] = [
            ("\(bundleID).newNote", "new_note"),
            ("\(bundleID).lastNote", "reopen_last_note"),
            ("\(bundleID).notesList", "show_notes_list"),
            ("\(bundleID).clipboard", "clipboard")
        ]

        for (id, titleKey) in activities {
            let activity = NSUserActivity(activityType: id)
            activity.title = localizedString(titleKey)
            activity.isEligibleForSearch = true
            activity.persistentIdentifier = NSUserActivityPersistentIdentifier(id)
            activity.becomeCurrent()
        }
    }
}

private extension String {
    var fourCharCodeValue: UInt32 {
        var result: UInt32 = 0
        for scalar in unicodeScalars.prefix(4) {
            result = (result << 8) + scalar.value
        }
        return result
    }
}

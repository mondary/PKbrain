import AppKit
import SwiftUI

final class WhatsNewWindowController: NSWindowController {
    init(version: String) {
        let placeholder = NSHostingController(rootView: AnyView(EmptyView()))
        let window = NSWindow(contentViewController: placeholder)
        window.title = localizedString("about.whatsNew")
        window.styleMask = [.titled, .closable, .miniaturizable]
        window.isReleasedWhenClosed = false
        window.center()

        super.init(window: window)

        window.contentViewController = NSHostingController(
            rootView: WhatsNewSheet(version: version, onClose: { [weak window] in
                window?.close()
            })
        )
        window.setContentSize(NSSize(width: 600, height: 520))
        window.center()
    }

    required init?(coder: NSCoder) {
        nil
    }
}

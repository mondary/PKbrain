import Foundation

@main
struct NoteEdgeChecks {
    static func main() throws {
        let area = CGRect(x: -1600, y: 80, width: 1440, height: 900)
        var placement = NoteEdgePlacement(side: .left, fraction: 0.5, displayID: 15)
        precondition(placement.tabFrame(in: area).midY == area.midY)
        precondition(placement.tabFrame(in: area).minX == area.minX - 10)
        placement.place(centerY: -100, in: area)
        precondition(placement.tabFrame(in: area).minY == area.minY)
        placement.side = .right
        placement.place(centerY: 2200, in: area)
        precondition(placement.tabFrame(in: area).maxY == area.maxY)
        precondition(placement.tabFrame(in: area).maxX == area.maxX + 10)

        // Seed an isolated legacy file, bypassing imports from the user's Mac.
        let directory = URL(fileURLWithPath: CommandLine.arguments[1]).appendingPathComponent("PKbrain")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: directory) }
        try Data(#"[{"title":"Free","content":"Existing note"}]"#.utf8)
            .write(to: directory.appendingPathComponent("saved_state.json"))
        let store = NoteStorage(storageDirectoryOverride: directory)
        let free = store.loadState().notes[0]
        precondition(free.edgePlacement == nil && free.title == "Free")
        let edge = NoteDocument(data: NoteData(title: "Docked", content: "Remember me"))
        edge.edgePlacement = placement
        store.saveState(SavedState(notes: [free, edge.package()]))
        let restored = store.loadState().notes
        precondition(restored.count == 2)
        precondition(restored.first { $0.id == edge.id }?.edgePlacement == placement)
        precondition(restored.first { $0.id == free.id }?.edgePlacement == nil)
        edge.edgePlacement = nil
        store.saveState(SavedState(notes: [free, edge.package()]))
        precondition(store.loadState().notes.allSatisfy { $0.edgePlacement == nil })
        print("PASS: left/right placement, vertical bounds, legacy note migration, Markdown docking and detaching.")
    }
}

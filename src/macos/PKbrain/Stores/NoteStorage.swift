import Foundation

final class NoteStorage {
    private let fileManager: FileManager
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    let storageURL: URL
    private let notesDirectory: URL
    private let trashDirectory: URL
    private let forcedJSONSeedURL = URL(fileURLWithPath: "/Users/clm/Documents/PKbrain/saved_state.json")

    init(storageDirectoryOverride: URL? = nil, fileManager: FileManager = .default) {
        self.fileManager = fileManager

        encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        decoder = JSONDecoder()

        let documentsDirectory = try? fileManager.url(
            for: .documentDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )

        let appFolderName = "PKbrain"
        let defaultStorageDirectory = (documentsDirectory ?? fileManager.homeDirectoryForCurrentUser)
            .appendingPathComponent(appFolderName, isDirectory: true)
        let normalizedOverride = storageDirectoryOverride.map { override in
            override.lastPathComponent == appFolderName
            ? override
            : override.appendingPathComponent(appFolderName, isDirectory: true)
        }
        let storageDirectory = normalizedOverride ?? defaultStorageDirectory
        storageURL = storageDirectory.appendingPathComponent("saved_state.json")
        notesDirectory = storageDirectory.appendingPathComponent("Notes", isDirectory: true)
        trashDirectory = storageDirectory.appendingPathComponent("Trash", isDirectory: true)
        prepareStorageDirectory(storageDirectory)
        prepareStorageDirectory(notesDirectory)
        prepareStorageDirectory(trashDirectory)
        importLegacySaveIfNeeded(to: storageURL)

        // One-time migration: if we don't have any .md notes yet but we do have JSON, convert JSON -> .md
        migrateJSONToMarkdownIfNeeded()
        migrateForcedSeedJSONIfNeeded()

        collapseDuplicateFoldersIfNeeded()
        externalizeInlineVersionsIfNeeded()
        canonicalizeMarkdownStateIfNeeded()
    }

    /// Vrai si des notes Markdown existent sur disque, même si elles n'ont pas
    /// pu être chargées. Sert de garde-fou : on ne remplace jamais un stockage
    /// non vide par un état vide.
    var hasMarkdownNotesOnDisk: Bool {
        let files = (try? fileManager.contentsOfDirectory(at: notesDirectory, includingPropertiesForKeys: nil)) ?? []
        return files.contains { $0.pathExtension.lowercased() == "md" }
    }

    func loadState() -> SavedState {
        // Preferred format: one Markdown file per note, one sibling JSON file for versions.
        if let state = loadFromMarkdownFiles() {
            return state
        }

        // Si des notes existent sur disque mais n'ont pas pu être lues, ne pas
        // retomber sur le JSON historique : une sauvegarde ultérieure écraserait
        // les vraies notes.
        if hasMarkdownNotesOnDisk {
            NSLog("PKbrainMac: des notes Markdown existent mais n'ont pas pu être chargées; état vide renvoyé sans toucher au disque")
            return SavedState()
        }

        // Fallback: legacy JSON (only if markdown storage is empty).
        guard fileManager.fileExists(atPath: storageURL.path) else {
            return SavedState()
        }

        do {
            let data = try Data(contentsOf: storageURL)
            if let state = try? decoder.decode(SavedState.self, from: data) {
                return state
            }
            let notes = try decoder.decode([NoteData].self, from: data)
            return SavedState(notes: notes, trash: [])
        } catch {
            NSLog("PKbrainMac: failed to load notes from \(storageURL.path): \(error)")
            return SavedState()
        }
    }

    func saveState(_ state: SavedState) {
        // Write the new format first (per-note Markdown + sibling versions JSON).
        do {
            try saveToMarkdownFiles(state)
        } catch {
            NSLog("PKbrainMac: failed to save notes as Markdown files: \(error)")
        }
    }

    private func migrateJSONToMarkdownIfNeeded() {
        do {
            let noteFiles = (try? fileManager.contentsOfDirectory(at: notesDirectory, includingPropertiesForKeys: nil)) ?? []
            let trashFiles = (try? fileManager.contentsOfDirectory(at: trashDirectory, includingPropertiesForKeys: nil)) ?? []
            let hasMarkdown = noteFiles.contains(where: { $0.pathExtension.lowercased() == "md" }) ||
                trashFiles.contains(where: { $0.pathExtension.lowercased() == "md" })
            guard !hasMarkdown else { return }
            guard fileManager.fileExists(atPath: storageURL.path) else { return }

            let data = try Data(contentsOf: storageURL)
            let state: SavedState
            if let decoded = try? decoder.decode(SavedState.self, from: data) {
                state = decoded
            } else if let notes = try? decoder.decode([NoteData].self, from: data) {
                state = SavedState(notes: notes, trash: [])
            } else {
                return
            }

            try saveToMarkdownFiles(state)

            // Rename JSON so it doesn't re-contaminate state.
            let backupURL = storageURL.deletingLastPathComponent().appendingPathComponent("saved_state.json.bak")
            try? fileManager.removeItem(at: backupURL)
            try fileManager.moveItem(at: storageURL, to: backupURL)
        } catch {
            NSLog("PKbrainMac: JSON->MD migration failed: \(error)")
        }
    }

    private func migrateForcedSeedJSONIfNeeded() {
        // If the user deleted Notes/Trash, regenerate canonical .md from the seed JSON.
        guard fileManager.fileExists(atPath: forcedJSONSeedURL.path) else { return }

        let noteFiles = (try? fileManager.contentsOfDirectory(at: notesDirectory, includingPropertiesForKeys: nil)) ?? []
        let trashFiles = (try? fileManager.contentsOfDirectory(at: trashDirectory, includingPropertiesForKeys: nil)) ?? []
        let hasMarkdown = noteFiles.contains(where: { $0.pathExtension.lowercased() == "md" }) ||
            trashFiles.contains(where: { $0.pathExtension.lowercased() == "md" })
        guard !hasMarkdown else { return }

        do {
            let data = try Data(contentsOf: forcedJSONSeedURL)
            let state = try decoder.decode(SavedState.self, from: data)
            try saveToMarkdownFiles(state)
        } catch {
            NSLog("PKbrainMac: forced seed JSON -> MD migration failed: \(error)")
        }
    }

    private func collapseDuplicateFoldersIfNeeded() {
        do {
            try collapseDuplicateFolder(in: notesDirectory)
            try collapseDuplicateFolder(in: trashDirectory)
        } catch {
            NSLog("PKbrainMac: duplicate folder cleanup failed: \(error)")
        }
    }

    private func collapseDuplicateFolder(in directory: URL) throws {
        let duplicatesDir = directory.appendingPathComponent("Duplicates", isDirectory: true)
        guard fileManager.fileExists(atPath: duplicatesDir.path) else { return }

        let files = (try? fileManager.contentsOfDirectory(at: duplicatesDir, includingPropertiesForKeys: nil)) ?? []
        for url in files {
            let target = directory.appendingPathComponent(url.lastPathComponent)
            if fileManager.fileExists(atPath: target.path) {
                continue
            }
            try? fileManager.moveItem(at: url, to: target)
        }

        let remaining = (try? fileManager.contentsOfDirectory(at: duplicatesDir, includingPropertiesForKeys: nil)) ?? []
        if remaining.isEmpty {
            try? fileManager.removeItem(at: duplicatesDir)
        }
    }

    private func externalizeInlineVersionsIfNeeded() {
        do {
            try externalizeInlineVersions(in: notesDirectory)
            try externalizeInlineVersions(in: trashDirectory)
        } catch {
            NSLog("PKbrainMac: inline versions migration failed: \(error)")
        }
    }

    private func externalizeInlineVersions(in directory: URL) throws {
        let files = (try? fileManager.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        for url in files where url.pathExtension.lowercased() == "md" {
            let raw = try String(contentsOf: url, encoding: .utf8)
            let (frontMatter, body) = parseFrontMatter(raw)
            let (cleanBody, inlineVersions) = extractVersions(from: body)
            guard !inlineVersions.isEmpty else { continue }

            var note = decodeNote(frontMatter: frontMatter, body: cleanBody)
            note.versions = mergedVersions(readVersions(forMarkdownURL: url), inlineVersions)
            try saveVersions(note.versions, forMarkdownURL: url)

            var extra: [String: String] = [:]
            if let deletedAt = frontMatter["deletedAt"] {
                extra["deletedAt"] = deletedAt
            }
            if parseBool(frontMatter["archived"]) == true {
                extra["archived"] = "true"
            }
            let text = serialize(note: note, extraFrontMatter: extra)
            try text.write(to: url, atomically: true, encoding: .utf8)
        }
    }

    private func canonicalizeMarkdownStateIfNeeded() {
        guard let state = loadFromMarkdownFiles() else { return }
        do {
            try saveToMarkdownFiles(state)
        } catch {
            NSLog("PKbrainMac: markdown canonicalization failed: \(error)")
        }
    }

    private func loadFromMarkdownFiles() -> SavedState? {
        guard fileManager.fileExists(atPath: notesDirectory.path) else { return nil }

        do {
            let noteFiles = (try fileManager.contentsOfDirectory(at: notesDirectory, includingPropertiesForKeys: nil))
                .filter { $0.pathExtension.lowercased() == "md" }
            let trashFiles = (try fileManager.contentsOfDirectory(at: trashDirectory, includingPropertiesForKeys: nil))
                .filter { $0.pathExtension.lowercased() == "md" }

            guard !noteFiles.isEmpty || !trashFiles.isEmpty else {
                return nil
            }

            // Deduplicate by UUID in case multiple files exist for the same note (e.g. title slug changed).
            // Un seul fichier illisible suffit à refuser le chargement : sinon une
            // sauvegarde canonique pourrait considérer les fichiers non lus comme
            // orphelins et les supprimer.
            var notesByID: [UUID: NoteData] = [:]
            var unreadableNoteFiles = 0
            for url in noteFiles {
                do {
                    let note = try readNoteMarkdown(from: url)
                    notesByID[note.id] = merge(existing: notesByID[note.id], incoming: note)
                } catch {
                    unreadableNoteFiles += 1
                    NSLog("PKbrainMac: lecture impossible de %@: %@", url.lastPathComponent, error.localizedDescription)
                }
            }
            var trashByID: [UUID: TrashedNote] = [:]
            var unreadableTrashFiles = 0
            for url in trashFiles {
                do {
                    let item = try readTrashedMarkdown(from: url)
                    trashByID[item.id] = merge(existing: trashByID[item.id], incoming: item)
                } catch {
                    unreadableTrashFiles += 1
                    NSLog("PKbrainMac: lecture impossible de %@: %@", url.lastPathComponent, error.localizedDescription)
                }
            }
            guard unreadableNoteFiles == 0, unreadableTrashFiles == 0 else {
                NSLog(
                    "PKbrainMac: %d note(s) et %d élément(s) de corbeille illisibles; chargement annulé, fichiers laissés intacts",
                    unreadableNoteFiles,
                    unreadableTrashFiles
                )
                return nil
            }
            let trash = deduplicateTrash(Array(trashByID.values))
            let trashSignatures = Set(trash.map { readableSignature(title: $0.note.title, content: $0.note.content) })
            let notes = deduplicateNotes(Array(notesByID.values))
                .filter { !trashSignatures.contains(readableSignature(title: $0.title, content: $0.content)) }

            return SavedState(notes: notes, trash: trash.sorted { $0.deletedAt > $1.deletedAt })
        } catch {
            NSLog("PKbrainMac: failed to load Markdown notes: \(error)")
            return nil
        }
    }

    private func saveToMarkdownFiles(_ state: SavedState) throws {
        var usedNoteNames = Set<String>()
        var usedTrashNames = Set<String>()
        let noteIDs = Set(state.notes.map(\.id))
        let trashIDs = Set(state.trash.map(\.id))

        // Notes : écrire d'abord la nouvelle version (atomique), puis retirer
        // les anciens fichiers de slug. Un échec d'écriture ne détruit donc
        // jamais la seule copie existante.
        for note in state.notes {
            let url = markdownURL(for: note, in: notesDirectory, usedNames: usedNoteNames)
            usedNoteNames.insert(url.lastPathComponent)
            let text = serialize(note: note)
            try text.write(to: url, atomically: true, encoding: .utf8)
            try saveVersions(note.versions, forMarkdownURL: url)
            try removeOldFiles(matchingUUID: note.id, excluding: url, in: notesDirectory)
        }
        try pruneMarkdownFiles(excludingIDs: noteIDs, in: notesDirectory)

        // Trash
        for trashed in state.trash {
            let url = markdownURL(for: trashed.note, in: trashDirectory, usedNames: usedTrashNames)
            usedTrashNames.insert(url.lastPathComponent)
            let text = serialize(trashed: trashed)
            try text.write(to: url, atomically: true, encoding: .utf8)
            try saveVersions(trashed.note.versions, forMarkdownURL: url)
            try removeOldFiles(matchingUUID: trashed.id, excluding: url, in: trashDirectory)
        }
        try pruneMarkdownFiles(excludingIDs: trashIDs, in: trashDirectory)
    }

    private func removeOldFiles(matchingUUID id: UUID, excluding currentURL: URL, in directory: URL) throws {
        let files = try fileManager.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
        let excludedPath = currentURL.standardizedFileURL.path
        for url in files {
            guard url.standardizedFileURL.path != excludedPath else { continue }

            let isOlderSlug = url.lastPathComponent.hasSuffix("--\(id.uuidString).md")
            let isLegacyVersions = url.lastPathComponent.hasSuffix("--\(id.uuidString).versions.json")
            var matches = isOlderSlug || isLegacyVersions
            if !matches,
               url.pathExtension.lowercased() == "md",
               let raw = try? String(contentsOf: url, encoding: .utf8) {
                let (frontMatter, _) = parseFrontMatter(raw)
                matches = frontMatter["id"] == id.uuidString
            }
            guard matches else { continue }

            do {
                if url.pathExtension.lowercased() == "md" {
                    try quarantineFile(url, versionsURL: versionsURL(forMarkdownURL: url), from: directory)
                } else {
                    try quarantineRawFile(url, from: directory)
                }
            } catch {
                NSLog(
                    "PKbrainMac: mise en quarantaine impossible pour %@ (fichier conservé): %@",
                    url.lastPathComponent,
                    error.localizedDescription
                )
            }
        }
    }

    private func markdownURL(for note: NoteData, in directory: URL, usedNames: Set<String>) -> URL {
        let baseName = slugify(note.title)
        var candidate = "\(baseName).md"
        var index = 2
        while usedNames.contains(candidate) || existingFileBelongsToAnotherNote(candidate, id: note.id, in: directory) {
            candidate = "\(baseName)-\(index).md"
            index += 1
        }
        return directory.appendingPathComponent(candidate)
    }

    private func existingFileBelongsToAnotherNote(_ fileName: String, id: UUID, in directory: URL) -> Bool {
        let url = directory.appendingPathComponent(fileName)
        guard fileManager.fileExists(atPath: url.path) else { return false }
        guard let raw = try? String(contentsOf: url, encoding: .utf8) else { return true }
        let (frontMatter, _) = parseFrontMatter(raw)
        guard let rawID = frontMatter["id"], let existingID = UUID(uuidString: rawID) else { return true }
        return existingID != id
    }

    private func versionsURL(forMarkdownURL markdownURL: URL) -> URL {
        let baseName = markdownURL.deletingPathExtension().lastPathComponent
        return markdownURL
            .deletingLastPathComponent()
            .appendingPathComponent("\(baseName).json")
    }

    private func slugify(_ title: String) -> String {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return "Untitled" }
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_"))
        let dashed = trimmed
            .replacingOccurrences(of: " ", with: "-")
            .components(separatedBy: allowed.inverted)
            .joined()
        return dashed.isEmpty ? "Untitled" : String(dashed.prefix(60))
    }

    private func readNoteMarkdown(from url: URL) throws -> NoteData {
        let content = try String(contentsOf: url, encoding: .utf8)
        let (frontMatter, body) = parseFrontMatter(content)
        let (cleanBody, versions) = extractVersions(from: body)
        var note = decodeNote(frontMatter: frontMatter, body: cleanBody)
        note.versions = mergedVersions(readVersions(forMarkdownURL: url), versions)
        return note
    }

    private func readTrashedMarkdown(from url: URL) throws -> TrashedNote {
        let content = try String(contentsOf: url, encoding: .utf8)
        let (frontMatter, body) = parseFrontMatter(content)
        let (cleanBody, versions) = extractVersions(from: body)
        var note = decodeNote(frontMatter: frontMatter, body: cleanBody)
        note.versions = mergedVersions(readVersions(forMarkdownURL: url), versions)
        let deletedAt = decodeDate(frontMatter["deletedAt"]) ?? Date()
        return TrashedNote(note: note, deletedAt: deletedAt)
    }

    private func readVersions(forMarkdownURL markdownURL: URL) -> [NoteVersion] {
        let url = versionsURL(forMarkdownURL: markdownURL)
        guard fileManager.fileExists(atPath: url.path),
              let data = try? Data(contentsOf: url),
              let versions = try? decoder.decode([NoteVersion].self, from: data) else {
            return []
        }
        return versions
    }

    private func saveVersions(_ versions: [NoteVersion], forMarkdownURL markdownURL: URL) throws {
        let url = versionsURL(forMarkdownURL: markdownURL)
        let data = try encoder.encode(versions)
        try data.write(to: url, options: .atomic)
    }

    private func mergedVersions(_ lhs: [NoteVersion], _ rhs: [NoteVersion]) -> [NoteVersion] {
        var byID: [UUID: NoteVersion] = [:]
        for version in lhs + rhs {
            if let existing = byID[version.id] {
                byID[version.id] = version.date > existing.date ? version : existing
            } else {
                byID[version.id] = version
            }
        }
        return byID.values.sorted { $0.date < $1.date }
    }

    private func merge(existing: NoteData?, incoming: NoteData) -> NoteData {
        guard var existing else { return incoming }
        existing.versions = mergedVersions(existing.versions, incoming.versions)
        if incoming.content.count >= existing.content.count {
            existing.content = incoming.content
        }
        if incoming.title.count >= existing.title.count {
            existing.title = incoming.title
        }
        existing.theme = incoming.theme
        existing.monospace = incoming.monospace
        existing.fontFamily = incoming.fontFamily
        existing.zoom = incoming.zoom
        existing.width = incoming.width
        existing.height = incoming.height
        existing.x = incoming.x ?? existing.x
        existing.y = incoming.y ?? existing.y
        existing.macFrameVersion = incoming.macFrameVersion
        existing.isArchived = incoming.isArchived
        existing.isOpen = incoming.isOpen
        existing.edgePlacement = incoming.edgePlacement
        return existing
    }

    private func merge(existing: TrashedNote?, incoming: TrashedNote) -> TrashedNote {
        guard var existing else { return incoming }
        existing.note = merge(existing: existing.note, incoming: incoming.note)
        if incoming.deletedAt > existing.deletedAt {
            existing.deletedAt = incoming.deletedAt
        }
        return existing
    }

    private func deduplicateNotes(_ notes: [NoteData]) -> [NoteData] {
        var bySignature: [String: NoteData] = [:]
        for note in notes {
            let key = readableSignature(title: note.title, content: note.content)
            bySignature[key] = merge(existing: bySignature[key], incoming: note)
        }
        return Array(bySignature.values)
    }

    private func deduplicateTrash(_ trash: [TrashedNote]) -> [TrashedNote] {
        var bySignature: [String: TrashedNote] = [:]
        for item in trash {
            let key = readableSignature(title: item.note.title, content: item.note.content)
            bySignature[key] = merge(existing: bySignature[key], incoming: item)
        }
        return Array(bySignature.values)
    }

    private func readableSignature(title: String, content: String) -> String {
        "\(title.trimmingCharacters(in: .whitespacesAndNewlines))\n\(content.trimmingCharacters(in: .whitespacesAndNewlines))"
    }

    private func pruneMarkdownFiles(excludingIDs ids: Set<UUID>, in directory: URL) throws {
        let files = try fileManager.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
        for url in files where url.pathExtension.lowercased() == "md" {
            guard let raw = try? String(contentsOf: url, encoding: .utf8) else { continue }
            let (frontMatter, _) = parseFrontMatter(raw)
            guard let rawID = frontMatter["id"],
                  let id = UUID(uuidString: rawID),
                  !ids.contains(id) else {
                continue
            }
            // Ne jamais effacer un fichier de note : le déplacer dans une
            // quarantaine datée permet de récupérer une suppression erronée.
            do {
                try quarantineFile(url, versionsURL: versionsURL(forMarkdownURL: url), from: directory)
            } catch {
                NSLog(
                    "PKbrainMac: mise en quarantaine impossible pour %@ (fichier conservé): %@",
                    url.lastPathComponent,
                    error.localizedDescription
                )
            }
        }
    }

    private func quarantineFile(_ markdownURL: URL, versionsURL: URL, from directory: URL) throws {
        let targetDirectory = try quarantineDirectory(for: directory)
        let markdownTarget = uniqueFileURL(in: targetDirectory, fileName: markdownURL.lastPathComponent)
        try fileManager.moveItem(at: markdownURL, to: markdownTarget)
        if fileManager.fileExists(atPath: versionsURL.path) {
            let versionsTarget = uniqueFileURL(in: targetDirectory, fileName: versionsURL.lastPathComponent)
            try fileManager.moveItem(at: versionsURL, to: versionsTarget)
        }
        NSLog("PKbrainMac: fichier de note déplacé vers la quarantaine %@", markdownTarget.path)
    }

    private func quarantineRawFile(_ url: URL, from directory: URL) throws {
        let targetDirectory = try quarantineDirectory(for: directory)
        let target = uniqueFileURL(in: targetDirectory, fileName: url.lastPathComponent)
        try fileManager.moveItem(at: url, to: target)
        NSLog("PKbrainMac: fichier déplacé vers la quarantaine %@", target.path)
    }

    private func quarantineDirectory(for directory: URL) throws -> URL {
        let root = directory.deletingLastPathComponent()
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        let stamp = formatter.string(from: Date())
        let target = root.appendingPathComponent("Archive", isDirectory: true)
            .appendingPathComponent("Pruned", isDirectory: true)
            .appendingPathComponent(stamp, isDirectory: true)
            .appendingPathComponent(directory.lastPathComponent, isDirectory: true)
        try fileManager.createDirectory(at: target, withIntermediateDirectories: true)
        return target
    }

    private func uniqueFileURL(in directory: URL, fileName: String) -> URL {
        var candidate = directory.appendingPathComponent(fileName)
        guard fileManager.fileExists(atPath: candidate.path) else { return candidate }
        let base = (fileName as NSString).deletingPathExtension
        let ext = (fileName as NSString).pathExtension
        var index = 2
        while fileManager.fileExists(atPath: candidate.path) {
            let name = ext.isEmpty ? "\(base)-\(index)" : "\(base)-\(index).\(ext)"
            candidate = directory.appendingPathComponent(name)
            index += 1
        }
        return candidate
    }

    private func serialize(note: NoteData, extraFrontMatter: [String: String] = [:]) -> String {
        var metadata: [String: String] = [
            "id": note.id.uuidString,
            "title": escape(note.title),
            "theme": String(note.theme.rawValue),
            "monospace": String(note.monospace),
            "fontFamily": escape(note.fontFamily.rawValue),
            "zoom": String(note.zoom),
            "width": String(note.width),
            "height": String(note.height),
            "macFrameVersion": String(note.macFrameVersion)
        ]
        if note.isArchived { metadata["archived"] = "true" }
        if !note.isOpen { metadata["isOpen"] = "false" }
        if let placement = note.edgePlacement {
            metadata["edgeSide"] = placement.side.rawValue
            metadata["edgeFraction"] = String(placement.fraction)
            metadata["edgeDisplay"] = String(placement.displayID)
        }
        if let x = note.x { metadata["x"] = String(x) }
        if let y = note.y { metadata["y"] = String(y) }
        for (k, v) in extraFrontMatter {
            metadata[k] = escape(v)
        }

        var output = note.content
        if !output.hasSuffix("\n") {
            output.append("\n")
        }
        output.append("\n")
        output.append(serializeTrailingMetadata(metadata))
        output.append("\n")
        return output
    }

    private func serialize(trashed: TrashedNote) -> String {
        serialize(note: trashed.note, extraFrontMatter: ["deletedAt": encodeDate(trashed.deletedAt)])
    }

    private func parseFrontMatter(_ input: String) -> ([String: String], String) {
        var frontMatter: [String: String] = [:]
        var body = input

        if input.hasPrefix("---\n"),
           let endRange = input.range(of: "\n---\n", options: [], range: input.index(input.startIndex, offsetBy: 4)..<input.endIndex) {
            let fmBlock = String(input[input.index(input.startIndex, offsetBy: 4)..<endRange.lowerBound])
            body = String(input[endRange.upperBound...])
            frontMatter = parseKeyValueBlock(fmBlock)
        }

        let (trailingMetadata, cleanBody) = parseTrailingMetadata(from: body)
        var merged = trailingMetadata
        for (k, v) in frontMatter {
            merged[k] = v
        }

        return (merged, cleanBody)
    }

    private func parseTrailingMetadata(from body: String) -> ([String: String], String) {
        let startMarker = "\n<!-- JORTS_META\n"
        guard let markerRange = body.range(of: startMarker, options: .backwards) else {
            return ([:], body)
        }

        let metadataStart = markerRange.upperBound
        guard let endRange = body.range(of: "\n-->", range: metadataStart..<body.endIndex) else {
            return ([:], body)
        }

        let block = String(body[metadataStart..<endRange.lowerBound])
        let metadata = parseKeyValueBlock(block)

        var cleanBody = String(body[..<markerRange.lowerBound])
        cleanBody = cleanBody.trimmingCharacters(in: .newlines) + "\n"
        return (metadata, cleanBody)
    }

    private func parseKeyValueBlock(_ block: String) -> [String: String] {
        var dict: [String: String] = [:]
        for line in block.split(separator: "\n") {
            let parts = line.split(separator: ":", maxSplits: 1)
            guard parts.count == 2 else { continue }
            let key = parts[0].trimmingCharacters(in: .whitespaces)
            let value = parts[1].trimmingCharacters(in: .whitespaces)
            dict[key] = unescape(value)
        }
        return dict
    }

    private func serializeTrailingMetadata(_ metadata: [String: String]) -> String {
        let preferredOrder = [
            "id", "title", "theme", "monospace", "fontFamily", "zoom",
            "width", "height", "x", "y", "macFrameVersion", "archived", "isOpen", "deletedAt"
        ]

        var lines: [String] = ["<!-- JORTS_META"]
        var keys = preferredOrder.filter { metadata[$0] != nil }
        keys.append(contentsOf: metadata.keys.filter { !preferredOrder.contains($0) }.sorted())

        for key in keys {
            guard let value = metadata[key] else { continue }
            lines.append("\(key): \(value)")
        }
        lines.append("-->")
        return lines.joined(separator: "\n")
    }

    private func decodeNote(frontMatter: [String: String], body: String) -> NoteData {
        var normalizedBody = body
        if normalizedBody.hasPrefix("\r\n") {
            normalizedBody.removeFirst(2)
        } else if normalizedBody.hasPrefix("\n") {
            normalizedBody.removeFirst(1)
        }

        var note = NoteData(
            title: frontMatter["title"] ?? "",
            theme: NoteTheme(rawValue: Int(frontMatter["theme"] ?? "") ?? NoteTheme.blueberry.rawValue) ?? .blueberry,
            content: normalizedBody,
            monospace: parseBool(frontMatter["monospace"]) ?? false,
            fontFamily: FontFamily(rawValue: frontMatter["fontFamily"] ?? FontFamily.system.rawValue) ?? .system,
            zoom: Int(frontMatter["zoom"] ?? "") ?? NoteData.defaultZoom,
            width: Int(frontMatter["width"] ?? "") ?? NoteData.defaultWidth,
            height: Int(frontMatter["height"] ?? "") ?? NoteData.defaultHeight,
            x: Double(frontMatter["x"] ?? ""),
            y: Double(frontMatter["y"] ?? ""),
            macFrameVersion: Int(frontMatter["macFrameVersion"] ?? "") ?? NoteData.currentMacFrameVersion,
            versions: [], // versions stay in JSON for now
            isOpen: parseBool(frontMatter["isOpen"]) ?? true,
            isArchived: parseBool(frontMatter["archived"]) ?? false
        )
        if let idString = frontMatter["id"], let id = UUID(uuidString: idString) {
            note.id = id
        }
        if let side = NoteEdgePlacement.Side(rawValue: frontMatter["edgeSide"] ?? ""),
           let fraction = Double(frontMatter["edgeFraction"] ?? ""), fraction.isFinite,
           let displayID = UInt32(frontMatter["edgeDisplay"] ?? "") {
            note.edgePlacement = NoteEdgePlacement(side: side, fraction: fraction, displayID: displayID)
        }
        return note
    }

    private func parseBool(_ raw: String?) -> Bool? {
        guard let raw else { return nil }
        switch raw.lowercased() {
        case "true", "1", "yes", "y": return true
        case "false", "0", "no", "n": return false
        default: return nil
        }
    }

    private func extractVersions(from body: String) -> (String, [NoteVersion]) {
        guard let markerRange = body.range(of: "\n<!-- JORTS_VERSIONS\n") else {
            return (body, [])
        }

        let head = String(body[..<markerRange.lowerBound])
        let rest = String(body[markerRange.upperBound...])
        guard let endRange = rest.range(of: "\n-->\n") ?? rest.range(of: "\n-->") else {
            return (body, [])
        }

        let json = String(rest[..<endRange.lowerBound])
        let tail = String(rest[endRange.upperBound...])
        let cleaned = (head + tail).trimmingCharacters(in: .newlines) + "\n"

        guard let data = json.data(using: .utf8),
              let versions = try? JSONDecoder().decode([NoteVersion].self, from: data) else {
            return (cleaned, [])
        }

        return (cleaned, versions)
    }

    private func encodeDate(_ date: Date) -> String {
        String(date.timeIntervalSinceReferenceDate)
    }

    private func decodeDate(_ raw: String?) -> Date? {
        guard let raw, let t = TimeInterval(raw) else { return nil }
        return Date(timeIntervalSinceReferenceDate: t)
    }

    private func escape(_ value: String) -> String {
        value.replacingOccurrences(of: "\n", with: "\\n")
    }

    private func unescape(_ value: String) -> String {
        value.replacingOccurrences(of: "\\n", with: "\n")
    }

    private func prepareStorageDirectory(_ directory: URL) {
        do {
            try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        } catch {
            NSLog("PKbrainMac: failed to create storage directory \(directory.path): \(error)")
        }
    }

    private func importLegacySaveIfNeeded(to destinationURL: URL) {
        guard !fileManager.fileExists(atPath: destinationURL.path) else {
            return
        }

        for candidate in legacySaveCandidates() where fileManager.fileExists(atPath: candidate.path) {
            do {
                try fileManager.copyItem(at: candidate, to: destinationURL)
                NSLog("PKbrainMac: imported legacy PKbrain save from \(candidate.path)")
                return
            } catch {
                NSLog("PKbrainMac: failed to import legacy save \(candidate.path): \(error)")
            }
        }
    }

    private func legacySaveCandidates() -> [URL] {
        let home = fileManager.homeDirectoryForCurrentUser
        let applicationSupport = (try? fileManager.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: false
        )) ?? home

        return [
            applicationSupport.appendingPathComponent("io.github.elly_code.jorts/saved_state.json"),
            applicationSupport.appendingPathComponent("io.github.ellie_commons.jorts/saved_state.json"),
            home.appendingPathComponent(".var/app/io.github.elly_code.jorts/data/io.github.elly_code.jorts/saved_state.json"),
            home.appendingPathComponent(".var/app/io.github.elly_code.jorts/data/io.github.elly_code.jorts/saved_data.json"),
            home.appendingPathComponent(".var/app/io.github.ellie_commons.jorts/data/io.github.ellie_commons.jorts/saved_state.json"),
            home.appendingPathComponent(".var/app/io.github.ellie_commons.jorts/data/io.github.ellie_commons.jorts/saved_data.json"),
            home.appendingPathComponent(".local/share/io.github.elly_code.jorts/saved_state.json"),
            home.appendingPathComponent(".local/share/io.github.ellie_commons.jorts/saved_state.json")
        ]
    }
}

private extension StringProtocol {
    var nilIfEmpty: String? { isEmpty ? nil : String(self) }
}

import AppKit
import SwiftUI

/// Reads the CHANGELOG.md copied into the app bundle and extracts the section
/// for the installed version. Falls back to the most recent published section
/// when the exact version is not present (for example an older Dev build).
enum WhatsNewProvider {
    static func section(for version: String) -> String? {
        guard let url = Bundle.main.url(forResource: "CHANGELOG", withExtension: "md"),
              let text = try? String(contentsOf: url, encoding: .utf8)
        else { return nil }

        let baseVersion = version.split(separator: "-").first.map(String.init) ?? version
        let lines = text.components(separatedBy: .newlines)

        if let exact = section(named: baseVersion, in: lines) {
            return exact
        }

        return firstSection(in: lines)
    }

    private static func section(named version: String, in lines: [String]) -> String? {
        var collected: [String] = []
        var found = false

        for line in lines {
            if line.hasPrefix("## [") {
                if found { break }
                if line.contains("[\(version)]") {
                    found = true
                }
                continue
            }
            if found {
                collected.append(line)
            }
        }

        let result = collected.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        return result.isEmpty ? nil : result
    }

    private static func firstSection(in lines: [String]) -> String? {
        var collected: [String] = []
        var found = false

        for line in lines {
            if line.hasPrefix("## [") {
                if found { break }
                found = true
                continue
            }
            if found {
                collected.append(line)
            }
        }

        let result = collected.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        return result.isEmpty ? nil : result
    }
}

struct WhatsNewSheet: View {
    let version: String
    var onClose: (() -> Void)? = nil

    @Environment(\.dismiss) private var dismiss

    private func close() {
        if let onClose {
            onClose()
        } else {
            dismiss()
        }
    }

    private var section: String? {
        WhatsNewProvider.section(for: version)
    }

    private var releaseURL: URL {
        let releases = ProjectLinks.github.appendingPathComponent("releases")
        let channel = Bundle.main.object(forInfoDictionaryKey: "PKbrainBuildChannel") as? String
        if channel == "dev" || version.contains("-dev") {
            return releases.appendingPathComponent("tag/dev")
        }
        guard channel == "release", !version.isEmpty else { return releases }
        return releases.appendingPathComponent("tag/v\(version)")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "sparkles")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
                Text(String(format: localizedString("about.whatsNewTitle"), version))
                    .font(.title3.weight(.semibold))
                Spacer()
            }
            .padding(20)

            Divider()

            if let section {
                ScrollView {
                    WhatsNewMarkdownView(markdown: section)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(22)
                }
            } else {
                VStack(spacing: 14) {
                    Image(systemName: "doc.text.magnifyingglass")
                        .font(.system(size: 34, weight: .regular))
                        .foregroundStyle(.secondary)
                    Text(localizedString("about.whatsNewMissing"))
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: 360)
                    Button(localizedString("about.whatsNewOpenGitHub")) {
                        NSWorkspace.shared.open(releaseURL)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(24)
            }

            Divider()

            HStack {
                Button(localizedString("about.whatsNewOpenGitHub")) {
                    NSWorkspace.shared.open(releaseURL)
                }
                Spacer()
                Button(localizedString("close")) {
                    close()
                }
                .keyboardShortcut(.defaultAction)
            }
            .padding(16)
        }
        .frame(width: 600, height: 520)
    }
}

private struct WhatsNewMarkdownView: View {
    let markdown: String

    private let mikaColor = Color(red: 1.0, green: 0.37, blue: 0.36)

    private var parsed: (mikaBody: String?, otherLines: [String]) {
        let lines = markdown.components(separatedBy: .newlines)
        var mikaBody: [String] = []
        var otherLines: [String] = []
        var index = 0

        while index < lines.count {
            let trimmed = lines[index].trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("### ") && trimmed.localizedCaseInsensitiveContains("mika") {
                index += 1
                while index < lines.count {
                    let next = lines[index].trimmingCharacters(in: .whitespaces)
                    if next.hasPrefix("### ") || next.hasPrefix("## ") { break }
                    if !next.isEmpty { mikaBody.append(next) }
                    index += 1
                }
                continue
            }
            otherLines.append(lines[index])
            index += 1
        }

        while otherLines.first?.trimmingCharacters(in: .whitespaces).isEmpty == true {
            otherLines.removeFirst()
        }

        return (mikaBody.isEmpty ? nil : mikaBody.joined(separator: "\n"), otherLines)
    }

    var body: some View {
        let content = parsed
        VStack(alignment: .leading, spacing: 8) {
            if let mikaBody = content.mikaBody {
                mikaCard(body: mikaBody)
            }
            ForEach(Array(content.otherLines.enumerated()), id: \.offset) { _, line in
                row(for: line)
            }
        }
    }

    private func mikaCard(body: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 4) {
                Text("Note pour")
                    .font(.subheadline.weight(.semibold))
                Text("MIKA")
                    .font(.subheadline.weight(.black))
                    .foregroundStyle(mikaColor)
            }
            Text(inline(body))
                .font(.callout)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(mikaColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(mikaColor.opacity(0.35), lineWidth: 1)
        )
        .padding(.bottom, 4)
    }

    @ViewBuilder
    private func row(for line: String) -> some View {
        let trimmed = line.trimmingCharacters(in: .whitespaces)

        if trimmed.isEmpty {
            Spacer().frame(height: 4)
        } else if trimmed.hasPrefix("### ") {
            Text(inline(String(trimmed.dropFirst(4))))
                .font(.subheadline.weight(.semibold))
                .padding(.top, 4)
        } else if trimmed.hasPrefix("## ") {
            Text(inline(String(trimmed.dropFirst(3))))
                .font(.headline)
        } else if trimmed.hasPrefix("- ") {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("•")
                    .foregroundStyle(.secondary)
                Text(inline(String(trimmed.dropFirst(2))))
                    .fixedSize(horizontal: false, vertical: true)
            }
        } else {
            Text(inline(trimmed))
                .font(.callout)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func inline(_ string: String) -> AttributedString {
        (try? AttributedString(markdown: string)) ?? AttributedString(string)
    }
}

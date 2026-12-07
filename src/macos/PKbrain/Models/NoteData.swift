import Foundation

struct NoteEdgePlacement: Codable, Equatable {
    enum Side: String, Codable, CaseIterable {
        case left, right, bottom, top

        var isVertical: Bool { self == .left || self == .right }
    }

    var side: Side
    var fraction: Double   // Along the edge: bottom→top, or left→right.
    var displayID: UInt32

    var isVertical: Bool { side.isVertical }

    func tabFrame(in area: CGRect) -> CGRect {
        let vertical = isVertical
        let long = min(NoteEdgeGeom.panelLong, vertical ? area.height : area.width)
        let short = min(NoteEdgeGeom.panelShort, vertical ? area.width : area.height)
        let width = vertical ? short : long
        let height = vertical ? long : short
        let fraction = self.fraction.clamped(to: 0...1)

        let x: CGFloat
        let y: CGFloat
        switch side {
        case .left:
            x = area.minX - NoteEdgeGeom.underlap
            y = area.minY + (area.height - height) * fraction
        case .right:
            x = area.maxX - (NoteEdgeGeom.panelShort - NoteEdgeGeom.underlap)
            y = area.minY + (area.height - height) * fraction
        case .bottom:
            x = area.minX + (area.width - width) * fraction
            y = area.minY - NoteEdgeGeom.underlap
        case .top:
            x = area.minX + (area.width - width) * fraction
            y = area.maxY - (NoteEdgeGeom.panelShort - NoteEdgeGeom.underlap)
        }
        return CGRect(x: x, y: y, width: width, height: height)
    }

    mutating func place(center: CGFloat, in area: CGRect) {
        let frame = tabFrame(in: area)
        if isVertical {
            fraction = ((center - area.minY - frame.height / 2) / max(1, area.height - frame.height)).clamped(to: 0...1)
        } else {
            fraction = ((center - area.minX - frame.width / 2) / max(1, area.width - frame.width)).clamped(to: 0...1)
        }
    }
}

enum NoteEdgeGeom {
    static let pageLong: CGFloat = 112
    static let pageShort: CGFloat = 44
    static let panelLong: CGFloat = 132
    static let panelShort: CGFloat = 56
    static let underlap: CGFloat = 14
    static let shadowMargin: CGFloat = 12
    static let cornerRadius: CGFloat = 10
}

struct NoteData: Codable, Identifiable {
    static let defaultWidth = 400
    static let defaultHeight = 400
    static let defaultZoom = 100
    static let minimumZoom = 20
    static let maximumZoom = 300
    static let currentMacFrameVersion = 1

    var id = UUID()
    var title: String
    var theme: NoteTheme
    var content: String
    var monospace: Bool
    var fontFamily: FontFamily
    var zoom: Int
    var width: Int
    var height: Int
    var x: Double?
    var y: Double?
    var macFrameVersion: Int
    var versions: [NoteVersion]
    var pinned: Bool
    var edgePlacement: NoteEdgePlacement?
    var isOpen: Bool
    var isArchived: Bool
    var updatedAt: Date?

    enum CodingKeys: String, CodingKey {
        case id
        case title
        case color
        case content
        case monospace
        case fontFamily
        case zoom
        case width
        case height
        case x
        case y
        case macFrameVersion
        case versions
        case pinned
        case edgePlacement
        case isOpen
        case isArchived
        case updatedAt
    }

    init(
        title: String = RandomContent.title(),
        theme: NoteTheme = .blueberry,
        content: String = "",
        monospace: Bool = false,
        fontFamily: FontFamily = .system,
        zoom: Int = NoteData.defaultZoom,
        width: Int = NoteData.defaultWidth,
        height: Int = NoteData.defaultHeight,
        x: Double? = nil,
        y: Double? = nil,
        macFrameVersion: Int = NoteData.currentMacFrameVersion,
        versions: [NoteVersion] = [],
        pinned: Bool = false,
        isOpen: Bool = true,
        isArchived: Bool = false,
        updatedAt: Date? = nil
    ) {
        self.title = title
        self.theme = theme
        self.content = content
        self.monospace = monospace
        self.fontFamily = fontFamily
        self.zoom = zoom.clamped(to: NoteData.minimumZoom...NoteData.maximumZoom)
        self.width = max(240, width)
        self.height = max(240, height)
        self.x = x
        self.y = y
        self.macFrameVersion = macFrameVersion
        self.versions = versions
        self.pinned = pinned
        self.isOpen = isOpen
        self.isArchived = isArchived
        self.updatedAt = updatedAt
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        title = try container.decodeIfPresent(String.self, forKey: .title) ?? RandomContent.title()
        let colorValue = try container.decodeIfPresent(Int.self, forKey: .color) ?? NoteTheme.blueberry.rawValue
        theme = NoteTheme(rawValue: colorValue) ?? .blueberry
        content = try container.decodeIfPresent(String.self, forKey: .content) ?? ""
        monospace = try container.decodeIfPresent(Bool.self, forKey: .monospace) ?? false
        fontFamily = try container.decodeIfPresent(FontFamily.self, forKey: .fontFamily) ?? .system
        let decodedZoom = try container.decodeIfPresent(Int.self, forKey: .zoom) ?? NoteData.defaultZoom
        zoom = decodedZoom.clamped(to: NoteData.minimumZoom...NoteData.maximumZoom)
        let decodedWidth = try container.decodeIfPresent(Int.self, forKey: .width) ?? NoteData.defaultWidth
        let decodedHeight = try container.decodeIfPresent(Int.self, forKey: .height) ?? NoteData.defaultHeight
        macFrameVersion = try container.decodeIfPresent(Int.self, forKey: .macFrameVersion) ?? 0
        versions = try container.decodeIfPresent([NoteVersion].self, forKey: .versions) ?? []
        pinned = try container.decodeIfPresent(Bool.self, forKey: .pinned) ?? false
        edgePlacement = try? container.decode(NoteEdgePlacement.self, forKey: .edgePlacement)
        isOpen = try container.decodeIfPresent(Bool.self, forKey: .isOpen) ?? true
        isArchived = try container.decodeIfPresent(Bool.self, forKey: .isArchived) ?? false
        updatedAt = try container.decodeIfPresent(Date.self, forKey: .updatedAt)

        if macFrameVersion == 0 && decodedWidth <= 260 && decodedHeight <= 300 {
            width = NoteData.defaultWidth
            height = NoteData.defaultHeight
        } else {
            width = max(240, decodedWidth)
            height = max(240, decodedHeight)
        }

        x = try container.decodeIfPresent(Double.self, forKey: .x)
        y = try container.decodeIfPresent(Double.self, forKey: .y)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encodeIfPresent(edgePlacement, forKey: .edgePlacement)
        try container.encode(title, forKey: .title)
        try container.encode(theme.rawValue, forKey: .color)
        try container.encode(content, forKey: .content)
        try container.encode(monospace, forKey: .monospace)
        try container.encode(fontFamily, forKey: .fontFamily)
        try container.encode(zoom, forKey: .zoom)
        try container.encode(width, forKey: .width)
        try container.encode(height, forKey: .height)
        if let x = x { try container.encode(x, forKey: .x) }
        if let y = y { try container.encode(y, forKey: .y) }
        try container.encode(NoteData.currentMacFrameVersion, forKey: .macFrameVersion)
        if !versions.isEmpty {
            try container.encode(versions, forKey: .versions)
        }
        if pinned {
            try container.encode(pinned, forKey: .pinned)
        }
        if !isOpen {
            try container.encode(isOpen, forKey: .isOpen)
        }
        if isArchived {
            try container.encode(isArchived, forKey: .isArchived)
        }
        if let updatedAt = updatedAt {
            try container.encode(updatedAt, forKey: .updatedAt)
        }
    }
}

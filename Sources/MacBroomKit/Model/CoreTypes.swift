import Foundation

public enum Language: String, Codable {
    case en
    case pt
}

public struct LocalizedText: Codable, Equatable {
    public let en: String
    public let pt: String

    public init(en: String, pt: String) {
        self.en = en
        self.pt = pt
    }

    public func value(for language: Language) -> String {
        switch language {
        case .en: return en
        case .pt: return pt
        }
    }
}

public enum RiskLevel: String, Codable {
    case safe
    case standard
    case aggressive
}

public struct Context {
    public var homeDirectory: URL
    public var dataDirectory: URL
    public var language: Language

    public init(homeDirectory: URL, dataDirectory: URL, language: Language) {
        self.homeDirectory = homeDirectory
        self.dataDirectory = dataDirectory
        self.language = language
    }
}

public struct PreviewResult: Equatable {
    public let actionID: String
    public let affectedPaths: [URL]
    public let estimatedBytes: Int64
    public let reversible: Bool

    public init(actionID: String, affectedPaths: [URL], estimatedBytes: Int64, reversible: Bool) {
        self.actionID = actionID
        self.affectedPaths = affectedPaths
        self.estimatedBytes = estimatedBytes
        self.reversible = reversible
    }
}

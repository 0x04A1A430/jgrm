import Foundation

public enum JgrmArchiveEventKindV1: String, Codable, CaseIterable {
    case profileSnapshot
    case presence
    case gift
    case edit
    case delete
    case deletedReply
}

public struct JgrmArchiveManifestV1: Codable, Equatable {
    public var schemaVersion: Int = 1
    public let createdTimestamp: Int64
    public let sourceBuild: Int

    public init(createdTimestamp: Int64, sourceBuild: Int) {
        self.createdTimestamp = createdTimestamp
        self.sourceBuild = sourceBuild
    }
}

public struct JgrmArchiveEventIdentityV1: Hashable, Comparable {
    public let accountPeerId: Int64
    public let peerId: Int64
    public let messageId: Int32
    public let eventTimestamp: Int64
    public let kind: JgrmArchiveEventKindV1

    public static func < (lhs: Self, rhs: Self) -> Bool {
        if lhs.eventTimestamp != rhs.eventTimestamp { return lhs.eventTimestamp < rhs.eventTimestamp }
        if lhs.accountPeerId != rhs.accountPeerId { return lhs.accountPeerId < rhs.accountPeerId }
        if lhs.peerId != rhs.peerId { return lhs.peerId < rhs.peerId }
        if lhs.messageId != rhs.messageId { return lhs.messageId < rhs.messageId }
        return lhs.kind.rawValue < rhs.kind.rawValue
    }
}

public struct JgrmArchiveEventV1: Codable, Equatable {
    public let accountPeerId: Int64
    public let peerId: Int64
    public let messageId: Int32
    public let eventTimestamp: Int64
    public let kind: JgrmArchiveEventKindV1
    public let payload: [String: String]

    public var identity: JgrmArchiveEventIdentityV1 {
        return JgrmArchiveEventIdentityV1(
            accountPeerId: self.accountPeerId,
            peerId: self.peerId,
            messageId: self.messageId,
            eventTimestamp: self.eventTimestamp,
            kind: self.kind
        )
    }
}

public struct JgrmArchiveV1: Codable, Equatable {
    public var schemaVersion: Int = 1
    public var manifest: JgrmArchiveManifestV1
    public var events: [JgrmArchiveEventV1]

    public init(manifest: JgrmArchiveManifestV1, events: [JgrmArchiveEventV1]) {
        self.manifest = manifest
        self.events = events
    }
}

public enum JgrmArchiveError: Error, Equatable {
    case unsupportedSchemaVersion(Int)
    case eventLimitExceeded(Int)
}

public enum JgrmArchiveCodec {
    public static let maximumEventCount = 100_000

    public static func encode(_ archive: JgrmArchiveV1) throws -> Data {
        try self.validate(archive)
        let encoder = JSONEncoder()
        encoder.outputFormatting = JSONEncoder.OutputFormatting.sortedKeys
        return try encoder.encode(archive)
    }

    public static func decode(_ data: Data) throws -> JgrmArchiveV1 {
        let archive = try JSONDecoder().decode(JgrmArchiveV1.self, from: data)
        try self.validate(archive)
        return archive
    }

    public static func merged(
        current: JgrmArchiveV1,
        imported: JgrmArchiveV1
    ) throws -> JgrmArchiveV1 {
        try self.validate(current)
        try self.validate(imported)
        var values: [JgrmArchiveEventIdentityV1: JgrmArchiveEventV1] = [:]
        for event in current.events { values[event.identity] = event }
        for event in imported.events { values[event.identity] = event }
        let events = values.values.sorted { $0.identity < $1.identity }
        guard events.count <= self.maximumEventCount else {
            throw JgrmArchiveError.eventLimitExceeded(events.count)
        }
        return JgrmArchiveV1(manifest: imported.manifest, events: events)
    }

    private static func validate(_ archive: JgrmArchiveV1) throws {
        guard archive.schemaVersion == 1, archive.manifest.schemaVersion == 1 else {
            throw JgrmArchiveError.unsupportedSchemaVersion(archive.schemaVersion)
        }
        guard archive.events.count <= self.maximumEventCount else {
            throw JgrmArchiveError.eventLimitExceeded(archive.events.count)
        }
    }
}

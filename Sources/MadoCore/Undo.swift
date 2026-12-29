import Foundation
import CoreGraphics

public struct WindowIdentity: Codable, Hashable, Sendable {
    public var pid: Int32
    public var title: String
    public var ordinal: Int

    public init(pid: Int32, title: String, ordinal: Int) {
        self.pid = pid
        self.title = title
        self.ordinal = ordinal
    }
}

public struct FrameChange: Codable, Equatable, Sendable {
    public var identity: WindowIdentity
    public var frame: CGRect

    public init(identity: WindowIdentity, frame: CGRect) {
        self.identity = identity
        self.frame = frame
    }
}

public struct UndoRecord: Codable, Equatable, Sendable {
    public var title: String
    public var changes: [FrameChange]

    public init(title: String, changes: [FrameChange]) {
        self.title = title
        self.changes = changes
    }
}

public struct UndoHistory: Codable, Equatable, Sendable {
    public private(set) var records: [UndoRecord] = []
    public var limit: Int = 50

    public init(limit: Int = 50) {
        self.limit = limit
    }

    public mutating func push(_ record: UndoRecord) {
        records.append(record)
        if records.count > limit {
            records.removeFirst(records.count - limit)
        }
    }

    public mutating func pop() -> UndoRecord? {
        records.popLast()
    }

    public var canUndo: Bool { !records.isEmpty }
}

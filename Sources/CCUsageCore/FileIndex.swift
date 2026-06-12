import Foundation

public struct FileEntry: Codable, Equatable {
    public var size: Int
    public var mtime: Double          // timeIntervalSince1970
    public var aggregate: Aggregate

    public init(size: Int, mtime: Double, aggregate: Aggregate) {
        self.size = size
        self.mtime = mtime
        self.aggregate = aggregate
    }
}

public struct FileIndex: Codable, Equatable {
    public var entries: [String: FileEntry] = [:]   // key = 绝对路径

    public init() {}

    public static func load(from url: URL) -> FileIndex {
        guard let data = try? Data(contentsOf: url),
              let idx = try? JSONDecoder().decode(FileIndex.self, from: data)
        else { return FileIndex() }
        return idx
    }

    public func save(to url: URL) throws {
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let data = try JSONEncoder().encode(self)
        try data.write(to: url, options: .atomic)
    }
}

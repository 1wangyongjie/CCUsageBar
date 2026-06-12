import Foundation

public final class UsageEngine {
    public let projectsDir: URL
    public let indexURL: URL
    private var index: FileIndex

    public init(projectsDir: URL, indexURL: URL) {
        self.projectsDir = projectsDir
        self.indexURL = indexURL
        self.index = FileIndex.load(from: indexURL)
    }

    /// 全量遍历 *.jsonl；size+mtime 未变则复用缓存的记录列表，否则重解析。
    /// 跨文件全局去重（按 dedupKey）后再聚合，确保同一消息只计一次。
    public func scan(calendar: Calendar = Calendar.current) -> Aggregate {
        let fm = FileManager.default
        var newIndex = FileIndex()
        var allRecords: [UsageRecord] = []

        guard let en = fm.enumerator(
            at: projectsDir,
            includingPropertiesForKeys: [.fileSizeKey, .contentModificationDateKey],
            options: [.skipsHiddenFiles]
        ) else {
            return Aggregate()
        }

        for case let url as URL in en where url.pathExtension == "jsonl" {
            let attrs = try? fm.attributesOfItem(atPath: url.path)
            let size = (attrs?[.size] as? Int) ?? -1
            let mtime = (attrs?[.modificationDate] as? Date)?.timeIntervalSince1970 ?? -1
            let path = url.path

            let fileRecords: [UsageRecord]
            if let cached = index.entries[path], cached.size == size, cached.mtime == mtime {
                fileRecords = cached.records
            } else {
                fileRecords = (try? TranscriptParser.parse(contentsOf: url)) ?? []
            }
            newIndex.entries[path] = FileEntry(size: size, mtime: mtime, records: fileRecords)
            allRecords.append(contentsOf: fileRecords)
        }

        // 跨文件全局去重：非空 dedupKey 只保留首次出现。
        var globalSeen = Set<String>()
        var deduped: [UsageRecord] = []
        for r in allRecords {
            if r.dedupKey.isEmpty {
                deduped.append(r)
            } else if globalSeen.insert(r.dedupKey).inserted {
                deduped.append(r)
            }
        }

        index = newIndex
        try? index.save(to: indexURL)
        return Aggregator(calendar: calendar).aggregate(deduped)
    }
}

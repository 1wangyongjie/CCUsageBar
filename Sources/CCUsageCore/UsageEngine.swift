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

    /// 全量遍历 *.jsonl；size+mtime 未变则复用缓存的每文件聚合，否则重解析。
    public func scan(calendar: Calendar = Calendar.current) -> Aggregate {
        let fm = FileManager.default
        let aggregator = Aggregator(calendar: calendar)
        var newIndex = FileIndex()
        var total = Aggregate()

        guard let en = fm.enumerator(
            at: projectsDir,
            includingPropertiesForKeys: [.fileSizeKey, .contentModificationDateKey],
            options: [.skipsHiddenFiles]
        ) else {
            return total
        }

        for case let url as URL in en where url.pathExtension == "jsonl" {
            let attrs = try? fm.attributesOfItem(atPath: url.path)
            let size = (attrs?[.size] as? Int) ?? -1
            let mtime = (attrs?[.modificationDate] as? Date)?.timeIntervalSince1970 ?? -1
            let path = url.path

            let fileAgg: Aggregate
            if let cached = index.entries[path], cached.size == size, cached.mtime == mtime {
                fileAgg = cached.aggregate
            } else {
                let records = (try? TranscriptParser.parse(contentsOf: url)) ?? []
                fileAgg = aggregator.aggregate(records)
            }
            newIndex.entries[path] = FileEntry(size: size, mtime: mtime, aggregate: fileAgg)
            total.merge(fileAgg)
        }

        index = newIndex
        try? index.save(to: indexURL)
        return total
    }
}

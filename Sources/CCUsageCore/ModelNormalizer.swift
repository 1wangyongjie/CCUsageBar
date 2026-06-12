import Foundation

public enum ModelNormalizer {
    /// 剥离 `[...]` 变体后缀与结尾 `-YYYYMMDD` 日期后缀，得到价格表可查的稳定模型 id。
    public static func normalize(_ raw: String) -> String {
        var s = raw
        if let r = s.range(of: "\\[[^\\]]*\\]", options: .regularExpression) {
            s.removeSubrange(r)
        }
        if let r = s.range(of: "-[0-9]{8}$", options: .regularExpression) {
            s.removeSubrange(r)
        }
        return s
    }
}

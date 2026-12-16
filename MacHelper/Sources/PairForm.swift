import Foundation

/// `POST /pair` 본문(application/x-www-form-urlencoded)에서 `pin` 값을 꺼낸다.
enum PairForm {
    static let maxBodyBytes = 1024

    static func pin(fromBody body: Data) -> String? {
        guard let text = String(data: body, encoding: .utf8) else { return nil }
        for field in text.split(separator: "&") {
            let kv = field.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
            guard kv.count == 2, kv[0] == "pin" else { continue }
            let raw = String(kv[1]).replacingOccurrences(of: "+", with: " ")
            return (raw.removingPercentEncoding ?? raw).trimmingCharacters(in: .whitespaces)
        }
        return nil
    }
}

import Foundation

/// Bounded local diagnostics: stage names, error codes and random request IDs only, never photos or label text.
/// Serial writes stay off the UI thread. Caches are not backed up and can be removed by the OS.
enum ScanDiagnostics {
    private static let queue = DispatchQueue(label: "com.ziweiliu.xiaojiudan.scan-diagnostics")

    static func record(_ event: String) {
        let line = "\(Date().ISO8601Format()) \(event)\n"
        queue.async {
            guard let directory = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first else { return }
            let url = directory.appendingPathComponent("bottle-scan.log")
            var lines = ((try? String(contentsOf: url, encoding: .utf8)) ?? "").split(separator: "\n").suffix(100).map(String.init)
            lines.append(line.trimmingCharacters(in: .newlines))
            try? (lines.joined(separator: "\n") + "\n").write(to: url, atomically: true, encoding: .utf8)
        }
    }
}

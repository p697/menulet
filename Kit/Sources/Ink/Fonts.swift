import CoreText
import Foundation

/// Registers the bundled fonts with the process. Safe to call more than once.
public enum InkFonts {
    nonisolated(unsafe) private static var registered = false
    private static let lock = NSLock()

    public static func register() {
        lock.lock()
        defer { lock.unlock() }
        guard !registered else { return }
        registered = true
        // 霞鹜文楷 comes as collections: each face with its compact-punctuation twin (scripts/compact-punctuation.py).
        let urls = ["ttf", "ttc"].flatMap { Bundle.module.urls(forResourcesWithExtension: $0, subdirectory: "Fonts") ?? [] }
        for url in urls {
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
    }
}

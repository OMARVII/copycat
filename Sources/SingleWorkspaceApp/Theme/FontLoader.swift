import CoreText
import Foundation

public enum FontLoader {
    nonisolated(unsafe) private static var registered = false

    public static func registerBundledFonts() {
        guard !registered else { return }
        registered = true

        var registeredURLs = Set<URL>()

        // Prefer bundled .app Contents/Resources/Fonts first so a relocated .app bundle never triggers
        // SwiftPM's Bundle.module fatalError lookup.
        if let mainFonts = Bundle.main.resourceURL?.appendingPathComponent("Fonts", isDirectory: true) {
            registerFonts(in: mainFonts, registeredURLs: &registeredURLs)
        }

        if registeredURLs.isEmpty {
            let fallbackFolders: [URL?] = [
                Bundle.module.resourceURL?.appendingPathComponent("Fonts", isDirectory: true),
                Bundle.module.url(forResource: "Fonts", withExtension: nil)
            ]
            for folder in fallbackFolders.compactMap({ $0 }) {
                registerFonts(in: folder, registeredURLs: &registeredURLs)
            }
        }
    }

    private static func registerFonts(in folder: URL, registeredURLs: inout Set<URL>) {
        guard let files = try? FileManager.default.contentsOfDirectory(
            at: folder,
            includingPropertiesForKeys: nil
        ) else { return }
        for file in files where file.pathExtension.lowercased() == "ttf" || file.pathExtension.lowercased() == "otf" {
            let standardized = file.standardizedFileURL
            guard !registeredURLs.contains(standardized) else { continue }
            registeredURLs.insert(standardized)
            CTFontManagerRegisterFontsForURL(standardized as CFURL, .process, nil)
        }
    }
}

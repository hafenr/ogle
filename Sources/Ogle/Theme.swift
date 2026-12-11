import Foundation

/// A look for the preview: GitHub's, which is the page's own, or a stylesheet over it, bundled
/// with Ogle or of the user's. A theme's name is its file's.
struct Theme: Equatable {
    static let github = Theme(name: "GitHub", url: nil)

    let name: String
    /// The stylesheet; nil for GitHub's look.
    let url: URL?

    /// Where the user's own themes go.
    static let userFolder = FileManager.default.homeDirectoryForCurrentUser.appending(path: ".config/ogle/themes")

    /// The themes that come with Ogle, GitHub's first, and the user's own from `userFolder`,
    /// each by name. A theme of the user's replaces a bundled one of the same name.
    static func all(resources: URL, userFolder: URL = userFolder) throws -> (bundled: [Theme], user: [Theme]) {
        let user = try themes(in: userFolder)
        let bundled = try [.github] + themes(in: resources.appending(path: "web/themes"))
        return (bundled.filter { theme in !user.contains { $0.name == theme.name } }, user)
    }

    /// The theme named `name`, GitHub's for nil.
    static func named(_ name: String?, resources: URL) throws -> Theme {
        let name = name ?? github.name
        let (bundled, user) = try all(resources: resources)
        guard let theme = (bundled + user).first(where: { $0.name == name }) else { throw Missing(name: name) }
        return theme
    }

    private static func themes(in folder: URL) throws -> [Theme] {
        let files: [URL]
        do {
            files = try FileManager.default.contentsOfDirectory(
                at: folder, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)
        } catch CocoaError.fileReadNoSuchFile {
            return []
        }
        return files.filter { $0.pathExtension.lowercased() == "css" }
            .map { Theme(name: $0.deletingPathExtension().lastPathComponent, url: $0) }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    /// A theme chosen once whose file is gone.
    struct Missing: LocalizedError {
        let name: String

        var errorDescription: String? { "The theme “\(name)” is gone." }
        var recoverySuggestion: String? {
            let folder = (Theme.userFolder.path as NSString).abbreviatingWithTildeInPath
            return "Ogle shows GitHub’s look instead. Put \(name).css back in \(folder), or choose another theme in Settings."
        }
    }

    /// A theme whose stylesheet the page could not load.
    struct LoadFailure: LocalizedError {
        let theme: Theme

        var errorDescription: String? { "The theme “\(theme.name)” could not be loaded." }
        var recoverySuggestion: String? {
            "Ogle shows GitHub’s look instead. Check that \(theme.url?.path ?? theme.name) can be read, then choose the theme again."
        }
    }
}

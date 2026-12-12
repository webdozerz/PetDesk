import AppKit

/// Files the pet holds: drop files on the pet, drag them out later.
/// Kept as security-scoped bookmarks so the shelf survives a restart inside the App Sandbox;
/// files that were moved away or deleted quietly drop off.
final class FileShelf {
    static let limit = 20

    private(set) var items: [URL] = []
    var onChange: (() -> Void)?

    private let defaults: UserDefaults
    private let key = "shelf"
    /// URLs whose security scope is open right now (closed when they leave the shelf).
    private var scoped: Set<URL> = []

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        restore()
    }

    var isEmpty: Bool { items.isEmpty }

    /// Adds files (folders too); ones already on the shelf move to the top. Returns how many were new.
    @discardableResult
    func add(_ urls: [URL]) -> Int {
        var added = 0
        for url in urls where url.isFileURL {
            let url = url.standardizedFileURL
            if let i = items.firstIndex(of: url) { items.remove(at: i) } else { added += 1 }
            items.append(url)
        }
        while items.count > Self.limit { release(items.removeFirst()) }
        save()
        onChange?()
        return added
    }

    func remove(_ urls: [URL]) {
        let gone = Set(urls.map(\.standardizedFileURL))
        for url in items where gone.contains(url) { release(url) }
        items.removeAll { gone.contains($0) }
        save()
        onChange?()
    }

    func removeAll() { remove(items) }

    /// Drops files that no longer exist (moved to the Trash by the user, renamed elsewhere).
    func prune() {
        let missing = items.filter { !FileManager.default.fileExists(atPath: $0.path) }
        if !missing.isEmpty { remove(missing) }
    }

    /// Icon of the newest file, as Finder shows it.
    var topIcon: NSImage? {
        items.last.map { NSWorkspace.shared.icon(forFile: $0.path) }
    }

    // MARK: - Persistence

    private func save() {
        let bookmarks = items.compactMap { url -> Data? in
            try? url.bookmarkData(options: [.withSecurityScope, .securityScopeAllowOnlyReadAccess],
                                  includingResourceValuesForKeys: nil, relativeTo: nil)
        }
        defaults.set(bookmarks, forKey: key)
    }

    private func restore() {
        let saved = defaults.array(forKey: key) as? [Data] ?? []
        for data in saved {
            var stale = false
            guard let url = try? URL(resolvingBookmarkData: data, options: [.withSecurityScope],
                                     relativeTo: nil, bookmarkDataIsStale: &stale) else { continue }
            if url.startAccessingSecurityScopedResource() { scoped.insert(url) }
            guard FileManager.default.fileExists(atPath: url.path) else { release(url); continue }
            items.append(url.standardizedFileURL)
        }
        if items.count != saved.count { save() }
    }

    private func release(_ url: URL) {
        if let match = scoped.first(where: { $0.standardizedFileURL == url.standardizedFileURL }) {
            match.stopAccessingSecurityScopedResource()
            scoped.remove(match)
        }
    }
}

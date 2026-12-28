import Foundation

struct Entry: Identifiable {
    let id: URL
    let folder: Bool
    let bytes: Int64?
    let date: Date?
    var name: String { id.lastPathComponent }
}

enum Disk {
    static let keys: Set<URLResourceKey> = [.isDirectoryKey,.isSymbolicLinkKey,.isPackageKey,.fileSizeKey,.contentModificationDateKey,.isRegularFileKey]
    static func entry(_ url: URL) throws -> Entry {
        let v = try url.resourceValues(forKeys: keys)
        let dir = v.isDirectory == true && v.isSymbolicLink != true && v.isPackage != true
        return Entry(id:url, folder:dir, bytes:v.isRegularFile == true ? v.fileSize.map(Int64.init) : nil, date:v.contentModificationDate)
    }
    static func list(_ root: URL, _ query: String, _ hidden: Bool) throws -> ([Entry],String) {
        let fm = FileManager.default
        let options: FileManager.DirectoryEnumerationOptions = hidden ? [] : [.skipsHiddenFiles]
        var rows = [Entry]()
        var skipped = 0
        var note = ""
        func add(_ url: URL) {
            do { rows.append(try entry(url)) } catch { skipped += 1 }
        }
        if query.isEmpty {
            for url in try fm.contentsOfDirectory(at:root,includingPropertiesForKeys:Array(keys),options:options) {
                try Task.checkCancellation()
                add(url)
            }
        } else {
            guard let walker = fm.enumerator(at:root,includingPropertiesForKeys:Array(keys),options:options.union(.skipsPackageDescendants),errorHandler:{ _,_ in skipped += 1; return !Task.isCancelled }) else { throw CocoaError(.fileReadUnknown) }
            for case let url as URL in walker {
                try Task.checkCancellation()
                if url.lastPathComponent.localizedCaseInsensitiveContains(query) { add(url) }
                if rows.count == 5000 { note = "First 5,000 matches"; break }
            }
        }
        if skipped > 0 { note += "  •  Skipped \(skipped) unreadable items" }
        return (rows.sorted {
            if $0.folder != $1.folder { return $0.folder }
            return $0.name.localizedStandardCompare($1.name) == .orderedAscending
        },note)
    }
    static func size(_ root: URL) throws -> Int64 {
        var failure: Error?
        guard let walker = FileManager.default.enumerator(at:root,includingPropertiesForKeys:Array(keys),errorHandler:{ _,error in failure = error; return false }) else { throw CocoaError(.fileReadUnknown) }
        var total: Int64 = 0
        for case let url as URL in walker {
            try Task.checkCancellation()
            total += try entry(url).bytes ?? 0
        }
        if let error = failure { throw error }
        return total
    }
}

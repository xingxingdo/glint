import Foundation
@main struct Stress {
    static func main() async throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try fm.createDirectory(at:root,withIntermediateDirectories:true)
        defer { try? fm.removeItem(at:root) }
        for i in 0..<5100 { try Data([1]).write(to:root.appendingPathComponent("item-\(i)")) }
        let hits = try Disk.list(root,"item",false)
        precondition(hits.0.count == 5000 && !hits.1.isEmpty)
        let rows = try Disk.list(root,"",false).0
        precondition(rows.count == 5100 && rows[2].name == "item-2")
        let size = try Disk.size(root)
        precondition(size == 5100)
        let task = Task.detached { try Disk.list(root,"item",true) }
        task.cancel()
        do { _ = try await task.value; fatalError() } catch is CancellationError {}
        let empty = try Disk.list(root,"missing",true)
        precondition(empty.0.isEmpty)
        print("5 stress checks passed")
    }
}

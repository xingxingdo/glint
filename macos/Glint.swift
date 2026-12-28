import SwiftUI
import QuickLookUI

struct Preview: NSViewRepresentable {
    let url: URL
    func makeNSView(context: Context) -> QLPreviewView {
        let view = QLPreviewView(frame:.zero,style:.normal)!
        view.previewItem = url as NSURL
        return view
    }
    func updateNSView(_ view: QLPreviewView, context: Context) {}
}

@MainActor final class Browser: ObservableObject {
    @Published var root = FileManager.default.homeDirectoryForCurrentUser
    init() {
        let args = CommandLine.arguments
        if let index = args.firstIndex(of:"--folder"), index+1 < args.count {
            root = URL(fileURLWithPath:args[index+1],isDirectory:true).standardizedFileURL
        }
    }
    @Published var rows = [Entry]()
    @Published var selected: URL?
    @Published var query = ""
    @Published var hidden = false
    @Published var note = ""
    @Published var busy = false
    @Published var history = [URL]()
    @Published var forward = [URL]()
    @Published var sizes = [URL:Int64]()
    @Published var preview: Entry?
    private var job: Task<Void,Never>?
    var item: Entry? { rows.first { $0.id == selected } }
    func stop() {
        job?.cancel()
        busy = false
    }
    func go(_ url: URL, record: Bool = true) {
        if record && root != url { history.append(root); forward.removeAll() }
        root = url
        if query.isEmpty { reload() } else { query = "" }
    }
    func reload() {
        stop()
        selected = nil
        sizes.removeAll()
        rows = []
        busy = true
        let q = query.trimmingCharacters(in:.whitespacesAndNewlines)
        note = q.isEmpty ? "Loading…" : "Searching subfolders…"
        job = Task { [root,hidden] in
            do {
                if !q.isEmpty { try await Task.sleep(for:.milliseconds(300)) }
                let work = Task.detached(priority:.userInitiated) { try Disk.list(root,q,hidden) }
                let result = try await withTaskCancellationHandler(operation:{ try await work.value },onCancel:{ work.cancel() })
                try Task.checkCancellation()
                rows = result.0
                note = result.1
            } catch {
                if Task.isCancelled { return }
                note = error.localizedDescription
            }
            busy = false
        }
    }
    func measure() {
        let folders = rows.filter { $0.folder && (selected == nil || $0.id == selected) }
        busy = true
        job = Task {
            var failures = 0
            for folder in folders {
                if Task.isCancelled { return }
                note = "Measuring \(folder.name)…"
                let work = Task.detached(priority:.utility) { try Disk.size(folder.id) }
                do {
                    let bytes = try await withTaskCancellationHandler(operation:{ try await work.value },onCancel:{ work.cancel() })
                    try Task.checkCancellation()
                    sizes[folder.id] = bytes
                } catch {
                    if Task.isCancelled { return }
                    failures += 1
                }
            }
            note = failures == 0 ? "Sizes include hidden files" : "Could not measure \(failures) folders"
            busy = false
        }
    }
    func open(_ entry: Entry) {
        if entry.folder { go(entry.id) }
        else if !NSWorkspace.shared.open(entry.id) { note = "Cannot open \(entry.name)" }
    }
    func choose() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.directoryURL = root
        if panel.runModal() == .OK, let url = panel.url { go(url) }
    }
}

struct Explorer: View {
    @StateObject private var b = Browser()
    @FocusState private var searching: Bool
    let home = FileManager.default.homeDirectoryForCurrentUser
    let places = [("Desktop","desktopcomputer"),("Documents","doc"),("Downloads","arrow.down.circle"),("Pictures","photo"),("Movies","film"),("Music","music.note")]
    func place(_ title:String,_ icon:String,_ url:URL) -> some View {
        Button { b.go(url) } label: {
            Label(title,systemImage:icon).frame(maxWidth:.infinity,alignment:.leading).padding(6)
                .background(b.root.path == url.path ? Color.accentColor.opacity(0.16) : Color.clear,in:RoundedRectangle(cornerRadius:7)).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
    var body: some View {
        NavigationSplitView {
            List {
                Section("Favorites") {
                    place("Home","house",home)
                    ForEach(places,id:\.0) { name,icon in place(name,icon,home.appendingPathComponent(name)) }
                }
                Section("Locations") {
                    place("Applications","square.grid.2x2",URL(fileURLWithPath:"/Applications"))
                    place("Volumes","externaldrive",URL(fileURLWithPath:"/Volumes"))
                    Button { b.choose() } label: { Label("Open Folder…",systemImage:"folder.badge.plus") }.keyboardShortcut("o")
                }
            }.navigationSplitViewColumnWidth(min:165,ideal:190,max:260)
        } detail: {
            VStack(spacing:0) {
                HStack {
                    Image(systemName:"folder.fill").foregroundStyle(.cyan)
                    Text(b.root.path).lineLimit(1).truncationMode(.middle).textSelection(.enabled)
                    Spacer()
                    TextField("Search this folder",text:$b.query).focused($searching).onSubmit { searching = false }.frame(width:190)
                    if !b.query.isEmpty { Button { b.query = "" } label:{ Image(systemName:"xmark.circle.fill") }.buttonStyle(.plain) }
                }.padding(10)
                Divider()
                files
                Divider()
                HStack {
                    Text(b.rows.count == 1 ? "1 item" : "\(b.rows.count) items")
                    if b.busy {
                        ProgressView().controlSize(.small)
                        Button("Stop") { b.stop(); b.note = "Stopped" }
                    }
                    Text(b.note).lineLimit(1).help(b.note)
                    Spacer()
                    Toggle("Hidden files",isOn:$b.hidden).toggleStyle(.checkbox)
                }.font(.callout).foregroundStyle(.secondary).padding(10)
            }
            .navigationTitle(b.root.lastPathComponent.isEmpty ? "/" : b.root.lastPathComponent)
            .toolbar { controls }
            .onAppear { b.reload() }.onDisappear { b.stop() }
            .onChange(of:b.query) { b.reload() }
            .onChange(of:b.hidden) { b.reload() }
            .sheet(item:$b.preview) { entry in
                VStack {
                    HStack { Text(entry.name).bold(); Spacer(); Button("Done") { b.preview = nil }.keyboardShortcut(.cancelAction) }
                    Preview(url:entry.id)
                }.padding().frame(width:660,height:480)
            }
        }.frame(minWidth:820,minHeight:460)
    }
    var files: some View {
        Table(b.rows,selection:$b.selected) {
            TableColumn("Name") { row in
                HStack {
                    Image(nsImage:NSWorkspace.shared.icon(forFile:row.id.path)).resizable().frame(width:22,height:22)
                    VStack(alignment:.leading) {
                        Text(row.name).lineLimit(1).truncationMode(.middle)
                        if !b.query.isEmpty { Text(row.id.deletingLastPathComponent().path).font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle) }
                    }
                }.padding(.vertical,3).help(row.id.path)
            }.width(min:180,ideal:340)
            TableColumn("Size") { row in
                Text((b.sizes[row.id] ?? row.bytes).map { ByteCountFormatter.string(fromByteCount:$0,countStyle:.file) } ?? "—").monospacedDigit()
            }.width(96)
            TableColumn("Modified") { row in
                Text(row.date?.formatted(date:.abbreviated,time:.shortened) ?? "—").foregroundStyle(.secondary)
            }.width(178)
        }.contextMenu(forSelectionType:URL.self) { ids in
            if let url = ids.first, let entry = b.rows.first(where:{$0.id == url}) {
                Button("Open") { b.open(entry) }
                Button("Quick Look") { b.preview = entry }
                Button("Reveal in Finder") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
                Button("Copy Path") { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(url.path,forType:.string) }
            }
        } primaryAction: { ids in
            if let entry = b.rows.first(where:{ids.contains($0.id)}) { b.open(entry) }
        }
        .overlay { if !b.busy && b.rows.isEmpty { ContentUnavailableView(b.note.isEmpty ? (b.query.isEmpty ? "Empty folder" : "No matches") : b.note,systemImage:"folder") } }
    }
    @ToolbarContentBuilder var controls: some ToolbarContent {
        ToolbarItemGroup {
            Button("Back",systemImage:"chevron.left") { if let url = b.history.popLast() { b.forward.append(b.root); b.go(url,record:false) } }.disabled(b.history.isEmpty).keyboardShortcut("[")
            Button("Forward",systemImage:"chevron.right") { if let url = b.forward.popLast() { b.history.append(b.root); b.go(url,record:false) } }.disabled(b.forward.isEmpty).keyboardShortcut("]")
            Button("Up",systemImage:"arrow.up") { b.go(b.root.deletingLastPathComponent()) }.keyboardShortcut(.upArrow)
            Button("Refresh",systemImage:"arrow.clockwise") { b.reload() }.keyboardShortcut("r")
            Button("Search",systemImage:"magnifyingglass") { searching = true }.keyboardShortcut("f")
            Button("Open Selection",systemImage:"arrow.up.forward.square") { if let item = b.item { b.open(item) } }.disabled(b.selected == nil)
            Button("Quick Look",systemImage:"eye") { b.preview = b.item }.disabled(b.selected == nil).keyboardShortcut(searching ? nil : KeyboardShortcut(.space,modifiers:[]))
            Button("Calculate Sizes",systemImage:"chart.bar") { b.measure() }.disabled(b.busy || (b.selected != nil && b.item?.folder != true)).help("Calculate selected folder size or all listed folders")
        }
    }
}

@main struct Glint: App {
    var body: some Scene {
        WindowGroup { Explorer() }.defaultSize(width:1020,height:640)
    }
}

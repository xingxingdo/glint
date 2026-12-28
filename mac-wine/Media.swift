import Cocoa
import ImageIO
import AVKit
import CoreText

private let images: Set<String> = ["jpg","jpeg","jpe","png","heic","heif","gif","tif","tiff","webp","bmp","avif","ico","dng","cr2","cr3","nef","arw","psd","jxl","jp2","raf","orf","rw2"]
private let movies: Set<String> = ["mp4","mov","m4v","avi","mkv","webm","wmv","mpeg","mpg","ts","mts","m2ts","flv","3gp","ogv","vob","mxf"]
private let formats = "mov,matroska,webm,avi,mpeg,mpegts,asf,flv,ogg,mxf,hevc,h264"
private func tool(_ name: String) -> URL? {
    ["/opt/homebrew/bin/","/usr/local/bin/","/opt/homebrew/opt/ffmpeg/bin/"].map {
        URL(fileURLWithPath: $0 + name)
    }.first { FileManager.default.isExecutableFile(atPath: $0.path) }
}

private func decode(_ source: CGImageSource?, _ edge: Int) -> CGImage? {
    guard let source,
          let p = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString:Any],
          let w = p[kCGImagePropertyPixelWidth] as? Double,
          let h = p[kCGImagePropertyPixelHeight] as? Double,
          w > 0, h > 0, w*h <= 150_000_000 else { return nil }
    let options: [CFString:Any] = [
        kCGImageSourceCreateThumbnailFromImageAlways:true,
        kCGImageSourceCreateThumbnailWithTransform:true,
        kCGImageSourceShouldCacheImmediately:true,
        kCGImageSourceThumbnailMaxPixelSize:max(128,edge)
    ]
    return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
}

// Inspect regular payloads in memory only. No archive paths are written to disk.
private func archiveCover(_ url: URL, _ edge: Int) -> (CGImage?,String) {
    let locale = zip_locale()
    let previous = uselocale(locale)
    defer {
        if let locale {
            uselocale(previous)
            freelocale(locale)
        }
    }
    guard let reader = archive_read_new() else { return (nil,"?") }
    defer { archive_read_free(reader) }
    archive_read_support_format_zip(reader)
    archive_read_set_options(reader, "zip:!mac-ext")
    guard archive_read_open_filename(reader, url.path, 65536) == 0 else { return (nil,"?") }
    var count = 0, budget = 16 * 1024 * 1024, attempts = 0
    var entry: OpaquePointer?
    for _ in 0..<4096 {
        let rc = archive_read_next_header(reader, &entry)
        if rc == 1 { return (nil, String(count)) }
        guard rc >= -20, let entry else { return (nil,"?") }
        guard let path = archive_entry_pathname_utf8(entry) ?? archive_entry_pathname(entry) else { continue }
        let name = String(cString:path)
        if name.hasSuffix("/") || name.hasPrefix("__MACOSX/") || name.split(separator:"/").last?.hasPrefix(".") == true { continue }
        count += 1
        let size = Int(archive_entry_size(entry))
        guard attempts < 6, size > 0, size <= budget, images.contains((name as NSString).pathExtension.lowercased()) else { continue }
        attempts += 1
        budget -= size
        var bytes = Data(count:size)
        let n = bytes.withUnsafeMutableBytes { archive_read_data(reader, $0.baseAddress, size) }
        if n == size, let image = decode(CGImageSourceCreateWithData(bytes as CFData, nil),edge) {
            return (image,"")
        }
    }
    return (nil,"…")
}

private func videoFrame(_ url: URL, _ edge: Int) -> CGImage? {
    guard let executable = tool("ffmpeg") else {
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url:url))
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width:edge,height:edge)
        return try? generator.copyCGImage(at:.zero,actualTime:nil)
    }
    let process = Process(), pipe = Pipe()
    process.executableURL = executable
    process.arguments = ["-nostdin","-loglevel","error","-protocol_whitelist","file","-format_whitelist",formats,
                         "-threads","2","-i",url.path,"-an","-sn","-frames:v","1","-vf",
                         "scale=\(edge):\(edge):force_original_aspect_ratio=decrease","-c:v","png","-f","image2pipe","pipe:1"]
    process.standardOutput = pipe
    process.standardError = FileHandle.nullDevice
    do { try process.run() } catch { return nil }
    DispatchQueue.global().asyncAfter(deadline:.now()+6) {
        if process.isRunning { kill(process.processIdentifier,SIGKILL) }
    }
    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    return decode(CGImageSourceCreateWithData(data as CFData,nil),edge)
}

private func label(_ text:String, _ ctx:CGContext, _ box:CGRect) {
    ctx.setFillColor(CGColor(srgbRed:0.08,green:0.2,blue:0.35,alpha:0.97))
    ctx.addPath(CGPath(roundedRect:box,cornerWidth:box.height*0.18,cornerHeight:box.height*0.18,transform:nil))
    ctx.fillPath()
    let font = CTFontCreateWithName("Helvetica-Bold" as CFString,min(box.height*0.66,box.width/CGFloat(text.count)),nil)
    let line = CTLineCreateWithAttributedString(NSAttributedString(string:text,attributes:[
        .font:font,.foregroundColor:CGColor(gray:1,alpha:1)]))
    ctx.textPosition = CGPoint(x:box.midX-CGFloat(CTLineGetTypographicBounds(line,nil,nil,nil))/2,y:box.midY-CTFontGetCapHeight(font)/2)
    CTLineDraw(line,ctx)
}

func thumbnail(_ url:URL, edge:Int) -> Data {
    let ext = url.pathExtension.lowercased()
    var image:CGImage?, info:String?
    if images.contains(ext) {
        image = decode(CGImageSourceCreateWithURL(url as CFURL,nil),edge)
    } else if movies.contains(ext) {
        image = videoFrame(url,edge)
    } else if ext == "zip" || ext == "cbz" {
        (image,info) = archiveCover(url,edge)
    }
    if image == nil && info == nil {
        image = NSWorkspace.shared.icon(forFile:url.path).cgImage(forProposedRect:nil,context:nil,hints:nil)
    }
    let w = image?.width ?? edge, h = image?.height ?? edge
    let scale = min(1,Double(edge)/Double(max(w,h)))
    let width = max(1,Int(Double(w)*scale)), height = max(1,Int(Double(h)*scale))
    var pixels = Data(count:width*height*4)
    let success = pixels.withUnsafeMutableBytes { (ptr:UnsafeMutableRawBufferPointer) -> Bool in
        guard let ctx = CGContext(data:ptr.baseAddress,width:width,height:height,bitsPerComponent:8,bytesPerRow:width*4,
                space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) else {return false}
        let rect = CGRect(x:0,y:0,width:width,height:height)
        if let image {ctx.draw(image,in:rect)}
        if let info {
            let s = min(rect.height,rect.width)
            if image == nil {
                ctx.setFillColor(CGColor(srgbRed:0.98,green:0.76,blue:0.32,alpha:1))
                ctx.addPath(CGPath(roundedRect:rect.insetBy(dx:s*0.13,dy:s*0.04),cornerWidth:s*0.08,cornerHeight:s*0.08,transform:nil))
                ctx.fillPath()
                label("ZIP",ctx,CGRect(x:s*0.21,y:s*0.46,width:s*0.58,height:s*0.28))
                label(info,ctx,CGRect(x:s*0.29,y:s*0.18,width:s*0.42,height:s*0.20))
            } else {
                label("ZIP",ctx,CGRect(x:s*0.025,y:s*0.025,width:s*0.49,height:s*0.24))
            }
        }
        return true
    }
    guard success else {return Data()}
    var reply = [UInt32(width).littleEndian,UInt32(height).littleEndian].withUnsafeBytes {Data($0)}
    reply.append(pixels)
    return reply
}

private final class MovieWindow: NSWindow {
    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown && [49,53].contains(event.keyCode) {
            if !event.isARepeat { performClose(nil) }
            return
        }
        super.sendEvent(event)
    }
}

final class MoviePreview: NSObject, NSWindowDelegate {
    private var window: MovieWindow?
    private var player: AVPlayer?
    private var itemObserver: NSKeyValueObservation?
    private var fallback: Process?
    var returnPID: pid_t?
    private var generation = 0
    func stop() {
        generation += 1
        itemObserver = nil
        player?.pause()
        player?.replaceCurrentItem(with:nil)
        player = nil
        window?.delegate = nil
        window?.close()
        window = nil
        if let p = fallback, p.isRunning { p.terminate() }
        fallback = nil
    }
    private func restore() {
        if let returnPID { NSRunningApplication(processIdentifier:returnPID)?.activate(options:[]) }
    }
    func windowWillClose(_ notification: Notification) {
        window = nil
        stop()
        restore()
    }
    func play(_ url:URL) {
        stop()
        let token = generation
        guard ["mp4","mov","m4v","3gp"].contains(url.pathExtension.lowercased()) || tool("ffplay") == nil else {
            playOther(url)
            return
        }
        let frame = NSScreen.main?.visibleFrame ?? NSRect(x:0,y:0,width:1100,height:700)
        let width = min(900,frame.width*0.78)
        let w = MovieWindow(contentRect:NSRect(x:0,y:0,width:width,height:min(frame.height*0.8,width*0.625)),
                     styleMask:[.titled,.closable,.resizable],backing:.buffered,defer:false)
        window = w
        w.title = url.lastPathComponent
        w.isReleasedWhenClosed = false
        w.delegate = self
        let view = AVPlayerView()
        view.controlsStyle = .floating
        let item = AVPlayerItem(url:url)
        let av = AVPlayer(playerItem:item)
        player = av
        view.player = av
        w.contentView = view
        w.center()
        NSApp.activate(ignoringOtherApps:true)
        w.makeKeyAndOrderFront(nil)
        itemObserver = item.observe(\.status,options:[.initial,.new]) { [weak self] item,_ in
            DispatchQueue.main.async {
                guard let self, self.generation == token else { return }
                if item.status == .failed {
                    self.stop()
                    self.playOther(url)
                }
            }
        }
        av.play()
        DispatchQueue.main.asyncAfter(deadline:.now()+7) { [weak self] in
            guard let self, self.generation == token, item.status == .unknown || item.presentationSize == .zero else {return}
            self.stop()
            self.playOther(url)
        }
    }
    private func playOther(_ url:URL) {
        guard let exe = tool("ffplay") else { failure(url); return }
        let p = Process()
        p.executableURL = exe
        p.arguments = ["-loglevel","error","-protocol_whitelist","file","-format_whitelist",formats,
            "-window_title","Glint · "+url.lastPathComponent,"-autoexit","-i",url.path]
        p.standardInput = FileHandle.nullDevice
        p.standardOutput = FileHandle.nullDevice
        let errors = Pipe()
        p.standardError = errors
        let token = generation
        fallback = p
        do {try p.run()} catch {fallback = nil; failure(url); return}
        DispatchQueue.global(qos:.userInitiated).async { [weak self] in
            // ffplay can return 0 after demuxer errors. Drain stderr without retaining media paths.
            var reported = false
            while true {
                let bytes = errors.fileHandleForReading.availableData
                if bytes.isEmpty {break}
                if bytes.count > 8 {reported = true}
            }
            p.waitUntilExit()
            let failed = reported || p.terminationStatus != 0
            DispatchQueue.main.async { [weak self] in
                guard let self, self.generation == token else {return}
                self.fallback = nil
                if failed {self.failure(url)}
                else {self.restore()}
            }
        }
    }
    private func failure(_ url:URL) {
        let alert = NSAlert()
        alert.messageText = "Không thể phát " + url.lastPathComponent
        alert.informativeText = tool("ffplay") == nil ? "Định dạng này cần ffplay trong FFmpeg cho macOS." : "Tệp có thể bị hỏng hoặc định dạng chưa được hỗ trợ."
        NSApp.activate(ignoringOtherApps:true)
        alert.runModal()
        restore()
    }
}

private struct Request: Decodable {
    let kind:String
    let path:String
    let size:Int
}

final class MediaService {
    let root:URL
    private let inbox:URL
    private let jobs = OperationQueue()
    private let reader = DispatchQueue(label:"glint.media.inbox",qos:.userInitiated)
    private var source:DispatchSourceFileSystemObject?
    private var retry:DispatchSourceTimer?
    let preview = MoviePreview()
    init() throws {
        root = fm.temporaryDirectory.appendingPathComponent("Glint-"+UUID().uuidString,isDirectory:true)
        inbox = root.appendingPathComponent("in",isDirectory:true)
        jobs.maxConcurrentOperationCount = 4
        jobs.qualityOfService = .userInitiated
        try fm.createDirectory(at:root,withIntermediateDirectories:false,attributes:[.posixPermissions:0o700])
        try fm.createDirectory(at:inbox,withIntermediateDirectories:false)
        let fd = open(inbox.path,O_EVTONLY)
        guard fd >= 0 else { throw Issue("Không theo dõi được thư mục xem trước.") }
        let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor:fd,eventMask:.write,queue:reader)
        self.source = source
        source.setEventHandler { [weak self] in self?.drain() }
        source.setCancelHandler {close(fd)}
        source.resume()
        // Coalesced directory notifications can race an atomic rename, particularly under Wine.
        let timer = DispatchSource.makeTimerSource(queue:reader)
        timer.schedule(deadline:.now()+0.25,repeating:0.25,leeway:.milliseconds(40))
        timer.setEventHandler { [weak self] in self?.drain() }
        retry = timer
        timer.resume()
    }
    func attach(_ p:Process) {
        var env = ProcessInfo.processInfo.environment
        env["GLINT_MAC_MEDIA"] = "Z:"+root.path.replacingOccurrences(of:"/",with:"\\")
        p.environment = env
    }
    func stop() {
        source?.cancel()
        retry?.cancel()
        jobs.cancelAllOperations()
        preview.stop()
        try? fm.removeItem(at:root)
    }
    private func resolve(_ path:String) -> URL? {
        let raw = path.hasPrefix("\\\\?\\") ? String(path.dropFirst(4)) : path
        if let u = try? local(raw) {return u}
        let parts = raw.replacingOccurrences(of:"\\",with:"/").split(separator:"/")
        guard let first = parts.first, first.count == 2, first.last == ":", !parts.contains("..") else {return nil}
        let drive = work.appendingPathComponent("glint-prefix/dosdevices/"+first.lowercased())
        guard (try? fm.destinationOfSymbolicLink(atPath:drive.path)) != nil else {return nil}
        return drive.resolvingSymlinksInPath().appendingPathComponent(parts.dropFirst().joined(separator:"/"))
    }
    // Wine may still be completing its Win32 rename when Darwin reports the new name.
    // Process each ID once and leave the input in place until that handle has settled.
    private var consumed = Set<String>()
    private static func publish(_ bytes:Data, _ url:URL) {
        let stage = url.appendingPathExtension("writing")
        do {
            try bytes.write(to:stage)
            if rename(stage.path,url.path) != 0 { try? fm.removeItem(at:stage) }
        } catch { try? fm.removeItem(at:stage) }
    }
    private func drain() {
        guard let files = try? fm.contentsOfDirectory(atPath:inbox.path) else {return}
        for id in files where id.range(of:"^[0-9]+-[0-9]+$",options:.regularExpression) != nil {
            let file = inbox.appendingPathComponent(id)
            guard !consumed.contains(id) else {continue}
            guard let data = try? Data(contentsOf:file),data.count <= 262144,
                  let req = try? JSONDecoder().decode(Request.self,from:data) else {continue}
            consumed.insert(id)
            reader.asyncAfter(deadline:.now()+1) { [weak self] in
                try? fm.removeItem(at:file)
                self?.consumed.remove(id)
            }
            let reply = root.appendingPathComponent(id)
            guard let url = resolve(req.path) else {Self.publish(Data(),reply);continue}
            if req.kind == "preview" && movies.contains(url.pathExtension.lowercased()) {
                DispatchQueue.main.async { [weak self] in self?.preview.play(url) }
            } else if req.kind == "thumb", (16...1024).contains(req.size) {
                jobs.addOperation {
                    autoreleasepool {
                        let regular = (try? url.resourceValues(forKeys:[.isRegularFileKey]).isRegularFile) == true
                        let blob = regular ? thumbnail(url,edge:req.size) : Data()
                        Self.publish(blob,reply)
                    }
                }
            }
        }
    }
}

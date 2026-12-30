import Cocoa

/// The Wine view is not an AppKit drag source. Lend it a nonactivating host
/// just for the duration of the gesture. Never touch the general pasteboard.
final class MacDrag: NSView, NSDraggingSource {
    private var panel: NSPanel?
    private var completion: (([Int]?)->Void)?
    private var drop: [Int]?
    private var sourceWindow: CGWindowID?
    private var tracking: Timer?
    private var lastPoint: NSPoint?
    private var release: NSPoint?
    weak var owner: Process?

    static var down: Bool {
        CGEventSource.buttonState(.combinedSessionState, button:.left)
    }

    private func workspaceFrame() -> NSRect? {
        guard let owner, owner.isRunning, let screen = NSScreen.screens.first,
              let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly,.excludeDesktopElements],0)
                as? [[String:Any]] else { return nil }
        for w in windows where w[kCGWindowOwnerPID as String] as? pid_t == owner.processIdentifier &&
                                 w[kCGWindowLayer as String] as? Int == 0 {
            guard let bounds = w[kCGWindowBounds as String] as? [String:Double],
                  let x = bounds["X"], let y = bounds["Y"], let width = bounds["Width"],
                  let height = bounds["Height"], width > 150, height > 100,
                  let id = w[kCGWindowNumber as String] as? CGWindowID else { continue }
            sourceWindow = id
            return NSRect(x:x,y:screen.frame.maxY-y-height,width:width,height:height)
        }
        return nil
    }

    func start(_ urls: [URL], main: Bool, complete: @escaping ([Int]?)->Void) {
        guard completion == nil, !urls.isEmpty, Self.down else {complete(nil); return}
        let cursor = NSEvent.mouseLocation
        let workspace = main ? workspaceFrame() : nil
        let rect = workspace ?? NSRect(x:cursor.x-16,y:cursor.y-16,width:32,height:32)
        let host = NSPanel(contentRect:rect,styleMask:[.borderless,.nonactivatingPanel],
                           backing:.buffered,defer:false)
        host.level = .normal
        host.hasShadow = false
        host.isOpaque = false
        host.hidesOnDeactivate = false
        host.backgroundColor = NSColor.black.withAlphaComponent(0.005)
        host.ignoresMouseEvents = workspace == nil
        host.collectionBehavior = [.fullScreenAuxiliary,.transient]
        host.contentView = self
        if workspace != nil {registerForDraggedTypes([.fileURL])}
        if let sourceWindow {
            host.order(.above,relativeTo:Int(sourceWindow))
        } else {
            host.orderFrontRegardless()
        }
        panel = host
        completion = complete
        let point = host.convertPoint(fromScreen:NSEvent.mouseLocation)
        let icon = NSWorkspace.shared.icon(forFile:urls[0].path)
        let items = urls.map { url -> NSDraggingItem in
            let item = NSDraggingItem(pasteboardWriter:url as NSURL)
            item.setDraggingFrame(NSRect(x:point.x-16,y:point.y-16,width:32,height:32),contents:icon)
            return item
        }
        guard Self.down, let event = NSEvent.mouseEvent(with:.leftMouseDragged,location:point,
            modifierFlags:NSEvent.modifierFlags,timestamp:ProcessInfo.processInfo.systemUptime,
            windowNumber:host.windowNumber,context:nil,eventNumber:0,clickCount:1,pressure:1)
        else {finish(); return}
        // The mouse-down belongs to Wine. Feed only the private AppKit drag
        // loop while Wine continues to receive the original hardware events.
        let timer = Timer(timeInterval:1.0/30,repeats:true) { [weak self] _ in self?.tick() }
        tracking = timer
        RunLoop.main.add(timer,forMode:.common)
        let session = beginDraggingSession(with:items,event:event,source:self)
        session.animatesToStartingPositionsOnCancelOrFail = false
        session.draggingFormation = .pile
    }

    func draggingSession(_ session:NSDraggingSession, sourceOperationMaskFor context:NSDraggingContext) -> NSDragOperation {
        .copy
    }
    func draggingSession(_ session:NSDraggingSession, endedAt screenPoint:NSPoint, operation:NSDragOperation) {
        if !operation.contains(.copy) {drop = nil}
        finish()
    }

    private func tick() {
        guard let panel else {return}
        let point = release ?? panel.convertPoint(fromScreen:NSEvent.mouseLocation)
        let held = release == nil && Self.down
        // A quick release can cross the destination boundary between two timer
        // ticks. Deliver that last position before the button-up, then pin it.
        if !held {release = point}
        let move = held || point != lastPoint
        lastPoint = point
        // AppKit can be busy negotiating a drop. Coalesce queued positions in
        // this launcher so an earlier event cannot move the drop backwards.
        NSApp.discardEvents(matching:.leftMouseDragged,before:nil)
        let now = ProcessInfo.processInfo.systemUptime
        if CGEventSource.keyState(.combinedSessionState,key:53),
           let escape = NSEvent.keyEvent(with:.keyDown,location:point,modifierFlags:[],timestamp:now,
                windowNumber:panel.windowNumber,context:nil,characters:"\u{1b}",
                charactersIgnoringModifiers:"\u{1b}",isARepeat:false,keyCode:53) {
            tracking?.invalidate()
            NSApp.postEvent(escape,atStart:true)
        } else if let mouse = NSEvent.mouseEvent(with:move ? .leftMouseDragged : .leftMouseUp,
            location:point,modifierFlags:NSEvent.modifierFlags,timestamp:now,
            windowNumber:panel.windowNumber,context:nil,eventNumber:0,clickCount:1,pressure:move ? 1 : 0) {
            NSApp.postEvent(mouse,atStart:true)
        }
        if !move {tracking?.invalidate()}
    }

    private func finish() {
        tracking?.invalidate()
        tracking = nil
        release = nil
        lastPoint = nil
        let callback = completion, result = drop
        completion = nil
        drop = nil
        sourceWindow = nil
        unregisterDraggedTypes()
        panel?.orderOut(nil)
        panel?.contentView = nil
        panel = nil
        callback?(result)
    }

    private func accepts(_ sender: NSDraggingInfo) -> Bool {
        guard sender.draggingSource as? MacDrag === self, let sourceWindow, let panel else {return false}
        let point = panel.convertPoint(toScreen:sender.draggingLocation)
        // Wine may order itself to the front on the physical mouse-up, just
        // before AppKit delivers performDragOperation to this view.
        let top = NSWindow.windowNumber(at:point,belowWindowWithWindowNumber:0)
        return top == Int(sourceWindow) ||
            NSWindow.windowNumber(at:point,belowWindowWithWindowNumber:panel.windowNumber) == Int(sourceWindow)
    }
    override func draggingEntered(_ sender:NSDraggingInfo) -> NSDragOperation {accepts(sender) ? .copy : []}
    override func draggingUpdated(_ sender:NSDraggingInfo) -> NSDragOperation {draggingEntered(sender)}
    override func performDragOperation(_ sender:NSDraggingInfo) -> Bool {
        guard accepts(sender) else {return false}
        let p = convert(sender.draggingLocation,from:nil)
        drop = [Int(p.x),Int(bounds.height-p.y)]
        return true
    }
}

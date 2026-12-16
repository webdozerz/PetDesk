import AppKit

/// Transparent, borderless panel that floats above other windows on every Space.
/// Clicks on fully transparent pixels fall through to the windows below.
final class PetWindow: NSPanel {
    init(contentSize: CGSize) {
        super.init(contentRect: CGRect(origin: .zero, size: contentSize),
                   styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        acceptsMouseMovedEvents = true
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

final class PetView: NSView, NSDraggingSource {
    var pet: Pet {
        didSet {
            brain.catHabits = pet.catHabits
            needsDisplay = true
        }
    }
    let brain: PetBrain
    var contextMenu: NSMenu?
    /// Files the pet holds; dropping files on the pet adds them, dragging the held file out hands them over.
    var shelf: FileShelf?
    /// A click on the meeting sign (opens the call link).
    var onSignClick: (() -> Void)?
    /// A click on today's gift.
    var onGiftClick: (() -> Void)?
    private var giftPressed = false
    private var shelfPressed = false
    private var signPressed = false
    private var dragging: [URL] = []

    private var timer: Timer?
    private var frame_ = 0
    private var lastMouse: CGPoint?
    private var dragStarted = false
    private var pose = Pose()

    init(pet: Pet, brain: PetBrain) {
        self.pet = pet
        self.brain = brain
        brain.catHabits = pet.catHabits
        super.init(frame: CGRect(origin: .zero, size: PetRenderer.stage))
        wantsLayer = true
        let timer = Timer(timeInterval: 1.0 / 30, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        registerForDraggedTypes([.fileURL])
    }

    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    private func tick() {
        guard let window, window.isVisible else { return }
        frame_ += 1
        // 30 fps while something moves, 15 fps idle, 10 fps asleep.
        let step = brain.isAnimating ? 1 : (pose.sleep > 0.9 ? 3 : 2)
        guard frame_ % step == 0 else { return }

        let scale = self.scale
        let head = CGPoint(x: window.frame.minX + (PetRenderer.margin.side + 80) * scale,
                           y: window.frame.maxY - (PetRenderer.margin.top + PetRenderer.headroom + 60) * scale)
        let mouse = NSEvent.mouseLocation
        let anyInput = CGEventType(rawValue: ~0) ?? .null
        let idle = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: anyInput)
        pose = brain.pose(pointer: CGPoint(x: mouse.x - head.x, y: mouse.y - head.y), systemIdle: idle)
        needsDisplay = true
    }

    private var scale: CGFloat { bounds.width / PetRenderer.stage.width }

    override var wantsUpdateLayer: Bool { true }

    /// Every frame is a new image that carries its own color space. The view's reusable backing buffers can keep
    /// the color space of a display that went away during sleep, and the pet then flickers between two shades.
    override func updateLayer() {
        guard let layer, let image = renderFrame() else { return }
        layer.contents = image
    }

    private func renderFrame() -> CGImage? {
        let pixels = convertToBacking(bounds).size
        // The screen's own space saves a conversion of every frame; sRGB while there is no screen.
        let screenSpace = window?.screen?.colorSpace?.cgColorSpace
        guard bounds.width > 0, bounds.height > 0,
              let space = screenSpace?.model == .rgb ? screenSpace : CGColorSpace(name: CGColorSpace.sRGB),
              let cg = CGContext(data: nil, width: Int(pixels.width.rounded(.up)), height: Int(pixels.height.rounded(.up)),
                                 bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                 bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
        else { return nil }
        // Top-left origin, in pet canvas units.
        cg.translateBy(x: 0, y: CGFloat(cg.height))
        cg.scaleBy(x: CGFloat(cg.width) / PetRenderer.stage.width, y: -CGFloat(cg.height) / PetRenderer.stage.height)
        cg.translateBy(x: PetRenderer.margin.side, y: PetRenderer.margin.top)
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = NSGraphicsContext(cgContext: cg, flipped: true)
        PetRenderer.drawScene(pet, pose: pose)
        return cg.makeImage()
    }

    /// The pet itself, without the effect margins (window coordinates, y up).
    private func isOverPet(_ p: CGPoint) -> Bool {
        let s = scale
        return p.x >= PetRenderer.margin.side * s && p.x <= (PetRenderer.margin.side + PetRenderer.canvas.width) * s
            && p.y >= 0 && p.y <= PetRenderer.canvas.height * s
    }

    // MARK: - Mouse: drag to move, rub to pet, right-click for the menu

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero,
                                       options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                       owner: self))
    }

    override func mouseMoved(with event: NSEvent) {
        let p = event.locationInWindow
        guard isOverPet(p) else { lastMouse = nil; return }
        if let last = lastMouse { brain.stroked(by: hypot(p.x - last.x, p.y - last.y)) }
        lastMouse = p
    }

    override func mouseExited(with event: NSEvent) { lastMouse = nil }

    override func mouseDown(with event: NSEvent) {
        dragStarted = false
        signPressed = isOverSign(event)
        giftPressed = !signPressed && isOverGift(event)
        shelfPressed = !signPressed && !giftPressed && isOverShelf(event)
    }

    override func mouseUp(with event: NSEvent) {
        guard !dragStarted else { return }
        if signPressed {
            onSignClick?()
        } else if giftPressed {
            onGiftClick?()
        } else if shelfPressed, let shelf, !shelf.isEmpty {
            // A click on the held file shows it in Finder.
            NSWorkspace.shared.activateFileViewerSelecting(shelf.items)
        } else if isOverPet(event.locationInWindow) {
            brain.booped()
        }
    }

    override func mouseDragged(with event: NSEvent) {
        guard !dragStarted else { return }
        dragStarted = true
        if shelfPressed, let shelf, !shelf.isEmpty {
            dragOutShelf(shelf, event: event)
        } else {
            window?.performDrag(with: event)
        }
    }

    private func isOverGift(_ event: NSEvent) -> Bool {
        guard pose.gift, pose.sign == nil else { return false }
        let r = EffectsRenderer.giftRect(pose)
        let s = scale
        let frame = CGRect(x: (r.minX + PetRenderer.margin.side) * s, y: (r.minY + PetRenderer.margin.top) * s,
                           width: r.width * s, height: r.height * s)
        return frame.insetBy(dx: -4, dy: -4).contains(convert(event.locationInWindow, from: nil))
    }

    private func isOverSign(_ event: NSEvent) -> Bool {
        guard pose.sign != nil else { return false }
        let r = EffectsRenderer.signRect(pose)
        let s = scale
        let frame = CGRect(x: (r.minX + PetRenderer.margin.side) * s, y: (r.minY + PetRenderer.margin.top) * s,
                           width: r.width * s, height: r.height * s)
        return frame.contains(convert(event.locationInWindow, from: nil))
    }

    // MARK: - File shelf

    /// The held file's frame in view coordinates (flipped, like the view).
    private var shelfFrame: CGRect {
        let r = EffectsRenderer.shelfRect(pose)
        let s = scale
        return CGRect(x: (r.minX + PetRenderer.margin.side) * s, y: (r.minY + PetRenderer.margin.top) * s,
                      width: r.width * s, height: r.height * s)
    }

    private func isOverShelf(_ event: NSEvent) -> Bool {
        guard let shelf, !shelf.isEmpty else { return false }
        return shelfFrame.insetBy(dx: -4, dy: -4).contains(convert(event.locationInWindow, from: nil))
    }

    private func dragOutShelf(_ shelf: FileShelf, event: NSEvent) {
        dragging = shelf.items
        let frame = shelfFrame
        let items = dragging.enumerated().map { i, url -> NSDraggingItem in
            let item = NSDraggingItem(pasteboardWriter: url as NSURL)
            let offset = CGFloat(min(i, 4)) * 3
            item.setDraggingFrame(frame.offsetBy(dx: offset, dy: offset), contents: NSWorkspace.shared.icon(forFile: url.path))
            return item
        }
        beginDraggingSession(with: items, event: event, source: self)
    }

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        // Copy, never move: the files stay where they are, the pet only hands over a copy.
        context == .outsideApplication ? [.copy, .generic] : []
    }

    func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
        defer { dragging = [] }
        guard !operation.isEmpty, let shelf else { return }
        shelf.remove(dragging)
        brain.shelfGaveAway()
    }

    private func fileURLs(_ info: NSDraggingInfo) -> [URL] {
        info.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        guard shelf != nil, sender.draggingSource as? PetView !== self, !fileURLs(sender).isEmpty else { return [] }
        brain.shelfHover = true
        return .copy
    }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        brain.shelfHover ? .copy : []
    }

    override func draggingExited(_ sender: NSDraggingInfo?) { brain.shelfHover = false }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        brain.shelfHover = false
        let urls = fileURLs(sender)
        guard let shelf, !urls.isEmpty else { return false }
        shelf.add(urls)
        brain.shelfReceived(urls.count)
        return true
    }

    override func concludeDragOperation(_ sender: NSDraggingInfo?) { brain.shelfHover = false }

    override func rightMouseDown(with event: NSEvent) {
        if let contextMenu { NSMenu.popUpContextMenu(contextMenu, with: event, for: self) }
    }
}

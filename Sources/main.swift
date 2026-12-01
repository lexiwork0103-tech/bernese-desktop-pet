import AppKit
import CoreGraphics

final class PetView: NSView {
    var image: NSImage?
    var facesLeft = true
    var bounce: CGFloat = 0
    var perched = false
    var onPress: (() -> Void)?
    var onDrag: (() -> Void)?
    var onRelease: ((Int) -> Void)?

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { onPress?() }
    override func mouseDragged(with event: NSEvent) { onDrag?() }
    override func mouseUp(with event: NSEvent) { onRelease?(event.clickCount) }

    override func draw(_ dirtyRect: NSRect) {
        guard let image else { return }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current?.imageInterpolation = .high
        if !facesLeft {
            let mirror = NSAffineTransform()
            mirror.translateX(by: bounds.width, yBy: 0)
            mirror.scaleX(by: -1, yBy: 1)
            mirror.concat()
        }
        let rect = perched
            ? NSRect(x: 0, y: 0, width: bounds.width, height: bounds.width * 2 / 3)
            : bounds.insetBy(dx: 2, dy: 3).offsetBy(dx: 0, dy: bounce)
        image.draw(in: rect)
        NSGraphicsContext.restoreGraphicsState()
    }
}

final class DesktopPet: NSObject, NSApplicationDelegate {
    enum Motion: String, CaseIterable {
        case idle, walk, greet
    }

    private let size: CGFloat = 152
    private lazy var pet = PetView(frame: NSRect(x: 0, y: 0, width: size, height: size))
    private var panel: NSPanel!
    private var status: NSStatusItem!
    private var timer: Timer?
    private var frames: [Motion: [NSImage]] = [:]
    private var paused = false
    private var hidden = false
    private var motion: Motion = .idle
    private var phase = 0.0
    private var timeLeft = 0.8
    private var lastUpdate = ProcessInfo.processInfo.systemUptime
    private var direction: CGFloat = -1
    private var isWalking = false
    private var greeted = false
    private var greetingTime = 0.0
    private var followDistance: CGFloat = 0
    private enum Interaction: String, CaseIterable {
        case jump, eat, perch
    }

    private var chewFrames: [NSImage] = []
    private var interactionImages: [Interaction: NSImage] = [:]
    private var interaction: (kind: Interaction, started: Double)?
    private var perchedWindow: (number: Int, relativeX: CGFloat)?
    private var nextWindowCheck = 0.0
    private var press: (mouse: NSPoint, origin: NSPoint)?
    private var moved = false
    private var settleUntil = 0.0

    func applicationDidFinishLaunching(_ notification: Notification) {
        for mode in Motion.allCases {
            frames[mode] = (0..<12).compactMap { index in
                Bundle.main.url(forResource: "\(mode.rawValue)-\(index)", withExtension: "png")
                    .flatMap { NSImage(contentsOf: $0) }
            }
        }
        for pose in Interaction.allCases {
            interactionImages[pose] = Bundle.main.url(forResource: pose.rawValue, withExtension: "png")
                .flatMap { NSImage(contentsOf: $0) }
        }
        chewFrames = (0..<8).compactMap { index in
            Bundle.main.url(forResource: "chew-\(index)", withExtension: "png")
                .flatMap { NSImage(contentsOf: $0) }
        }
        guard frames.values.allSatisfy({ $0.count == 12 }), chewFrames.count == 8,
              interactionImages.count == Interaction.allCases.count else {
            let alert = NSAlert()
            alert.messageText = "找不到完整的小狗动画"
            alert.informativeText = "请重新解压或构建应用。"
            alert.runModal()
            NSApp.terminate(nil)
            return
        }

        panel = NSPanel(contentRect: pet.frame, styleMask: [.borderless, .nonactivatingPanel],
                        backing: .buffered, defer: false)
        pet.onPress = { [weak self] in self?.startDrag() }
        pet.onDrag = { [weak self] in self?.dragPet() }
        pet.onRelease = { [weak self] count in self?.finishDrag(clickCount: count) }
        panel.contentView = pet
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        configureMenu()
        resetPosition()
        render(.idle, delta: 0)
        panel.orderFrontRegardless()

        NotificationCenter.default.addObserver(self, selector: #selector(screenChanged(_:)),
                                               name: NSApplication.didChangeScreenParametersNotification,
                                               object: nil)
        let animationTimer = Timer(timeInterval: 1.0 / 30.0, target: self,
                                   selector: #selector(tick(_:)), userInfo: nil, repeats: true)
        RunLoop.main.add(animationTimer, forMode: .common)
        timer = animationTimer
    }

    private func configureMenu() {
        status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        status.button?.image = NSImage(systemSymbolName: "pawprint.fill", accessibilityDescription: "桌面伯恩山")
        let menu = NSMenu()
        for (title, action, key) in [
            ("暂停散步", #selector(togglePause(_:)), "p"),
            ("喂狗粮", #selector(feed(_:)), "f"),
            ("隐藏小狗", #selector(toggleVisibility(_:)), "h"),
            ("回到屏幕右下角", #selector(resetFromMenu(_:)), ""),
            ("退出桌面伯恩山", #selector(quit(_:)), "q")
        ] {
            let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
            item.target = self
            menu.addItem(item)
        }
        status.menu = menu
    }

    @objc private func togglePause(_ item: NSMenuItem) {
        paused.toggle()
        item.title = paused ? "继续散步" : "暂停散步"
    }

    @objc private func toggleVisibility(_ item: NSMenuItem) {
        hidden.toggle()
        press = nil
        item.title = hidden ? "显示小狗" : "隐藏小狗"
        if hidden {
            panel.orderOut(nil)
        } else {
            panel.orderFrontRegardless()
        }
    }

    @objc private func feed(_ sender: Any?) {
        if hidden, let item = status.menu?.items.first(where: { $0.action == #selector(toggleVisibility(_:)) }) {
            toggleVisibility(item)
        }
        begin(.eat)
    }

    private func begin(_ kind: Interaction) {
        guard !hidden else { return }
        if pet.perched, let screen = visibleFrame {
            let origin = panel.frame.origin
            panel.setFrameOrigin(NSPoint(x: origin.x,
                y: min(max(origin.y, screen.minY), max(screen.minY, screen.maxY - size))))
        }
        perchedWindow = nil
        pet.perched = false
        pet.facesLeft = true
        isWalking = false
        greeted = false
        timeLeft = 1
        let now = ProcessInfo.processInfo.systemUptime
        interaction = (kind, now)
        renderInteraction(at: now)
    }

    @discardableResult
    private func renderInteraction(at now: Double) -> Bool {
        guard let action = interaction else { return false }
        let jumping = action.kind == .jump
        let duration = jumping ? 0.68 : 2.4
        let progress = min(1, max(0, (now - action.started) / duration))
        if progress >= 1 {
            interaction = nil
            settleUntil = now + 0.85
            render(jumping ? .idle : .greet, delta: 0)
            return false
        }
        if jumping {
            pet.image = interactionImages[.jump]
            pet.bounce = CGFloat(4 * progress * (1 - progress) * 18)
        } else {
            let chewPhase = (progress * 5).truncatingRemainder(dividingBy: 1)
            pet.image = chewFrames[min(7, Int(chewPhase * 8))]
            pet.bounce = 0
        }
        pet.needsDisplay = true
        return true
    }

    @objc private func resetFromMenu(_ sender: Any?) { resetPosition() }
    @objc private func screenChanged(_ notification: Notification) { resetPosition() }
    @objc private func quit(_ sender: Any?) { NSApp.terminate(nil) }

    private var visibleFrame: NSRect? {
        (panel.screen ?? NSScreen.main ?? NSScreen.screens.first)?.visibleFrame
    }

    private func resetPosition() {
        guard let screen = visibleFrame else { return }
        let x = max(screen.minX, screen.maxX - size - 22)
        panel.setFrameOrigin(NSPoint(x: x, y: screen.minY - 7))
        perchedWindow = nil
        pet.perched = false
        settleUntil = 0
        interaction = nil
        press = nil
        direction = -1
        pet.facesLeft = true
        isWalking = false
        timeLeft = 0.8
        greeted = false
    }

    @objc private func tick(_ sender: Timer) {
        let now = ProcessInfo.processInfo.systemUptime
        let dt = min(now - lastUpdate, 0.07)
        lastUpdate = now
        guard !hidden, let screen = visibleFrame else { return }
        let frame = panel.frame
        let mouse = NSEvent.mouseLocation
        let offsetX = mouse.x - frame.midX
        panel.ignoresMouseEvents = press == nil && !interactiveArea.contains(mouse)
        if press != nil || renderInteraction(at: now) { return }
        if let target = perchedWindow {
            if now >= nextWindowCheck {
                nextWindowCheck = now + 0.12
                if let window = desktopWindows().first(where: { $0.number == target.number }),
                   placeOnWindow(window.rect, relativeX: target.relativeX) {
                    return
                }
                perchedWindow = nil
                pet.perched = false
                settleUntil = now + 3
            } else {
                return
            }
        }
        if now < settleUntil {
            render(motion == .greet ? .greet : .idle, delta: dt)
            return
        }
        let distance = hypot(offsetX, mouse.y - frame.midY)
        // Hysteresis keeps the greeting stable when the pointer skirts its edge.
        let near = distance < (greeted ? 142 : 119)
        if near {
            if !greeted {
                greetingTime = 0
                followDistance = 21
            }
            greeted = true
            greetingTime += dt
            if !paused && greetingTime > 0.48 && abs(offsetX) > 64 && followDistance > 0 {
                pet.facesLeft = offsetX < 0
                let step = min(CGFloat(dt) * 42, followDistance)
                followDistance -= step
                let distanceMoved = move(by: offsetX < 0 ? -step : step, within: screen)
                render(distanceMoved > 0 ? .walk : .greet, delta: dt, distance: distanceMoved)
            } else {
                render(.greet, delta: dt)
            }
            return
        }

        if greeted {
            greeted = false
            isWalking = false
            timeLeft = 0.75
        }
        if paused {
            render(.idle, delta: dt)
            return
        }

        timeLeft -= dt
        if timeLeft <= 0 {
            isWalking.toggle()
            timeLeft = isWalking ? Double.random(in: 2.0...4.7) : Double.random(in: 1.0...2.4)
            if isWalking && Double.random(in: 0...1) < 0.22 {
                direction *= -1
            }
        }
        if isWalking {
            let left = screen.minX
            let right = max(left, screen.maxX - size)
            if frame.minX <= left { direction = 1 }
            if frame.minX >= right { direction = -1 }
            pet.facesLeft = direction < 0
            let distanceMoved = move(by: direction * 48 * CGFloat(dt), within: screen)
            render(distanceMoved > 0 ? .walk : .idle, delta: dt, distance: distanceMoved)
        } else {
            render(.idle, delta: dt)
        }
    }

    private func move(by step: CGFloat, within screen: NSRect) -> CGFloat {
        let left = screen.minX
        let right = max(left, screen.maxX - size)
        let origin = panel.frame.origin
        let x = min(max(origin.x + step, left), right)
        panel.setFrameOrigin(NSPoint(x: x, y: origin.y))
        return abs(x - origin.x)
    }

    private var interactiveArea: NSRect {
        let frame = panel.frame
        if pet.perched {
            return NSRect(x: frame.minX + 15, y: frame.minY + 44,
                          width: size - 30, height: 49)
        }
        return NSRect(x: frame.minX + 26, y: frame.minY + 23,
                      width: size - 52, height: size - 49)
    }

    private func startDrag() {
        press = (NSEvent.mouseLocation, panel.frame.origin)
        moved = false
    }

    private func dragPet() {
        guard let press else { return }
        let mouse = NSEvent.mouseLocation
        let dx = mouse.x - press.mouse.x
        let dy = mouse.y - press.mouse.y
        guard moved || hypot(dx, dy) >= 4 else { return }
        moved = true
        interaction = nil
        perchedWindow = nil
        pet.perched = false
        panel.setFrameOrigin(NSPoint(x: press.origin.x + dx, y: press.origin.y + dy))
        render(.idle, delta: 0)
    }

    private func finishDrag(clickCount: Int) {
        guard press != nil else { return }
        press = nil
        guard moved else {
            if clickCount == 2 { begin(.jump) }
            return
        }
        moved = false
        isWalking = false
        timeLeft = 0.8
        greeted = false
        settleUntil = ProcessInfo.processInfo.systemUptime + 3
        let frame = panel.frame
        let supportY = frame.minY + 18
        for window in desktopWindows() {
            let rect = window.rect
            guard rect.width >= size, abs(rect.maxY - supportY) <= 38,
                  frame.midX >= rect.minX, frame.midX <= rect.maxX else { continue }
            let relativeX = (frame.midX - rect.minX) / rect.width
            if placeOnWindow(rect, relativeX: relativeX) {
                perchedWindow = (window.number, relativeX)
                nextWindowCheck = 0
                return
            }
        }
        if let screen = visibleFrame {
            panel.setFrameOrigin(NSPoint(
                x: min(max(frame.minX, screen.minX), max(screen.minX, screen.maxX - size)),
                y: min(max(frame.minY, screen.minY), max(screen.minY, screen.maxY - size))))
        }
    }

    private func placeOnWindow(_ rect: NSRect, relativeX: CGFloat) -> Bool {
        guard let perchImage = interactionImages[.perch], rect.width >= size else { return false }
        let x = min(max(rect.minX + rect.width * relativeX - size / 2, rect.minX), rect.maxX - size)
        let y = rect.maxY - size * 0.292
        let visible = NSScreen.screens.contains {
            $0.visibleFrame.contains(NSPoint(x: x + size / 2, y: y + size * 0.64))
        }
        guard visible else { return false }
        panel.setFrameOrigin(NSPoint(x: x, y: y))
        pet.perched = true
        pet.facesLeft = true
        pet.bounce = 0
        pet.image = perchImage
        pet.needsDisplay = true
        return true
    }

    private func desktopWindows() -> [(number: Int, rect: NSRect)] {
        guard let primary = NSScreen.screens.first,
              let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements],
                                                       kCGNullWindowID) as? [[String: Any]] else { return [] }
        let ownPID = Int(ProcessInfo.processInfo.processIdentifier)
        return windows.compactMap { info in
            guard info[kCGWindowLayer as String] as? Int == 0,
                  let pid = info[kCGWindowOwnerPID as String] as? Int, pid != ownPID,
                  let number = info[kCGWindowNumber as String] as? Int,
                  let bounds = info[kCGWindowBounds as String] as? NSDictionary,
                  let rect = CGRect(dictionaryRepresentation: bounds as CFDictionary),
                  rect.height >= 90 else { return nil }
            return (number, NSRect(x: rect.minX, y: primary.frame.maxY - rect.maxY,
                                   width: rect.width, height: rect.height))
        }
    }

    private func render(_ next: Motion, delta: Double, distance: CGFloat = 0) {
        if motion != next {
            motion = next
            phase = 0
        }
        let increment: Double
        switch motion {
        case .idle: increment = delta * 0.6
        case .walk: increment = Double(distance) / 22
        case .greet: increment = delta * 1.8
        }
        phase = (phase + increment).truncatingRemainder(dividingBy: 1)
        if motion != .walk { pet.facesLeft = true }
        pet.image = frames[motion]?[Int(phase * 12)]
        pet.bounce = motion == .walk ? CGFloat(abs(sin(phase * 2 * .pi)) * 2) : 0
        pet.needsDisplay = true
    }

    func applicationWillTerminate(_ notification: Notification) {
        timer?.invalidate()
        NotificationCenter.default.removeObserver(self)
    }
}

let app = NSApplication.shared
let delegate = DesktopPet()
app.setActivationPolicy(.accessory)
app.delegate = delegate
app.run()

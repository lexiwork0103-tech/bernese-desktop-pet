import AppKit
import CoreGraphics

final class PetView: NSView {
    var image: NSImage?
    var facesLeft = true
    var gaze = NSPoint.zero
    var eyes: [NSPoint] = []
    var tail: NSImage?
    var hat: NSImage?
    var eatingHat: NSImage?
    var usesEatingHat = false
    var hatAngle: CGFloat = 0
    var tailPivot = CGPoint.zero
    var tailAngle: CGFloat = 0
    var hatBakedIn = false
    var festive = false
    var headTop = CGPoint(x: 0.46, y: 0.16)
    var headWidth: CGFloat = 0.40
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
            : bounds.insetBy(dx: 2, dy: 3)
        if let tail, let context = NSGraphicsContext.current?.cgContext {
            let pivot = CGPoint(x: rect.minX + tailPivot.x * rect.width,
                                y: rect.maxY - tailPivot.y * rect.height)
            context.saveGState()
            context.translateBy(x: pivot.x, y: pivot.y)
            context.rotate(by: tailAngle)
            context.translateBy(x: -pivot.x, y: -pivot.y)
            tail.draw(in: rect)
            context.restoreGState()
        }
        image.draw(in: rect)
        if let context = NSGraphicsContext.current?.cgContext {
            for eye in eyes {
                drawPupil(at: eye, in: rect, context: context)
            }
        }
        if festive && !hatBakedIn {
            drawHat(in: rect)
        }
        NSGraphicsContext.restoreGraphicsState()
    }

    private func drawPupil(at eye: CGPoint, in rect: CGRect, context: CGContext) {
        let center = CGPoint(x: rect.minX + eye.x * rect.width,
                             y: rect.maxY - eye.y * rect.height)
        let aperture = CGRect(x: center.x - 3.2, y: center.y - 3.7, width: 6.4, height: 7.4)
        context.saveGState()
        context.addEllipse(in: aperture)
        context.clip()
        NSColor(calibratedRed: 0.92, green: 0.83, blue: 0.74, alpha: 1).setFill()
        context.fill(aperture)
        let dx = gaze.x * (facesLeft ? 1 : -1)
        let iris = aperture.insetBy(dx: 0.55, dy: 0.45).offsetBy(dx: dx * 1.75, dy: gaze.y * 1.65)
        NSColor(calibratedRed: 0.27, green: 0.15, blue: 0.09, alpha: 1).setFill()
        context.fillEllipse(in: iris)
        NSColor(calibratedRed: 0.13, green: 0.075, blue: 0.055, alpha: 1).setFill()
        context.fillEllipse(in: iris.insetBy(dx: 1.1, dy: 0.95))
        NSColor.white.setFill()
        context.fillEllipse(in: CGRect(x: iris.midX - 1.3, y: iris.midY + 0.7, width: 1.35, height: 1.35))
        context.restoreGState()
    }

    private func drawHat(in rect: CGRect) {
        guard let sprite = usesEatingHat ? eatingHat : hat,
              let context = NSGraphicsContext.current?.cgContext else { return }
        let width = rect.width * headWidth
        let height = width * sprite.size.height / sprite.size.width
        // The brim is left of center in the source art because the pom-pom extends right.
        let brimCenter: CGFloat = usesEatingHat ? 0.43 : 0.40
        let anchor = CGPoint(x: rect.minX + headTop.x * rect.width,
                             y: rect.maxY - headTop.y * rect.height)
        context.saveGState()
        context.translateBy(x: anchor.x, y: anchor.y)
        context.rotate(by: hatAngle)
        sprite.draw(in: CGRect(x: -width * brimCenter, y: -height * 0.18,
                               width: width, height: height))
        context.restoreGState()
    }

}

final class DesktopPet: NSObject, NSApplicationDelegate {
    enum Motion: String, CaseIterable {
        case idle, walk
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
    private var lastUpdate = ProcessInfo.processInfo.systemUptime
    private var idleSince = ProcessInfo.processInfo.systemUptime
    private var walkUntil = 0.0
    private var direction: CGFloat = -1
    private var tailPhase = 0.0
    private var tailEnergy = 0.0
    private var feedingSince: Double?
    private var happyUntil = 0.0
    private var wiggleSince: Double?
    private var lastMouse: NSPoint?
    private var swipeOrigin: NSPoint?
    private var swipeDirection = 0
    private var swipeReversals = 0
    private var swipeSince = 0.0
    private var poses: [String: [NSImage]] = [:]
    private var perchedWindow: (number: Int, relativeX: CGFloat)?
    private var nextWindowCheck = 0.0
    private var press: (mouse: NSPoint, origin: NSPoint)?
    private var moved = false
    private var settleUntil = 0.0

    func applicationDidFinishLaunching(_ notification: Notification) {
        for mode in Motion.allCases {
            frames[mode] = loadFrames(mode.rawValue, count: 12)
        }
        let poseCounts = ["chew": 8, "chew-tail": 8, "perch-wag": 8, "lift": 8,
                          "happy": 8, "pendulum-perch": 8, "wiggle": 27, "wiggle-santa": 27]
        for (name, count) in poseCounts { poses[name] = loadFrames(name, count: count) }
        for name in ["idle", "lift", "happy"] {
            if let body = loadImage("pendulum-\(name)-body"),
               let tail = loadImage("pendulum-\(name)-tail") {
                poses["pendulum-" + name] = [body, tail]
            }
        }
        pet.hat = loadImage("santa-hat")
        pet.eatingHat = loadImage("santa-hat-eating")
        pet.festive = UserDefaults.standard.bool(forKey: "christmasOutfit")
        guard pet.hat != nil, pet.eatingHat != nil, frames.values.allSatisfy({ $0.count == 12 }),
              poseCounts.allSatisfy({ poses[$0.key]?.count == $0.value }),
              ["idle", "lift", "happy"].allSatisfy({ poses["pendulum-" + $0]?.count == 2 }) else {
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
        render(.idle, distance: 0)
        panel.orderFrontRegardless()

        NotificationCenter.default.addObserver(self, selector: #selector(screenChanged(_:)),
                                               name: NSApplication.didChangeScreenParametersNotification,
                                               object: nil)
        let animationTimer = Timer(timeInterval: 1.0 / 60.0, target: self,
                                   selector: #selector(tick(_:)), userInfo: nil, repeats: true)
        RunLoop.main.add(animationTimer, forMode: .common)
        timer = animationTimer
    }

    private func loadImage(_ name: String) -> NSImage? {
        Bundle.main.url(forResource: name, withExtension: "png").flatMap { NSImage(contentsOf: $0) }
    }

    private func loadFrames(_ name: String, count: Int) -> [NSImage] {
        (0..<count).compactMap { loadImage("\(name)-\($0)") }
    }

    private func configureMenu() {
        status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        status.button?.image = NSImage(systemSymbolName: "pawprint.fill", accessibilityDescription: "桌面伯恩山")
        let menu = NSMenu()
        for (title, action, key) in [
            ("暂停散步", #selector(togglePause(_:)), "p"),
            ("圣诞帽", #selector(toggleOutfit(_:)), ""),
            ("喂狗粮", #selector(feed(_:)), "f"),
            ("隐藏小狗", #selector(toggleVisibility(_:)), "h"),
            ("回到屏幕右下角", #selector(resetFromMenu(_:)), ""),
            ("退出桌面伯恩山", #selector(quit(_:)), "q")
        ] {
            let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
            item.target = self
            if action == #selector(toggleOutfit(_:)) { item.state = pet.festive ? .on : .off }
            menu.addItem(item)
        }
        status.menu = menu
    }

    @objc private func toggleOutfit(_ item: NSMenuItem) {
        pet.festive.toggle()
        UserDefaults.standard.set(pet.festive, forKey: "christmasOutfit")
        item.state = pet.festive ? .on : .off
        pet.needsDisplay = true
    }

    @objc private func togglePause(_ item: NSMenuItem) {
        paused.toggle()
        stopWalking(at: ProcessInfo.processInfo.systemUptime)
        item.title = paused ? "继续散步" : "暂停散步"
    }

    @objc private func toggleVisibility(_ item: NSMenuItem) {
        hidden.toggle()
        press = nil
        stopWalking(at: ProcessInfo.processInfo.systemUptime)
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
        let now = ProcessInfo.processInfo.systemUptime
        releasePerch()
        wiggleSince = nil
        happyUntil = 0
        feedingSince = now
        stopWalking(at: now)
    }

    private func releasePerch() {
        perchedWindow = nil
        pet.perched = false
    }

    private func stopWalking(at now: Double) {
        walkUntil = 0
        idleSince = now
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
        releasePerch()
        settleUntil = 0
        feedingSince = nil
        wiggleSince = nil
        happyUntil = 0
        press = nil
        stopWalking(at: ProcessInfo.processInfo.systemUptime)
        render(.idle, distance: 0)
    }

    @objc private func tick(_ sender: Timer) {
        let now = ProcessInfo.processInfo.systemUptime
        let dt = min(now - lastUpdate, 0.07)
        lastUpdate = now
        guard !hidden, let screen = visibleFrame else { return }
        if let target = perchedWindow, press == nil, now >= nextWindowCheck {
            nextWindowCheck = now + 0.12
            let window = desktopWindows().first { $0.number == target.number }
            if window.map({ placeOnWindow($0.rect, relativeX: target.relativeX) }) != true {
                releasePerch()
                stopWalking(at: now)
            }
        }

        let frame = panel.frame
        let mouse = NSEvent.mouseLocation
        let local = NSPoint(x: mouse.x - frame.minX, y: mouse.y - frame.minY)
        let offset = NSPoint(x: local.x - size / 2, y: local.y - (pet.perched ? 67 : 98))
        let distance = hypot(offset.x, offset.y)
        let near = distance < 120
        let divisor = max(26, distance)
        let gazeTarget = near ? NSPoint(x: offset.x / divisor, y: offset.y / divisor) : .zero
        let gazeEase = CGFloat(1 - pow(0.58, dt * 30))
        pet.gaze.x += (gazeTarget.x - pet.gaze.x) * gazeEase
        pet.gaze.y += (gazeTarget.y - pet.gaze.y) * gazeEase
        let interacting = near || press != nil || now < happyUntil || wiggleSince != nil
        tailEnergy += ((interacting ? 1 : 0) - tailEnergy) * min(1, dt * 14)
        tailPhase = (tailPhase + dt * (0.57 + 1.85 * tailEnergy)).truncatingRemainder(dividingBy: 1)
        panel.ignoresMouseEvents = press == nil && !interactiveArea.contains(mouse)
        if interacting { stopWalking(at: now) }

        if press != nil {
            if moved { show("lift", frame: tailFrame) }
            else if pet.perched { show("perch-wag", frame: tailFrame) }
            else { render(.idle, distance: 0) }
            return
        }
        if let started = feedingSince, now - started < 2.4 {
            let chewFrame = Int((now - started) * 15) % 8
            show("chew", frame: chewFrame, wagFrame: tailFrame)
            stopWalking(at: now)
            return
        }
        feedingSince = nil
        let previousMouse = lastMouse
        lastMouse = mouse
        if wiggleSince == nil {
            recognizeGestures(local, mouseMoved: previousMouse != mouse, at: now)
        }
        if let started = wiggleSince {
            let elapsed = now - started
            if elapsed < 1.26 {
                let milliseconds = Int(elapsed * 1000) % 630
                let offset = milliseconds % 70
                let frame = (milliseconds / 70) * 3 + (offset < 20 ? 0 : offset < 40 ? 1 : 2)
                show(pet.festive ? "wiggle-santa" : "wiggle", frame: frame)
                return
            }
            wiggleSince = nil
            stopWalking(at: now)
        }
        if now < happyUntil {
            show("happy", frame: tailFrame)
            return
        }
        if pet.perched {
            show("perch-wag", frame: tailFrame)
            return
        }
        if paused || interacting || now < settleUntil {
            render(.idle, distance: 0)
            return
        }

        if walkUntil != 0, now >= walkUntil { stopWalking(at: now) }
        if walkUntil == 0, now - idleSince >= 15 {
            walkUntil = now + Double.random(in: 2.4...4.2)
        }
        guard walkUntil > now else {
            render(.idle, distance: 0)
            return
        }
        if frame.minX <= screen.minX { direction = 1 }
        if frame.maxX >= screen.maxX { direction = -1 }
        let travelled = move(by: direction * 48 * CGFloat(dt), within: screen)
        render(travelled > 0 ? .walk : .idle, distance: travelled, facesLeft: direction < 0)
    }

    private var tailFrame: Int { min(7, Int(tailPhase * 8)) }

    private func recognizeGestures(_ point: NSPoint, mouseMoved: Bool, at now: Double) {
        let dx = point.x - size / 2
        let headY: CGFloat = pet.perched ? 88 : 116
        guard abs(point.y - headY) <= 17, abs(dx) <= 62 else {
            swipeOrigin = nil
            return
        }
        guard let origin = swipeOrigin, now - swipeSince <= 0.82,
              abs(point.y - origin.y) <= 16 else {
            swipeOrigin = point
            swipeSince = now
            swipeReversals = 0
            swipeDirection = 0
            return
        }
        let displacement = point.x - origin.x
        guard mouseMoved, abs(displacement) >= 16 else { return }
        let sign = displacement > 0 ? 1 : -1
        if swipeDirection != 0, sign != swipeDirection { swipeReversals += 1 }
        swipeDirection = sign
        swipeOrigin = point
        if swipeReversals >= 2 {
            releasePerchForGesture()
            happyUntil = now + 1.35
            swipeOrigin = nil
        }
    }

    private func releasePerchForGesture() {
        guard pet.perched else { return }
        releasePerch()
        if let screen = visibleFrame {
            let origin = panel.frame.origin
            panel.setFrameOrigin(NSPoint(x: origin.x,
                y: min(origin.y, max(screen.minY, screen.maxY - size))))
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
        stopWalking(at: ProcessInfo.processInfo.systemUptime)
    }

    private func dragPet() {
        guard let press else { return }
        let mouse = NSEvent.mouseLocation
        let dx = mouse.x - press.mouse.x
        let dy = mouse.y - press.mouse.y
        guard moved || hypot(dx, dy) >= 4 else { return }
        moved = true
        feedingSince = nil
        happyUntil = 0
        wiggleSince = nil
        releasePerch()
        panel.setFrameOrigin(NSPoint(x: press.origin.x + dx, y: press.origin.y + dy))
        show("lift", frame: tailFrame)
    }

    private func finishDrag(clickCount: Int) {
        guard press != nil else { return }
        press = nil
        guard moved else {
            if clickCount == 2 {
                releasePerchForGesture()
                let now = ProcessInfo.processInfo.systemUptime
                wiggleSince = now
                feedingSince = nil
                happyUntil = 0
                swipeOrigin = nil
                stopWalking(at: now)
            }
            return
        }
        moved = false
        let now = ProcessInfo.processInfo.systemUptime
        stopWalking(at: now)
        settleUntil = now + 0.25
        swipeOrigin = nil
        render(.idle, distance: 0)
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
        guard rect.width >= size else { return false }
        let x = min(max(rect.minX + rect.width * relativeX - size / 2, rect.minX), rect.maxX - size)
        let y = rect.maxY - size * 0.292
        let visible = NSScreen.screens.contains {
            $0.visibleFrame.contains(NSPoint(x: x + size / 2, y: y + size * 0.64))
        }
        guard visible else { return false }
        panel.setFrameOrigin(NSPoint(x: x, y: y))
        pet.perched = true
        show("perch-wag", frame: tailFrame)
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

    private func show(_ pose: String, frame: Int, wagFrame: Int? = nil) {
        let activeWag = tailEnergy > 0.5
        let animation = pose == "perch-wag" && activeWag ? "pendulum-perch" : pose
        pet.image = poses[animation]?[frame]
        pet.tail = nil
        pet.hatBakedIn = pose == "wiggle" || pose == "wiggle-santa"
        pet.usesEatingHat = pose == "chew"
        pet.hatAngle = 0
        pet.headTop = CGPoint(x: 0.474, y: 0.15)
        pet.headWidth = 0.40
        pet.facesLeft = true
        switch pose {
        case "perch-wag":
            pet.headTop = CGPoint(x: 0.267, y: 0.22)
            pet.hatAngle = -.pi / 18
            pet.eyes = [NSPoint(x: 0.208, y: 0.322), NSPoint(x: 0.326, y: 0.347)]
        case "chew":
            pet.headTop = CGPoint(x: 0.451, y: 0.338)
            pet.eyes = [NSPoint(x: 0.372, y: 0.670), NSPoint(x: 0.530, y: 0.670)]
            if activeWag {
                pet.tail = poses["chew-tail"]?.first
                pet.tailPivot = CGPoint(x: 326.0 / 424, y: 342.0 / 424)
                pet.tailAngle = pendulumAngle
            } else if let wagFrame {
                pet.tail = poses["chew-tail"]?[wagFrame]
                pet.tailAngle = 0
            }
        case "lift":
            if activeWag { usePendulum("lift", x: 276, y: 320) }
            pet.eyes = [NSPoint(x: 0.407, y: 0.320), NSPoint(x: 0.541, y: 0.319)]
        case "happy":
            pet.headTop = CGPoint(x: 0.445, y: 0.185)
            if activeWag { usePendulum("happy", x: 285, y: 351) }
            pet.eyes = []
        default:
            pet.eyes = []
        }
        pet.needsDisplay = true
    }

    private var pendulumAngle: CGFloat {
        CGFloat((sin(tailPhase * 2 * Double.pi) * 22 + 6) * Double.pi / 180)
    }

    private func usePendulum(_ pose: String, x: CGFloat, y: CGFloat) {
        guard let layers = poses["pendulum-" + pose] else { return }
        pet.image = layers[0]
        pet.tail = layers[1]
        pet.tailPivot = CGPoint(x: x / 424, y: y / 424)
        pet.tailAngle = pendulumAngle
    }

    private func render(_ next: Motion, distance: CGFloat, facesLeft: Bool = true) {
        pet.tail = nil
        pet.hatBakedIn = false
        pet.usesEatingHat = false
        if motion != next {
            motion = next
            phase = 0
        }
        if motion == .walk {
            phase = (phase + Double(distance) / 22).truncatingRemainder(dividingBy: 1)
        }
        let index = motion == .idle ? Int(tailPhase * 12) : Int(phase * 12)
        pet.image = frames[motion]?[min(11, index)]
        if motion == .idle && tailEnergy > 0.5 { usePendulum("idle", x: 285, y: 351) }
        pet.headTop = motion == .idle ? CGPoint(x: 0.445, y: 0.185) : CGPoint(x: 0.308, y: 0.152)
        pet.headWidth = 0.41
        pet.hatAngle = motion == .walk ? -.pi / 18 : 0
        pet.facesLeft = motion == .idle || facesLeft
        pet.eyes = motion == .idle
            ? [NSPoint(x: 0.376, y: 0.373), NSPoint(x: 0.515, y: 0.373)]
            : [NSPoint(x: 0.240, y: 0.317), NSPoint(x: 0.375, y: 0.341)]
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

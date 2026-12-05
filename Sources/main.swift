import AppKit
import CoreGraphics

final class PetView: NSView {
    var image: NSImage?
    var huskyImages: [ObjectIdentifier: NSImage] = [:]
    var usesHusky = false

    private func skinImage(_ original: NSImage) -> NSImage {
        guard usesHusky else { return original }
        return huskyImages[ObjectIdentifier(original)] ?? original
    }

    var sleepElapsed: Double?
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
    var suspensionAngle: CGFloat = 0
    var hatBakedIn = false
    var festive = false
    var headTop = CGPoint(x: 0.46, y: 0.16)
    var headWidth: CGFloat = 0.40
    var perched = false
    var expression: NSImage?
    var onRightClick: ((Int) -> Void)?
    private var rightPress: NSPoint?
    var isRightPressed: Bool { rightPress != nil }

    override func rightMouseDown(with event: NSEvent) { rightPress = NSEvent.mouseLocation }
    override func rightMouseUp(with event: NSEvent) {
        guard let start = rightPress else { return }
        rightPress = nil
        let end = NSEvent.mouseLocation
        if hypot(end.x - start.x, end.y - start.y) < 4 { onRightClick?(event.clickCount) }
    }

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
        if suspensionAngle != 0, let context = NSGraphicsContext.current?.cgContext {
            let grip = CGPoint(x: rect.minX + rect.width * 0.474, y: rect.maxY - rect.height * 0.20)
            context.translateBy(x: grip.x, y: grip.y)
            context.rotate(by: suspensionAngle)
            context.translateBy(x: -grip.x, y: -grip.y)
        }
        if let tail, let context = NSGraphicsContext.current?.cgContext {
            let pivot = CGPoint(x: rect.minX + tailPivot.x * rect.width,
                                y: rect.maxY - tailPivot.y * rect.height)
            context.saveGState()
            context.translateBy(x: pivot.x, y: pivot.y)
            context.rotate(by: tailAngle)
            context.translateBy(x: -pivot.x, y: -pivot.y)
            skinImage(tail).draw(in: rect)
            context.restoreGState()
        }
        skinImage(image).draw(in: rect)
        if let expression { skinImage(expression).draw(in: rect) }
        if let context = NSGraphicsContext.current?.cgContext {
            for eye in eyes {
                drawPupil(at: eye, in: rect, context: context)
            }
        }
        if festive && !hatBakedIn {
            drawHat(in: rect)
        }
        NSGraphicsContext.restoreGraphicsState()
        if let elapsed = sleepElapsed {
            for index in 0..<3 {
                let phase = ((elapsed + Double(index) * 0.52) / 1.75)
                    .truncatingRemainder(dividingBy: 1)
                let opacity = min(1, min(phase * 7, (1 - phase) * 5))
                let attributes: [NSAttributedString.Key: Any] = [
                    .font: NSFont.systemFont(ofSize: CGFloat(9 + phase * 5), weight: .semibold),
                    .foregroundColor: NSColor(calibratedRed: 0.49, green: 0.36, blue: 0.68,
                                              alpha: CGFloat(opacity * 0.9))
                ]
                ("Z" as NSString).draw(at: NSPoint(x: bounds.width * 0.28 - CGFloat(phase * 19),
                                                  y: bounds.height * 0.50 + CGFloat(phase * 29)),
                                       withAttributes: attributes)
            }
        }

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
        let irisColor = usesHusky
            ? NSColor(calibratedRed: 0.18, green: 0.49, blue: 0.74, alpha: 1)
            : NSColor(calibratedRed: 0.27, green: 0.15, blue: 0.09, alpha: 1)
        irisColor.setFill()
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
        let brimHeight: CGFloat = usesEatingHat ? 0.07 : 0.21
        let anchor = CGPoint(x: rect.minX + headTop.x * rect.width,
                             y: rect.maxY - headTop.y * rect.height)
        context.saveGState()
        context.translateBy(x: anchor.x, y: anchor.y)
        context.rotate(by: hatAngle)
        sprite.draw(in: CGRect(x: -width * brimCenter, y: -height * brimHeight,
                               width: width, height: height))
        context.restoreGState()
    }

}

final class FoodView: NSView {
    var image: NSImage?
    var onDrag: ((NSPoint) -> Void)?
    var onDrop: ((NSPoint) -> Void)?
    private var start: NSPoint?
    private var dragged = false

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func draw(_ dirtyRect: NSRect) { image?.draw(in: bounds.insetBy(dx: 2, dy: 2)) }
    override func mouseDown(with event: NSEvent) {
        start = NSEvent.mouseLocation
        dragged = false
    }
    override func mouseDragged(with event: NSEvent) {
        guard let start else { return }
        let point = NSEvent.mouseLocation
        guard dragged || hypot(point.x - start.x, point.y - start.y) >= 4 else { return }
        dragged = true
        onDrag?(point)
    }
    override func mouseUp(with event: NSEvent) {
        start = nil
        if dragged { onDrop?(NSEvent.mouseLocation) }
        dragged = false
    }
}

final class BallView: NSView {
    var image: NSImage?
    var onTap: (() -> Void)?

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func draw(_ dirtyRect: NSRect) { image?.draw(in: bounds) }
    override func mouseDown(with event: NSEvent) { onTap?() }
}

final class DesktopPet: NSObject, NSApplicationDelegate {
    enum Motion: String, CaseIterable {
        case idle, walk, run
    }

    private enum BallMode { case solo, player }
    private var ballMode: BallMode?
    private var ballPanel: NSPanel?
    private var ballView: BallView?
    private var ballPoint = NSPoint.zero
    private var ballFrom = NSPoint.zero
    private var ballTo = NSPoint.zero
    private var ballStarted = 0.0
    private var returnSince: Double?
    private var ballLeg = 0
    private var ballDirection: CGFloat = -1
    private var ballFloor: CGFloat = 0
    private var ballTurns: CGFloat = 0
    private let volleyFlightTime = 1.4
    private var dragSampleX: CGFloat = 0
    private var dragSampleTime = 0.0
    private var dragAngle: CGFloat = 0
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
    private var walkTarget: CGFloat?
    private var walkCredit: CGFloat = 0
    private var bellySince: Double?
    private var bellyUntil = 0.0
    private var swipeOnBelly = false
    private var bellyTail: NSImage?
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
    private enum DockEdge: String { case bottom, left, right }
    private var perchedDock: (display: CGDirectDisplayID, edge: DockEdge, fraction: CGFloat)?
    private var perchedWindow: (number: Int, relativeX: CGFloat)?
    private var nextWindowCheck = 0.0
    private var press: (mouse: NSPoint, origin: NSPoint)?
    private var moved = false
    private var settleUntil = 0.0
    private var pendingClick: (right: Bool, deadline: Double)?
    private var commandedWalkUntil = 0.0
    private var runUntil = 0.0
    private var runTarget: CGFloat?
    private var lastInteraction = ProcessInfo.processInfo.systemUptime
    private var yawnSince: Double?
    private var sleepSince: Double?
    private var yawnExpression: NSImage?
    private var sadExpression: NSImage?
    private var perchedSadExpression: NSImage?
    private let chewHeadOffsets: [CGFloat] = [0, 1, 3, 5, 6, 5, 3, 1]
    private var foodPanel: NSPanel?
    private var foodImage: NSImage?
    private var perchSmile: NSImage?

    func applicationDidFinishLaunching(_ notification: Notification) {
        for mode in Motion.allCases {
            frames[mode] = loadFrames(mode.rawValue, count: mode == .run ? 6 : 12)
        }
        let poseCounts = ["chew": 8, "chew-tail": 8, "perch-wag": 8,
                          "happy": 8, "sleep": 24, "belly": 16, "pendulum-perch": 8, "wiggle": 27, "wiggle-santa": 27,
                          "carried": 1, "nudge": 16, "kick": 9, "return-ball": 5, "ball": 32]
        for (name, count) in poseCounts { poses[name] = loadFrames(name, count: count) }
        for name in ["idle", "happy"] {
            if let body = loadImage("pendulum-\(name)-body"),
               let tail = loadImage("pendulum-\(name)-tail") {
                poses["pendulum-" + name] = [body, tail]
            }
        }
        pet.hat = loadImage("santa-hat")
        pet.eatingHat = loadImage("santa-hat-eating")
        foodImage = loadImage("food-bowl")
        bellyTail = loadImage("belly-tail")
        perchSmile = loadImage("perch-smile")
        yawnExpression = loadImage("idle-yawn")
        sadExpression = loadImage("idle-sad")
        perchedSadExpression = loadImage("perch-sad")
        guard pet.hat != nil, pet.eatingHat != nil, foodImage != nil, perchSmile != nil, bellyTail != nil,
              yawnExpression != nil, sadExpression != nil, perchedSadExpression != nil,
              frames.allSatisfy({ $0.value.count == ($0.key == .run ? 6 : 12) }),
              poseCounts.allSatisfy({ poses[$0.key]?.count == $0.value }),
              ["idle", "happy"].allSatisfy({ poses["pendulum-" + $0]?.count == 2 }) else {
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
        pet.onRightClick = { [weak self] count in self?.click(right: true, count: count) }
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

    private var hasCompleteHuskySkin = true

    private func loadImage(_ name: String) -> NSImage? {
        guard let url = Bundle.main.url(forResource: name, withExtension: "png"),
              let image = NSImage(contentsOf: url) else { return nil }
        let isShared = name.hasPrefix("ball-") || name.hasPrefix("santa-hat") || name == "food-bowl"
        if !isShared {
            if let variantURL = Bundle.main.url(forResource: "husky-" + name, withExtension: "png"),
               let variant = NSImage(contentsOf: variantURL) {
                pet.huskyImages[ObjectIdentifier(image)] = variant
            } else {
                hasCompleteHuskySkin = false
            }
        }
        return image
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
        let ballMenu = NSMenu(title: "玩球")
        for (title, action) in [
            ("自己玩球", #selector(startSoloBall(_:))),
            ("和玩家玩球", #selector(startPlayerBall(_:))),
            ("结束玩球", #selector(stopBallFromMenu(_:)))
        ] {
            let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
            item.target = self
            ballMenu.addItem(item)
        }
        let ballItem = NSMenuItem(title: "玩球", action: nil, keyEquivalent: "")
        ballItem.submenu = ballMenu
        menu.insertItem(ballItem, at: 2)
        let skinMenu = NSMenu(title: "换皮肤")
        skinMenu.autoenablesItems = false
        for (index, title) in ["伯恩山", "哈士奇", "吉娃娃", "暹罗猫", "蓝白"].enumerated() {
            let item = NSMenuItem(title: title, action: #selector(selectSkin(_:)), keyEquivalent: "")
            item.target = self
            item.tag = index
            item.state = index == 0 ? .on : .off
            item.isEnabled = index == 0 || (index == 1 && hasCompleteHuskySkin)
            skinMenu.addItem(item)
        }
        let skinItem = NSMenuItem(title: "换皮肤", action: nil, keyEquivalent: "")
        skinItem.submenu = skinMenu
        menu.insertItem(skinItem, at: 3)
        status.menu = menu
    }

    @objc private func selectSkin(_ item: NSMenuItem) {
        pet.usesHusky = item.tag == 1
        for option in item.menu?.items ?? [] {
            option.state = option === item ? .on : .off
        }
        pet.needsDisplay = true
    }

    @objc private func toggleOutfit(_ item: NSMenuItem) {
        recordInteraction(at: ProcessInfo.processInfo.systemUptime)
        pet.festive.toggle()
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
        bellySince = nil
        bellyUntil = 0
        recordInteraction(at: ProcessInfo.processInfo.systemUptime)
        if hidden { clearFood(); stopBall() }
        commandedWalkUntil = 0
        runUntil = 0
        pendingClick = nil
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
        stopBall()
        if hidden, let item = status.menu?.items.first(where: { $0.action == #selector(toggleVisibility(_:)) }) {
            toggleVisibility(item)
        }
        clearFood()
        guard let image = foodImage else { return }
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first(where: { $0.frame.contains(mouse) })?.visibleFrame
        var rect = NSRect(x: mouse.x + 13, y: mouse.y - 34, width: 52, height: 29)
        if let screen {
            rect.origin.x = min(max(rect.minX, screen.minX), screen.maxX - rect.width)
            rect.origin.y = min(max(rect.minY, screen.minY), screen.maxY - rect.height)
        }
        let view = FoodView(frame: NSRect(origin: .zero, size: rect.size))
        view.image = image
        let bowl = NSPanel(contentRect: rect, styleMask: [.borderless, .nonactivatingPanel],
                           backing: .buffered, defer: false)
        bowl.contentView = view
        bowl.isOpaque = false
        bowl.backgroundColor = .clear
        bowl.hasShadow = false
        bowl.hidesOnDeactivate = false
        bowl.level = NSWindow.Level(rawValue: panel.level.rawValue + 1)
        bowl.collectionBehavior = panel.collectionBehavior
        view.onDrag = { [weak bowl] point in
            bowl?.setFrameOrigin(NSPoint(x: point.x - 26, y: point.y - 14.5))
        }
        view.onDrop = { [weak self] point in self?.dropFood(at: point) }
        foodPanel = bowl
        bowl.orderFrontRegardless()
    }

    private func clearFood() {
        foodPanel?.orderOut(nil)
        foodPanel = nil
    }

    private func dropFood(at point: NSPoint) {
        guard interactiveArea.insetBy(dx: -10, dy: -9).contains(point) else { return }
        clearFood()
        let now = ProcessInfo.processInfo.systemUptime
        releasePerchForGesture()
        wiggleSince = nil
        bellySince = nil
        bellyUntil = 0
        happyUntil = 0
        runUntil = 0
        commandedWalkUntil = 0
        pendingClick = nil
        feedingSince = now
        recordInteraction(at: now)
        stopWalking(at: now)
    }

    private func recordInteraction(at now: Double) {
        lastInteraction = now
        yawnSince = nil
        sleepSince = nil
    }

    private func releasePerch() {
        perchedWindow = nil
        perchedDock = nil
        panel.level = .floating
        pet.perched = false
    }

    private func stopWalking(at now: Double) {
        walkTarget = nil
        walkCredit = 0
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
        stopBall()
        let x = max(screen.minX, screen.maxX - size - 22)
        panel.setFrameOrigin(NSPoint(x: x, y: screen.minY - 7))
        releasePerch()
        settleUntil = 0
        recordInteraction(at: ProcessInfo.processInfo.systemUptime)
        commandedWalkUntil = 0
        runUntil = 0
        pendingClick = nil
        clearFood()
        feedingSince = nil
        wiggleSince = nil
        bellySince = nil
        bellyUntil = 0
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
        if let mode = ballMode, press == nil {
            panel.ignoresMouseEvents = !interactiveArea.contains(NSEvent.mouseLocation)
            updateBall(mode, at: now, dt: dt, screen: screen)
            return
        }
        if let target = perchedWindow, press == nil, now >= nextWindowCheck {
            nextWindowCheck = now + 0.12
            let window = desktopWindows().first { $0.number == target.number }
            if window.map({ placeOnWindow($0.rect, relativeX: target.relativeX) }) != true {
                releasePerch()
                stopWalking(at: now)
            }
        }

        if let target = perchedDock, press == nil, now >= nextWindowCheck {
            nextWindowCheck = now + 0.20
            if let display = NSScreen.screens.first(where: { displayID($0) == target.display }),
               dockEdge(on: display) == target.edge {
                placeOnDock(display, edge: target.edge, fraction: target.fraction)
            } else {
                releasePerch()
                stopWalking(at: now)
            }
        }

        if let click = pendingClick, now >= click.deadline, press == nil, !pet.isRightPressed {
            pendingClick = nil
            startClickAction(right: click.right, double: false, at: now)
        }

        let frame = panel.frame
        let mouse = NSEvent.mouseLocation
        let local = NSPoint(x: mouse.x - frame.minX, y: mouse.y - frame.minY)
        let offset = NSPoint(x: local.x - size / 2, y: local.y - (pet.perched ? 67 : 98))
        let distance = hypot(offset.x, offset.y)
        let near = distance < 120
        if near && sleepSince != nil { recordInteraction(at: now) }
        if near && (lastMouse != mouse || press != nil || pet.isRightPressed) &&
            now >= runUntil && now >= commandedWalkUntil {
            recordInteraction(at: now)
        }
        let mouseMoved = lastMouse != mouse
        lastMouse = mouse
        let divisor = max(26, distance)
        let gazeTarget = near ? NSPoint(x: offset.x / divisor, y: offset.y / divisor) : .zero
        let gazeEase = CGFloat(1 - pow(0.58, dt * 30))
        pet.gaze.x += (gazeTarget.x - pet.gaze.x) * gazeEase
        pet.gaze.y += (gazeTarget.y - pet.gaze.y) * gazeEase
        let interacting = near || press != nil || now < happyUntil || now < bellyUntil || wiggleSince != nil
        tailEnergy += ((interacting ? 1 : 0) - tailEnergy) * min(1, dt * 14)
        tailPhase = (tailPhase + dt * (0.57 + 1.85 * tailEnergy)).truncatingRemainder(dividingBy: 1)
        panel.ignoresMouseEvents = press == nil && !pet.isRightPressed && !interactiveArea.contains(mouse)
        if interacting { stopWalking(at: now) }

        if press != nil {
            if moved { showSwing(at: now) }
            else if pet.perched { show("perch-wag", frame: tailFrame) }
            else { render(.idle, distance: 0) }
            return
        }
        if now < runUntil {
            sprint(dt: dt, within: screen)
            return
        }
        if now < commandedWalkUntil {
            let travelled = move(by: direction * 76 * CGFloat(dt), within: screen)
            if travelled == 0 { commandedWalkUntil = 0 }
            render(travelled > 0 ? .walk : .idle, distance: travelled, facesLeft: direction < 0)
            return
        }
        if let started = feedingSince, now - started < 2.4 {
            let chewFrame = Int((now - started) * 15) % 8
            show("chew", frame: chewFrame, wagFrame: tailFrame)
            stopWalking(at: now)
            return
        }
        feedingSince = nil
        if now >= bellyUntil { bellySince = nil }
        if wiggleSince == nil {
            recognizeGestures(local, mouseMoved: mouseMoved, at: now)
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
        if let started = bellySince, now < bellyUntil {
            show("belly", frame: Int((now - started) * 20) % 16)
            return
        }
        bellySince = nil
        if now < happyUntil && !pet.perched {
            show("happy", frame: tailFrame)
            return
        }
        if pet.perched {
            show("perch-wag", frame: tailFrame)
            return
        }
        if let started = sleepSince {
            let elapsed = now - started
            if elapsed < 12 {
                show("sleep", frame: Int(elapsed * 8) % 24)
                pet.sleepElapsed = elapsed
                return
            }
            sleepSince = nil
            stopWalking(at: now)
        }
        if let started = yawnSince {
            if now - started < 1.25 {
                render(.idle, distance: 0)
                return
            }
            yawnSince = nil
            stopWalking(at: now)
        }
        if interacting || now < settleUntil {
            render(.idle, distance: 0)
            return
        }

        let left = screen.minX
        let right = max(left, screen.maxX - size)
        if walkTarget == nil, now - idleSince >= 15 {
            let choice = Int.random(in: 0...2)
            if choice == 0 {
                sleepSince = now
                show("sleep", frame: 0)
                pet.sleepElapsed = 0
                return
            }
            if paused || choice == 1 {
                yawnSince = now
                render(.idle, distance: 0)
                return
            }
            let x = frame.minX
            walkTarget = x - left < right - x ? right : left
        }
        guard let target = walkTarget else {
            render(.idle, distance: 0)
            return
        }
        let dx = target - frame.minX
        guard abs(dx) >= 1 else {
            stopWalking(at: now)
            render(.idle, distance: 0)
            return
        }
        // Move by integral points so sub-point ticks cannot get lost in the window server.
        walkCredit += 48 * CGFloat(dt)
        let step = min(abs(dx), walkCredit.rounded(.down))
        guard step >= 1 else { return }
        walkCredit -= step
        let travelled = move(by: dx < 0 ? -step : step, within: screen)
        if travelled == 0 { stopWalking(at: now) }
        render(travelled > 0 ? .walk : .idle, distance: travelled, facesLeft: dx < 0)
    }

    private var tailFrame: Int { min(7, Int(tailPhase * 8)) }

    private func recognizeGestures(_ point: NSPoint, mouseMoved: Bool, at now: Double) {
        let dx = point.x - size / 2
        let headY: CGFloat = pet.perched ? 88 : 116
        let onBelly = !pet.perched && abs(point.y - (bellySince == nil ? 57 : 44)) <= 19 &&
            abs(point.x - (bellySince == nil ? size * 0.45 : size * 0.57)) <= 29
        let onHead = bellySince == nil && abs(point.y - headY) <= 17 && abs(dx) <= 62
        guard onBelly || onHead else {
            swipeOrigin = nil
            return
        }
        guard let origin = swipeOrigin, swipeOnBelly == onBelly, now - swipeSince <= 0.82,
              abs(point.y - origin.y) <= 16 else {
            swipeOrigin = point
            swipeOnBelly = onBelly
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
            recordInteraction(at: now)
            if onBelly {
                if bellySince == nil { bellySince = now }
                bellyUntil = now + 2.8
                happyUntil = 0
            } else {
                happyUntil = now + 1.35
            }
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

    private func click(right: Bool, count: Int) {
        let now = ProcessInfo.processInfo.systemUptime
        recordInteraction(at: now)
        if count == 2 {
            pendingClick = nil
            startClickAction(right: right, double: true, at: now)
        } else if count == 1 {
            pendingClick = (right, now + NSEvent.doubleClickInterval)
        }
    }

    private func startClickAction(right: Bool, double: Bool, at now: Double) {
        releasePerchForGesture()
        recordInteraction(at: now)
        stopWalking(at: now)
        feedingSince = nil
        happyUntil = 0
        wiggleSince = nil
        bellySince = nil
        bellyUntil = 0
        runUntil = 0
        commandedWalkUntil = 0
        swipeOrigin = nil
        direction = right ? 1 : -1
        if !double {
            commandedWalkUntil = now + 1.8
            idleSince = commandedWalkUntil
        } else if right {
            runTarget = nil
            runUntil = now + 5
            idleSince = runUntil
        } else {
            wiggleSince = now
        }
    }

    private func sprint(dt: Double, within screen: NSRect) {
        let x = panel.frame.minX
        let left = screen.minX
        let right = max(left, screen.maxX - size)
        if let target = runTarget {
            if abs(target - x) < 1 {
                direction *= -1
                runTarget = nil
            }
        }
        if runTarget == nil {
            if x <= left + 1 { direction = 1 }
            if x >= right - 1 { direction = -1 }
            let distance = CGFloat.random(in: 110...285)
            runTarget = min(max(x + distance * direction, left), right)
        }
        guard let target = runTarget else { return }
        let dx = target - x
        let step = min(abs(dx), 245 * CGFloat(dt))
        let travelled = move(by: dx < 0 ? -step : step, within: screen)
        render(travelled > 0 ? .run : .idle, distance: travelled, facesLeft: dx < 0)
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
        stopBall()
        press = (NSEvent.mouseLocation, panel.frame.origin)
        moved = false
        dragSampleX = NSEvent.mouseLocation.x
        dragSampleTime = ProcessInfo.processInfo.systemUptime
        dragAngle = 0
        stopWalking(at: dragSampleTime)
    }

    private func dragPet() {
        guard let press else { return }
        let mouse = NSEvent.mouseLocation
        let dx = mouse.x - press.mouse.x
        let dy = mouse.y - press.mouse.y
        guard moved || hypot(dx, dy) >= 4 else { return }
        let now = ProcessInfo.processInfo.systemUptime
        if !moved {
            recordInteraction(at: now)
        }
        moved = true
        pendingClick = nil
        runUntil = 0
        commandedWalkUntil = 0
        feedingSince = nil
        happyUntil = 0
        wiggleSince = nil
        bellySince = nil
        bellyUntil = 0
        releasePerch()
        panel.setFrameOrigin(NSPoint(x: press.origin.x + dx, y: press.origin.y + dy))
        showSwing(at: now)
    }

    private func finishDrag(clickCount: Int) {
        guard press != nil else { return }
        press = nil
        guard moved else {
            click(right: false, count: clickCount)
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
        if let dock = dockAtDrop(frame: frame, mouse: NSEvent.mouseLocation) {
            perchedDock = (displayID(dock.screen), dock.edge, dock.fraction)
            panel.level = .statusBar
            placeOnDock(dock.screen, edge: dock.edge, fraction: dock.fraction)
            nextWindowCheck = 0
            show("perch-wag", frame: tailFrame)
            return
        }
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

    private func displayID(_ screen: NSScreen) -> CGDirectDisplayID {
        (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0
    }

    private func dockEdge(on screen: NSScreen) -> DockEdge? {
        let frame = screen.frame
        let work = screen.visibleFrame
        if work.minY - frame.minY > 8 { return .bottom }
        if work.minX - frame.minX > 8 { return .left }
        if frame.maxX - work.maxX > 8 { return .right }
        // With auto-hide, the Dock may reserve no usable area.
        guard displayID(screen) == CGMainDisplayID(),
              let defaults = UserDefaults(suiteName: "com.apple.dock"),
              defaults.bool(forKey: "autohide") else { return nil }
        return DockEdge(rawValue: defaults.string(forKey: "orientation") ?? "bottom")
    }

    private func dockAtDrop(frame: NSRect, mouse: NSPoint) -> (screen: NSScreen, edge: DockEdge, fraction: CGFloat)? {
        for screen in NSScreen.screens {
            let bounds = screen.frame
            let work = screen.visibleFrame
            guard bounds.insetBy(dx: -8, dy: -8).contains(mouse),
                  let edge = dockEdge(on: screen) else { continue }
            switch edge {
            case .bottom where mouse.y <= work.minY + 12 || abs(frame.minY + 18 - work.minY) <= 28:
                return (screen, edge, (frame.midX - bounds.minX) / bounds.width)
            case .left where mouse.x <= work.minX + 12:
                return (screen, edge, (frame.midY - bounds.minY) / bounds.height)
            case .right where mouse.x >= work.maxX - 12:
                return (screen, edge, (frame.midY - bounds.minY) / bounds.height)
            default:
                continue
            }
        }
        return nil
    }

    private func placeOnDock(_ screen: NSScreen, edge: DockEdge, fraction: CGFloat) {
        let bounds = screen.frame
        let work = screen.visibleFrame
        let x: CGFloat
        let y: CGFloat
        switch edge {
        case .bottom:
            x = min(max(bounds.minX + bounds.width * fraction - size / 2, work.minX),
                    max(work.minX, work.maxX - size))
            y = work.minY - size * 0.292
        case .left, .right:
            x = edge == .left ? work.minX - size * 0.09 : work.maxX - size * 0.91
            y = min(max(bounds.minY + bounds.height * fraction - size / 2, work.minY),
                    max(work.minY, work.maxY - size))
        }
        panel.setFrameOrigin(NSPoint(x: x, y: y))
        pet.perched = true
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
        pet.suspensionAngle = 0
        pet.expression = nil
        pet.sleepElapsed = nil
        pet.hatBakedIn = pose == "wiggle" || pose == "wiggle-santa"
        pet.usesEatingHat = pose == "chew"
        pet.hatAngle = 0
        pet.facesLeft = true
        switch pose {
        case "carried":
            pet.eyes = []
        case "nudge", "kick", "return-ball":
            pet.eyes = []
        case "sleep":
            pet.eyes = []
        case "belly":
            pet.eyes = []
            pet.tail = bellyTail
            pet.tailPivot = CGPoint(x: 337.0 / 424, y: 327.0 / 424)
            pet.tailAngle = pendulumAngle

        case "perch-wag":

            if ProcessInfo.processInfo.systemUptime < happyUntil {
                pet.expression = perchSmile
                pet.eyes = []
            } else if ProcessInfo.processInfo.systemUptime - lastInteraction >= 60 {
                pet.expression = perchedSadExpression
                pet.eyes = []
            } else {
                pet.eyes = [NSPoint(x: 0.208, y: 0.322), NSPoint(x: 0.326, y: 0.347)]
            }
        case "chew":
            let headOffset = chewHeadOffsets[frame] / 424
            pet.eyes = [NSPoint(x: 0.372, y: 0.670 + headOffset), NSPoint(x: 0.530, y: 0.670 + headOffset)]
            if activeWag {
                pet.tail = poses["chew-tail"]?.first
                pet.tailPivot = CGPoint(x: 326.0 / 424, y: 342.0 / 424)
                pet.tailAngle = pendulumAngle
            } else if let wagFrame {
                pet.tail = poses["chew-tail"]?[wagFrame]
                pet.tailAngle = 0
            }
        case "happy":
            if activeWag { usePendulum("happy", x: 288, y: 348) }
            pet.eyes = []
        default:
            pet.eyes = []
        }
        positionHat(for: animation, frame: frame)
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
        pet.suspensionAngle = 0
        pet.expression = nil
        pet.sleepElapsed = nil
        pet.hatBakedIn = false
        pet.usesEatingHat = false
        if motion != next {
            motion = next
            phase = 0
        }
        if motion != .idle {
            phase = (phase + Double(distance) / (motion == .run ? 68 : 22)).truncatingRemainder(dividingBy: 1)
        }
        let count = motion == .run ? 6 : 12
        let index = Int((motion == .idle ? tailPhase : phase) * Double(count))
        pet.image = frames[motion]?[min(count - 1, index)]
        if motion == .idle && tailEnergy > 0.5 { usePendulum("idle", x: 288, y: 348) }

        pet.facesLeft = motion == .idle || facesLeft
        pet.eyes = motion == .idle
            ? [NSPoint(x: 0.376, y: 0.373), NSPoint(x: 0.515, y: 0.373)]
            : [NSPoint(x: 0.240, y: 0.317), NSPoint(x: 0.375, y: 0.341)]
        if motion == .idle {
            if yawnSince != nil {
                pet.expression = yawnExpression
                pet.eyes = []
            } else if ProcessInfo.processInfo.systemUptime - lastInteraction >= 60 {
                pet.expression = sadExpression
                pet.eyes = []
            }
        }
        if motion == .run {
            pet.eyes = []
        }
        positionHat(for: motion.rawValue, frame: min(count - 1, index))
        pet.needsDisplay = true
    }

    @objc private func startSoloBall(_ sender: Any?) { startBall(.solo) }
    @objc private func startPlayerBall(_ sender: Any?) { startBall(.player) }
    @objc private func stopBallFromMenu(_ sender: Any?) { stopBall() }

    private func startBall(_ mode: BallMode) {
        guard !hidden, press == nil, let screen = visibleFrame else { return }
        stopBall()
        clearFood()
        releasePerchForGesture()
        let now = ProcessInfo.processInfo.systemUptime
        recordInteraction(at: now)
        stopWalking(at: now)
        pendingClick = nil
        runUntil = 0
        commandedWalkUntil = 0
        feedingSince = nil
        wiggleSince = nil
        bellySince = nil
        bellyUntil = 0
        happyUntil = 0
        ballMode = mode
        ballStarted = now
        ballLeg = 0
        returnSince = nil
        ballTurns = 0
        ballDirection = panel.frame.midX > screen.midX ? -1 : 1
        ballFloor = min(max(panel.frame.minY + 20, screen.minY + 20), screen.maxY - 140)
        panel.setFrameOrigin(NSPoint(x: panel.frame.minX, y: ballFloor - 20))
        let view = BallView(frame: NSRect(x: 0, y: 0, width: 30, height: 30))
        view.onTap = { [weak self] in self?.throwBall() }
        let window = NSPanel(contentRect: view.frame, styleMask: [.borderless, .nonactivatingPanel],
                             backing: .buffered, defer: false)
        window.contentView = view
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.hidesOnDeactivate = false
        window.level = NSWindow.Level(rawValue: panel.level.rawValue + 1)
        window.collectionBehavior = panel.collectionBehavior
        window.ignoresMouseEvents = mode == .solo
        ballPanel = window
        ballView = view
        ballPoint = NSPoint(x: min(max(panel.frame.midX + ballDirection * 69, screen.minX + 15),
                                   screen.maxX - 15), y: ballFloor + 15)
        drawBall(at: ballPoint)
        window.orderFrontRegardless()
    }

    private func stopBall() {
        ballMode = nil
        returnSince = nil
        ballPanel?.orderOut(nil)
        ballPanel = nil
        ballView = nil
        stopWalking(at: ProcessInfo.processInfo.systemUptime)
    }

    private func throwBall() {
        let now = ProcessInfo.processInfo.systemUptime
        guard ballMode == .player, let screen = visibleFrame,
              returnSince.map({ now - $0 >= volleyFlightTime }) ?? true else { return }
        if returnSince != nil { ballLeg += 1 }
        ballFrom = ballPoint
        let petOnRight = panel.frame.midX >= ballPoint.x
        ballDirection = petOnRight ? -1 : 1
        let travel: CGFloat = 120 + CGFloat(ballLeg % 3) * 35
        let x = min(max(ballPoint.x - ballDirection * travel, screen.minX + 48), screen.maxX - 48)
        ballTo = NSPoint(x: x, y: ballFloor + 67)
        returnSince = now
        ballPanel?.ignoresMouseEvents = true
    }

    private func drawBall(at point: NSPoint) {
        let sprites = poses["ball"] ?? []
        guard !sprites.isEmpty else { return }
        let index = Int((ballTurns * 32).rounded(.down)) % 32
        ballView?.image = sprites[(index + 32) % 32]
        ballView?.needsDisplay = true
        ballPanel?.setFrameOrigin(NSPoint(x: point.x - 15, y: point.y - 15))
        ballPoint = point
    }

    private func updateBall(_ mode: BallMode, at now: Double, dt: Double, screen: NSRect) {
        if mode == .solo {
            let isKick = Int((now - ballStarted) / 2.6) % 2 == 1
            let velocity: CGFloat = isKick ? 175 : 80
            let left = screen.minX + 9
            let right = max(left, screen.maxX - size - 9)
            if (ballDirection < 0 && panel.frame.minX <= left) ||
                (ballDirection > 0 && panel.frame.minX >= right) { ballDirection *= -1 }
            let distance = move(by: ballDirection * velocity * CGFloat(dt), within: screen)
            ballTurns += ballDirection * distance / (2 * .pi * 13)
            let elapsed = now - ballStarted
            let pose = isKick ? "kick" : "nudge"
            let count = poses[pose]?.count ?? 1
            showBallPose(pose, frame: Int(elapsed * (isKick ? 23 : 25)) % count,
                         facesLeft: ballDirection < 0)
            let hop: CGFloat = isKick ? CGFloat(abs(sin(elapsed * 8))) * 21 : 0
            let x = min(max(panel.frame.midX + ballDirection * 67, screen.minX + 15), screen.maxX - 15)
            drawBall(at: NSPoint(x: x, y: ballFloor + 13 + hop))
            return
        }
        guard let start = returnSince else {
            render(.idle, distance: 0)
            return
        }
        let elapsed = now - start
        let duration = volleyFlightTime
        let returning = elapsed >= duration
        if returning { ballPanel?.ignoresMouseEvents = false }
        let progress = min(1, (returning ? elapsed - duration : elapsed) / duration)
        let fraction = CGFloat(progress)
        let from = returning ? ballTo : ballFrom
        let to = returning ? NSPoint(x: ballFrom.x, y: ballFloor + 15) : ballTo
        ballTurns += (returning ? ballDirection : -ballDirection) * CGFloat(dt) * 1.5
        drawBall(at: NSPoint(x: from.x + (to.x - from.x) * fraction,
                            y: from.y + (to.y - from.y) * fraction + sin(.pi * fraction) * 52))
        if returning {
            if elapsed - duration < 0.42 {
                showBallPose("return-ball", frame: min(4, Int((elapsed - duration) * 12)),
                             facesLeft: ballDirection < 0)
            } else {
                render(.idle, distance: 0)
            }
        } else {
            let target = ballTo.x - ballDirection * 44
            let dx = target - panel.frame.midX
            let travelled = move(by: min(max(dx, -CGFloat(dt) * 390), CGFloat(dt) * 390), within: screen)
            if travelled > 0.5 {
                showBallPose("kick", frame: Int(elapsed * 23) % 9, facesLeft: dx < 0)
            } else {
                render(.idle, distance: 0)
            }
        }
        if elapsed >= duration * 2 {
            returnSince = nil
            ballLeg += 1
            ballPanel?.ignoresMouseEvents = false
        }
    }

    // Hat brim anchors from the approved previews, in normalized sprite coordinates.
    private let hatLandmarks: [String: [CGPoint]] = [
        "idle": [CGPoint(x: 0.44583, y: 0.25833)],
        "walk": [CGPoint(x: 0.32500, y: 0.20833)],
        "run": [CGPoint(x: 0.33333, y: 0.25000), CGPoint(x: 0.33193, y: 0.25000), CGPoint(x: 0.33013, y: 0.25000),
            CGPoint(x: 0.33393, y: 0.24760), CGPoint(x: 0.33213, y: 0.23580), CGPoint(x: 0.34043, y: 0.24290)],
        "kick": [CGPoint(x: 0.35000, y: 0.34167), CGPoint(x: 0.34525, y: 0.34097), CGPoint(x: 0.31830, y: 0.32027),
            CGPoint(x: 0.31965, y: 0.31487), CGPoint(x: 0.32510, y: 0.29297), CGPoint(x: 0.32375, y: 0.28527),
            CGPoint(x: 0.35000, y: 0.41667), CGPoint(x: 0.35290, y: 0.37557), CGPoint(x: 0.33470, y: 0.36277)],
        "nudge": [CGPoint(x: 0.27500, y: 0.58333), CGPoint(x: 0.27544, y: 0.58720), CGPoint(x: 0.27639, y: 0.58996),
            CGPoint(x: 0.27773, y: 0.58682), CGPoint(x: 0.27857, y: 0.57898), CGPoint(x: 0.27961, y: 0.58174),
            CGPoint(x: 0.28006, y: 0.58680), CGPoint(x: 0.27500, y: 0.61667), CGPoint(x: 0.27910, y: 0.58005),
            CGPoint(x: 0.27770, y: 0.58004), CGPoint(x: 0.27650, y: 0.57882), CGPoint(x: 0.27530, y: 0.57761),
            CGPoint(x: 0.27810, y: 0.56809), CGPoint(x: 0.27850, y: 0.56338), CGPoint(x: 0.27730, y: 0.56216),
            CGPoint(x: 0.27020, y: 0.58215)],
        "return-ball": [CGPoint(x: 0.45833, y: 0.19167), CGPoint(x: 0.46088, y: 0.18402), CGPoint(x: 0.43333, y: 0.14167),
            CGPoint(x: 0.46173, y: 0.18147), CGPoint(x: 0.46003, y: 0.18657)],
        "carried": [CGPoint(x: 0.47500, y: 0.20833)],
        "happy": [CGPoint(x: 0.44583, y: 0.26667)],
        "belly": [CGPoint(x: 0.24583, y: 0.57500)],
        "sleep": [CGPoint(x: 0.34167, y: 0.64167)],
        "chew": [CGPoint(x: 0.45000, y: 0.50833), CGPoint(x: 0.44990, y: 0.51063), CGPoint(x: 0.44990, y: 0.51543),
            CGPoint(x: 0.44990, y: 0.52123), CGPoint(x: 0.45000, y: 0.52363), CGPoint(x: 0.44990, y: 0.52123),
            CGPoint(x: 0.44990, y: 0.51543), CGPoint(x: 0.44990, y: 0.51063)],
        "perch-wag": [CGPoint(x: 0.28333, y: 0.19167)],
        "pendulum-perch": [CGPoint(x: 0.28333, y: 0.19167)],
    ]

    private let hatStyles: [String: (width: CGFloat, angle: CGFloat)] = [
        "idle": (49 / 120.0, 0),
        "walk": (45 / 120.0, 12),
        "run": (44 / 120.0, 12),
        "kick": (39 / 120.0, 21),
        "nudge": (40 / 120.0, 27),
        "return-ball": (30 / 120.0, 24),
        "carried": (44 / 120.0, 0),
        "happy": (49 / 120.0, 0),
        "belly": (35 / 120.0, -34),
        "sleep": (36 / 120.0, -21),
        "chew": (47 / 120.0, 0),
        "perch-wag": (44 / 120.0, 13),
        "pendulum-perch": (44 / 120.0, 13),
    ]

    private func positionHat(for animation: String, frame: Int) {
        guard let landmarks = hatLandmarks[animation],
              let style = hatStyles[animation] else { return }
        pet.headTop = landmarks[min(frame, landmarks.count - 1)]
        // The returning pose at the top of the jump has a narrower view of the head.
        pet.headWidth = animation == "return-ball" && frame == 2 ? 26.0 / 120.0 : style.width
        pet.hatAngle = -style.angle * .pi / 180
    }
    private func showBallPose(_ pose: String, frame: Int, facesLeft: Bool) {
        show(pose, frame: frame)
        pet.facesLeft = facesLeft
    }

    private func showSwing(at now: Double) {
        let elapsed = now - dragSampleTime
        if elapsed >= 0.008 {
            let x = NSEvent.mouseLocation.x
            let velocity = (x - dragSampleX) / CGFloat(elapsed)
            let target = min(0.23, max(-0.23, -velocity * 0.00046))
            dragAngle += (target - dragAngle) * CGFloat(1 - exp(-elapsed * 19))
            if abs(dragAngle) < 0.001 { dragAngle = 0 }
            dragSampleX = x
            dragSampleTime = now
        }
        show("carried", frame: 0)
        pet.suspensionAngle = dragAngle
        pet.needsDisplay = true
    }

    func applicationWillTerminate(_ notification: Notification) {
        clearFood()
        timer?.invalidate()
        NotificationCenter.default.removeObserver(self)
    }
}

let app = NSApplication.shared
let delegate = DesktopPet()
app.setActivationPolicy(.accessory)
app.delegate = delegate
app.run()

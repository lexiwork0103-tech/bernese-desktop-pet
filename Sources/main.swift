import AppKit

final class PetView: NSView {
    var image: NSImage?
    var facesLeft = true
    var bounce: CGFloat = 0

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
        image.draw(in: bounds.insetBy(dx: 2, dy: 3).offsetBy(dx: 0, dy: bounce))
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

    func applicationDidFinishLaunching(_ notification: Notification) {
        for mode in Motion.allCases {
            frames[mode] = (0..<12).compactMap { index in
                Bundle.main.url(forResource: "\(mode.rawValue)-\(index)", withExtension: "png")
                    .flatMap { NSImage(contentsOf: $0) }
            }
        }
        guard frames.values.allSatisfy({ $0.count == 12 }) else {
            let alert = NSAlert()
            alert.messageText = "找不到完整的小狗动画"
            alert.informativeText = "请重新解压或构建应用。"
            alert.runModal()
            NSApp.terminate(nil)
            return
        }

        panel = NSPanel(contentRect: pet.frame, styleMask: [.borderless, .nonactivatingPanel],
                        backing: .buffered, defer: false)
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
        item.title = hidden ? "显示小狗" : "隐藏小狗"
        if hidden {
            panel.orderOut(nil)
        } else {
            panel.orderFrontRegardless()
        }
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
            if abs(offsetX) > 19 {
                pet.facesLeft = offsetX < 0
            }
            if !paused && greetingTime > 0.48 && abs(offsetX) > 64 && followDistance > 0 {
                let step = min(CGFloat(dt) * 42, followDistance)
                followDistance -= step
                move(by: offsetX < 0 ? -step : step, within: screen)
                render(.walk, delta: dt)
            } else {
                render(.greet, delta: dt)
            }
            return
        }

        if greeted {
            greeted = false
            isWalking = false
            timeLeft = 0.75
            direction = pet.facesLeft ? -1 : 1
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
            move(by: direction * 61 * CGFloat(dt), within: screen)
        }
        render(isWalking ? .walk : .idle, delta: dt)
    }

    private func move(by step: CGFloat, within screen: NSRect) {
        let left = screen.minX
        let right = max(left, screen.maxX - size)
        let x = min(max(panel.frame.minX + step, left), right)
        panel.setFrameOrigin(NSPoint(x: x, y: screen.minY - 7))
    }

    private func render(_ next: Motion, delta: Double) {
        if motion != next {
            motion = next
            phase = 0
        }
        let rate: Double
        switch motion {
        case .idle: rate = 0.6
        case .walk: rate = 2.0
        case .greet: rate = 1.8
        }
        phase = (phase + delta * rate).truncatingRemainder(dividingBy: 1)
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

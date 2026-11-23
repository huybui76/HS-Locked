import AppKit
import CoreGraphics

final class ProbeCanvas: NSView {
    var step = 0
    var draws = 0

    override func draw(_ dirtyRect: NSRect) {
        draws += 1
        NSColor(calibratedRed: 0.06, green: 0.13, blue: 0.21, alpha: 1).setFill()
        bounds.fill()
        let fraction = CGFloat(step % 240) / 239
        let width = min(140, bounds.width / 5)
        NSColor.systemCyan.setFill()
        NSRect(x: (bounds.width - width) * fraction, y: bounds.midY - width / 2,
               width: width, height: width).fill()
        let label = "ShowLock Output Probe  ·  Frame \(step)"
        (label as NSString).draw(at: NSPoint(x: 28, y: bounds.height - 60), withAttributes: [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 21, weight: .medium),
            .foregroundColor: NSColor.white
        ])
    }
}

final class ProbeWindow: NSWindow {
    var keys = 0
    var pointerEvents = 0
    override var canBecomeKey: Bool { true }

    override func sendEvent(_ event: NSEvent) {
        switch event.type {
        case .keyDown:
            keys += 1
        case .leftMouseDown, .rightMouseDown, .otherMouseDown, .scrollWheel, .swipe, .magnify, .rotate:
            pointerEvents += 1
        default:
            break
        }
        super.sendEvent(event)
    }
}

let screens = NSScreen.screens
guard !screens.isEmpty else { fatalError("No desktop display") }
for (index, screen) in screens.enumerated() {
    print("Màn hình \(index)  \(screen.localizedName)  \(screen.frame)")
}
let displayIndex = CommandLine.arguments.dropFirst().first.flatMap(Int.init) ?? 0
guard screens.indices.contains(displayIndex) else { fatalError("Chọn số màn hình từ danh sách trên") }
let frame = screens[displayIndex].frame
let app = NSApplication.shared
app.setActivationPolicy(.regular)
let menu = NSMenu()
let appItem = NSMenuItem()
menu.addItem(appItem)
let appMenu = NSMenu()
appItem.submenu = appMenu
appMenu.addItem(withTitle: "Thoát Output Probe", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
app.mainMenu = menu

let probe = ProbeWindow(contentRect: frame, styleMask: [.borderless], backing: .buffered, defer: false)
probe.setFrame(frame, display: false)
probe.title = "ShowLock Output Probe"
probe.collectionBehavior = [.canJoinAllSpaces, .stationary]
let canvas = ProbeCanvas()
probe.contentView = canvas
probe.makeKeyAndOrderFront(nil)
if #available(macOS 14.0, *) {
    app.activate()
} else {
    app.activate(ignoringOtherApps: true)
}

let frames = Timer(timeInterval: 1.0 / 60, repeats: true) { _ in
    canvas.step += 1
    canvas.needsDisplay = true
}
let metrics = Timer(timeInterval: 1, repeats: true) { _ in
    let occluded = !probe.occlusionState.contains(.visible)
    print("tick=\(canvas.step) draws=\(canvas.draws) keys=\(probe.keys) pointer=\(probe.pointerEvents) occluded=\(occluded)")
    fflush(stdout)
}
RunLoop.main.add(frames, forMode: .common)
RunLoop.main.add(metrics, forMode: .common)
app.run()

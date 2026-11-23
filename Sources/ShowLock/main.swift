import AppKit

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let delegate = ShowLockDelegate()
app.delegate = delegate
app.run()

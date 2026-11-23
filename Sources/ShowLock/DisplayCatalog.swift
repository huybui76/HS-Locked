import AppKit
import CoreGraphics
import ShowLockCore

struct DisplayCatalog {
    let screens: [CGDirectDisplayID: NSScreen]
    let identities: [DisplayIdentity]
    let mirrored: Bool

    init() {
        var screens: [CGDirectDisplayID: NSScreen] = [:]
        var identities: [DisplayIdentity] = []
        for screen in NSScreen.screens {
            guard let id = (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?
                .uint32Value else { continue }
            let uuid = CGDisplayCreateUUIDFromDisplayID(id).map {
                CFUUIDCreateString(nil, $0.takeRetainedValue()) as String
            }
            let localizedName = screen.localizedName.trimmingCharacters(in: .whitespacesAndNewlines)
            let name = localizedName.isEmpty ? "Màn hình ngoài" : localizedName
            let identity = DisplayIdentity(id: id, uuid: uuid, name: name,
                                           width: CGDisplayPixelsWide(id), height: CGDisplayPixelsHigh(id))
            screens[id] = screen
            identities.append(identity)
        }
        self.screens = screens
        self.identities = identities

        var count: UInt32 = 0
        guard CGGetOnlineDisplayList(0, nil, &count) == .success, count > 0 else {
            mirrored = true
            return
        }
        var online = [CGDirectDisplayID](repeating: 0, count: Int(count))
        let status = CGGetOnlineDisplayList(count, &online, &count)
        mirrored = status != .success || online.prefix(Int(count)).contains { CGDisplayIsInMirrorSet($0) != 0 }
    }
}

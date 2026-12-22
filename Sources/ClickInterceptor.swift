import AppKit

/// Watches for clicks on the red button of whitelisted apps and swallows them before the app (or SmartClose) sees them.
/// Runs on its own thread so Tuck's UI can never delay the mouse.
final class ClickInterceptor {
    var onRedButton: ((pid_t) -> Void)?
    private(set) var isRunning = false
    private var tap: CFMachPort?
    private let lock = NSLock()
    private var pids: Set<pid_t> = []
    private var pressed: (pid: pid_t, frame: CGRect)?   // tap thread only

    func setManaged(_ new: Set<pid_t>) { lock.lock(); pids = new; lock.unlock() }

    private var runLoop: CFRunLoop?
    private var source: CFRunLoopSource?
    private var rivals: Set<UInt32> = []
    private var installedAt = Date.distantPast

    /// SmartClose also catches clicks at the hardware (HID) level, and the newest tap at a level goes first.
    /// So Tuck listens there too, and `keepFirst` reinstalls the tap if another app gets in front.
    func start() -> Bool {
        guard !isRunning else { return true }
        guard let new = makeTap() else { return false }
        isRunning = true
        let ready = DispatchSemaphore(value: 0)
        let thread = Thread {
            self.runLoop = CFRunLoopGetCurrent()
            self.install(new)
            ready.signal()
            while true { CFRunLoopRunInMode(.defaultMode, 3600, false) }
        }
        thread.qualityOfService = .userInteractive
        thread.name = "Tuck click tap"
        thread.start()
        ready.wait()
        rivals = Self.otherTaps()
        installedAt = Date()
        return true
    }

    /// Call periodically. Does nothing unless a new click tap has appeared since ours was installed.
    func keepFirst() {
        guard isRunning, let runLoop, Date().timeIntervalSince(installedAt) > 5 else { return }
        let now = Self.otherTaps()
        guard !now.isSubset(of: rivals) else { rivals = now; return }
        guard let new = makeTap() else { return }
        rivals = now
        installedAt = Date()
        CFRunLoopPerformBlock(runLoop, CFRunLoopMode.defaultMode.rawValue) { self.install(new) }
        CFRunLoopWakeUp(runLoop)
        log.notice("reinstalled click tap ahead of a newer one")
    }

    private func makeTap() -> CFMachPort? {
        let mask = CGEventMask(1 << CGEventType.leftMouseDown.rawValue | 1 << CGEventType.leftMouseUp.rawValue)
        return CGEvent.tapCreate(tap: .cghidEventTap, place: .headInsertEventTap, options: .defaultTap,
            eventsOfInterest: mask, callback: { _, type, event, info in
                Unmanaged<ClickInterceptor>.fromOpaque(info!).takeUnretainedValue().handle(type, event)
            }, userInfo: Unmanaged.passUnretained(self).toOpaque())
    }

    /// Tap thread only.
    private func install(_ new: CFMachPort) {
        let oldTap = tap, oldSource = source
        let newSource = CFMachPortCreateRunLoopSource(nil, new, 0)
        CFRunLoopAddSource(CFRunLoopGetCurrent(), newSource, .defaultMode)
        CGEvent.tapEnable(tap: new, enable: true)
        tap = new
        source = newSource
        if let oldSource { CFRunLoopRemoveSource(CFRunLoopGetCurrent(), oldSource, .defaultMode) }
        if let oldTap { CGEvent.tapEnable(tap: oldTap, enable: false); CFMachPortInvalidate(oldTap) }
    }

    /// Enabled taps in other apps that can swallow a click at the HID level.
    private static func otherTaps() -> Set<UInt32> {
        var count: UInt32 = 0
        guard CGGetEventTapList(0, nil, &count) == .success, count > 0 else { return [] }
        var list = [CGEventTapInformation](repeating: CGEventTapInformation(), count: Int(count))
        guard CGGetEventTapList(count, &list, &count) == .success else { return [] }
        let click = CGEventMask(1 << CGEventType.leftMouseDown.rawValue)
        return Set(list.prefix(Int(count)).filter {
            $0.enabled && $0.tapPoint == .cghidEventTap && $0.options == .defaultTap
                && $0.eventsOfInterest & click != 0 && $0.tappingProcess != getpid()
        }.map(\.eventTapID))
    }

    private func handle(_ type: CGEventType, _ event: CGEvent) -> Unmanaged<CGEvent>? {
        let pass = Unmanaged.passUnretained(event)
        switch type {
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            pressed = nil
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return pass
        case .leftMouseDown:
            pressed = nil
            // Holding Option performs a real close.
            guard !event.flags.contains(.maskAlternate), let hit = redButton(at: event.location) else { return pass }
            pressed = hit
            return nil
        case .leftMouseUp:
            guard let hit = pressed else { return pass }
            pressed = nil
            if hit.frame.contains(event.location) {
                DispatchQueue.main.async { self.onRedButton?(hit.pid) }
            }
            return nil
        default: return pass
        }
    }

    private func redButton(at point: CGPoint) -> (pid: pid_t, frame: CGRect)? {
        lock.lock(); let managed = pids; lock.unlock()
        guard !managed.isEmpty,
              let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]]
        else { return nil }
        // Front to back: only the topmost normal window under the pointer counts.
        for window in list where window[kCGWindowLayer as String] as? Int == 0 {
            guard let dict = window[kCGWindowBounds as String] as? NSDictionary,
                  let bounds = CGRect(dictionaryRepresentation: dict), bounds.contains(point),
                  (window[kCGWindowAlpha as String] as? Double ?? 1) > 0,
                  let pid = window[kCGWindowOwnerPID as String] as? pid_t else { continue }
            guard managed.contains(pid), point.y - bounds.minY < 70,
                  let frame = AX.closeButtonFrame(pid: pid, windowBounds: bounds, at: point) else { return nil }
            return (pid, frame)
        }
        return nil
    }
}

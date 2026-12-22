import AppKit
import ApplicationServices

/// Small wrappers over the Accessibility API. Every call has a short timeout so a frozen app can't stall us.
enum AX {
    static func app(_ pid: pid_t) -> AXUIElement {
        let element = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(element, 0.3)
        return element
    }

    static func value(_ element: AXUIElement, _ attribute: String) -> CFTypeRef? {
        var result: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, attribute as CFString, &result) == .success ? result : nil
    }

    static func bool(_ element: AXUIElement, _ attribute: String) -> Bool? { value(element, attribute) as? Bool }

    @discardableResult static func set(_ element: AXUIElement, _ attribute: String, _ value: Bool) -> Bool {
        AXUIElementSetAttributeValue(element, attribute as CFString, value as CFBoolean) == .success
    }

    static func windows(_ app: AXUIElement) -> [AXUIElement] { value(app, kAXWindowsAttribute) as? [AXUIElement] ?? [] }

    static func frame(_ element: AXUIElement) -> CGRect? {
        guard let p = value(element, kAXPositionAttribute), CFGetTypeID(p) == AXValueGetTypeID(),
              let s = value(element, kAXSizeAttribute), CFGetTypeID(s) == AXValueGetTypeID() else { return nil }
        var origin = CGPoint.zero, size = CGSize.zero
        guard AXValueGetValue(p as! AXValue, .cgPoint, &origin), AXValueGetValue(s as! AXValue, .cgSize, &size) else { return nil }
        return CGRect(origin: origin, size: size)
    }

    /// The frame of the enabled red button under `point`, if there is one.
    static func closeButtonFrame(pid: pid_t, windowBounds: CGRect, at point: CGPoint) -> CGRect? {
        let all = windows(app(pid))
        let matching = all.filter { w in
            guard let f = frame(w) else { return false }
            return abs(f.minX - windowBounds.minX) < 3 && abs(f.minY - windowBounds.minY) < 3
        }
        for window in matching.isEmpty ? all : matching {
            guard let raw = value(window, kAXCloseButtonAttribute), CFGetTypeID(raw) == AXUIElementGetTypeID() else { continue }
            let button = raw as! AXUIElement
            guard let f = frame(button)?.insetBy(dx: -2, dy: -2), f.contains(point),
                  bool(button, kAXEnabledAttribute) != false else { continue }
            return f
        }
        return nil
    }
}

import CoreGraphics
import Foundation

/// Built-in display brightness via the private DisplayServices framework
/// (the API the brightness keys use on Apple Silicon). Returns nil from init
/// if the framework or its symbols are missing.
public final class DisplayBrightness: LevelControl, @unchecked Sendable {
    public let name = "brightness"

    private typealias GetFn = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32
    private typealias SetFn = @convention(c) (CGDirectDisplayID, Float) -> Int32

    private let get: GetFn
    private let set: SetFn
    public let display: CGDirectDisplayID

    public init?() {
        guard let handle = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_LAZY),
              let getSym = dlsym(handle, "DisplayServicesGetBrightness"),
              let setSym = dlsym(handle, "DisplayServicesSetBrightness") else { return nil }
        get = unsafeBitCast(getSym, to: GetFn.self)
        set = unsafeBitCast(setSym, to: SetFn.self)
        display = Self.builtInDisplay() ?? CGMainDisplayID()
    }

    public func readLevel() -> Double? {
        var value: Float = 0
        return get(display, &value) == 0 ? Double(value) : nil
    }

    public func writeLevel(_ level: Double) {
        _ = set(display, Float(level))
    }

    private static func builtInDisplay() -> CGDirectDisplayID? {
        var count: UInt32 = 0
        CGGetOnlineDisplayList(0, nil, &count)
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
        CGGetOnlineDisplayList(count, &ids, &count)
        return ids.first { CGDisplayIsBuiltin($0) != 0 }
    }
}

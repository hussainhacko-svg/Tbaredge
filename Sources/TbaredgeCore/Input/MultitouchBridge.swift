@_exported import CMultitouch
import Foundation
import Synchronization

/// A trackpad (or Magic Trackpad) reported by MultitouchSupport.
public struct MultitouchDevice: @unchecked Sendable {
    public let ref: MTDeviceRef
    public let isBuiltIn: Bool
    /// Physical sensor size in millimetres.
    public let widthMM: Double
    public let heightMM: Double
}

/// Passive listener for raw trackpad contacts.
///
/// It only *reads* contact frames; the system keeps receiving every touch, so
/// clicking, scrolling and gestures are untouched. Frames arrive on a private
/// MultitouchSupport thread. The handler gets a buffer that is only valid for
/// the duration of the call and the bridge allocates nothing per frame.
///
/// MultitouchSupport callbacks carry no context pointer, so only one bridge
/// may be running per process.
public final class MultitouchBridge: @unchecked Sendable {
    public typealias Handler = @Sendable (_ device: MultitouchDevice, _ touches: UnsafeBufferPointer<MTTouch>, _ timestamp: Double) -> Void

    public enum Failure: Error, CustomStringConvertible {
        case frameworkUnavailable(String)
        case noDevices
        case alreadyRunning
        public var description: String {
            switch self {
            case .frameworkUnavailable(let why): "MultitouchSupport unavailable: \(why)"
            case .noDevices: "No multitouch devices found"
            case .alreadyRunning: "Another MultitouchBridge is already running"
            }
        }
    }

    private struct Active: Sendable {
        let handler: Handler
        let devices: [MultitouchDevice]
    }
    // Read on the MultitouchSupport thread for every frame, written in start/stop
    // (main thread). The lock is uncontended in practice and allocates nothing.
    private static let active = Mutex<Active?>(nil)

    private let deviceList: CFArray   // keeps device refs alive
    public let devices: [MultitouchDevice]
    private var running: [MultitouchDevice] = []

    public init() throws(Failure) {
        guard CMTLoad() else { throw .frameworkUnavailable(String(cString: CMTLoadError())) }
        guard let list = CMTDeviceCreateList() else { throw .noDevices }
        deviceList = list
        devices = (0..<CFArrayGetCount(list)).compactMap { index in
            guard let raw = CFArrayGetValueAtIndex(list, index) else { return nil }
            let ref = UnsafeMutableRawPointer(mutating: raw)
            var w: Int32 = 0, h: Int32 = 0
            CMTDeviceGetSensorSurfaceDimensions(ref, &w, &h)
            return MultitouchDevice(ref: ref, isBuiltIn: CMTDeviceIsBuiltIn(ref),
                                    widthMM: Double(w) / 100, heightMM: Double(h) / 100)
        }
        guard !devices.isEmpty else { throw .noDevices }
    }

    deinit { stop() }

    /// Starts listening on `devices` (default: the built-in trackpad, else all).
    public func start(devices selected: [MultitouchDevice]? = nil, handler: @escaping Handler) throws(Failure) {
        let targets = selected ?? {
            let builtIn = devices.filter(\.isBuiltIn)
            return builtIn.isEmpty ? devices : builtIn
        }()
        let claimed = Self.active.withLock { active -> Bool in
            guard active == nil else { return false }
            active = Active(handler: handler, devices: targets)
            return true
        }
        guard claimed else { throw .alreadyRunning }
        for device in targets {
            CMTRegisterContactFrameCallback(device.ref, Self.frameCallback)
            CMTDeviceStart(device.ref)
        }
        running = targets
    }

    public func stop() {
        guard !running.isEmpty else { return }
        for device in running {
            CMTUnregisterContactFrameCallback(device.ref, Self.frameCallback)
            CMTDeviceStop(device.ref)
        }
        running = []
        Self.active.withLock { $0 = nil }
    }

    private static let frameCallback: MTContactCallbackFunction = { deviceRef, touches, count, timestamp, _ in
        let target = MultitouchBridge.active.withLock { active -> (Handler, MultitouchDevice)? in
            guard let active, let device = active.devices.first(where: { $0.ref == deviceRef }) else { return nil }
            return (active.handler, device)
        }
        guard let (handler, device) = target else { return 0 }
        let buffer = UnsafeBufferPointer(start: touches, count: Int(max(count, 0)))
        handler(device, buffer, timestamp)
        return 0
    }
}

public extension MTTouch {
    /// True while the finger is physically on the surface.
    var isTouching: Bool {
        state == MTTouchStateMakeTouch || state == MTTouchStateTouching
    }
    /// True on the frame the finger leaves (or is lost).
    var isEnding: Bool {
        state == MTTouchStateBreakTouch || state == MTTouchStateLingerInRange
            || state == MTTouchStateOutOfRange || state == MTTouchStateNotTracking
    }
}

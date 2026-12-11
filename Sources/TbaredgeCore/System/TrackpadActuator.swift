import CMultitouch
import Foundation

/// Drives the trackpad's Taptic Engine directly through MultitouchSupport's
/// actuator. Unlike NSHapticFeedbackManager it does not depend on which app is
/// active or on cursor movement (the cursor is held still during a slide).
/// `init?` returns nil when the symbols are missing or the actuator won't open.
public final class TrackpadActuator: @unchecked Sendable {
    private let actuator: CFTypeRef
    public let deviceID: UInt64

    public init?(deviceID: UInt64) {
        guard deviceID != 0, CMTActuatorAvailable(),
              let actuator = CMTActuatorCreateFromDeviceID(deviceID),
              CMTActuatorOpen(actuator) == 0 else { return nil }
        self.actuator = actuator
        self.deviceID = deviceID
    }

    /// The built-in trackpad's actuator, if it has one.
    public convenience init?(device: MultitouchDevice) {
        var id: UInt64 = 0
        guard CMTDeviceGetDeviceID(device.ref, &id) else { return nil }
        self.init(deviceID: id)
    }

    deinit { _ = CMTActuatorClose(actuator) }

    /// Fires one actuation. Returns the IOReturn code (0 = success). No allocation.
    @discardableResult
    public func actuate(_ actuationID: Int32, _ unknown1: UInt32 = 0, _ unknown2: Float = 0, _ unknown3: Float = 2) -> Int32 {
        CMTActuatorActuate(actuator, actuationID, unknown1, unknown2, unknown3)
    }
}

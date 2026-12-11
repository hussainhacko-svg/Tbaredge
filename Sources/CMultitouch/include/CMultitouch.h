// Declarations for Apple's private MultitouchSupport.framework.
// The framework is loaded at runtime with dlopen (it has no SDK stub to link
// against), so every entry point is reached through the CMT* wrappers below.
// Layout matches the widely used reverse-engineered definition (96 bytes on 64-bit).
#pragma once

#include <stdbool.h>
#include <stdint.h>
#include <CoreFoundation/CoreFoundation.h>

typedef struct { float x, y; } MTPoint;
typedef struct { MTPoint position, velocity; } MTVector;

typedef enum : int32_t {
    MTTouchStateNotTracking   = 0,
    MTTouchStateStartInRange  = 1,
    MTTouchStateHoverInRange  = 2,
    MTTouchStateMakeTouch     = 3,
    MTTouchStateTouching      = 4,
    MTTouchStateBreakTouch    = 5,
    MTTouchStateLingerInRange = 6,
    MTTouchStateOutOfRange    = 7,
} MTTouchState;

typedef struct {
    int32_t  frame;
    double   timestamp;
    int32_t  pathIndex;     // stable id for one finger for the life of the contact
    MTTouchState state;
    int32_t  fingerID;
    int32_t  handID;
    MTVector normalized;    // position 0...1 on both axes, velocity per second
    float    zTotal;        // contact "size": grows with contact area / pressure
    int32_t  field9;
    float    angle;         // radians
    float    majorAxis;     // ellipse axes of the contact
    float    minorAxis;
    MTVector absolute;
    int32_t  field14;
    int32_t  field15;
    float    zDensity;
} MTTouch;

typedef void *MTDeviceRef;
typedef int (*MTContactCallbackFunction)(MTDeviceRef device, const MTTouch *touches,
                                         int32_t count, double timestamp, int32_t frame);

/// Loads the framework and resolves all symbols. Safe to call repeatedly.
bool CMTLoad(void);
/// Human-readable reason when CMTLoad() returned false.
const char *CMTLoadError(void);

CFArrayRef CMTDeviceCreateList(void) CF_RETURNS_RETAINED;
bool CMTDeviceIsBuiltIn(MTDeviceRef device);
/// Physical sensor size in 1/100 mm.
void CMTDeviceGetSensorSurfaceDimensions(MTDeviceRef device, int32_t *width, int32_t *height);
void CMTRegisterContactFrameCallback(MTDeviceRef device, MTContactCallbackFunction callback);
void CMTUnregisterContactFrameCallback(MTDeviceRef device, MTContactCallbackFunction callback);
void CMTDeviceStart(MTDeviceRef device);
void CMTDeviceStop(MTDeviceRef device);

// MARK: Optional: haptic actuator (Taptic Engine) and device id.
// These do not affect CMTLoad(): each wrapper fails cleanly when its symbol
// is missing. Return codes are IOReturn (0 = success).

typedef CFTypeRef MTActuatorRef;

/// True when every actuator symbol resolved (call after CMTLoad()).
bool CMTActuatorAvailable(void);
/// The device's Multitouch ID (same as the "Multitouch ID" IORegistry property).
bool CMTDeviceGetDeviceID(MTDeviceRef device, uint64_t *deviceID);
MTActuatorRef CMTActuatorCreateFromDeviceID(uint64_t deviceID) CF_RETURNS_RETAINED;
int32_t CMTActuatorOpen(MTActuatorRef actuator);
int32_t CMTActuatorClose(MTActuatorRef actuator);
int32_t CMTActuatorActuate(MTActuatorRef actuator, int32_t actuationID,
                           uint32_t unknown1, float unknown2, float unknown3);

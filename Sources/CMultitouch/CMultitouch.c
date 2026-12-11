#include "CMultitouch.h"
#include <dlfcn.h>
#include <stddef.h>

_Static_assert(sizeof(MTTouch) == 96, "MTTouch layout drifted");

static const char *kFrameworkPath =
    "/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport";

static CFMutableArrayRef (*p_MTDeviceCreateList)(void);
static bool (*p_MTDeviceIsBuiltIn)(MTDeviceRef);
static int  (*p_MTDeviceGetSensorSurfaceDimensions)(MTDeviceRef, int32_t *, int32_t *);
static void (*p_MTRegisterContactFrameCallback)(MTDeviceRef, MTContactCallbackFunction);
static void (*p_MTUnregisterContactFrameCallback)(MTDeviceRef, MTContactCallbackFunction);
static int  (*p_MTDeviceStart)(MTDeviceRef, int32_t);
static int  (*p_MTDeviceStop)(MTDeviceRef);

static bool gLoaded = false;
static const char *gError = NULL;

#define RESOLVE(name)                                           \
    p_##name = dlsym(handle, #name);                            \
    if (!p_##name) { gError = "missing symbol " #name; return false; }

bool CMTLoad(void) {
    if (gLoaded) return true;
    void *handle = dlopen(kFrameworkPath, RTLD_LAZY | RTLD_LOCAL);
    if (!handle) { gError = dlerror(); return false; }
    RESOLVE(MTDeviceCreateList)
    RESOLVE(MTDeviceIsBuiltIn)
    RESOLVE(MTDeviceGetSensorSurfaceDimensions)
    RESOLVE(MTRegisterContactFrameCallback)
    RESOLVE(MTUnregisterContactFrameCallback)
    RESOLVE(MTDeviceStart)
    RESOLVE(MTDeviceStop)
    gLoaded = true;
    return true;
}

const char *CMTLoadError(void) { return gError ? gError : "unknown error"; }

CFArrayRef CMTDeviceCreateList(void) { return p_MTDeviceCreateList(); }
bool CMTDeviceIsBuiltIn(MTDeviceRef d) { return p_MTDeviceIsBuiltIn(d); }
void CMTDeviceGetSensorSurfaceDimensions(MTDeviceRef d, int32_t *w, int32_t *h) {
    *w = 0; *h = 0;
    p_MTDeviceGetSensorSurfaceDimensions(d, w, h);
}
void CMTRegisterContactFrameCallback(MTDeviceRef d, MTContactCallbackFunction cb) {
    p_MTRegisterContactFrameCallback(d, cb);
}
void CMTUnregisterContactFrameCallback(MTDeviceRef d, MTContactCallbackFunction cb) {
    p_MTUnregisterContactFrameCallback(d, cb);
}
void CMTDeviceStart(MTDeviceRef d) { p_MTDeviceStart(d, 0); }
void CMTDeviceStop(MTDeviceRef d) { p_MTDeviceStop(d); }

// MARK: Optional actuator symbols

static int32_t (*p_MTDeviceGetDeviceID)(MTDeviceRef, uint64_t *);
static CFTypeRef (*p_MTActuatorCreateFromDeviceID)(uint64_t);
static int32_t (*p_MTActuatorOpen)(CFTypeRef);
static int32_t (*p_MTActuatorClose)(CFTypeRef);
static int32_t (*p_MTActuatorActuate)(CFTypeRef, int32_t, uint32_t, float, float);
static int gActuatorState = 0;   // 0 unknown, 1 available, -1 missing

bool CMTActuatorAvailable(void) {
    if (gActuatorState != 0) return gActuatorState > 0;
    void *handle = dlopen(kFrameworkPath, RTLD_LAZY | RTLD_LOCAL);
    if (handle) {
        p_MTDeviceGetDeviceID = dlsym(handle, "MTDeviceGetDeviceID");
        p_MTActuatorCreateFromDeviceID = dlsym(handle, "MTActuatorCreateFromDeviceID");
        p_MTActuatorOpen = dlsym(handle, "MTActuatorOpen");
        p_MTActuatorClose = dlsym(handle, "MTActuatorClose");
        p_MTActuatorActuate = dlsym(handle, "MTActuatorActuate");
    }
    bool ok = handle && p_MTDeviceGetDeviceID && p_MTActuatorCreateFromDeviceID
        && p_MTActuatorOpen && p_MTActuatorClose && p_MTActuatorActuate;
    gActuatorState = ok ? 1 : -1;
    return ok;
}

bool CMTDeviceGetDeviceID(MTDeviceRef d, uint64_t *deviceID) {
    *deviceID = 0;
    if (!CMTActuatorAvailable()) return false;
    return p_MTDeviceGetDeviceID(d, deviceID) == 0 && *deviceID != 0;
}

CFTypeRef CMTActuatorCreateFromDeviceID(uint64_t deviceID) {
    return CMTActuatorAvailable() ? p_MTActuatorCreateFromDeviceID(deviceID) : NULL;
}
int32_t CMTActuatorOpen(CFTypeRef a) { return CMTActuatorAvailable() ? p_MTActuatorOpen(a) : -1; }
int32_t CMTActuatorClose(CFTypeRef a) { return CMTActuatorAvailable() ? p_MTActuatorClose(a) : -1; }
int32_t CMTActuatorActuate(CFTypeRef a, int32_t id, uint32_t u1, float u2, float u3) {
    return CMTActuatorAvailable() ? p_MTActuatorActuate(a, id, u1, u2, u3) : -1;
}

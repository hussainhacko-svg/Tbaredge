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

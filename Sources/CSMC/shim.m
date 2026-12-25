#import "shim.h"
#include <dlfcn.h>
#include <objc/message.h>
#include <unistd.h>
#import <IOKit/IOKitLib.h>
#import <IOKit/graphics/IOGraphicsLib.h>
#import <IOKit/hidsystem/IOHIDLib.h>
#import <IOKit/hidsystem/IOHIDParameter.h>
static void *lib(const char *p) { return dlopen(p, RTLD_NOW); }
#define PF "/System/Library/PrivateFrameworks/"
static void *ds(const char *s) { static void *h; if (!h) h = lib(PF "DisplayServices.framework/DisplayServices"); return h ? dlsym(h, s) : 0; }
static void *mr(const char *s) { static void *h; if (!h) h = lib(PF "MediaRemote.framework/MediaRemote"); return h ? dlsym(h, s) : 0; }
static void *sl(const char *s) { static void *h; if (!h) h = lib(PF "SkyLight.framework/SkyLight"); return h ? dlsym(h, s) : 0; }

bool onset_display_get(CGDirectDisplayID d, float *v) {
    int (*f)(CGDirectDisplayID, float *) = ds("DisplayServicesGetBrightness"); return f && f(d, v) == 0;
}
bool onset_display_set(CGDirectDisplayID d, float v) {
    int (*f)(CGDirectDisplayID, float) = ds("DisplayServicesSetBrightness"); return f && f(d, v) == 0;
}
static id kbd(unsigned long long *kid) {
    static id c; static unsigned long long k; static dispatch_once_t once;
    dispatch_once(&once, ^{
        lib(PF "CoreBrightness.framework/CoreBrightness");
        id x = [[NSClassFromString(@"KeyboardBrightnessClient") alloc] init];
        SEL ids = NSSelectorFromString(@"copyKeyboardBacklightIDs");
        if ([x respondsToSelector:ids] && [x respondsToSelector:NSSelectorFromString(@"setBrightness:forKeyboard:")]) {
            NSArray *a = ((id (*)(id, SEL))objc_msgSend)(x, ids);
            if (a.count) { k = [a.firstObject unsignedLongLongValue]; c = x; }
        }
    });
    *kid = k; return c;
}
bool onset_kbd_get(float *v) {
    unsigned long long k; id c = kbd(&k); if (!c) return false;
    *v = ((float (*)(id, SEL, unsigned long long))objc_msgSend)(c, NSSelectorFromString(@"brightnessForKeyboard:"), k); return true;
}
bool onset_kbd_set(float v) {
    unsigned long long k; id c = kbd(&k); if (!c) return false;
    return ((BOOL (*)(id, SEL, float, unsigned long long))objc_msgSend)(c, NSSelectorFromString(@"setBrightness:forKeyboard:"), v, k);
}
bool onset_media_command(int cmd) { bool (*f)(int, CFDictionaryRef) = mr("MRMediaRemoteSendCommand"); return f && f(cmd, NULL); }
void onset_media_seek(double s) { void (*f)(double) = mr("MRMediaRemoteSetElapsedTime"); if (f) f(s); }

bool onset_dark_get(void) { bool (*f)(void) = sl("SLSGetAppearanceThemeLegacy"); return f && f(); }
void onset_dark_set(bool on) { void (*f)(bool) = sl("SLSSetAppearanceThemeLegacy"); if (f) f(on); }

bool onset_raise_above_lock(int win) {
    int (*cid)(void) = sl("SLSMainConnectionID");
    int (*mk)(int, int, int) = sl("SLSSpaceCreate");
    int (*lvl)(int, int, int) = sl("SLSSpaceSetAbsoluteLevel");
    int (*show)(int, CFArrayRef) = sl("SLSShowSpaces");
    int (*add)(int, int, CFArrayRef, int) = sl("SLSSpaceAddWindowsAndRemoveFromSpaces");
    if (!cid || !mk || !lvl || !show || !add || win <= 0) return false;
    static int space = 0; int c = cid();
    if (!space) {
        space = mk(c, 1, 0); if (!space) return false;
        lvl(c, space, 400);
        show(c, (__bridge CFArrayRef)@[@(space)]);
    }
    return add(c, space, (__bridge CFArrayRef)@[@(win)], 7) == 0;
}

bool onset_windows_open(CFArrayRef wins) {
    int (*cid)(void) = sl("SLSMainConnectionID"); CFArrayRef (*f)(int, int, CFArrayRef) = sl("SLSCopySpacesForWindows");
    if (!cid || !f) return true;
    if (!wins || !CFArrayGetCount(wins)) return false;
    CFArrayRef a = f(cid(), 7, wins); if (!a) return true;
    bool on = CFArrayGetCount(a) > 0; CFRelease(a); return on;
}
CGWindowID onset_window_id(AXUIElementRef w) {
    static AXError (*f)(AXUIElementRef, CGWindowID *); static dispatch_once_t once;
    dispatch_once(&once, ^{ f = dlsym(RTLD_DEFAULT, "_AXUIElementGetWindow"); });
    CGWindowID n = 0; return f && f(w, &n) == kAXErrorSuccess ? n : 0;
}

// Trackpad fingers, from the framework macOS itself uses. Everything is looked up while running, so a missing piece only turns the feature off.
typedef struct { int32_t frame; double time; int32_t id, state, a, b; float x, y, vx, vy, size; int32_t c; float angle, major, minor, ax, ay, avx, avy; int32_t d, e; float density; } Finger;
typedef void *TouchDevice;
typedef int (*TouchCallback)(TouchDevice, Finger *, int, double, int);
static void *mt(const char *s) { static void *h; if (!h) h = lib(PF "MultitouchSupport.framework/MultitouchSupport"); return h ? dlsym(h, s) : 0; }
static CFArrayRef touchDevices; static onset_touch_fn touchFn;
static int touched(TouchDevice d, Finger *f, int n, double t, int frame) {
    float x = 0, y = 0; int k = n < 5 ? n : 5; for (int i = 0; i < k; i++) { x += f[i].x; y += f[i].y; }
    if (touchFn) touchFn(n, k ? x / k : 0, k ? y / k : 0, t); return 0;
}
bool onset_touch_start(onset_touch_fn f) {
    CFArrayRef (*list)(void) = mt("MTDeviceCreateList"); void (*reg)(TouchDevice, TouchCallback) = mt("MTRegisterContactFrameCallback"); int (*go)(TouchDevice, int) = mt("MTDeviceStart");
    if (!list || !reg || !go || touchDevices) return false;
    touchDevices = list(); if (!touchDevices || !CFArrayGetCount(touchDevices)) { if (touchDevices) CFRelease(touchDevices); touchDevices = 0; return false; }
    touchFn = f; for (CFIndex i = 0; i < CFArrayGetCount(touchDevices); i++) { TouchDevice d = (TouchDevice)CFArrayGetValueAtIndex(touchDevices, i); reg(d, touched); go(d, 0); }
    return true;
}
void onset_touch_stop(void) {
    void (*un)(TouchDevice, TouchCallback) = mt("MTUnregisterContactFrameCallback"); int (*halt)(TouchDevice) = mt("MTDeviceStop"); touchFn = 0; if (!touchDevices) return;
    for (CFIndex i = 0; i < CFArrayGetCount(touchDevices); i++) { TouchDevice d = (TouchDevice)CFArrayGetValueAtIndex(touchDevices, i); if (un) un(d, touched); if (halt) halt(d); }
    CFRelease(touchDevices); touchDevices = 0;
}

void onset_mouse_linear(bool on) {
    CFTypeRef (*make)(CFAllocatorRef) = dlsym(RTLD_DEFAULT, "IOHIDEventSystemClientCreateSimpleClient"); Boolean (*set)(CFTypeRef, CFStringRef, CFTypeRef) = dlsym(RTLD_DEFAULT, "IOHIDEventSystemClientSetProperty");
    if (!make || !set) return; CFTypeRef c = make(kCFAllocatorDefault); if (!c) return;
    set(c, CFSTR("HIDUseLinearScalingMouseAcceleration"), (__bridge CFTypeRef)@(on ? 1 : 0)); CFRelease(c);
}
void onset_caps_toggle(void) {
    io_service_t s = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching(kIOHIDSystemClass)); if (!s) return;
    io_connect_t c = 0; if (IOServiceOpen(s, mach_task_self(), kIOHIDParamConnectType, &c) == KERN_SUCCESS) { bool on = false; IOHIDGetModifierLockState(c, kIOHIDCapsLockState, &on); IOHIDSetModifierLockState(c, kIOHIDCapsLockState, !on); IOServiceClose(c); }
    IOObjectRelease(s);
}

// External monitors. Apple silicon and Intel reach them in different ways.
#if defined(__arm64__)
static CFTypeRef monitorService(CGDirectDisplayID d) {
    CFTypeRef (*make)(CFAllocatorRef, io_service_t) = dlsym(RTLD_DEFAULT, "IOAVServiceCreateWithService"); if (!make) return 0;
    CFDictionaryRef (*infoOf)(CGDirectDisplayID) = 0; static void *cd; if (!cd) cd = lib("/System/Library/Frameworks/CoreDisplay.framework/CoreDisplay"); if (cd) infoOf = dlsym(cd, "CoreDisplay_DisplayCreateInfoDictionary");
    NSDictionary *info = infoOf ? CFBridgingRelease(infoOf(d)) : nil; NSString *where = info[@"IODisplayLocation"]; if (!where.length) return 0;
    io_iterator_t it = 0; CFTypeRef found = 0; bool here = false;
    if (IORegistryEntryCreateIterator(IORegistryGetRootEntry(kIOMainPortDefault), kIOServicePlane, kIORegistryIterateRecursively, &it) != KERN_SUCCESS) return 0;
    for (io_registry_entry_t e; !found && (e = IOIteratorNext(it)); IOObjectRelease(e)) {
        io_name_t n; if (IORegistryEntryGetName(e, n) != KERN_SUCCESS) continue;
        if (strstr(n, "AppleCLCD2") || strstr(n, "IOMobileFramebufferShim")) { io_string_t p; here = IORegistryEntryGetPath(e, kIOServicePlane, p) == KERN_SUCCESS && [where isEqualToString:@(p)]; }
        else if (here && !strcmp(n, "DCPAVServiceProxy")) { NSString *l = CFBridgingRelease(IORegistryEntryCreateCFProperty(e, CFSTR("Location"), kCFAllocatorDefault, 0)); if ([l isEqual:@"External"]) found = make(kCFAllocatorDefault, e); }
    }
    IOObjectRelease(it); return found;
}
static bool ddc_send(CFTypeRef s, uint8_t *b, uint32_t n) { IOReturn (*w)(CFTypeRef, uint32_t, uint32_t, void *, uint32_t) = dlsym(RTLD_DEFAULT, "IOAVServiceWriteI2C"); bool ok = false; for (int i = 0; w && i < 2; i++) { usleep(10000); ok = w(s, 0x37, 0x51, b, n) == 0 || ok; } return ok; }
bool onset_monitor_set(CGDirectDisplayID d, uint8_t code, uint16_t v) {
    CFTypeRef s = monitorService(d); if (!s) return false;
    uint8_t b[6] = { 0x84, 0x03, code, v >> 8, v & 255, 0 }; b[5] = 0x6E ^ 0x51 ^ b[0] ^ b[1] ^ b[2] ^ b[3] ^ b[4]; bool ok = ddc_send(s, b, 6); CFRelease(s); return ok;
}
bool onset_monitor_get(CGDirectDisplayID d, uint8_t code, uint16_t *v, uint16_t *top) {
    CFTypeRef s = monitorService(d); if (!s) return false; IOReturn (*r)(CFTypeRef, uint32_t, uint32_t, void *, uint32_t) = dlsym(RTLD_DEFAULT, "IOAVServiceReadI2C");
    uint8_t b[4] = { 0x82, 0x01, code, 0 }, a[11] = { 0 }; b[3] = 0x6E ^ b[0] ^ b[1] ^ b[2]; bool ok = false;
    for (int i = 0; r && i < 3 && !ok; i++) { if (!ddc_send(s, b, 4)) continue; usleep(50000); if (r(s, 0x37, 0, a, 11) != 0) continue; uint8_t c = 0x50; for (int j = 0; j < 10; j++) c ^= a[j]; ok = c == a[10] && a[4] == code; }
    CFRelease(s); if (ok) { *top = a[6] << 8 | a[7]; *v = a[8] << 8 | a[9]; } return ok;
}
#else
#import <IOKit/i2c/IOI2CInterface.h>
static io_service_t frameBuffer(CGDirectDisplayID d) {
    int (*f)(CGDirectDisplayID, io_service_t *) = dlsym(RTLD_DEFAULT, "CGSServiceForDisplayNumber"); io_service_t s = 0; if (f) f(d, &s); if (s) { IOObjectRetain(s); return s; }
    io_iterator_t it = 0; if (IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOFramebuffer"), &it) != KERN_SUCCESS) return 0;
    for (io_service_t e; (e = IOIteratorNext(it)); IOObjectRelease(e)) {
        NSDictionary *i = CFBridgingRelease(IODisplayCreateInfoDictionary(e, kIODisplayOnlyPreferredName));
        if ([i[@kDisplayVendorID] unsignedIntValue] == CGDisplayVendorNumber(d) && [i[@kDisplayProductID] unsignedIntValue] == CGDisplayModelNumber(d) && [i[@kDisplaySerialNumber] unsignedIntValue] == CGDisplaySerialNumber(d)) { IOObjectRelease(it); return e; }
    }
    IOObjectRelease(it); return 0;
}
static bool talk(CGDirectDisplayID d, uint8_t *out, uint32_t n, uint8_t *in, uint32_t m) {
    io_service_t fb = frameBuffer(d); if (!fb) return false; bool ok = false; IOItemCount count = 0;
    if (IOFBGetI2CInterfaceCount(fb, &count) == KERN_SUCCESS) for (IOItemCount i = 0; i < count && !ok; i++) {
        io_service_t s = 0; IOI2CConnectRef c = 0; if (IOFBCopyI2CInterfaceForBus(fb, i, &s) != KERN_SUCCESS) continue;
        if (IOI2CInterfaceOpen(s, kNilOptions, &c) == KERN_SUCCESS) {
            IOI2CRequest q; bzero(&q, sizeof q); q.sendAddress = 0x6E; q.sendTransactionType = kIOI2CSimpleTransactionType; q.sendBuffer = (vm_address_t)out; q.sendBytes = n;
            if (in) { q.minReplyDelay = 50 * 1000 * 1000; q.replyAddress = 0x6F; q.replySubAddress = 0x51; q.replyTransactionType = kIOI2CDDCciReplyTransactionType; q.replyBuffer = (vm_address_t)in; q.replyBytes = m; }
            ok = IOI2CSendRequest(c, kNilOptions, &q) == KERN_SUCCESS && q.result == KERN_SUCCESS; IOI2CInterfaceClose(c, kNilOptions);
        }
        IOObjectRelease(s);
    }
    IOObjectRelease(fb); return ok;
}
bool onset_monitor_set(CGDirectDisplayID d, uint8_t code, uint16_t v) { uint8_t b[7] = { 0x51, 0x84, 0x03, code, v >> 8, v & 255, 0 }; b[6] = 0x6E ^ b[0] ^ b[1] ^ b[2] ^ b[3] ^ b[4] ^ b[5]; return talk(d, b, 7, 0, 0); }
bool onset_monitor_get(CGDirectDisplayID d, uint8_t code, uint16_t *v, uint16_t *top) {
    uint8_t b[5] = { 0x51, 0x82, 0x01, code, 0 }, a[11] = { 0 }; b[4] = 0x6E ^ b[0] ^ b[1] ^ b[2] ^ b[3]; if (!talk(d, b, 5, a, 11) || a[2] != 2 || a[4] != code) return false;
    *top = a[6] << 8 | a[7]; *v = a[8] << 8 | a[9]; return true;
}
#endif

bool onset_bluetooth_get(void) { int (*f)(void) = dlsym(RTLD_DEFAULT, "IOBluetoothPreferenceGetControllerPowerState"); return f && f() == 1; }
void onset_bluetooth_set(bool on) { void (*f)(int) = dlsym(RTLD_DEFAULT, "IOBluetoothPreferenceSetControllerPowerState"); if (f) f(on); }
static void *locker(void) { static void *h; if (!h) h = lib(PF "login.framework/login"); return h ? dlsym(h, "SACLockScreenImmediate") : 0; }
void onset_lock_screen(void) { void (*f)(void) = locker(); if (f) f(); }
bool onset_can_lock(void) { return locker() != 0; }
bool onset_display_apart(CGDirectDisplayID d, bool off) {
    CGError (*f)(CGDisplayConfigRef, CGDirectDisplayID, bool) = sl("SLSConfigureDisplayEnabled"); if (!f) f = sl("CGSConfigureDisplayEnabled");
    CGDisplayConfigRef c; if (!f || CGBeginDisplayConfiguration(&c) != kCGErrorSuccess) return false;
    if (f(c, d, !off) != kCGErrorSuccess) { CGCancelDisplayConfiguration(c); return false; }
    return CGCompleteDisplayConfiguration(c, kCGConfigureForSession) == kCGErrorSuccess;
}

static SEL far(void) { return NSSelectorFromString(@"computeDistance:withDistanceFunction:error:"); }
bool onset_can_know_faces(void) {
    Class r = NSClassFromString(@"VNCreateFaceprintRequest"), p = NSClassFromString(@"VNFaceprint");
    return [r instancesRespondToSelector:NSSelectorFromString(@"setInputFaceObservations:")] && [VNFaceObservation instancesRespondToSelector:NSSelectorFromString(@"faceprint")] && [p instancesRespondToSelector:far()] && [p conformsToProtocol:@protocol(NSSecureCoding)];
}
NSData *onset_face_print(CGImageRef c, CVPixelBufferRef b, VNFaceObservation *face) {
    if (!onset_can_know_faces() || (!c && !b)) return nil;
    @try {
        VNRequest *r = [NSClassFromString(@"VNCreateFaceprintRequest") new]; ((void (*)(id, SEL, id))objc_msgSend)(r, NSSelectorFromString(@"setInputFaceObservations:"), @[face]);
        VNImageRequestHandler *h = c ? [[VNImageRequestHandler alloc] initWithCGImage:c options:@{}] : [[VNImageRequestHandler alloc] initWithCVPixelBuffer:b options:@{}];
        if (![h performRequests:@[r] error:nil]) return nil;
        id p = ((id (*)(id, SEL))objc_msgSend)(r.results.firstObject, NSSelectorFromString(@"faceprint")); return p ? [NSKeyedArchiver archivedDataWithRootObject:p requiringSecureCoding:YES error:nil] : nil;
    } @catch (NSException *e) { return nil; }
}
static id printed(NSData *d) {
    static NSCache *kept; static dispatch_once_t once; dispatch_once(&once, ^{ kept = [NSCache new]; kept.countLimit = 64; });
    id p = [kept objectForKey:d]; if (!p) { p = [NSKeyedUnarchiver unarchivedObjectOfClass:NSClassFromString(@"VNFaceprint") fromData:d error:nil]; if (p) [kept setObject:p forKey:d]; } return p;
}
float onset_face_far(NSData *a, NSData *b) {
    if (!onset_can_know_faces()) return -1;
    @try { id x = printed(a), y = printed(b); if (!x || !y) return -1; id n = ((id (*)(id, SEL, id, unsigned long, NSError **))objc_msgSend)(x, far(), y, 0, NULL); return [n isKindOfClass:NSNumber.class] ? [n floatValue] : -1; } @catch (NSException *e) { return -1; }
}

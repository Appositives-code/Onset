#import "shim.h"
#include <dlfcn.h>
#include <objc/message.h>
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

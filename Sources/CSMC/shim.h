#ifndef ONSET_SHIM_H
#define ONSET_SHIM_H
#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import <ApplicationServices/ApplicationServices.h>
#import <Vision/Vision.h>
#import "smc.h"
#pragma clang diagnostic ignored "-Wnullability-completeness"
/// AirDrop's own list of who is nearby. Undocumented, so every part is looked up first and `onset_air_ready` says whether all of them are there.
bool onset_air_ready(void);
void onset_air_look(void (^_Nullable found)(NSArray<NSDictionary<NSString *, NSString *> *> *_Nonnull people));
/// Sends to someone from that list. `state`: 0 waiting for them, 1 on its way, 2 done, 3 didn't work or was declined.
bool onset_air_send(NSString *_Nonnull person, NSArray<NSURL *> *_Nonnull files, void (^_Nonnull told)(int state, double share));
void onset_air_cancel(NSString *_Nonnull person);
/// For the self tests: plays four endings (sent, declined, failed, stopped) to the code that listens, with transfers that never start. Gives the last state of each.
NSArray<NSNumber *> *_Nonnull onset_air_rehearse(void);
bool  onset_display_get(CGDirectDisplayID d, float *v);
bool  onset_display_set(CGDirectDisplayID d, float v);
bool  onset_kbd_get(float *v);
bool  onset_kbd_set(float v);
bool  onset_media_command(int cmd);
void  onset_media_seek(double seconds);
bool  onset_dark_get(void);
void  onset_dark_set(bool on);
/// Puts a window in a space drawn above the Lock Screen. Returns false if unsupported.
bool  onset_raise_above_lock(int windowNumber);
/// Whether any of these windows is open on some desktop, in view or not. Closed windows are on none. Says yes when macOS can't tell.
bool  onset_windows_open(CFArrayRef windowNumbers);
/// The number macOS uses for a window, or 0.
CGWindowID onset_window_id(AXUIElementRef w);
/// Reports how many fingers rest on any trackpad, with the average position of the first few.
typedef void (*onset_touch_fn)(int fingers, float x, float y, double time);
bool  onset_touch_start(onset_touch_fn f);
void  onset_touch_stop(void);
void  onset_mouse_linear(bool on);
void  onset_caps_toggle(void);
/// Talks to an external monitor over its cable. `code` is the standard control number: 0x10 brightness, 0x62 volume, 0x8D mute.
bool  onset_monitor_set(CGDirectDisplayID d, uint8_t code, uint16_t value);
bool  onset_monitor_get(CGDirectDisplayID d, uint8_t code, uint16_t *value, uint16_t *top);
bool  onset_bluetooth_get(void);
void  onset_bluetooth_set(bool on);
void  onset_lock_screen(void);
bool  onset_can_lock(void);
/// Turns a face into numbers that say who it is, with a part of Vision that Apple hasn't published. Nothing when this macOS has no such part.
bool  onset_can_know_faces(void);
NSData *_Nullable onset_face_print(CGImageRef _Nullable picture, CVPixelBufferRef _Nullable frame, VNFaceObservation *_Nonnull face);
/// How far apart two faces are. The same person stays near 0. Below 0 means they can't be compared.
float onset_face_far(NSData *_Nonnull a, NSData *_Nonnull b);
/// Disconnects one display, or brings it back. macOS keeps it off even after the app has gone, so something has to bring it back.
bool  onset_display_apart(CGDirectDisplayID d, bool off);
/// Counters shared with the audio thread.
static inline int64_t onset_load(const int64_t *p) { return __atomic_load_n(p, __ATOMIC_ACQUIRE); }
static inline void onset_store(int64_t *p, int64_t v) { __atomic_store_n(p, v, __ATOMIC_RELEASE); }

// Secrets that versions before 3.0.3 kept without the key keeper. macOS may refuse, but it never puts up a window for these.
#import "../Key/key.h"
NSData *_Nullable onset_old_secret(NSString *_Nonnull name);
void onset_drop_old_secret(NSString *_Nonnull name);
#endif

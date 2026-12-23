#ifndef ONSET_SHIM_H
#define ONSET_SHIM_H
#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import <ApplicationServices/ApplicationServices.h>
#import "smc.h"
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
#endif

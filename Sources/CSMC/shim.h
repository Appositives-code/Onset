#ifndef ONSET_SHIM_H
#define ONSET_SHIM_H
#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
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
#endif

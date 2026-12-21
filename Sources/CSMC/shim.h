#ifndef TIDE_SHIM_H
#define TIDE_SHIM_H
#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import "smc.h"
bool  tide_display_get(CGDirectDisplayID d, float *v);
bool  tide_display_set(CGDirectDisplayID d, float v);
bool  tide_kbd_get(float *v);
bool  tide_kbd_set(float v);
bool  tide_media_command(int cmd);
void  tide_media_seek(double seconds);
bool  tide_dark_get(void);
void  tide_dark_set(bool on);
/// Puts a window in a space drawn above the Lock Screen. Returns false if unsupported.
bool  tide_raise_above_lock(int windowNumber);
#endif

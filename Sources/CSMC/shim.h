#ifndef ONSET_SHIM_H
#define ONSET_SHIM_H
#import <Foundation/Foundation.h>
#import <AVFAudio/AVFAudio.h>
#import <CoreGraphics/CoreGraphics.h>
#import <ApplicationServices/ApplicationServices.h>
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
bool  onset_media_command(int cmd);
void  onset_media_seek(double seconds);
bool  onset_dark_get(void);
void  onset_dark_set(bool on);
/// Puts a window in a space drawn above the Lock Screen. Returns false if unsupported.
bool  onset_raise_above_lock(int windowNumber);
/// The number macOS uses for a window, or 0.
CGWindowID onset_window_id(AXUIElementRef w);
void  onset_mouse_linear(bool on);
/// Talks to an external monitor over its cable. `code` is the standard control number: 0x10 brightness, 0x62 volume, 0x8D mute.
bool  onset_monitor_set(CGDirectDisplayID d, uint8_t code, uint16_t value);
bool  onset_monitor_get(CGDirectDisplayID d, uint8_t code, uint16_t *value, uint16_t *top);
void  onset_lock_screen(void);
/// The temperature sensors macOS itself lists on Apple silicon, as name and degrees. Undocumented, so it is empty when a part of it is missing.
void  onset_warmth(void (^_Nonnull each)(NSString *_Nonnull name, double degrees));
/// Starts a player of sounds. macOS throws the whole app out when its engine has just stopped, so this says no instead.
bool  onset_play(AVAudioPlayerNode *_Nonnull p);
/// Runs something of macOS's that may throw. Gives the reason, or nothing when it went well.
NSString *_Nullable onset_try(void (NS_NOESCAPE ^_Nonnull what)(void));
/// Disconnects one display, or brings it back. macOS keeps it off even after the app has gone, so something has to bring it back.
bool  onset_display_apart(CGDirectDisplayID d, bool off);

// Secrets that versions before 3.0.3 kept without the key keeper. macOS may refuse, but it never puts up a window for these.
#import "../Key/key.h"
NSData *_Nullable onset_old_secret(NSString *_Nonnull name);
void onset_drop_old_secret(NSString *_Nonnull name);
#endif

// Loaded by /usr/bin/perl, which macOS allows to read now-playing info.
// Prints one JSON object per line whenever the playing item changes.
#import <Foundation/Foundation.h>
#include <dlfcn.h>
#include <unistd.h>

typedef void (*GetInfo)(dispatch_queue_t, void (^)(CFDictionaryRef));
typedef void (*GetPlaying)(dispatch_queue_t, void (^)(Boolean));
typedef void (*GetClient)(dispatch_queue_t, void (^)(id));
typedef void (*Register)(dispatch_queue_t);
typedef CFStringRef (*ClientStr)(id);

static GetInfo getInfo; static GetPlaying getPlaying; static GetClient getClient;
static ClientStr bundleOf, parentOf;
static NSString *lastArtKey = nil, *lastLine = nil;
static BOOL queued = NO;

static void emit(NSDictionary *d) {
    NSData *j = [NSJSONSerialization dataWithJSONObject:d options:NSJSONWritingSortedKeys error:nil];
    if (!j) return;
    NSString *s = [[NSString alloc] initWithData:j encoding:NSUTF8StringEncoding];
    if ([s isEqualToString:lastLine]) return;
    lastLine = s;
    fputs(s.UTF8String, stdout); fputc('\n', stdout); fflush(stdout);
}
static id key(NSDictionary *i, NSString *k) { return i[[@"kMRMediaRemoteNowPlayingInfo" stringByAppendingString:k]]; }

static void poll(void) {
    dispatch_queue_t q = dispatch_get_main_queue();
    getInfo(q, ^(CFDictionaryRef cf) {
        NSDictionary *i = [(__bridge NSDictionary *)cf copy];
        getPlaying(q, ^(Boolean playing) {
            getClient(q, ^(id client) {
                if (!i || !key(i, @"Title")) { lastArtKey = nil; emit(@{@"none": @YES}); return; }
                NSMutableDictionary *o = [NSMutableDictionary dictionary];
                for (NSString *k in @[@"Title", @"Artist", @"Album"]) {
                    id v = key(i, k); if ([v isKindOfClass:NSString.class]) o[k.lowercaseString] = v;
                }
                for (NSString *k in @[@"Duration", @"ElapsedTime", @"PlaybackRate"]) {
                    id v = key(i, k);
                    if ([v isKindOfClass:NSNumber.class] && isfinite([v doubleValue])) o[k.lowercaseString] = v;
                }
                NSDate *t = key(i, @"Timestamp");
                if ([t isKindOfClass:NSDate.class]) o[@"timestamp"] = @(t.timeIntervalSince1970);
                o[@"playing"] = @(playing != 0);
                if (client) {
                    NSString *b = parentOf ? (__bridge NSString *)parentOf(client) : nil;
                    if (!b.length && bundleOf) b = (__bridge NSString *)bundleOf(client);
                    if (b.length) o[@"bundle"] = b;
                }
                NSData *art = key(i, @"ArtworkData");
                NSString *track = [NSString stringWithFormat:@"%@|%@|%@", o[@"title"], o[@"artist"], o[@"album"]];
                o[@"track"] = track;
                if ([art isKindOfClass:NSData.class] && art.length && art.length < 8000000) {
                    NSString *ak = [NSString stringWithFormat:@"%@|%lu", track, (unsigned long)art.length];
                    if (![ak isEqualToString:lastArtKey]) { lastArtKey = ak; o[@"art"] = [art base64EncodedStringWithOptions:0]; }
                }
                emit(o);
            });
        });
    });
}
static void soon(void) {
    if (queued) return; queued = YES;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 120 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{ queued = NO; poll(); });
}

__attribute__((visibility("default"))) void onset_media_run(void) {
    @autoreleasepool {
        void *h = dlopen("/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote", RTLD_NOW);
        if (!h) { puts("{\"error\":\"framework\"}"); return; }
        getInfo = (GetInfo)dlsym(h, "MRMediaRemoteGetNowPlayingInfo");
        getPlaying = (GetPlaying)dlsym(h, "MRMediaRemoteGetNowPlayingApplicationIsPlaying");
        getClient = (GetClient)dlsym(h, "MRMediaRemoteGetNowPlayingClient");
        bundleOf = (ClientStr)dlsym(h, "MRNowPlayingClientGetBundleIdentifier");
        parentOf = (ClientStr)dlsym(h, "MRNowPlayingClientGetParentAppBundleIdentifier");
        Register reg = (Register)dlsym(h, "MRMediaRemoteRegisterForNowPlayingNotifications");
        if (!getInfo || !getPlaying || !getClient) { puts("{\"error\":\"symbols\"}"); return; }
        if (reg) reg(dispatch_get_main_queue());
        for (NSString *n in @[@"kMRMediaRemoteNowPlayingInfoDidChangeNotification",
                              @"kMRMediaRemoteNowPlayingApplicationIsPlayingDidChangeNotification",
                              @"kMRMediaRemoteNowPlayingApplicationDidChangeNotification"])
            [NSNotificationCenter.defaultCenter addObserverForName:n object:nil queue:NSOperationQueue.mainQueue
                                                        usingBlock:^(NSNotification *x) { soon(); }];
        pid_t parent = getppid();
        // Slow safety poll, and exit with the app that started us.
        NSTimer *t = [NSTimer timerWithTimeInterval:3 repeats:YES block:^(NSTimer *x) {
            if (getppid() != parent) exit(0);
            poll();
        }];
        [NSRunLoop.mainRunLoop addTimer:t forMode:NSRunLoopCommonModes];
        poll();
        [NSRunLoop.mainRunLoop run];
    }
}

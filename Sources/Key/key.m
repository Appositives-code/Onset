// Onset's key keeper. It holds the few secrets Onset has in this Mac's keychain, and hands them only to an app signed with the certificate it was built for.
// macOS ties a keychain item to the exact program that made it. This one never changes from version to version, so an update of Onset never makes macOS ask for a password again.
// For that reason a release uses the built copy in this folder. Don't rebuild it unless something here has to change.
#import "key.h"
#import <Security/Security.h>
#ifndef LEAF
#define LEAF ""
#endif
#pragma clang diagnostic ignored "-Wdeprecated-declarations"

static NSMutableDictionary *item(NSString *n) { return [@{(id)kSecClass: (id)kSecClassGenericPassword, (id)kSecAttrService: [@"Onset key " stringByAppendingString:n], (id)kSecAttrAccount: @"Onset"} mutableCopy]; }
@interface Keeper : NSObject <OnsetKeys, NSXPCListenerDelegate>
@end
@implementation Keeper
- (void)read:(NSString *)n reply:(void (^)(NSData *))reply {
    NSMutableDictionary *q = item(n); q[(id)kSecReturnData] = @YES; CFTypeRef v = NULL;
    reply(SecItemCopyMatching((__bridge CFDictionaryRef)q, &v) == errSecSuccess ? CFBridgingRelease(v) : nil);
}
- (void)write:(NSData *)d name:(NSString *)n reply:(void (^)(BOOL))reply {
    NSMutableDictionary *q = item(n);
    if (!d.length) { OSStatus s = SecItemDelete((__bridge CFDictionaryRef)q); reply(s == errSecSuccess || s == errSecItemNotFound); return; }
    if (SecItemUpdate((__bridge CFDictionaryRef)q, (__bridge CFDictionaryRef)@{(id)kSecValueData: d}) == errSecSuccess) { reply(YES); return; }
    q[(id)kSecValueData] = d; q[(id)kSecAttrLabel] = @"Onset"; reply(SecItemAdd((__bridge CFDictionaryRef)q, NULL) == errSecSuccess);
}
- (BOOL)listener:(NSXPCListener *)l shouldAcceptNewConnection:(NSXPCConnection *)c {
    if (!strlen(LEAF)) return NO;
    [c setCodeSigningRequirement:@"certificate leaf = H\"" LEAF "\""];
    c.exportedInterface = [NSXPCInterface interfaceWithProtocol:@protocol(OnsetKeys)]; c.exportedObject = self; [c resume]; return YES;
}
@end
int main(void) {
    // It answers yes or no. It never makes macOS put up a window.
    SecKeychainSetUserInteractionAllowed(false);
    Keeper *k = [Keeper new]; NSXPCListener *l = NSXPCListener.serviceListener; l.delegate = k; [l resume]; return 0;
}

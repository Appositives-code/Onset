// What Onset can ask of its key keeper.
#import <Foundation/Foundation.h>
@protocol OnsetKeys
- (void)read:(NSString *_Nonnull)name reply:(void (^_Nonnull)(NSData *_Nullable))reply;
- (void)write:(NSData *_Nullable)data name:(NSString *_Nonnull)name reply:(void (^_Nonnull)(BOOL))reply;
@end

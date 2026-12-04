#import "LoverPushBridge.h"
#import <objc/message.h>

@implementation LoverPushBridge

+ (NSString *)registrationID {
    Class cls = NSClassFromString(@"JPUSHService");
    if (cls == nil) return @"";
    SEL selector = NSSelectorFromString(@"registrationID");
    if (![cls respondsToSelector:selector]) return @"";
    id value = ((id (*)(id, SEL))objc_msgSend)(cls, selector);
    return [value isKindOfClass:[NSString class]] ? value : @"";
}

@end

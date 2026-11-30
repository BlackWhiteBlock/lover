#import "LoverPnvsBridge.h"
#import <UIKit/UIKit.h>

@implementation LoverPnvsBridge

+ (BOOL)sdkAvailable {
    return NSClassFromString(@"TXCommonHandler") != nil;
}

+ (id)handler {
    Class cls = NSClassFromString(@"TXCommonHandler");
    if (cls == nil) return nil;
    SEL shared = NSSelectorFromString(@"sharedInstance");
    if (![cls respondsToSelector:shared]) return nil;
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Warc-performSelector-leaks"
    return [cls performSelector:shared];
#pragma clang diagnostic pop
}

+ (UIViewController *)topController {
    UIWindow *window = nil;
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:[UIWindowScene class]]) continue;
        for (UIWindow *item in ((UIWindowScene *)scene).windows) {
            if (item.isKeyWindow) window = item;
        }
    }
    UIViewController *controller = window.rootViewController;
    while (controller.presentedViewController != nil) {
        controller = controller.presentedViewController;
    }
    return controller;
}

+ (void)invoke:(id)target selector:(SEL)selector arguments:(NSArray *)arguments {
    NSMethodSignature *signature = [target methodSignatureForSelector:selector];
    if (signature == nil) return;
    NSInvocation *invocation = [NSInvocation invocationWithMethodSignature:signature];
    invocation.target = target;
    invocation.selector = selector;
    for (NSUInteger index = 0; index < arguments.count; index++) {
        id value = arguments[index];
        if (value == [NSNull null]) {
            id empty = nil;
            [invocation setArgument:&empty atIndex:index + 2];
        } else if ([value isKindOfClass:[NSNumber class]] && strcmp([signature getArgumentTypeAtIndex:index + 2], "d") == 0) {
            NSTimeInterval number = [value doubleValue];
            [invocation setArgument:&number atIndex:index + 2];
        } else {
            [invocation setArgument:&value atIndex:index + 2];
        }
    }
    [invocation retainArguments];
    [invocation invoke];
}

+ (void)prepare:(NSString *)secret done:(void (^)(BOOL))done {
    id handler = [self handler];
    SEL selector = NSSelectorFromString(@"setAuthSDKInfo:complete:");
    if (handler == nil || ![handler respondsToSelector:selector]) {
        dispatch_async(dispatch_get_main_queue(), ^{ done(NO); });
        return;
    }
    void (^complete)(NSDictionary *) = ^(NSDictionary *result) {
        NSString *code = [result[@"resultCode"] description] ?: @"";
        dispatch_async(dispatch_get_main_queue(), ^{
            done([code isEqualToString:@"600000"]);
        });
    };
    [self invoke:handler selector:selector arguments:@[secret ?: @"", complete]];
}

+ (void)login:(void (^)(NSString *, NSString *))done {
    id handler = [self handler];
    UIViewController *controller = [self topController];
    SEL selector = NSSelectorFromString(@"getLoginTokenWithTimeout:controller:model:complete:");
    if (handler == nil || controller == nil || ![handler respondsToSelector:selector]) {
        dispatch_async(dispatch_get_main_queue(), ^{ done(nil, nil); });
        return;
    }
    Class modelClass = NSClassFromString(@"TXCustomModel");
    id model = modelClass ? [[modelClass alloc] init] : [NSNull null];
    __block BOOL finished = NO;
    void (^complete)(NSDictionary *) = ^(NSDictionary *result) {
        NSString *code = [result[@"resultCode"] description] ?: @"";
        if ([code isEqualToString:@"600001"]) return;
        if (finished) return;
        finished = YES;
        id tokenValue = result[@"token"];
        NSString *token = [tokenValue isKindOfClass:[NSString class]] ? tokenValue : nil;
        dispatch_async(dispatch_get_main_queue(), ^{
            done(token, code);
        });
    };
    [self invoke:handler selector:selector arguments:@[@8.0, controller, model, complete]];
}

@end

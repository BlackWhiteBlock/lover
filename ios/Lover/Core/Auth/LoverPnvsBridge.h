#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// 运行时调用阿里云号码认证 ATAuthSDK。工程未链入 SDK 时返回不可用，登录页改走短信。
@interface LoverPnvsBridge : NSObject
+ (BOOL)sdkAvailable;
+ (void)prepare:(NSString *)secret done:(void (^)(BOOL ok))done;
+ (void)loginWithPrivacy:(NSString *)privacyURL
                     terms:(NSString *)termsURL
                      done:(void (^)(NSString *_Nullable token, NSString *_Nullable code))done;
@end

NS_ASSUME_NONNULL_END

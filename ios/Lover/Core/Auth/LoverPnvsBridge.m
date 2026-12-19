#import "LoverPnvsBridge.h"
#import <ATAuthSDK_D/TXCommonHandler.h>
#import <ATAuthSDK_D/PNSReturnCode.h>

static UIColor *LoverPnvsColor(unsigned hex) {
    return [UIColor colorWithRed:((hex >> 16) & 0xFF) / 255.0
                           green:((hex >> 8) & 0xFF) / 255.0
                            blue:(hex & 0xFF) / 255.0
                           alpha:1];
}

static UIImage *LoverPnvsRoundedImage(UIColor *color, CGFloat radius) {
    CGSize size = CGSizeMake(radius * 2 + 4, radius * 2 + 4);
    UIGraphicsBeginImageContextWithOptions(size, NO, 0);
    UIBezierPath *path = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(0, 0, size.width, size.height)
                                                    cornerRadius:radius];
    [color setFill];
    [path fill];
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    CGFloat inset = radius;
    return [image resizableImageWithCapInsets:UIEdgeInsetsMake(inset, inset, inset, inset)];
}

static NSString *LoverPnvsCode(NSDictionary *result) {
    if (![result isKindOfClass:NSDictionary.class]) return @"";
    id code = result[@"resultCode"] ?: result[@"code"];
    return code == nil ? @"" : [code description];
}

// SDK 只管理一个授权页。展示、超时、注销回调都在主队列按请求归属收口。
static NSUUID *activeLogin;

@implementation LoverPnvsBridge

+ (BOOL)sdkAvailable {
    return NSClassFromString(@"TXCommonHandler") != nil;
}

+ (UIViewController *)topController {
    UIWindow *window = nil;
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:[UIWindowScene class]] ||
            scene.activationState != UISceneActivationStateForegroundActive) continue;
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

+ (void)prepare:(NSString *)secret done:(void (^)(BOOL))done {
    if (secret.length == 0 || ![self sdkAvailable]) {
        dispatch_async(dispatch_get_main_queue(), ^{ done(NO); });
        return;
    }
    __block BOOL settled = NO;
    void (^settle)(BOOL) = ^(BOOL ok) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (settled) return;
            settled = YES;
            done(ok);
        });
    };
    // 环境检测回调没回来时，和安卓一样先按可用放行，避免按钮一直停在暂不可用。
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        settle(YES);
    });
    [[TXCommonHandler sharedInstance] setAuthSDKInfo:secret complete:^(NSDictionary *result) {
        if (![LoverPnvsCode(result) isEqualToString:PNSCodeSuccess]) {
            settle(NO);
            return;
        }
        [[TXCommonHandler sharedInstance] checkEnvAvailableWithAuthType:PNSAuthTypeLoginToken complete:^(NSDictionary *env) {
            if (![LoverPnvsCode(env) isEqualToString:PNSCodeSuccess]) {
                settle(NO);
                return;
            }
            [[TXCommonHandler sharedInstance] accelerateLoginPageWithTimeout:5 complete:^(NSDictionary *_) {}];
            settle(YES);
        }];
    }];
}

+ (TXCustomModel *)loginModelWithPrivacy:(NSString *)privacyURL terms:(NSString *)termsURL {
    TXCustomModel *model = [[TXCustomModel alloc] init];
    UIColor *card = LoverPnvsColor(0xFFFCFB);
    UIColor *rose = LoverPnvsColor(0xE88998);
    UIColor *stone = LoverPnvsColor(0x857A78);
    UIColor *ink = LoverPnvsColor(0x332927);
    UIImage *button = LoverPnvsRoundedImage(rose, 25);

    model.navIsHidden = YES;
    model.logoIsHidden = YES;
    model.changeBtnIsHidden = YES;
    model.alertBarIsHidden = YES;
    model.backgroundColor = card;
    model.alertContentViewColor = card;
    model.alertCornerRadiusArray = @[@28, @28, @0, @0];
    model.tapAuthPageMaskClosePage = YES;
    model.presentDirection = PNSPresentationDirectionBottom;
    model.supportedInterfaceOrientations = UIInterfaceOrientationMaskPortrait;
    model.contentViewFrameBlock = ^CGRect(CGSize screenSize, CGSize superViewSize, CGRect frame) {
        CGFloat height = MIN(440, screenSize.height * 0.62);
        if (height < 360) height = 360;
        if (height > screenSize.height) height = screenSize.height;
        return CGRectMake(0, screenSize.height - height, screenSize.width, height);
    };

    model.numberColor = ink;
    model.numberFont = [UIFont systemFontOfSize:28 weight:UIFontWeightSemibold];
    model.loginBtnText = [[NSAttributedString alloc] initWithString:@"一键登录" attributes:@{
        NSForegroundColorAttributeName: UIColor.whiteColor,
        NSFontAttributeName: [UIFont systemFontOfSize:16 weight:UIFontWeightMedium],
    }];
    if (button) model.loginBtnBgImgs = @[button, button, button];

    model.privacyPreText = @"我已阅读并同意";
    model.privacyColors = @[stone, rose];
    model.privacyFont = [UIFont systemFontOfSize:12];
    model.privacyAlignment = NSTextAlignmentCenter;
    model.privacyOperatorPreText = @"《";
    model.privacyOperatorSufText = @"》";
    model.privacyOperatorColor = rose;
    model.privacyOneColor = rose;
    model.privacyTwoColor = rose;
    if (privacyURL.length > 0) model.privacyOne = @[@"《隐私政策》", privacyURL];
    if (termsURL.length > 0) model.privacyTwo = @[@"《用户协议》", termsURL];

    model.privacyAlertIsNeedShow = YES;
    model.privacyAlertIsNeedAutoLogin = YES;
    model.privacyAlertMaskIsNeedShow = YES;
    model.privacyAlertMaskAlpha = 0.45;
    model.tapPrivacyAlertMaskCloseAlert = YES;
    model.privacyAlertCloseButtonIsNeedShow = NO;
    model.privacyAlertBackgroundColor = card;
    model.privacyAlertCornerRadiusArray = @[@20, @20, @20, @20];
    model.privacyAlertTitleContent = @"请阅读并同意以下条款";
    model.privacyAlertTitleFont = [UIFont systemFontOfSize:16 weight:UIFontWeightMedium];
    model.privacyAlertTitleColor = ink;
    model.privacyAlertTitleAlignment = NSTextAlignmentCenter;
    model.privacyAlertContentFont = [UIFont systemFontOfSize:13];
    model.privacyAlertContentColors = @[stone, rose];
    model.privacyAlertContentAlignment = NSTextAlignmentCenter;
    model.privacyAlertOneColor = rose;
    model.privacyAlertTwoColor = rose;
    model.privacyAlertOperatorColor = rose;
    model.privacyAlertPreText = @"";
    model.privacyAlertSufText = @"";
    model.privacyAlertBtnContent = @"同意并登录";
    model.privacyAlertBtnCornerRadius = 22;
    model.privacyAlertButtonFont = [UIFont systemFontOfSize:16 weight:UIFontWeightMedium];
    model.privacyAlertButtonTextColors = @[UIColor.whiteColor, UIColor.whiteColor];
    if (button) model.privacyAlertBtnBackgroundImages = @[button, button];
    model.privacyAlertFrameBlock = ^CGRect(CGSize screenSize, CGSize superViewSize, CGRect frame) {
        CGFloat parentWidth = superViewSize.width > 0 ? superViewSize.width : screenSize.width;
        CGFloat parentHeight = superViewSize.height > 0 ? superViewSize.height : screenSize.height;
        CGFloat width = MIN(300, parentWidth - 24);
        CGFloat height = MIN(260, parentHeight - 24);
        return CGRectMake((parentWidth - width) / 2, MAX(0, (parentHeight - height) / 2), width, height);
    };
    return model;
}

+ (void)loginWithPrivacy:(NSString *)privacyURL
                   terms:(NSString *)termsURL
                    done:(void (^)(NSString *, NSString *))done {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self loginWithPrivacy:privacyURL terms:termsURL done:done];
        });
        return;
    }
    if (![self sdkAvailable] || activeLogin != nil) {
        dispatch_async(dispatch_get_main_queue(), ^{ done(nil, nil); });
        return;
    }
    TXCommonHandler *handler = [TXCommonHandler sharedInstance];
    UIViewController *controller = [self topController];
    if (controller.viewIfLoaded.window == nil || controller.isBeingDismissed) {
        dispatch_async(dispatch_get_main_queue(), ^{ done(nil, nil); });
        return;
    }
    NSUUID *attempt = [NSUUID UUID];
    activeLogin = attempt;
    TXCustomModel *model = [self loginModelWithPrivacy:privacyURL terms:termsURL];
    __block BOOL finished = NO;
    __block void (^completion)(NSString *, NSString *) = [done copy];
    void (^finish)(NSString *, NSString *) = ^(NSString *token, NSString *code) {
        if (activeLogin != attempt || finished) return;
        finished = YES;
        void (^completeOnce)(void) = ^{
            if (activeLogin != attempt || !completion) return;
            activeLogin = nil;
            completion(token, code);
            completion = nil;
        };
        [[TXCommonHandler sharedInstance] cancelLoginVCAnimated:YES complete:^{
            dispatch_async(dispatch_get_main_queue(), completeOnce);
        }];
        // 页面未成功展示时，SDK 不一定会返回注销完成回调。
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 2 * NSEC_PER_SEC), dispatch_get_main_queue(), completeOnce);
    };
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 30 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        finish(nil, nil);
    });
    [handler getLoginTokenWithTimeout:8
                           controller:controller
                                model:model
                             complete:^(NSDictionary *result) {
        NSString *code = LoverPnvsCode(result);
        if ([code isEqualToString:PNSCodeLoginControllerPresentSuccess]) return;
        // 700002 点登录、700003 点勾选、700004 点协议，页面还在，不能结束这次取号。
        if ([code hasPrefix:@"700"] &&
            ![code isEqualToString:PNSCodeLoginControllerClickCancel] &&
            ![code isEqualToString:PNSCodeLoginControllerClickChangeBtn]) {
            return;
        }
        if ([code isEqualToString:PNSCodeLoginControllerClickCancel] ||
            [code isEqualToString:PNSCodeLoginControllerClickChangeBtn]) {
            finish(nil, code);
            return;
        }
        if ([code isEqualToString:PNSCodeSuccess]) {
            id tokenValue = result[@"token"];
            NSString *token = [tokenValue isKindOfClass:[NSString class]] ? tokenValue : nil;
            finish(token, code);
            return;
        }
        if (code.length > 0) finish(nil, code);
    }];
}

@end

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

// SDK 默认未勾选图是白底圆，铺在浅色卡片上看不见。
static UIImage *LoverPnvsCheckImage(BOOL checked) {
    CGFloat side = 18;
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(side, side), NO, 0);
    CGRect box = CGRectMake(1, 1, side - 2, side - 2);
    UIBezierPath *path = [UIBezierPath bezierPathWithRoundedRect:box cornerRadius:4];
    if (checked) {
        [LoverPnvsColor(0xE88998) setFill];
        [path fill];
        UIBezierPath *mark = [UIBezierPath bezierPath];
        [mark moveToPoint:CGPointMake(5, 9.2)];
        [mark addLineToPoint:CGPointMake(7.8, 12.2)];
        [mark addLineToPoint:CGPointMake(13.2, 6)];
        mark.lineWidth = 1.6;
        mark.lineCapStyle = kCGLineCapRound;
        mark.lineJoinStyle = kCGLineJoinRound;
        [UIColor.whiteColor setStroke];
        [mark stroke];
    } else {
        [LoverPnvsColor(0x857A78) setStroke];
        path.lineWidth = 1.2;
        [path stroke];
    }
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

static NSString *LoverPnvsCode(NSDictionary *result) {
    if (![result isKindOfClass:NSDictionary.class]) return @"";
    id code = result[@"resultCode"] ?: result[@"code"];
    return code == nil ? @"" : [code description];
}

static NSString *LoverPnvsViewText(UIView *view) {
    if ([view isKindOfClass:UILabel.class]) {
        UILabel *label = (UILabel *)view;
        return label.attributedText.string ?: label.text ?: @"";
    }
    if ([view isKindOfClass:UITextView.class]) {
        UITextView *textView = (UITextView *)view;
        return textView.attributedText.string ?: textView.text ?: @"";
    }
    return @"";
}

static UIFont *LoverPnvsViewFont(UIView *view) {
    if ([view isKindOfClass:UILabel.class] && ((UILabel *)view).font) return ((UILabel *)view).font;
    if ([view isKindOfClass:UITextView.class] && ((UITextView *)view).font) return ((UITextView *)view).font;
    return [UIFont systemFontOfSize:12];
}

static CGFloat LoverPnvsFirstLineBottom(UIView *textView) {
    UIFont *font = LoverPnvsViewFont(textView);
    CGFloat lineHeight = font.lineHeight;
    if ([textView isKindOfClass:UILabel.class]) {
        UILabel *label = (UILabel *)textView;
        CGRect textRect = [label textRectForBounds:label.bounds limitedToNumberOfLines:0];
        return CGRectGetMinY(textRect) + lineHeight;
    }
    if ([textView isKindOfClass:UITextView.class]) {
        UITextView *view = (UITextView *)textView;
        return view.textContainerInset.top + lineHeight;
    }
    return lineHeight;
}

static void LoverPnvsCollectPrivacyParts(UIView *view, NSMutableArray<UIView *> *checks, NSMutableArray<UIView *> *texts) {
    CGFloat side = 18;
    if (fabs(view.bounds.size.width - side) < 4 && fabs(view.bounds.size.height - side) < 4 &&
        ([view isKindOfClass:UIButton.class] || [view isKindOfClass:UIImageView.class] || view.subviews.count == 0)) {
        [checks addObject:view];
    }
    NSString *text = LoverPnvsViewText(view);
    if ([text containsString:@"我已阅读并同意"]) [texts addObject:view];
    for (UIView *sub in view.subviews) {
        LoverPnvsCollectPrivacyParts(sub, checks, texts);
    }
}

// SDK 只能顶对齐或相对整段协议居中。两行协议时，把勾选框底边贴到第一行文字底边。
static void LoverPnvsAlignCheckboxToFirstLine(void) {
    UIWindow *window = nil;
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:UIWindowScene.class]) continue;
        for (UIWindow *item in ((UIWindowScene *)scene).windows) {
            if (item.isKeyWindow) window = item;
        }
    }
    if (!window) return;
    NSMutableArray<UIView *> *checks = [NSMutableArray array];
    NSMutableArray<UIView *> *texts = [NSMutableArray array];
    LoverPnvsCollectPrivacyParts(window, checks, texts);
    UIView *text = nil;
    UIView *checkbox = nil;
    CGFloat best = CGFLOAT_MAX;
    for (UIView *label in texts) {
        CGRect textFrame = [label convertRect:label.bounds toView:nil];
        for (UIView *candidate in checks) {
            CGRect box = [candidate convertRect:candidate.bounds toView:nil];
            CGFloat gap = CGRectGetMinX(textFrame) - CGRectGetMaxX(box);
            CGFloat dy = fabs(CGRectGetMidY(box) - CGRectGetMinY(textFrame) - LoverPnvsViewFont(label).lineHeight / 2);
            if (gap < -6 || gap > 28 || dy > 36) continue;
            if (dy < best) {
                best = dy;
                text = label;
                checkbox = candidate;
            }
        }
    }
    if (!text || !checkbox || !checkbox.superview) return;
    CGFloat firstBottom = LoverPnvsFirstLineBottom(text);
    CGPoint bottom = [text convertPoint:CGPointMake(0, firstBottom) toView:checkbox.superview];
    CGRect frame = checkbox.frame;
    frame.origin.y = bottom.y - frame.size.height;
    checkbox.frame = frame;
    checkbox.superview.clipsToBounds = NO;
    checkbox.superview.superview.clipsToBounds = NO;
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
    UIImage *button = LoverPnvsRoundedImage(rose, 22);

    model.navIsHidden = YES;
    model.logoIsHidden = YES;
    model.changeBtnIsHidden = YES;
    model.alertBarIsHidden = YES;
    model.backgroundColor = card;
    model.alertContentViewColor = card;
    model.alertBlurViewAlpha = 0.45;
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

    // 对齐安卓底部卡片：slogan 36、号码 84、按钮 168、协议距底 28。
    // 弹窗里 SDK 默认坐标按全屏算，不重排的话协议会叠在登录按钮上。
    model.sloganFrameBlock = ^CGRect(CGSize screenSize, CGSize superViewSize, CGRect frame) {
        CGFloat width = superViewSize.width > 0 ? superViewSize.width : screenSize.width;
        CGFloat height = frame.size.height > 0 ? frame.size.height : 20;
        return CGRectMake(0, 36, width, height);
    };
    model.numberColor = ink;
    model.numberFont = [UIFont systemFontOfSize:28 weight:UIFontWeightSemibold];
    model.numberFrameBlock = ^CGRect(CGSize screenSize, CGSize superViewSize, CGRect frame) {
        CGFloat width = superViewSize.width > 0 ? superViewSize.width : screenSize.width;
        CGFloat x = frame.size.width > 0 ? (width - frame.size.width) / 2 : frame.origin.x;
        return CGRectMake(x, 84, frame.size.width, frame.size.height);
    };
    model.loginBtnText = [[NSAttributedString alloc] initWithString:@"一键登录" attributes:@{
        NSForegroundColorAttributeName: UIColor.whiteColor,
        NSFontAttributeName: [UIFont systemFontOfSize:16 weight:UIFontWeightMedium],
    }];
    if (button) model.loginBtnBgImgs = @[button, button, button];
    model.loginBtnFrameBlock = ^CGRect(CGSize screenSize, CGSize superViewSize, CGRect frame) {
        CGFloat width = superViewSize.width > 0 ? superViewSize.width : screenSize.width;
        return CGRectMake(24, 168, MAX(width - 48, width / 2), 52);
    };

    model.privacyPreText = @"我已阅读并同意";
    model.privacyColors = @[stone, rose];
    model.privacyFont = [UIFont systemFontOfSize:12];
    model.privacyAlignment = NSTextAlignmentCenter;
    model.privacyOperatorPreText = @"《";
    model.privacyOperatorSufText = @"》";
    model.privacyOperatorColor = rose;
    model.privacyOneColor = rose;
    model.privacyTwoColor = rose;
    model.checkBoxIsHidden = NO;
    model.checkBoxIsChecked = NO;
    model.checkBoxWH = 18;
    model.checkBoxVerticalCenter = NO;
    model.checkBoxImages = @[LoverPnvsCheckImage(NO), LoverPnvsCheckImage(YES)];
    model.expandAuthPageCheckedScope = YES;
    if (privacyURL.length > 0) model.privacyOne = @[@"《隐私政策》", privacyURL];
    if (termsURL.length > 0) model.privacyTwo = @[@"《用户协议》", termsURL];
    model.privacyFrameBlock = ^CGRect(CGSize screenSize, CGSize superViewSize, CGRect frame) {
        CGFloat width = superViewSize.width > 0 ? superViewSize.width : screenSize.width;
        CGFloat height = superViewSize.height > 0 ? superViewSize.height : frame.size.height;
        CGFloat privacyHeight = MAX(frame.size.height, 52);
        CGFloat bottom = 28;
        UIWindow *window = [self topController].view.window;
        if (window.safeAreaInsets.bottom > bottom) bottom = window.safeAreaInsets.bottom;
        CGFloat y = height - bottom - privacyHeight;
        CGFloat minY = 168 + 52 + 16;
        if (y < minY) y = minY;
        return CGRectMake(24, y, width - 48, privacyHeight);
    };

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
    model.privacyAlertTitleBackgroundColor = card;
    model.privacyAlertContentBackgroundColor = card;
    model.privacyAlertContentFont = [UIFont systemFontOfSize:13];
    model.privacyAlertContentColors = @[stone, rose];
    model.privacyAlertContentAlignment = NSTextAlignmentCenter;
    model.privacyAlertLineSpaceDp = 4;
    model.privacyAlertOneColor = rose;
    model.privacyAlertTwoColor = rose;
    model.privacyAlertOperatorColor = rose;
    // 空字符串会被 SDK 当成未设置，从而回落到授权页的「我已阅读并同意」。
    model.privacyAlertPreText = @"\u200b";
    model.privacyAlertSufText = @"\u200b";
    model.privacyAlertBtnContent = @"同意并登录";
    model.privacyAlertBtnCornerRadius = 22;
    model.privacyAlertButtonFont = [UIFont systemFontOfSize:16 weight:UIFontWeightMedium];
    model.privacyAlertButtonTextColors = @[UIColor.whiteColor, UIColor.whiteColor];
    if (button) model.privacyAlertBtnBackgroundImages = @[button, button];
    model.privacyAlertFrameBlock = ^CGRect(CGSize screenSize, CGSize superViewSize, CGRect frame) {
        CGFloat parentWidth = screenSize.width > 0 ? screenSize.width : superViewSize.width;
        CGFloat parentHeight = screenSize.height > 0 ? screenSize.height : superViewSize.height;
        CGFloat width = MIN(300, parentWidth - 40);
        CGFloat height = 196;
        return CGRectMake((parentWidth - width) / 2, MAX(24, (parentHeight - height) / 2), width, height);
    };
    model.privacyAlertTitleFrameBlock = ^CGRect(CGSize screenSize, CGSize superViewSize, CGRect frame) {
        CGFloat width = superViewSize.width > 0 ? superViewSize.width : frame.size.width;
        return CGRectMake(16, 20, width - 32, 24);
    };
    model.privacyAlertPrivacyContentFrameBlock = ^CGRect(CGSize screenSize, CGSize superViewSize, CGRect frame) {
        CGFloat width = superViewSize.width > 0 ? superViewSize.width : frame.size.width;
        return CGRectMake(20, 52, width - 40, 64);
    };
    model.privacyAlertButtonFrameBlock = ^CGRect(CGSize screenSize, CGSize superViewSize, CGRect frame) {
        CGFloat width = superViewSize.width > 0 ? superViewSize.width : frame.size.width;
        CGFloat height = superViewSize.height > 0 ? superViewSize.height : 196;
        return CGRectMake(24, height - 44 - 18, width - 48, 44);
    };
    model.customViewLayoutBlock = ^(CGSize screenSize, CGRect contentViewFrame, CGRect navFrame, CGRect titleBarFrame, CGRect logoFrame, CGRect sloganFrame, CGRect numberFrame, CGRect loginFrame, CGRect changeBtnFrame, CGRect privacyFrame) {
        LoverPnvsAlignCheckboxToFirstLine();
        dispatch_async(dispatch_get_main_queue(), ^{
            LoverPnvsAlignCheckboxToFirstLine();
        });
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

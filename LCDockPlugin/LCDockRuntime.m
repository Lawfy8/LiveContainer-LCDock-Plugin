#import "LCDockPlugin-Bridging.h"
#import <objc/message.h>
#import <objc/runtime.h>

Class LCDockFindClassContaining(NSString *part) {
    if (part.length == 0) return nil;
    int count = objc_getClassList(NULL, 0);
    if (count <= 0) return nil;
    Class *classes = (Class *)malloc(sizeof(Class) * (size_t)count);
    if (!classes) return nil;
    count = objc_getClassList(classes, count);
    Class found = nil;
    for (int i = 0; i < count; i++) {
        const char *name = class_getName(classes[i]);
        if (!name) continue;
        NSString *string = [NSString stringWithUTF8String:name];
        if ([string containsString:part]) { found = classes[i]; break; }
    }
    free(classes);
    return found;
}

id LCDockDockManagerShared(void) {
    Class cls = LCDockFindClassContaining(@"MultitaskDockManager");
    SEL sel = NSSelectorFromString(@"shared");
    if (!cls || !class_getClassMethod(cls, sel)) return nil;
    return ((id (*)(id, SEL))objc_msgSend)((id)cls, sel);
}

NSArray *LCDockDockManagerApps(id manager) {
    if (!manager) return nil;
    @try {
        id value = [manager valueForKey:@"apps"];
        if ([value isKindOfClass:NSArray.class]) return value;
    } @catch (__unused NSException *exception) {
    }
    return nil;
}

static id LCDockSend0(id target, NSString *selectorName) {
    SEL sel = NSSelectorFromString(selectorName);
    if (!target || ![target respondsToSelector:sel]) return nil;
    return ((id (*)(id, SEL))objc_msgSend)(target, sel);
}

NSUserDefaults *LCDockSharedDefaults(void) {
    id result = LCDockSend0(NSUserDefaults.class, @"lcSharedDefaults");
    return [result isKindOfClass:NSUserDefaults.class] ? result : NSUserDefaults.standardUserDefaults;
}

BOOL LCDockIsHostProcess(void) {
    // Version-independent host detection: a guest has lcGuestAppId, or is
    // running inside the LiveProcess extension; the host's main bundle is
    // lcMainBundle. Do not pin a specific LiveContainer version or module name.
    SEL guest = NSSelectorFromString(@"lcGuestAppId");
    if ([NSUserDefaults respondsToSelector:guest]) {
        id value = ((id (*)(id, SEL))objc_msgSend)(NSUserDefaults.class, guest);
        if (value != nil) return NO;
    }
    SEL live = NSSelectorFromString(@"isLiveProcess");
    if ([NSUserDefaults respondsToSelector:live]) {
        if (((BOOL (*)(id, SEL))objc_msgSend)(NSUserDefaults.class, live)) return NO;
    }
    SEL mainBundleSel = NSSelectorFromString(@"lcMainBundle");
    if ([NSUserDefaults respondsToSelector:mainBundleSel]) {
        NSBundle *lcBundle = ((id (*)(id, SEL))objc_msgSend)(NSUserDefaults.class, mainBundleSel);
        if ([lcBundle isKindOfClass:NSBundle.class] &&
            ![lcBundle.bundlePath isEqualToString:NSBundle.mainBundle.bundlePath]) return NO;
    }
    return LCDockFindClassContaining(@"MultitaskDockManager") != nil;
}

static UIWindowScene *LCDockActiveScene(void) {
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if ([scene isKindOfClass:UIWindowScene.class] &&
            scene.activationState == UISceneActivationStateForegroundActive) {
            return (UIWindowScene *)scene;
        }
    }
    return nil;
}

static UIViewController *LCDockTopControllerFrom(UIViewController *root) {
    UIViewController *vc = root;
    while (vc.presentedViewController && !vc.presentedViewController.isBeingDismissed) {
        vc = vc.presentedViewController;
    }
    if ([vc isKindOfClass:UINavigationController.class]) {
        return LCDockTopControllerFrom(((UINavigationController *)vc).topViewController ?: vc);
    }
    if ([vc isKindOfClass:UITabBarController.class]) {
        return LCDockTopControllerFrom(((UITabBarController *)vc).selectedViewController ?: vc);
    }
    return vc;
}

static UIViewController *LCDockTopController(void) {
    UIWindowScene *scene = LCDockActiveScene();
    UIWindow *window = nil;
    for (UIWindow *candidate in scene.windows) {
        if (candidate.isKeyWindow) { window = candidate; break; }
    }
    window = window ?: scene.windows.firstObject;
    return LCDockTopControllerFrom(window.rootViewController);
}

void LCDockPresentController(UIViewController *controller) {
    dispatch_async(dispatch_get_main_queue(), ^{
        UIViewController *top = LCDockTopController();
        if (!top || top.presentedViewController) return;
        controller.modalPresentationStyle = UIModalPresentationPageSheet;
        [top presentViewController:controller animated:YES completion:nil];
    });
}

void LCDockDismissPresentedController(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        UIViewController *top = LCDockTopController();
        if (top.presentingViewController) {
            [top dismissViewControllerAnimated:YES completion:nil];
        }
    });
}

void LCDockLaunchMultitaskGuest(NSString *displayName) {
    Class utils = NSClassFromString(@"LCUtils") ?: LCDockFindClassContaining(@"LCUtils");
    SEL sel = NSSelectorFromString(@"launchMultitaskGuestApp:completionHandler:");
    if (!utils || ![utils respondsToSelector:sel]) {
        LCDockNSLog(@"[LCDock] LCUtils.launchMultitaskGuestApp unavailable");
        return;
    }
    void (^completion)(NSNumber *, NSError *) = ^(NSNumber *pid, NSError *error) {
        LCDockNSLog([NSString stringWithFormat:@"[LCDock] relaunch completion pid=%@ error=%@", pid, error]);
    };
    ((void (*)(id, SEL, NSString *, id))objc_msgSend)((id)utils, sel, displayName, completion);
}

static UIViewController *LCDockDecoratedControllerForView(UIView *view) {
    if (!view) return nil;
    SEL delegateSel = NSSelectorFromString(@"_viewDelegate");
    if ([view respondsToSelector:delegateSel]) {
        id candidate = ((id (*)(id, SEL))objc_msgSend)(view, delegateSel);
        if ([candidate isKindOfClass:UIViewController.class]) return candidate;
    }
    UIResponder *responder = view;
    for (NSUInteger i = 0; i < 12 && responder; i++) {
        if ([responder isKindOfClass:UIViewController.class] &&
            [NSStringFromClass(responder.class) containsString:@"DecoratedAppSceneViewController"]) {
            return (UIViewController *)responder;
        }
        responder = responder.nextResponder;
    }
    return nil;
}

void LCDockActivateGuestView(UIView *view) {
    if (!view) return;
    view.hidden = NO;
    view.alpha = 1.0;
    view.transform = CGAffineTransformIdentity;
    [view.superview bringSubviewToFront:view];
    UIWindow *window = view.window;
    if (window.superview) [window.superview bringSubviewToFront:window];
    if (!window.isKeyWindow) [window makeKeyWindow];
}

void LCDockTerminateGuestView(UIView *view) {
    UIViewController *decorated = LCDockDecoratedControllerForView(view);
    if (!decorated) {
        LCDockNSLog(@"[LCDock] decorated controller not found");
        return;
    }
    id sceneVC = LCDockSend0(decorated, @"appSceneVC");
    if (!sceneVC) {
        LCDockNSLog(@"[LCDock] appSceneVC not found");
        return;
    }
    SEL terminate = NSSelectorFromString(@"terminate");
    if ([sceneVC respondsToSelector:terminate]) {
        ((void (*)(id, SEL))objc_msgSend)(sceneVC, terminate);
    }
}

NSDictionary<NSString *, NSString *> *LCDockAppInfoSummary(id appInfo) {
    NSMutableDictionary *summary = [NSMutableDictionary dictionary];
    if (!appInfo) return summary;
    id name = LCDockSend0(appInfo, @"displayName");
    id bundleId = LCDockSend0(appInfo, @"bundleIdentifier");
    id relative = LCDockSend0(appInfo, @"relativeBundlePath");
    if ([name isKindOfClass:NSString.class]) summary[@"name"] = name;
    if ([bundleId isKindOfClass:NSString.class]) summary[@"bundleId"] = bundleId;
    if ([relative isKindOfClass:NSString.class]) summary[@"relativePath"] = relative;
    return summary;
}

UIImage *LCDockIconForAppInfo(id appInfo, BOOL dark) {
    if (!appInfo) return nil;
    SEL sel = NSSelectorFromString(@"iconIsDarkIcon:");
    if (![appInfo respondsToSelector:sel]) return nil;
    id result = ((id (*)(id, SEL, BOOL))objc_msgSend)(appInfo, sel, dark);
    return [result isKindOfClass:UIImage.class] ? result : nil;
}

void LCDockNSLog(NSString *message) {
    NSLog(@"%@", message);
}

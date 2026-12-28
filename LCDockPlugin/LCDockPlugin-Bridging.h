#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// App-group defaults used by LiveContainer for cross-process state.
NSUserDefaults * _Nullable LCDockSharedDefaults(void);
/// True only in the LiveContainer host process, never in a guest app.
BOOL LCDockIsHostProcess(void);
Class _Nullable LCDockFindClassContaining(NSString *part);
id _Nullable LCDockDockManagerShared(void);
NSArray * _Nullable LCDockDockManagerApps(id _Nullable manager);
/// Present a UIKit controller from the currently visible LC controller.
void LCDockPresentController(UIViewController *controller);
/// Dismiss the currently presented controller.
void LCDockDismissPresentedController(void);
/// Ask LiveContainer's existing ObjC launcher to open a multitask guest.
void LCDockLaunchMultitaskGuest(NSString *displayName);
/// Restore/bring a DecoratedAppSceneViewController's view to front.
void LCDockActivateGuestView(UIView *view);
/// Terminate the guest represented by a DecoratedAppSceneViewController's view.
void LCDockTerminateGuestView(UIView *view);
/// Extract displayName / bundleIdentifier / relativeBundlePath from an LCAppInfo object.
NSDictionary<NSString *, NSString *> *LCDockAppInfoSummary(id _Nullable appInfo);
UIImage * _Nullable LCDockIconForAppInfo(id _Nullable appInfo, BOOL dark);
void LCDockNSLog(NSString *message);

NS_ASSUME_NONNULL_END

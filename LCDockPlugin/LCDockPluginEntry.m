#import <Foundation/Foundation.h>
#import "LCDockPlugin-Bridging.h"

extern void LCDockPluginStart(void);

__attribute__((constructor))
static void LCDockPluginConstructor(void) {
    LCDockNSLog(@"[LCDock] dylib constructor");
    LCDockPluginStart();
}

import Foundation
import UIKit

@_cdecl("LCDockPluginStart")
public func LCDockPluginStart() {
    DispatchQueue.main.async {
        guard LCDockIsHostProcess() else {
            LCDockNSLog("[LCDock] not loaded in LiveContainer host; plugin inactive")
            return
        }
        if #available(iOS 16.0, *) {
            LCDPController.shared.start()
        }
    }
}

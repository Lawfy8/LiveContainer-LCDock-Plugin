# LCDock 独立插件

`LCDock.dylib` 是注入 LiveContainer 宿主的独立插件，不修改、不重打包 LiveContainer 本体。

- GitHub：`https://github.com/Lawfy8/LiveContainer-LCDock-Plugin`
- 构建记录：`https://github.com/Lawfy8/LiveContainer-LCDock-Plugin/actions/runs/52238319537`（xcode-27 / Xcode 27.2，含 ad-hoc 签名验证，全部成功）
- 产物：`dist/LCDock.dylib`，1,044,224 字节，arm64，`install_name=@rpath/LCDock.dylib`，**已在 CI 中 ad-hoc 签名**（LC_CODE_SIGNATURE offset `0xFE5F0`，size 2320，SHA-256 `afdaa133af04881ebf8fb1813277de1f03ed123c5353aaac067db0fdba5a1b72`）。

- 仅当进程是 `com.kdt.livecontainer` 宿主时启用；Guest 中不加载。
- 设置入口只出现在 LiveContainer 主界面的「设置」标签页底部：`Dock 与星点`。
- 依赖宿主已包含 `MultitaskDockManager`、`LCUtils.launchMultitaskGuestApp`、`DecoratedAppSceneViewController`。

## 安装

1. 在 LiveContainer 设置里连点版本号 5 次，打开隐藏的开发者选项，启用「Load Tweaks to LiveContainer Itself / 向 LiveContainer 加载模块」（`LCLoadTweaksToSelf`）。
2. 将 `LCDock.dylib` 放到 LiveContainer 的**私有全局** `Documents/Tweaks` 目录（不是只放在某个 Guest 的命名文件夹）。
3. 先直接使用已签名的 `LCDock.dylib`，不要再手动改签名；若 LC 仍要求 LC 证书签名，再用 Tweaks 页面的签名操作覆盖签名。
4. 完全退出并重新打开 LiveContainer。
5. 进入 LiveContainer → 设置，页面底部会出现「Dock 与星点」插件入口；点击打开设置。

注意：开发者选项会加载私有全局 Tweaks 目录里所有可用 dylib。安装前备份 LC 数据；如果 LC 无法启动，用 iOS「文件」移除 `Documents/Tweaks/LCDock.dylib` 后重开。

## 说明

独立插件通过 Objective-C runtime 访问宿主的 `MultitaskDockManager` 与 `LCUtils`，不包含修改后的 LiveContainer 主程序。

## 已验证

- GitHub Actions `Build LCDock Plugin dylib` 全部步骤成功：ObjC shim 与 Swift 插件源码已由 Xcode 27.2 编译为 arm64 Mach-O dylib。
- 导出入口 `LCDockPluginStart` 存在；二进制含 `LCDPController`、`box.dock.recent.v1`、`lcdock.plugin.entry`、`LCDockSharedDefaults`、`LCDockIsHostProcess`。
- 尚未在 iPhone 真机安装运行验证；宿主对象读取、设置入口识别、图标缓存与重启用的是运行时反射/ObjC 接口，需要真机反馈后继续微调。

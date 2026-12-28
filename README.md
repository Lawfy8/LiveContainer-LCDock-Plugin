# LCDock 独立插件

`LCDock.dylib` 是注入 LiveContainer 宿主的独立插件，不修改、不重打包 LiveContainer 本体。

- GitHub：`https://github.com/Lawfy8/LiveContainer-LCDock-Plugin`
- 构建记录：`https://github.com/Lawfy8/LiveContainer-LCDock-Plugin/actions/runs/52250103954`（xcode-27 / Xcode 27.2，含 ad-hoc 签名验证，全部成功）
- 产物：`dist/LCDock.dylib`，1,048,864 字节，arm64，`install_name=@rpath/LCDock.dylib`，**已在 CI 中 ad-hoc 签名**（LC_CODE_SIGNATURE offset `0xFF750`，size 2320，SHA-256 `51d617b3682eb6883c16d1d017fc7a1954c0f8ef3bc9b683df99988d449dc3d6`）。
- 安全修复：已移除对 Swift `@Published apps` 的不安全 ObjC KVC 访问，避免 3.8.18 闪退；任务列表只通过只读 Swift Mirror 读取。

- 仅当进程是 `com.kdt.livecontainer` 宿主时启用；Guest 中不加载。
- 设置入口只出现在 LiveContainer 主界面的「设置」标签页底部：`Dock 与星点`。
- 依赖宿主已包含 `MultitaskDockManager`、`LCUtils.launchMultitaskGuestApp`、`DecoratedAppSceneViewController`。

## 安装

1. 在 LiveContainer 设置里连点版本号 5 次，打开隐藏的开发者选项，启用「Load Tweaks to LiveContainer Itself / 向 LiveContainer 加载模块」（`LCLoadTweaksToSelf`）。
2. 按 LiveContainer 版本放到宿主实际扫描的目录：
   - **3.8.16 及更早**：`Documents/Tweaks/` 根目录。
   - **3.8.18 及更新（含本用户截图版本）**：`Documents/Tweaks/UIAddOns/`（若存在且启用）或 `Documents/Tweaks/global/`。3.8.18 的宿主 TweakLoader 不再扫描 `Tweaks` 根目录里的散装 dylib。
3. 先直接使用已签名的 `LCDock.dylib`，不要再手动改签名；若 LC 仍要求 LC 证书签名，再用 Tweaks 页面的签名操作覆盖签名。
4. 完全退出并重新打开 LiveContainer。
5. 进入 LiveContainer 的「设置」标签页，「多任务」一栏正下方会出现原生样式的「Dock 与星点」行（右侧显示“已加载 · N 任务”）；点击打开设置。入口只在 LC 设置页显示，其他标签页自动隐藏。

注意：开发者选项会加载私有全局 Tweaks 目录里所有可用 dylib。安装前备份 LC 数据；如果 LC 无法启动，用 iOS「文件」移除 `Documents/Tweaks/LCDock.dylib` 后重开。

## 说明

独立插件通过 Objective-C runtime 访问宿主的 `MultitaskDockManager` 与 `LCUtils`，不包含修改后的 LiveContainer 主程序。

## 已验证

- GitHub Actions `Build LCDock Plugin dylib` 全部步骤成功：ObjC shim 与 Swift 插件源码已由 Xcode 27.2 编译为 arm64 Mach-O dylib。
- 导出入口 `LCDockPluginStart` 存在；二进制含 `LCDPController`、`box.dock.recent.v1`、`lcdock.plugin.entry`、`LCDockSharedDefaults`、`LCDockIsHostProcess`。
- 尚未在 iPhone 真机安装运行验证；宿主对象读取、设置入口识别、图标缓存与重启用的是运行时反射/ObjC 接口，需要真机反馈后继续微调。
- 版本适配：宿主判定不绑定具体版本或 bundle id；通过 `objc_getClassList` 查找任意模块名里的 `MultitaskDockManager` / `LCUtils`，并用 `lcGuestAppId`、`isLiveProcess`、`lcMainBundle` 区分宿主与 Guest。已按 3.8.16 与 3.8.18 源码差异更新。
- Dock 在启用后即使最近任务为 0 也会显示星点胶囊；展开会显示“暂无任务”。运行中的多任务应用仅通过只读 Swift Mirror 读取（不使用会崩溃的 KVC），任务数会显示在设置入口右侧。
- 入口定位：每 0.25 秒扫描设置页中的「多任务」行坐标，把入口窗口贴在它下方并跟随滚动；只在实际位置变化时更新窗口，避免打断触摸。点击时直接从 LC 主窗口 rootViewController 弹出 SwiftUI 设置页。

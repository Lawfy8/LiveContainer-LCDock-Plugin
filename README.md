# LCDock 独立插件

`LCDock.dylib` 是注入 LiveContainer 宿主的独立插件，不修改、不重打包 LiveContainer 本体。

- 仅当进程是 `com.kdt.livecontainer` 宿主时启用；Guest 中不加载。
- 设置入口只出现在 LiveContainer 主界面的「设置」标签页底部：`Dock 与星点`。
- 依赖宿主已包含 `MultitaskDockManager`、`LCUtils.launchMultitaskGuestApp`、`DecoratedAppSceneViewController`。

## 安装

1. 将 `LCDock.dylib` 放入 LiveContainer 的全局模块目录（宿主可加载的 Tweaks 目录）。
2. 在 LiveContainer 设置中启用「向 LiveContainer 加载模块 / LCLoadTweaksToSelf」。
3. 完全退出并重新打开 LiveContainer。
4. 进入 LiveContainer → 设置，底部会出现「Dock 与星点」入口。

## 说明

独立插件通过 Objective-C runtime 访问宿主的 `MultitaskDockManager` 与 `LCUtils`，不包含修改后的 LiveContainer 主程序。

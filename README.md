# PDDLiquidGlass

拼多多 iOS 26 全局液态玻璃（Liquid Glass）与原生玻璃底栏注入插件（`arm64` `.dylib`）。

## 功能说明

- **全局放开 iOS 26 液态玻璃**：在启动阶段 Hook `NSBundle` 的 `objectForInfoDictionaryKey:` 与 `infoDictionary`，将 `UIDesignRequiresCompatibility` 覆盖为 `NO`，让系统原生导航栏、返回按钮、原生弹窗、半页菜单与分享面板等恢复 iOS 26 液态玻璃样式。
- **开启拼多多内置原生玻璃底栏（`Duo`）**：打开 `AMTabBarControllerManager.duoSystemTabBarEnabled`、`AMDuoTabBarPageSnapshot.experimentOn` 与 `AMNewTabBarController.duoCapsuleActive` 本地开关。
- **普通底栏玻璃兜底**：针对仍走 `AMNewTabBar` 渲染的页面，隐藏原有实色背景图、顶部分割线与旧模糊层，并叠加原生 `UIGlassEffect`（`UIVisualEffectView`）悬浮玻璃胶囊底栏。

## 构建产物

每次推送 `src/**` 或 `.github/workflows/build.yml` 时，GitHub Actions 会自动使用 `clang` 编译 `arm64` 动态库 `PDDLiquidGlass.dylib` 并发布至 [Releases](../../releases)。

## 使用方式

1. 从 [Releases](../../releases) 下载最新的 `PDDLiquidGlass.dylib`。
2. 使用巨魔 / 签名工具将 `PDDLiquidGlass.dylib` 注入已砸壳的拼多多 IPA 并重签安装。
3. 如遇到部分系统组件仍在构造函数前读取原始 `Info.plist`，建议在注入时一并移除 `Info.plist` 中的 `UIDesignRequiresCompatibility` 键值以获得最完整的全局效果。

> 仅供个人学习与界面体验研究，请勿用于商业用途。

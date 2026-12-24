# DockMin

一个 macOS 菜单栏小工具：**点击前台应用自己的 Dock 图标，最小化它的窗口**，让 macOS 拥有类似 Windows 任务栏点击行为。

macOS 原生只支持「激活未运行的应用」和「还原已最小化的应用」，缺少「点击当前前台应用的图标 → 最小化」这一行为，DockMin 只补这一个缺口。

## 功能

| 场景 | 行为 | 来源 |
|---|---|---|
| 点未激活应用的 Dock 图标 | 激活该应用 | 系统原生 |
| 点已最小化应用的 Dock 图标 | 还原窗口 | 系统原生 |
| **点前台应用自己的 Dock 图标** | **最小化它的窗口** | DockMin |
| 再点一次（窗口已最小化） | 还原窗口，且不会被再次最小化 | DockMin + 系统 |

其他特性：

- **设置窗口**：菜单栏图标 →「设置…」打开，集中管理开机自启、权限、菜单栏图标、外观、语言
- **外观**：跟随系统 / 浅色 / 深色，三选一，切换即时生效
- **中英文切换**：设置窗口内切换，界面与菜单即时生效
- 支持**多显示器**，Dock 在主屏或副屏均可正常识别
- 支持 Dock 在底部 / 左侧 / 右侧任意位置
- 通过 Dock 的辅助功能树读取每个应用图标的真实坐标，不受系统语言影响
- 开机自启开关（LaunchAgent 方式）
- 单实例菜单栏常驻，不占用 Dock 位置

## 系统要求

- macOS 12 或更高（已在 macOS 26 上验证）
- 需要授予「辅助功能」权限

## 安装

### 方式一：使用已打包的应用

1. 把 `DockMin.app` 拖进 `/Applications`
2. 双击打开，菜单栏会出现一个图标
3. 首次运行会提示授权，前往 **系统设置 → 隐私与安全性 → 辅助功能**，勾选 DockMin
4. 退出并重新打开 DockMin（事件监听在启动时创建，授权后需要重启才生效）

### 方式二：从源码编译

```bash
# 1. 创建代码签名身份（只需执行一次）
bash sign_setup.sh

# 2. 编译 + 签名 + 安装到 /Applications
bash make_app.sh
```

`make_app.sh` 会自动完成：SwiftPM release 编译 → 组装 .app 包 → 代码签名 → 安装到 `/Applications`（无写权限时回退到 `~/Applications`）→ 刷新 LaunchServices 缓存。

## 使用

打开后菜单栏出现 DockMin 图标，功能自动生效，无需额外操作：

1. 把任意应用切到前台，确保它有可见窗口
2. 点击该应用**自己的** Dock 图标
3. 窗口最小化；再点一次则还原

菜单项：

- **设置…**：打开设置窗口（开机自启、辅助功能权限、菜单栏图标、外观、语言、版本号）
- **开机自启**：勾选后登录时自动启动
- **辅助功能权限…** / **输入监控权限…**：跳转到对应系统设置页
- **隐藏菜单栏图标**：隐藏图标后应用继续在后台工作；隐藏状态下再次打开 DockMin.app，图标会重新出现
- **退出 DockMin**

## 实现原理

### 1. 全局点击监听

用 `CGEvent.tapCreate(tap: .cgSessionEventTap, options: .defaultTap)` 监听鼠标按下/抬起事件。

> 这里必须用 `.defaultTap`（主动型，只透传不修改事件）而不是 `.listenOnly`。`.listenOnly` 在新版 macOS 上需要「输入监控」权限，仅授权「辅助功能」时监听会创建成功但收不到任何事件。

### 2. 定位 Dock 图标

不通过窗口列表或屏幕边距推算（多显示器下不可靠），而是读取 Dock 进程的辅助功能树：

```
AXUIElementCreateApplication(com.apple.dock 的 pid)
  └─ 递归遍历子元素
       └─ subrole == "AXApplicationDockItem" 的节点 = 应用图标
            ├─ AXPosition / AXSize → 图标的屏幕矩形
            └─ AXTitle → 应用名称
```

这样无论 Dock 在哪块屏幕、在哪个方向，拿到的都是真实坐标。

### 3. 判定逻辑

在鼠标抬起约 0.25 秒后执行检查：

```
1. 点击位置是否落在某个应用图标矩形内？         否 → 跳过
2. 点击图标对应的应用 == 当前前台应用？         否 → 跳过（交给系统激活）
3. 点击瞬间该应用有可见窗口？                   否 → 跳过（这是还原操作）
4. 点击后是否冒出了新窗口？                     是 → 跳过（刚被还原）
5. 以上都满足 → 通过 Accessibility API 把该应用的
   标准窗口（AXStandardWindow）的 AXMinimized 设为 true
```

第 3、4 条专门解决「还原窗口后立刻又被最小化」的问题：当应用仍是前台但窗口已全部最小化时，点击图标触发的是还原而非最小化。

### 4. 开机自启

写入 `~/Library/LaunchAgents/com.aitrae.dockmin.plist`，`RunAtLoad` 为 true，登录时执行 `open -a <应用路径>`。

未使用 `SMAppService`（系统原生登录项接口），因为它依赖可信签名身份，自签名证书场景下会返回 `.notFound`。

## 项目结构

```
DockMin/
├── Package.swift                     SwiftPM 包定义（macOS 12+）
├── Info.plist                        应用包信息（LSUIElement = true）
├── Sources/DockMin/
│   ├── main.swift                    程序入口
│   ├── AppDelegate.swift             菜单栏、权限引导、设置窗口入口
│   ├── SettingsViewController.swift  设置窗口界面（AppKit）
│   ├── SettingsWindowController.swift 设置窗口容器
│   ├── L10n.swift                    中英文文案与语言偏好
│   ├── Appearance.swift              深浅色外观（跟随系统 / 浅色 / 深色）
│   ├── DockMonitor.swift             全局事件监听与点击判定
│   ├── DockTiles.swift               读取 Dock 图标坐标（AX）
│   ├── Minimizer.swift               通过 AX 最小化窗口
│   ├── LoginItemManager.swift        LaunchAgent 写入/删除
│   └── Log.swift                     文件日志
├── Tools/make_icon.swift             应用图标绘制脚本
├── Resources/AppIcon.icns            应用图标
├── make_app.sh                       编译 + 签名 + 安装
└── sign_setup.sh                     创建自签名代码签名身份
```

## 代码签名说明

应用使用**固定的自签名证书**（`DockMin Code Signing`）签名，而不是 ad-hoc 临时签名。

原因：ad-hoc 签名的应用无法被加入「辅助功能」白名单（选择框里是灰的、选不中），而且每次重新编译签名都会变、权限需要反复重新授予。使用固定自签名证书后，重新编译安装不会导致辅助功能授权失效。

`sign_setup.sh` 会把证书导入登录钥匙串，只需执行一次。

## 日志与排查

运行日志位于 `~/Library/Logs/DockMin.log`，记录了启动状态、事件监听状态、每次点击的判定结果。

```bash
cat ~/Library/Logs/DockMin.log
```

常见问题：

| 现象 | 原因 | 处理 |
|---|---|---|
| 点击完全没反应 | 未授予「辅助功能」权限 | 系统设置中勾选 DockMin 后重启应用 |
| 还原窗口后又被最小化 | 判定条件不完整 | 已有窗口快照保护，若仍出现请附日志反馈 |
| 某块屏幕的 Dock 无效 | 图标坐标未读取到 | 查看日志中 `Dock 图标数` 是否正常 |
| 应用不在「应用程序」里 | 安装到了用户目录 | 重新执行 `make_app.sh`，会装到 `/Applications` |
| 系统设置里关掉菜单栏图标无效 | 系统设置中的菜单栏开关按 `NSStatusItem.autosaveName` 身份管理项目；未设置该属性的第三方项目不在其管辖范围内 | 用 DockMin 菜单里的「隐藏菜单栏图标」 |

## 版本记录

| 问题 | 根因 | 修复 |
|---|---|---|
| Dock 点击无反应 | 系统语言为中文时 Dock 进程名为「程序坞」，且该版本 Dock 窗口上报整屏 bounds | 改用屏幕 `frame` 与 `visibleFrame` 差值计算区域 |
| 监听收不到鼠标事件 | `.listenOnly` 需要「输入监控」权限 | 改为 `.defaultTap` 主动型监听 |
| 加不进辅助功能白名单 | ad-hoc 临时签名不被系统认可 | 改用固定自签名证书 |
| 还原后立即又被最小化 | 前台未变导致误判 | 增加可见窗口快照与图标归属判定 |
| 多屏下偶发失效 | 焦点在副屏时 `NSScreen.main` 指向无 Dock 的屏幕 | 遍历所有屏幕定位 |
| 副屏 Dock 点击无效 | 副屏不预留 Dock 空间，差值法失效 | 改为读取 Dock 辅助功能树中的图标坐标 |

## 已知限制

- 应用本身是菜单栏常驻工具，不在 Dock 显示图标（`LSUIElement`），这是设计如此
- 点击 Dock 上的文件夹、废纸篓、分隔符等非应用图标不会触发最小化
- 应用窗口全部在其他桌面空间时，点击图标由系统切换空间，不触发最小化

## 许可证

本项目基于 [MIT License](LICENSE) 开源。

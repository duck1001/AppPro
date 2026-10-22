# 功能清单

## 功能清单

### 7.1 应用信息（ADAppData）

单个 App 的所有信息都在 `ADAppData` 里组装：

| 属性 | 来源 |
|---|---|
| `bundleIdentifier` / `name` / `version` | `LSApplicationProxy` |
| `bundleURL` | `LSApplicationProxy.bundleURL` |
| `diskUsage` / `diskUsageString` | bundle + 数据容器递归统计（`nr_getAllocatedSize`） |
| `installType` | 见 8.1 |
| `purchaseAccount` | `bundle/iTunesMetadata.plist` → `downloadInfo.accountInfo.AppleID` |
| `hasAppStoreApp` | 是否有 App Store 页面（用于头部按钮显隐） |

`currentStoreAccount` 从 `com.apple.AppStore` 偏好里读当前登录的 Apple ID，用来和
`purchaseAccount` 比对。

### 7.2 清除缓存

```objc
+ (void)clearCachesOfRunningApplicationsWithProgress:(void (^)(NSInteger done, NSInteger total, unsigned long long bytes))progress
                                          completion:(void (^)(NSInteger count, unsigned long long bytes))completion;
```

- 范围：用户应用（跳过 `com.apple.*`、`com.opa334.*`、系统路径）
- 目标：每个 App 的 `Library/Caches` 与 `tmp`
- 计数：只有真的删掉且 `appBytes > 0` 才计入
- 展示：`ADProgressHUD`，进度 + 累计体积

### 7.3 权限查看 / 重置

- 读取：`TCCAccessCopyInformationForBundle`（`ADTCC`，dlsym `TCC.framework`）
- 重置：`TCCAccessResetForBundle(kTCCServiceAll, bundle)`
- 重置前先 `SBSApplicationTerminationAssertionCreateWithError`（`ADTerminator`）把进程杀掉，
  否则 TCC 缓存不会立刻生效
- 结果回写操作条副标题（"已重置" → 权限条数）

> 这两个模块是 **C 函数**，不是 ObjC 类。做死代码扫描时不能按"类名出现次数"判，
> 否则会误删（本项目真的误删过一次，后来恢复）。

### 7.4 改名 / 图标

- 名称：`ADSettings.customAppNames[bundleID] = name`，改完调 `iconView._updateLabel`
- 图标：从图标视图取 `contentsImage`，取不到时 `renderInContext` 渲染
- 标识符复制：点 Bundle ID 复制到剪贴板（`isCopyingIdentifier` 防止重复触发）

### 7.5 卸载

**可删除白名单**（`isRemovable`）：仅 App Store 与巨魔/侧载两类返回 YES；
系统类（含 jbroot 内 Sileo/Zebra 装的 deb，由包管理器管理）一律灰。

两种方式，由设置页 `ADUninstallKeepData` 决定默认值：

| 方式 | 实现 |
|---|---|
| 保留数据 | App Store 应用走 `IXAppInstallCoordinator demote`；巨魔直接删 .app，容器不动 |
| 彻底删除 | `LSApplicationWorkspace uninstallApplication:withOptions:`（函数指针调用）；失败时巨魔退回直接删目录+容器 |

```objc
// 返回 BOOL 的私有方法必须用函数指针取，不能 performSelector
// 否则 BOOL 会被当对象 retain，崩在 objc_retain+8
typedef BOOL (*ADUninstallFn)(id, SEL, NSString *, id);
```

### 7.6 RootHide 黑名单

`ADRoothideManager` 读写 roothide 的黑名单配置，卸载/隐藏时把 App 加进去。
入口：长按快捷菜单 + 设置页开关。

### 7.7 主屏快捷菜单

注入三个自定义快捷项（`SBSApplicationShortcutItem`）：

| 类型常量 | 行为 |
|---|---|
| `com.milkway.apppro` | 打开 App Pro 面板 |
| `com.milkway.apppro.clearcaches` | 直接清理该 App 缓存（HUD 进度） |
| `com.milkway.apppro.blacklist.add` / `.remove` | 加入 / 移出 RootHide 黑名单 |

`SBSApplicationShortcutItem` 被 hook，让这三个项被 SpringBoard 当作系统快捷项处理，
从而排到菜单最前面、并显示自定义图标。

---

# 设置页与权限

## 设置页（AppProPrefs）

独立 `PreferenceBundle`，`PreferenceLoader` 入口类 `ADPreferencesController`。
它**只写偏好**，业务逻辑全在 tweak 侧；两边靠 `ADSettings` 的 key 通信。

### 9.1 分组

| 分组 | 行 |
|---|---|
| 头部 | App Pro ·「仅支持 iOS 15-16 RootHide 越狱」 |
| 激活方式 | 上滑手势 / 长按 app 图标 / 清理所有 App 缓存 / 加入 RootHide 黑名单 |
| 常用 | 接口与卸载（二级页） |
| 外观 | 深色 / 浅色 / 自动 |
| 信息 | 使用说明（二级页）、作者 Milkway、版本 |

### 9.2 「接口与卸载」二级页

一页搞定，点行即生效，没有 Done：

- 版本接口：bilin / iosdump / agzy（`ADStoreSource` 0/1/2）
- 卸载方式：保留数据 / 彻底删除（`ADUninstallKeepData`）

### 9.3 偏好 key

```
SwipeUpEnabled            上滑激活
ForceTouchMenuEnabled     长按激活
kAppearance               外观（0 深色 / 1 浅色 / 2 自动）
CustomAppNames            改名表（bundleID → 名称）
ShortcutClearCaches       快捷菜单：清理缓存
ShortcutRootHide          快捷菜单：RootHide 黑名单
ADStoreSource             版本接口
ADUninstallKeepData       卸载方式
```

通知：

```
com.milkway.apppro.swipeup-preferences-changed
com.milkway.apppro.appearance-preferences-changed
```

`ADSettings` 用 KVO 监听自己持有的 `NSUserDefaults` 来触发这两个通知，所以设置一改，
SpringBoard 侧立刻生效（不需要重启）。

> 待优化：这两个 KVO 观察者随 dylib 常驻，属于目前唯一的常驻开销来源。可以改成
> 面板显示时注册、消失时移除。

---

## 权限 / Entitlements

### 10.1 tweak 的权限来自宿主

这是最容易误解的一点：

**tweak 是被注入的 dylib，没有自己的 entitlements。** 它跑在 SpringBoard 进程里，
能用什么权限完全取决于 SpringBoard 自己被签了什么。所以：

- 插件在 SpringBoard 里能做的事 = SpringBoard 自己能做的事
- 想额外拿权限（例如 `com.apple.itunesstored.private`），只有两条路：
  1. 换成独立 app，安装到 `/Applications`，用 `ldid -S entitlements.plist` 签名
  2. 注入到一个本来就有该权限的进程

### 10.2 support/downgrade-entitlements.plist

仓库里保留了一份**独立 app 版降级所需**的权限清单，供将来做 helper app 时直接用：

| 分组 | 权限 |
|---|---|
| 基础 | `platform-application`、`com.apple.private.security.no-sandbox`、`container-manager`、`MobileContainerManager.allowed` |
| 路径白名单 | `com.apple.security.exception.files.absolute-path.read-write`（`/`、`/var/`、`/private/var/`） |
| 存储 | `storage.AppDataContainers`、`storage.AppBundles`、`storage.MobileDocuments` |
| 安装 | `mobileinstall.allowedSPI=All`、`mobileinstall.installation-enabled`、`mobileinstall.upgrade-enabled`、`uninstall.deletion`、`mobile.deleted.AllowFreeSpace` |
| LaunchServices | `coreservices.canmaplsdatabase`、`lsapplicationworkspace.rebuildappdatabases` |
| 标识符 | `lsapplicationproxy.deviceidentifierforvendor`、`launchservices.clearadvertisingid` |
| **降级** | **`com.apple.itunesstored.private`** |

签名方式（独立 app 场景）：

```make
DBF_CODESIGN_FLAGS = -Sentitlements.plist   # theos 没有 <NAME>_ENTITLEMENTS 这个变量
```

### 10.3 运行时自检

`ADStoreInstaller` 里有一段权限审计：用私有 `SecTask` API 把上面 13 个关键项逐个探测，
打一行日志：

```
[AppPro] 宿主权限 11/13，缺: com.apple.itunesstored.private, …
```

`SecTask` 的头文件不在 SDK 里，需要手工声明：

```objc
typedef struct __SecTask *SecTaskRef;
extern SecTaskRef SecTaskCreateFromSelf(CFAllocatorRef allocator);
extern CFTypeRef SecTaskCopyValueForEntitlement(SecTaskRef task, CFStringRef entitlement, CFErrorRef *error);
```

---

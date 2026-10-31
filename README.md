# App Pro · 开发说明书

> 包名 `com.milkway.apppro` · 版本 **0.0.40** · 仅支持 iOS 15–16 RootHide 越狱
> 注入 SpringBoard：上滑图标 / 长按图标呼出应用管理面板。

---

## 1. 项目是什么

一个注入 **SpringBoard** 的插件。在桌面图标上上滑，或长按图标 → 快捷菜单，弹出该 App 的面板，
直接查看与操作单个 App 的数据、缓存、权限、版本。

面板不是独立 App，是 present 在 SpringBoard 根 VC 上的自定义转场控制器，背景半透明，能看到桌面。
设置页是独立的 PreferenceBundle（`AppProPrefs`），只写偏好，不参与主流程。

```
上滑 / 长按图标
  └─ SBIconView → SBIcon → bundleIdentifier
       └─ ADAppData（路径 / 版本 / 体积 / 安装来源 / App Store ID）
            └─ ADDataViewController（自定义转场）
                 ├─ 主表格（ADMainDataSource）：管理区操作条 + 容器 + App Groups + 更多信息
                 ├─ 操作条（ADActionsBarView）：角标 / 清缓存 / 清数据 / 重置权限 / 降级 / 卸载
                 └─ 更多信息（ADMoreDataSource）
```

---

## 2. 目录结构

```
AppData/
├─ Makefile                     # Theos 工程定义（TWEAK + BUNDLE）
├─ control                      # deb 元信息（Package: com.milkway.apppro）
├─ AppPro.plist                 # 注入过滤（仅 com.apple.springboard）
├─ AppData/
│  ├─ AppData.xm                # 入口 hook：上滑手势、长按菜单、快捷项分发、图标透明度兜底
│  ├─ Headers.h                 # 私有 API 声明（SBIconView、LSApplicationProxy、SBApplication…）
│  ├─ AppData-Prefix.pch        # 公共头 + ASYNC/DISPATCH_AFTER 宏
│  ├─ Classes/
│  │  ├─ Model/ADAppData.{h,m}          # 单个 App 的数据模型与全部操作
│  │  ├─ Controller/
│  │  │  ├─ ADDataViewController.{h,m}  # 面板本体（转场、模糊、图标隐藏、自动收起）
│  │  │  ├─ ADDowngradeViewController.m # 历史版本列表 + 下载安装
│  │  │  ├─ DataSource/ADMainDataSource.m  # 主表格 + 操作条 + 长按菜单
│  │  │  ├─ DataSource/ADMoreDataSource.m  # 更多信息
│  │  │  └─ Cells/ADActionsBarView.{h,m}   # 操作条（图标/标题/副标题/加载圈/置灰）
│  │  ├─ Helpers/ADHelper.{h,m}         # 图标解析、IPA 安装、快捷项文案、文件管理器跳转
│  │  ├─ Helpers/ADSettings.{h,m}       # 偏好读写（suite com.milkway.apppro）
│  │  ├─ Helpers/ADAppearance.m         # 配色、模糊样式、活动指示器
│  │  ├─ Tools/ADTCC.{h,m}              # TCC 符号动态加载
│  │  ├─ Tools/ADTerminator.{h,m}       # 终止进程断言符号
│  │  ├─ Tools/ADRoothideManager.{h,m}  # RootHide 配置读写（只写文件，不碰进程）
│  │  ├─ Tools/ADStoreClient.{h,m}      # 历史版本接口（三源）+ 安装包地址解析
│  │  ├─ Tools/ADIPAInstaller.{h,m}     # 接口下发 .ipa → 下载 → 安装（单任务）
│  │  ├─ Tools/ADZipArchive.{h,m}       # IPA 解包（含 CRC 校验）
│  │  └─ Presentation/…                 # 自定义转场管理
│  └─ Vendors/NRFileManager/            # 目录体积计算
├─ AppProPrefs/                 # 设置面板（PreferenceBundle）
└─ layout/                      # 安装布局（dylib / PreferenceLoader / PreferenceBundle）
```

---

## 3. 构建

设备：iPhone15,3 · iOS 16.2 · roothide。工具链：Theos（roothide 分支）+ iPhoneOS 16.5 SDK。

```bash
export THEOS=/opt/theos            # roothide/theos，需 --recursive 拉全
cd AppData
make package FINALPACKAGE=1 THEOS_PACKAGE_SCHEME=roothide ARCHS=arm64e \
     TARGET=iphone:clang:16.5:15.0
```

产物：`packages/com.milkway.apppro_0.0.40_iphoneos-arm64e.deb`

打包源码：

```bash
tar -czf AppPro-0.0.40-1-src.tar.gz -C work \
  --exclude='.theos' --exclude='packages' --exclude='.DS_Store' \
  --exclude='*.o' --exclude='*.d' --exclude='*.deb' AppData
```

注意：

- `release` 构建里 `NSLog` 被 pch 宏掉（`#ifdef DEBUG`），现场排障要用 debug 包。
- 私有 API 返回 BOOL/结构的，一律 `methodForSelector` 取函数指针，不要 `performSelector`。
- ARC 下把 ObjC 指针转 CF 类型必须 `__bridge`。

---

## 4. 产品规则

### 4.1 安装来源判定（`ADAppData.computeInstallType`）

| 来源 | 判定条件 | 卸载 | 降级 |
|---|---|---|---|
| 固件应用 | `/System/` 或 `/Applications/` 前缀 | ❌ | ❌ |
| 越狱 deb | jbroot 内 `/Applications/`（路径特征 `.jbroot-<8+hex>/Applications/`） | ❌ | ❌ |
| App Store | `_MASReceipt/receipt` 存在，或 `iTunesMetadata` + `isAppStoreVendable` | ✅ | 仅第三方 |
| TrollStore / 侧载 | 以上都不满足，或 `.app` 父目录有 `_TrollStore` 标记 | ✅ | ❌ |

- `iTunesMetadata.plist` 单独不算 App Store 证据（解密 IPA 常残留）。
- jbroot 匹配是纯字符串模式，不做目录列举（SpringBoard 沙盒下列不出来）。

### 4.2 卸载

**只有「彻底删除」一种行为**：应用 + 数据容器一起清除。
实现：`LSApplicationWorkspace -uninstallApplication:withOptions:`；TrollStore 应用失败时退回删 bundle + 数据容器。

### 4.3 清除数据

- 删除 `Library / Documents / tmp` 内容，重建 `Library/Preferences`，不碰 App Groups。
- 只弹「确认 / 取消」，不要求输入文字。
- 系统应用会多一行「删除后无法恢复」的提示，但不禁用。
- 清完数据同时重置该 App 的 TCC 权限，保证"下次打开像第一次"。

### 4.4 权限重置

- 逐个 TCC 服务重置（`TCCAccessResetForBundle`），再补一次 `kTCCServiceAll`。
- 定位权限单独用 `CLLocationManager` 重置。
- 返回值统计失败项，界面显示 `已重置` / `部分失败` / `失败`。

### 4.5 降级（只走接口下发文件）

**不扫描本地 IPA，也不走 App Store 下单。** 流程：

1. 点「降级」→ 打开历史版本面板（只显示：标识符、当前版本、历史版本列表）。
2. 选版本 → 解析安装包地址：
   - 设置里配置了「文件接口」模板 → 按模板拼（占位符 `{trackId}` `{externalId}` `{bundleId}` `{version}`）；
   - 否则用版本接口行里返回的 `download_url` / `url` / `ipa` 等字段。
3. 没有地址 → 弹窗提示去设置里配置，不发请求。
4. 有地址 → `ADIPAInstaller` 下载（带进度）→ `ADZipArchive` 解包（CRC 校验）→
   `LSApplicationWorkspace -installApplication:withOptions:` 原地覆盖安装（同 bundle id，保留数据容器）。
5. 全程单任务：正在下载/安装时整张版本表不接受新点击，`ADIPAInstaller` 内部再拦一层。

版本列表接口（三选一，失败自动换下一个）：

| 源 | 请求 |
|---|---|
| bilin | `GET https://apis.bilin.eu.org/history/{trackId}` |
| iosdump | `GET https://iosdump.apdoilaan.work/history/{trackId}` |
| agzy | `POST https://app.agzy.cn/searchVersion`，body `appid={trackId}` |

三个源只负责"列版本"，安装包必须由文件接口或 `download_url` 提供。

### 4.6 RootHide 黑名单

- 写 `RootHideConfig.plist` 的 `appconfig` 字典：`bundleID → BOOL`。
- 路径优先从插件自身镜像反推（`dladdr`），再兜底 `/var/jb`、目录扫描、`JBROOT` 环境变量；
  配置位置同时兼容真实路径 `/var/mobile/Library/RootHide/` 与 jbroot 内路径。
- 写完回读校验，值不对判失败并提示。
- 只写配置，不动 App 进程；生效时机交给用户（重开 App 或 respring）。

### 4.7 文件管理器

设置 › App Pro › 接口与文件 › 文件管理器，可选 **Filza（默认）/ Fila**。
打开容器目录时按选择优先尝试对应 scheme，失败自动回退另一个，再回退 iFile，全失败才提示。

---

## 5. 设置项（NSUserDefaults suite `com.milkway.apppro`）

| key | 类型 | 默认 | 说明 |
|---|---|---|---|
| `SwipeUpEnabled` | BOOL | YES | 上滑手势 |
| `ForceTouchMenuEnabled` | BOOL | NO | 长按图标注入快捷项 |
| `kAppearance` | INTEGER | 0 | 0 深色 / 1 浅色 / 2 自动 |
| `CustomAppNames` | DICT | — | bundleID → 自定义名称 |
| `ShortcutClearCaches` | BOOL | YES | 快捷菜单：清理缓存 |
| `ShortcutRootHide` | BOOL | YES | 快捷菜单：RootHide 黑名单 |
| `ADStoreSource` | INTEGER | 0 | 0 bilin / 1 iosdump / 2 agzy |
| `ADFileManager` | INTEGER | 0 | 0 Filza / 1 Fila |
| `ADIPADownloadTemplate` | STRING | "" | 安装包文件接口模板 |

跨进程通知：`notify_post("com.milkway.apppro.preferences-changed")`，
SpringBoard 侧收到后同步偏好并转发本地通知。

---

## 6. 本轮修复记录（0.0.39 → 0.0.40）

- 修 `ADAppData.m` 的 ARC 桥接错误（`(CFURLRef)` → `__bridge`），源码可正常编译。
- 降级改为接口下发文件：删除本地 IPA 扫描与 App Store 下单；版本面板重写为
  「标识符 / 当前版本 / 历史版本」三段式。
- 降级按钮、操作条按钮、快捷菜单动作全部加防重复点击（动作锁 / 0.35s 节流 / 安装单任务）。
- 清除数据只保留「确认 / 取消」弹窗；系统应用追加不可恢复提示；清数据后一并重置权限。
- 卸载只保留彻底删除。
- 新增文件管理器选择（Filza / Fila，默认 Filza）。
- RootHide 配置路径改为 dladdr 反推 + 多路径兼容，修掉"SpringBoard 里枚举不到目录导致功能失效"。
- 更多信息页数据改为同步读取，修掉异步写属性不刷新的问题；`(null)` 显示修掉。
- 角标 setter 补 respondsToSelector 判空；输入框改数字键盘。
- 长按预览、上下文菜单预览补 nil 保护与尺寸修复。
- 清缓存 / 批量清缓存统一删隐藏文件，统计口径与删除口径一致。
- RootHide 加载圈不再覆盖按钮置灰状态。
- 解包增加 CRC32 校验；安装后清理临时目录。
- 设置页版本号对齐 0.0.40；适配 iOS 15/16 的 udevs/私有 API 调用保持原样。

---

## 7. 排障

```bash
# debug 包才有的日志
log stream --predicate 'eventMessage CONTAINS "[AppPro]"'

# 装完或改完 SpringBoard tweak
killall -9 SpringBoard
```

关键日志：

```
[AppPro] 面板已存在，忽略重复弹出
[AppPro] 黑名单 xxx -> 加入，回读=是
[AppPro] 找不到 RootHide 配置目录，黑名单不可用
[AppPro] install threw: …
```

---

## 8. 来源与致谢

- 面板骨架：**Fouad Raheb** 的 AppData（`ADAppearance` / 转场 / 部分控制器）。
- 目录体积统计：**Nikolai Ruhe** 的 `NRFileManager`。
- 其余功能迭代与 UI：**Milkway**。

上游 AppData 仓库未附 LICENSE，对外分发前需自行确认授权。

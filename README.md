# App Pro · 开发手册

> 包名 `com.milkway.apppro` · 版本 **0.0.40** · 仅支持 **iOS 15–16 RootHide 越狱**
> 仓库：`duck1001/AppPro`（private）· 注入 **SpringBoard**

这是一个注入 SpringBoard 的应用管理面板：在桌面图标上**上滑**，或**长按图标 → 快捷菜单**，
当场查看和操作这个 App 的数据、缓存、权限、版本，不需要进 App、不需要电脑。

---

## 0. 快速开始

### 0.1 构建（本地 Theos）

依赖：roothide 版 Theos、iPhoneOS 16.5 SDK、`ldid`、`xz`、`dpkg`。

```bash
export THEOS=$HOME/theos          # git clone --recursive https://github.com/roothide/theos.git
cd AppPro
make package \
  FINALPACKAGE=1 \
  THEOS_PACKAGE_SCHEME=roothide \
  ARCHS=arm64e \
  TARGET=iphone:clang:16.5:15.0 \
  SYSROOT=$HOME/sdks/iPhoneOS16.5.sdk \
  ISYSROOT=$HOME/sdks/iPhoneOS16.5.sdk
```

产物：`packages/com.milkway.apppro_0.0.40_iphoneos-arm64e.deb`

### 0.2 安装

```bash
dpkg -i com.milkway.apppro_0.0.40_iphoneos-arm64e.deb
killall -9 SpringBoard
```

装完在「设置」里会多出 **App Pro** 一栏（PreferenceLoader）。

### 0.3 打包源码

```bash
tar -czf AppPro-0.0.40-src.tar.gz \
  --exclude='.git' --exclude='.theos' --exclude='packages' \
  --exclude='*.o' --exclude='*.d' --exclude='*.deb' .
```

---

## 1. 定位与设计约束

面板不是独立 App，是 present 在 SpringBoard 根视图控制器上的自定义转场控制器；
背景是 `UIVisualEffectView` 毛玻璃，能看到桌面。设置页是独立的 PreferenceBundle，
只写偏好，不参与主流程。

三条硬约束，后面所有取舍都来自它们：

1. **不改变 App 的签名和沙盒。** 安装、卸载、权限重置、终止进程全部走系统 API 或私有 daemon，
   插件只做"入口"。
2. **不收集凭证。** 需要 Apple ID 密码的环节交给系统自己的弹窗，插件不碰。
3. **面板必须轻。** 它常驻在 SpringBoard 进程里，任何常驻对象、定时器、观察者都要算成本。

---

## 2. 目录结构

```
AppPro/
├─ .github/workflows/build.yml      # GitHub Actions：macos-15 + roothide Theos
├─ .gitignore
├─ Makefile                         # Theos 工程（TWEAK + BUNDLE）
├─ control                          # deb 元信息
├─ AppPro.plist                     # 注入过滤（仅 com.apple.springboard）
├─ README.md                        # 本文件
├─ layout/                          # 安装布局（dylib / PreferenceLoader / PreferenceBundle）
├─ support/                         # 独立 app 版参考的 entitlements（不参与本包签名）
├─ AppData/
│  ├─ AppData.xm                    # 入口 hook：上滑手势、长按菜单、快捷项分发、图标透明度兜底
│  ├─ AppData-Prefix.pch            # 公共头 + ASYNC / DISPATCH_AFTER 宏
│  ├─ Headers.h                     # 私有 API 声明（SBIconView / LSApplicationProxy / SBApplication…）
│  ├─ Classes/
│  │  ├─ Model/
│  │  │  └─ ADAppData.{h,m}             # 单个 App 的模型：路径/版本/体积/来源/操作
│  │  ├─ Controller/
│  │  │  ├─ ADDataViewController.{h,m}  # 面板本体（转场、模糊、自动收起）
│  │  │  ├─ ADDowngradeViewController.m # 历史版本 / 降级
│  │  │  ├─ DataSource/
│  │  │  │  ├─ ADMainDataSource.m       # 主表格：操作条 + 容器 + App Groups + 更多信息入口
│  │  │  │  └─ ADMoreDataSource.m       # 更多信息（可展开段落）
│  │  │  └─ Cells/
│  │  │     ├─ ADActionsBarView.{h,m}   # 操作条：图标 / 标题 / 副标题 / 加载圈 / 置灰
│  │  │     ├─ ADTitleSectionHeaderView
│  │  │     └─ ADExpandableSectionHeaderView
│  │  ├─ Helpers/
│  │  │  ├─ ADHelper.{h,m}              # 图标解析、IPA 安装、快捷项、打开目录
│  │  │  ├─ ADSettings.{h,m}            # 偏好读写（suite com.milkway.apppro）
│  │  │  └─ ADAppearance.m              # 颜色、模糊样式、活动指示器
│  │  ├─ Presentation/
│  │  │  ├─ ADDataPresentationManager    # 转场代理 + 配置
│  │  │  ├─ ADDataPresentationController # 尺寸、dimming view、容器布局
│  │  │  ├─ ADDataPresentationAnimator   # 弹出/收起动画（transform + alpha）
│  │  │  └─ ADProgressHUD.{h,m}          # 环形进度浮层
│  │  └─ Tools/
│  │     ├─ ADTCC.{h,m}                  # TCC 符号动态加载
│  │     ├─ ADTerminator.{h,m}           # 终止进程断言
│  │     ├─ ADRoothideManager.{h,m}      # RootHideConfig.plist 读写
│  │     ├─ ADStoreClient.{h,m}          # 版本历史三源 + download_url 解析
│  │     ├─ ADStoreInstaller.{h,m}       # SKUIItemStateCenter 覆盖安装（appExtVrsId）
│  │     ├─ ADIPAInstaller.{h,m}         # 接口下发 .ipa：下载 → 解包 → 安装
│  │     └─ ADZipArchive.{h,m}           # 纯 zlib 的 zip 解包（CRC 校验 / 防穿越）
│  └─ Vendors/NRFileManager/             # 目录体积统计（Nikolai Ruhe）
└─ AppProPrefs/                          # 设置面板
   ├─ ADPreferencesController.m          # 六段式主界面
   ├─ Classes/Cells/…                    # 开关 / 头部 cell
   ├─ Classes/Controllers/
   │  ├─ ADSelectListTableViewController # 通用单选列表
   │  └─ ADStoreSettingsViewController   # 降级版本源选择
   └─ Info.plist
```

---

## 3. 架构

### 3.1 进程与注入

| 项 | 值 |
|---|---|
| 注入目标 | `com.apple.springboard` |
| 运行身份 | mobile（继承 SpringBoard 的 entitlements，插件自身没有签名权限） |
| 设置页 | Preferences 进程里的 `PreferenceBundles/AppProPrefs.bundle` |
| 进程间通信 | `notify_post("com.milkway.apppro.preferences-changed")` + `NSUserDefaults` |

设置页写 `NSUserDefaults(suite: com.milkway.apppro)` → `notify_post` → SpringBoard 侧的
`ADSettings` 收到后 `synchronize`，再发两条本地通知（外观 / 上滑），面板据此重绘。

### 3.2 面板生命周期

```
上滑 / 长按快捷项
  └─ SBIconView / SBIconImageView
       └─ bundleIdentifier
            └─ ADAppData（同步读取 LSApplicationProxy + Info.plist）
                 └─ ADDataViewController（自定义转场 present 在 SpringBoard 根 VC 上）
                      ├─ 主表：操作条 + 容器 + App Groups
                      ├─ 更多信息：内部版本 / 系统要求 / 协议 / 后台模式 / 授权条目
                      └─ 降级：历史版本 → 下载安装 / 商店覆盖安装
```

关键点：

- **宿主解析**从 `iconView.window.rootViewController` 往下找，遇到已存在的
  `ADDataViewController` 就停下——面板自己不能当宿主，否则会在旧面板上再叠一层。
- 切换 App 时先 `dismiss` 旧面板，在 **dismissal 的 completion** 里再弹新的；
  直接叠着 present 会被 UIKit 丢掉，屏幕上留下上一个 App 的面板。
- 面板不隐藏桌面图标（按用户要求移除了整套 alpha 隐藏逻辑），透明效果直接透出桌面。
- App 启动/退回桌面的过渡动画期间，SpringBoard 会把启动图标贴在所有窗口之上，
  所以面板会等启动状态结束（最多约 1.5 秒）再弹，避免那个图标压在面板上。
- 上滑进多任务 / 切 App：监听名字里带 `Switcher` 的 `Will/Begin/DidAppear` 通知，自动收起面板。

### 3.3 数据模型（ADAppData）

`initWithBundleIdentifier:` 时一次性组装：

| 属性 | 来源 |
|---|---|
| `bundleIdentifier` / `version` / `bundleURL` / `dataContainerURL` | `LSApplicationProxy` |
| `appGroups` | `groupContainerURLs`（key 排序） |
| `diskUsage` / `diskUsageString` | `LSApplicationProxy.staticDiskUsage` |
| `installType` | `computeInstallType`（见 4.1，结果缓存） |
| `entitlements` / `entitlementsIdentifiers` | `LSApplicationProxy.entitlements`（key 排序） |
| `urlSchemes` / `queriesSchemes` / `activityTypes` / `backgroundModes` | bundle 内 `Info.plist`（同步读取） |
| `minimumOSVersion` / `internalVersion` / `platformVersion` | 同上 |

`isApplication` 为 NO 的图标（文件夹、小组件等）面板会显示"非应用程序"并禁用写操作。

### 3.4 转场与视觉

- `UIModalPresentationCustom` + 自定义 `UIPresentationController`，高度取屏幕 66.66%。
- 背景 `UIBlurEffectStyleSystemUltraThinMaterialDark/Light`，能看到桌面。
- 动画只动 `transform` / `alpha`，不改 `frame`（改 frame 会触发 `viewDidLayoutSubviews`
  → 表格重排 + 模糊重建 → 卡顿）。
- 毛玻璃层**禁止** `shouldRasterize`（会把 backdrop 烘成不含模糊的位图）。
- 角标加载圈显示在按钮图标位置，加载时图标 `alpha 0.25`。

### 3.5 Hook 一览

| 类 | 方法 | 作用 |
|---|---|---|
| `SBIconImageView` | `-initWithFrame:` | 给每个图标图像视图挂常驻上滑手势 |
| `SBApplication` | `-displayName` | 返回自定义名称（改名功能） |
| `SBIconView` | `-setApplicationShortcutItems:` | 往长按菜单前置 App Pro 快捷项（按 type 去重） |
| `SBIconView` | `+activateShortcut:withBundleIdentifier:forIconView:` | 分发快捷项动作 |
| `SBSApplicationShortcutItem` | `-sbh_isSystemShortcut` / `-sbh_shortcutSection` | 让自定义项排在最前、用自定义图标 |

---

## 4. 功能与规则

### 4.1 安装来源判定（`ADAppData.computeInstallType`）

判定顺序（先命中先返回）：

| 顺序 | 条件 | 结果 | 卸载 | 降级 |
|---|---|---|---|---|
| 1 | 路径前缀 `/System/` | 系统 | ❌ | ❌ |
| 2 | 路径前缀 `/Applications/` | 系统 | ❌ | ❌ |
| 3 | 路径含 `.jbroot-<8+位十六进制>/Applications/` | 系统（越狱应用） | ❌ | ❌ |
| 4 | jbroot 根 + `/Applications/` 前缀 | 系统（越狱应用） | ❌ | ❌ |
| 5 | `.app` 父目录有 `_TrollStore` 标记 | TrollStore | ✅ | ❌ |
| 6 | 无 `_CodeSignature/CodeResources` 且无 `embedded.mobileprovision` | TrollStore | ✅ | ❌ |
| 7 | 存在 `_MASReceipt/receipt` | App Store | ✅ | 仅第三方 |
| 8 | 有 `iTunesMetadata.plist` 且 `isAppStoreVendable` | App Store | ✅ | 仅第三方 |
| 9 | `isAppStoreVendable` | App Store | ✅ | 仅第三方 |
| 10 | 其余 | TrollStore | ✅ | ❌ |

要点：

- **`/Applications/` 必须判为系统**：备忘录、快捷指令、设置都在这里。
- **`_TrollStore` 标记在 `.app` 的上一级目录**（`.../Bundle/Application/<UUID>/_TrollStore`），
  UUID 每台设备不同，必须动态取父目录。
- `iTunesMetadata.plist` **单独不算** App Store 证据：解密 IPA 常残留它。
- jbroot 用纯字符串模式匹配，不做目录枚举——SpringBoard 沙盒下枚举不到 `.jbroot-*`。
- 苹果官方应用（`com.apple.` 前缀或固件路径）一律不可降级。

### 4.2 卸载

只有「彻底删除」一种行为：应用 + 数据容器一起清除，弹窗标题 `是否删除 <名字>`，
正文 `应用和数据会一并删除`，只有「删除 / 取消」。

实现：

1. `LSApplicationWorkspace -uninstallApplication:withOptions:`（函数指针调用，返回 BOOL）；
2. TrollStore 应用失败时退回：删 bundle 目录 → 删数据容器。

不可删除的类型（系统应用、jbroot 里的 deb 应用）按钮置灰，副标题分别显示
`系统应用` / `越狱应用`。

### 4.3 清除数据

- 目标：数据容器的 `Library/`、`Documents/`、`tmp/` 内容（App Groups 不动）。
- 先建 `SBSApplicationTerminationAssertion` 把 App 杀掉，再删；删完重建 `Library/Preferences`。
- 清完**同时重置该 App 的 TCC 权限**，保证"下次打开像第一次"。
- 确认弹窗只有「清除 / 取消」；系统应用会多一行"删除后无法恢复"的提示，但不禁用。

### 4.4 清除缓存

- 面板内：只清当前 App 的 `Library/Caches` 与 `tmp`（顶层内容，不递归进子目录）。
- 快捷菜单「清理所有 App 缓存」：遍历正在运行的用户 App，逐个清同样两个目录，带逐项进度。
- 跳过 `com.apple.*`、`com.opa334.*`、固件路径、jbroot 里的系统位应用。
- 两处实现口径一致：**隐藏文件也删**，避免"清完体积不变"。

### 4.5 权限查看 / 重置

- 读取：`TCCAccessCopyInformationForBundle(CFBundleRef)`（TCC.framework 动态加载）。
- 重置：`TCCAccessResetForBundle(service, bundle)`，先逐个服务（TCC 里读到的 + 常用兜底清单），
  最后补一次 `kTCCServiceAll`。
- 定位权限不在 TCC 表里，单独用 `CLLocationManager +setAuthorizationStatusByType:forBundleIdentifier:`。
- 返回值统计失败项：`已重置` / `部分失败` / `失败`。
- 重置前先拿 termination assertion 杀进程，TCC 缓存才会立刻生效。

### 4.6 降级

入口：操作条「降级」→ `ADDowngradeViewController`（分组样式，右上角关闭）。

面板内容：应用区块（标识符 / 当前版本，可点复制）+ 历史版本列表
（版本号、外部 ID、体积、日期，当前版本标绿）。

点某个版本后按顺序选路径：

#### 路径 A：接口下发安装包

版本数据里带 `download_url`（也认 `url` / `ipa` / `file` / `ipa_url`）时：

```
NSURLSession 下载（0~90% 进度）
  → ADZipArchive 解包（CRC32 校验、防 ../ 穿越、单文件 1GB 上限）
  → Payload/*.app
  → LSApplicationWorkspace -installApplication:withOptions:
      {ApplicationType: User, IsUserInitiated: YES, AllowDowngrade: YES}
```

同 bundle id 覆盖安装，数据容器保留。下载/安装是**单任务**，期间整张表不接受新点击。

#### 路径 B：App Store 覆盖安装

接口只有版本号时，走 `ADStoreInstaller`（`SKUIItemStateCenter`）：

```objc
buyParams = productType=C&price=0&salableAdamId={trackId}
          &pricingParameters=pricingParameter&appExtVrsId={externalId}
          &clientBuyId=1&installed=0&trolled=1

SKUIItemOffer *offer = [[SKUIItemOffer alloc] initWithLookupDictionary:@{@"buyParams": buyParams}];
SKUIItem      *item  = [[SKUIItem alloc] initWithLookupDictionary:@{@"_itemOffer": trackId}];
[item setValue:offer          forKey:@"_itemOffer"];
[item setValue:@"iosSoftware" forKey:@"_itemKindString"];
[item setValue:@(externalId)  forKey:@"_versionIdentifier"];

[[SKUIItemStateCenter defaultCenter] _newPurchasesWithItems:@[item]];
[center _performPurchases:purchases hasBundlePurchase:NO
        withClientContext:[SKUIClientContext defaultContext]
          completionBlock:^(id result) { /* NSError 才算失败 */ }];
```

- 下载、验签、落盘全部由 Apple 自己的链路完成，插件只把请求怼过去。
- 购买在途锁 180 秒：连续提交会被商店当成两笔购买，重复要密码。
- 下单后 0.2 秒收起整个面板，别挡系统密码框。
- 60 秒内 bundle 版本没变只写日志（仅供 debug 包查看）。

#### 版本列表接口

| 源 | 请求 | 备注 |
|---|---|---|
| bilin（默认） | `GET https://apis.bilin.eu.org/history/{trackId}` | `code == 200`，`data[]` |
| iosdump | `GET https://iosdump.apdoilaan.work/history/{trackId}` | 不接受查询参数 |
| agzy | `POST https://app.agzy.cn/searchVersion`，body `appid={trackId}` | `data[]`，size 可能是字符串 |

- 三个源只认 App Store 数字 trackId；本机拿不到 trackId 时用
  `itunes.apple.com/lookup?bundleId=` 兜底（先不带区域，再试 `country=cn`）。
- 当前源无数据自动换下一个，三个都失败才报错。
- 字段映射：`bundle_version`/`version` → 版本号，`external_identifier`/`versionId` → 外部 ID，
  `created_at`/`createTime` → 日期，`size` → 体积。

#### 失败处理

| 现象 | 提示 |
|---|---|
| 缺少 trackId / 外部 ID | 「无法降级：缺少 App Store ID 或版本标识」 |
| 商店回 NSError | 直接展示系统描述 + 确认已登录购买过该 App 的账号 |
| 下载 HTTP ≥ 400 | 「下载失败：HTTP xxx」 |
| 解包失败 / 不是 zip | 校验失败文案，源文件删掉重来 |

### 4.7 RootHide 黑名单

- 写 `RootHideConfig.plist` 的 `appconfig` 字典：`bundleID → BOOL`。
- 路径解析顺序：`dladdr` 从插件自身镜像反推 jbroot → 现扫 `.jbroot-*` → `/var/jb` → `JBROOT` 环境变量。
- 配置文件候选：真实路径 `/var/mobile/Library/RootHide/RootHideConfig.plist` 与
  `<jbroot>/var/mobile/Library/RootHide/RootHideConfig.plist`，先找存在的，都没有就找存在的目录。
- 写完**回读校验**，值不一致判失败；成功才 `notify_post("com.roothide.reload")`。
- **只写配置，不动 App 进程**：生效时机交给用户（重开 App 或 respring）。
- 可用性判断有 10 秒缓存，避免长按菜单每个图标都扫一遍目录。

### 4.8 文件管理器跳转

设置 › App Pro › 接口与文件 › **文件管理器**：Filza（默认）/ Fila。

点「程序包 / 数据目录 / App Group」时按选择拼 URL，依次尝试，全失败才弹提示：

| 选择 | 候选 |
|---|---|
| Filza | `filza://view<path>` → `fila://view<path>` → `ifile://file://<path>` |
| Fila | `fila://view<path>` → `fila://open?path=<encoded>` → `filza://view<path>` → `ifile://file://<path>` |

路径用 `URLPathAllowedCharacterSet` 编码（保留 `/`，空格/中文转义）。

### 4.9 改名 / 角标 / 容器

- **改名**：存 `CustomAppNames[bundleID]`，`SBApplication -displayName` 返回自定义值，
  改完调 `iconView._updateLabel` 立即刷新。清空即恢复。
- **角标**：`SBApplication -setBadgeValue:`（旧系统 `setBadgeNumberOrString:`），负数钳到 0。
  输入框是数字键盘，先置灰、弹窗 completion 里再启用（避开键盘抢焦点）。
- **容器**：主表列出程序包路径、数据目录、App Groups；点按跳文件管理器，长按菜单可复制路径。

### 4.10 更多信息

五个可展开段落，点表头展开/收起（同时只展开一个）：

| 段落 | 内容 |
|---|---|
| 内部版本号 / 最低系统要求 / 平台构建版本 | `Info.plist` |
| URL 协议 | `CFBundleURLTypes` 第一条的 schemes |
| 查询协议 | `LSApplicationQueriesSchemes` |
| 活动类型 | `NSUserActivityTypes` |
| 后台模式 | `UIBackgroundModes` |
| 授权条目 | `entitlements`（点开看值，可复制） |

数据在 `ADAppData` 初始化时**同步**读完，避免"打开是 0 项、要切页才刷新"。

---

## 5. 设置项

`NSUserDefaults` suite：`com.milkway.apppro`

| key | 类型 | 默认 | 说明 |
|---|---|---|---|
| `SwipeUpEnabled` | BOOL | YES | 上滑图标打开面板 |
| `ForceTouchMenuEnabled` | BOOL | NO | 长按菜单注入 App Pro 快捷项 |
| `kAppearance` | INTEGER | 2 | 0 深色 / 1 浅色 / 2 自动（跟随系统） |
| `CustomAppNames` | DICT | — | `bundleID → 自定义名称` |
| `ShortcutClearCaches` | BOOL | YES | 快捷菜单：清理缓存 |
| `ShortcutRootHide` | BOOL | YES | 快捷菜单：RootHide 黑名单 |
| `ADStoreSource` | INTEGER | 0 | 0 bilin / 1 iosdump / 2 agzy |
| `ADFileManager` | INTEGER | 0 | 0 Filza / 1 Fila |

通知：

```
com.milkway.apppro.preferences-changed          # Darwin，设置页 → SpringBoard
com.milkway.apppro.swipeup-preferences-changed  # 进程内
com.milkway.apppro.appearance-preferences-changed
com.milkway.apppro.sourcechanged                # 仅设置页内部
```

颜色规则（`ADAppearance`）：外观「自动」时，浅色模式面板内**所有字体纯黑**，
深色模式**纯白**；标题、副标题、分区表头、操作条图标 tint 统一，不使用灰色或半透明色。

设置页结构：

```
App Pro
├─ 激活方式      上滑手势 / 长按 app 图标 / 清理所有 App 缓存 / 加入 RootHide 黑名单
├─ 接口与文件    降级接口（bilin / iosdump / agzy） / 文件管理器（Filza / Fila）
├─ 外观          深色 / 浅色 / 自动
├─ 使用说明
└─ 关于          作者 / 版本
```

---

## 6. 私有 API 清单

全部用 `NSClassFromString` + `respondsToSelector:` 探测，找不到就降级或跳过，不做静态链接。

| 类 / 符号 | 用到的成员 | 用途 | 缺失时 |
|---|---|---|---|
| `SBIconView` | `icon`、`_iconImageView`、`_updateLabel` | 图标 → bundle、图标图、改名刷新 | 面板不弹 |
| `SBIcon` | `application`、`applicationBundleID` | 图标 → App | 降级为 KVC 尝试 |
| `SBApplication` | `displayName`、`badgeValue`、`setBadgeValue:` | 改名、角标 | 角标不变 |
| `SBApplicationController` | `sharedInstance`、`applicationWithBundleIdentifier:`、`allApplications` | 模型、批量清缓存 | 跳过 |
| `LSApplicationProxy` | `applicationProxyForIdentifier:`、`bundleURL`、`dataContainerURL`、`groupContainerURLs`、`staticDiskUsage`、`itemID`、`isAppStoreVendable`、`entitlements` | 模型 | 面板信息缺失 |
| `LSApplicationWorkspace` | `defaultWorkspace`、`uninstallApplication:withOptions:`、`installApplication:withOptions:` | 卸载、安装 IPA | 操作失败并提示 |
| `TCC.framework` | `TCCAccessCopyInformationForBundle`、`TCCAccessResetForBundle` | 权限读取 / 重置 | 显示"部分失败" |
| `SpringBoard.framework` | `SBSApplicationTerminationAssertionCreateWithError`、`…Invalidate` | 清数据/重置权限前杀进程 | 直接操作 |
| `StoreKitUI.framework` | `SKUIItemOffer`、`SKUIItem`、`SKUIItemStateCenter`、`SKUIClientContext` | App Store 覆盖安装 | 提示"升级通道不可用" |
| `SBFloatingDockController` | `isFloatingDockPresented`、`_dismissFloatingDockIfPresentedAnimated:completionHandler:`、`_presentFloatingDockIfDismissedAnimated:` | iPad 悬浮 Dock 收起/恢复 | 面板照常弹 |
| `CLLocationManager` | `+setAuthorizationStatusByType:forBundleIdentifier:` | 定位权限重置 | 其余权限照常 |
| `PreferenceLoader` | `AppProPrefs.plist` 的 `detail` 必须是控制器类名 | 设置页入口 | 设置页报"未能载入" |

`ADStoreInstaller` 启动时会审计 13 项 entitlements（`platform-application`、
`no-sandbox`、`container-manager`、`MobileContainerManager.allowed`、绝对路径读写、
`storage.AppDataContainers`、`storage.AppBundles`、`mobileinstall.allowedSPI`、
`installation-enabled`、`upgrade-enabled`、`uninstall.deletion`、`canmaplsdatabase`、
`itunesstored.private`），只打日志不阻塞——缺哪项，失败原因就是哪项。

---

## 7. 开发约定与踩坑

### 7.1 编译

- **ARC 下把 ObjC 指针转 CF 类型必须 `__bridge`**，漏了是 error 不是 warning。
- **Logos 把 `.xm` 按 Objective-C++ 编译**：任何头文件里都不能出现 C++ 关键字做标识符
  （`template`、`new`、`class`…）。0.0.40 就在 `setIPADownloadTemplate:(NSString *)template` 上翻过车。
- 返回值是 BOOL / 结构的私有方法，一律 `methodForSelector:` 取函数指针，
  **不要 `performSelector:`**（会被当对象 retain，崩在 `objc_retain+8`）。
- `release` 构建里 `NSLog` 被 pch 宏掉（`#ifdef DEBUG`）：写日志时变量要能被"用到"，
  否则 `-Wunused` 会报；现场排障要用 debug 包。
- 私有 API 的类布局随固件变化，全部 `@try` + `respondsToSelector:`，失败只记日志。

### 7.2 界面

- iOS 16 加约束必须**先把 view 加入层级**再 `.active = YES`，否则 SpringBoard 抛
  `NSLayoutConstraintIsPotentiallyDanglyInContainer` 进安全模式。
- 面板动画只用 `transform` / `alpha`，不改 `frame`。
- `UIVisualEffectView` 的 `effect` 不要每次布局都重设（会重建 backdrop，闪透明）；
  也**不能** `shouldRasterize`。
- 降级面板必须是不透明背景（`systemBackgroundColor`），否则主面板的字会透上来。

### 7.3 图标与手势

- **图标视图会被 SpringBoard 复用**：手势回调里不能把 `gesture.view` 当成"当时那个图标"，
  也不能拿手指**抬起位置**去 `hitTest`（上滑结束时手指已经在图标外面）。
  正确做法是从手势所属视图往上找 `SBIconView`，或直接用系统给的 `bundleIdentifier`。
- 面板宿主必须是"面板的 presenting VC"，不能是已经存在的面板本身，否则会叠第二层。
- 已移除来源图标隐藏：图标视图会被 SpringBoard 复用/重建，任何按"视图对象"记状态的做法都会漏。
- 面板图标按 bundle id 取（`_applicationIconImageForBundleIdentifier:format:scale:`），
  不要从 `SBIconView.contentsImage` 抠，那份图可能是上一个 App 残留的。

### 7.4 数据

- 清数据、清缓存都要考虑 App 正在运行：先 termination assertion，再删。
- 统计体积和删除的**口径要一致**（都算隐藏文件），否则"清完还是那么大"。
- 解包 IPA 要校验 CRC、阻断 `../` 穿越、限制单文件大小、装完清理临时目录。

### 7.5 产品约定（别擅自改回去）

- 卸载只有「彻底删除」，没有"保留数据"。
- 清除数据只有确认/取消，不做文字输入确认。
- 降级不做本地 IPA 扫描；接口带文件就下载安装，没带就走 App Store 覆盖安装。
- 版本号固定 **0.0.40**，不再往上加。

---

## 8. 排障手册

### 8.1 日志

`release` 包里 `NSLog` 为空，排障请装 `DEBUG=1` 的包：

```bash
make package DEBUG=1 THEOS_PACKAGE_SCHEME=roothide ARCHS=arm64e \
     TARGET=iphone:clang:16.5:15.0 SYSROOT=... ISYSROOT=...

log stream --predicate 'eventMessage CONTAINS "[AppPro]"'
```

常见日志：

```
[AppPro] 宿主权限 9/13，缺: com.apple.itunesstored.private, …
[AppPro] 发起请求 adamId=6742597834 appExtVrsId=893729237
[AppPro] 购买回调: Error Domain=…
[AppPro] 黑名单 com.xxx -> 加入，回读=是
[AppPro] 找不到 RootHide 配置目录，黑名单不可用
[AppPro] 60 秒未见安装（当前 2.7.1，目标 2.7.0）
```

### 8.2 现象 → 原因

| 现象 | 排查方向 |
|---|---|
| 上滑没反应 | 设置里「上滑手势」是否关；`AppPro.plist` 是否只过滤了 `com.apple.springboard`；装完有没有 `killall SpringBoard` |
| 面板显示上一个 App 的内容 | 宿主解析 / 叠加 present（已在 0.0.40 修，检查是否旧包） |
| 面板顶部图标不对 | 走的是 `_applicationIconImageForBundleIdentifier:format:scale:`；取不到才回退图标视图 |
| 降级提示"商店拒绝" | 当前登录账号是否购买过；`appExtVrsId` 是否被该区下架；看 `[AppPro] 购买回调` |
| 降级直接装了最新版 | 接口返回的 `external_identifier` 不是数字，`appExtVrsId` 被当 0 |
| 快捷菜单没有 App Pro | `ForceTouchMenuEnabled` 是否开；`setApplicationShortcutItems:` 是否被别的插件覆盖 |
| 设置页报"未能载入" | `AppProPrefs.plist` 的 `detail` 必须是 `ADPreferencesController`；bundle 里别引用没编进去的类 |
| RootHide 黑名单项不出现 | `isAvailable` 为 NO：配置目录不存在 / jbroot 推导失败 |
| 点容器目录没反应 | 没装 Filza/Fila，或 scheme 不对（`ADHelper -URLWithScheme:path:` 一处可改） |

### 8.3 关键文件路径

```
/var/containers/Bundle/Application/.jbroot-XXXX/            # RootHide jbroot（重启会变）
/var/mobile/Library/RootHide/RootHideConfig.plist           # 黑名单配置（可能在此）
<jbroot>/var/mobile/Library/RootHide/RootHideConfig.plist   # 或在此
/var/mobile/Library/Preferences/com.milkway.apppro.plist    # 设置
```

---

## 9. 构建流水线（GitHub Actions）

`.github/workflows/build.yml`：

| 项 | 值 |
|---|---|
| Runner | `macos-15`（macOS 14 镜像 2026-11-02 退役，期间有 brownout，**别用** `macos-14`） |
| 依赖 | `brew install ldid xz dpkg` |
| Theos | `git clone --recursive https://github.com/roothide/theos.git` |
| SDK | `theos/sdks` 稀疏检出 `iPhoneOS16.5.sdk`（`--filter=blob:none --sparse`，比整包 zip 快得多） |
| 构建 | `make package FINALPACKAGE=1 THEOS_PACKAGE_SCHEME=roothide ARCHS=arm64e TARGET=iphone:clang:16.5:15.0 SYSROOT=…` |
| 产物 | `packages/*.deb` → artifact `AppPro-deb` |
| 触发 | **仅手动** `workflow_dispatch`（私有仓库 push 会因计费锁产生失败记录） |

取产物：

```bash
# artifact id 从 run 里拿
curl -H "Authorization: Bearer $TOKEN" \
  https://api.github.com/repos/duck1001/AppPro/actions/runs/<run_id>/artifacts
curl -L -H "Authorization: Bearer $TOKEN" \
  https://api.github.com/repos/duck1001/AppPro/actions/artifacts/<artifact_id>/zip -o deb.zip
```

**已知限制（账号相关，不是代码问题）**：

- 该账号的私有仓库 Actions 被计费锁：
  `The job was not started because recent account payments have failed or your spending limit needs to be increased`。
  处理：`Settings → Billing` 更新支付方式、把 spending limit 从 0 调高；或临时把仓库转 public 构建完再转回。
- 刚切换可见性后第一次 `git push` 可能报 `Repository is disabled`，等几秒重试即可。

---

## 10. 变更记录

### 0.0.40（当前）

- **面板串台**：切换 App 时旧面板未收完就 present，新面板被 UIKit 丢掉，屏幕上留着上一个 App 的面板。
  改为 dismissal completion 里再弹；宿主从窗口根 VC 找，遇到已有面板停下，避免从面板上叠面板。
- **上滑手势**：恢复为从图标视图向上解析 `SBIconView`；不再按手指抬起位置 hitTest。
- **长按菜单**：直接使用系统传入的 `bundleIdentifier` 建面板。
- **降级**：接口带 `download_url` 走下载安装；没带恢复 App Store 覆盖安装（`SKUIItemStateCenter` + `appExtVrsId`）。
- **降级面板**：分组样式（应用：标识符/当前版本；历史版本列表），右上角关闭。
- **颜色**：外观默认「自动」；自动时浅色全黑、深色全白，所有文字统一。
- **设置**：删除「安装包文件接口」，只保留三个版本源；使用说明补充文件管理器作用。
- 清除数据只弹确认/取消；清完顺带重置权限；卸载只保留彻底删除。
- 更多信息页同步读取 `Info.plist`，修复 `(null)`、授权条目乱序、展开箭头错位。
- 角标 setter 判空、数字键盘；长按预览与上下文菜单补 nil 保护。
- 解包增加 CRC32 校验，安装后清理临时目录；RootHide 路径改用 `dladdr` 反推。

### 0.0.39

- 上一版基线：jbroot 路径特征匹配、版本降级、TCC 逐项重置、RootHide 黑名单、更多信息可滚动。

---

## 11. 来源与致谢

- 面板骨架：**Fouad Raheb** 的 AppData（`ADAppearance`、转场、部分控制器/设置页）。
- `ADTCC` / `ADTerminator` 的符号声明参考 **udevs** 的写法。
- 目录体积统计：**Nikolai Ruhe** 的 `NRFileManager`。
- 其余功能迭代、UI 与文档：**Milkway**。

> 上游 AppData 仓库未附 LICENSE，对外分发前请自行确认授权。
> 本仓库为私有仓库，仅用于自用与内部构建。

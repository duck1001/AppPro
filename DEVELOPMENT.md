# App Pro 开发文档

> 包名 `com.milkway.apppro` · 作者 **Milkway** · 适用于 **iOS 15 – 16 RootHide 越狱**
> 本文档记录这套插件的设计思路、实现细节、踩过的坑和当前状态，供后续维护参考。

---

## 1. 项目定位

App Pro 是主屏幕上的一个"应用管理面板"：上滑图标或长按呼出，直接查看和操作单个 App 的
数据、缓存、权限、版本。

它不是独立 App，而是一个注入 **SpringBoard** 的 tweak；设置页是一个独立的
**PreferenceBundle**（`AppProPrefs`），只负责偏好设置，不参与主流程。

设计上有三条硬约束，后面的所有取舍都来自这三条：

1. **不改变 App 的签名和沙盒**。所有涉及系统的动作（安装、卸载、权限重置、终止进程）
   一律走系统自己的 API 或私有 daemon，插件只做"入口"。
2. **不收集凭证**。任何需要 Apple ID 密码的环节都交给系统原生弹窗，插件不碰。
3. **面板必须轻**。它常驻在 SpringBoard 进程里，任何常驻对象、定时器、观察者都要算成本。

---

## 2. 设计原则

### 2.1 "实现入口，不实现能力"

以降级为例：Apple 的 App Store 本来就支持"已购账号下载任意历史版本"，只是客户端 UI 不给
入口。插件做的是把带 `appExtVrsId`（历史版本 offer ID）的请求直接怼给 AppStoreDaemon，
下载、验签、落盘全部由 Apple 自己的链路完成。

这样做的好处：
- 不需要对签名/验证做任何攻击，装的包本来就是正版
- 不需要自签、不需要 AppSync、不需要 IPA 文件
- 系统升级导致的私有 API 变化，最多让入口失效，不会破坏系统

### 2.2 所有私有调用都要"能优雅失败"

私有 API 的类布局会随固件变化。约定：

- 全部用 `NSClassFromString` + `respondsToSelector:` 探测，不做静态链接
- 函数指针一律 `methodForSelector:` 取，不直接 `performSelector` 返回值（避免把
  `BOOL` 当对象 retain 导致崩溃，卸载功能就踩过这个坑）
- 关键调用用 `@try` 包裹，失败只记日志，不中断其它路径

### 2.3 用户可见的失败必须可行动

失败提示不给"错误码"，给下一步：切换账号、打开某个设置页、或者明说"这个区没有上架"。

---

## 3. 目录结构

```
AppPro/
├── Makefile                      # theos 构建脚本（tweak + prefs bundle）
├── control                       # deb 元信息（Package/Version/Author/Depends）
├── AppPro.plist                  # tweak 注入过滤（SpringBoard）
├── AppProPrefs.plist             # PreferenceLoader 入口
├── .github/workflows/build.yml   # CI：roothide 单方案构建
│
├── AppData/                      # tweak 本体
│   ├── AppData.xm                # 所有 hook 入口
│   ├── Headers.h                 # SpringBoard 私有类声明集合
│   ├── AppData-Prefix.pch        # 前缀头（UIKit + 常用宏）
│   ├── Classes/
│   │   ├── Controller/           # 面板控制器、降级页
│   │   │   ├── ADDataViewController.{h,m}       # 主面板（632 行，最大的一块）
│   │   │   ├── ADDowngradeViewController.{h,m}  # 版本历史 / 降级
│   │   │   ├── Cells/            # 操作条、表头
│   │   │   └── DataSource/       # 主表格 / 更多信息表格的数据源
│   │   ├── Helpers/              # ADHelper / ADSettings / ADAppearance
│   │   ├── Model/                # ADAppData：单个 App 的全部属性和操作
│   │   ├── Presentation/         # 自定义转场、容器、HUD
│   │   ├── Tools/                # 商店客户端、降级下单、Zip、TCC、终止、RootHide
│   │   └── Vendors/              # NRFileManager（目录体积统计）
│   └── Resources.bundle/         # 图标资源（22 个 PNG，全部有代码引用）
│
├── AppProPrefs/                  # 设置页 bundle
│   ├── ADPreferencesController.m
│   ├── Classes/Cells/            # 开关 cell、头部 cell
│   └── Classes/Controllers/      # 接口选择、卸载方式选择
│
├── layout/                       # 安装布局（PreferenceLoader 入口 + Resources.bundle）
└── support/
    └── downgrade-entitlements.plist   # 独立 app 版降级所需的权限清单（见第 9 节）
```

---

## 4. 构建与发布

### 4.1 本地

```bash
make package FINALPACKAGE=1
```

- `TARGET = iphone:clang:latest:14.0:14.0`
- `ARCHS = arm64 arm64e`
- `AppPro_CFLAGS = -fobjc-arc -Os -Wno-deprecated-declarations -include …/AppData-Prefix.pch …`
- `AppPro_LDFLAGS = -lz -undefined dynamic_lookup -Wl,-dead_strip`

`-undefined dynamic_lookup` 是必须的：SpringBoard 的私有符号不在 SDK 的 tbd 里。
`-Os` 而不是默认的 `-O2`，是因为面板常驻 SpringBoard，体积优先。

### 4.2 CI

`.github/workflows/build.yml` 只构建 **roothide** 一种方案（rootful 是 arm，与本项目
目标机型无关，永久不打包）：

```yaml
env:
  THEOS_PACKAGE_SCHEME: roothide
```

步骤：
1. `brew install ldid xz` + 安装 `dm.pl`
2. 缓存 `~/theos`（key `theos-${{ runner.os }}-roothide-v3`）
3. 首次：**整仓** clone `roothide/theos --recursive`（vendor 子模块里带 roothide 的
   headers/lib/mod，不能在主 theos 上叠补丁）
4. 从 `theos/sdks` 取 `iPhoneOS14.5.sdk`
5. `make package FINALPACKAGE=1`，deb 作为 artifact 上传

产物：`com.milkway.apppro_<version>_iphoneos-arm64e.deb`，约 190 KB。

### 4.3 版本号

`control` 与 `AppProPrefs/Info.plist` 的 `CFBundleShortVersionString` **必须同步**，
每次出包都 bump（`0.0.x` 递增）。CI 不负责改版本号。

---

## 5. 激活与面板生命周期

### 5.1 Hook 一览（`AppData.xm`）

| 类 | 用途 |
|---|---|
| `SBIconImageView` | 图标图像视图的子类化，上滑手势识别 |
| `SBApplication` | 注入主屏快捷菜单项（App Pro / 清缓存 / 黑名单） |
| `SBIconView` | 图标视图支持判定、快捷菜单触发 |
| `SBSApplicationShortcutItem` | 自定义快捷项当作"系统快捷项"处理，排到菜单前面 |
| `SBUIAppIconForceTouchControllerDataProvider` | 长按菜单数据源 |
| `SBUIAppIconForceTouchController` | 长按菜单里点击 App Pro 项后的激活回调 |

两个开关来自设置页：`SwipeUpEnabled`、`ForceTouchMenuEnabled`，分别控制上滑与长按。

### 5.2 从图标到面板

```
上滑 / 长按
  └─ 解析图标 → SBIconView → SBIcon → bundleIdentifier
       （iOS 16 图标层级多了 Crossfade 一层，沿 superview 逐级向上找，
         直到拿到 icon + bundleID，不再写死"往上两层"）
  └─ 取图标图：contentsImage → 取不到就 renderInContext 渲染图标视图
  └─ ADAppData 组装（bundlePath / 版本 / 体积 / 安装来源 / 购买账号）
  └─ [view layoutIfNeeded]  ← 离屏先跑完首轮布局
  └─ presentViewController（自定义转场）
```

**防重复弹出**：present 之前判断 `presentedViewController` 是否已经是
`ADDataViewController`。手势和快捷方式有可能同时触发，重复 present 会表现为
"面板闪一下又回来"。

### 5.3 转场

`ADDataPresentationManager` / `ADDataPresentationController` / `ADDataPresentationAnimator`
三者组合成 `UIModalPresentationCustom` 的自定义转场：

| 参数 | 值 | 说明 |
|---|---|---|
| `animationDuration` | **0.38 s** | 原版 0.25，用户反馈"过快"，已放慢 |
| 动画曲线 | `UIViewPropertyAnimator` dampingRatio **0.88** | 弹簧，起步快收尾软 |
| 位移方式 | **只动 `transform`** | 动 `frame` 每帧重排整块表格，必然掉帧 |
| 遮罩 | `dimmingView` alpha 0→1，跟随 `transitionCoordinator` | 与面板同步 |
| 呈现高度 | `screenPercentage = 66.66` | 面板占屏高 2/3 |

动画期间禁止做的事（都是实际踩出来的）：

- **不能对面板开 `shouldRasterize`**。面板本体是 `UIVisualEffectView`，光栅化会把
  backdrop 烘成一张**不含模糊的位图**，动画期间就是透明的，结束才恢复。
- **不能在动画里改 `UIVisualEffectView.effect`**。每次赋值都会重建 backdrop，
  表现为"闪一下透明再恢复"。现在只在样式**真的变化**时才重建（`appliedBlurStyle` 缓存）。
- **初始落位包在 `CATransaction` + `setDisableActions:YES` 里**，避免核心动画给模糊层补一帧。

### 5.4 点击判区（关闭面板的规则）

面板根视图上有一个 `UITapGestureRecognizer` 负责点空白关闭。原来的判断只排除了
`UITableViewCellContentView`，导致点**表头 / 行尾箭头 / 路径文字 / 行间空白**都会冒泡到根手势，
把面板关掉。

现在的规则：

```objc
// 点按：只要落在面板本体（contentView 及其子视图）内，一律不关
if ([gestureRecognizer isKindOfClass:UITapGestureRecognizer.class] &&
    [touch.view isDescendantOfView:self.contentView]) return NO;
```

| 操作 | 结果 |
|---|---|
| 面板内任意点按 | 不关闭，交给控件 |
| 面板外遮罩 | 关闭（遮罩自己的 tap） |
| 面板内上下滑 | 关闭（滑动不受上面这条影响） |

### 5.5 主面板 ↔ 更多信息

两个 `UITableView` 叠在同一区域，靠 `switchTableViews` 切换：

```
两张表都停在原位，位移全部交给 transform.translation.x
0.34s / dampingRatio 0.88 弹簧
交叉淡化 1 → 0.86（不是 1 → 0，避免大面积半透明混合掉帧）
动画期间光栅化（表格是模糊层上的透明子视图，不含 backdrop，安全）
结束统一复位 transform / alpha / 光栅化
```

---

## 6. 面板结构

```
ADDataViewController
├── 内容区：UIVisualEffectView + 圆角 22（上两角）
│   ├── 头部：图标 / 名称 / Bundle ID / 版本 · 体积
│   ├── ADActionsBarView：操作条（清缓存 / 权限 / 降级 / 卸载…）
│   ├── 主表格 ADMainDataSource
│   └── 更多信息表格 ADMoreDataSource（默认隐藏）
└── 手势：点按空白关闭 / 上下滑关闭 / 屏幕左缘右滑切到更多信息
```

模糊样式（`ADAppearance.blurEffectStyle`）：

```
深色：SystemThinMaterialDark
浅色：SystemThinMaterialLight
iOS 12 及以下：Dark / Light
```

透明度阶梯（越靠前越透）：`UltraThin < Thin(当前) < Regular < Thick`。
切深浅色时才会重建 effect，其余时候复用。

---

## 7. 功能清单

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

两种方式，由设置页 `ADUninstallKeepData` 决定默认值：

| 方式 | 实现 |
|---|---|
| 保留数据 | `uninstallApplication:withOptions:` 只删 bundle |
| 彻底删除 | 删 bundle + 数据容器；巨魔应用系统卸载失败时直接删目录 |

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

## 8. 降级（核心功能）

### 8.1 安装来源判定

```
路径以 /System/、/Applications/、/var/jb/Applications/ 开头      → 系统
没有 _CodeSignature/CodeResources 且没有 embedded.mobileprovision → TrollStore（巨魔/侧载）
有 _MASReceipt/receipt 或 iTunesMetadata.plist 或 isAppStoreVendable → App Store
其余                                                             → TrollStore
```

**为什么巨魔要单独判、而且放在最前面**：TrollStore 装的包基本都是 decrypted IPA 直接搬过来的，
包里**仍然带着原包的 `iTunesMetadata.plist`**。只看收据/metadata 会把它们误判成 App Store，
于是给出降级入口，点下去必然被商店拒（"已从 App Store 移除"）。

降级只对 App Store 类型开放，三条入口一起收：操作条置灰、长按菜单不出现、`presentDowngradeList`
里还有硬拦。

### 8.2 数据流总图

```
点「降级」
  └─ 解析 trackId（App Store 数字 ID）
       ├─ bundle/iTunesMetadata.plist → itemId / itemID
       ├─ LSApplicationProxy KVC → itemID / storeItemIdentifier / applicationItemID
       └─ https://itunes.apple.com/lookup?bundleId=…&country=cn
       校验 ^[0-9]{5,12}$
  └─ 三源轮询版本历史 → [version, externalID(appExtVrsId), bundleVersion]
  └─ 用户点某个版本
       ├─ 本地 Documents 有同版本 IPA → 解包覆盖安装（ADZipArchive）
       └─ 商店下单（见 8.4）
```

### 8.3 版本源

| 源 | 请求 | 备注 |
|---|---|---|
| bilin | `GET https://apis.bilin.eu.org/history/{trackId}` | 自带，默认 |
| iosdump | `GET https://iosdump.apdoilaan.work/history/{trackId}` | **不接受 `?page=1`**，会返回文本 `API only.` |
| agzy | `POST https://app.agzy.cn/searchVersion`，body `appid={trackId}` | 字段 `version / versionId / createTime`，size 是字符串 |

三个源都只认 App Store 数字 trackId、不认 bundleID，且**都不提供 IPA 文件**
（`/download/` 全部失效）。所以"点一下全自动下载"只能依赖商店下单这条路。

设置页可以在三个源之间切换（`ADStoreSource`），`ADStoreClient.source` 是计算属性，
每次从 `ADSettings` 读，切换后立即生效。

### 8.4 商店下单（关键实现）

**不是** `ASDPurchaseManager`，而是 `SKUIItemStateCenter`：

```objc
NSString *buyParams =
    [NSString stringWithFormat:
        @"productType=C&price=0&salableAdamId=%@&pricingParameters=pricingParameter"
         "&appExtVrsId=%lld&clientBuyId=1&installed=0&trolled=1",
        adamId, versionId];

SKUIItemOffer *offer = [[SKUIItemOffer alloc] initWithLookupDictionary:@{ @"buyParams": buyParams }];
SKUIItem      *item  = [[SKUIItem alloc] initWithLookupDictionary:@{ @"_itemOffer": adamId }];

[item setValue:offer            forKey:@"_itemOffer"];        // 关键 1
[item setValue:@"iosSoftware"   forKey:@"_itemKindString"];   // 关键 2
[item setValue:@(versionId)     forKey:@"_versionIdentifier"];// 关键 3

SKUIItemStateCenter *center = [SKUIItemStateCenter defaultCenter];
id purchases = [center _newPurchasesWithItems:@[ item ]];
[center _performPurchases:purchases
        hasBundlePurchase:NO
         withClientContext:[SKUIClientContext defaultContext]
           completionBlock:^(id result) {
    if ([result isKindOfClass:[NSError class]]) { /* 失败 */ }
    else { /* 已受理 */ }
}];
```

几个容易漏的点：

| 点 | 说明 |
|---|---|
| `SKUIItem` 的字典只放 `_itemOffer: adamId` | 塞完整 metadata 反而构造不出对象 |
| `_versionIdentifier` 必须单独设 | 只靠 offer 里的 `appExtVrsId` 不够 |
| 整个过程回主线程执行 | StoreKitUI 的购买流程要求 |
| 回调是 `NSError` 才算失败 | 否则会出现"提示成功但没下载" |
| **购买在途锁 180s** | 连续提交会被商店当成两笔购买，重复弹密码 |

`buyParams` 参数含义：

| 参数 | 含义 |
|---|---|
| `productType=C` | 软件 |
| `price=0` | 0 元（已拥有过） |
| `salableAdamId` | trackId |
| `appExtVrsId` | **历史版本 offer ID，降级的钥匙** |
| `pricingParameters` | 标准计价参数 |
| `clientBuyId=1` / `installed=0` / `trolled=1` | 客户端侧标记 |

### 8.5 关于密码弹窗

下单成功后由商店自己弹"登录 iTunes Store"的账号校验框——这是 **Apple 服务端的授权流程**，
插件无法也不应该绕过。两条现实的处理：

1. 设置 → App Store → 密码设置 →「需要密码」改成「15 分钟后」，输一次之后免密
2. 失败弹窗里直接给「切换账号」按钮，跳到 `App-Prefs:APPLE_ACCOUNT&path=MEDIA_PURCHASES`

面板在提交后 **0.2 秒自动收起**（连主面板一起 `dismissEntireStack`），所以密码框/商店跳转
不会被菜单挡着。

### 8.6 失败处理

| 现象 | 处理 |
|---|---|
| 构造失败 / `_newPurchasesWithItems` 返回空 | 提示"可能是账号未登录" |
| 回调是 `NSError` | 直接把描述给用户，并提示确认账号已登录且购买过该 App |
| 商店回"已从 App Store 移除 / 已下架 / not available" | 提示当前账号所在地区没有上架，让用户换号后重试 |
| 购买账号 ≠ 当前账号 | 顶部横幅提示「该 App 由 A 购买，当前账号 B」 |
| 60 秒内 bundle 版本没变 | 只写日志（`[AppPro] 60 秒未见安装`），不打扰用户 |

### 8.7 已知限制

- 三个免费源**只列版本、不给 IPA**，纯靠它们无法实现"全自动下载"
- 本次会话内实现不了 Apple ID 密码输入（SRP/2FA/票据走 storekit 私有 XPC，
  且不应该收集用户凭证），只能借系统原生弹窗
- `externalVersionId` 是否被采纳取决于系统版本，极少数情况会出现"验证通过但装的是最新版"
- 插件运行在 SpringBoard 里，权限继承宿主；真正能把 `com.apple.itunesstored.private`
  签进二进制的只有独立 app（见第 9 节）

---

## 9. 设置页（AppProPrefs）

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

## 10. 权限 / Entitlements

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

## 11. 踩过的坑

### 11.1 私有 API

| 坑 | 现象 | 解决 |
|---|---|---|
| `performSelector` 返回 BOOL | 崩在 `objc_retain+8` | 一律 `methodForSelector` 取函数指针 |
| `SKUIItem` 构造 | 塞完整 metadata 构造不出 | 只传 `@{@"_itemOffer": adamId}` |
| 用错类 | `ASDPurchaseManager` 根本没有下单方法 | 正确的是 `SKUIItemStateCenter` |
| 连续下单 | 被当成两笔购买，重复弹密码 | 180 秒在途锁 |

### 11.2 iOS 16 图标层级

`SBIConIconImageCrossfadeView` 这层是新的，原来"往上找两层"拿到的是它而不是 `SBIconView`，
于是报 `不是有效的图标类型`。现在沿 `superview` 逐级向上，直到某个视图能同时给出
`icon` 和 bundleID。

### 11.3 模糊层

- 布局里每次都重设 `UIVisualEffectView.effect` → 重建 backdrop → 面板闪一下透明
- 给含模糊的面板开 `shouldRasterize` → backdrop 被烘成无模糊位图 → 动画期间透明
- 首次布局落在动画第一帧 → 加 `layoutIfNeeded` 预跑

### 11.4 frame vs transform

所有位移动画都用 `transform`。改 `frame` 会触发 `viewDidLayoutSubviews` → 表格重排 +
`effect` 重建，是卡顿和闪屏的连锁来源。

### 11.5 死代码扫描陷阱

按"类名出现次数"判死会漏掉两类：

1. **C 函数**（`TCCAccessResetForBundle`、`SBSApplicationTerminationAssertionCreate…`、
   `nr_getAllocatedSize`）——调用处是函数名，不是类名
2. **`%hook` 里的 override**（`+activateShortcut:…`）——SpringBoard 调它，不是我们的代码调

这两类删掉都会出问题，删之前必须人工确认。

### 11.6 roothide 构建

- 必须整仓 clone `roothide/theos --recursive`，vendor 子模块带 roothide 的 headers/lib/mod
- 不能在主 theos 上叠补丁
- 安装后的进程名/路径与 rootful 不同，`INSTALL_TARGET_PROCESSES = SpringBoard` 不变

### 11.7 其它

- `layout/Library/PreferenceLoader/Preferences/AppProPrefs.plist` 的 `detail` 字段必须是
  **控制器类名**，写成中文标签会导致设置页报"未能载入软件包"
- prefs bundle 里如果引用了没编进去的类（例如 `ADZipArchive`），dlopen 会失败，
  整个设置页打不开。prefs 与 tweak 的源文件清单要严格分开

---

## 12. 版本历史（近况）

| 版本 | 内容 |
|---|---|
| 0.0.23 | 修复设置页"未能载入软件包 AppProPrefs"（prefs 引用了未编译的 `ADZipArchive`） |
| 0.0.24 | 降级改四段链：本地 IPA → ASD 下单 → 商店 URL → 三源直链 |
| 0.0.25 / 0.0.26 | 去掉商店 URL 跳转，改为纯 daemon 下单（`SKUIItem` + `_performPurchases`） |
| 0.0.27 | 收录 `support/downgrade-entitlements.plist`，运行时权限审计 |
| 0.0.28 / 0.0.29 | 修复私有 `SecTask` API 未声明导致的编译失败 |
| 0.0.30 | 提交后自动收面板；账号地区探测 |
| 0.0.31 – 0.0.33 | 地区前置判定（后按需求回退）、去重导致的编译错误修复 |
| 0.0.34 | 简化：删除整套地区判定，改为"下载失败提示换号" |
| 0.0.35 | 作者改 Milkway；设置页副标题；**巨魔应用不再提供降级** |
| 0.0.36 | 弹簧转场（transform）；死代码清理 -451 行；删除三个无用图标 |
| 0.0.37 | 修复弹出闪透明（模糊重建 / 光栅化 / 延迟布局）；深色模糊改 ThinMaterial |
| 0.0.38 | 面板内点按不再误关菜单；转场 0.25s → 0.38s |

---

## 13. 调试

```bash
# 只看 App Pro 的日志
log stream --predicate 'eventMessage CONTAINS "[AppPro]"'

# 装完或改完 SpringBoard tweak
killall -9 SpringBoard
```

关键日志行：

```
[AppPro] 面板已存在，忽略重复弹出           # 双触发
[AppPro] 宿主权限 x/13，缺: …               # 降级权限审计
[AppPro] 发起请求 adamId=… appExtVrsId=…    # 开始下单
[AppPro] 购买回调: …                        # 商店回执
[AppPro] 60 秒未见安装（当前 x，目标 y）     # 下单被受理但没装上
```

---

## 14. 待办

- [ ] 只编 `arm64e`（可把 dylib 从 680 KB 砍到约 345 KB，代价是 A11 及更老机型不支持）
- [ ] `ADSettings` 的 KVO 观察者改成按需注册，降低 SpringBoard 常驻开销
- [ ] 拆分 `ADDataViewController`（632 行，转场 / 悬浮 Dock / 两个表格 / 手势混在一起）
- [ ] 操作条的长按能力（`handleLongPress:` 与 `longPressHandlers` 目前空跑），
      要么接上「卸载 / 更多」快捷入口，要么整块删掉
- [ ] 独立 helper app 版本（可拿到 `com.apple.itunesstored.private`，让降级在无密码情况下
      更稳定）

---

## 15. 许可与致谢

- 面板骨架基于 **Fouad Raheb 的 AppData**（原作者代码保留在 `ADAppearance` / 转场等模块中）
- 图标与视觉、后续所有功能迭代：**Milkway**
- 降级实现思路参考社区对 AppData 1.3.7 的逆向分析，以及 DBF 的降级源码结构
- 目录体积统计使用 Nikolai Ruhe 的 `NRFileManager`

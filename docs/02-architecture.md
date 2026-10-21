# 结构与生命周期

## 目录结构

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

## 构建与发布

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

## 激活与面板生命周期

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

## 面板结构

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

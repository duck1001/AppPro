# 踩坑与调试

## 踩过的坑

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

### 11.6 jbroot 路径适配（重要）

- RootHide 的 jbroot 目录带随机后缀 `.jbroot-XXXXXXXX`，**每次重启都变**，绝不能写死
- **SpringBoard 沙盒下列不出** `/var/containers/Bundle/Application` 的 `.jbroot-*` 条目
  （`contentsOfDirectoryAtPath:` 返回空）——基于目录扫描的探测在 tweak 内全部失效
- 唯一可靠方案：对 `bundleURL.path` 做字符串模式匹配
  `.jbroot-` + 8 位以上 HEX + `/Applications/` → 系统类（不可删/不可降级）
- 普通巨魔应用的 UUID 目录（大写 HEX 带连字符）不会误伤该模式
- 已验证路径：`/var/containers/Bundle/Application/.jbroot-879CB790BFBDD1EF/Applications/Minis.app`

### 11.7 roothide 构建

- 必须整仓 clone `roothide/theos --recursive`，vendor 子模块带 roothide 的 headers/lib/mod
- 不能在主 theos 上叠补丁
- 安装后的进程名/路径与 rootful 不同，`INSTALL_TARGET_PROCESSES = SpringBoard` 不变

### 11.8 其它

- `layout/Library/PreferenceLoader/Preferences/AppProPrefs.plist` 的 `detail` 字段必须是
  **控制器类名**，写成中文标签会导致设置页报"未能载入软件包"
- prefs bundle 里如果引用了没编进去的类（例如 `ADZipArchive`），dlopen 会失败，
  整个设置页打不开。prefs 与 tweak 的源文件清单要严格分开

---

## 调试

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

## 待办

- [ ] 只编 `arm64e`（可把 dylib 从 680 KB 砍到约 345 KB，代价是 A11 及更老机型不支持）
- [ ] `ADSettings` 的 KVO 观察者改成按需注册，降低 SpringBoard 常驻开销
- [ ] 拆分 `ADDataViewController`（632 行，转场 / 悬浮 Dock / 两个表格 / 手势混在一起）
- [ ] 操作条的长按能力（`handleLongPress:` 与 `longPressHandlers` 目前空跑），
      要么接上「卸载 / 更多」快捷入口，要么整块删掉
- [ ] 独立 helper app 版本（可拿到 `com.apple.itunesstored.private`，让降级在无密码情况下
      更稳定）

---

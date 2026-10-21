# 降级实现

## 降级（核心功能）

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

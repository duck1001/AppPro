# App Pro 开发文档

> 包名 `com.milkway.apppro` · 作者 **Milkway** · **仅支持 iOS 15 – 16 RootHide 越狱**

这是一个注入 SpringBoard 的应用管理面板：上滑图标或长按呼出，直接查看和操作单个 App 的
数据、缓存、权限、版本。

---

## 文档导航

| 文件 | 内容 |
|---|---|
| [01-overview.md](01-overview.md) | 项目定位、三条设计约束、"实现入口不实现能力"的思路 |

### 当前删除/降级规则速查

| 应用来源 | 判定 | 卸载 | 降级 |
|---|---|---|---|
| 固件自带 `/System/` | System | ❌ | ❌ |
| **jbroot 内 `.jbroot-<HEX>/Applications/`**（Sileo/Zebra deb） | System | ❌ | ❌ |
| App Store（收据 / iTunesMetadata / vendable） | AppStore | ✅ | ✅ |
| 无签名无描述文件（巨魔/侧载，含真巨魔） | TrollStore | ✅ | ❌ |

jbroot 匹配是**纯字符串模式**（`.jbroot-` + 8 位以上 HEX + `/Applications/`），
不做任何目录列举——SpringBoard 沙盒下列不出 `/var/containers/Bundle/Application` 的
`.jbroot-*` 条目，目录扫描方案在 tweak 内无效。
| [02-architecture.md](02-architecture.md) | 目录结构、构建与 CI、hook 一览、面板生命周期、转场与动画参数 |
| [03-features.md](03-features.md) | 功能清单：体积统计、清缓存、权限、改名、卸载、黑名单、快捷菜单 |
| [04-downgrade.md](04-downgrade.md) | 降级全链路：版本源、trackId 解析、buyParams、SKUIItemStateCenter |
| [05-settings-and-entitlements.md](05-settings-and-entitlements.md) | 设置页结构、偏好 key、entitlements 清单与运行时权限审计 |
| [06-pitfalls.md](06-pitfalls.md) | 踩过的坑、调试命令与关键日志、后续待办 |
| [07-changelog.md](07-changelog.md) | 0.0.23 → 0.0.38 版本变更 |
| [08-credits.md](08-credits.md) | 许可与致谢 |

---

## 一图看懂数据流

```
上滑 / 长按图标
   └─ SBIconView → SBIcon → bundleIdentifier
        └─ ADAppData（路径 / 版本 / 体积 / 安装来源 / 购买账号）
             └─ ADDataViewController（自定义转场，0.38s 弹簧）
                  ├─ 主表格：应用数据（Library/、Documents/、Caches/…）
                  ├─ 操作条：清缓存 / 权限 / 降级 / 卸载
                  └─ 更多信息：Bundle 路径、容器路径、权限、协议

点「降级」
   └─ 解析 trackId → 三源拉历史版本 → 用户选版本
        ├─ 本地有同版本 IPA → 解包覆盖安装
        └─ SKUIItemStateCenter 下单（appExtVrsId = 历史版本钥匙）
             └─ Apple 自己的下载 / 验签 / 安装链路
```

---

## 三条硬约束

1. **不改变 App 的签名和沙盒** —— 安装、卸载、权限重置、终止进程全部走系统 API 或私有 daemon
2. **不收集凭证** —— 需要 Apple ID 密码的环节一律交给系统原生弹窗
3. **面板必须轻** —— 常驻 SpringBoard，任何常驻对象、定时器、观察者都要算成本

---

## 当前版本

`0.0.39` · dylib 696 KB（arm64 + arm64e 两个切片） · deb 约 192 KB

构建：GitHub Actions，`THEOS_PACKAGE_SCHEME=roothide`，产物 `*_iphoneos-arm64e.deb`。

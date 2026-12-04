# 壹票达助手 · iOS App（IPA）工程说明

> 目标：做一个能装在 iPhone 上的 App，**内置登录 + 内置抓取**，不依赖电脑、不依赖 HTTP Catcher。

## 一、结论先说清

| 能力 | 能不能在 App 内实现 | 说明 |
|---|---|---|
| 搜索 / 场次 / 票档 / 库存 | ✅ 能 | 网关接口已全部还原，App 直接调 |
| 提交订单 | ✅ 能（受风控） | 与电脑端一致，469/DWTL 时回库存监控 |
| **登录** | ⚠️ 只能"网页登录 + hook 抓取" | 微信小程序登录态由微信 SDK 签发（`wx.login` → code → 服务端 `code2session`），**这一步需要商户 AppSecret，服务端才有**，App 里无法自己完成 |
| 抓 token / cookie / SKU 字段 | ✅ 能 | App 内部本来就能拿到自己发出的请求，WKWebView 里 hook `fetch`/`XHR` 即可 |

所以正确设计是：

```
App 启动 → 登录页
   ├─ ① 粘贴 cURL（最稳，视频里「HTTP & HAR 工具」同款）
   └─ ② 内置 WKWebView 打开壹票达 H5 → 用户登录 → 注入 JS 抓 access-token
→ 拿到 token 后，App 原生跑 search / sessions / seat_plans / 库存监控 / 下单
```

## 二、工程结构

```
ios/
├── project.yml                 # XcodeGen 工程描述（不用手点 Xcode）
├── Sources/
│   ├── OneTicketApp.swift      # 入口 + 三个 Tab（首页/监控/登录）
│   ├── Models.swift            # Auth / 网关常量 / 数据模型 / AppStore
│   ├── API.swift               # 网关客户端（与 yipiaoda.py 一一对应）
│   ├── LoginView.swift         # 登录页：粘贴 cURL
│   ├── WebView.swift           # WKWebView + JS hook 抓 access-token
│   ├── SearchView.swift        # 搜索 → 场次 → 票档（显示可购数量）
│   ├── MonitorView.swift       # 监控中心：阈值/间隔/自动下单/日志
│   └── Info.plist
└── ../.github/workflows/ios-build.yml   # GitHub Actions 自动出 IPA
```

## 三、怎么编译出 IPA（Windows 上没有 Xcode）

### 方案 A：GitHub Actions（推荐，全自动）

1. 在 GitHub 新建一个仓库（私有也行）
2. 把这台机器上的 `ios/` 目录和 `.github/workflows/ios-build.yml` 一起 push 上去
3. 打开仓库 → Actions → `build-ios` → Run workflow
4. 跑完在 Artifacts 里下载 **OneTicket-ipa**
5. 解压得到 `OneTicket.ipa`

> 输出的是**未签名 IPA**。你手机越狱（roothide），直接 **TrollStore 安装**即可；
> 没越狱的话用 AltStore / SideStore 自签（7 天续签）。

### 方案 B：有 Mac 的话

```bash
brew install xcodegen
cd ios && xcodegen generate
open OneTicket.xcodeproj
# Xcode 里选你的开发者账号 → Run / Archive
```

## 四、App 里怎么"登录 + 抓取"

### ① 粘贴 cURL（立刻可用，零风险）

1. 手机小程序里点进任意演出，让页面发出一次 `crld.caiyicloud.com` 请求
2. HTTP Catcher / Stream 抓包 → 长按请求 → **导出 cURL**
3. App → 登录 → 粘贴 → 点「解析并保存登录」

App 用正则从 cURL 里取 `access-token:` 和 `Cookie:`，存 UserDefaults，之后所有接口自动带上。

### ② 内置网页登录（一次配置，之后自动）

`LoginView` 里的「打开网页登录并自动抓取」会：
- 用 WKWebView 打开你填的 H5 地址
- 在 `documentStart` 注入脚本，hook `window.fetch` 和 `XMLHttpRequest.setRequestHeader`
- 一旦请求头里出现 `access-token`，通过 `WKScriptMessageHandler` 回传原生层
- App 自动保存 token + `document.cookie`，关闭网页即可

> 需要一个**能登录的 H5 地址**。小程序里点右上角「···」→「复制链接」，或看 App 里「网页」按钮打开的地址。
> 把那个地址填进「登录页 URL」即可。

## 五、和电脑端的关系

App 的 `API.swift` 与 `yipiaoda.py` 完全同构：

| Python | Swift |
|---|---|
| `search()` | `API.shared.search()` |
| `sessions()` | `API.shared.sessions()` |
| `seat_plans()` | `API.shared.seatPlans()` |
| `audiences()` | `API.shared.audiences()` |
| `create_order()` | `API.shared.createOrder()` |

改一处逻辑，两边同步即可。

## 六、已知限制

- **登录**：微信授权必须由微信侧签发，App 只能"借"网页登录态；H5 若只支持微信内打开，就用方案 ① 粘贴 cURL
- **风控**：`create_order` 会返回 `469 DWTL`（与视频里的 429 同类），App 已做"失败回库存监控"
- **未签名 IPA**：需要 TrollStore / AltStore
- **证书**：App 直连网关走系统 TLS，不需要装任何 CA（这是相比抓包方案最大的好处）

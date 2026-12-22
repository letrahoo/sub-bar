# SubBar

常驻 macOS 菜单栏，一眼查看 AI 订阅配额和 API 余额。

[English](README.md)

- 菜单栏多种显示样式：双行、单行、进度条、状态点
- 5 小时 / 每周配额窗口与重置倒计时，API 余额
- 同一服务可添加多个账号，令牌自动续期
- 纯本地：内置 Go 服务负责轮询，密钥不出本机

## 安装

在 [Releases](../../releases) 下载 `SubBar-macOS.dmg` 或 `SubBar-macOS.zip`（支持 Apple Silicon 和 Intel），把 `SubBar.app` 拖入「应用程序」。如需本地构建 DMG，运行 `make all` 后打开 `dist/SubBar-macOS.dmg`。

构建产物为 ad-hoc 签名，未公证。首次打开请右键选择「打开」，或执行：

```bash
xattr -dr com.apple.quarantine /Applications/SubBar.app
```

App 启动时会拉起内置服务（`127.0.0.1:8328`），退出时自动关闭。浏览器访问同一地址可看到相同面板。

## 支持的数据源

| 类型 | 模式 |
| --- | --- |
| Antigravity、Codex / ChatGPT、Claude、Kimi（OAuth） | 订阅配额 |
| Google Gemini（API Key） | 密钥与限流状态 |
| DeepSeek、OpenRouter、Moonshot、SiliconFlow | API 余额 |
| OpenAI 兼容计费接口（NewAPI / OneAPI） | API 余额 |
| 自定义 HTTP JSON 接口 | 配额或余额 |
| 本地命令 / 脚本（标准输出 JSON） | 配额或余额 |
| 手动账本 / 固定周期订阅 | 配额或余额 |

## 本地命令 / 脚本数据源

「本地命令 / 脚本 (JSON)」直接执行本机可执行文件（不经 Shell，避免命令注入），并解析其标准输出的 JSON，可在一张卡片内同时展示余额与多窗口配额进度：

```json
{
  "planLabel": "Pro",
  "icon": "pulse",
  "accentColor": "amber",
  "currency": "USD",
  "balance": {
    "available": 120.5,
    "used": 29.5,
    "limit": 150,
    "details": [{ "label": "扩展额度", "value": "$0.00" }]
  },
  "windows": [
    {
      "key": "monthly",
      "label": "本月基础额度",
      "used": 29.5,
      "limit": 150,
      "usedDisplay": "$29.50 / $150.00",
      "resetsAt": "2027-01-01T00:00:00+08:00",
      "windowSeconds": 2592000
    }
  ]
}
```

## OAuth 客户端凭据

项目已默认内置各官方 CLI 的公开 OAuth 客户端标识（Antigravity、Codex、Claude、Kimi），开箱即可直接点击网页授权登录，无需手动配置。

如需自定义覆盖，可在添加入口弹窗的 OAuth 区域填写（保存在数据目录的 `oauth-clients.json`，权限 `0600`，接口不回显），或设置环境变量 `SUBBAR_OAUTH_<PROVIDER>_CLIENT_ID` 和 `_CLIENT_SECRET`（如 `SUBBAR_OAUTH_ANTIGRAVITY_OAUTH_CLIENT_ID`）。

## 数据与安全

- 数据目录：`~/Library/Application Support/SubBar`（可用 `SUBBAR_DATA_DIR` 覆盖），权限 `0700`。
- 服务默认只绑定回环地址。如需对外访问，使用 `-allow-non-loopback` 并在前面加带认证的反向代理。
- 拒绝跨站浏览器请求。

## 构建

```bash
make lint    # gofmt、go vet、脚本/JS 语法、密钥检查与 Swift 编译检查
make test    # Go 单元与集成测试（含 -race 竞态检测）
make accept  # 基于编译产物的黑盒端到端自动化验收测试
make verify  # 一键执行 lint + test + accept
make all     # 生成 dist/subbar-server、dist/SubBar.app 与 dist/SubBar-macOS.dmg
```

需要 Go 1.22+ 与 Xcode 命令行工具。推送 `v*` 标签会通过 GitHub Actions 自动构建并发布。

## 许可证

SubBar 使用 MIT 许可证。随应用离线打包的 [Google Material Icons](https://github.com/google/material-design-icons) 使用 [Apache 2.0 许可证](server/internal/web/static/material-icons.LICENSE.txt)。

# xuyu-plugins

「絮语 Xuyu」官方插件社区仓库。主题包、提示词包在这里提交，审核合并后自动进入插件市场。

> 絮语主程序：[ya-chang/xuyu](https://github.com/ya-chang/xuyu)（v1.2.0 起更名为 Xuyu / 絮语）

## 这是什么

絮语的插件市场不存放插件本体，只读一份 `registry.json` 清单。本仓库就是这份清单的"生产地"：

```
xuyu-plugins/
├── plugins/            # 插件源码，每个插件一个目录（PR 提交到这里）
│   ├── sunrise-theme/         # 官方示例：主题包
│   └── cloud-sprite-daily/    # 官方示例：表情包
├── dist/               # 构建产物 <id>-<version>.xuyu-plugin（CI 自动生成，勿手改）
├── registry.json       # 市场清单（CI 自动生成，勿手改）
├── market.html         # 插件市场静态浏览页（分类 / 搜索），与 LXI 站点同内容
├── docs/manifest-spec.md   # 插件格式规范
└── scripts/
    ├── build-registry.ps1  # 校验 + 打包 + 生成清单（-PublishLxi 一并发布到 LXI）
    ├── publish-lxi.ps1     # SFTP 发布到 LXI 站点（凭据在 C:\Users\admin\.lxi\hosting.json）
    └── validate-plugin.ps1 # 单插件校验 CLI
```

## 市场托管：LXI 主源 + GitHub 兜底

- **主源（LXI）**：插件市场页 <https://xuyu.lxi.be/market.html>，清单 <https://xuyu.lxi.be/registry.json>，插件包 <https://xuyu.lxi.be/dist/*>。
- **兜底（GitHub）**：<https://ya-chang.github.io/xuyu-plugins/>（Pages，冗余）与 `raw.githubusercontent.com/ya-chang/xuyu-plugins/main/*`。客户端拉取/下载失败或超时会按 LXI → raw → Pages 顺序自动静默降级，对用户透明。
- 同步方式：`pwsh scripts/build-registry.ps1 -PublishLxi` 发布到 LXI；GitHub 侧由 CI 构建并提交 `dist/` 与 `registry.json`。两边 `registry.json` 内容一致。
- 仓库与 Release 始终在 GitHub，LXI 只做站点托管与流量入口。

## 如何提交插件

1. Fork 本仓库，在 `plugins/` 下新建目录（目录名 = 插件 id），放入 `plugin.json` 和入口文件。格式见 [docs/manifest-spec.md](docs/manifest-spec.md)。
2. 本地跑一遍校验（可选但推荐）：`pwsh scripts/build-registry.ps1`
3. 发 Pull Request。CI 会自动校验：id/版本号/入口文件/主题键白名单/提示词规则都会检查。
4. 合并到 main 后，CI 自动打包 `.xuyu-plugin` 到 `dist/` 并更新 `registry.json`，你的插件即刻出现在絮语的插件市场里。

## 审核标准

- **只收三类**：`theme`（主题包）、`sticker-pack`（表情包）和 `prompt`（提示词包）。不收任何可执行代码。
- **主题包**只允许数据值（颜色、尺寸、布局/组件规则、包内图片/字体路径），不允许 CSS 文本、选择器、`position`/`z-index`/`transform` 等布局逃逸写法；`layout` / `components` / `params`（可视化可调参数）为 2.0.0+ 扩展契约，格式见 [docs/manifest-spec.md](docs/manifest-spec.md)。
- **提示词包**的 `rules` 必须非空，且不含违法违规、色情、仇恨或针对真实人物的恶意内容。
- 描述与截图不得含广告导流或"微信"等第三方商标字眼（絮语有自己的品牌规范）。
- 同 id 不允许被不同作者占用；升级请更新自己插件的 `version` 后重新 PR。

## 本地开发

```powershell
# 校验全部插件 + 构建 dist/ + 重新生成 registry.json
pwsh scripts/build-registry.ps1

# 只校验不构建
pwsh scripts/build-registry.ps1 -ValidateOnly

# 构建后发布到 LXI 站点（市场主源；凭据见 scripts/publish-lxi.ps1 头部注释）
pwsh scripts/build-registry.ps1 -PublishLxi
```

构建产物可以在絮语「插件中心 → 从链接安装」里直接填 `dist/*.xuyu-plugin` 的 LXI 或 raw 地址试装。

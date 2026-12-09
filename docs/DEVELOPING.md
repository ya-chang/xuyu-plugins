# 插件开发指南

给「絮语 Xuyu」写插件（主题包 / 提示词包）的完整流程。格式细节见 [manifest-spec.md](./manifest-spec.md)。

## 0. 一分钟上手

```powershell
# 1. 复制一个示例当模板
Copy-Item -Recurse plugins/sunrise-theme plugins/my-theme
# 2. 改 plugins/my-theme/plugin.json 的 id/name/description（id 必须与目录名一致）
# 3. 自查
pwsh scripts/validate-plugin.ps1 -Path plugins/my-theme
# 4. 本地试装：打包后拖进絮语「插件中心」
pwsh scripts/build-registry.ps1 -ValidateOnly   # 全量校验
pwsh scripts/build-registry.ps1                  # 校验 + 产出 dist/*.xuyu-plugin
```

把 `dist/my-theme-<version>.xuyu-plugin` 拖进絮语插件中心（或「从链接安装」填 raw 地址），当场看效果。

## 1. 两种插件

| 类型 | 入口文件 | 能做什么 | 不能做什么 |
|---|---|---|---|
| `theme` 主题包 | `theme.json` | 16 个颜色变量、3 个尺寸变量、聊天背景图、气泡九宫格图、字体文件 | 注入 CSS/JS（会被直接拒绝） |
| `prompt` 提示词包 | `prompt.json` | 给单个角色追加行为规则（人设语气、回复节奏等） | 越权描述（规则只是提示词拼接） |

## 2. 主题包要点

- `colors` 只认 16 个键（见规范），值是 `#RRGGBB`；漏写的键跟随当前主题。
- `metrics` 只认 `message-gap / bubble-radius / bubble-padding`，格式 `数字+px`。
- 背景图 `background.chat`、气泡图 `bubble.image`（九宫格切片 `slice`）、字体 `font.file` 都必须是包内文件。
- **安全红线**：任何值含 `url(`、`javascript:`、`expression`、`position`、`z-index`、`transform` 会被校验和安装双重拒绝——主题只能是"数据值"。
- 配色建议：对比度别低于 4.5:1（正文）；深色主题记得同时调 `bubble-other`，不然白气泡会晃眼。

## 3. 提示词包要点

- `rules` 是字符串或字符串数组，会按行拼进角色的系统提示词。
- 写"行为"，不写"人设身份"（人设在角色配置里）：好的规则是「每次回复不超过三句话」，坏的规则是「你叫小薇」。
- `order` 控制拼接顺序（越大越靠后），多包共存时用它控制优先级。

## 4. 发布到市场

1. Fork 本仓库，把插件放到 `plugins/<id>/`（目录名 = `id`）。
2. `pwsh scripts/validate-plugin.ps1 -Path plugins/<id>` 自查通过。
3. 提 PR。CI 会自动校验；合并到 main 后自动打包 `.xuyu-plugin` 到 `dist/` 并重建 `registry.json`。
4. 维护者执行 `pwsh scripts/build-registry.ps1 -PublishLxi` 把 `registry.json` / `market.html` / `dist/*` 发布到 LXI 站点（市场主源），GitHub Pages 由 CI 自动同步为冗余兜底；两处内容一致。
5. 用户端：絮语「插件中心 → 市场」自动看到你的插件（默认从 LXI 拉取，失败自动静默降级 raw / GitHub Pages）；发新版本只要改 `version` 提 PR（同 id 升级必须递增）。

## 5. 常见校验错误

| ERROR | 原因 |
|---|---|
| `plugin.json 的 id 必须与目录名一致` | 目录叫 `my-theme` 但 id 写了别的 |
| `不允许的文件 xxx` | 塞了规范外的文件（如 .js/.css/.exe） |
| `colors 不允许的键 xxx` | 颜色键拼错或超范围 |
| `metrics.x 必须是数字+px` | 写了 `10` 或 `1.2em` |
| `rules 不能为空` | 提示词包没写规则 |
| `plugin.json 必须位于压缩包根目录` | 打包时多套了一层文件夹 |

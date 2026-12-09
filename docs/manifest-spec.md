# 插件格式规范（manifest-spec）

一个插件 = 一个目录，目录名必须与 `plugin.json` 的 `id` 一致。打包产物是 zip 格式的 `.xuyu-plugin` 文件，文件直接位于压缩包根目录（不要多套一层文件夹）。

## 目录内容

| 文件 | 必需 | 说明 |
|---|---|---|
| `plugin.json` | ✅ | 插件清单 |
| `theme.json` | 主题包必需 | 主题入口文件（文件名可自定，通过 `entry.theme` 声明） |
| `prompt.json` | 提示词包必需 | 提示词入口文件（通过 `entry.prompt` 声明） |
| `README.md` | 可选 | 插件说明 |
| 图片/字体 | 可选 | `png/jpg/jpeg/webp/gif/ttf/otf/woff/woff2`，仅主题包引用 |

除以上文件外不允许出现其他文件。

## plugin.json

```json
{
  "id": "sunrise-theme",
  "name": "晨光主题",
  "type": "theme",
  "version": "1.0.0",
  "author": "你的名字",
  "description": "一句话说明这个插件做什么",
  "homepage": "https://github.com/you/your-plugin",
  "minAppVersion": "1.1.0",
  "entry": { "theme": "theme.json" },
  "permissions": []
}
```

- `id`：只允许字母、数字、`. _ -`，不能包含 `..`，长度 ≤ 64。
- `type`：只能是 `theme` 或 `prompt`。
- `version`：至少两段数字（`1.0`、`1.2.3`），同 id 升级必须递增。
- `entry`：`type=theme` 时填 `theme` 字段，`type=prompt` 时填 `prompt` 字段，值为包内相对文件名。

## theme.json（主题包入口）

只接受"数据值"，不接受任何 CSS 文本。

```json
{
  "name": "晨光",
  "description": "暖橙色晨光主题",
  "colors": {
    "primary-color": "#e8833a",
    "primary-hover": "#d9742c",
    "bg-primary": "#fdf8f2",
    "bg-secondary": "#f7ecdf",
    "bg-hover": "#f0e2cf",
    "bg-nav": "#4b3b2e",
    "bg-nav-hover": "#5c4a39",
    "bg-nav-active": "#6d5844",
    "text-primary": "#3d2e20",
    "text-secondary": "#8a745e",
    "text-link": "#c96a1f",
    "border-color": "#e7d6c0",
    "bubble-self": "#f3c98b",
    "bubble-other": "#ffffff",
    "unread-badge": "#e8833a",
    "typing-color": "#c98d4b"
  },
  "metrics": {
    "message-gap": "10px",
    "bubble-radius": "14px",
    "bubble-padding": "12px"
  },
  "background": { "chat": "chat-bg.png" },
  "bubble": { "image": "bubble.png", "slice": 8, "width": 120 },
  "font": { "family": "MyFont", "file": "myfont.ttf" }
}
```

- `colors` 键只允许这 16 个：`primary-color / primary-hover / bg-primary / bg-secondary / bg-hover / bg-nav / bg-nav-hover / bg-nav-active / text-primary / text-secondary / text-link / border-color / bubble-self / bubble-other / unread-badge / typing-color`。
- `metrics` 键只允许 3 个：`message-gap / bubble-radius / bubble-padding`，值必须是 `数字+px`。
- `background` / `bubble` / `font` 可选，引用的文件必须在包内。
- 任何值包含 `url(`、`javascript:`、`expression`、`position`、`z-index`、`transform` 会被直接拒绝。

## prompt.json（提示词包入口）

```json
{
  "name": "慢热陪伴",
  "description": "先倾听、后回应的慢节奏陪伴风格",
  "rules": [
    "先复述对方的感受，再给出回应，不要急着给建议。",
    "每次回复不超过三句话，留出让对方继续说的空间。"
  ],
  "order": 5
}
```

- `rules`：字符串或字符串数组（数组会按行拼接），必填且非空。
- `order`：可选整数，控制规则在提示词里的拼接顺序，越大越靠后。
- `description`：可选。

## registry.json（CI 生成，供了解格式）

```json
{
  "plugins": [
    {
      "id": "sunrise-theme",
      "name": "晨光主题",
      "version": "1.0.0",
      "type": "theme",
      "author": "絮语官方示例",
      "description": "暖橙晨光配色，柔和圆角气泡，更松弛的行距。",
      "homepage": "https://github.com/ya-chang/xuyu-plugins/tree/main/plugins/sunrise-theme",
      "downloadUrl": "https://raw.githubusercontent.com/ya-chang/xuyu-plugins/main/dist/sunrise-theme-1.0.0.xuyu-plugin"
    }
  ]
}
```

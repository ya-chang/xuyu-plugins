# 插件格式规范（manifest-spec）

一个插件 = 一个目录，目录名必须与 `plugin.json` 的 `id` 一致。打包产物是 zip 格式的 `.xuyu-plugin` 文件，文件直接位于压缩包根目录（不要多套一层文件夹）。

## 目录内容

| 文件 | 必需 | 说明 |
|---|---|---|
| `plugin.json` | ✅ | 插件清单 |
| `theme.json` | 主题包必需 | 主题入口文件（文件名可自定，通过 `entry.theme` 声明） |
| `prompt.json` | 提示词包必需 | 提示词入口文件（通过 `entry.prompt` 声明） |
| `sticker.json` | 表情包必需 | 表情包入口文件（通过 `entry.stickerPack` 声明），标签随包分发 |
| `README.md` | 可选 | 插件说明 |
| 图片/字体 | 可选 | `png/jpg/jpeg/webp/gif/ttf/otf/woff/woff2`，主题包/表情包引用 |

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
- `type`：只能是 `theme`、`prompt` 或 `sticker-pack`。
- `version`：至少两段数字（`1.0`、`1.2.3`），同 id 升级必须递增。
- `entry`：`type=theme` 时填 `theme` 字段，`type=prompt` 时填 `prompt` 字段，`type=sticker-pack` 时填 `stickerPack` 字段，值为包内相对文件名。
- **字段白名单（未知键一律拒收）**：`plugin.json` 只允许 `id / name / version / type / minAppVersion / author / homepage / description / entry / permissions` 这 10 个键，与应用端安装校验一致；任何多余字段（如 `tags`、`icon`、`keywords`）都会被校验 CLI 与应用端直接拒绝，想标注分类请写进 `description`。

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
  "motion": {
    "bubble-enter": "jelly",
    "toggle": "glass",
    "background-flow": "sheen",
    "speed": "normal"
  },
  "background": { "chat": "chat-bg.png" },
  "bubble": {
    "self": { "image": "bubble-self.png", "slice": 8, "width": 24 },
    "other": { "image": "bubble-other.png", "slice": 8, "width": 24 }
  },
  "font": { "family": "MyFont", "file": "myfont.woff2" }
}
```

- `colors` 键只允许这 16 个：`primary-color / primary-hover / bg-primary / bg-secondary / bg-hover / bg-nav / bg-nav-hover / bg-nav-active / text-primary / text-secondary / text-link / border-color / bubble-self / bubble-other / unread-badge / typing-color`。
- `metrics` 键只允许 3 个：`message-gap / bubble-radius / bubble-padding`，值必须是 `数字+px`。
- `motion` 可选（需 絮语 Xuyu 1.4.1+，老版本装不了时请检查 `minAppVersion`）：**只能点名预设，不能写 CSS**。四个键各自只允许一组固定值：
  - `bubble-enter`（气泡浮现）：`none / fade-rise / jelly / glass-float / pop / settle`
  - `toggle`（开关微交互）：`default / apple / jelly / glass / metal / cyber / soft`
  - `background-flow`（背景流光）：`none / aurora / sheen / scan / drift / mist`
  - `speed`（节奏）：`slow / normal / fast`
  不写 `motion` 或写 `none` = 不动效，完全向后兼容。
- `layout` 可选（需 絮语 Xuyu 2.0.0+，2026-12-12 契约扩展）：布局规则，只接受数据值：
  - `sidebar-width`：160px~480px；`sidebar-gap` / `list-gap` / `list-item-radius`：0px~32px，均为 `数字+px`
  - `density`：`compact / cozy / relaxed` 三档密度预设
- `components` 可选（需 絮语 Xuyu 2.0.0+，2026-12-12 契约扩展）：**固定按钮宇宙内的增删改**，分两组：
  - `toolbar`（输入框上方工具栏）槽位：`emoji / sticker / red-packet / file / history`
  - `actionRow`（发送行）槽位：`send`
  每个槽位字段：`id`（必填，白名单内）、`visible`（显隐）、`order`（0~99 排序）、`size`（12px~48px 图标大小）、`color`（合法色值）、`radius`（0px~24px 圆角）。数量不得超过该组槽位总数，`id` 不可重复。未知分组、未知槽位、未知字段一律拒收。
- `params` 可选（需 絮语 Xuyu 2.0.0+，2026-12-12 契约扩展）：可调参数声明，上限 16 条，用户在插件中心「调参」里可视化修改并持久化。每条字段：
  - `key`：小写短横线，1~32 字符，全包唯一；`label` 1~40 字；`desc` ≤ 120 字（可选）
  - `type`：`number / enum / color`，必须与目标段匹配（`colors` 段只能 `color`，其余段不能 `color`）
  - `target`：`colors.<键> / metrics.<键> / layout.<键> / motion.<键>`，只能指向对应段的白名单键
  - `number`：`default / min / max / step` 均为 `数字+px`，`min < max`，且 `default` 与 `min~max` 都必须落在目标键允许区间内
  - `enum`：`options` 2~8 项，取值必须在目标键预设内，`default` 必须在 `options` 之内
  - `color`：`default` 为合法色值（hex / rgb / rgba / hsl / hsla）
- `background` / `bubble` / `font` 可选，引用的文件必须在包内。气泡图是九宫格 PNG（`slice` 为图上的边框像素宽 1~64，`width` 为渲染边框宽 1~600，默认 24）；字体只支持 `woff2`。
- 资源文件（图片/字体）放**根目录**或 `assets/` 一层子目录（如 `assets/chat-bg.png`）均可；隐藏文件、多级目录、白名单之外的扩展名一律拒收。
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

## sticker.json（表情包入口，sticker-pack）

标签随包离线分发、导入即用、用户可改；应用运行时只做纯文本标签检索（按情绪/场景/关键词打分 + 随机去重），不做任何自动/视觉打标。

```json
{
  "name": "云朵精灵",
  "description": "白色小云朵精灵贴纸",
  "stickers": [
    {
      "file": "happy.png",
      "name": "开心",
      "emotion": ["开心", "高兴"],
      "scene": ["庆祝", "日常"],
      "keywords": ["耶", "好耶"],
      "group": "日常"
    }
  ]
}
```

- `name`：表情包名，1~40 字符，必填。
- `stickers`：1~60 张；每张 `file` 为包内图片相对路径（根目录扁平或 `assets/` 一层，`png/jpg/jpeg/webp/gif`，单图 ≤ 2 MB），`name` 为 1~20 字符。
- `emotion` / `scene` / `keywords`：可选字符串数组，检索权重依次为 情绪×3 / 场景×2 / 关键词×1；单个标签 ≤ 12 字，每张贴纸每类 ≤ 10 个。没打标的贴纸存得进但检索不到。
- `group`：可选分组名。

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
      "downloadUrl": "https://xuyu.lxi.be/dist/sunrise-theme-1.0.0.xuyu-plugin",
      "image": "https://xuyu.lxi.be/previews/sunrise-theme.jpg",
      "preview": {
        "colors": { "primary-color": "#F5A623", "bg-primary": "#FFF8EE" },
        "metrics": { "bubble-radius": "18px" },
        "motion": { "bubble-enter": "fade-rise" }
      }
    }
  ]
}
```

- `image`：可选，插件预览图 URL。`build-registry.ps1` 检测到仓库 `previews/<id>.jpg|png|webp` 时自动写入，
  客户端插件卡片 / 详情弹窗与 `market.html` 都用它做封面；图片加载失败会按 LXI → raw → GitHub Pages 换镜像。
- `preview`：主题包的装前预览快照（色板 / 尺寸 / 动效 / 布局），由 CI 从 `theme.json` 提取，`layout` 为 2026-12-12 起新增的快照段。


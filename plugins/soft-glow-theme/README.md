# 柔光主题（soft-glow-theme）

絮蓝柔光系美化包：雾蓝渐变聊天背景、大圆角气泡、可调布局与按钮、三档密度，内置 **10 项可视化参数**——不需要改包，用户就能在插件中心调出自己的版本。

## 能力面

| 能力 | 内容 |
| --- | --- |
| 主题 | 配色（絮蓝 #5B6CE8 主色系）、字体（Sora）、九宫格气泡、聊天背景、动效（settle / soft / mist 三预设） |
| 布局 | 侧栏宽度、侧栏与列表间距、列表条目圆角、compact / cozy / relaxed 三档密度 |
| 按钮与组件 | 工具栏（表情 / 贴纸 / 红包 / 文件 / 历史）与发送行按钮的显隐、顺序、大小、颜色、圆角 |
| 高度自定义 | 包内 `params` 声明 10 项可调参数，用户可视化调参并持久化；插件作者改包即可换风格 |

## 可调参数一览（theme.json 的 `params`）

| 参数 | 说明 | 类型 | 默认值 | 范围 / 选项 | 作用目标 |
| --- | --- | --- | --- | --- | --- |
| bubble-radius | 气泡圆角 | number | 18px | 8px ~ 28px | metrics.bubble-radius |
| bubble-padding | 气泡内边距 | number | 12px | 6px ~ 20px | metrics.bubble-padding |
| message-gap | 消息间距 | number | 10px | 4px ~ 20px | metrics.message-gap |
| sidebar-width | 侧栏宽度 | number | 272px | 220px ~ 360px | layout.sidebar-width |
| list-gap | 列表行间距 | number | 6px | 0px ~ 16px | layout.list-gap |
| list-item-radius | 列表条目圆角 | number | 12px | 0px ~ 20px | layout.list-item-radius |
| density | 整体密度 | enum | relaxed | compact / cozy / relaxed | layout.density |
| accent | 主题强调色 | color | #5B6CE8 | 任意合法色值 | colors.primary-color |
| bubble-tint | 自己气泡颜色 | color | #DCE3FB | 任意合法色值 | colors.bubble-self |
| speed | 动效速度 | enum | normal | slow / normal / fast | motion.speed |

## 用户如何调参

1. 安装并启用本插件；
2. 打开插件中心 → 「柔光主题」卡片 → 点击「调参」；
3. 拖动滑杆 / 点选枚举 / 取色器选色，改动即保存到本机 `settings.json` 的 `pluginParams`，重启保留；
4. 点「恢复默认」回到包内默认值；卸载插件后参数残留无害，重装即重新生效。

## 插件作者如何改包换风格

1. 改 `theme.json` 里的 `colors` / `metrics` / `motion` / `layout` / `components` 直接换整体气质；
2. 想暴露给用户的可调项，在 `params` 数组里声明：
   - `key`：小写短横线，≤ 32 字符且全包唯一；
   - `label` ≤ 40 字、`desc` ≤ 120 字；
   - `type`：number / enum / color，必须与 `target` 所在段匹配（colors 段只能 color；其余段不能 color）；
   - `target`：`colors.键` / `metrics.键` / `layout.键` / `motion.键`，只能指向白名单键；
   - number 带 `default` / `min` / `max` / `step`（数字+px）；enum 带 `options`（2~8 项，取值必须在预设内）且 `default` 在 options 之内。
3. 上限 16 条；未知键、越界值、`url(` / `javascript:` / `expression` / `position` / `z-index` / `transform` 等逃逸写法会被安装校验直接拒收；
4. 改完用 `pwsh scripts/validate-plugin.ps1 -Path plugins/soft-glow-theme` 校验，再跑 `build-registry.ps1` 更新市场。

## 契约兼容说明

`layout` / `components` / `params` 为 2026-12-12 契约扩展字段（只增不改），需要 2.0.0-rc.1 及以上版本；旧版本会按「未知键拒收」安全拒绝安装，不会部分生效。

## 许可与出处

- `font.woff2`：Sora 字体（Open Font License 1.1），沿用仓库内 liquid-glass-theme 的同一字体文件。
- `bubble-self.png` / `bubble-other.png` / `chat-bg.jpg`：本包原创绘制与生成。
- `soft` 动效预设的新拟物双影参数与缓动改编自 [xiaxia-motion-library](https://github.com/xiaxia-motion/xiaxia-motion-library)（MIT License，Copyright (c) 2024 xiaxia），见主工程 `src/renderer/styles/motion.css` 内注释；改动处已注明。
- 其余主题资源为原创。参考仓库 WCLab（GPL-3.0）与 dawnui（PolyForm Noncommercial）未取用任何代码。

# 云朵精灵·日常篇（sticker-pack 示例）

`sticker-pack` 子类型的示例插件（1.5.0 起支持）：标签随包离线分发，导入即用、用户可改。

- 图源：原创生成素材（与应用内置默认图同一 IP），本仓库自有，不涉及第三方素材协议。
- 机制参考 dsh-nekowhale-stickers（Apache-2.0）的「离线预标注 + 运行时纯文本标签检索」思路，代码与素材均为原创。
- 校验：`pwsh scripts/validate-plugin.ps1 -Path plugins/cloud-sprite-daily`

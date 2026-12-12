# 校验 plugins/ 全部插件，构建 dist/*.xuyu-plugin，并重新生成 registry.json。
# 可选 -PublishLxi 把 registry.json / market.html / dist/* 一并发布到 LXI 站点
# （https://xuyu.lxi.be，市场主源；GitHub Pages 保留为冗余兜底）。
# 用法：
#   pwsh scripts/build-registry.ps1                # 校验 + 构建 + 生成清单
#   pwsh scripts/build-registry.ps1 -ValidateOnly  # 只校验
#   pwsh scripts/build-registry.ps1 -PublishLxi    # 构建后发布到 LXI
param(
    [switch]$ValidateOnly,
    [switch]$PublishLxi,
    # downloadUrl 前缀：LXI 站点为主源（客户端失败时自动镜像换源 raw / GitHub Pages）
    [string]$RepoRawBase = 'https://xuyu.lxi.be'
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$pluginsDir = Join-Path $root 'plugins'
$distDir = Join-Path $root 'dist'

# 与 src-tauri/src/plugin/theme.rs 的白名单保持一致
$ColorKeys = @(
    'primary-color', 'primary-hover', 'bg-primary', 'bg-secondary', 'bg-hover',
    'bg-nav', 'bg-nav-hover', 'bg-nav-active', 'text-primary', 'text-secondary',
    'text-link', 'border-color', 'bubble-self', 'bubble-other', 'unread-badge', 'typing-color'
)
$MetricKeys = @('message-gap', 'bubble-radius', 'bubble-padding')
# 动效白名单：与 src-tauri/src/plugin/theme.rs 的 MOTION_PRESETS、前端 pluginTheme.ts 保持一致（改动需多处同步）
# 2026-12-12 契约扩展（只增不改）：bubble-enter 增 settle、toggle 增 soft、background-flow 增 mist
$MotionPresets = @{
    'bubble-enter'    = @('none', 'fade-rise', 'jelly', 'glass-float', 'pop', 'settle')
    'toggle'          = @('default', 'apple', 'jelly', 'glass', 'metal', 'cyber', 'soft')
    'background-flow' = @('none', 'aurora', 'sheen', 'scan', 'drift', 'mist')
    'speed'           = @('slow', 'normal', 'fast')
}
# 布局白名单（2026-12-12 契约扩展）：px 键按区间校验，density 三档枚举（与 theme.rs 一致）
$LayoutKeys = @('sidebar-width', 'sidebar-gap', 'list-gap', 'list-item-radius', 'density')
$LayoutPxRanges = @{
    'sidebar-width'     = @(160, 480)
    'sidebar-gap'       = @(0, 32)
    'list-gap'          = @(0, 32)
    'list-item-radius'  = @(0, 32)
}
$DensityPresets = @('compact', 'cozy', 'relaxed')
# 组件槽位白名单（2026-12-12 契约扩展）：固定按钮宇宙内增删改（与 theme.rs 一致）
$ComponentGroups = @{
    'toolbar'   = @('emoji', 'sticker', 'red-packet', 'file', 'history')
    'actionRow' = @('send')
}
$ComponentSlotKeys = @('id', 'visible', 'order', 'size', 'color', 'radius')
# 可调参数声明键（2026-12-12 契约扩展，与 theme.rs 的 PARAM_DECL_KEYS 一致）
$ParamDeclKeys = @('key', 'label', 'desc', 'type', 'target', 'default', 'min', 'max', 'step', 'options')
# plugin.json 键白名单：与 src-tauri/src/plugin/mod.rs 的 read_manifest 保持一致（改动需多处同步）
# 2026-12-12：补齐本校验（此前漏拦，插件包带 tags 被应用端拒装）
$ManifestKeys = @('id', 'name', 'version', 'type', 'minAppVersion', 'author', 'homepage', 'description', 'entry', 'permissions')
$ForbiddenSnippets = @('url(', 'javascript:', 'expression', 'position', 'z-index', 'transform')
# 资源文件可放根目录或 assets/ 一层子目录（与 src-tauri/src/plugin/mod.rs 的 check_archive_entry 一致）
$AllowedFilePattern = '^(plugin\.json|theme\.json|prompt\.json|sticker\.json|README\.md|(assets/)?[A-Za-z0-9._-]+\.(png|jpe?g|webp|gif|ttf|otf|woff2?))$'

$errors = @()
$entries = @()

function Fail([string]$msg) {
    $script:errors += $msg
}

foreach ($dir in Get-ChildItem -LiteralPath $pluginsDir -Directory | Sort-Object Name) {
    $id = $dir.Name
    $manifestPath = Join-Path $dir.FullName 'plugin.json'
    if (-not (Test-Path -LiteralPath $manifestPath)) {
        Fail "$id : 缺少 plugin.json"
        continue
    }
    try {
        $m = Get-Content -LiteralPath $manifestPath -Raw | ConvertFrom-Json
    } catch {
        Fail "$id : plugin.json 不是合法 JSON"
        continue
    }
    foreach ($mk in ($m.PSObject.Properties.Name)) {
        if ($mk -notin $ManifestKeys) { Fail "$id : plugin.json 不支持字段「$mk」（只允许 $($ManifestKeys -join ' / ')）" }
    }

    if ($m.id -ne $id) { Fail "$id : plugin.json 的 id 必须与目录名一致（当前 $($m.id)）" }
    if ($m.id -notmatch '^[A-Za-z0-9._-]+$' -or $m.id.Contains('..')) { Fail "$id : id 不合法" }
    if ([string]::IsNullOrWhiteSpace($m.name)) { Fail "$id : 缺少 name" }
    if ($m.version -notmatch '^\d+\.\d+') { Fail "$id : version 不合法（至少两段数字）" }
    if ($m.type -notin @('theme', 'prompt', 'sticker-pack')) { Fail "$id : type 只能是 theme / prompt / sticker-pack" }

    $entryFile = $null
    $t = $null
    if ($m.type -eq 'theme') { $entryFile = $m.entry.theme }
    elseif ($m.type -eq 'sticker-pack') { $entryFile = $m.entry.stickerPack }
    else { $entryFile = $m.entry.prompt }
    if ([string]::IsNullOrWhiteSpace($entryFile)) { Fail "$id : entry 缺少 $($m.type) 字段" }

    # 文件白名单
    foreach ($f in Get-ChildItem -LiteralPath $dir.FullName -Recurse -File) {
        $rel = $f.FullName.Substring($dir.FullName.Length + 1) -replace '\\', '/'
        if ($rel -notmatch $AllowedFilePattern) { Fail "$id : 不允许的文件 $rel" }
    }

    if ($m.type -eq 'theme') {
        $themePath = Join-Path $dir.FullName $entryFile
        if (-not (Test-Path -LiteralPath $themePath)) { Fail "$id : 找不到入口文件 $entryFile"; continue }
        $t = Get-Content -LiteralPath $themePath -Raw | ConvertFrom-Json
        foreach ($k in ($t.colors.PSObject.Properties.Name)) {
            if ($k -notin $ColorKeys) { Fail "$id : colors 不允许的键 $k" }
        }
        foreach ($k in ($t.metrics.PSObject.Properties.Name)) {
            if ($k -notin $MetricKeys) { Fail "$id : metrics 不允许的键 $k" }
            if ($t.metrics.$k -notmatch '^\d+px$') { Fail "$id : metrics.$k 必须是数字+px" }
        }
        if ($t.motion) {
            foreach ($k in ($t.motion.PSObject.Properties.Name)) {
                if (-not $MotionPresets.ContainsKey($k)) { Fail "$id : motion 不允许的键 $k" }
                elseif ([string]$t.motion.$k -notin $MotionPresets[$k]) { Fail "$id : motion.$k 的值「$($t.motion.$k)」不在预设内" }
            }
        }
        # 布局（2026-12-12 契约扩展）：键白名单 + px 区间 + density 枚举
        if ($t.layout) {
            foreach ($k in ($t.layout.PSObject.Properties.Name)) {
                if ($k -notin $LayoutKeys) { Fail "$id : layout 不允许的键 $k"; continue }
                $v = [string]$t.layout.$k
                if ($k -eq 'density') {
                    if ($v -notin $DensityPresets) { Fail "$id : layout.density 的值「$v」不在预设内（compact / cozy / relaxed）" }
                } elseif ($v -notmatch '^\d+(\.\d+)?px$') {
                    Fail "$id : layout.$k 必须是数字+px"
                } else {
                    $num = [double]($v -replace 'px$', '')
                    $range = $LayoutPxRanges[$k]
                    if ($num -lt $range[0] -or $num -gt $range[1]) { Fail "$id : layout.$k 必须在 $($range[0])px~$($range[1])px 之间" }
                }
            }
        }
        # 组件（2026-12-12 契约扩展）：固定槽位宇宙内增删改，样式按数据值白名单
        if ($t.components) {
            foreach ($g in ($t.components.PSObject.Properties.Name)) {
                if (-not $ComponentGroups.ContainsKey($g)) { Fail "$id : components 不允许的分组 $g"; continue }
                $slots = @($t.components.$g)
                if ($slots.Count -gt $ComponentGroups[$g].Count) { Fail "$id : components.$g 槽位数量超过上限" }
                $seen = @()
                foreach ($slot in $slots) {
                    foreach ($sk in ($slot.PSObject.Properties.Name)) {
                        if ($sk -notin $ComponentSlotKeys) { Fail "$id : components.$g 槽位不支持字段 $sk" }
                    }
                    $sid = [string]$slot.id
                    if ($sid -notin $ComponentGroups[$g]) { Fail "$id : components.$g 的槽位「$sid」不在白名单内（$($ComponentGroups[$g] -join ' / ')）"; continue }
                    if ($seen -contains $sid) { Fail "$id : components.$g 的槽位「$sid」重复" }
                    $seen += $sid
                    if ($null -ne $slot.order -and ([int]$slot.order -lt 0 -or [int]$slot.order -gt 99)) { Fail "$id : components.$g 槽位「$sid」order 必须在 0~99" }
                    if ($null -ne $slot.size -and ([string]$slot.size -notmatch '^\d+(\.\d+)?px$' -or [double](([string]$slot.size) -replace 'px$', '') -lt 12 -or [double](([string]$slot.size) -replace 'px$', '') -gt 48)) { Fail "$id : components.$g 槽位「$sid」size 必须是 12px~48px" }
                    if ($null -ne $slot.radius -and ([string]$slot.radius -notmatch '^\d+(\.\d+)?px$' -or [double](([string]$slot.radius) -replace 'px$', '') -lt 0 -or [double](([string]$slot.radius) -replace 'px$', '') -gt 24)) { Fail "$id : components.$g 槽位「$sid」radius 必须是 0px~24px" }
                    if ($null -ne $slot.color -and [string]$slot.color -notmatch '^(#[0-9a-fA-F]{3,8}|(rgb|rgba|hsl|hsla)\([0-9.,%\s]+\))$') { Fail "$id : components.$g 槽位「$sid」color 不合法" }
                }
            }
        }
        # 可调参数（2026-12-12 契约扩展）：声明 key/label/说明/类型/默认值/范围，取值必须落回白名单
        if ($t.params) {
            $params = @($t.params)
            if ($params.Count -gt 16) { Fail "$id : params 数量超过上限（16）" }
            $seenKeys = @()
            foreach ($p in $params) {
                foreach ($pk in ($p.PSObject.Properties.Name)) {
                    if ($pk -notin $ParamDeclKeys) { Fail "$id : params 条目不支持字段 $pk" }
                }
                $pk2 = [string]$p.key
                if ($pk2 -notmatch '^[a-z][a-z0-9-]{0,31}$') { Fail "$id : params.key 不合法：$pk2"; continue }
                if ($seenKeys -contains $pk2) { Fail "$id : params.key 重复：$pk2"; continue }
                $seenKeys += $pk2
                if ([string]::IsNullOrWhiteSpace($p.label) -or ([string]$p.label).Length -gt 40) { Fail "$id : params.$pk2 的 label 必须为 1~40 字符" }
                if (([string]$p.desc).Length -gt 120) { Fail "$id : params.$pk2 的 desc 超长" }
                $target = [string]$p.target
                if ($target -notmatch '^(colors|metrics|layout|motion)\.[a-z-]+$') { Fail "$id : params.$pk2 的 target 不合法：$target"; continue }
                $section, $tkey = $target -split '\.', 2
                $targetOk = switch ($section) {
                    'colors' { $tkey -in $ColorKeys }
                    'metrics' { $tkey -in $MetricKeys }
                    'layout' { $tkey -in $LayoutKeys }
                    'motion' { $MotionPresets.ContainsKey($tkey) }
                    default { $false }
                }
                if (-not $targetOk) { Fail "$id : params.$pk2 的 target「$target」不在白名单内"; continue }
                $ptype = [string]$p.type
                if ($ptype -notin @('number', 'enum', 'color')) { Fail "$id : params.$pk2 的 type 只能是 number / enum / color"; continue }
                if ($section -eq 'colors' -and $ptype -ne 'color') { Fail "$id : params.$pk2 指向 colors 时 type 必须是 color" }
                if ($section -ne 'colors' -and $ptype -eq 'color') { Fail "$id : params.$pk2 的 type 与 target 段不匹配" }
                if ($ptype -eq 'color' -and [string]$p.default -notmatch '^(#[0-9a-fA-F]{3,8}|(rgb|rgba|hsl|hsla)\([0-9.,%\s]+\))$') { Fail "$id : params.$pk2 的 default 不是合法颜色" }
                if ($ptype -eq 'number') {
                    if ([string]$p.default -notmatch '^\d+(\.\d+)?px$') { Fail "$id : params.$pk2 的 default 必须是数字+px" }
                    if ($null -ne $p.min -and [string]$p.min -notmatch '^\d+(\.\d+)?px$') { Fail "$id : params.$pk2 的 min 必须是数字+px" }
                    if ($null -ne $p.max -and [string]$p.max -notmatch '^\d+(\.\d+)?px$') { Fail "$id : params.$pk2 的 max 必须是数字+px" }
                    if ($null -ne $p.min -and $null -ne $p.max -and [double](([string]$p.min) -replace 'px$', '') -ge [double](([string]$p.max) -replace 'px$', '')) { Fail "$id : params.$pk2 的 min 必须小于 max" }
                    $lo = if ($null -ne $p.min) { [double](([string]$p.min) -replace 'px$', '') } elseif ($section -eq 'layout' -and $LayoutPxRanges.ContainsKey($tkey)) { [double]$LayoutPxRanges[$tkey][0] } else { 0 }
                    $hi = if ($null -ne $p.max) { [double](([string]$p.max) -replace 'px$', '') } elseif ($section -eq 'layout' -and $LayoutPxRanges.ContainsKey($tkey)) { [double]$LayoutPxRanges[$tkey][1] } else { 9999 }
                    if ([double](([string]$p.default) -replace 'px$', '') -lt $lo -or [double](([string]$p.default) -replace 'px$', '') -gt $hi) { Fail "$id : params.$pk2 的 default 必须落在 min~max 之内" }
                    if ($section -eq 'layout' -and $LayoutPxRanges.ContainsKey($tkey)) {
                        $range = $LayoutPxRanges[$tkey]
                        if ($lo -lt [double]$range[0] -or $hi -gt [double]$range[1]) { Fail "$id : params.$pk2 的 min~max 必须落在 layout.$tkey 允许区间 $($range[0])~$($range[1]) 内" }
                    }
                }
                if ($ptype -eq 'enum') {
                    $options = @($p.options)
                    if ($options.Count -lt 2 -or $options.Count -gt 8) { Fail "$id : params.$pk2 的 options 必须为 2~8 项"; continue }
                    $presets = switch ($section) {
                        'layout' { $DensityPresets }
                        'motion' { $MotionPresets[$tkey] }
                        default { @() }
                    }
                    foreach ($o in $options) {
                        if ([string]$o -notin $presets) { Fail "$id : params.$pk2 的选项「$o」不在预设内" }
                    }
                    if ([string]$p.default -notin @($options | ForEach-Object { [string]$_ })) { Fail "$id : params.$pk2 的 default 必须在 options 之内" }
                }
            }
        }
        $raw = Get-Content -LiteralPath $themePath -Raw
        foreach ($bad in $ForbiddenSnippets) {
            if ($raw.Contains($bad)) { Fail "$id : theme.json 含禁止片段 $bad" }
        }
    } elseif ($m.type -eq 'sticker-pack') {
        # 表情包：sticker.json 标签随包分发；图片必须真实存在（与 Rust sticker_pack.rs 一致）
        $stickerPath = Join-Path $dir.FullName $entryFile
        if (-not (Test-Path -LiteralPath $stickerPath)) { Fail "$id : 找不到入口文件 $entryFile"; continue }
        $sp = Get-Content -LiteralPath $stickerPath -Raw | ConvertFrom-Json
        if ([string]::IsNullOrWhiteSpace($sp.name)) { Fail "$id : sticker.json 缺少 name" }
        if ($null -eq $sp.stickers -or $sp.stickers.Count -eq 0) { Fail "$id : sticker.json 里至少要有一张贴纸"; continue }
        if ($sp.stickers.Count -gt 60) { Fail "$id : 贴纸数量超过上限（60）" }
        $seenFiles = @()
        foreach ($s in $sp.stickers) {
            $sf = [string]$s.file
            if ([string]::IsNullOrWhiteSpace($sf)) { Fail "$id : 贴纸缺少 file"; continue }
            if ($sf -notmatch '^(assets/)?[A-Za-z0-9._-]+\.(png|jpe?g|webp|gif)$') { Fail "$id : 贴纸路径不合法 $sf" }
            if ($seenFiles -contains $sf) { Fail "$id : sticker.json 里图片重复 $sf" }
            $seenFiles += $sf
            if (-not (Test-Path -LiteralPath (Join-Path $dir.FullName ($sf -replace '/', [IO.Path]::DirectorySeparatorChar)))) {
                Fail "$id : 贴纸图片不存在 $sf"
            }
            if ([string]::IsNullOrWhiteSpace($s.name)) { Fail "$id : 贴纸 $sf 缺少 name" }
        }
    } else {
        $promptPath = Join-Path $dir.FullName $entryFile
        if (-not (Test-Path -LiteralPath $promptPath)) { Fail "$id : 找不到入口文件 $entryFile"; continue }
        $p = Get-Content -LiteralPath $promptPath -Raw | ConvertFrom-Json
        $rules = $p.rules
        $rulesText = if ($rules -is [array]) { ($rules -join "`n") } else { [string]$rules }
        if ([string]::IsNullOrWhiteSpace($rulesText)) { Fail "$id : prompt.json 的 rules 不能为空" }
    }

    if (-not $ValidateOnly) {
        New-Item -ItemType Directory -Force -Path $distDir | Out-Null
        $packName = "$id-$($m.version).xuyu-plugin"
        $tmpZip = Join-Path $env:TEMP "$id-$($m.version)-$([guid]::NewGuid().ToString('N')).zip"
        $names = Get-ChildItem -LiteralPath $dir.FullName -Recurse -File | ForEach-Object {
            $_.FullName.Substring($dir.FullName.Length + 1) -replace '\\', '/'
        }
        & tar -C $dir.FullName -c -a -f $tmpZip @names
        if ($LASTEXITCODE -ne 0) { Fail "$id : 打包失败"; continue }
        Move-Item -Force -LiteralPath $tmpZip -Destination (Join-Path $distDir $packName)
    }

    # 主题包把颜色/尺寸/动效快照写进 registry 的 preview 字段，客户端用它做「装前预览」
    $preview = $null
    if ($m.type -eq 'theme' -and $null -ne $t) {
        $previewColors = [ordered]@{}
        foreach ($k in ($t.colors.PSObject.Properties.Name)) {
            if ($k -in $ColorKeys) { $previewColors[$k] = [string]$t.colors.$k }
        }
        $previewMetrics = [ordered]@{}
        foreach ($k in ($t.metrics.PSObject.Properties.Name)) {
            if ($k -in $MetricKeys) { $previewMetrics[$k] = [string]$t.metrics.$k }
        }
        $preview = [ordered]@{ colors = $previewColors; metrics = $previewMetrics }
        if ($t.motion) {
            $previewMotion = [ordered]@{}
            foreach ($k in ($t.motion.PSObject.Properties.Name)) {
                if ($MotionPresets.ContainsKey($k)) { $previewMotion[$k] = [string]$t.motion.$k }
            }
            if ($previewMotion.Count -gt 0) { $preview.motion = $previewMotion }
        }
        # 布局快照（2026-12-12 契约扩展）：装前预览也覆盖布局规则
        if ($t.layout) {
            $previewLayout = [ordered]@{}
            foreach ($k in ($t.layout.PSObject.Properties.Name)) {
                if ($k -in $LayoutKeys) { $previewLayout[$k] = [string]$t.layout.$k }
            }
            if ($previewLayout.Count -gt 0) { $preview.layout = $previewLayout }
        }
    }

    $entry = [ordered]@{
        id          = $m.id
        name        = $m.name
        version     = $m.version
        type        = $m.type
        author      = [string]$m.author
        description = [string]$m.description
        homepage    = [string]$m.homepage
        downloadUrl = "$RepoRawBase/dist/$id-$($m.version).xuyu-plugin"
    }
    # 预览图（previews/<id>.jpg|png|webp）自动写进 registry 的 image 字段，
    # 客户端插件卡片 / 详情弹窗和 market.html 都用它做封面
    foreach ($ext in @('jpg', 'png', 'webp')) {
        $imgPath = Join-Path $root "previews/$id.$ext"
        if (Test-Path -LiteralPath $imgPath) {
            $entry.image = "$RepoRawBase/previews/$id.$ext"
            break
        }
    }
    if ($null -ne $preview) { $entry.preview = $preview }
    $entries += $entry
}

if ($errors.Count -gt 0) {
    $errors | ForEach-Object { Write-Output "ERROR: $_" }
    exit 1
}

if (-not $ValidateOnly) {
    $registry = [ordered]@{
        name        = 'Xuyu 官方插件市场'
        updated     = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
        plugins     = $entries
    }
    $registry | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath (Join-Path $root 'registry.json') -Encoding utf8
}

Write-Output ("校验通过：{0} 个插件{1}" -f $entries.Count, $(if ($ValidateOnly) { '（仅校验）' } else { '，dist/ 与 registry.json 已更新' }))

if ($PublishLxi -and -not $ValidateOnly) {
    & (Join-Path $PSScriptRoot 'publish-lxi.ps1')
}

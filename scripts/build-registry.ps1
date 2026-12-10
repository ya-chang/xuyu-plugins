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
# 动效白名单：与 src-tauri/src/plugin/theme.rs 的 MOTION_PRESETS、前端 pluginTheme.ts 保持一致（改动需三处同步）
$MotionPresets = @{
    'bubble-enter'    = @('none', 'fade-rise', 'jelly', 'glass-float', 'pop')
    'toggle'          = @('default', 'apple', 'jelly', 'glass', 'metal', 'cyber')
    'background-flow' = @('none', 'aurora', 'sheen', 'scan', 'drift')
    'speed'           = @('slow', 'normal', 'fast')
}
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

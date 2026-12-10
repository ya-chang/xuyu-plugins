# 单插件校验 CLI：提交 / 打包前自查，不用跑整个 registry 构建。
# 规则与 build-registry.ps1、src-tauri/src/plugin/theme.rs 的白名单保持一致（改动需三处同步）。
#
# 用法：
#   pwsh scripts/validate-plugin.ps1 -Path plugins/sunrise-theme        # 校验插件目录
#   pwsh scripts/validate-plugin.ps1 -Path dist/sunrise-theme-1.0.0.xuyu-plugin  # 校验成品包
# 退出码：0 = 通过；1 = 有错误（逐条打印 ERROR）
param(
    [Parameter(Mandatory = $true)][string]$Path
)

$ErrorActionPreference = 'Stop'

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
function Fail([string]$msg) { $script:errors += $msg }

function Test-PluginDir([string]$dir, [string]$expectId) {
    $manifestPath = Join-Path $dir 'plugin.json'
    if (-not (Test-Path -LiteralPath $manifestPath)) {
        Fail "缺少 plugin.json"
        return
    }
    try {
        $m = Get-Content -LiteralPath $manifestPath -Raw | ConvertFrom-Json
    } catch {
        Fail "plugin.json 不是合法 JSON"
        return
    }

    if ($expectId -and $m.id -ne $expectId) { Fail "plugin.json 的 id 必须与目录名一致（当前 $($m.id)）" }
    if ([string]::IsNullOrWhiteSpace($m.id) -or $m.id.Length -gt 64) { Fail "id 不能为空且长度 ≤ 64" }
    elseif ($m.id -notmatch '^[A-Za-z0-9._-]+$' -or $m.id.Contains('..')) { Fail "id 不合法：$($m.id)" }
    if ([string]::IsNullOrWhiteSpace($m.name)) { Fail "缺少 name" }
    if ($m.version -notmatch '^\d+\.\d+') { Fail "version 不合法（至少两段数字，如 1.0 / 1.2.3）" }
    if ($m.type -notin @('theme', 'prompt', 'sticker-pack')) { Fail "type 只能是 theme / prompt / sticker-pack" }

    $entryFile = $null
    if ($m.type -eq 'theme') { $entryFile = $m.entry.theme }
    elseif ($m.type -eq 'sticker-pack') { $entryFile = $m.entry.stickerPack }
    elseif ($m.type -eq 'prompt') { $entryFile = $m.entry.prompt }
    if ([string]::IsNullOrWhiteSpace($entryFile)) { Fail "entry 缺少 $($m.type) 字段" }

    foreach ($f in Get-ChildItem -LiteralPath $dir -Recurse -File) {
        $rel = $f.FullName.Substring($dir.Length + 1) -replace '\\', '/'
        if ($rel -notmatch $AllowedFilePattern) { Fail "不允许的文件 $rel" }
    }

    if ($m.type -eq 'theme') {
        $themePath = Join-Path $dir $entryFile
        if (-not (Test-Path -LiteralPath $themePath)) { Fail "找不到入口文件 $entryFile"; return }
        $raw = Get-Content -LiteralPath $themePath -Raw
        foreach ($bad in $ForbiddenSnippets) {
            if ($raw.Contains($bad)) { Fail "theme.json 含禁止片段 $bad" }
        }
        $t = $raw | ConvertFrom-Json
        foreach ($k in ($t.colors.PSObject.Properties.Name)) {
            if ($k -notin $ColorKeys) { Fail "colors 不允许的键 $k" }
        }
        foreach ($k in ($t.metrics.PSObject.Properties.Name)) {
            if ($k -notin $MetricKeys) { Fail "metrics 不允许的键 $k" }
            if ($t.metrics.$k -notmatch '^\d+px$') { Fail "metrics.$k 必须是数字+px（当前 $($t.metrics.$k)）" }
        }
        if ($t.motion) {
            foreach ($k in ($t.motion.PSObject.Properties.Name)) {
                if (-not $MotionPresets.ContainsKey($k)) { Fail "motion 不允许的键 $k（只允许 bubble-enter / toggle / background-flow / speed）" }
                elseif ([string]$t.motion.$k -notin $MotionPresets[$k]) { Fail "motion.$k 的值「$($t.motion.$k)」不在预设内：$($MotionPresets[$k] -join ' / ')" }
            }
        }
        # 引用的资源文件必须在包内
        foreach ($res in @($t.background.chat, $t.bubble.self.image, $t.bubble.other.image, $t.bubble.image, $t.font.file)) {
            if ($res -and -not (Test-Path -LiteralPath (Join-Path $dir $res))) { Fail "引用的文件不在包内：$res" }
        }
    } elseif ($m.type -eq 'sticker-pack') {
        # 表情包：标签随 sticker.json 分发（与 Rust sticker_pack.rs 一致）
        $stickerPath = Join-Path $dir $entryFile
        if (-not (Test-Path -LiteralPath $stickerPath)) { Fail "找不到入口文件 $entryFile"; return }
        $sp = Get-Content -LiteralPath $stickerPath -Raw | ConvertFrom-Json
        if ([string]::IsNullOrWhiteSpace($sp.name)) { Fail "sticker.json 缺少 name" }
        if ($null -eq $sp.stickers -or $sp.stickers.Count -eq 0) { Fail "sticker.json 里至少要有一张贴纸"; return }
        if ($sp.stickers.Count -gt 60) { Fail "贴纸数量超过上限（60）" }
        $seenFiles = @()
        foreach ($s in $sp.stickers) {
            $sf = [string]$s.file
            if ([string]::IsNullOrWhiteSpace($sf)) { Fail "贴纸缺少 file"; continue }
            if ($sf -notmatch '^(assets/)?[A-Za-z0-9._-]+\.(png|jpe?g|webp|gif)$') { Fail "贴纸路径不合法 $sf" }
            if ($seenFiles -contains $sf) { Fail "sticker.json 里图片重复 $sf" }
            $seenFiles += $sf
            if (-not (Test-Path -LiteralPath (Join-Path $dir ($sf -replace '/', [IO.Path]::DirectorySeparatorChar)))) {
                Fail "贴纸图片不存在 $sf"
            }
            if ([string]::IsNullOrWhiteSpace($s.name)) { Fail "贴纸 $sf 缺少 name" }
        }
    } else {
        $promptPath = Join-Path $dir $entryFile
        if (-not (Test-Path -LiteralPath $promptPath)) { Fail "找不到入口文件 $entryFile"; return }
        $p = Get-Content -LiteralPath $promptPath -Raw | ConvertFrom-Json
        $rules = $p.rules
        $rulesText = if ($rules -is [array]) { ($rules -join "`n") } else { [string]$rules }
        if ([string]::IsNullOrWhiteSpace($rulesText)) { Fail "prompt.json 的 rules 不能为空" }
    }
}

$resolved = Resolve-Path -LiteralPath $Path -ErrorAction SilentlyContinue
if (-not $resolved) {
    Write-Output "ERROR: 路径不存在 $Path"
    exit 1
}
$resolved = $resolved.Path

if (Test-Path -LiteralPath $resolved -PathType Container) {
    Test-PluginDir $resolved (Split-Path -Leaf $resolved)
} else {
    if ($resolved -notmatch '\.xuyu-plugin$') {
        Write-Output "ERROR: 只支持插件目录或 .xuyu-plugin 文件"
        exit 1
    }
    # 成品包校验：解到临时目录，先查 zip-slip，再按目录规则校验
    $tmp = Join-Path $env:TEMP "xuyu-validate-$([guid]::NewGuid().ToString('N'))"
    New-Item -ItemType Directory -Path $tmp | Out-Null
    try {
        & tar -xf $resolved -C $tmp 2>$null
        if ($LASTEXITCODE -ne 0) { Fail "解包失败，不是合法的 zip 包"; }
        else {
            foreach ($f in Get-ChildItem -LiteralPath $tmp -Recurse -File) {
                $rel = $f.FullName.Substring($tmp.Length + 1) -replace '\\', '/'
                if ($rel -match '(^|/)\.\.' -or [System.IO.Path]::IsPathRooted($rel)) { Fail "包内含危险路径 $rel" }
            }
            # 打包产物的文件直接在根目录（不套一层文件夹）
            if (-not (Test-Path -LiteralPath (Join-Path $tmp 'plugin.json'))) {
                Fail "plugin.json 必须位于压缩包根目录（不要多套一层文件夹）"
            } else {
                Test-PluginDir $tmp $null
            }
        }
    } finally {
        Remove-Item -Recurse -Force -LiteralPath $tmp -ErrorAction SilentlyContinue
    }
}

if ($errors.Count -gt 0) {
    $errors | ForEach-Object { Write-Output "ERROR: $_" }
    exit 1
}
Write-Output "校验通过：$Path"

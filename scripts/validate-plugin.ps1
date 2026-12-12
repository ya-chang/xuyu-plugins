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
# 动效白名单：与 src-tauri/src/plugin/theme.rs 的 MOTION_PRESETS、前端 pluginTheme.ts 保持一致（改动需多处同步）
# 2026-12-12 契约扩展（只增不改）：bubble-enter 增 settle、toggle 增 soft、background-flow 增 mist
$MotionPresets = @{
    'bubble-enter'    = @('none', 'fade-rise', 'jelly', 'glass-float', 'pop', 'settle')
    'toggle'          = @('default', 'apple', 'jelly', 'glass', 'metal', 'cyber', 'soft')
    'background-flow' = @('none', 'aurora', 'sheen', 'scan', 'drift', 'mist')
    'speed'           = @('slow', 'normal', 'fast')
}
# plugin.json 键白名单：与 src-tauri/src/plugin/mod.rs 的 read_manifest 保持一致（改动需多处同步）
# 2026-12-12：补齐本校验（此前漏拦，插件包带 tags 被应用端拒装）
$ManifestKeys = @('id', 'name', 'version', 'type', 'minAppVersion', 'author', 'homepage', 'description', 'entry', 'permissions')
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
    foreach ($mk in ($m.PSObject.Properties.Name)) {
        if ($mk -notin $ManifestKeys) { Fail "plugin.json 不支持字段「$mk」（只允许 $($ManifestKeys -join ' / ')）" }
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
    if ([string]::IsNullOrWhiteSpace($entryFile)) { Fail "entry 缺少 $($m.type) 字段（entry 必须是对象，如 { \"theme\": \"theme.json\" }）"; return }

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
        # 布局（2026-12-12 契约扩展）：键白名单 + px 区间 + density 枚举
        if ($t.layout) {
            foreach ($k in ($t.layout.PSObject.Properties.Name)) {
                if ($k -notin $LayoutKeys) { Fail "layout 不允许的键 $k（只允许 sidebar-width / sidebar-gap / list-gap / list-item-radius / density）"; continue }
                $v = [string]$t.layout.$k
                if ($k -eq 'density') {
                    if ($v -notin $DensityPresets) { Fail "layout.density 的值「$v」不在预设内（compact / cozy / relaxed）" }
                } elseif ($v -notmatch '^\d+(\.\d+)?px$') {
                    Fail "layout.$k 必须是数字+px"
                } else {
                    $num = [double]($v -replace 'px$', '')
                    $range = $LayoutPxRanges[$k]
                    if ($num -lt $range[0] -or $num -gt $range[1]) { Fail "layout.$k 必须在 $($range[0])px~$($range[1])px 之间" }
                }
            }
        }
        # 组件（2026-12-12 契约扩展）：固定槽位宇宙内增删改，样式按数据值白名单
        if ($t.components) {
            foreach ($g in ($t.components.PSObject.Properties.Name)) {
                if (-not $ComponentGroups.ContainsKey($g)) { Fail "components 不允许的分组 $g（只允许 toolbar / actionRow）"; continue }
                $slots = @($t.components.$g)
                if ($slots.Count -gt $ComponentGroups[$g].Count) { Fail "components.$g 槽位数量超过上限" }
                $seen = @()
                foreach ($slot in $slots) {
                    foreach ($sk in ($slot.PSObject.Properties.Name)) {
                        if ($sk -notin $ComponentSlotKeys) { Fail "components.$g 槽位不支持字段 $sk" }
                    }
                    $sid = [string]$slot.id
                    if ($sid -notin $ComponentGroups[$g]) { Fail "components.$g 的槽位「$sid」不在白名单内（$($ComponentGroups[$g] -join ' / ')）"; continue }
                    if ($seen -contains $sid) { Fail "components.$g 的槽位「$sid」重复" }
                    $seen += $sid
                    if ($null -ne $slot.order -and ([int]$slot.order -lt 0 -or [int]$slot.order -gt 99)) { Fail "components.$g 槽位「$sid」order 必须在 0~99" }
                    if ($null -ne $slot.size -and ([string]$slot.size -notmatch '^\d+(\.\d+)?px$' -or [double](([string]$slot.size) -replace 'px$', '') -lt 12 -or [double](([string]$slot.size) -replace 'px$', '') -gt 48)) { Fail "components.$g 槽位「$sid」size 必须是 12px~48px" }
                    if ($null -ne $slot.radius -and ([string]$slot.radius -notmatch '^\d+(\.\d+)?px$' -or [double](([string]$slot.radius) -replace 'px$', '') -lt 0 -or [double](([string]$slot.radius) -replace 'px$', '') -gt 24)) { Fail "components.$g 槽位「$sid」radius 必须是 0px~24px" }
                    if ($null -ne $slot.color -and [string]$slot.color -notmatch '^(#[0-9a-fA-F]{3,8}|(rgb|rgba|hsl|hsla)\([0-9.,%\s]+\))$') { Fail "components.$g 槽位「$sid」color 不合法" }
                }
            }
        }
        # 可调参数（2026-12-12 契约扩展）：声明 key/label/说明/类型/默认值/范围，取值必须落回白名单
        if ($t.params) {
            $params = @($t.params)
            if ($params.Count -gt 16) { Fail "params 数量超过上限（16）" }
            $seenKeys = @()
            foreach ($p in $params) {
                foreach ($pk in ($p.PSObject.Properties.Name)) {
                    if ($pk -notin $ParamDeclKeys) { Fail "params 条目不支持字段 $pk" }
                }
                $pkey = [string]$p.key
                if ($pkey -notmatch '^[a-z][a-z0-9-]{0,31}$') { Fail "params.key 不合法：$pkey"; continue }
                if ($seenKeys -contains $pkey) { Fail "params.key 重复：$pkey"; continue }
                $seenKeys += $pkey
                if ([string]::IsNullOrWhiteSpace($p.label) -or ([string]$p.label).Length -gt 40) { Fail "params.$pkey 的 label 必须为 1~40 字符" }
                if (([string]$p.desc).Length -gt 120) { Fail "params.$pkey 的 desc 超长" }
                $target = [string]$p.target
                if ($target -notmatch '^(colors|metrics|layout|motion)\.[a-z-]+$') { Fail "params.$pkey 的 target 不合法：$target"; continue }
                $section, $tkey = $target -split '\.', 2
                $targetOk = switch ($section) {
                    'colors' { $tkey -in $ColorKeys }
                    'metrics' { $tkey -in $MetricKeys }
                    'layout' { $tkey -in $LayoutKeys }
                    'motion' { $MotionPresets.ContainsKey($tkey) }
                    default { $false }
                }
                if (-not $targetOk) { Fail "params.$pkey 的 target「$target」不在白名单内"; continue }
                $ptype = [string]$p.type
                if ($ptype -notin @('number', 'enum', 'color')) { Fail "params.$pkey 的 type 只能是 number / enum / color"; continue }
                if ($section -eq 'colors' -and $ptype -ne 'color') { Fail "params.$pkey 指向 colors 时 type 必须是 color" }
                if ($section -ne 'colors' -and $ptype -eq 'color') { Fail "params.$pkey 的 type 与 target 段不匹配" }
                if ($ptype -eq 'color' -and [string]$p.default -notmatch '^(#[0-9a-fA-F]{3,8}|(rgb|rgba|hsl|hsla)\([0-9.,%\s]+\))$') { Fail "params.$pkey 的 default 不是合法颜色" }
                if ($ptype -eq 'number') {
                    if ([string]$p.default -notmatch '^\d+(\.\d+)?px$') { Fail "params.$pkey 的 default 必须是数字+px" }
                    if ($null -ne $p.min -and [string]$p.min -notmatch '^\d+(\.\d+)?px$') { Fail "params.$pkey 的 min 必须是数字+px" }
                    if ($null -ne $p.max -and [string]$p.max -notmatch '^\d+(\.\d+)?px$') { Fail "params.$pkey 的 max 必须是数字+px" }
                    if ($null -ne $p.min -and $null -ne $p.max -and [double](([string]$p.min) -replace 'px$', '') -ge [double](([string]$p.max) -replace 'px$', '')) { Fail "params.$pkey 的 min 必须小于 max" }
                    # default 必须落在 min~max 之内（缺省 min/max 时按 target 允许区间兜底）
                    $lo = if ($null -ne $p.min) { [double](([string]$p.min) -replace 'px$', '') } elseif ($section -eq 'layout' -and $LayoutPxRanges.ContainsKey($tkey)) { [double]$LayoutPxRanges[$tkey][0] } else { 0 }
                    $hi = if ($null -ne $p.max) { [double](([string]$p.max) -replace 'px$', '') } elseif ($section -eq 'layout' -and $LayoutPxRanges.ContainsKey($tkey)) { [double]$LayoutPxRanges[$tkey][1] } else { 9999 }
                    if ([double](([string]$p.default) -replace 'px$', '') -lt $lo -or [double](([string]$p.default) -replace 'px$', '') -gt $hi) { Fail "params.$pkey 的 default 必须落在 min~max 之内" }
                    if ($section -eq 'layout' -and $LayoutPxRanges.ContainsKey($tkey)) {
                        $range = $LayoutPxRanges[$tkey]
                        if ($lo -lt [double]$range[0] -or $hi -gt [double]$range[1]) { Fail "params.$pkey 的 min~max 必须落在 layout.$tkey 允许区间 $($range[0])~$($range[1]) 内" }
                    }
                }
                if ($ptype -eq 'enum') {
                    $options = @($p.options)
                    if ($options.Count -lt 2 -or $options.Count -gt 8) { Fail "params.$pkey 的 options 必须为 2~8 项"; continue }
                    $presets = switch ($section) {
                        'layout' { $DensityPresets }
                        'motion' { $MotionPresets[$tkey] }
                        default { @() }
                    }
                    foreach ($o in $options) {
                        if ([string]$o -notin $presets) { Fail "params.$pkey 的选项「$o」不在预设内" }
                    }
                    if ([string]$p.default -notin @($options | ForEach-Object { [string]$_ })) { Fail "params.$pkey 的 default 必须在 options 之内" }
                }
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

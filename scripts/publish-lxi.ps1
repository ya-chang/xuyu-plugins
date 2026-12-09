# 发布 xuyu-plugins 构建产物到 LXI 站点（https://xuyu.lxi.be）。
#
# 上传清单：registry.json、market.html、dist/*.xuyu-plugin。
# 传输方式：SFTP（LXI 托管自带文件访问，面板「Services → File access」给出连接信息）。
# 凭据：C:\Users\admin\.lxi\hosting.json（本机私有，绝不进仓库）：
#   {
#     "host": "panel.lxi.be", "port": 2222,
#     "user": "<hosting 用户名>", "password": "<密码>",
#     "webRoot": "public_html"
#   }
# 依赖 PowerShell 模块 Posh-SSH（Install-Module Posh-SSH -Scope CurrentUser）。
#
# 用法：
#   pwsh scripts/publish-lxi.ps1                                   # 上传 registry.json + market.html + dist/*
#   pwsh scripts/publish-lxi.ps1 -Files @{ 'C:\a\index.html' = 'index.html' }   # 上传任意文件映射
#   pwsh scripts/publish-lxi.ps1 -DryRun                           # 只列出将上传的文件

[CmdletBinding()]
param(
    [hashtable]$Files,
    [switch]$DryRun
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$credPath = 'C:\Users\admin\.lxi\hosting.json'
if (-not (Test-Path -LiteralPath $credPath)) {
    throw "缺少 SFTP 凭据文件 $credPath（字段见本脚本头部注释；该文件不要提交到仓库）"
}
$cred = Get-Content -LiteralPath $credPath -Raw | ConvertFrom-Json
foreach ($key in @('host', 'port', 'user', 'webRoot')) {
    if (-not $cred.$key) { throw "hosting.json 缺少字段：$key" }
}

if (-not $Files) {
    $Files = @{}
    $Files[(Join-Path $root 'registry.json')] = 'registry.json'
    $Files[(Join-Path $root 'market.html')] = 'market.html'
    foreach ($pack in (Get-ChildItem -LiteralPath (Join-Path $root 'dist') -Filter '*.xuyu-plugin' -File)) {
        $Files[$pack.FullName] = "dist/$($pack.Name)"
    }
    # 插件预览图（registry.json 的 image 字段指向 previews/<id>.jpg）
    $previewsDir = Join-Path $root 'previews'
    if (Test-Path -LiteralPath $previewsDir) {
        foreach ($img in (Get-ChildItem -LiteralPath $previewsDir -File)) {
            $Files[$img.FullName] = "previews/$($img.Name)"
        }
    }
}

$remoteRoot = ($cred.webRoot -replace '/$', '')
$plan = foreach ($local in ($Files.Keys | Sort-Object)) {
    if (-not (Test-Path -LiteralPath $local)) { throw "本地文件不存在：$local" }
    [pscustomobject]@{ Local = $local; Remote = "$remoteRoot/$($Files[$local])"; Size = (Get-Item -LiteralPath $local).Length }
}
$plan | Format-Table -AutoSize | Out-String | Write-Output
if ($DryRun) { Write-Output '（DryRun，未实际上传）'; return }

if (-not (Get-Module -ListAvailable -Name Posh-SSH)) {
    throw '缺少 Posh-SSH 模块：Install-Module Posh-SSH -Scope CurrentUser'
}

$secure = if ($cred.password) {
    ConvertTo-SecureString -String $cred.password -AsPlainText -Force
} else {
    throw 'hosting.json 目前仅支持 password 认证（字段 password）'
}
$session = New-SSHSession -ComputerName $cred.host -Port $cred.port -Credential (
    New-Object System.Management.Automation.PSCredential ($cred.user, $secure)
) -AcceptKey -ConnectionTimeout 30
try {
    $sftp = New-SFTPSession -ComputerName $cred.host -Port $cred.port -Credential (
        New-Object System.Management.Automation.PSCredential ($cred.user, $secure)
    ) -AcceptKey -ConnectionTimeout 30
    try {
        foreach ($item in $plan) {
            # 远端目录（dist/）不存在时先建；已存在的路径会报错，忽略即可。
            # 远端是 Unix 路径，必须用正斜杠（Split-Path 在 Windows 上会给出反斜杠）
            $remoteDir = ($item.Remote -replace '/[^/]+$', '')
            try { New-SFTPItem -SessionId $sftp.SessionId -Path $remoteDir -ItemType Directory -ErrorAction Stop | Out-Null } catch {}
            Set-SFTPItem -SessionId $sftp.SessionId -Path $item.Local -Destination $remoteDir -Force
            Write-Output ("已上传 {0} → {1}（{2:N0} B）" -f (Split-Path -Leaf $item.Local), $item.Remote, $item.Size)
        }
    } finally {
        Remove-SFTPSession -SessionId $sftp.SessionId | Out-Null
    }
} finally {
    Remove-SSHSession -SessionId $session.SessionId | Out-Null
}
Write-Output "发布完成：https://xuyu.lxi.be/ （market.html / registry.json / dist/）"

# 发版脚本：改版本号 → 构建两个安装包 → 生成 update.json（含 sha256）
#
# 用法：
#   powershell -ExecutionPolicy Bypass -File build\release.ps1 -Version 2.6 `
#       -BaseUrl https://github.com/<you>/<repo>/releases/download/v2.6
#
# 生成的 update.json 可直接放进仓库根目录（用 raw 链接），或上传到任意静态地址。

param(
    [Parameter(Mandatory = $true)][string]$Version,
    [string]$BaseUrl = '',
    [string]$Notes = '',
    [string]$OutDir = ''
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
if (-not $OutDir) { $OutDir = Join-Path $root 'dist' }

if ($Version -notmatch '^\d+\.\d+$') { throw '版本号请写成主.次，例如 2.6' }

Write-Host "==> 写入版本号 $Version" -ForegroundColor Cyan

function Replace-InFile([string]$path, [string]$pattern, [string]$replacement) {
    $t = [IO.File]::ReadAllText($path)
    $n = [regex]::Replace($t, $pattern, $replacement)
    if ($n -eq $t) { Write-Host ("    [跳过] 未匹配：" + (Split-Path -Leaf $path)) -ForegroundColor DarkYellow }
    [IO.File]::WriteAllText($path, $n, (New-Object Text.UTF8Encoding($true)))
}

$setup = Join-Path $root 'src\Setup.cs'
$app   = Join-Path $root 'src\转换器.ps1'
$read  = Join-Path $root 'src\使用说明.txt'

Replace-InFile $setup 'AssemblyVersion\("\d+\.\d+\.\d+\.\d+"\)' ('AssemblyVersion("' + $Version + '.0.0")')
Replace-InFile $setup 'AssemblyFileVersion\("\d+\.\d+\.\d+\.\d+"\)' ('AssemblyFileVersion("' + $Version + '.0.0")')
Replace-InFile $setup 'const string Version = "\d+\.\d+";' ('const string Version = "' + $Version + '";')
Replace-InFile $app   '\$script:AppVersion\s*=\s*''\d+\.\d+''' ("`$script:AppVersion = '" + $Version + "'")
Replace-InFile $read  '使用说明（v\d+\.\d+）' ('使用说明（v' + $Version + '）')

Write-Host '==> 构建' -ForegroundColor Cyan
& (Join-Path $PSScriptRoot 'build.ps1') -OutDir $OutDir

$exe64 = Join-Path $OutDir 'FFmpegConverter-Setup-x64.exe'
$exe32 = Join-Path $OutDir 'FFmpegConverter-Setup-x86.exe'

function Get-Sha256([string]$p) {
    $sha = [System.Security.Cryptography.SHA256]::Create()
    $fs = [IO.File]::OpenRead($p)
    $h = $sha.ComputeHash($fs)
    $fs.Close(); $sha.Clear()
    return ([BitConverter]::ToString($h) -replace '-', '').ToLower()
}

$obj = [ordered]@{
    version = $Version
}
if ($BaseUrl) {
    $b = $BaseUrl.TrimEnd('/')
    $obj['url64'] = $b + '/FFmpegConverter-Setup-x64.exe'
    $obj['url32'] = $b + '/FFmpegConverter-Setup-x86.exe'
    $obj['url']   = $b + '/FFmpegConverter-Setup-x64.exe'
}
else {
    $obj['url'] = 'FFmpegConverter-Setup-x64.exe'
}
if ($Notes) { $obj['notes'] = $Notes }
# 按位数分开给校验值：64 位程序只认 sha256_64，32 位只认 sha256_32
$obj['sha256_64'] = Get-Sha256 $exe64
$obj['sha256_32'] = Get-Sha256 $exe32
# 兼容旧解析器：仍保留 x64 的 sha256
$obj['sha256'] = $obj['sha256_64']

$json = $obj | ConvertTo-Json -Depth 3
$out = Join-Path $root 'update.json'
# 统一写成不带 BOM 的 UTF-8：有些 JSON 解析器（含老旧 PowerShell）会被 BOM 噎住
$clean = ([string]$json).TrimStart([char]0xFEFF) -replace "`r`n", "`n"
[IO.File]::WriteAllBytes($out, ([Text.UTF8Encoding]::new($false)).GetBytes($clean))

Write-Host ''
Write-Host "==> 完成：$out" -ForegroundColor Green
Write-Host $json
Write-Host ''
Write-Host '下一步：' -ForegroundColor Yellow
Write-Host ("  1) 把 dist 里的两个 exe 传到 GitHub Release（标签 v" + $Version + "）")
Write-Host '  2) 把 update.json 提交到仓库根目录（用 raw 链接当地址）'

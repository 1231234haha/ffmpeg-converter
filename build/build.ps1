# 构建脚本：把一个 .NET 2.0 的 C# 安装器 + PowerShell 主程序打包成两个 exe
# 用法：powershell -ExecutionPolicy Bypass -File build\build.ps1 [-OutDir <目录>]

param(
    [string]$OutDir = ''
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
if (-not $OutDir) { $OutDir = Join-Path $root 'dist' }
if (-not (Test-Path -LiteralPath $OutDir)) { New-Item -ItemType Directory -Path $OutDir -Force | Out-Null }

$srcApp   = Join-Path $root 'src\转换器.ps1'
$srcBat   = Join-Path $root 'src\启动转换器.bat'
$srcRead  = Join-Path $root 'src\使用说明.txt'
$srcUnin  = Join-Path $root 'src\卸载.ps1.in'
$srcIco   = Join-Path $root 'src\转换器.ico'
$srcSetup = Join-Path $root 'src\Setup.cs'

foreach ($f in @($srcApp, $srcBat, $srcRead, $srcUnin, $srcIco, $srcSetup)) {
    if (-not (Test-Path -LiteralPath $f)) { throw "缺少源文件：$f" }
}

# ---- 找 csc：优先 .NET 2.0（兼容 Win7 自带运行时），没有就用 4.0 ----
function Find-Csc([string]$arch) {
    $fws = @('v2.0.50727', 'v4.0.30319')
    $dirs = @()
    if ($arch -eq 'x64') { $dirs += "${env:WINDIR}\Microsoft.NET\Framework64" }
    $dirs += "${env:WINDIR}\Microsoft.NET\Framework"
    foreach ($d in $dirs) {
        foreach ($fw in $fws) {
            $p = Join-Path (Join-Path $d $fw) 'csc.exe'
            if (Test-Path -LiteralPath $p) { return $p }
        }
    }
    throw '找不到 csc.exe，请确认已安装 .NET Framework'
}

function Build-One([string]$arch, [string]$define, [string]$outName) {
    $csc = Find-Csc $arch
    $fwDir = Split-Path -Parent $csc
    $platform = '/platform:anycpu'
    if ($arch -eq 'x86') { $platform = '/platform:x86' }
    if ($arch -eq 'x64') { $platform = '/platform:x64' }

    $rsp = Join-Path $env:TEMP ('ffconv_build_' + $arch + '.rsp')
    $lines = @(
        '/nologo',
        '/target:winexe',
        '/optimize+',
        '/codepage:65001',
        $platform,
        ('/r:"' + (Join-Path $fwDir 'System.dll') + '"'),
        ('/r:"' + (Join-Path $fwDir 'System.Management.dll') + '"'),
        ('/r:"' + (Join-Path $fwDir 'System.Drawing.dll') + '"'),
        ('/r:"' + (Join-Path $fwDir 'System.Windows.Forms.dll') + '"'),
        ('/win32icon:"' + $srcIco + '"'),
        ('/resource:"' + $srcApp + '",f_app'),
        ('/resource:"' + $srcBat + '",f_bat'),
        ('/resource:"' + $srcRead + '",f_readme'),
        ('/resource:"' + $srcUnin + '",f_uninstd'),
        ('/resource:"' + $srcIco + '",f_ico'),
        ('/out:"' + (Join-Path $OutDir $outName) + '"')
    )
    if ($define) { $lines = @('/define:' + $define) + $lines }
    $lines += '"' + $srcSetup + '"'

    [IO.File]::WriteAllText($rsp, ($lines -join "`r`n"), (New-Object Text.UTF8Encoding($false)))
    Write-Host ('编译 ' + $outName + ' ...') -ForegroundColor Cyan
    & $csc "@$rsp"
    if ($LASTEXITCODE -ne 0) { throw ('csc 编译失败：' + $outName) }
    Remove-Item -LiteralPath $rsp -Force -ErrorAction SilentlyContinue
    $len = (Get-Item -LiteralPath (Join-Path $OutDir $outName)).Length
    Write-Host ('  OK  ' + $outName + '  ' + [math]::Round($len / 1kb) + ' KB') -ForegroundColor Green
}

# 用 ASCII 文件名，保证 GitHub Release / 各种 CDN 不把中文名改写掉
Build-One 'x64' '' 'FFmpegConverter-Setup-x64.exe'
Build-One 'x86' 'X86' 'FFmpegConverter-Setup-x86.exe'

Write-Host ''
Write-Host ('输出目录：' + $OutDir) -ForegroundColor Yellow
Get-ChildItem -LiteralPath $OutDir -Filter *.exe | ForEach-Object {
    $v = [System.Diagnostics.FileVersionInfo]::GetVersionInfo($_.FullName)
    Write-Host ('  ' + $_.Name + '  v' + $v.FileVersion)
}

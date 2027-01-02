<#
    FFmpeg 格式转换器（图形界面）
    FFmpeg Format Converter

    兼容：Windows 7 SP1 及以上（Win7 需 .NET 3.5/4.x，已自带）
          PowerShell 2.0 可运行；3.0 及以上体验最佳（Win7 建议装 WMF 5.1）

    音频：MP3 / AAC(M4A) / OGG / Opus / WMA / WAV 16bit / WAV 24bit / FLAC / ALAC / AIFF
    视频：MP4 / MKV / MOV / WEBM / AVI
    内置预览（最多 60 秒）、FFmpeg 引擎更新、自检 / 一键修复 / 日志报告
#>

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

# 兼容 PowerShell 2.0：$PSScriptRoot 可能为空
if (-not $PSScriptRoot) {
    try { $PSScriptRoot = Split-Path -Parent $MyInvocation.MyCommand.Definition } catch { }
}
if (-not $PSScriptRoot) { $PSScriptRoot = (Get-Location).Path }

# 让窗口按真实像素渲染（高 DPI 下文字清晰）：依次尝试新到旧的三种 API
$script:DpiMode = '未设置'
try {
    Add-Type -Namespace Win32 -Name DpiCtx -MemberDefinition '[DllImport("user32.dll")] public static extern bool SetProcessDpiAwarenessContext(IntPtr v);' -ErrorAction Stop
    if ([Win32.DpiCtx]::SetProcessDpiAwarenessContext([IntPtr](-4))) { $script:DpiMode = 'PerMonitorV2' }
    elseif ([Win32.DpiCtx]::SetProcessDpiAwarenessContext([IntPtr](-3))) { $script:DpiMode = 'PerMonitor' }
    elseif ([Win32.DpiCtx]::SetProcessDpiAwarenessContext([IntPtr](-2))) { $script:DpiMode = 'System' }
} catch { }
if ($script:DpiMode -eq '未设置') {
    try {
        Add-Type -Namespace Win32 -Name DpiSh -MemberDefinition '[DllImport("shcore.dll")] public static extern int SetProcessDpiAwareness(int v);' -ErrorAction Stop
        if ([Win32.DpiSh]::SetProcessDpiAwareness(2) -eq 0) { $script:DpiMode = 'PerMonitor(8.1)' }
        elseif ([Win32.DpiSh]::SetProcessDpiAwareness(1) -eq 0) { $script:DpiMode = 'System(8.1)' }
    } catch { }
}
if ($script:DpiMode -eq '未设置') {
    try {
        Add-Type -Namespace Win32 -Name DpiApi -MemberDefinition '[DllImport("user32.dll")] public static extern bool SetProcessDPIAware();' -ErrorAction Stop
        if ([Win32.DpiApi]::SetProcessDPIAware()) { $script:DpiMode = 'System(Vista+)' }
    } catch { }
}

[System.Windows.Forms.Application]::EnableVisualStyles()
[System.Windows.Forms.Application]::SetCompatibleTextRenderingDefault($false)

$script:ScreenInfo = [string][System.Windows.Forms.Screen]::PrimaryScreen.Bounds

$script:PSVer = $PSVersionTable.PSVersion
$script:IsOldPS = ($script:PSVer.Major -lt 3)

# ---------------------------------------------------------------- 配色 / 字体
function C([string]$hex) { return [System.Drawing.ColorTranslator]::FromHtml($hex) }

$script:C_BG      = C '#F3F5F9'
$script:C_CARD    = C '#FFFFFF'
$script:C_LINE    = C '#E4E8F0'
$script:C_TEXT    = C '#1B1F27'
$script:C_MUTED   = C '#77808F'
$script:C_FAINT   = C '#9AA3B2'
$script:C_ACCENT  = C '#3D63DD'
$script:C_ACCENT_H= C '#3355C9'
$script:C_ACCENT2 = C '#EDF1FE'
$script:C_OK      = C '#12A150'
$script:C_WARN    = C '#B26A00'
$script:C_BAD     = C '#D92D20'
$script:C_FIELD   = C '#FBFCFE'
$script:C_DISABLE = C '#F0F2F6'

$script:FontName = 'Microsoft YaHei UI'
try { $null = New-Object System.Drawing.FontFamily -ArgumentList $script:FontName }
catch { $script:FontName = 'Microsoft YaHei' }

function New-Font {
    param([double]$size = 9.5, [string]$style = 'Regular', [string]$name = '')
    if (-not $name) { $name = $script:FontName }
    # 用像素为单位，保证任何 DPI 缩放下界面尺寸一致、文字清晰
    $px = [single]([math]::Round($size * 96 / 72, 0))
    try {
        return New-Object System.Drawing.Font -ArgumentList $name, $px, ([System.Drawing.FontStyle]$style), ([System.Drawing.GraphicsUnit]::Pixel)
    }
    catch {
        return New-Object System.Drawing.Font -ArgumentList 'Microsoft Sans Serif', $px, ([System.Drawing.FontStyle]$style), ([System.Drawing.GraphicsUnit]::Pixel)
    }
}
function Pt($x, $y) { return New-Object System.Drawing.Point -ArgumentList ([int]$x), ([int]$y) }
function Sz($w, $h) { return New-Object System.Drawing.Size -ArgumentList ([int]$w), ([int]$h) }

# ---------------------------------------------------------------- 绘图小工具
function Get-RoundPath {
    param([System.Drawing.Rectangle]$rect, [int]$radius)
    $path = New-Object System.Drawing.Drawing2D.GraphicsPath
    if ($radius -le 0 -or $rect.Width -le 2 -or $rect.Height -le 2) {
        $path.AddRectangle($rect); return $path
    }
    $d = $radius * 2
    if ($d -gt $rect.Height) { $d = $rect.Height }
    if ($d -gt $rect.Width) { $d = $rect.Width }
    $path.AddArc($rect.X, $rect.Y, $d, $d, 180, 90)
    $path.AddArc(($rect.Right - $d), $rect.Y, $d, $d, 270, 90)
    $path.AddArc(($rect.Right - $d), ($rect.Bottom - $d), $d, $d, 0, 90)
    $path.AddArc($rect.X, ($rect.Bottom - $d), $d, $d, 90, 90)
    $path.CloseFigure()
    return $path
}

function Set-Rounded {
    param($ctrl, [int]$radius = 12)
    try {
        if ($ctrl.Width -le 0 -or $ctrl.Height -le 0) { return }
        $rect = New-Object System.Drawing.Rectangle 0, 0, $ctrl.Width, $ctrl.Height
        $path = Get-RoundPath $rect $radius
        $ctrl.Region = New-Object System.Drawing.Region -ArgumentList $path
        $path.Dispose()
    } catch { }
}

# 卡片：白底 + 细边 + 圆角
function New-Card {
    param($parent, $x, $y, $w, $h, [int]$radius = 12)
    $p = New-Object System.Windows.Forms.Panel
    $p.Location = Pt $x $y
    $p.Size = Sz $w $h
    $p.BackColor = $script:C_CARD
    $p.Tag = @{ r = $radius; line = $script:C_LINE }
    $p.Add_Paint({
        param($s, $e)
        try {
            $g = $e.Graphics
            $g.SmoothingMode = 'AntiAlias'
            $rect = New-Object System.Drawing.Rectangle 0, 0, ($s.Width - 1), ($s.Height - 1)
            $path = Get-RoundPath $rect ([int]$s.Tag.r)
            $pen = New-Object System.Drawing.Pen -ArgumentList $s.Tag.line, 1
            $g.DrawPath($pen, $path)
            $pen.Dispose(); $path.Dispose()
        } catch { }
    })
    $p.Add_Resize({ param($s, $e) Set-Rounded $s ([int]$s.Tag.r) })
    $parent.Controls.Add($p)
    return $p
}

function Add-CardHeader {
    param($card, [string]$index, [string]$title, [string]$hint = '')
    if ($index) {
        $chip = New-Object System.Windows.Forms.Label
        $chip.Text = $index
        $chip.TextAlign = 'MiddleCenter'
        $chip.Font = New-Font 8.5 'Bold'
        $chip.ForeColor = [System.Drawing.Color]::White
        $chip.BackColor = $script:C_ACCENT
        $chip.Location = Pt 16 12
        $chip.Size = Sz 22 22
        $chip.Tag = @{ r = 7 }
        $chip.Add_Resize({ param($s, $e) Set-Rounded $s 7 })
        $card.Controls.Add($chip)
    }
    $lb = New-Label $title 46 13 0 -size 10.5 -style Bold
    $card.Controls.Add($lb)
    if ($hint) {
        $hh = New-Label $hint 0 17 0 -size 8.5 -color '#8A93A5'
        $card.Controls.Add($hh)
        $hh.Location = Pt ($card.Width - $hh.Width - 16) 17
    }
}

function New-Label {
    param($text, $x, $y, $w = 0, [switch]$Wrap, [double]$size = 9.5, [string]$style = 'Regular', [string]$color = '')
    $l = New-Object System.Windows.Forms.Label
    $l.Text = $text
    $l.Location = Pt $x $y
    $l.Font = New-Font $size $style
    if ($color) { $l.ForeColor = C $color } else { $l.ForeColor = $script:C_TEXT }
    $l.BackColor = [System.Drawing.Color]::Transparent
    if ($Wrap) { $l.AutoSize = $false; $l.Width = $w; $l.Height = 34 }
    else { $l.AutoSize = $true }
    return $l
}

# 圆角按钮：primary（主色）/ ghost（白底描边）/ quiet（浅灰无框）
function New-Btn {
    param($parent, [string]$text, $x, $y, $w, $h, [string]$kind = 'ghost', [double]$size = 9.5, [switch]$Bold)
    $b = New-Object System.Windows.Forms.Button
    $b.Text = $text
    $b.FlatStyle = 'Flat'
    $b.FlatAppearance.BorderSize = 0
    $b.UseVisualStyleBackColor = $false
    $b.TextAlign = 'MiddleCenter'
    $b.Location = Pt $x $y
    $b.Size = Sz $w $h
    $b.Cursor = 'Hand'
    $st = 'Regular'; if ($Bold) { $st = 'Bold' }
    $b.Font = New-Font $size $st

    if ($kind -eq 'primary') {
        $bg = $script:C_ACCENT; $fg = [System.Drawing.Color]::White; $hv = $script:C_ACCENT_H
    }
    elseif ($kind -eq 'quiet') {
        $bg = $script:C_BG; $fg = $script:C_TEXT; $hv = $script:C_ACCENT2
    }
    else {
        $bg = $script:C_CARD; $fg = $script:C_TEXT; $hv = $script:C_ACCENT2
    }
    $b.BackColor = $bg
    $b.ForeColor = $fg
    $b.Tag = @{ bg = $bg; fg = $fg; hv = $hv; line = $script:C_LINE; r = 8; kind = $kind }

    $b.Add_MouseEnter({
        param($s, $e)
        try { if ($s.Enabled) { $s.BackColor = $s.Tag.hv } } catch { }
    })
    $b.Add_MouseLeave({
        param($s, $e)
        try { if ($s.Enabled) { $s.BackColor = $s.Tag.bg } } catch { }
    })
    $b.Add_EnabledChanged({
        param($s, $e)
        try {
            if ($s.Enabled) { $s.BackColor = $s.Tag.bg; $s.ForeColor = $s.Tag.fg }
            else { $s.BackColor = $script:C_DISABLE; $s.ForeColor = $script:C_FAINT }
        } catch { }
    })
    $b.Add_Paint({
        param($s, $e)
        try {
            if ($s.Tag.kind -eq 'primary') { return }
            $g = $e.Graphics
            $g.SmoothingMode = 'AntiAlias'
            $rect = New-Object System.Drawing.Rectangle 0, 0, ($s.Width - 1), ($s.Height - 1)
            $path = Get-RoundPath $rect ([int]$s.Tag.r)
            $pen = New-Object System.Drawing.Pen -ArgumentList $s.Tag.line, 1
            $g.DrawPath($pen, $path)
            $pen.Dispose(); $path.Dispose()
        } catch { }
    })
    $b.Add_Resize({ param($s, $e) Set-Rounded $s 8 })
    $parent.Controls.Add($b)
    return $b
}

# 输入框外框（圆角描边，聚焦变主色）
function New-Field {
    param($parent, $x, $y, $w, $h = 30, [int]$radius = 8)
    $p = New-Object System.Windows.Forms.Panel
    $p.Location = Pt $x $y
    $p.Size = Sz $w $h
    $p.BackColor = $script:C_CARD
    $p.Tag = @{ r = $radius; line = $script:C_LINE; accent = $script:C_ACCENT; focused = $false }
    $p.Add_Paint({
        param($s, $e)
        try {
            $g = $e.Graphics
            $g.SmoothingMode = 'AntiAlias'
            $rect = New-Object System.Drawing.Rectangle 0, 0, ($s.Width - 1), ($s.Height - 1)
            $path = Get-RoundPath $rect ([int]$s.Tag.r)
            if ($s.Tag.focused) { $col = $s.Tag.accent } else { $col = $s.Tag.line }
            $pen = New-Object System.Drawing.Pen -ArgumentList $col, 1
            $g.DrawPath($pen, $path)
            $pen.Dispose(); $path.Dispose()
        } catch { }
    })
    $p.Add_Resize({ param($s, $e) Set-Rounded $s ([int]$s.Tag.r) })
    $parent.Controls.Add($p)
    return $p
}

function Set-FieldFocus {
    param($field, [bool]$on)
    try {
        $field.Tag.focused = $on
        $field.Invalidate()
    } catch { }
}

function New-Combo {
    param($field, [int]$pad = 5)
    $c = New-Object System.Windows.Forms.ComboBox
    $c.FlatStyle = 'Flat'
    $c.DropDownStyle = 'DropDownList'
    $c.BackColor = $script:C_CARD
    $c.ForeColor = $script:C_TEXT
    $c.Font = New-Font 9.5
    $c.Location = Pt $pad 3
    $c.Size = Sz ($field.Width - $pad * 2) 24
    $c.Anchor = 'Top,Left,Right'
    $field.Controls.Add($c)
    $c.Add_Enter({ param($s, $e) Set-FieldFocus $s.Parent $true })
    $c.Add_Leave({ param($s, $e) Set-FieldFocus $s.Parent $false })
    return $c
}

function New-TextBox {
    param($field, [int]$pad = 8)
    $t = New-Object System.Windows.Forms.TextBox
    $t.BorderStyle = 'None'
    $t.BackColor = $script:C_CARD
    $t.ForeColor = $script:C_TEXT
    $t.Font = New-Font 9.5
    $t.Location = Pt $pad 6
    $t.Size = Sz ($field.Width - $pad * 2) 20
    $t.Anchor = 'Top,Left,Right'
    $field.Controls.Add($t)
    $t.Add_Enter({ param($s, $e) Set-FieldFocus $s.Parent $true })
    $t.Add_Leave({ param($s, $e) Set-FieldFocus $s.Parent $false })
    return $t
}

# 输入框占位提示（EM_SETCUEBANNER，Vista 及以上系统自带）
function Set-Cue {
    param($box, [string]$text)
    try {
        Add-Type -Namespace Win32 -Name CueApi -MemberDefinition '[DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern IntPtr SendMessage(IntPtr hWnd, int msg, IntPtr wParam, string lParam);' -ErrorAction SilentlyContinue
        [void][Win32.CueApi]::SendMessage($box.Handle, 0x1501, [IntPtr]1, $text)
    } catch { }
}

# 细进度条（自绘 C# 控件，兼容 .NET 2.0/3.5）
$script:BarCs = @'
using System;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Windows.Forms;

public class FlatBar : Control
{
    private int _v;
    private int _max = 100;
    public int TrackHeight = 6;
    public Color BarColor = Color.FromArgb(61, 99, 221);
    public Color TrackColor = Color.FromArgb(233, 237, 245);

    public FlatBar()
    {
        SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer
               | ControlStyles.UserPaint | ControlStyles.ResizeRedraw
               | ControlStyles.SupportsTransparentBackColor | ControlStyles.Opaque, false);
        SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer
               | ControlStyles.UserPaint | ControlStyles.ResizeRedraw, true);
        BackColor = Color.White;
    }

    public int Value
    {
        get { return _v; }
        set { _v = value; if (_v < 0) _v = 0; if (_v > _max) _v = _max; Invalidate(); }
    }

    public int Maximum
    {
        get { return _max; }
        set { _max = (value <= 0) ? 100 : value; Invalidate(); }
    }

    public int Minimum
    {
        get { return 0; }
        set { }
    }

    protected override void OnPaint(PaintEventArgs e)
    {
        Graphics g = e.Graphics;
        using (SolidBrush bg = new SolidBrush(BackColor)) g.FillRectangle(bg, ClientRectangle);
        g.SmoothingMode = SmoothingMode.AntiAlias;
        int h = Math.Min(TrackHeight, Height);
        if (h < 2) h = 2;
        int y = (Height - h) / 2;
        using (GraphicsPath tp = Round(new Rectangle(0, y, Width - 1, h), h / 2))
        using (SolidBrush tb = new SolidBrush(TrackColor))
            g.FillPath(tb, tp);
        if (_max <= 0) return;
        int w = (int)Math.Round((Width - 1) * (double)_v / _max);
        if (w <= 0) return;
        if (w < h) w = h;
        if (w > Width - 1) w = Width - 1;
        using (GraphicsPath bp = Round(new Rectangle(0, y, w, h), h / 2))
        using (SolidBrush bb = new SolidBrush(BarColor))
            g.FillPath(bb, bp);
    }

    private static GraphicsPath Round(Rectangle r, int rad)
    {
        GraphicsPath p = new GraphicsPath();
        if (rad <= 0) { p.AddRectangle(r); return p; }
        int d = rad * 2;
        if (d > r.Height) d = r.Height;
        p.AddArc(r.X, r.Y, d, d, 180, 90);
        p.AddArc(r.Right - d, r.Y, d, d, 270, 90);
        p.AddArc(r.Right - d, r.Bottom - d, d, d, 0, 90);
        p.AddArc(r.X, r.Bottom - d, d, d, 90, 90);
        p.CloseFigure();
        return p;
    }
}

public class AxWmpHost : AxHost
{
    public AxWmpHost() : base("{6BF52A52-394A-11d3-B153-00C04F79FAA6}") { }
    public object Media { get { return this.GetOcx(); } }
}
'@

$script:Compiled = $false
try {
    Add-Type -ReferencedAssemblies 'System.Windows.Forms', 'System.Drawing' -TypeDefinition $script:BarCs -ErrorAction Stop
    $script:Compiled = $true
}
catch {
    $script:Compiled = $false
    try {
        # 再试一次，不带 ReferencedAssemblies（部分环境默认已引用）
        Add-Type -TypeDefinition $script:BarCs -ErrorAction Stop
        $script:Compiled = $true
    } catch { $script:Compiled = $false }
}

function New-Bar {
    param($parent, $x, $y, $w, $h = 10)
    if ($script:Compiled) {
        $b = New-Object FlatBar
        $b.Location = Pt $x $y
        $b.Size = Sz $w $h
        $b.BackColor = $script:C_CARD
        $b.BarColor = $script:C_ACCENT
        $b.TrackColor = $script:C_LINE
        $parent.Controls.Add($b)
        return $b
    }
    # 兜底：系统进度条
    $p = New-Object System.Windows.Forms.ProgressBar
    $p.Location = Pt $x $y
    $p.Size = Sz $w $h
    $p.Minimum = 0; $p.Maximum = 100
    $parent.Controls.Add($p)
    return $p
}

# ---------------------------------------------------------------- 状态
$script:Cancel     = $false
$script:Busy       = $false
$script:UpdatingUI = $false
$script:ffmpeg     = $null
$script:WmpOk      = $false
$script:Wmp        = $null
$script:PreviewPath = ''
$script:PreviewLimited = $false
$script:PreviewLimit   = 60
$script:PlayRetry     = 0
$script:AppDir     = $PSScriptRoot
$script:AppVersion = '2.6'
$script:Cfg        = $null
$script:HwEnc      = ''      # 探测到的硬件编码器（''=没有/关闭）
$script:HwTested   = $false
$script:DurCache   = @{}
$script:RealExit   = $false
$script:DlCancel   = $false
$script:LastDiag   = @()

# ---------------------------------------------------------------- 格式表
$script:Formats = New-Object System.Collections.Specialized.OrderedDictionary
$script:Formats.Add('MP3 (.mp3)',            @{ kind = 'audio'; ext = 'mp3';  codec = 'libmp3lame'; lossy = $true  })
$script:Formats.Add('AAC / M4A (.m4a)',      @{ kind = 'audio'; ext = 'm4a';  codec = 'aac';        lossy = $true  })
$script:Formats.Add('OGG Vorbis (.ogg)',     @{ kind = 'audio'; ext = 'ogg';  codec = 'libvorbis';  lossy = $true  })
$script:Formats.Add('Opus (.opus)',          @{ kind = 'audio'; ext = 'opus'; codec = 'libopus';    lossy = $true  })
$script:Formats.Add('WMA (.wma)',            @{ kind = 'audio'; ext = 'wma';  codec = 'wmav2';      lossy = $true  })
$script:Formats.Add('WAV 16bit 无损 (.wav)', @{ kind = 'audio'; ext = 'wav';  codec = 'pcm_s16le';  lossy = $false })
$script:Formats.Add('WAV 24bit 无损 (.wav)', @{ kind = 'audio'; ext = 'wav';  codec = 'pcm_s24le';  lossy = $false })
$script:Formats.Add('FLAC 无损 (.flac)',     @{ kind = 'audio'; ext = 'flac'; codec = 'flac';       lossy = $false })
$script:Formats.Add('ALAC 无损 (.m4a)',      @{ kind = 'audio'; ext = 'm4a';  codec = 'alac';       lossy = $false })
$script:Formats.Add('AIFF 无损 (.aiff)',     @{ kind = 'audio'; ext = 'aiff'; codec = 'pcm_s16be';  lossy = $false })
$script:Formats.Add('MP4 视频 (.mp4)',       @{ kind = 'video'; ext = 'mp4';  vcodec = 'libx264';    acodec = 'aac';        abitrate = '192k' })
$script:Formats.Add('MKV 视频 (.mkv)',       @{ kind = 'video'; ext = 'mkv';  vcodec = 'libx264';    acodec = 'aac';        abitrate = '192k' })
$script:Formats.Add('MOV 视频 (.mov)',       @{ kind = 'video'; ext = 'mov';  vcodec = 'libx264';    acodec = 'aac';        abitrate = '192k' })
$script:Formats.Add('WEBM 视频 (.webm)',     @{ kind = 'video'; ext = 'webm'; vcodec = 'libvpx-vp9'; acodec = 'libopus';    abitrate = '160k' })
$script:Formats.Add('AVI 视频 (.avi)',       @{ kind = 'video'; ext = 'avi';  vcodec = 'mpeg4';      acodec = 'libmp3lame'; abitrate = '192k' })

$script:VideoQuality = @{
    '高质量' = @{ 'libx264' = 20; 'libvpx-vp9' = 28; 'mpeg4' = 3 }
    '标准'   = @{ 'libx264' = 23; 'libvpx-vp9' = 34; 'mpeg4' = 5 }
    '小体积' = @{ 'libx264' = 28; 'libvpx-vp9' = 40; 'mpeg4' = 8 }
}
$script:Resolutions = @('保持原样','2160p','1440p','1080p','720p','480p','360p')
$script:SampleRates = @('保持原样','8000','11025','16000','22050','32000','44100','48000','96000')
$script:MediaExt = @('.mp3','.wav','.flac','.m4a','.aac','.ogg','.oga','.opus','.wma',
                     '.aif','.aiff','.ape','.wv','.mka','.mp4','.mkv','.mov','.avi',
                     '.flv','.webm','.m4v','.ts','.3gp','.wmv','.mpg','.mpeg','.rmvb')

# ---------------------------------------------------------------- 找 ffmpeg
$script:FFCache = @{}

function Test-FFmpegExe([string]$Path) {
    if (-not $Path) { return $false }
    if ($script:FFCache.ContainsKey($Path)) { return $script:FFCache[$Path] }
    $ok = $false
    try {
        if (Test-Path -LiteralPath $Path -PathType Leaf) {
            $it = Get-Item -LiteralPath $Path -ErrorAction Stop
            if ($it.Length -gt 1000000) {
                $v = & $Path -hide_banner -version 2>&1 | Select-Object -First 1
                if ($v -and ([string]$v) -match 'ffmpeg version') { $ok = $true }
            }
        }
    } catch { $ok = $false }
    $script:FFCache[$Path] = $ok
    return $ok
}

function Get-FFmpegCandidates {
    $list = New-Object System.Collections.Generic.List[string]
    $list.Add((Join-Path $script:AppDir 'bin\ffmpeg.exe'))
    $list.Add((Join-Path $script:AppDir 'ffmpeg.exe'))
    $list.Add((Join-Path $env:LOCALAPPDATA 'FFmpeg转换器\bin\ffmpeg.exe'))
    $list.Add('C:\ffmpeg\bin\ffmpeg.exe')

    foreach ($dir in ($env:PATH -split ';')) {
        $d = $dir.Trim().Trim('"')
        if ($d) { $list.Add($d.TrimEnd('\') + '\ffmpeg.exe') }
    }

    foreach ($e in @(
        (Join-Path $env:LOCALAPPDATA 'Microsoft\WinGet\Links\ffmpeg.exe'),
        (Join-Path $env:USERPROFILE 'scoop\shims\ffmpeg.exe'),
        'C:\ProgramData\chocolatey\bin\ffmpeg.exe',
        (Join-Path $env:LOCALAPPDATA 'Programs\ffmpeg\bin\ffmpeg.exe')
    )) { $list.Add($e) }

    foreach ($pat in @('C:\ffmpeg*', 'C:\Program Files\ffmpeg*', 'C:\Program Files (x86)\ffmpeg*')) {
        try {
            Get-ChildItem -Path $pat -ErrorAction SilentlyContinue |
                Where-Object { $_.PSIsContainer } |
                ForEach-Object { $list.Add((Join-Path $_.FullName 'bin\ffmpeg.exe')) }
        } catch { }
    }

    try {
        Get-ChildItem (Join-Path $env:LOCALAPPDATA 'CapCut\Apps') -ErrorAction SilentlyContinue |
            Where-Object { $_.PSIsContainer } |
            ForEach-Object { $list.Add((Join-Path $_.FullName 'ffmpeg.exe')) }
    } catch { }

    $cmd = Get-Command 'ffmpeg.exe' -ErrorAction SilentlyContinue
    if ($cmd) { $list.Add($cmd.Source) }

    $seen = @{}
    $out = New-Object System.Collections.Generic.List[string]
    foreach ($p in $list) {
        if (-not $p) { continue }
        $k = $p.ToLower()
        if (-not $seen.ContainsKey($k)) { $seen[$k] = 1; $out.Add($p) }
    }
    return $out
}

function Find-FFmpeg {
    foreach ($p in (Get-FFmpegCandidates)) {
        if (Test-FFmpegExe $p) { return $p }
    }
    return $null
}

function Get-FFmpegEncoderSet([string]$exe) {
    $set = @{}
    if (-not $exe) { return $set }
    try {
        $out = & $exe -hide_banner -encoders 2>&1
        foreach ($line in $out) {
            foreach ($codec in @('libx264', 'libmp3lame', 'libvorbis', 'libopus', 'libvpx-vp9', 'aac', 'flac', 'alac')) {
                if ($line -match ('\b' + [regex]::Escape($codec) + '\b')) { $set[$codec] = $true }
            }
        }
    } catch { }
    return $set
}

# ---------------------------------------------------------------- 参数拼装
function Build-ArgString {
    param(
        [string]$InFile, [string]$OutFile, [string]$FmtKey,
        [string]$Quality, [string]$RateOrRes, [string]$Channels,
        [bool]$Overwrite, [bool]$Meta,
        [int]$Threads = 0, [string]$HwEnc = ''
    )
    $f = $script:Formats[$FmtKey]
    $a = New-Object System.Collections.Generic.List[string]
    $a.Add('-hide_banner')
    $a.Add('-nostdin')
    # 只报错、不刷每帧统计：少生成上万行 stderr，PowerShell 侧也就少解析
    $a.Add('-loglevel'); $a.Add('error')
    $a.Add('-nostats')
    # 进度改走 stdout（默认每秒 0.5 次），比解析 stderr 的 time= 便宜得多
    $a.Add('-progress'); $a.Add('pipe:1')
    if ($Threads -gt 0) { $a.Add('-filter_threads'); $a.Add('1') }
    if ($Overwrite) { $a.Add('-y') } else { $a.Add('-n') }
    $a.Add('-i'); $a.Add('"' + $InFile + '"')

    if ($f.kind -eq 'video') {
        $a.Add('-map'); $a.Add('0:v:0')
        $a.Add('-map'); $a.Add('0:a:0?')
        $a.Add('-sn'); $a.Add('-dn')

        $q = 23
        if ($script:VideoQuality.ContainsKey($Quality)) { $q = $script:VideoQuality[$Quality][$f.vcodec] }

        $vEnc = $f.vcodec
        if ($HwEnc -and $f.vcodec -eq 'libx264') { $vEnc = $HwEnc }

        switch ($vEnc) {
            'libx264' {
                $a.Add('-c:v'); $a.Add('libx264')
                $a.Add('-preset'); $a.Add('veryfast')
                $a.Add('-crf'); $a.Add([string]$q)
                $a.Add('-pix_fmt'); $a.Add('yuv420p')
            }
            'h264_qsv' {
                $a.Add('-c:v'); $a.Add('h264_qsv')
                $a.Add('-preset'); $a.Add('veryfast')
                $a.Add('-global_quality'); $a.Add([string]$q)
                $a.Add('-look_ahead'); $a.Add('0')
                $a.Add('-pix_fmt'); $a.Add('nv12')
            }
            'h264_nvenc' {
                $a.Add('-c:v'); $a.Add('h264_nvenc')
                $a.Add('-preset'); $a.Add('p4')
                $a.Add('-rc'); $a.Add('vbr')
                $a.Add('-cq'); $a.Add([string]$q)
                $a.Add('-b:v'); $a.Add('0')
                $a.Add('-pix_fmt'); $a.Add('yuv420p')
            }
            'h264_amf' {
                $a.Add('-c:v'); $a.Add('h264_amf')
                $a.Add('-quality'); $a.Add('speed')
                $a.Add('-rc'); $a.Add('cqp')
                $a.Add('-qp_i'); $a.Add([string]$q)
                $a.Add('-qp_p'); $a.Add([string]$q)
                $a.Add('-pix_fmt'); $a.Add('yuv420p')
            }
            'libvpx-vp9' {
                $a.Add('-c:v'); $a.Add('libvpx-vp9')
                $a.Add('-crf'); $a.Add([string]$q)
                $a.Add('-b:v'); $a.Add('0')
                $a.Add('-row-mt'); $a.Add('1')
                $a.Add('-cpu-used'); $a.Add('3')
                $a.Add('-pix_fmt'); $a.Add('yuv420p')
            }
            'mpeg4' {
                $a.Add('-c:v'); $a.Add('mpeg4')
                $a.Add('-qscale:v'); $a.Add([string]$q)
                $a.Add('-pix_fmt'); $a.Add('yuv420p')
            }
        }
        if ($Threads -gt 0) { $a.Add('-threads'); $a.Add([string]$Threads) }

        if ($RateOrRes -match '^(\d+)p$') { $a.Add('-vf'); $a.Add('scale=-2:' + $Matches[1]) }

        $a.Add('-c:a'); $a.Add($f.acodec)
        $a.Add('-b:a'); $a.Add($f.abitrate)
        if     ($Channels -eq '单声道 (mono)')   { $a.Add('-ac'); $a.Add('1') }
        elseif ($Channels -eq '立体声 (stereo)') { $a.Add('-ac'); $a.Add('2') }
        if ($f.ext -eq 'mp4' -or $f.ext -eq 'mov') { $a.Add('-movflags'); $a.Add('+faststart') }
        if ($Meta) { $a.Add('-map_metadata'); $a.Add('0') }
    }
    else {
        $a.Add('-vn'); $a.Add('-sn'); $a.Add('-dn')
        $a.Add('-c:a'); $a.Add($f.codec)

        if ($f.lossy) {
            if ($Quality -match '(\d+)\s*kbps') { $a.Add('-b:a'); $a.Add($Matches[1] + 'k') }
            if ($f.codec -eq 'aac') { $a.Add('-aac_coder'); $a.Add('twoloop') }
        }
        else {
            if ($f.codec -eq 'flac') {
                $a.Add('-compression_level')
                if ($Quality -eq '最高压缩') { $a.Add('12') } else { $a.Add('5') }
            }
        }

        if ($RateOrRes -match '^(\d+)$') { $a.Add('-ar'); $a.Add($Matches[1]) }
        if     ($Channels -eq '单声道 (mono)')   { $a.Add('-ac'); $a.Add('1') }
        elseif ($Channels -eq '立体声 (stereo)') { $a.Add('-ac'); $a.Add('2') }

        if ($Meta) { $a.Add('-map_metadata'); $a.Add('0') }
        if ($Meta -and $f.ext -eq 'mp3') { $a.Add('-id3v2_version'); $a.Add('3') }
        if ($f.ext -eq 'm4a') { $a.Add('-movflags'); $a.Add('+faststart') }
        if ($Threads -gt 0) { $a.Add('-threads'); $a.Add([string]$Threads) }
    }

    $a.Add('"' + $OutFile + '"')
    return ($a -join ' ')
}

# ---------------------------------------------------------------- 轻量化：线程 / 显卡 / 时长
# 线程配额：0 = 让 ffmpeg 自己决定（跑满所有核心）
function Get-ThreadQuota {
    $mode = [string]$script:Cfg.Threads
    switch ($mode) {
        'all' { return 0 }
        '1'   { return 1 }
        '2'   { return 2 }
        '4'   { return 4 }
    }
    if (-not $script:Cfg.LowPower) { return 0 }
    $cores = [Environment]::ProcessorCount
    $h = [int][math]::Floor($cores / 2)
    if ($cores -gt 2 -and $h -lt 2) { $h = 2 }
    if ($h -lt 1) { $h = 1 }
    return $h
}

# 真跑一次 0.2 秒空编码：有的 ffmpeg 构建会把 nvenc/qsv 列出来，但这台机器上根本跑不动
function Test-HwEncoder([string]$name) {
    try {
        $psi = New-Object System.Diagnostics.ProcessStartInfo
        $psi.FileName = $script:ffmpeg
        $psi.Arguments = '-hide_banner -loglevel error -f lavfi -i nullsrc=s=160x120:d=0.2 -c:v ' + $name + ' -f null -'
        $psi.UseShellExecute = $false
        $psi.CreateNoWindow = $true
        $psi.RedirectStandardError = $true
        $psi.RedirectStandardOutput = $true
        $p = [System.Diagnostics.Process]::Start($psi)
        $ok = $p.WaitForExit(8000)
        if (-not $ok) { try { $p.Kill() } catch { }; return $false }
        return ($p.ExitCode -eq 0)
    } catch { return $false }
}

function Detect-HwEncoder {
    if ($script:HwTested) { return $script:HwEnc }
    $script:HwTested = $true
    $script:HwEnc = ''
    if (-not $script:Cfg.HwAccel) { return '' }
    if (-not $script:ffmpeg) { return '' }
    foreach ($enc in @('h264_qsv', 'h264_nvenc', 'h264_amf')) {
        if (Test-HwEncoder $enc) { $script:HwEnc = $enc; break }
    }
    return $script:HwEnc
}

# 取媒体时长（秒），进度百分比要用；同一个文件只探测一次
function Get-DurationSec([string]$path) {
    if ($script:DurCache.ContainsKey($path)) { return $script:DurCache[$path] }
    $sec = 0.0
    try {
        $psi = New-Object System.Diagnostics.ProcessStartInfo
        $psi.FileName = $script:ffmpeg
        $psi.Arguments = '-hide_banner -i "' + $path + '"'
        $psi.UseShellExecute = $false
        $psi.CreateNoWindow = $true
        $psi.RedirectStandardError = $true
        $psi.RedirectStandardOutput = $true
        try { $psi.StandardErrorEncoding = [System.Text.Encoding]::UTF8 } catch { }
        $p = [System.Diagnostics.Process]::Start($psi)
        $txt = $p.StandardError.ReadToEnd()
        [void]$p.WaitForExit(6000)
        $m = [regex]'Duration:\s*(\d+):(\d+):(\d+(?:\.\d+)?)'.Match($txt)
        if ($m.Success) {
            $sec = [double]$m.Groups[1].Value * 3600 + [double]$m.Groups[2].Value * 60 + [double]$m.Groups[3].Value
        }
    } catch { }
    $script:DurCache[$path] = $sec
    return $sec
}

# 跑一次 ffmpeg：进度走 stdout（-progress），UI 每 200ms 才泵一次消息
function Invoke-FFmpegConvert {
    param([string]$argStr, [double]$dur, [bool]$belowNormal)

    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $script:ffmpeg
    $psi.Arguments = $argStr
    $psi.UseShellExecute = $false
    $psi.RedirectStandardError = $true
    $psi.RedirectStandardOutput = $true
    $psi.CreateNoWindow = $true
    $psi.WorkingDirectory = Split-Path -Parent $script:ffmpeg
    try { $psi.StandardErrorEncoding = [System.Text.Encoding]::UTF8 } catch { }

    $proc = [System.Diagnostics.Process]::Start($psi)
    if ($belowNormal) {
        try { $proc.PriorityClass = [System.Diagnostics.ProcessPriorityClass]::BelowNormal } catch { }
    }

    $outR = $proc.StandardOutput
    $thr = [Diagnostics.Stopwatch]::StartNew()
    $pct = -1
    $rxP = [regex]'^out_time_(?:us|ms)=(\d+)'

    while (-not $proc.HasExited) {
        if ($script:Cancel) { try { $proc.Kill() } catch { }; break }
        $line = $null
        try { $line = $outR.ReadLine() } catch { $line = $null }
        if ($null -ne $line) {
            $m = $rxP.Match($line)
            if ($m.Success -and $dur -gt 0) {
                $cur = [double]$m.Groups[1].Value / 1000000.0
                $np = [int][math]::Min(99, [math]::Max(0, ($cur / $dur) * 100))
                if ($np -ne $pct) { $pct = $np; try { $pb.Value = $np } catch { } }
            }
        }
        else { Start-Sleep -Milliseconds 20 }
        if ($thr.ElapsedMilliseconds -ge 200) {
            $thr.Reset(); $thr.Start()
            [System.Windows.Forms.Application]::DoEvents()
        }
    }

    [void]$proc.WaitForExit()
    $errText = ''
    try { $errText = $proc.StandardError.ReadToEnd() } catch { }
    $code = -99
    try { $code = $proc.ExitCode } catch { }
    return @{ Code = $code; Err = $errText }
}

# ---------------------------------------------------------------- 联网
function Get-WebText([string]$url, [int]$timeout = 20000) {
    try {
        $req = [System.Net.HttpWebRequest]::Create($url)
        $req.UserAgent = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64)'
        $req.Timeout = $timeout
        $req.AllowAutoRedirect = $true
        $resp = $req.GetResponse()
        $sr = New-Object System.IO.StreamReader -ArgumentList $resp.GetResponseStream()
        $txt = $sr.ReadToEnd()
        $sr.Close(); $resp.Close()
        return $txt
    } catch {
        if ($PSVersionTable.PSVersion.Major -ge 3) {
            $page = Invoke-WebRequest -Uri $url -UseBasicParsing -TimeoutSec ([int]($timeout / 1000))
            return [string]$page.Content
        }
        throw
    }
}

function Get-FFmpegVerLine([string]$exe) {
    if (-not $exe) { return '（未找到 ffmpeg）' }
    try {
        $v = & $exe -hide_banner -version 2>&1 | Select-Object -First 1
        if ($v) { return ([string]$v).Trim() }
    } catch { }
    return '（无法读取版本）'
}

function Get-FFmpegVerShort([string]$exe) {
    if (-not $exe) { return '（未找到 ffmpeg）' }
    $line = Get-FFmpegVerLine $exe
    $dm = [regex]::Match($line, 'ffmpeg version (\d{4}-\d{2}-\d{2})')
    if ($dm.Success) {
        $s = $dm.Groups[1].Value
        if ($line -match 'full[_-]?build') { $s = $s + ' · full build' }
        return $s
    }
    $tmp = ($line -replace '^ffmpeg version ', '')
    if ($tmp.Length -gt 30) { $tmp = $tmp.Substring(0, 30) + '…' }
    return $tmp
}

function Get-FFmpegTargetPath {
    $tries = @(
        (Join-Path $script:AppDir 'bin'),
        (Join-Path $env:LOCALAPPDATA 'FFmpeg转换器\bin')
    )
    foreach ($d in $tries) {
        try {
            if (-not (Test-Path -LiteralPath $d)) { New-Item -ItemType Directory -Path $d -Force | Out-Null }
            $probe = Join-Path $d ('w' + [guid]::NewGuid().ToString('N').Substring(0, 4) + '.tmp')
            [IO.File]::WriteAllText($probe, 'x')
            Remove-Item -LiteralPath $probe -Force -ErrorAction Stop
            return (Join-Path $d 'ffmpeg.exe')
        } catch { }
    }
    return $null
}

function Invoke-StreamDownload([string]$url, [string]$dest, $bar, $statusLabel) {
    $req = [System.Net.HttpWebRequest]::Create($url)
    $req.UserAgent = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64)'
    $req.Timeout = 30000
    $req.ReadWriteTimeout = 60000
    $req.AllowAutoRedirect = $true
    $resp = $req.GetResponse()
    $total = $resp.ContentLength
    $rs = $resp.GetResponseStream()
    $fs = [IO.File]::Create($dest)
    $buf = New-Object byte[] 262144
    $got = 0
    try {
        while ($true) {
            $n = $rs.Read($buf, 0, $buf.Length)
            if ($n -le 0) { break }
            $fs.Write($buf, 0, $n)
            $got += $n
            if ($total -gt 0) {
                $bar.Value = [int]([math]::Min(100, $got * 100 / $total))
                $statusLabel.Text = ('{0:N1} / {1:N1} MB' -f ($got / 1MB), ($total / 1MB))
            }
            else {
                $statusLabel.Text = ('{0:N1} MB' -f ($got / 1MB))
            }
            [System.Windows.Forms.Application]::DoEvents()
            if ($script:DlCancel) { throw '已取消' }
        }
    } finally {
        $fs.Close(); $rs.Close(); $resp.Close()
    }
    if ($got -lt 100000) { throw '下载内容为空或过小' }
}

function Invoke-CurlDownload([string]$url, [string]$dest, $bar, $statusLabel) {
    $curl = Join-Path $env:SystemRoot 'System32\curl.exe'
    if (-not (Test-Path -LiteralPath $curl)) { throw '系统没有 curl，无法用备用方式下载' }
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $curl
    $psi.Arguments = '-L --fail --retry 2 --connect-timeout 20 -o "' + $dest + '" --progress-bar "' + $url + '"'
    $psi.UseShellExecute = $false
    $psi.CreateNoWindow = $true
    $psi.RedirectStandardError = $true
    $p = [System.Diagnostics.Process]::Start($psi)
    $err = $p.StandardError
    $sb = New-Object System.Text.StringBuilder
    while (-not $p.HasExited) {
        while ($err.Peek() -ge 0) { [void]$sb.Append([char]$err.Read()) }
        $txt = $sb.ToString()
        if ($txt -match '([0-9.]+)%') {
            $bar.Value = [int][math]::Min(100, [double]$Matches[1])
            $statusLabel.Text = $Matches[1] + '%'
        }
        if ($script:DlCancel) { try { $p.Kill() } catch { }; throw '已取消' }
        [System.Windows.Forms.Application]::DoEvents()
        Start-Sleep -Milliseconds 120
    }
    $p.WaitForExit()
    if ($p.ExitCode -ne 0) { throw ('curl 下载失败，返回码 ' + $p.ExitCode) }
    if (-not (Test-Path -LiteralPath $dest) -or (Get-Item -LiteralPath $dest).Length -lt 100000) { throw '下载内容为空或过小' }
}

function Invoke-DownloadSmart([string]$url, [string]$dest, $bar, $statusLabel) {
    try {
        Invoke-StreamDownload $url $dest $bar $statusLabel
    }
    catch {
        $m = $_.Exception.Message
        if ($m -like '*已取消*') { throw }
        if ($m -like '*403*' -or $m -like '*Forbidden*' -or $m -like '*超时*' -or $m -like '*timed out*') {
            $statusLabel.Text = '切换下载通道…'
            [System.Windows.Forms.Application]::DoEvents()
            Invoke-CurlDownload $url $dest $bar $statusLabel
        }
        else { throw }
    }
}

# 从 zip 里取 ffmpeg.exe：优先 .NET 4.5 的 ZipFile，老系统退回 Shell.Application
function Expand-FFmpegFromArchive([string]$archive, [string]$targetExe) {
    $tmp = $targetExe + '.new'
    $done = $false

    try {
        Add-Type -AssemblyName System.IO.Compression.FileSystem -ErrorAction Stop
        $zip = [System.IO.Compression.ZipFile]::OpenRead($archive)
        try {
            $entry = $zip.Entries | Where-Object { $_.FullName -match '(^|/)bin/ffmpeg\.exe$' } | Select-Object -First 1
            if (-not $entry) {
                $entry = $zip.Entries | Where-Object { $_.FullName -match 'ffmpeg-win-x86_64.*\.exe$' } | Select-Object -First 1
            }
            if (-not $entry) { throw '压缩包里没找到 ffmpeg.exe' }
            [System.IO.Compression.ZipFileExtensions]::ExtractToFile($entry, $tmp, $true)
            $done = $true
        } finally { $zip.Dispose() }
    }
    catch {
        $done = $false
    }

    if (-not $done) {
        # 兼容 win7 / .NET 3.5：用资源管理器解压
        $tmpdir = Join-Path $env:TEMP ('ffx_' + [guid]::NewGuid().ToString('N').Substring(0, 6))
        New-Item -ItemType Directory -Path $tmpdir -Force | Out-Null
        try {
            $shell = New-Object -ComObject Shell.Application
            $ns = $shell.NameSpace($tmpdir)
            $ns.CopyHere($archive, 0x14)
            $found = Get-ChildItem -LiteralPath $tmpdir -Recurse -ErrorAction SilentlyContinue |
                     Where-Object { -not $_.PSIsContainer -and $_.Name -ieq 'ffmpeg.exe' } |
                     Select-Object -First 1
            if (-not $found) { throw '压缩包里没找到 ffmpeg.exe' }
            Copy-Item -LiteralPath $found.FullName -Destination $tmp -Force
            $done = $true
        }
        finally {
            Remove-Item -LiteralPath $tmpdir -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    if (-not $done) { throw '解压失败' }
    if ((Get-Item -LiteralPath $tmp).Length -lt 5000000) { throw '解出来的文件太小，可能不是 ffmpeg' }
    Move-Item -LiteralPath $tmp -Destination $targetExe -Force
}

# ---------------------------------------------------------------- 引擎更新窗口
function Show-FFmpegUpdate {
    $dlg = New-Object System.Windows.Forms.Form
    $dlg.AutoScaleMode = 'None'
    $dlg.Text = 'FFmpeg 引擎'
    $dlg.ClientSize = Sz 660 392
    $dlg.StartPosition = 'CenterParent'
    $dlg.FormBorderStyle = 'FixedDialog'
    $dlg.MaximizeBox = $false
    $dlg.MinimizeBox = $false
    $dlg.Font = New-Font 9.5
    $dlg.BackColor = $script:C_BG

    $t1 = New-Label '更新转换引擎' 24 18 0 -size 14 -style Bold
    $dlg.Controls.Add($t1)
    $s1 = New-Label '下载最新的 ffmpeg 并装到程序目录，之后所有转换立即使用新版本' 26 46 0 -size 8.5 -color '#77808F'
    $dlg.Controls.Add($s1)

    $cardCur = New-Card $dlg 24 74 612 64
    $lCurVer = New-Label ('当前版本　' + (Get-FFmpegVerShort $script:ffmpeg)) 16 12 580 -size 9 -color '#1B1F27'
    $cardCur.Controls.Add($lCurVer)
    $curPath = '未找到'
    if ($script:ffmpeg) { $curPath = $script:ffmpeg }
    $lCurPath = New-Label ('文件位置　' + $curPath) 16 34 580 -size 8.5 -color '#8A93A5'
    $cardCur.Controls.Add($lCurPath)

    $cardSrc = New-Card $dlg 24 150 612 128
    Add-CardHeader $cardSrc '' '下载来源' '国内镜像最快'
    $rb1 = New-Object System.Windows.Forms.RadioButton
    $rb1.Text = '  国内镜像 · 清华 PyPI（约 40 MB，通常几秒下完）'
    $rb1.Location = Pt 16 38
    $rb1.Size = Sz 580 22
    $rb1.Font = New-Font 9.5
    $rb1.Checked = $true
    $cardSrc.Controls.Add($rb1)

    $rb2 = New-Object System.Windows.Forms.RadioButton
    $rb2.Text = '  官方 gyan.dev · essentials（约 100 MB，国内可能很慢）'
    $rb2.Location = Pt 16 66
    $rb2.Size = Sz 580 22
    $rb2.Font = New-Font 9.5
    $cardSrc.Controls.Add($rb2)

    $rb3 = New-Object System.Windows.Forms.RadioButton
    $rb3.Text = '  GitHub BtbN · master 最新构建（功能最全，可能连不上）'
    $rb3.Location = Pt 16 94
    $rb3.Size = Sz 580 22
    $rb3.Font = New-Font 9.5
    $cardSrc.Controls.Add($rb3)

    $pbU = New-Bar $dlg 24 292 420 10
    $lU = New-Label '就绪' 456 288 180 -size 8.5 -color '#77808F'
    $dlg.Controls.Add($lU)

    $btnGo = New-Btn $dlg '开始更新' 24 324 132 40 -kind primary -Bold
    $btnStop = New-Btn $dlg '取消下载' 168 324 108 40 -kind ghost
    $btnStop.Enabled = $false
    $btnClose = New-Btn $dlg '关闭' 524 324 112 40 -kind ghost

    $btnStop.Add_Click({ $script:DlCancel = $true })
    $btnClose.Add_Click({ $script:DlCancel = $true; $dlg.Close() })

    $btnGo.Add_Click({
        $script:DlCancel = $false
        $target = Get-FFmpegTargetPath
        if (-not $target) {
            [void][System.Windows.Forms.MessageBox]::Show('没有可写目录，无法保存 ffmpeg。', '错误')
            return
        }
        $btnGo.Enabled = $false
        $btnStop.Enabled = $true
        $pbU.Value = 0
        $tmpdir = Join-Path $env:TEMP ('ffupd_' + [guid]::NewGuid().ToString('N').Substring(0, 6))
        New-Item -ItemType Directory -Path $tmpdir -Force | Out-Null
        $archive = Join-Path $tmpdir 'dl.bin'
        try {
            $url = ''
            if ($rb1.Checked) {
                $lU.Text = '查询镜像最新版…'
                [System.Windows.Forms.Application]::DoEvents()
                $html = Get-WebText 'https://pypi.tuna.tsinghua.edu.cn/simple/imageio-ffmpeg/' 25000
                $ms = [regex]::Matches([string]$html, 'href="([^"]*imageio_ffmpeg-([0-9.]+)-py3-none-win_amd64\.whl[^"]*)"')
                if ($ms.Count -eq 0) { throw '镜像里没找到 Windows 版本' }
                $best = $ms | Sort-Object { [version]$_.Groups[2].Value } | Select-Object -Last 1
                $rel = ($best.Groups[1].Value -replace '#.*$', '')
                $url = (New-Object Uri -ArgumentList ([Uri]'https://pypi.tuna.tsinghua.edu.cn/simple/imageio-ffmpeg/'), $rel).AbsoluteUri
            }
            elseif ($rb2.Checked) {
                $url = 'https://www.gyan.dev/ffmpeg/builds/ffmpeg-release-essentials.zip'
            }
            else {
                $url = 'https://github.com/BtbN/FFmpeg-Builds/releases/latest/download/ffmpeg-master-latest-win64-gpl.zip'
            }
            Update-Log ('开始下载 ffmpeg：' + $url)
            $lU.Text = '连接中…'
            [System.Windows.Forms.Application]::DoEvents()
            Invoke-DownloadSmart $url $archive $pbU $lU
            $lU.Text = '下载完成，解压中…'
            [System.Windows.Forms.Application]::DoEvents()
            Expand-FFmpegFromArchive $archive $target
            $script:ffmpeg = $target
            $ver = Get-FFmpegVerLine $script:ffmpeg
            $lCurVer.Text = '当前版本　' + $ver
            $lCurPath.Text = '文件位置　' + $script:ffmpeg
            $lblVer.Text = '● FFmpeg 已就绪'
            $pbU.Value = 100
            $lU.Text = '更新完成'
            Update-Log ('✔ FFmpeg 已更新：' + $script:ffmpeg)
            Update-Log ('   版本：' + $ver)
            [void][System.Windows.Forms.MessageBox]::Show("更新完成。`n`n" + $ver, '完成')
        }
        catch {
            $lU.Text = '失败'
            Update-Log ('✘ FFmpeg 更新失败：' + $_.Exception.Message)
            [void][System.Windows.Forms.MessageBox]::Show(("更新失败：`n" + $_.Exception.Message + "`n`n可以换个下载来源再试。"), '失败')
        }
        finally {
            Remove-Item -LiteralPath $tmpdir -Recurse -Force -ErrorAction SilentlyContinue
            $btnGo.Enabled = $true
            $btnStop.Enabled = $false
        }
    })

    [void]$dlg.ShowDialog($form)
}

# ---------------------------------------------------------------- 自检 / 修复
function Get-LogDir {
    $d = Join-Path $env:LOCALAPPDATA 'FFmpeg转换器\logs'
    if (-not (Test-Path -LiteralPath $d)) { New-Item -ItemType Directory -Path $d -Force | Out-Null }
    return $d
}

function Add-DiagItem {
    param($list, [string]$name, [string]$status, [string]$detail)
    $o = New-Object PSObject -Property @{ Name = $name; Status = $status; Detail = $detail }
    $list.Add($o)
}

function Get-OSCaption {
    try {
        $k = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion'
        $p = Get-ItemProperty -Path $k -ErrorAction Stop
        $name = [string]$p.ProductName
        if (-not $name) { $name = [string]$p.EditionID }
        $v = [Environment]::OSVersion.Version
        return ($name + ' · ' + $v.ToString() + ' · ' + $env:PROCESSOR_ARCHITECTURE)
    } catch {
        return ([Environment]::OSVersion.VersionString + ' · ' + $env:PROCESSOR_ARCHITECTURE)
    }
}

function Invoke-Diagnostics {
    $r = New-Object System.Collections.Generic.List[object]

    Add-DiagItem $r '操作系统' 'OK' (Get-OSCaption)

    $psv = $PSVersionTable.PSVersion
    if ($psv.Major -ge 5) { Add-DiagItem $r 'PowerShell' 'OK' ('版本 ' + $psv.ToString()) }
    elseif ($psv.Major -ge 3) { Add-DiagItem $r 'PowerShell' 'OK' ('版本 ' + $psv.ToString() + '（可用；建议升级到 5.1）') }
    else { Add-DiagItem $r 'PowerShell' 'WARN' ('版本 ' + $psv.ToString() + '（老系统自带版本，功能可用；装 WMF 5.1 体验更好）') }

    if (Test-Path -LiteralPath $script:AppDir) {
        $writable = $false
        try {
            $probe = Join-Path $script:AppDir ('.w' + [guid]::NewGuid().ToString('N').Substring(0, 4))
            [IO.File]::WriteAllText($probe, 'x')
            Remove-Item -LiteralPath $probe -Force
            $writable = $true
        } catch { }
        if ($writable) { Add-DiagItem $r '程序目录' 'OK' ($script:AppDir + '（可写）') }
        else { Add-DiagItem $r '程序目录' 'WARN' ($script:AppDir + '（只读，引擎会装到用户目录）') }
    }
    else { Add-DiagItem $r '程序目录' 'FAIL' '程序目录不存在' }

    try { Add-DiagItem $r '日志目录' 'OK' (Get-LogDir) }
    catch { Add-DiagItem $r '日志目录' 'WARN' ('无法创建：' + $_.Exception.Message) }

    try {
        $tp = Join-Path $env:TEMP ('probe' + [guid]::NewGuid().ToString('N').Substring(0, 4) + '.tmp')
        [IO.File]::WriteAllText($tp, 'x')
        Remove-Item -LiteralPath $tp -Force
        Add-DiagItem $r '临时目录' 'OK' $env:TEMP
    } catch { Add-DiagItem $r '临时目录' 'WARN' '临时目录不可写' }

    $cands = Get-FFmpegCandidates
    $valid = @()
    foreach ($p in $cands) { if (Test-FFmpegExe $p) { $valid += $p } }
    if ($valid.Count -gt 0) {
        Add-DiagItem $r ('FFmpeg 引擎（找到 ' + $valid.Count + ' 个可用）') 'OK' (($valid | ForEach-Object { '· ' + $_ }) -join "`n")
    }
    else {
        Add-DiagItem $r 'FFmpeg 引擎' 'FAIL' (('已检查 ' + $cands.Count + ' 个位置，都没找到可用的 ffmpeg。') + "`n点「一键修复」可自动下载安装。")
    }

    if ($script:ffmpeg) {
        Add-DiagItem $r '当前使用' 'OK' $script:ffmpeg
        Add-DiagItem $r '引擎版本' 'OK' (Get-FFmpegVerLine $script:ffmpeg)
        $enc = Get-FFmpegEncoderSet $script:ffmpeg
        $need = @('libx264', 'libmp3lame', 'libvorbis', 'libopus', 'libvpx-vp9')
        $missing = @($need | Where-Object { -not $enc.ContainsKey($_) })
        if ($missing.Count -eq 0) {
            Add-DiagItem $r '编码器' 'OK' 'libx264 / libmp3lame / libvorbis / libopus / libvpx-vp9 全部可用'
        }
        else {
            Add-DiagItem $r '编码器' 'WARN' (('缺少：' + ($missing -join '、')) + "`n用「FFmpeg 引擎」换成完整构建即可解决。")
        }
    }

    if ($script:WmpOk) { Add-DiagItem $r '内置预览播放器' 'OK' 'Windows Media Player 组件正常' }
    else { Add-DiagItem $r '内置预览播放器' 'WARN' '不可用，可改用「系统播放器」' }

    try {
        $drive = Get-PSDrive -Name ($env:SystemDrive.Substring(0, 1)) -ErrorAction Stop
        $freeGB = [math]::Round($drive.Free / 1GB, 1)
        if ($freeGB -gt 2) { Add-DiagItem $r ('磁盘空间（' + $env:SystemDrive + '）') 'OK' ([string]$freeGB + ' GB 可用') }
        else { Add-DiagItem $r ('磁盘空间（' + $env:SystemDrive + '）') 'WARN' ([string]$freeGB + ' GB 可用，偏少') }
    } catch { }

    try {
        $left = @(Get-ChildItem $env:TEMP -Filter 'ffupd_*' -ErrorAction SilentlyContinue | Where-Object { $_.PSIsContainer })
        if ($left.Count -eq 0) { Add-DiagItem $r '临时残留' 'OK' '没有遗留的下载临时目录' }
        else { Add-DiagItem $r '临时残留' 'WARN' ([string]$left.Count + ' 个下载临时目录，可用「一键修复」清理') }
    } catch { }

    return $r
}

function Invoke-Repair {
    $acts = New-Object System.Collections.Generic.List[string]

    try { [void](Get-LogDir); $acts.Add('确认日志目录') } catch { }

    try {
        $left = @(Get-ChildItem $env:TEMP -Filter 'ffupd_*' -ErrorAction SilentlyContinue | Where-Object { $_.PSIsContainer })
        foreach ($d in $left) { Remove-Item -LiteralPath $d.FullName -Recurse -Force -ErrorAction SilentlyContinue }
        if ($left.Count -gt 0) { $acts.Add('清理 ' + $left.Count + ' 个下载临时目录') }
    } catch { }

    try {
        $binDir = Join-Path $script:AppDir 'bin'
        if (Test-Path -LiteralPath $binDir) {
            Get-ChildItem $binDir -Filter '*.new' -ErrorAction SilentlyContinue | ForEach-Object {
                Remove-Item -LiteralPath $_.FullName -Force -ErrorAction SilentlyContinue
                $acts.Add('删除未完成的 ' + $_.Name)
            }
        }
    } catch { }

    $script:FFCache = @{}
    $old = $script:ffmpeg
    $script:ffmpeg = Find-FFmpeg
    if ($script:ffmpeg) { $acts.Add('重新检测 ffmpeg → ' + $script:ffmpeg) }
    else { $acts.Add('重新检测 ffmpeg → 仍未找到') }

    if ($script:ffmpeg -and $script:ffmpeg -ne $old) {
        try {
            $lblVer.Text = '● FFmpeg 已就绪'
            Update-Log ('FFmpeg：' + $script:ffmpeg)
        } catch { }
    }
    return $acts
}

function Write-DiagReport {
    $dir = Get-LogDir
    $path = Join-Path $dir ('自检报告_' + (Get-Date).ToString('yyyyMMdd_HHmmss') + '.txt')
    $sb = New-Object System.Text.StringBuilder
    [void]$sb.AppendLine('FFmpeg 格式转换器 · 自检报告')
    [void]$sb.AppendLine('================================================')
    [void]$sb.AppendLine('生成时间：' + (Get-Date).ToString('yyyy-MM-dd HH:mm:ss'))
    [void]$sb.AppendLine('程序位置：' + $script:AppDir)
    if ($script:ffmpeg) { [void]$sb.AppendLine('当前引擎：' + $script:ffmpeg) } else { [void]$sb.AppendLine('当前引擎：（无）') }
    [void]$sb.AppendLine('')
    foreach ($d in $script:LastDiag) {
        [void]$sb.AppendLine('[' + $d.Status + '] ' + $d.Name)
        if ($d.Detail) {
            foreach ($line in ($d.Detail -split "`n")) { [void]$sb.AppendLine('       ' + $line) }
        }
    }
    [void]$sb.AppendLine('')
    [void]$sb.AppendLine('================================================')
    [void]$sb.AppendLine('会话日志')
    [void]$sb.AppendLine('================================================')
    try { [void]$sb.AppendLine($txtLog.Text) } catch { }
    [IO.File]::WriteAllText($path, $sb.ToString(), (New-Object Text.UTF8Encoding($true)))
    return $path
}

function Show-Diagnostics {
    $dlg = New-Object System.Windows.Forms.Form
    $dlg.AutoScaleMode = 'None'
    $dlg.Text = '自检与修复'
    $dlg.ClientSize = Sz 800 592
    $dlg.StartPosition = 'CenterParent'
    $dlg.FormBorderStyle = 'FixedDialog'
    $dlg.MaximizeBox = $false
    $dlg.MinimizeBox = $false
    $dlg.Font = New-Font 9.5
    $dlg.BackColor = $script:C_BG

    $t1 = New-Label '自检与修复' 24 18 0 -size 14 -style Bold
    $dlg.Controls.Add($t1)
    $s1 = New-Label '检查 ffmpeg 来源、编码器、目录权限、播放器；可一键修复并导出报告' 26 46 0 -size 8.5 -color '#77808F'
    $dlg.Controls.Add($s1)

    $card = New-Card $dlg 24 74 752 400
    $rt = New-Object System.Windows.Forms.RichTextBox
    $rt.Location = Pt 14 14
    $rt.Size = Sz 724 372
    $rt.ReadOnly = $true
    $rt.BorderStyle = 'None'
    $rt.BackColor = $script:C_CARD
    $rt.Font = New-Font 9.5
    $rt.ScrollBars = 'Vertical'
    $card.Controls.Add($rt)

    $lbRes = New-Label '' 26 486 340 -size 9.5 -style Bold
    $dlg.Controls.Add($lbRes)

    $btnRun = New-Btn $dlg '重新自检' 24 516 118 40 -kind ghost
    $btnFix = New-Btn $dlg '一键修复' 152 516 118 40 -kind primary -Bold
    $btnRep = New-Btn $dlg '生成日志报告' 280 516 140 40 -kind ghost
    $btnDir = New-Btn $dlg '打开日志文件夹' 430 516 146 40 -kind ghost
    $btnX = New-Btn $dlg '关闭' 664 516 112 40 -kind ghost

    $btnX.Add_Click({ $dlg.Close() })

    $render = {
        $rt.Clear()
        $okN = 0; $warnN = 0; $failN = 0
        foreach ($d in $script:LastDiag) {
            $color = $script:C_OK
            $mark = '✔'
            if ($d.Status -eq 'WARN') { $color = $script:C_WARN; $mark = '!' ; $warnN++ }
            elseif ($d.Status -eq 'FAIL') { $color = $script:C_BAD; $mark = '✘'; $failN++ }
            else { $okN++ }
            $rt.SelectionStart = $rt.TextLength
            $rt.SelectionColor = $color
            $rt.SelectionFont = New-Font 9.5 'Bold'
            $rt.AppendText($mark + '  ' + $d.Name + "`n")
            if ($d.Detail) {
                $rt.SelectionFont = New-Font 9.5
                $rt.SelectionColor = $script:C_MUTED
                foreach ($line in ($d.Detail -split "`n")) { $rt.AppendText('        ' + $line + "`n") }
            }
            $rt.SelectionFont = New-Font 9.5
            $rt.AppendText("`n")
        }
        $lbRes.Text = ('正常 ' + $okN + ' · 提示 ' + $warnN + ' · 异常 ' + $failN)
        if ($failN -gt 0) { $lbRes.ForeColor = $script:C_BAD }
        elseif ($warnN -gt 0) { $lbRes.ForeColor = $script:C_WARN }
        else { $lbRes.ForeColor = $script:C_OK }
        $rt.SelectionStart = 0
        $rt.SelectionLength = 0
        $rt.ScrollToCaret()
    }

    $btnRun.Add_Click({
        $script:LastDiag = Invoke-Diagnostics
        & $render
    })

    $btnFix.Add_Click({
        $acts = Invoke-Repair
        foreach ($a in $acts) { Update-Log ('  修复：' + $a) }
        $script:LastDiag = Invoke-Diagnostics
        & $render
        $stillFail = @($script:LastDiag | Where-Object { $_.Status -eq 'FAIL' })
        if ($stillFail.Count -gt 0) {
            $ans = [System.Windows.Forms.MessageBox]::Show("自动修复后仍有问题：`n" + (($stillFail | ForEach-Object { '· ' + $_.Name }) -join "`n") + "`n`n现在联网下载一个完整的 ffmpeg 引擎吗？", '自检未通过', 'YesNo', 'Question')
            if ($ans -eq 'Yes') {
                Show-FFmpegUpdate
                $script:LastDiag = Invoke-Diagnostics
                & $render
            }
        }
        else {
            [void][System.Windows.Forms.MessageBox]::Show('自检全部通过，可以正常使用。', '已完成')
        }
    })

    $btnRep.Add_Click({
        if (-not $script:LastDiag -or $script:LastDiag.Count -eq 0) { $script:LastDiag = Invoke-Diagnostics; & $render }
        try {
            $p = Write-DiagReport
            [System.Windows.Forms.Clipboard]::SetText($p)
            Update-Log ('已生成自检报告：' + $p)
            $ans = [System.Windows.Forms.MessageBox]::Show(("报告已生成（路径已复制到剪贴板）：`n`n" + $p + "`n`n现在打开它吗？"), '日志报告', 'YesNo', 'Information')
            if ($ans -eq 'Yes') { Start-Process notepad.exe -ArgumentList ('"' + $p + '"') }
        } catch {
            [void][System.Windows.Forms.MessageBox]::Show('生成报告失败：' + $_.Exception.Message, '错误')
        }
    })

    $btnDir.Add_Click({
        try { Start-Process explorer.exe -ArgumentList ('"' + (Get-LogDir) + '"') } catch { }
    })

    $script:LastDiag = Invoke-Diagnostics
    & $render
    [void]$dlg.ShowDialog($form)
}

# ---------------------------------------------------------------- 使用指南
function Show-Guide {
    $dlg = New-Object System.Windows.Forms.Form
    $dlg.AutoScaleMode = 'None'
    $dlg.Text = '使用指南'
    $dlg.ClientSize = Sz 720 620
    $dlg.StartPosition = 'CenterParent'
    $dlg.FormBorderStyle = 'FixedDialog'
    $dlg.MaximizeBox = $false
    $dlg.MinimizeBox = $false
    $dlg.Font = New-Font 9.5
    $dlg.BackColor = $script:C_BG

    $lg = New-Object System.Windows.Forms.Label
    $lg.Text = 'ff'
    $lg.TextAlign = 'MiddleCenter'
    $lg.Font = New-Font 13 'Bold'
    $lg.ForeColor = [System.Drawing.Color]::White
    $lg.BackColor = $script:C_ACCENT
    $lg.Location = Pt 24 20
    $lg.Size = Sz 36 36
    $lg.Tag = @{ r = 10 }
    $lg.Add_Resize({ param($s, $e) Set-Rounded $s 10 })
    $dlg.Controls.Add($lg)

    $t1 = New-Label '使用指南' 72 20 0 -size 14 -style Bold
    $dlg.Controls.Add($t1)
    $s1 = New-Label '三步就能转 · 全部在本机处理 · 只在本机已有引擎时完全不联网' 74 46 0 -size 8.5 -color '#77808F'
    $dlg.Controls.Add($s1)

    $card = New-Card $dlg 24 82 672 444
    $rt = New-Object System.Windows.Forms.RichTextBox
    $rt.Location = Pt 14 12
    $rt.Size = Sz 644 420
    $rt.ReadOnly = $true
    $rt.BorderStyle = 'None'
    $rt.BackColor = $script:C_CARD
    $rt.Font = New-Font 9.5
    $rt.ScrollBars = 'Vertical'
    $card.Controls.Add($rt)

    $add = {
        param([string]$text, [double]$sz = 9.5, [string]$style = 'Regular', $color = $null)
        if (-not $style) { $style = 'Regular' }
        if ($null -eq $color) { $color = $script:C_TEXT }
        $rt.SelectionStart = $rt.TextLength
        $rt.SelectionFont = New-Font $sz $style
        $rt.SelectionColor = $color
        $rt.AppendText($text)
    }

    & $add '三步就能转' 10.5 'Bold' $script:C_TEXT
    & $add "`n"
    & $add '① 加文件' 9.5 'Bold' $script:C_ACCENT
    & $add '　把文件或整个文件夹拖进窗口，或点「添加文件…」「添加文件夹…」。' 9.5 'Regular' $script:C_TEXT
    & $add "`n"
    & $add '② 选格式' 9.5 'Bold' $script:C_ACCENT
    & $add '　「格式」下拉选输出类型；音频再选「音质 / 采样率」，视频再选「画质 / 分辨率」。' 9.5 'Regular' $script:C_TEXT
    & $add "`n"
    & $add '③ 开始转换' 9.5 'Bold' $script:C_ACCENT
    & $add '　点左下「开始转换」，结束后弹窗告诉你成功几个、失败几个。' 9.5 'Regular' $script:C_TEXT
    & $add "`n`n"

    & $add '几个好用的地方' 10.5 'Bold' $script:C_TEXT
    & $add "`n"
    & $add '· 输出目录留空' 9.5 'Bold' $script:C_TEXT
    & $add ' = 存到源文件旁边；点「桌面」直接输出到桌面，勾「覆盖同名文件」才替换。' 9.5 'Regular' $script:C_TEXT
    & $add "`n"
    & $add '· 预览' 9.5 'Bold' $script:C_TEXT
    & $add '　选中文件点「预览 ▶」看前 60 秒，播放器不支持时用「系统播放器」打开。' 9.5 'Regular' $script:C_TEXT
    & $add "`n"
    & $add '· 没有引擎' 9.5 'Bold' $script:C_TEXT
    & $add ' 点「FFmpeg 引擎」一键下载；转换报错点「自检 / 修复」体检并修复。' 9.5 'Regular' $script:C_TEXT
    & $add "`n"
    & $add '· 日志' 9.5 'Bold' $script:C_TEXT
    & $add '　每次关闭自动留一份，在 %LOCALAPPDATA%\FFmpeg转换器\logs。' 9.5 'Regular' $script:C_TEXT
    & $add "`n`n"

    & $add '后台运行' 10.5 'Bold' $script:C_TEXT
    & $add "`n"
    & $add '· 点右上角 × 会收进托盘，转换继续跑；双击托盘图标恢复窗口，右键可退出。' 9.5 'Regular' $script:C_TEXT
    & $add "`n"
    & $add '· 想让 × 变成直接退出、或关掉完成提醒，到底部「设置」里改。' 9.5 'Regular' $script:C_TEXT
    & $add "`n`n"

    & $add '怎么更新到新版本' 10.5 'Bold' $script:C_TEXT
    & $add "`n"
    & $add '· 拿到新安装包，双击 → 弹「覆盖升级」→ 点一下就地升级，设置和日志都保留。' 9.5 'Regular' $script:C_TEXT
    & $add "`n"
    & $add '· 想让它自己查：底部「设置 → 软件更新」填一个共享文件夹或 update.json 网址，' 9.5 'Regular' $script:C_TEXT
    & $add "`n"
    & $add '　以后点「检查更新」（或托盘右键）就会自动比对、自动原地升级并重启。' 9.5 'Regular' $script:C_TEXT
    & $add "`n`n"

    & $add '怎么卸载' 10.5 'Bold' $script:C_TEXT
    & $add "`n"
    & $add '· 本窗口左下角的「卸载」按钮（最省事）' 9.5 'Regular' $script:C_TEXT
    & $add "`n"
    & $add '· 开始菜单 →「FFmpeg 转换器」文件夹 →「卸载 FFmpeg 转换器」' 9.5 'Regular' $script:C_TEXT
    & $add "`n"
    & $add '· Windows「设置 → 应用」里搜「FFmpeg 转换器」' 9.5 'Regular' $script:C_TEXT
    & $add "`n`n"
    & $add '提示：删掉快捷方式不等于卸载；用上面任一种方式才会连目录、注册项一起清干净。' 9 'Regular' $script:C_FAINT

    $rt.SelectionStart = 0
    $rt.ScrollToCaret()

    $btnRead = New-Btn $dlg '打开完整说明' 24 552 148 40 -kind ghost
    $btnFolder = New-Btn $dlg '打开程序文件夹' 184 552 148 40 -kind ghost
    $btnOk = New-Btn $dlg '开始用吧' 560 552 136 40 -kind primary -Bold

    $btnRead.Add_Click({
        $p = Join-Path $script:AppDir '使用说明.txt'
        if (Test-Path -LiteralPath $p) { Start-Process notepad.exe -ArgumentList ('"' + $p + '"') }
        else { [void][System.Windows.Forms.MessageBox]::Show('没找到使用说明.txt，可以用本窗口里的内容。', '提示') }
    })
    $btnFolder.Add_Click({
        try { Start-Process explorer.exe -ArgumentList ('"' + $script:AppDir + '"') } catch { }
    })
    $btnOk.Add_Click({ $dlg.Close() })

    [void]$dlg.ShowDialog($form)
}

# ---------------------------------------------------------------- 卸载
function Show-Uninstall {
    $un = Join-Path $script:AppDir '卸载.ps1'
    if (-not (Test-Path -LiteralPath $un)) {
        [void][System.Windows.Forms.MessageBox]::Show("当前是免安装运行（没有「卸载.ps1」）。`n`n直接删掉整个程序文件夹即可，不会留任何东西。", '卸载', 'OK', 'Information')
        return
    }
    $r = [System.Windows.Forms.MessageBox]::Show(("确定卸载「FFmpeg 转换器」吗？`n`n程序目录：" + $script:AppDir + "`n`n快捷方式和注册项会一起清除，日志与下载过的引擎会再问你要不要删。"), '卸载 FFmpeg 转换器', 'YesNo', 'Question')
    if ($r -ne 'Yes') { return }
    try {
        Start-Process -FilePath 'powershell.exe' -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $un)
        $form.Close()
    } catch {
        [void][System.Windows.Forms.MessageBox]::Show('启动卸载程序失败：' + $_.Exception.Message, '错误')
    }
}

# ---------------------------------------------------------------- 设置 / 托盘
function Get-CfgPath {
    try {
        $d = Get-LogDir
        return (Join-Path (Split-Path -Parent $d) 'settings.txt')
    } catch {
        return (Join-Path $env:LOCALAPPDATA 'FFmpeg转换器\settings.txt')
    }
}

function Load-Cfg {
    # 默认更新源：本项目 GitHub Release 里最新一版的 update.json。
    # 只在用户主动点「检查更新」或勾了「启动时自动检查」时才会联网。
    $c = @{ MinToTray = $true; Notify = $true; AutoCheck = $false; AutoUpd = $false
            LowPower = $true; HwAccel = $true; Threads = 'half'
            UpdateSrc = 'https://github.com/1231234haha/ffmpeg-converter/releases/latest/download/update.json' }
    try {
        $p = Get-CfgPath
        if (Test-Path -LiteralPath $p) {
            foreach ($line in [IO.File]::ReadAllLines($p, [Text.Encoding]::UTF8)) {
                $i = $line.IndexOf('=')
                if ($i -gt 0) {
                    $k = $line.Substring(0, $i).Trim()
                    $v = $line.Substring($i + 1).Trim()
                    if ($k -eq 'UpdateSrc') { $c.UpdateSrc = $v }
                    elseif ($k -eq 'Threads') { if ($v) { $c.Threads = $v } }
                    elseif ($c.ContainsKey($k)) { $c[$k] = ($v -eq '1') }
                }
            }
        }
    } catch { }
    return $c
}

function Save-Cfg {
    param($c)
    try {
        $sb = New-Object System.Text.StringBuilder
        foreach ($k in @('MinToTray', 'Notify', 'AutoCheck', 'AutoUpd', 'LowPower', 'HwAccel')) {
            $v = '0'
            if ($c[$k]) { $v = '1' }
            [void]$sb.AppendLine($k + '=' + $v)
        }
        $t = [string]$c.Threads
        if (-not $t) { $t = 'half' }
        [void]$sb.AppendLine('Threads=' + $t)
        $u = [string]$c.UpdateSrc
        if ($null -eq $u) { $u = '' }
        $u = $u.Replace("`r", '').Replace("`n", '').Trim()
        [void]$sb.AppendLine('UpdateSrc=' + $u)
        [void](Get-LogDir)
        [IO.File]::WriteAllText((Get-CfgPath), $sb.ToString(), (New-Object Text.UTF8Encoding($true)))
    } catch { }
}

function Show-MainWindow {
    try {
        $form.Show()
        $form.ShowInTaskbar = $true
        $form.WindowState = 'Normal'
        [void]$form.Activate()
        $form.TopMost = $true
        $form.TopMost = $false
    } catch { }
}

function Hide-ToTray {
    try {
        $form.Hide()
        $form.ShowInTaskbar = $false
    } catch { }
    if ($script:Cfg.Notify) {
        try { $script:Tray.ShowBalloonTip(2500, 'FFmpeg 转换器', '已收进托盘，转换会在后台继续。双击托盘图标可恢复窗口。', 'Info') } catch { }
    }
}

function Show-Settings {
    $dlg = New-Object System.Windows.Forms.Form
    $dlg.AutoScaleMode = 'None'
    $dlg.Text = '设置'
    $dlg.ClientSize = Sz 560 706
    $dlg.StartPosition = 'CenterParent'
    $dlg.FormBorderStyle = 'FixedDialog'
    $dlg.MaximizeBox = $false
    $dlg.MinimizeBox = $false
    $dlg.Font = New-Font 9.5
    $dlg.BackColor = $script:C_BG

    $t1 = New-Label '设置' 24 18 0 -size 14 -style Bold
    $dlg.Controls.Add($t1)
    $s1 = New-Label '只是个人偏好，随时可以改；保存在本机用户目录' 26 46 0 -size 8.5 -color '#77808F'
    $dlg.Controls.Add($s1)

    $card = New-Card $dlg 24 74 512 216

    $ck1 = New-Object System.Windows.Forms.CheckBox
    $ck1.Text = '关闭窗口时收进托盘，转换在后台继续'
    $ck1.Font = New-Font 9.5
    $ck1.ForeColor = $script:C_TEXT
    $ck1.BackColor = $script:C_CARD
    $ck1.AutoSize = $true
    $ck1.Location = Pt 18 20
    $ck1.Checked = [bool]$script:Cfg.MinToTray
    $card.Controls.Add($ck1)

    $h1 = New-Label '取消勾选后，点右上角 × 会真正退出程序（正在转换时会先确认一次）' 40 44 456 -Wrap -size 8.5 -color '#9AA3B2'
    $card.Controls.Add($h1)

    $ck2 = New-Object System.Windows.Forms.CheckBox
    $ck2.Text = '转换结束、窗口在托盘时弹气泡提醒'
    $ck2.Font = New-Font 9.5
    $ck2.ForeColor = $script:C_TEXT
    $ck2.BackColor = $script:C_CARD
    $ck2.AutoSize = $true
    $ck2.Location = Pt 18 90
    $ck2.Checked = [bool]$script:Cfg.Notify
    $card.Controls.Add($ck2)

    $ck3 = New-Object System.Windows.Forms.CheckBox
    $ck3.Text = '启动时联网检查 FFmpeg 引擎是否有新版'
    $ck3.Font = New-Font 9.5
    $ck3.ForeColor = $script:C_TEXT
    $ck3.BackColor = $script:C_CARD
    $ck3.AutoSize = $true
    $ck3.Location = Pt 18 130
    $ck3.Checked = [bool]$script:Cfg.AutoCheck
    $card.Controls.Add($ck3)

    $h3 = New-Label '不勾选代表完全不联网，只用本机已有的 ffmpeg' 40 154 456 -Wrap -size 8.5 -color '#9AA3B2'
    $card.Controls.Add($h3)

    # ---- 性能（轻量化） ----
    $cardP = New-Card $dlg 24 300 512 128

    $p1 = New-Label '性能' 18 12 0 -size 11 -style Bold
    $cardP.Controls.Add($p1)
    $p2 = New-Label '边用边转，不把 CPU 吃满' 88 15 0 -size 8.5 -color '#9AA3B2'
    $cardP.Controls.Add($p2)

    $ckLP = New-Object System.Windows.Forms.CheckBox
    $ckLP.Text = '省资源模式：低于正常优先级，线程按下面的配额走'
    $ckLP.Font = New-Font 9.5
    $ckLP.ForeColor = $script:C_TEXT
    $ckLP.BackColor = $script:C_CARD
    $ckLP.AutoSize = $true
    $ckLP.Location = Pt 18 38
    $ckLP.Checked = [bool]$script:Cfg.LowPower
    $cardP.Controls.Add($ckLP)

    $cbThreads = New-Object System.Windows.Forms.ComboBox
    $cbThreads.DropDownStyle = 'DropDownList'
    $cbThreads.Font = New-Font 9
    $cbThreads.Location = Pt 96 66
    $cbThreads.Width = 150
    [void]$cbThreads.Items.Add('自动（一半核心）')
    [void]$cbThreads.Items.Add('全部核心')
    [void]$cbThreads.Items.Add('4 线程')
    [void]$cbThreads.Items.Add('2 线程')
    [void]$cbThreads.Items.Add('单线程')
    $threadsLabel = New-Label '线程配额' 18 70 70 -size 9 -color '#77808F'
    $cardP.Controls.Add($threadsLabel)
    switch ([string]$script:Cfg.Threads) {
        'all' { $cbThreads.SelectedIndex = 1 }
        '4'   { $cbThreads.SelectedIndex = 2 }
        '2'   { $cbThreads.SelectedIndex = 3 }
        '1'   { $cbThreads.SelectedIndex = 4 }
        default { $cbThreads.SelectedIndex = 0 }
    }
    $cardP.Controls.Add($cbThreads)
    $hThreads = New-Label ('本机 {0} 核' -f [Environment]::ProcessorCount) 250 70 120 -size 8.5 -color '#9AA3B2'
    $cardP.Controls.Add($hThreads)

    $ckHW = New-Object System.Windows.Forms.CheckBox
    $ckHW.Text = '视频优先用显卡编码（有就用，快且省 CPU）'
    $ckHW.Font = New-Font 9
    $ckHW.ForeColor = $script:C_TEXT
    $ckHW.BackColor = $script:C_CARD
    $ckHW.AutoSize = $true
    $ckHW.Location = Pt 18 96
    $ckHW.Checked = [bool]$script:Cfg.HwAccel
    $cardP.Controls.Add($ckHW)

    $hHW = New-Label '显卡不可用会自动回 CPU；编码失败也会自动重试一次' 300 99 196 -Wrap -size 8.5 -color '#9AA3B2'
    $cardP.Controls.Add($hHW)

    $trayHint = New-Label '托盘图标在任务栏右下角（可能要先点「^」展开），双击恢复窗口、右键可退出' 26 616 0 -size 8.5 -color '#9AA3B2'
    $dlg.Controls.Add($trayHint)

    # ---- 软件更新 ----
    $card2 = New-Card $dlg 24 440 512 168

    $u1 = New-Label '软件更新' 18 14 0 -size 11 -style Bold
    $card2.Controls.Add($u1)
    $u2 = New-Label ('当前版本 v' + $script:AppVersion + ' · ' + (Get-AppArch) + ' 位') 88 17 0 -size 8.5 -color '#9AA3B2'
    $card2.Controls.Add($u2)

    $u3 = New-Label '更新源（网址或文件夹）' 18 44 0 -size 9 -color '#77808F'
    $card2.Controls.Add($u3)

    $fldUpd = New-Field $card2 18 66 322 30 8
    $txtUpd = New-TextBox $fldUpd
    $txtUpd.Text = [string]$script:Cfg.UpdateSrc
    Set-Cue $txtUpd 'https://…/update.json 或 \\共享盘\目录'

    $btnChk = New-Btn $card2 '检查更新' 350 66 78 30 -kind primary -size 9
    $btnChk.Add_Click({
        $script:Cfg.UpdateSrc = [string]$txtUpd.Text
        $script:Cfg.AutoUpd = [bool]$ckUpd.Checked
        Save-Cfg $script:Cfg
        Check-AppUpdate $true
    })

    $ckUpd = New-Object System.Windows.Forms.CheckBox
    $ckUpd.Text = '启动时自动检查新版本（有新版才提示，没网就静默跳过）'
    $ckUpd.Font = New-Font 9
    $ckUpd.ForeColor = $script:C_TEXT
    $ckUpd.BackColor = $script:C_CARD
    $ckUpd.AutoSize = $true
    $ckUpd.Location = Pt 18 104
    $ckUpd.Checked = [bool]$script:Cfg.AutoUpd
    $card2.Controls.Add($ckUpd)

    $btnPick = New-Btn $card2 '从安装包更新…' 18 132 132 30 -kind ghost -size 9
    $btnPick.Add_Click({ Select-LocalInstaller })

    $u4 = New-Label '网址留空=完全不联网；填 update.json 网址可联网自动下载安装，填共享文件夹也行' 158 138 340 -Wrap -size 8.5 -color '#9AA3B2'
    $card2.Controls.Add($u4)

    $btnOk = New-Btn $dlg '保存' 300 650 110 40 -kind primary -Bold
    $btnNo = New-Btn $dlg '取消' 420 650 116 40 -kind ghost

    $btnNo.Add_Click({ $dlg.Close() })
    $btnOk.Add_Click({
        $script:Cfg.MinToTray = [bool]$ck1.Checked
        $script:Cfg.Notify = [bool]$ck2.Checked
        $script:Cfg.AutoCheck = [bool]$ck3.Checked
        $script:Cfg.AutoUpd = [bool]$ckUpd.Checked
        $script:Cfg.UpdateSrc = [string]$txtUpd.Text
        $script:Cfg.LowPower = [bool]$ckLP.Checked
        $script:Cfg.HwAccel = [bool]$ckHW.Checked
        switch ([int]$cbThreads.SelectedIndex) {
            1 { $script:Cfg.Threads = 'all' }
            2 { $script:Cfg.Threads = '4' }
            3 { $script:Cfg.Threads = '2' }
            4 { $script:Cfg.Threads = '1' }
            default { $script:Cfg.Threads = 'half' }
        }
        $script:HwTested = $false
        Save-Cfg $script:Cfg
        Update-Log '设置已保存'
        $dlg.Close()
    })

    [void]$dlg.ShowDialog($form)
}

# ---------------------------------------------------------------- 软件更新（本地/联网皆可）
function Get-ExeVersion([string]$path) {
    try {
        $fv = [System.Diagnostics.FileVersionInfo]::GetVersionInfo($path)
        if ($fv -and $fv.FileVersion) {
            $m = [regex]::Match([string]$fv.FileVersion, '(\d+)\.(\d+)')
            if ($m.Success) {
                return (New-Object System.Version -ArgumentList ([int]$m.Groups[1].Value), ([int]$m.Groups[2].Value))
            }
        }
    } catch { }
    return $null
}

function Get-AppArch {
    if ([Environment]::Is64BitProcess) { return '64' }
    return '32'
}

function Get-FileSha256([string]$path) {
    try {
        $sha = [System.Security.Cryptography.SHA256]::Create()
        $fs = [IO.File]::OpenRead($path)
        $h = $sha.ComputeHash($fs)
        $fs.Close(); $sha.Clear()
        return ([BitConverter]::ToString($h) -replace '-', '').ToLower()
    } catch { return '' }
}

function Enable-Tls12 {
    try {
        $cur = [System.Net.ServicePointManager]::SecurityProtocol
        $tls = [System.Net.SecurityProtocolType]'Tls12'
        [System.Net.ServicePointManager]::SecurityProtocol = $cur -bor $tls
    } catch { }
}

# 下载更新包时的小进度窗（非模态，边下边刷）
function Show-DlProgress([string]$title, [string]$sub) {
    $f = New-Object System.Windows.Forms.Form
    $f.AutoScaleMode = 'None'
    $f.Text = $title
    $f.ClientSize = Sz 440 150
    $f.StartPosition = 'CenterScreen'
    $f.FormBorderStyle = 'FixedDialog'
    $f.MaximizeBox = $false; $f.MinimizeBox = $false
    $f.ControlBox = $false
    $f.TopMost = $true
    $f.BackColor = $script:C_BG
    $f.Font = New-Font 9.5

    $l1 = New-Label $sub 22 20 396 -Wrap -size 9.5
    $f.Controls.Add($l1)
    $bar = New-Bar $f 22 66 396 8
    $l2 = New-Label '连接中…' 22 82 300 -size 8.5 -color '#9AA3B2'
    $f.Controls.Add($l2)
    $c = New-Btn $f '取消' 330 104 92 32 -kind ghost -size 9
    $c.Add_Click({ $script:DlCancel = $true; $c.Enabled = $false; $c.Text = '正在停止…' })

    $script:DlCancel = $false
    $f.Show()
    [System.Windows.Forms.Application]::DoEvents()
    return @{ Form = $f; Bar = $bar; Status = $l2 }
}

function Close-DlProgress($ui) {
    try { $ui.Form.Close(); $ui.Form.Dispose() } catch { }
}

# 从网址取更新包：update.json（version / url / notes / sha256），也接受直接指向 exe 的直链
function Get-RemotePackage([string]$src) {
    Enable-Tls12
    $arch = Get-AppArch

    $ver = ''
    $link = ''
    $notes = ''
    $sha = ''

    if ($src -notmatch '\.exe(\?|$)') {
        $txt = ''
        try { $txt = Get-WebText $src 15000 } catch { $txt = '' }
        if ($txt) { $txt = ([string]$txt).TrimStart([char]0xFEFF) }
        if ($txt) {
            $m = [regex]::Match($txt, '(?i)"?version"?\s*[:=]\s*"?v?([0-9]+(?:\.[0-9]+)*)')
            if ($m.Success) { $ver = $m.Groups[1].Value }
            $m = [regex]::Match($txt, ('(?i)"?url' + $arch + '"?\s*[:=]\s*"?([^"\s,}]+)'))
            if ($m.Success) { $link = $m.Groups[1].Value }
            if (-not $link) {
                $m = [regex]::Match($txt, '(?i)"?(?:url|download|exe|安装包)"?\s*[:=]\s*"?([^"\s,}]+)')
                if ($m.Success) { $link = $m.Groups[1].Value }
            }
            $m = [regex]::Match($txt, '(?i)"?(?:notes|changelog|更新说明)"?\s*[:=]\s*"?([^"\r\n,}]+)')
            if ($m.Success) { $notes = $m.Groups[1].Value }
            $m = [regex]::Match($txt, ('(?i)"?sha256_' + $arch + '"?\s*[:=]\s*"?([0-9a-fA-F]{64})'))
            if ($m.Success) { $sha = $m.Groups[1].Value.ToLower() }
            if (-not $sha) {
                $m = [regex]::Match($txt, '(?i)"?sha256"?\s*[:=]\s*"?([0-9a-fA-F]{64})')
                if ($m.Success) { $sha = $m.Groups[1].Value.ToLower() }
            }
        }
        if (-not $link) { return $null }
    }
    else {
        $link = $src
    }

    if ($link -notmatch '^(https?)://') {
        try { $link = (New-Object System.Uri -ArgumentList (New-Object System.Uri $src), $link).AbsoluteUri } catch { return $null }
    }

    $tag = ($ver -replace '[^\d\.]', '')
    if (-not $tag) { $tag = [DateTime]::Now.ToString('yyyyMMddHHmmss') }
    $dest = Join-Path $env:TEMP ('FFmpeg转换器_更新_' + $tag + '.exe')

    if (-not (Test-Path -LiteralPath $dest)) {
        $ui = Show-DlProgress '下载新版本' ('正在获取 v' + ($(if ($ver) { $ver } else { '新版本' })) + ' 安装包…')
        try {
            Invoke-DownloadSmart $link $dest $ui.Bar $ui.Status
        } catch {
            Close-DlProgress $ui
            throw
        }
        Close-DlProgress $ui
    }

    $vv = Get-ExeVersion $dest
    if (-not $vv -and $ver) { try { $vv = New-Object System.Version -ArgumentList $ver } catch { } }
    if (-not $vv) { return $null }

    if ($sha) {
        $real = Get-FileSha256 $dest
        if ($real -and $real -ne $sha) {
            Remove-Item -LiteralPath $dest -Force -ErrorAction SilentlyContinue
            throw '下载的文件校验不通过（sha256 不一致），已丢弃'
        }
    }
    return @{ Path = $dest; Version = $vv; From = $link; Notes = $notes }
}

# 更新源支持三种写法：①本地/共享文件夹 ②某个安装包 exe ③update.json 的网址
function Find-UpdatePackage([string]$src) {
    $src = ([string]$src).Trim().Trim('"')
    if (-not $src) { return $null }
    $arch = Get-AppArch

    if ($src -match '^(https?)://') {
        return (Get-RemotePackage $src)
    }

    if (-not (Test-Path -LiteralPath $src)) { return $null }
    if (Test-Path -LiteralPath $src -PathType Leaf) {
        $v0 = Get-ExeVersion $src
        if ($v0) { return @{ Path = $src; Version = $v0; From = $src } }
        return $null
    }

    $best = $null; $bestV = $null
    foreach ($f in (Get-ChildItem -LiteralPath $src -Filter '*.exe' -ErrorAction SilentlyContinue)) {
        $n = $f.Name
        if ($n -notmatch '(?i)安装|setup|install') { continue }
        if ($arch -eq '64' -and $n -match '32') { continue }
        if ($arch -eq '32' -and $n -match '64' -and $n -notmatch '32') { continue }
        $v1 = Get-ExeVersion $f.FullName
        if (-not $v1) { continue }
        if (-not $bestV -or $v1 -gt $bestV) { $bestV = $v1; $best = $f.FullName }
    }
    if ($best) { return @{ Path = $best; Version = $bestV; From = $src } }
    return $null
}

function Invoke-SelfUpdate($pkg) {
    $vNew = [string]$pkg.Version
    $vCur = [string]$script:AppVersion
    $txt = "发现新版本 v" + $vNew + "（当前 v" + $vCur + "）。`n`n" +
           "更新方式：在当前目录原地覆盖安装，然后自动重新打开。`n" +
           "你的设置、日志、输出文件和 bin 里的 ffmpeg 都会保留。`n`n"
    if ($pkg.Notes) { $txt = $txt + "更新说明：" + $pkg.Notes + "`n`n" }
    $txt = $txt + "现在更新吗？"
    $r = [System.Windows.Forms.MessageBox]::Show($txt, '软件更新', 'YesNo', 'Question')
    if ($r -ne 'Yes') {
        Update-Log ('发现新版本 v' + $vNew + '，用户选择稍后更新')
        return
    }
    try {
        Update-Log ('开始更新：v' + $vCur + ' → v' + $vNew + '（' + $pkg.Path + '）')
        Start-Process -FilePath $pkg.Path -ArgumentList @('/S', ('/D=' + $script:AppDir), '/R')
        $script:RealExit = $true
        try { $form.Close() } catch { }
    } catch {
        [void][System.Windows.Forms.MessageBox]::Show('启动更新程序失败：' + $_.Exception.Message, '更新失败', 'OK', 'Error')
    }
}

function Check-AppUpdate([bool]$interactive = $true) {
    $src = [string]$script:Cfg.UpdateSrc
    if (-not $src) {
        if ($interactive) {
            [void][System.Windows.Forms.MessageBox]::Show("还没有设置更新源。`n`n打开「设置 → 软件更新」，填一个共享文件夹、本地文件夹或 update.json 的网址；以后点「检查更新」就能自动比对版本。", '检查更新', 'OK', 'Information')
        }
        return
    }
    $pkg = $null
    try { $pkg = Find-UpdatePackage $src } catch { }
    if (-not $pkg) {
        if ($interactive) {
            [void][System.Windows.Forms.MessageBox]::Show("更新源里没有找到可用的安装包（要放 FFmpeg转换器_安装_64位.exe 这类名字的安装包）。`n`n当前版本：v" + $script:AppVersion + "`n更新源：" + $src, '检查更新', 'OK', 'Warning')
        }
        return
    }
    if (-not ([version]$pkg.Version -gt [version]$script:AppVersion)) {
        if ($interactive) {
            [void][System.Windows.Forms.MessageBox]::Show("已经是最新版本 v" + $script:AppVersion + "。" + "`n`n更新源里最新的包是 v" + [string]$pkg.Version + "。", '检查更新', 'OK', 'Information')
        }
        return
    }
    Invoke-SelfUpdate $pkg
}

function Select-LocalInstaller {
    $ofd = New-Object System.Windows.Forms.OpenFileDialog
    $ofd.Title = '选择新版本的安装包'
    $ofd.Filter = '安装包 (*.exe)|*.exe'
    $ofd.CheckFileExists = $true
    if ($ofd.ShowDialog() -ne 'OK') { return }
    $v = Get-ExeVersion $ofd.FileName
    if (-not $v) {
        [void][System.Windows.Forms.MessageBox]::Show('这个文件读不到版本号，确认选的是「FFmpeg转换器_安装_xx位.exe」。', '软件更新', 'OK', 'Warning')
        return
    }
    if (-not ($v -gt [version]$script:AppVersion)) {
        [void][System.Windows.Forms.MessageBox]::Show('这个包的版本是 v' + [string]$v + '，不比当前 v' + $script:AppVersion + ' 新。' + "`n`n如果只是要重装/降级，直接双击那个安装包就行，会问你要不要覆盖。", '软件更新', 'OK', 'Information')
        return
    }
    Invoke-SelfUpdate @{ Path = $ofd.FileName; Version = $v; From = $ofd.FileName }
}

# ---------------------------------------------------------------- 主窗口
$form = New-Object System.Windows.Forms.Form
$form.AutoScaleMode = 'None'
$form.Text = 'FFmpeg 转换器'
$form.ClientSize = Sz 1200 664
$form.StartPosition = 'CenterScreen'
$form.FormBorderStyle = 'FixedSingle'
$form.MaximizeBox = $false
$form.Font = New-Font 9.5
$form.AllowDrop = $true
$form.BackColor = $script:C_BG
try {
    $icoPath = Join-Path $script:AppDir '转换器.ico'
    if (Test-Path -LiteralPath $icoPath) { $form.Icon = New-Object System.Drawing.Icon -ArgumentList $icoPath }
} catch { }

# ---- 顶部标题区 ----
$logo = New-Object System.Windows.Forms.PictureBox
$logo.Location = Pt 20 16
$logo.Size = Sz 40 40
$logo.SizeMode = 'Zoom'
try { if (Test-Path -LiteralPath $icoPath) { $logo.Image = New-Object System.Drawing.Bitmap($icoPath) } } catch { }
$form.Controls.Add($logo)

$lbTitle = New-Label 'FFmpeg 转换器' 70 14 0 -size 15.5 -style Bold
$form.Controls.Add($lbTitle)
$lbSub = New-Label '音频 10 种 · 视频 5 种 · 内置 60 秒预览 · Windows 7 及以上' 72 44 0 -size 8.5 -color '#8A93A5'
$form.Controls.Add($lbSub)

$pill = New-Object System.Windows.Forms.Panel
$pill.Location = Pt 900 20
$pill.Size = Sz 280 30
$pill.BackColor = $script:C_ACCENT2
$pill.Tag = @{ r = 15 }
$pill.Add_Resize({ param($s, $e) Set-Rounded $s 15 })
$form.Controls.Add($pill)

$dot = New-Label '●' 12 7 0 -size 9 -color '#3D63DD'
$pill.Controls.Add($dot)
$lblVer = New-Label '正在检测 FFmpeg…' 30 7 240 -size 9 -color '#3355C9'
$pill.Controls.Add($lblVer)

# ---- 卡片① 文件列表 ----
$cardA = New-Card $form 20 72 740 184
Add-CardHeader $cardA '1' '选择文件' '支持拖放整个文件夹'

$fieldList = New-Field $cardA 16 44 560 130 10
$lst = New-Object System.Windows.Forms.ListBox
$lst.Location = Pt 6 5
$lst.Size = Sz 548 120
$lst.SelectionMode = 'MultiExtended'
$lst.AllowDrop = $true
$lst.BorderStyle = 'None'
$lst.BackColor = $script:C_CARD
$lst.ForeColor = $script:C_TEXT
$lst.Font = New-Font 9.5
$lst.DrawMode = 'OwnerDrawFixed'
$lst.ItemHeight = 26
$lst.IntegralHeight = $false
$lst.Add_DrawItem({
    param($s, $e)
    try {
        if ($e.Index -lt 0) { return }
        $g = $e.Graphics
        $g.SmoothingMode = 'AntiAlias'
        $rect = $e.Bounds
        $full = [string]$s.Items[$e.Index]
        $sel = (($e.State -band [System.Windows.Forms.DrawItemState]::Selected) -ne 0)
        if ($sel) {
            $r2 = New-Object System.Drawing.Rectangle ($rect.X + 2), ($rect.Y + 2), ($rect.Width - 6), ($rect.Height - 4)
            $path = Get-RoundPath $r2 6
            $br = New-Object System.Drawing.SolidBrush $script:C_ACCENT2
            $g.FillPath($br, $path)
            $br.Dispose(); $path.Dispose()
            $tc = $script:C_ACCENT
        }
        else { $tc = $script:C_TEXT }
        $name = [System.IO.Path]::GetFileName($full)
        $dir = [System.IO.Path]::GetDirectoryName($full)
        $f1 = New-Font 9.5
        $f2 = New-Font 8.5
        $b1 = New-Object System.Drawing.SolidBrush $tc
        $b2 = New-Object System.Drawing.SolidBrush $script:C_FAINT
        $g.DrawString($name, $f1, $b1, ($rect.X + 10), ($rect.Y + 4))
        $w1 = [int]$g.MeasureString($name, $f1).Width
        $g.DrawString($dir, $f2, $b2, ($rect.X + 10 + $w1 + 8), ($rect.Y + 6))
        $b1.Dispose(); $b2.Dispose(); $f1.Dispose(); $f2.Dispose()
    } catch { }
})
$fieldList.Controls.Add($lst)

$lbEmpty = New-Label '把音频 / 视频文件拖到这里，或点右侧「添加文件」' 0 0 0 -size 9 -color '#A9B1BF'
$lbEmpty.AutoSize = $false
$lbEmpty.Size = Sz 548 24
$lbEmpty.TextAlign = 'MiddleCenter'
$lbEmpty.Location = Pt 6 50
$fieldList.Controls.Add($lbEmpty)
$lbEmpty.BringToFront()

$btnAdd = New-Btn $cardA '添加文件…' 588 44 136 28 -kind ghost
$btnAddDir = New-Btn $cardA '添加文件夹…' 588 78 136 28 -kind ghost
$btnRemove = New-Btn $cardA '移除选中' 588 112 136 28 -kind ghost
$btnClear = New-Btn $cardA '清空列表' 588 146 136 28 -kind quiet

# ---- 卡片② 输出设置 ----
$cardB = New-Card $form 20 268 740 164
Add-CardHeader $cardB '2' '输出设置' ''

$lblFmt = New-Label '格式' 16 52 0 -size 9 -color '#77808F'
$cardB.Controls.Add($lblFmt)
$fieldFmt = New-Field $cardB 60 44 226 30
$cmbFmt = New-Combo $fieldFmt
foreach ($k in $script:Formats.Keys) { [void]$cmbFmt.Items.Add($k) }
$cmbFmt.SelectedIndex = 0

$lblQ = New-Label '音质' 300 52 0 -size 9 -color '#77808F'
$cardB.Controls.Add($lblQ)
$fieldQ = New-Field $cardB 344 44 160 30
$cmbQ = New-Combo $fieldQ

$chkMeta = New-Object System.Windows.Forms.CheckBox
$chkMeta.Text = '保留标签 / 元数据'
$chkMeta.Location = Pt 524 50
$chkMeta.Size = Sz 200 22
$chkMeta.Font = New-Font 9.5
$chkMeta.ForeColor = $script:C_TEXT
$chkMeta.BackColor = [System.Drawing.Color]::Transparent
$chkMeta.Checked = $true
$cardB.Controls.Add($chkMeta)

$lblR = New-Label '采样率' 16 90 0 -size 9 -color '#77808F'
$cardB.Controls.Add($lblR)
$fieldR = New-Field $cardB 76 82 152 30
$cmbR = New-Combo $fieldR

$lblCH = New-Label '声道' 240 90 0 -size 9 -color '#77808F'
$cardB.Controls.Add($lblCH)
$fieldCH = New-Field $cardB 280 82 152 30
$cmbCH = New-Combo $fieldCH
foreach ($ch in @('保持原样','单声道 (mono)','立体声 (stereo)')) { [void]$cmbCH.Items.Add($ch) }
$cmbCH.SelectedIndex = 0

$chkOver = New-Object System.Windows.Forms.CheckBox
$chkOver.Text = '覆盖同名文件'
$chkOver.Location = Pt 524 88
$chkOver.Size = Sz 200 22
$chkOver.Font = New-Font 9.5
$chkOver.ForeColor = $script:C_TEXT
$chkOver.BackColor = [System.Drawing.Color]::Transparent
$cardB.Controls.Add($chkOver)

$lblOut = New-Label '输出到' 16 128 0 -size 9 -color '#77808F'
$cardB.Controls.Add($lblOut)
$fieldOut = New-Field $cardB 76 120 420 30
$txtOut = New-TextBox $fieldOut
$btnBrowse = New-Btn $cardB '浏览…' 508 120 80 30 -kind ghost
$btnDesktop = New-Btn $cardB '桌面' 596 120 64 30 -kind ghost

# ---- 卡片③ 日志 ----
$cardC = New-Card $form 20 444 740 140
Add-CardHeader $cardC '3' '转换日志' ''

$fieldLog = New-Field $cardC 16 36 708 56 8
$txtLog = New-Object System.Windows.Forms.TextBox
$txtLog.Location = Pt 8 6
$txtLog.Size = Sz 690 46
$txtLog.Multiline = $true
$txtLog.ScrollBars = 'Vertical'
$txtLog.ReadOnly = $true
$txtLog.BorderStyle = 'None'
$txtLog.BackColor = $script:C_CARD
$txtLog.ForeColor = $script:C_TEXT
$txtLog.Font = New-Font 8.5 'Regular' 'Consolas'
$fieldLog.Controls.Add($txtLog)

$pb = New-Bar $cardC 16 100 470 8
$lblStatus = New-Label '' 498 94 226 -size 8.5 -color '#77808F'
$cardC.Controls.Add($lblStatus)

# ---- 底部操作条 ----
$cardD = New-Card $form 20 592 1160 56
$btnStart = New-Btn $cardD '开始转换' 10 8 150 40 -kind primary -size 10 -Bold
$btnCancel = New-Btn $cardD '停止' 170 8 96 40 -kind ghost
$btnCancel.Enabled = $false
$btnOpen = New-Btn $cardD '打开输出目录' 276 8 130 40 -kind ghost
$btnUpd = New-Btn $cardD 'FFmpeg 引擎' 414 8 124 40 -kind ghost
$btnDiag = New-Btn $cardD '自检 / 修复' 546 8 124 40 -kind ghost
$btnGuide = New-Btn $cardD '使用指南' 678 8 98 40 -kind ghost
$btnSet = New-Btn $cardD '设置' 784 8 76 40 -kind ghost
$btnUnins = New-Btn $cardD '卸载' 868 8 72 40 -kind quiet

$lbVerFoot = New-Label '' 948 0 198 -size 8.5 -color '#9AA3B2'
$lbVerFoot.TextAlign = 'MiddleRight'
$lbVerFoot.AutoSize = $false
$lbVerFoot.Width = 198
$lbVerFoot.Height = 56
$cardD.Controls.Add($lbVerFoot)
$lbVerFoot.Location = Pt 948 0

$btnUpd.Add_Click({ Show-FFmpegUpdate })
$btnDiag.Add_Click({ Show-Diagnostics })
$btnGuide.Add_Click({ Show-Guide })
$btnSet.Add_Click({ Show-Settings })
$btnUnins.Add_Click({ Show-Uninstall })

# ---- 卡片④ 预览 ----
$cardP = New-Card $form 780 72 400 344
Add-CardHeader $cardP '4' '预览' '最多 60 秒'

$vidPanel = New-Object System.Windows.Forms.Panel
$vidPanel.Location = Pt 16 44
$vidPanel.Size = Sz 368 196
$vidPanel.BackColor = [System.Drawing.Color]::FromArgb(12, 14, 18)
$vidPanel.Tag = @{ r = 10 }
$vidPanel.Add_Resize({ param($s, $e) Set-Rounded $s 10 })
$cardP.Controls.Add($vidPanel)

$ax = $null
if ($script:Compiled) {
    try {
        $ax = New-Object AxWmpHost
        $ax.Location = Pt 0 0
        $ax.Size = Sz 368 196
        $vidPanel.Controls.Add($ax)
    }
    catch {
        $ax = $null
        $lbNoPrev = New-Label '内置播放器不可用，请用「系统播放器」' 16 90 336 -size 9 -color '#FF8A8A'
        $vidPanel.Controls.Add($lbNoPrev)
    }
}
if (-not $script:Compiled) {
    $lbNoPrev2 = New-Label '内置播放器不可用，请用「系统播放器」' 16 90 336 -size 9 -color '#FF8A8A'
    $vidPanel.Controls.Add($lbNoPrev2)
}

$lblPrev = New-Label '未选择文件' 16 246 368 -size 8.5 -color '#77808F'
$cardP.Controls.Add($lblPrev)

$btnPlay = New-Btn $cardP '预览 ▶' 16 270 100 30 -kind primary -size 9
$btnPause = New-Btn $cardP '暂停' 124 270 78 30 -kind ghost
$btnSysPlay = New-Btn $cardP '系统播放器' 210 270 174 30 -kind ghost

$pbPrev = New-Bar $cardP 16 310 368 6
$lblPrevHint = New-Label '60 秒上限；打不开的格式用「系统播放器」' 16 320 368 -size 8 -color '#9AA3B2'
$cardP.Controls.Add($lblPrevHint)

# ---- 卡片⑤ 文件信息 ----
$cardI = New-Card $form 780 428 400 152
Add-CardHeader $cardI '5' '文件信息' ''

$fieldInfo = New-Field $cardI 16 40 368 100 8
$txtInfo = New-Object System.Windows.Forms.TextBox
$txtInfo.Location = Pt 8 6
$txtInfo.Size = Sz 350 88
$txtInfo.Multiline = $true
$txtInfo.ScrollBars = 'None'
$txtInfo.ReadOnly = $true
$txtInfo.BorderStyle = 'None'
$txtInfo.BackColor = $script:C_CARD
$txtInfo.ForeColor = $script:C_TEXT
$txtInfo.Font = New-Font 8.5 'Regular' 'Consolas'
$fieldInfo.Controls.Add($txtInfo)

# ---------------------------------------------------------------- 逻辑
function Update-Log([string]$msg) {
    try {
        if ($txtLog.TextLength -gt 120000) { $txtLog.Clear() }
        $txtLog.AppendText($msg + "`r`n")
        $txtLog.SelectionStart = $txtLog.TextLength
        $txtLog.ScrollToCaret()
        [System.Windows.Forms.Application]::DoEvents()
    } catch { }
}

function Update-ControlsUI {
    if ($script:UpdatingUI) { return }
    $script:UpdatingUI = $true
    try {
        $key = [string]$cmbFmt.SelectedItem
        if (-not $key -or -not $script:Formats.Contains($key)) { return }
        $f = $script:Formats[$key]
        $keepQ = [string]$cmbQ.SelectedItem
        $keepR = [string]$cmbR.SelectedItem
        $cmbQ.Items.Clear()
        $cmbR.Items.Clear()

        if ($f.kind -eq 'video') {
            $lblQ.Text = '画质'
            $lblR.Text = '分辨率'
            foreach ($q in @('高质量','标准','小体积')) { [void]$cmbQ.Items.Add($q) }
            foreach ($r in $script:Resolutions) { [void]$cmbR.Items.Add($r) }
            if ($cmbQ.Items.Contains($keepQ)) { $cmbQ.SelectedIndex = $cmbQ.Items.IndexOf($keepQ) } else { $cmbQ.SelectedIndex = 1 }
            if ($cmbR.Items.Contains($keepR)) { $cmbR.SelectedIndex = $cmbR.Items.IndexOf($keepR) } else { $cmbR.SelectedIndex = 0 }
        }
        else {
            $lblQ.Text = '音质'
            $lblR.Text = '采样率'
            if ($f.lossy) {
                foreach ($q in @('96 kbps','128 kbps','192 kbps','256 kbps','320 kbps')) { [void]$cmbQ.Items.Add($q) }
                if ($cmbQ.Items.Contains($keepQ)) { $cmbQ.SelectedIndex = $cmbQ.Items.IndexOf($keepQ) } else { $cmbQ.SelectedIndex = 3 }
            }
            else {
                foreach ($q in @('默认','最高压缩')) { [void]$cmbQ.Items.Add($q) }
                if ($cmbQ.Items.Contains($keepQ)) { $cmbQ.SelectedIndex = $cmbQ.Items.IndexOf($keepQ) } else { $cmbQ.SelectedIndex = 0 }
            }
            foreach ($sr in $script:SampleRates) { [void]$cmbR.Items.Add($sr) }
            if ($cmbR.Items.Contains($keepR)) { $cmbR.SelectedIndex = $cmbR.Items.IndexOf($keepR) } else { $cmbR.SelectedIndex = 0 }
        }
    }
    finally { $script:UpdatingUI = $false }
}

function Set-Busy([bool]$b) {
    $script:Busy = $b
    $ctrls = @($lst, $btnAdd, $btnAddDir, $btnRemove, $btnClear,
               $cmbFmt, $cmbQ, $cmbR, $cmbCH, $txtOut, $btnBrowse, $btnDesktop,
               $chkOver, $chkMeta)
    foreach ($c in $ctrls) { $c.Enabled = (-not $b) }
    $btnStart.Enabled = (-not $b)
    $btnCancel.Enabled = $b
    [System.Windows.Forms.Application]::DoEvents()
}

function Add-Files([string[]]$paths) {
    $added = 0; $skip = 0
    foreach ($p in $paths) {
        if (-not $p) { continue }
        if (Test-Path -LiteralPath $p -PathType Container) {
            $found = Get-ChildItem -LiteralPath $p -Recurse -ErrorAction SilentlyContinue |
                     Where-Object { -not $_.PSIsContainer -and ($script:MediaExt -contains $_.Extension.ToLower()) }
            foreach ($fc in $found) {
                if (-not $lst.Items.Contains($fc.FullName)) { [void]$lst.Items.Add($fc.FullName); $added++ } else { $skip++ }
            }
        }
        elseif (Test-Path -LiteralPath $p) {
            if (-not $lst.Items.Contains($p)) { [void]$lst.Items.Add($p); $added++ } else { $skip++ }
        }
    }
    $lbEmpty.Visible = ($lst.Items.Count -eq 0)
    if ($added -gt 0) { Update-Log ("已加入 {0} 个文件。" -f $added) }
    if ($added -eq 0 -and $skip -gt 0) { Update-Log '这些文件已经在列表里了。' }
    if ($added -eq 0 -and $skip -eq 0) { Update-Log '没有找到可用的媒体文件。' }
}

function Update-Info([string]$path) {
    $txtInfo.Text = ''
    if (-not $path) { return }
    try {
        $size = (Get-Item -LiteralPath $path).Length
        $head = @(('文件：' + (Split-Path $path -Leaf)), ('大小：{0:N2} MB' -f ($size / 1MB)), '')
        if (-not $script:ffmpeg) { $txtInfo.Text = ($head -join "`r`n"); return }

        $psi = New-Object System.Diagnostics.ProcessStartInfo
        $psi.FileName = $script:ffmpeg
        $psi.Arguments = '-hide_banner -i "' + $path + '"'
        $psi.UseShellExecute = $false
        $psi.RedirectStandardError = $true
        $psi.RedirectStandardOutput = $true
        $psi.CreateNoWindow = $true
        try { $psi.StandardErrorEncoding = [System.Text.Encoding]::UTF8 } catch { }
        $proc = [System.Diagnostics.Process]::Start($psi)
        $err = $proc.StandardError.ReadToEnd()
        [void]$proc.WaitForExit(5000)

        $lines = New-Object System.Collections.Generic.List[string]
        foreach ($l in $head) { $lines.Add($l) }
        $extra = 0
        foreach ($ln in ($err -split "`r?`n")) {
            if ($ln -match '^\s*(Duration:|Stream #0:)' -or $ln -match '^\s+(title|artist|album)\s+') {
                $one = $ln.Trim() -replace '\s+', ' '
                if ($one.Length -gt 54) { $one = $one.Substring(0, 54) + '…' }
                $lines.Add($one)
                $extra++
                if ($extra -ge 5) { break }
            }
        }
        if ($extra -eq 0) { $lines.Add('（读不到媒体信息，可能不是音视频文件）') }
        $txtInfo.Text = ($lines -join "`r`n")
    }
    catch { $txtInfo.Text = '读取信息失败：' + $_.Exception.Message }
}

function Load-Preview([string]$path) {
    $script:PreviewPath = $path
    $script:PreviewLimited = $false
    $pbPrev.Value = 0
    if (-not $script:WmpOk) {
        $lblPrev.Text = '内置播放器不可用，请点「系统播放器」'
        return
    }
    try {
        $script:Wmp.controls.stop()
        $script:Wmp.settings.autoStart = $true
        $script:Wmp.URL = $path
        $lblPrev.Text = '已加载：' + (Split-Path $path -Leaf)
    }
    catch { $lblPrev.Text = '无法加载，请用系统播放器' }
}

# ---- 添加文件 ----
$btnAdd.Add_Click({
    $dlg = New-Object System.Windows.Forms.OpenFileDialog
    $dlg.Title = '选择要转换的音频 / 视频文件'
    $dlg.Multiselect = $true
    $dlg.Filter = '媒体文件|*.mp3;*.wav;*.flac;*.m4a;*.aac;*.ogg;*.opus;*.wma;*.aiff;*.aif;*.mp4;*.mkv;*.mov;*.avi;*.flv;*.webm;*.wmv;*.ts;*.m4v|所有文件|*.*'
    if ($dlg.ShowDialog() -eq 'OK') { Add-Files $dlg.FileNames }
})

$btnAddDir.Add_Click({
    $dlg = New-Object System.Windows.Forms.FolderBrowserDialog
    $dlg.Description = '选择文件夹（会自动收集其中的音频 / 视频文件）'
    if ($dlg.ShowDialog() -eq 'OK') { Add-Files @($dlg.SelectedPath) }
})

$btnRemove.Add_Click({
    $sel = @($lst.SelectedItems)
    foreach ($s in $sel) { $lst.Items.Remove($s) }
    $lbEmpty.Visible = ($lst.Items.Count -eq 0)
})
$btnClear.Add_Click({ $lst.Items.Clear(); $lbEmpty.Visible = $true; Update-Log '列表已清空。' })

# ---- 拖放 ----
$form.Add_DragEnter({ param($s, $e) if ($e.Data.GetDataPresent([Windows.Forms.DataFormats]::FileDrop)) { $e.Effect = 'Copy' } })
$form.Add_DragDrop({ param($s, $e) Add-Files ([string[]]$e.Data.GetData([Windows.Forms.DataFormats]::FileDrop)) })
$lst.Add_DragEnter({ param($s, $e) if ($e.Data.GetDataPresent([Windows.Forms.DataFormats]::FileDrop)) { $e.Effect = 'Copy' } })
$lst.Add_DragDrop({ param($s, $e) Add-Files ([string[]]$e.Data.GetData([Windows.Forms.DataFormats]::FileDrop)) })

# ---- 格式切换 / 选中文件 ----
$cmbFmt.Add_SelectedIndexChanged({ Update-ControlsUI })

$lst.Add_SelectedIndexChanged({
    $sel = $lst.SelectedItem
    if (-not $sel) { $lblPrev.Text = '未选择文件'; return }
    $path = [string]$sel
    $lblPrev.Text = '已选中：' + (Split-Path $path -Leaf) + '（点「预览」播放）'
    if (-not $script:Busy) { Update-Info $path }
})

# ---- 输出目录 ----
$btnBrowse.Add_Click({
    $dlg = New-Object System.Windows.Forms.FolderBrowserDialog
    $dlg.Description = '选择输出目录'
    if ($txtOut.Text.Trim() -and (Test-Path -LiteralPath $txtOut.Text.Trim())) { $dlg.SelectedPath = $txtOut.Text.Trim() }
    if ($dlg.ShowDialog() -eq 'OK') { $txtOut.Text = $dlg.SelectedPath }
})
$btnDesktop.Add_Click({ $txtOut.Text = [Environment]::GetFolderPath('Desktop') })

# ---- 打开输出目录 ----
$btnOpen.Add_Click({
    $dir = $txtOut.Text.Trim()
    if (-not $dir) {
        $first = $lst.Items | Select-Object -First 1
        if ($first) { $dir = Split-Path -Parent ([string]$first) }
    }
    if ($dir -and (Test-Path -LiteralPath $dir)) { Start-Process explorer.exe -ArgumentList "`"$dir`"" }
    else { [void][System.Windows.Forms.MessageBox]::Show('还没有可打开的输出目录。', '提示') }
})

# ---- 预览 ----
$btnPlay.Add_Click({
    $sel = $lst.SelectedItem
    if (-not $sel) { $sel = $lst.Items | Select-Object -First 1 }
    if (-not $sel) { [void][System.Windows.Forms.MessageBox]::Show('请先在左边选择要预览的文件。', '提示'); return }
    $path = [string]$sel
    if (-not $script:WmpOk) { Start-Process -FilePath $path; return }
    if ($script:PreviewPath -ne $path) { Load-Preview $path }
    try {
        $script:PreviewLimited = $false
        $script:PlayRetry = 0
        $script:Wmp.controls.currentPosition = 0
        $script:Wmp.controls.play()
        $pbPrev.Value = 0
        $script:PrevTimer.Start()
    }
    catch { $lblPrev.Text = '播放失败，请用系统播放器' }
})

$btnPause.Add_Click({
    if ($script:WmpOk) { try { $script:Wmp.controls.pause() } catch { } }
})

$btnSysPlay.Add_Click({
    $sel = $lst.SelectedItem
    if (-not $sel) { $sel = $lst.Items | Select-Object -First 1 }
    if ($sel) { Start-Process -FilePath ([string]$sel) }
})

# ---- 预览计时器 ----
$script:PrevTimer = New-Object System.Windows.Forms.Timer
$script:PrevTimer.Interval = 500
$script:PrevTimer.Add_Tick({
    if (-not $script:WmpOk) { return }
    try {
        $m = $script:Wmp
        # 首次点击播放时媒体可能还在加载，几秒内自动补按一次
        if ([int]$m.playState -ne 3 -and $script:PlayRetry -lt 8) {
            $script:PlayRetry++
            try { $m.controls.play() } catch { }
        }
        $pos = [double]$m.controls.currentPosition
        $dur = [double]$m.currentMedia.duration

        if (-not $script:PreviewLimited) {
            if ($dur -gt 0) {
                $lblPrev.Text = ('{0} / {1}' -f $m.controls.currentPositionString, $m.currentMedia.durationString)
                $cap = [math]::Min($dur, $script:PreviewLimit)
                if ($cap -gt 0) { $pbPrev.Value = [int][math]::Min(100, $pos / $cap * 100) }
            }
            if ($pos -ge $script:PreviewLimit) {
                $script:PreviewLimited = $true
                $m.controls.pause()
                $pbPrev.Value = 100
                $lblPrev.Text = ('已到 {0} 秒预览上限，完整内容请用「系统播放器」' -f $script:PreviewLimit)
            }
        }
    }
    catch { }
})

# ---- 停止 ----
$btnCancel.Add_Click({
    if ($script:Busy) {
        $script:Cancel = $true
        Update-Log '正在停止…'
    }
})

# ---- 开始转换 ----
$btnStart.Add_Click({
    if ($script:Busy) { return }
    if ($lst.Items.Count -eq 0) {
        [void][System.Windows.Forms.MessageBox]::Show('请先添加要转换的文件。', '提示')
        return
    }
    if (-not $script:ffmpeg) {
        [void][System.Windows.Forms.MessageBox]::Show("没有找到 ffmpeg.exe。`n`n点右下角「FFmpeg 引擎」可以直接下载，或把它放进程序目录的 bin 文件夹。", '缺少 FFmpeg')
        return
    }

    # 轻量化：先定好线程配额与编码器，整个批次沿用（失败才降级）
    $fmtKey = [string]$cmbFmt.SelectedItem
    $threads = Get-ThreadQuota
    $hw = ''
    if ($script:Formats[$fmtKey].kind -eq 'video') { $hw = Detect-HwEncoder }

    $f0 = $script:Formats[$fmtKey]
    $files = @($lst.Items | ForEach-Object { [string]$_ })
    $total = $files.Count
    $ok = 0; $bad = 0; $skip = 0
    $script:Cancel = $false
    Set-Busy $true
    $pb.Value = 0
    Update-Log ''
    Update-Log ('==== 开始转换 · {0} · 共 {1} 个文件 ====' -f (Get-Date).ToString('yyyy-MM-dd HH:mm:ss'), $total)
    if ($f0.kind -eq 'video') {
        Update-Log ('输出格式：{0} / 画质：{1} / 分辨率：{2} / 声道：{3}' -f $fmtKey, $cmbQ.SelectedItem, $cmbR.SelectedItem, $cmbCH.SelectedItem)
    }
    else {
        Update-Log ('输出格式：{0} / 音质：{1} / 采样率：{2} / 声道：{3}' -f $fmtKey, $cmbQ.SelectedItem, $cmbR.SelectedItem, $cmbCH.SelectedItem)
    }
    $hwText = 'CPU（libx264/libvpx）'
    if ($hw) { $hwText = '显卡（' + $hw + '）' }
    $thText = '自动'
    if ($threads -gt 0) { $thText = [string]$threads + ' 线程' }
    $prText = '正常'
    if ($script:Cfg.LowPower) { $prText = '低于正常' }
    Update-Log ('性能：编码 {0} / 线程 {1} / 优先级 {2}' -f $hwText, $thText, $prText)

    for ($i = 0; $i -lt $total; $i++) {
        if ($script:Cancel) { Update-Log '已取消剩余任务。'; break }
        $in = $files[$i]
        $lblStatus.Text = ('{0} / {1}' -f ($i + 1), $total)
        $pb.Value = 0
        [System.Windows.Forms.Application]::DoEvents()

        try {
            $outDir = $txtOut.Text.Trim()
            if (-not $outDir) { $outDir = Split-Path -Parent $in }
            if (-not (Test-Path -LiteralPath $outDir)) { New-Item -ItemType Directory -Force -Path $outDir | Out-Null }

            $f = $script:Formats[$fmtKey]
            $base = [System.IO.Path]::GetFileNameWithoutExtension($in)
            $out = Join-Path $outDir ($base + '.' + $f.ext)
            if ($out -eq $in) { $out = Join-Path $outDir ($base + '_converted.' + $f.ext) }
            if (-not $chkOver.Checked) {
                $k = 1
                while (Test-Path -LiteralPath $out) {
                    $out = Join-Path $outDir ('{0} ({1}).{2}' -f $base, $k, $f.ext)
                    $k++
                }
            }

            Update-Log ''
            Update-Log ('▶ [{0}/{1}] {2}' -f ($i + 1), $total, (Split-Path -Leaf $in))

            $argStr = Build-ArgString -InFile $in -OutFile $out -FmtKey $fmtKey `
                        -Quality ([string]$cmbQ.SelectedItem) -RateOrRes ([string]$cmbR.SelectedItem) `
                        -Channels ([string]$cmbCH.SelectedItem) -Overwrite $chkOver.Checked -Meta $chkMeta.Checked `
                        -Threads $threads -HwEnc $hw

            $durSec = Get-DurationSec $in
            $r = Invoke-FFmpegConvert -argStr $argStr -dur $durSec -belowNormal $script:Cfg.LowPower

            # 显卡编码失败（驱动/型号不支持等）→ 自动退回 CPU 再跑一次
            if ($r.Code -ne 0 -and -not $script:Cancel -and $hw) {
                Update-Log ('  显卡编码（' + $hw + '）失败，自动改用 CPU 重试…')
                $script:HwEnc = ''
                $script:HwTested = $true
                $hw = ''
                $argStr = Build-ArgString -InFile $in -OutFile $out -FmtKey $fmtKey `
                            -Quality ([string]$cmbQ.SelectedItem) -RateOrRes ([string]$cmbR.SelectedItem) `
                            -Channels ([string]$cmbCH.SelectedItem) -Overwrite $chkOver.Checked -Meta $chkMeta.Checked `
                            -Threads $threads -HwEnc ''
                $r = Invoke-FFmpegConvert -argStr $argStr -dur $durSec -belowNormal $script:Cfg.LowPower
            }

            $code = $r.Code
            if ($code -ne 0 -and -not $script:Cancel) {
                $errLines = @($r.Err -split "`r?`n" | Where-Object { $_.Trim().Length -gt 0 })
                $n = $errLines.Count
                if ($n -gt 0) {
                    $from = 0
                    if ($n -gt 6) { $from = $n - 6 }
                    for ($q = $from; $q -lt $n; $q++) { Update-Log ('  ' + $errLines[$q].Trim()) }
                }
            }
            if ($code -eq 0 -and (Test-Path -LiteralPath $out)) {
                $ok++
                $pb.Value = 100
                $sizeMB = [math]::Round((Get-Item -LiteralPath $out).Length / 1MB, 2)
                Update-Log ('  ✔ 完成：{0}（{1} MB）' -f (Split-Path -Leaf $out), $sizeMB)
            }
            elseif ($script:Cancel) {
                $skip++
                Update-Log '  ■ 已中断'
            }
            else {
                $bad++
                Update-Log ('  ✘ 失败（ffmpeg 返回码 {0}）' -f $code)
            }
        }
        catch {
            $bad++
            Update-Log ('  ✘ 出错：' + $_.Exception.Message)
        }
        [System.Windows.Forms.Application]::DoEvents()
    }

    Set-Busy $false
    $pb.Value = 0
    $lblStatus.Text = ''
    $summary = "转换结束：成功 $ok 个，失败 $bad 个"
    if ($skip) { $summary = $summary + "，中断 $skip 个" }
    $summary = $summary + '。'
    Update-Log ''
    Update-Log "==== $summary ===="
    if ($form.Visible) {
        [void][System.Windows.Forms.MessageBox]::Show($summary, '完成')
    }
    elseif ($script:Cfg.Notify) {
        try { $script:Tray.ShowBalloonTip(4000, '转换完成', $summary, 'Info') } catch { }
    }
})

# ---------------------------------------------------------------- 托盘 / 后台运行
$script:Cfg = Load-Cfg
$script:RealExit = $false
$script:Tray = New-Object System.Windows.Forms.NotifyIcon
try {
    if ($form.Icon) { $script:Tray.Icon = $form.Icon }
    else { $script:Tray.Icon = [System.Drawing.SystemIcons]::Application }
} catch { $script:Tray.Icon = [System.Drawing.SystemIcons]::Application }
$script:Tray.Text = 'FFmpeg 转换器'
$script:Tray.Visible = $true

$trayMenu = New-Object System.Windows.Forms.ContextMenuStrip
$miShow = $trayMenu.Items.Add('显示主界面')
$miOut = $trayMenu.Items.Add('打开输出目录')
$miUpd = $trayMenu.Items.Add('检查软件更新')
[void]$trayMenu.Items.Add('-')
$miExit = $trayMenu.Items.Add('退出程序')
$script:Tray.ContextMenuStrip = $trayMenu

$miShow.Add_Click({ Show-MainWindow })
$script:Tray.Add_DoubleClick({ Show-MainWindow })
$miUpd.Add_Click({ Check-AppUpdate $true })
$miOut.Add_Click({
    $d = $txtOut.Text.Trim()
    if (-not $d -or -not (Test-Path -LiteralPath $d)) { $d = [Environment]::GetFolderPath('Desktop') }
    try { Start-Process explorer.exe -ArgumentList ('"' + $d + '"') } catch { }
})
$miExit.Add_Click({ $script:RealExit = $true; $form.Close() })

$form.Add_FormClosing({
    param($s, $e)
    if ($script:RealExit) { return }
    if ($script:Cfg.MinToTray) {
        $e.Cancel = $true
        Hide-ToTray
        Update-Log '窗口已收进托盘，程序仍在后台（托盘图标右键可退出）'
        return
    }
    if ($script:Busy) {
        $r = [System.Windows.Forms.MessageBox]::Show('正在转换，现在退出会中断任务。确定退出吗？', '退出 FFmpeg 转换器', 'YesNo', 'Warning')
        if ($r -ne 'Yes') { $e.Cancel = $true }
    }
})

# ---------------------------------------------------------------- 启动
$form.Add_Shown({
    Set-Cue $txtOut '留空 = 与源文件同目录'
    $script:ffmpeg = Find-FFmpeg
    Update-ControlsUI
    $form.ActiveControl = $lst
    if ($lst.SelectedItem) { Update-Info ([string]$lst.SelectedItem) }

    if ($ax) {
        try {
            $script:Wmp = $ax.Media
            $script:Wmp.uiMode = 'none'
            $script:Wmp.settings.volume = 80
            $script:Wmp.settings.autoStart = $false
            $script:WmpOk = $true
        }
        catch {
            $script:WmpOk = $false
            $lblPrev.Text = '内部播放器初始化失败'
        }
    }

    Update-Log ('界面：DPI ' + $script:DpiMode + ' · 屏幕 ' + $script:ScreenInfo)
    if ($script:IsOldPS) {
        Update-Log ('提示：检测到 PowerShell ' + $script:PSVer.ToString() + '（旧系统自带）。程序可用，装 WMF 5.1 后体验更好。')
    }

    if ($script:ffmpeg) {
        $ver = (& $script:ffmpeg -hide_banner -version 2>&1 | Select-Object -First 1)
        $lblVer.Text = '● FFmpeg 已就绪'
        $verStr = [string]$ver
        $foot = '引擎'
        $dm = [regex]::Match($verStr, 'ffmpeg version ([^\s]+)')
        if ($dm.Success) {
            $tv = $dm.Groups[1].Value
            if ($tv.Length -gt 16) { $tv = $tv.Substring(0, 16) }
            $foot = $foot + ' ' + $tv
        }
        if ($verStr -match 'full[_-]?build') { $foot = $foot + ' · full' }
        $lbVerFoot.Text = $foot
        $lbVerFoot.ForeColor = $script:C_FAINT
        Update-Log ('FFmpeg：' + $script:ffmpeg)
        Update-Log ('版本：' + $ver)
    }
    else {
        $lblVer.Text = '● 未找到 FFmpeg'
        $lbVerFoot.Text = '引擎 未找到'
        $lblVer.ForeColor = $script:C_BAD
        Update-Log '✘ 没有找到 ffmpeg.exe —— 点下面「FFmpeg 引擎」可以直接下载安装。'
        Update-Log '用法：添加文件 → 选输出格式和画质/音质 → 开始转换；右侧可以预览前 60 秒。'
        $r = [System.Windows.Forms.MessageBox]::Show("没有检测到 ffmpeg 引擎。`n`n现在联网下载一个吗？（约 40 MB，装好就能用）", '需要 FFmpeg 引擎', 'YesNo', 'Question')
        if ($r -eq 'Yes') { Show-FFmpegUpdate }
        Start-FirstRunGuide
        return
    }
    Update-Log '用法：添加文件 → 选输出格式和画质/音质 → 开始转换；右侧可以预览前 60 秒。'
    Start-FirstRunGuide
    $txtLog.SelectionStart = 0
    $txtLog.ScrollToCaret()
})

$form.Add_FormClosed({
    try {
        $dir = Get-LogDir
        $p = Join-Path $dir ('会话日志_' + (Get-Date).ToString('yyyyMMdd_HHmmss') + '.txt')
        $eng = '无'
        if ($script:ffmpeg) { $eng = $script:ffmpeg }
        $head = "FFmpeg 格式转换器 · 会话日志`r`n" + (Get-Date).ToString('yyyy-MM-dd HH:mm:ss') + "`r`n程序：" + $script:AppDir + "`r`n引擎：" + $eng + "`r`n`r`n"
        [IO.File]::WriteAllText($p, $head + $txtLog.Text, (New-Object Text.UTF8Encoding($true)))
    } catch { }
})

# 安装后第一次打开：自动弹一次使用指南（安装器会放一个 .firstrun 标记）
function Start-FirstRunGuide {
    $flag = Join-Path $script:AppDir '.firstrun'
    if (-not (Test-Path -LiteralPath $flag)) { return }
    try { Remove-Item -LiteralPath $flag -Force -ErrorAction SilentlyContinue } catch { }
    $script:GuideTimer = New-Object System.Windows.Forms.Timer
    $script:GuideTimer.Interval = 700
    $script:GuideTimer.Add_Tick({
        $script:GuideTimer.Stop()
        try { Show-Guide }
        catch {
            try {
                $p = Join-Path $env:TEMP 'ffc_guide_err.txt'
                [IO.File]::AppendAllText($p, ((Get-Date).ToString() + ' ' + $_.Exception.ToString() + "`r`n"), (New-Object Text.UTF8Encoding($true)))
            } catch { }
        }
    })
    $script:GuideTimer.Start()
}

$form.Show()

# 启动时自动检查软件更新（有更新源且打开了开关才跑）
if ($script:Cfg.AutoUpd -and [string]$script:Cfg.UpdateSrc) {
    $script:AutoUpdTimer = New-Object System.Windows.Forms.Timer
    $script:AutoUpdTimer.Interval = 2600
    $script:AutoUpdTimer.Add_Tick({
        $script:AutoUpdTimer.Stop()
        try { Check-AppUpdate $false } catch { }
    })
    $script:AutoUpdTimer.Start()
}

# 命令行开关：转换器.ps1 -Update → 启动后直接查一次软件更新
if ($args -contains '-Update' -or $args -contains '/Update') {
    $script:UpdTimer = New-Object System.Windows.Forms.Timer
    $script:UpdTimer.Interval = 900
    $script:UpdTimer.Add_Tick({
        $script:UpdTimer.Stop()
        try { Check-AppUpdate $true } catch { }
    })
    $script:UpdTimer.Start()
}

[System.Windows.Forms.Application]::Run($form)

try {
    $script:Tray.Visible = $false
    $script:Tray.Dispose()
} catch { }

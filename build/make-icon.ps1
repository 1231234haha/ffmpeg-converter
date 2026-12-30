# 生成应用图标：多分辨率 .ico（16/20/24/32/40/48/64/128/256）+ 各尺寸预览 PNG
# 用法：powershell -ExecutionPolicy Bypass -File build\make-icon.ps1
# 设计：圆角蓝色渐变底 + 白色双向交换箭头；小尺寸自动加粗笔画、简化圆角。

$ErrorActionPreference = 'Stop'
Add-Type -ReferencedAssemblies 'System.Drawing' -TypeDefinition @'
using System;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.IO;
using System.Collections.Generic;

public static class IconGen
{
    static GraphicsPath Rounded(Rectangle r, int rad)
    {
        GraphicsPath p = new GraphicsPath();
        int d = rad * 2;
        if (d > r.Height) d = r.Height;
        if (d > r.Width)  d = r.Width;
        p.AddArc(r.X, r.Y, d, d, 180, 90);
        p.AddArc(r.Right - d, r.Y, d, d, 270, 90);
        p.AddArc(r.Right - d, r.Bottom - d, d, d, 0, 90);
        p.AddArc(r.X, r.Bottom - d, d, d, 90, 90);
        p.CloseFigure();
        return p;
    }

    static Bitmap Render(int s)
    {
        Bitmap bmp = new Bitmap(s, s, PixelFormat.Format32bppArgb);
        using (Graphics g = Graphics.FromImage(bmp))
        {
            g.SmoothingMode = SmoothingMode.AntiAlias;
            g.Clear(Color.Transparent);

            // 背景：45° 蓝渐变，圆角按尺寸缩放
            float ratio = s >= 48 ? 0.22f : 0.20f;
            int corner = (int)(s * ratio);
            Rectangle tile = new Rectangle(0, 0, s - 1, s - 1);
            using (LinearGradientBrush bg = new LinearGradientBrush(tile,
                ColorTranslator.FromHtml("#3D63DD"), ColorTranslator.FromHtml("#3355C9"), 45f))
            using (GraphicsPath tp = Rounded(tile, corner))
            {
                g.FillPath(bg, tp);
            }

            // 笔画：大尺寸 13/100，小尺寸 12/100；箭头头部按比例放大
            float w = s * (s >= 48 ? 0.13f : 0.12f);
            float pad = s * 0.15f;
            float head = s * 0.20f;
            Color white = Color.White;
            using (Pen pen = new Pen(white, w))
            {
                pen.StartCap = LineCap.Round;
                pen.EndCap = LineCap.Round;
                pen.LineJoin = LineJoin.Round;

                // 上箭头：→
                float barY1 = s * 0.38f;
                PointF a1 = new PointF(pad, barY1);
                PointF a2 = new PointF(s * 0.56f, barY1);
                g.DrawLine(pen, a1, a2);
                // 箭头头部（右）
                using (SolidBrush headB = new SolidBrush(white))
                {
                    PointF hR1 = new PointF(s * 0.56f, barY1 - head * 0.55f);
                    PointF hR2 = new PointF(s * 0.85f, barY1);
                    PointF hR3 = new PointF(s * 0.56f, barY1 + head * 0.55f);
                    g.FillPolygon(headB, new PointF[] { hR1, hR2, hR3 });
                }

                // 下箭头：←
                float barY2 = s * 0.64f;
                PointF b1 = new PointF(s * 0.44f, barY2);
                PointF b2 = new PointF(s - pad, barY2);
                g.DrawLine(pen, b1, b2);
                using (SolidBrush headB = new SolidBrush(white))
                {
                    PointF hL1 = new PointF(s * 0.44f, barY2 - head * 0.55f);
                    PointF hL2 = new PointF(s * 0.15f, barY2);
                    PointF hL3 = new PointF(s * 0.44f, barY2 + head * 0.55f);
                    g.FillPolygon(headB, new PointF[] { hL1, hL2, hL3 });
                }
            }
        }
        return bmp;
    }

    static byte[] PngBytes(Bitmap bmp)
    {
        using (MemoryStream ms = new MemoryStream())
        {
            bmp.Save(ms, ImageFormat.Png);
            return ms.ToArray();
        }
    }

    // 写多分辨率 ICO：PNG 内嵌（Vista 及以上原生支持）
    public static void WriteIco(string icoPath, int[] sizes)
    {
        List<byte[]> blobs = new List<byte[]>();
        List<int> dims = new List<int>();
        foreach (int s in sizes)
        {
            using (Bitmap bmp = Render(s))
            {
                blobs.Add(PngBytes(bmp));
                dims.Add(s);
            }
        }

        using (MemoryStream ms = new MemoryStream())
        using (BinaryWriter w = new BinaryWriter(ms))
        {
            w.Write((ushort)0);          // reserved
            w.Write((ushort)1);          // type: icon
            w.Write((ushort)blobs.Count);

            int dirSize = 6 + 16 * blobs.Count;
            int offset = dirSize;
            for (int i = 0; i < blobs.Count; i++)
            {
                int s = dims[i];
                w.Write((byte)(s >= 256 ? 0 : s));
                w.Write((byte)(s >= 256 ? 0 : s));
                w.Write((byte)0);        // palette
                w.Write((byte)0);        // reserved
                w.Write((ushort)1);      // planes
                w.Write((ushort)32);     // bpp
                w.Write((uint)blobs[i].Length);
                w.Write((uint)offset);
                offset += blobs[i].Length;
            }
            foreach (byte[] b in blobs) w.Write(b);
            File.WriteAllBytes(icoPath, ms.ToArray());
        }
    }

    public static void WritePng(string path, int s)
    {
        using (Bitmap bmp = Render(s))
        using (FileStream fs = File.Create(path))
        {
            bmp.Save(fs, ImageFormat.Png);
        }
    }
}
'@

$root = Split-Path -Parent $PSScriptRoot
$sizes = @(16, 20, 24, 32, 40, 48, 64, 128, 256)

$srcIco = Join-Path $root 'src\转换器.ico'
$pngDir = Join-Path $root 'docs\icon'
if (-not (Test-Path -LiteralPath $pngDir)) { New-Item -ItemType Directory -Path $pngDir -Force | Out-Null }

[IconGen]::WriteIco($srcIco, $sizes)
foreach ($s in $sizes) {
    [IconGen]::WritePng((Join-Path $pngDir ("icon-" + $s + ".png")), $s)
}

Write-Host ("已生成 " + $srcIco) -ForegroundColor Green
Get-ChildItem $pngDir -Filter *.png | ForEach-Object { Write-Host ("  " + $_.Name + "  " + [math]::Round($_.Length/1KB,1) + " KB") }

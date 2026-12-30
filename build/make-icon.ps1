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
using System.Runtime.InteropServices;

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

    // 32bpp BGRA DIB（BITMAPINFOHEADER + 像素 + AND 掩码），兼容所有 Windows 与 .NET 2.0 图标解码
    static byte[] DibBytes(Bitmap bmp)
    {
        int s = bmp.Width;
        Rectangle rect = new Rectangle(0, 0, s, s);
        BitmapData bd = bmp.LockBits(rect, ImageLockMode.ReadOnly, PixelFormat.Format32bppArgb);
        int stride = bd.Stride;
        byte[] px = new byte[stride * s];
        Marshal.Copy(bd.Scan0, px, 0, px.Length);
        bmp.UnlockBits(bd);

        using (MemoryStream ms = new MemoryStream())
        using (BinaryWriter w = new BinaryWriter(ms))
        {
            w.Write((uint)40);          // biSize
            w.Write((int)s);            // biWidth
            w.Write((int)s * 2);        // biHeight = 图像 + 掩码
            w.Write((ushort)1);         // biPlanes
            w.Write((ushort)32);        // biBitCount
            w.Write((uint)0);            // biCompression
            w.Write((uint)0);            // biSizeImage
            w.Write((int)0); w.Write((int)0);
            w.Write((uint)0); w.Write((uint)0);

            // 像素自下而上，BGRA
            for (int y = s - 1; y >= 0; y--)
            {
                for (int x = 0; x < s; x++)
                {
                    int i = y * stride + x * 4;
                    w.Write(px[i]); w.Write(px[i + 1]); w.Write(px[i + 2]); w.Write(px[i + 3]);
                }
            }

            // AND 掩码：每行按 4 字节对齐，全 0（32bpp 已带 alpha）
            int maskRow = (s + 31) / 32 * 4;
            w.Write(new byte[maskRow * s]);
            return ms.ToArray();
        }
    }

    // 写多分辨率 ICO：内嵌 32bpp BMP(DIB) 条目
    public static void WriteIco(string icoPath, int[] sizes)
    {
        List<byte[]> blobs = new List<byte[]>();
        List<int> dims = new List<int>();
        foreach (int s in sizes)
        {
            using (Bitmap bmp = Render(s))
            {
                blobs.Add(DibBytes(bmp));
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
                w.Write((ushort)32);      // bpp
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

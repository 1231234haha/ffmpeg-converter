using System;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.Drawing.Text;
using System.IO;
using System.Reflection;
using System.Text;
using System.Windows.Forms;
using System.Management;
using Microsoft.Win32;

[assembly: AssemblyVersion("2.5.0.0")]
[assembly: AssemblyFileVersion("2.5.0.0")]
[assembly: AssemblyTitle("FFmpeg 转换器 安装程序")]
[assembly: AssemblyProduct("FFmpeg 转换器")]

static class Pal
{
    public static readonly Color Bg = ColorTranslator.FromHtml("#F3F5F9");
    public static readonly Color Card = Color.White;
    public static readonly Color Line = ColorTranslator.FromHtml("#E4E8F0");
    public static readonly Color Text = ColorTranslator.FromHtml("#1B1F27");
    public static readonly Color Muted = ColorTranslator.FromHtml("#77808F");
    public static readonly Color Faint = ColorTranslator.FromHtml("#9AA3B2");
    public static readonly Color Accent = ColorTranslator.FromHtml("#3D63DD");
    public static readonly Color AccentH = ColorTranslator.FromHtml("#3355C9");
    public static readonly Color Accent2 = ColorTranslator.FromHtml("#EDF1FE");
    public static readonly Color Ok = ColorTranslator.FromHtml("#12A150");
    public static readonly Color Bad = ColorTranslator.FromHtml("#D92D20");
    public static readonly Color Field = ColorTranslator.FromHtml("#FBFCFE");
    public static readonly Color Disable = ColorTranslator.FromHtml("#F0F2F6");
}

static class Ux
{
    public static Font F(float px, FontStyle st)
    {
        try { return new Font("Microsoft YaHei UI", px, st, GraphicsUnit.Pixel); }
        catch
        {
            try { return new Font("Microsoft YaHei", px, st, GraphicsUnit.Pixel); }
            catch { return new Font("Microsoft Sans Serif", px, st, GraphicsUnit.Pixel); }
        }
    }

    public static GraphicsPath Round(Rectangle r, int rad)
    {
        GraphicsPath p = new GraphicsPath();
        if (rad <= 0 || r.Width <= 2 || r.Height <= 2) { p.AddRectangle(r); return p; }
        int d = rad * 2;
        if (d > r.Height) d = r.Height;
        if (d > r.Width) d = r.Width;
        p.AddArc(r.X, r.Y, d, d, 180, 90);
        p.AddArc(r.Right - d, r.Y, d, d, 270, 90);
        p.AddArc(r.Right - d, r.Bottom - d, d, d, 0, 90);
        p.AddArc(r.X, r.Bottom - d, d, d, 90, 90);
        p.CloseFigure();
        return p;
    }

    public static void Round(Control c, int rad)
    {
        if (c.Width < 2 || c.Height < 2) return;
        using (GraphicsPath p = Round(new Rectangle(0, 0, c.Width, c.Height), rad))
        {
            Region old = c.Region;
            c.Region = new Region(p);
            if (old != null) old.Dispose();
        }
    }
}

class Card : Panel
{
    public int Radius = 12;
    public Card()
    {
        SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.UserPaint, true);
        BackColor = Pal.Card;
    }
    protected override void OnPaint(PaintEventArgs e)
    {
        e.Graphics.Clear(Pal.Card);
        e.Graphics.SmoothingMode = SmoothingMode.AntiAlias;
        using (GraphicsPath p = Ux.Round(new Rectangle(0, 0, Width - 1, Height - 1), Radius))
        using (Pen pen = new Pen(Pal.Line))
        {
            e.Graphics.DrawPath(pen, p);
        }
    }
    protected override void OnResize(EventArgs e)
    {
        base.OnResize(e);
        Ux.Round(this, Radius);
    }
}

class Btn : Button
{
    public Color Bg, Fg, Hover;
    public bool Outline;
    public int Radius = 8;

    public Btn(string text, Color bg, Color fg, Color hover, bool outline)
    {
        Text = text;
        Bg = bg; Fg = fg; Hover = hover; Outline = outline;
        SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.UserPaint, true);
        FlatStyle = FlatStyle.Flat;
        FlatAppearance.BorderSize = 0;
        UseVisualStyleBackColor = false;
        BackColor = bg;
        ForeColor = fg;
        Cursor = Cursors.Hand;
        Font = Ux.F(13, FontStyle.Regular);
    }

    protected override void OnMouseEnter(EventArgs e) { base.OnMouseEnter(e); if (Enabled) BackColor = Hover; }
    protected override void OnMouseLeave(EventArgs e) { base.OnMouseLeave(e); if (Enabled) BackColor = Bg; }

    protected override void OnPaint(PaintEventArgs e)
    {
        e.Graphics.Clear(BackColor);
        e.Graphics.SmoothingMode = SmoothingMode.AntiAlias;
        if (Outline)
        {
            using (GraphicsPath p = Ux.Round(new Rectangle(0, 0, Width - 1, Height - 1), Radius))
            using (Pen pen = new Pen(Pal.Line))
            {
                e.Graphics.DrawPath(pen, p);
            }
        }
        TextRenderer.DrawText(e.Graphics, Text, Font, ClientRectangle, ForeColor,
            TextFormatFlags.HorizontalCenter | TextFormatFlags.VerticalCenter | TextFormatFlags.NoPadding);
    }

    protected override void OnResize(EventArgs e)
    {
        base.OnResize(e);
        Ux.Round(this, Radius);
    }
}

class SlimBar : Control
{
    public double Value = 0;
    public SlimBar()
    {
        SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.UserPaint, true);
        BackColor = Pal.Bg;
    }
    protected override void OnPaint(PaintEventArgs e)
    {
        e.Graphics.Clear(Pal.Bg);
        e.Graphics.SmoothingMode = SmoothingMode.AntiAlias;
        using (GraphicsPath p = Ux.Round(new Rectangle(0, 0, Width, Height), Height / 2))
        using (SolidBrush br = new SolidBrush(Pal.Line))
        {
            e.Graphics.FillPath(br, p);
        }
        int w = (int)(Width * (Value < 0 ? 0 : (Value > 1 ? 1 : Value)));
        if (w > 2)
        {
            using (GraphicsPath p = Ux.Round(new Rectangle(0, 0, w, Height), Height / 2))
            using (SolidBrush br = new SolidBrush(Pal.Accent))
            {
                e.Graphics.FillPath(br, p);
            }
        }
    }
}

// 覆盖安装确认框
class AskForm : Form
{
    public bool Accepted = false;

    public AskForm(string head, string body, string note, string okText)
    {
        AutoScaleMode = AutoScaleMode.None;
        FormBorderStyle = FormBorderStyle.FixedDialog;
        MaximizeBox = false;
        MinimizeBox = false;
        ShowInTaskbar = false;
        StartPosition = FormStartPosition.CenterParent;
        Text = "发现已安装的版本";
        ClientSize = new Size(480, 264);
        BackColor = Pal.Card;
        Font = Ux.F(13, FontStyle.Regular);
        DoubleBuffered = true;

        Label ic = new Label();
        ic.Text = "!";
        ic.TextAlign = ContentAlignment.MiddleCenter;
        ic.Font = Ux.F(19, FontStyle.Bold);
        ic.ForeColor = Color.White;
        ic.BackColor = Pal.Accent;
        ic.Bounds = new Rectangle(24, 24, 36, 36);
        ic.Resize += delegate { Ux.Round(ic, 18); };
        Controls.Add(ic);

        Label h = new Label();
        h.Text = head;
        h.Font = Ux.F(16, FontStyle.Bold);
        h.ForeColor = Pal.Text;
        h.AutoSize = true;
        h.Location = new Point(72, 26);
        Controls.Add(h);

        Label b = new Label();
        b.Text = body;
        b.Font = Ux.F(12, FontStyle.Regular);
        b.ForeColor = Pal.Muted;
        b.Bounds = new Rectangle(26, 76, 428, 100);
        Controls.Add(b);

        Label n = new Label();
        n.Text = note;
        n.Font = Ux.F(11, FontStyle.Regular);
        n.ForeColor = Pal.Faint;
        n.Bounds = new Rectangle(26, 180, 428, 22);
        Controls.Add(n);

        Btn cancel = new Btn("取消", Pal.Card, Pal.Text, Pal.Accent2, true);
        cancel.Bounds = new Rectangle(232, 212, 100, 38);
        cancel.Click += delegate { Accepted = false; Close(); };
        Controls.Add(cancel);

        Btn ok = new Btn(okText, Pal.Accent, Color.White, Pal.AccentH, false);
        ok.Bounds = new Rectangle(344, 212, 110, 38);
        ok.Font = Ux.F(13, FontStyle.Bold);
        ok.Click += delegate { Accepted = true; Close(); };
        Controls.Add(ok);
        AcceptButton = ok;
        CancelButton = cancel;

        Shown += delegate { ok.Focus(); };
    }

    [System.Runtime.InteropServices.DllImport("user32.dll")]
    static extern IntPtr GetDC(IntPtr h);
    [System.Runtime.InteropServices.DllImport("gdi32.dll")]
    static extern int GetDeviceCaps(IntPtr dc, int idx);
    [System.Runtime.InteropServices.DllImport("user32.dll")]
    static extern int ReleaseDC(IntPtr h, IntPtr dc);

    static float ScreenScale()
    {
        try
        {
            IntPtr dc = GetDC(IntPtr.Zero);
            int dpi = GetDeviceCaps(dc, 88);   // LOGPIXELSX
            ReleaseDC(IntPtr.Zero, dc);
            if (dpi <= 0) return 1f;
            return dpi / 96f;
        }
        catch { return 1f; }
    }

    protected override void OnLoad(EventArgs e)
    {
        base.OnLoad(e);
        float sc = ScreenScale();
        if (sc <= 1.01f) return;
        SuspendLayout();
        Scale(new SizeF(sc, sc));
        foreach (Control c in Controls) ScaleFonts(c, sc);
        ClientSize = new Size((int)(480 * sc), (int)(264 * sc));
        ResumeLayout(true);
    }

    // 只缩放字体（布局交给 AutoScaleMode.Dpi）
    static void ScaleFonts(Control c, float sc)
    {
        try
        {
            Font fo = c.Font;
            if (fo != null) c.Font = new Font(fo.FontFamily, fo.Size * sc, fo.Style, GraphicsUnit.Pixel);
        }
        catch { }
        foreach (Control cc in c.Controls) ScaleFonts(cc, sc);
    }
}

class SetupForm : Form
{
#if X86
    const string AppName = "FFmpeg 转换器 (32 位)";
    const string AppShort = "FFmpeg 转换器 (32 位)";
    const string RegKey = "FFmpegConverter32";
    const string DefaultSub = "FFmpeg转换器32";
    const string Title = "安装 FFmpeg 转换器 (32 位)";
    const string Chip = "32 位";
#else
    const string AppName = "FFmpeg 转换器";
    const string AppShort = "FFmpeg 转换器";
    const string RegKey = "FFmpegConverter";
    const string DefaultSub = "FFmpeg转换器";
    const string Title = "安装 FFmpeg 转换器";
    const string Chip = "64 位";
#endif

    const string Version = "2.5";

    Card cardA, cardB, cardF;
    TextBox txtDir;
    Panel fieldDir;
    CheckBox chkDesktop, chkStart, chkReadme, chkLaunch;
    SlimBar bar;
    Label lbStatus, lbPct, lbFinTitle, lbFinSub;
    Btn btnMain, btnQuit, btnReadme, btnLaunch;
    string installDir = "";
    bool installed = false;
    bool overwrite = false;
    bool askedOnce = false;
    Existing prior = null;

    public SetupForm()
    {
        AutoScaleMode = AutoScaleMode.None;
        Text = Title;
        ClientSize = new Size(700, 470);
        StartPosition = FormStartPosition.CenterScreen;
        FormBorderStyle = FormBorderStyle.FixedSingle;
        MaximizeBox = false;
        Font = Ux.F(13, FontStyle.Regular);
        BackColor = Pal.Bg;
        DoubleBuffered = true;

        // ---- 顶部 ----
        Label logo = new Label();
        logo.Text = "ff";
        logo.TextAlign = ContentAlignment.MiddleCenter;
        logo.Font = Ux.F(20, FontStyle.Bold);
        logo.ForeColor = Color.White;
        logo.BackColor = Pal.Accent;
        logo.Bounds = new Rectangle(22, 18, 40, 40);
        logo.Resize += delegate { Ux.Round(logo, 11); };
        Controls.Add(logo);

        Label t = new Label();
        t.Text = "FFmpeg 转换器";
        t.Font = Ux.F(21, FontStyle.Bold);
        t.ForeColor = Pal.Text;
        t.AutoSize = true;
        t.Location = new Point(74, 18);
        Controls.Add(t);

        Label s = new Label();
        s.Text = "音频 10 种 · 视频 5 种 · 60 秒预览 · Windows 7 及以上 · 免费";
        s.Font = Ux.F(11, FontStyle.Regular);
        s.ForeColor = Pal.Muted;
        s.AutoSize = true;
        s.Location = new Point(76, 48);
        Controls.Add(s);

        Label chip = new Label();
        chip.Text = Chip;
        chip.TextAlign = ContentAlignment.MiddleCenter;
        chip.Font = Ux.F(11, FontStyle.Bold);
        chip.ForeColor = Pal.Accent;
        chip.BackColor = Pal.Accent2;
        chip.Bounds = new Rectangle(604, 26, 74, 26);
        chip.Resize += delegate { Ux.Round(chip, 13); };
        Controls.Add(chip);

        // ---- 卡片①：安装位置 ----
        cardA = new Card();
        cardA.Bounds = new Rectangle(22, 78, 656, 118);
        Controls.Add(cardA);

        Label la = new Label();
        la.Text = "安装位置";
        la.Font = Ux.F(14, FontStyle.Bold);
        la.ForeColor = Pal.Text;
        la.AutoSize = true;
        la.Location = new Point(18, 16);
        cardA.Controls.Add(la);

        Label la2 = new Label();
        la2.Text = "只装给当前用户，不需要管理员权限";
        la2.Font = Ux.F(11, FontStyle.Regular);
        la2.ForeColor = Pal.Faint;
        la2.AutoSize = true;
        la2.Location = new Point(104, 19);
        cardA.Controls.Add(la2);

        fieldDir = new Panel();
        fieldDir.Bounds = new Rectangle(18, 52, 506, 34);
        fieldDir.BackColor = Pal.Card;
        fieldDir.Paint += delegate(object o, PaintEventArgs pe)
        {
            pe.Graphics.SmoothingMode = SmoothingMode.AntiAlias;
            using (GraphicsPath p = Ux.Round(new Rectangle(0, 0, fieldDir.Width - 1, fieldDir.Height - 1), 8))
            using (Pen pen = new Pen(Pal.Line))
            {
                pe.Graphics.DrawPath(pen, p);
            }
        };
        cardA.Controls.Add(fieldDir);

        txtDir = new TextBox();
        txtDir.BorderStyle = BorderStyle.None;
        txtDir.Font = Ux.F(13, FontStyle.Regular);
        txtDir.BackColor = Pal.Card;
        txtDir.Bounds = new Rectangle(12, 8, 482, 20);
        txtDir.Text = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Programs\\" + DefaultSub);
        fieldDir.Controls.Add(txtDir);

        Btn btnBrowse = new Btn("浏览…", Pal.Card, Pal.Text, Pal.Accent2, true);
        btnBrowse.Bounds = new Rectangle(536, 52, 100, 34);
        btnBrowse.Click += delegate
        {
            FolderBrowserDialog fb = new FolderBrowserDialog();
            fb.Description = "选择安装位置";
            try { fb.SelectedPath = txtDir.Text; } catch { }
            if (fb.ShowDialog(this) == DialogResult.OK) txtDir.Text = fb.SelectedPath;
        };
        cardA.Controls.Add(btnBrowse);

        // ---- 卡片②：安装选项 ----
        cardB = new Card();
        cardB.Bounds = new Rectangle(22, 208, 656, 150);
        Controls.Add(cardB);

        Label lb = new Label();
        lb.Text = "安装选项";
        lb.Font = Ux.F(14, FontStyle.Bold);
        lb.ForeColor = Pal.Text;
        lb.AutoSize = true;
        lb.Location = new Point(18, 16);
        cardB.Controls.Add(lb);

        chkDesktop = MakeCheck("创建桌面快捷方式", 18, 50);
        chkDesktop.Checked = true;
        cardB.Controls.Add(chkDesktop);

        chkStart = MakeCheck("在开始菜单放一个文件夹（含主程序 / 使用说明 / 卸载）", 18, 84);
        chkStart.Checked = true;
        cardB.Controls.Add(chkStart);

        chkReadme = MakeCheck("安装完成后打开使用说明", 18, 118);
        chkReadme.Checked = true;
        cardB.Controls.Add(chkReadme);

        chkLaunch = MakeCheck("安装完成后立即启动", 380, 50);
        cardB.Controls.Add(chkLaunch);

        Label tip = new Label();
        tip.Text = "装好后第一次打开会自动弹出「使用指南」";
        tip.Font = Ux.F(11, FontStyle.Regular);
        tip.ForeColor = Pal.Faint;
        tip.AutoSize = true;
        tip.Location = new Point(380, 86);
        cardB.Controls.Add(tip);

        // ---- 进度 ----
        lbStatus = new Label();
        lbStatus.Text = "准备就绪，点右下角「安装」。";
        lbStatus.Font = Ux.F(12, FontStyle.Regular);
        lbStatus.ForeColor = Pal.Muted;
        lbStatus.AutoSize = true;
        lbStatus.Location = new Point(24, 372);
        Controls.Add(lbStatus);

        bar = new SlimBar();
        bar.Bounds = new Rectangle(24, 396, 652, 6);
        Controls.Add(bar);

        // ---- 按钮 ----
        btnQuit = new Btn("退出", Pal.Card, Pal.Text, Pal.Accent2, true);
        btnQuit.Bounds = new Rectangle(430, 416, 110, 40);
        btnQuit.Click += delegate { Close(); };
        Controls.Add(btnQuit);

        btnMain = new Btn("安装", Pal.Accent, Color.White, Pal.AccentH, false);
        btnMain.Bounds = new Rectangle(556, 416, 120, 40);
        btnMain.Font = Ux.F(14, FontStyle.Bold);
        btnMain.Click += delegate { OnMain(); };
        Controls.Add(btnMain);
        AcceptButton = btnMain;

        btnReadme = new Btn("打开使用说明", Pal.Card, Pal.Text, Pal.Accent2, true);
        btnReadme.Bounds = new Rectangle(24, 416, 142, 40);
        btnReadme.Visible = false;
        btnReadme.Click += delegate { OpenReadme(); };
        Controls.Add(btnReadme);

        btnLaunch = new Btn("启动程序", Pal.Card, Pal.Text, Pal.Accent2, true);
        btnLaunch.Bounds = new Rectangle(176, 416, 122, 40);
        btnLaunch.Visible = false;
        btnLaunch.Click += delegate { LaunchApp(); };
        Controls.Add(btnLaunch);

        // ---- 完成卡片 ----
        cardF = new Card();
        cardF.Bounds = new Rectangle(22, 78, 656, 282);
        cardF.Visible = false;
        Controls.Add(cardF);
        BuildFinishCard();

        Shown += delegate
        {
            txtDir.SelectionStart = 0; txtDir.SelectionLength = 0;
            if (askedOnce) return;
            askedOnce = true;
            AskOverwrite(false);
        };
        ApplyDpi();
    }

    // ---- 已安装检测 ----
    class Existing
    {
        public bool Found;
        public string Version = "";
        public string Location = "";
        public bool Running;
    }

    static Existing DetectExisting()
    {
        Existing e = new Existing();
        try
        {
            using (RegistryKey k = Registry.CurrentUser.OpenSubKey("Software\\Microsoft\\Windows\\CurrentVersion\\Uninstall\\" + RegKey))
            {
                if (k != null)
                {
                    object v = k.GetValue("DisplayVersion");
                    object l = k.GetValue("InstallLocation");
                    if (v != null) e.Version = v.ToString();
                    if (l != null) e.Location = l.ToString();
                    e.Found = true;
                }
            }
        }
        catch { }

        if (!e.Found)
        {
            string d = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Programs\\" + DefaultSub);
            if (File.Exists(Path.Combine(d, "转换器.ps1")))
            {
                e.Found = true;
                e.Location = d;
            }
        }

        if (e.Found)
        {
            string probe = e.Location;
            if (probe == null || probe.Trim().Length < 3) probe = installDefault();
            if (!Directory.Exists(probe)) { e.Found = false; return e; }   // 目录没了 = 没真的装
            e.Location = probe;
            e.Running = IsRunning(probe);
        }
        return e;
    }

    static string installDefault()
    {
        return Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Programs\\" + DefaultSub);
    }

    static bool IsRunning(string dir)
    {
        try
        {
            using (ManagementObjectSearcher s = new ManagementObjectSearcher(
                "SELECT ProcessId, CommandLine FROM Win32_Process WHERE Name='powershell.exe' OR Name='pwsh.exe' OR Name='powershell_ise.exe'"))
            using (ManagementObjectCollection col = s.Get())
            {
                foreach (ManagementObject mo in col)
                {
                    object cl = mo["CommandLine"];
                    if (cl == null) continue;
                    string c = cl.ToString();
                    if (c.IndexOf(dir, StringComparison.OrdinalIgnoreCase) >= 0 &&
                        c.IndexOf("转换器.ps1", StringComparison.OrdinalIgnoreCase) >= 0) return true;
                }
            }
        }
        catch { }
        return false;
    }

    static int CloseRunning(string dir)
    {
        int n = 0;
        try
        {
            using (ManagementObjectSearcher s = new ManagementObjectSearcher(
                "SELECT ProcessId, CommandLine FROM Win32_Process WHERE Name='powershell.exe' OR Name='pwsh.exe' OR Name='powershell_ise.exe'"))
            using (ManagementObjectCollection col = s.Get())
            {
                foreach (ManagementObject mo in col)
                {
                    object cl = mo["CommandLine"];
                    if (cl == null) continue;
                    string c = cl.ToString();
                    if (c.IndexOf(dir, StringComparison.OrdinalIgnoreCase) < 0) continue;
                    if (c.IndexOf("转换器.ps1", StringComparison.OrdinalIgnoreCase) < 0) continue;
                    try
                    {
                        Process.GetProcessById(Convert.ToInt32(mo["ProcessId"])).Kill();
                        n++;
                    }
                    catch { }
                }
            }
        }
        catch { }
        if (n > 0)
        {
            for (int i = 0; i < 20; i++)
            {
                if (!IsRunning(dir)) break;
                System.Threading.Thread.Sleep(150);
                Application.DoEvents();
            }
        }
        return n;
    }

    // 启动时 / 点安装前都过一遍：有旧的就问要不要覆盖
    bool AskOverwrite(bool beforeInstall)
    {
        Existing ex = DetectExisting();
        prior = ex;
        if (!ex.Found) { overwrite = false; return true; }

        bool same = ex.Version.Length > 0 && ex.Version == Version;
        string head = same ? "已经装了相同版本 v" + Version : "已经装了旧版本 v" + (ex.Version.Length > 0 ? ex.Version : "未知");
        string body;
        if (same)
            body = "这台电脑上已经有 " + AppName + " v" + Version + "，位置：\n" + ex.Location +
                   "\n\n继续会用这个安装包覆盖现有文件；你的设置、日志和已转换的文件都保留。";
        else
            body = "这台电脑上装着 " + AppName + " v" + (ex.Version.Length > 0 ? ex.Version : "未知") + "，位置：\n" + ex.Location +
                   "\n\n这个安装包是 v" + Version + "，继续会覆盖升级；设置、日志和已转换的文件都保留。";
        string note = ex.Running
            ? "程序正在运行，覆盖前会自动关闭它，转换中的数据会中断。"
            : "建议先关掉正在转换的任务再覆盖。";

        using (AskForm dlg = new AskForm(head, body, note, same ? "覆盖安装" : "覆盖升级"))
        {
            dlg.ShowDialog(this);
            if (!dlg.Accepted)
            {
                if (!beforeInstall) Close();
                return false;
            }
        }

        overwrite = true;
        if (ex.Location.Length > 2) txtDir.Text = ex.Location;
        btnMain.Text = same ? "覆盖安装" : "覆盖升级";
        lbStatus.ForeColor = Pal.Accent;
        lbStatus.Text = same
            ? "将覆盖已安装的 v" + Version + "（设置与日志保留）。"
            : "将从 v" + (ex.Version.Length > 0 ? ex.Version : "旧版") + " 覆盖升级到 v" + Version + "。";
        return true;
    }

    [System.Runtime.InteropServices.DllImport("user32.dll")]
    static extern bool SetProcessDPIAware();

    public static void EnableDpi()
    {
        try { SetProcessDPIAware(); } catch { }
    }

    void ApplyDpi()
    {
        float f = 1f;
        try { using (Graphics g = CreateGraphics()) f = g.DpiX / 96f; }
        catch { f = 1f; }
        if (f <= 1.01f) return;
        SuspendLayout();
        Scale(new SizeF(f, f));
        ScaleFontTree(this, f);
        ClientSize = new Size((int)(700 * f), (int)(470 * f));
        ResumeLayout(true);
    }

    static void ScaleFontTree(Control parent, float f)
    {
        foreach (Control c in parent.Controls)
        {
            try
            {
                Font fo = c.Font;
                if (fo != null) c.Font = new Font(fo.FontFamily, fo.Size * f, fo.Style, GraphicsUnit.Pixel);
            }
            catch { }
            ScaleFontTree(c, f);
        }
    }

    CheckBox MakeCheck(string text, int x, int y)
    {
        CheckBox c = new CheckBox();
        c.Text = text;
        c.Font = Ux.F(12, FontStyle.Regular);
        c.ForeColor = Pal.Text;
        c.BackColor = Pal.Card;
        c.AutoSize = true;
        c.Location = new Point(x, y);
        return c;
    }

    RichTextBox rtFinish;

    void BuildFinishCard()
    {
        Label ok = new Label();
        ok.Text = "✔";
        ok.TextAlign = ContentAlignment.MiddleCenter;
        ok.Font = Ux.F(20, FontStyle.Bold);
        ok.ForeColor = Color.White;
        ok.BackColor = Pal.Ok;
        ok.Bounds = new Rectangle(18, 16, 34, 34);
        ok.Resize += delegate { Ux.Round(ok, 17); };
        cardF.Controls.Add(ok);

        Label t = new Label();
        t.Text = "安装完成，三步就能用";
        t.Font = Ux.F(16, FontStyle.Bold);
        t.ForeColor = Pal.Text;
        t.AutoSize = true;
        t.Location = new Point(62, 18);
        cardF.Controls.Add(t);
        lbFinTitle = t;

        Label t2 = new Label();
        t2.Text = "以后随时可以在程序左下角「使用指南」里再看一遍";
        t2.Font = Ux.F(11, FontStyle.Regular);
        t2.ForeColor = Pal.Faint;
        t2.AutoSize = true;
        t2.Location = new Point(62, 46);
        cardF.Controls.Add(t2);
        lbFinSub = t2;

        rtFinish = new RichTextBox();
        rtFinish.Bounds = new Rectangle(18, 76, 620, 190);
        rtFinish.ReadOnly = true;
        rtFinish.BorderStyle = BorderStyle.None;
        rtFinish.BackColor = Pal.Card;
        rtFinish.Font = Ux.F(13, FontStyle.Regular);
        rtFinish.ScrollBars = RichTextBoxScrollBars.None;
        cardF.Controls.Add(rtFinish);
    }

    void FillFinishText()
    {
        rtFinish.Clear();
        AddSeg("① 加文件", Pal.Accent, true, 13);
        AddSeg("　把文件或整个文件夹拖进窗口，或点「添加文件…」。\n", Pal.Text, false, 13);
        AddSeg("② 选格式", Pal.Accent, true, 13);
        AddSeg("　音频 10 种 / 视频 5 种，再选音质或画质即可。\n", Pal.Text, false, 13);
        AddSeg("③ 开始转换", Pal.Accent, true, 13);
        AddSeg("　点左下「开始转换」，结束后有成功 / 失败统计。\n\n", Pal.Text, false, 13);
        AddSeg("卸载入口：", Pal.Text, true, 13);
        AddSeg("程序左下角「卸载」按钮，或开始菜单「" + AppShort + "」文件夹里的卸载项，", Pal.Muted, false, 13);
        AddSeg("也可以在「设置 → 应用」里搜「" + AppName + "」。\n", Pal.Muted, false, 13);
        AddSeg("安装位置：", Pal.Text, true, 12);
        AddSeg(installDir, Pal.Faint, false, 12);
    }

    void AddSeg(string s, Color c, bool bold, float px)
    {
        rtFinish.SelectionStart = rtFinish.TextLength;
        rtFinish.SelectionFont = Ux.F(px, bold ? FontStyle.Bold : FontStyle.Regular);
        rtFinish.SelectionColor = c;
        rtFinish.AppendText(s);
    }

    void SetStatus(string msg, Color c)
    {
        lbStatus.Text = msg;
        lbStatus.ForeColor = c;
        Application.DoEvents();
    }

    void OnMain()
    {
        if (installed) { Close(); return; }
        DoInstall();
    }

    void DoInstall()
    {
        string dir = txtDir.Text.Trim().TrimEnd('\\');
        if (dir.Length < 3)
        {
            MessageBox.Show(this, "请先选一个安装位置。", Title, MessageBoxButtons.OK, MessageBoxIcon.Warning);
            return;
        }
        if (!CheckWritable(dir)) return;

        // 目录里已经有程序，又没确认过覆盖 → 再问一次
        if (!overwrite && File.Exists(Path.Combine(dir, "转换器.ps1")))
        {
            if (!AskOverwrite(true)) return;
            dir = txtDir.Text.Trim().TrimEnd('\\');
        }

        if (overwrite)
        {
            SetStatus("正在关闭已在运行的程序…", Pal.Muted);
            CloseRunning(dir);
        }

        btnMain.Enabled = false;
        btnQuit.Enabled = false;
        txtDir.ReadOnly = true;

        try
        {
            SetStatus("正在写入程序文件…", Pal.Muted);
            bar.Value = 0.2; bar.Invalidate();
            Application.DoEvents();
            InstallCore(dir, chkDesktop.Checked, chkStart.Checked);
            bar.Value = 1; bar.Invalidate();
            SetStatus("安装完成。", Pal.Ok);

            installDir = dir;
            installed = true;

            cardA.Visible = false;
            cardB.Visible = false;
            cardF.Visible = true;
            lbFinTitle.Text = overwrite ? "覆盖完成，已是最新 v" + Version : "安装完成，三步就能用";
            lbFinSub.Text = overwrite
                ? "原来的设置、日志和输出文件都保留着，直接接着用"
                : "以后随时可以在程序左下角「使用指南」里再看一遍";
            FillFinishText();
            btnMain.Enabled = true;
            btnMain.Text = "完成";
            btnQuit.Visible = false;
            btnReadme.Visible = true;
            btnLaunch.Visible = true;

            if (chkReadme.Checked) OpenReadme();
            if (chkLaunch.Checked) LaunchApp();
        }
        catch (Exception ex)
        {
            btnMain.Enabled = true;
            btnQuit.Enabled = true;
            txtDir.ReadOnly = false;
            bar.Value = 0; bar.Invalidate();
            SetStatus("安装失败，可以换个目录再试。", Pal.Bad);
            MessageBox.Show(this, "安装失败：\n\n" + ex.Message, Title, MessageBoxButtons.OK, MessageBoxIcon.Error);
        }
    }

    bool CheckWritable(string dir)
    {
        try
        {
            if (!Directory.Exists(dir)) Directory.CreateDirectory(dir);
            string probe = Path.Combine(dir, ".w" + Guid.NewGuid().ToString("N").Substring(0, 4));
            File.WriteAllText(probe, "1");
            File.Delete(probe);
            return true;
        }
        catch (Exception ex)
        {
            MessageBox.Show(this, "这个位置不能写入：\n\n" + dir + "\n\n" + ex.Message + "\n\n换一个目录试试（比如桌面上某个文件夹）。", Title, MessageBoxButtons.OK, MessageBoxIcon.Warning);
            return false;
        }
    }

    // 真正干活的部分：静默安装（/S）也走这里
    public static void InstallCore(string dir, bool mkDesktop, bool mkStart)
    {
        if (!Directory.Exists(dir)) Directory.CreateDirectory(dir);
        bool fresh = !File.Exists(Path.Combine(dir, "转换器.ps1"));   // 覆盖安装不再弹使用指南

        WriteRes(dir, "转换器.ps1", "f_app");
        WriteRes(dir, "使用说明.txt", "f_readme");
        WriteRes(dir, "启动转换器.bat", "f_bat");

        string unin = ReadText("f_uninstd");
        unin = unin.Replace("@@NAME@@", AppName).Replace("@@REG@@", RegKey);
        File.WriteAllText(Path.Combine(dir, "卸载.ps1"), unin, new UTF8Encoding(true));

        string iconPath = Path.Combine(dir, "转换器.ico");
        try { MakeIcon(iconPath); }
        catch { iconPath = ""; }

        if (fresh)
        {
            try { File.WriteAllText(Path.Combine(dir, ".firstrun"), "", new UTF8Encoding(false)); }
            catch { }
        }

        string ps = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.System), "WindowsPowerShell\\v1.0\\powershell.exe");
        if (!File.Exists(ps)) ps = "powershell.exe";
        string appArgs = "-NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File \"" + Path.Combine(dir, "转换器.ps1") + "\"";
        string iconLoc = iconPath.Length > 0 ? iconPath + ",0" : "";

        if (mkDesktop)
        {
            string desk = Environment.GetFolderPath(Environment.SpecialFolder.DesktopDirectory);
            MakeLink(Path.Combine(desk, AppShort + ".lnk"), ps, appArgs, dir, iconLoc, "");
        }

        if (mkStart)
        {
            string sm = Environment.GetFolderPath(Environment.SpecialFolder.Programs);
            string folder = Path.Combine(sm, AppName);
            if (!Directory.Exists(folder)) Directory.CreateDirectory(folder);
            MakeLink(Path.Combine(folder, AppName + ".lnk"), ps, appArgs, dir, iconLoc, "");
            MakeLink(Path.Combine(folder, "使用说明.lnk"), "notepad.exe", "\"" + Path.Combine(dir, "使用说明.txt") + "\"", dir, "", "");
            MakeLink(Path.Combine(folder, "卸载 " + AppName + ".lnk"), ps, "-NoProfile -ExecutionPolicy Bypass -File \"" + Path.Combine(dir, "卸载.ps1") + "\"", dir, iconLoc, "");
        }

        WriteRegistry(dir, iconPath);
    }

    static void WriteRes(string dir, string name, string res)
    {
        File.WriteAllBytes(Path.Combine(dir, name), ReadBytes(res));
    }

    string installDirOrInput()
    {
        return txtDir.Text.Trim().TrimEnd('\\');
    }

    static byte[] ReadBytes(string res)
    {
        Assembly asm = Assembly.GetExecutingAssembly();
        using (Stream s = asm.GetManifestResourceStream(res))
        {
            if (s == null) throw new Exception("缺少内嵌资源：" + res);
            MemoryStream ms = new MemoryStream();
            byte[] buf = new byte[8192];
            int n;
            while ((n = s.Read(buf, 0, buf.Length)) > 0) ms.Write(buf, 0, n);
            return ms.ToArray();
        }
    }

    static string ReadText(string res)
    {
        byte[] b = ReadBytes(res);
        string s = Encoding.UTF8.GetString(b);
        if (s.Length > 0 && s[0] == '\uFEFF') s = s.Substring(1);
        return s;
    }

    static void MakeIcon(string path)
    {
        Bitmap bmp = new Bitmap(64, 64);
        using (Graphics g = Graphics.FromImage(bmp))
        {
            g.SmoothingMode = SmoothingMode.AntiAlias;
            g.TextRenderingHint = TextRenderingHint.AntiAlias;
            g.Clear(Color.Transparent);
            using (GraphicsPath p = Ux.Round(new Rectangle(0, 0, 63, 63), 16))
            using (SolidBrush br = new SolidBrush(Pal.Accent))
            {
                g.FillPath(br, p);
            }
            using (Font f = Ux.F(30, FontStyle.Bold))
            using (SolidBrush w = new SolidBrush(Color.White))
            using (StringFormat sf = new StringFormat())
            {
                sf.Alignment = StringAlignment.Center;
                sf.LineAlignment = StringAlignment.Center;
                g.DrawString("ff", f, w, new RectangleF(0, 0, 64, 64), sf);
            }
        }
        IntPtr h = bmp.GetHicon();
        using (Icon ico = Icon.FromHandle(h))
        using (FileStream fs = File.Create(path))
        {
            ico.Save(fs);
        }
        bmp.Dispose();
    }

    static void MakeLink(string lnk, string target, string args, string workdir, string icon, string desc)
    {
        Type t = Type.GetTypeFromProgID("WScript.Shell");
        object sh = Activator.CreateInstance(t);
        object sc = t.InvokeMember("CreateShortcut", BindingFlags.InvokeMethod, null, sh, new object[] { lnk });
        Type sct = sc.GetType();
        sct.InvokeMember("TargetPath", BindingFlags.SetProperty, null, sc, new object[] { target });
        sct.InvokeMember("Arguments", BindingFlags.SetProperty, null, sc, new object[] { args });
        sct.InvokeMember("WorkingDirectory", BindingFlags.SetProperty, null, sc, new object[] { workdir });
        if (icon != null && icon.Length > 0) sct.InvokeMember("IconLocation", BindingFlags.SetProperty, null, sc, new object[] { icon });
        if (desc != null && desc.Length > 0) sct.InvokeMember("Description", BindingFlags.SetProperty, null, sc, new object[] { desc });
        sct.InvokeMember("Save", BindingFlags.InvokeMethod, null, sc, new object[] { });
    }

    static void WriteRegistry(string dir, string iconPath)
    {
        string key = "Software\\Microsoft\\Windows\\CurrentVersion\\Uninstall\\" + RegKey;
        using (RegistryKey k = Registry.CurrentUser.CreateSubKey(key))
        {
            string ps = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.System), "WindowsPowerShell\\v1.0\\powershell.exe");
            if (!File.Exists(ps)) ps = "powershell.exe";
            string un = "\"" + ps + "\" -NoProfile -ExecutionPolicy Bypass -File \"" + Path.Combine(dir, "卸载.ps1") + "\"";
            long sizeKb = 0;
            try
            {
                foreach (string f in Directory.GetFiles(dir))
                {
                    sizeKb += (new FileInfo(f).Length / 1024);
                }
            }
            catch { }
            k.SetValue("DisplayName", AppName);
            k.SetValue("DisplayVersion", Version);
            k.SetValue("Publisher", "本地免费工具");
            k.SetValue("InstallLocation", dir);
            k.SetValue("UninstallString", un);
            k.SetValue("QuietUninstallString", un + " -Silent");
            k.SetValue("DisplayIcon", (iconPath != null && iconPath.Length > 0) ? iconPath : ps);
            k.SetValue("EstimatedSize", (int)sizeKb, RegistryValueKind.DWord);
            k.SetValue("NoModify", 1, RegistryValueKind.DWord);
            k.SetValue("NoRepair", 1, RegistryValueKind.DWord);
            k.SetValue("InstallDate", DateTime.Now.ToString("yyyyMMdd"));
        }
    }

    void OpenReadme()
    {
        string p = Path.Combine(installDir.Length > 0 ? installDir : installDirOrInput(), "使用说明.txt");
        try
        {
            if (File.Exists(p)) Process.Start("notepad.exe", "\"" + p + "\"");
        }
        catch { }
    }

    void LaunchApp()
    {
        string dir = installDir.Length > 0 ? installDir : installDirOrInput();
        try { StartApp(dir); }
        catch (Exception ex)
        {
            MessageBox.Show(this, "启动失败：" + ex.Message, Title, MessageBoxButtons.OK, MessageBoxIcon.Error);
        }
    }

    public static void StartApp(string dir)
    {
        string ps = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.System), "WindowsPowerShell\\v1.0\\powershell.exe");
        if (!File.Exists(ps)) ps = "powershell.exe";
        Process.Start(ps, "-NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File \"" + Path.Combine(dir, "转换器.ps1") + "\"");
    }

    [STAThread]
    static void Main(string[] args)
    {
        // 静默安装：Setup.exe /S [/D=安装目录]
        bool silent = false;
        bool restart = false;
        string silentDir = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Programs\\" + DefaultSub);
        if (args != null)
        {
            foreach (string a in args)
            {
                if (a != null && a.Trim().Equals("/S", StringComparison.OrdinalIgnoreCase)) silent = true;
                if (a != null && a.Trim().Equals("/R", StringComparison.OrdinalIgnoreCase)) { silent = true; restart = true; }
                if (a != null && a.StartsWith("/D=", StringComparison.OrdinalIgnoreCase)) silentDir = a.Substring(3).Trim().Trim('"');
            }
        }

        Application.EnableVisualStyles();
        Application.SetCompatibleTextRenderingDefault(false);

        if (silent)
        {
            int code = 0;
            try
            {
                SetupForm.CloseRunning(silentDir);   // 静默覆盖也算覆盖：先关掉在跑的实例
                SetupForm.InstallCore(silentDir, true, true);
                if (restart)
                {
                    try { SetupForm.StartApp(silentDir); } catch { }
                }
            }
            catch { code = 1; }
            Environment.ExitCode = code;
            return;
        }

        SetupForm.EnableDpi();
        Application.Run(new SetupForm());
    }
}

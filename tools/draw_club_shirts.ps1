param([string]$Out)
$code = @'
using System;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
public static class Kit {
  static Color C(string h) { return ColorTranslator.FromHtml(h); }
  static PointF P(float x, float y) { return new PointF(x, y); }
  // name, pattern, body, second, trim, sleeves ("" = body), shorts, socks
  public static void Draw(string path, string pattern, string a, string b, string trim, string sleeve, string shorts, string socks) {
    int S = 480;
    using (var bmp = new Bitmap(S, S, PixelFormat.Format32bppArgb))
    using (var g = Graphics.FromImage(bmp)) {
      g.SmoothingMode = SmoothingMode.AntiAlias;
      var body = new GraphicsPath();
      body.AddLines(new[] { P(178,62), P(130,78), P(130,440), P(350,440), P(350,78), P(302,62) });
      body.AddBezier(P(302,62), P(290,108), P(190,108), P(178,62));
      body.CloseFigure();
      var left = new GraphicsPath(); left.AddPolygon(new[] { P(130,78), P(42,150), P(78,222), P(130,182) });
      var right = new GraphicsPath(); right.AddPolygon(new[] { P(350,78), P(438,150), P(402,222), P(350,182) });
      var shirt = new GraphicsPath(); shirt.AddPath(body, false); shirt.AddPath(left, false); shirt.AddPath(right, false);
      // soft shadow
      using (var m = new Matrix()) { var sh = (GraphicsPath)shirt.Clone(); m.Translate(6, 8); sh.Transform(m); using (var sb = new SolidBrush(Color.FromArgb(50, 0, 0, 0))) g.FillPath(sb, sh); }
      var A = C(a); var B = b == "" ? A : C(b);
      var region = new Region(body); region.Union(left); region.Union(right);
      g.Clip = region;
      using (var ba = new SolidBrush(A)) g.FillRectangle(ba, 0, 0, S, S);
      using (var bb = new SolidBrush(B)) {
        switch (pattern) {
          case "vstripes": for (int x = 130 - 10; x < 360; x += 44) g.FillRectangle(bb, x + 22, 0, 22, S); break;
          case "hoops": for (int y = 70; y < 450; y += 56) g.FillRectangle(bb, 0, y + 28, S, 28); break;
          case "halves": g.FillRectangle(bb, 240, 0, S, S); break;
          case "centerband": using (var tb = new SolidBrush(C(trim))) g.FillRectangle(tb, 196, 0, 88, S); g.FillRectangle(bb, 206, 0, 68, S); break;
          case "hband": g.FillRectangle(bb, 0, 200, S, 70); break;
          case "chestbands": g.FillRectangle(bb, 0, 170, S, 24); g.FillRectangle(bb, 0, 210, S, 24); break;
          case "sash": { var sp = new GraphicsPath(); sp.AddPolygon(new[] { P(300,40), P(370,40), P(170,460), P(100,460) }); g.FillPath(bb, sp); break; }
        }
      }
      if (sleeve != "") using (var sl = new SolidBrush(C(sleeve))) { g.FillPath(sl, left); g.FillPath(sl, right); }
      // trim: collar and cuffs
      if (trim != "" && pattern != "centerband") using (var tp = new Pen(C(trim), 12)) {
        g.DrawBezier(tp, P(302,62), P(290,108), P(190,108), P(178,62));
        g.DrawLine(tp, P(42,150), P(78,222)); g.DrawLine(tp, P(438,150), P(402,222));
      }
      // light from the left
      using (var shade = new LinearGradientBrush(new Rectangle(30, 0, 420, S), Color.FromArgb(40, 255, 255, 255), Color.FromArgb(45, 0, 0, 0), 0f)) g.FillRectangle(shade, 0, 0, S, S);
      g.ResetClip();
      using (var pen = new Pen(Color.FromArgb(150, 30, 30, 40), 4)) { pen.LineJoin = LineJoin.Round; g.DrawPath(pen, body); g.DrawPath(pen, left); g.DrawPath(pen, right); }
      Kit.Whole(path, bmp, shorts, socks, trim);
    }
  }

  // The whole kit on one card: the shirt, then the shorts and the socks
  // (their colours tell apart clubs whose shirts look alike).
  static void Whole(string path, Bitmap shirt, string shorts, string socks, string trim) {
    int W = 480, H = 600;
    using (var bmp = new Bitmap(W, H, PixelFormat.Format32bppArgb))
    using (var g = Graphics.FromImage(bmp)) {
      g.SmoothingMode = SmoothingMode.AntiAlias;
      g.InterpolationMode = InterpolationMode.HighQualityBicubic;
      using (var bg = new LinearGradientBrush(new Rectangle(0, 0, W, H), C("#E9EEF5"), C("#C9D3E0"), 90f)) g.FillRectangle(bg, 0, 0, W, H);
      var outline = new Pen(Color.FromArgb(150, 30, 30, 40), 3); outline.LineJoin = LineJoin.Round;
      // Socks: two legs under the shorts, a band at the top.
      foreach (var x in new[] { 176f, 264f }) {
        var leg = new RectangleF(x, 452, 40, 120);
        using (var sb = new SolidBrush(C(socks))) g.FillRectangle(sb, leg);
        using (var band = new SolidBrush(Color.FromArgb(60, 0, 0, 0))) g.FillRectangle(band, x, 452, 40, 12);
        g.DrawRectangle(outline, leg.X, leg.Y, leg.Width, leg.Height);
      }
      // Shorts.
      var sh = new GraphicsPath();
      sh.AddPolygon(new[] { P(150, 352), P(330, 352), P(342, 462), P(250, 462), P(240, 418), P(230, 462), P(138, 462) });
      using (var sb = new SolidBrush(C(shorts))) g.FillPath(sb, sh);
      if (trim != "") using (var tp = new Pen(C(trim), 6)) { g.DrawLine(tp, P(146, 362), P(138, 456)); g.DrawLine(tp, P(334, 362), P(342, 456)); }
      g.DrawPath(outline, sh);
      // The shirt above, a little smaller.
      g.DrawImage(shirt, new RectangleF(60, 0, 360, 360));
      bmp.Save(path, ImageFormat.Png);
    }
  }
}
'@
Add-Type -TypeDefinition $code -ReferencedAssemblies System.Drawing
$kits = @(
  'barcelona|vstripes|#004D98|#A50044|||#004D98|#004D98',
  'realmadrid|solid|#FFFFFF||#D4AF37||#FFFFFF|#FFFFFF',
  'juventus|vstripes|#FFFFFF|#111111|||#FFFFFF|#FFFFFF',
  'arsenal|solid|#DB0007||#FFFFFF|#FFFFFF|#FFFFFF|#FFFFFF',
  'dortmund|solid|#FDE100||#111111||#111111|#FDE100',
  'zamalek|chestbands|#FFFFFF|#D2122E|#D2122E||#FFFFFF|#FFFFFF',
  'galatasaray|halves|#FDB912|#A90432|||#A90432|#A90432',
  'alnassr|solid|#FFE100||#0033A0||#0033A0|#FFE100',
  'ajax|centerband|#FFFFFF|#D2122E|#D2122E||#FFFFFF|#FFFFFF',
  'boca|hband|#103F79|#F3B229|#F3B229||#103F79|#103F79',
  'celtic|hoops|#FFFFFF|#018749|||#FFFFFF|#FFFFFF',
  'inter|vstripes|#0068A8|#111111|||#111111|#111111',
  'milan|vstripes|#111111|#FB090B|||#FFFFFF|#111111',
  'mancity|solid|#6CABDD||#FFFFFF||#FFFFFF|#6CABDD',
  'chelsea|solid|#034694||#FFFFFF||#034694|#FFFFFF',
  'liverpool|solid|#C8102E||#F6EB61||#C8102E|#C8102E',
  'ahly|solid|#E30613||#FFFFFF||#FFFFFF|#E30613',
  'hilal|solid|#1F4FA0||#FFFFFF||#FFFFFF|#1F4FA0',
  'psg|centerband|#004170|#DA291C|#FFFFFF||#004170|#004170',
  'riverplate|sash|#FFFFFF|#E2001A|||#111111|#FFFFFF',
  'fenerbahce|vstripes|#163962|#FFED00|||#163962|#163962',
  'esperance|vstripes|#E2001A|#FFD700|||#E2001A|#E2001A',
  'raja|solid|#00843D||#FFFFFF||#00843D|#00843D',
  'ittihad|vstripes|#111111|#FFD100|||#111111|#111111',
  'flamengo|hoops|#C4161C|#111111|||#FFFFFF|#C4161C',
  'bayern|solid|#DC052D||#FFFFFF||#DC052D|#DC052D'
)
foreach ($k in $kits) {
  $f = $k.Split('|')
  [Kit]::Draw((Join-Path $Out ("kit_" + $f[0] + ".png")), $f[1], $f[2], $f[3], $f[4], $f[5], $f[6], $f[7])
}
"drew $($kits.Count)"

param([string]$Out)
$code = @'
using System;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
public static class Kit {
  static Color C(string h) { return ColorTranslator.FromHtml(h); }
  static PointF P(float x, float y) { return new PointF(x, y); }
  // name, pattern, body, second, trim, sleeves ("" = body)
  public static void Draw(string path, string pattern, string a, string b, string trim, string sleeve) {
    int S = 480;
    using (var bmp = new Bitmap(S, S, PixelFormat.Format32bppArgb))
    using (var g = Graphics.FromImage(bmp)) {
      g.SmoothingMode = SmoothingMode.AntiAlias;
      using (var bg = new LinearGradientBrush(new Rectangle(0, 0, S, S), C("#E9EEF5"), C("#C9D3E0"), 90f)) g.FillRectangle(bg, 0, 0, S, S);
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
      bmp.Save(path, ImageFormat.Png);
    }
  }
}
'@
Add-Type -TypeDefinition $code -ReferencedAssemblies System.Drawing
$kits = @(
  'barcelona|vstripes|#004D98|#A50044||',
  'realmadrid|solid|#FFFFFF||#D4AF37|',
  'juventus|vstripes|#FFFFFF|#111111||',
  'arsenal|solid|#DB0007||#FFFFFF|#FFFFFF',
  'dortmund|solid|#FDE100||#111111|',
  'zamalek|chestbands|#FFFFFF|#D2122E|#D2122E|',
  'galatasaray|halves|#FDB912|#A90432||',
  'alnassr|solid|#FFE100||#0033A0|',
  'ajax|centerband|#FFFFFF|#D2122E|#D2122E|',
  'boca|hband|#103F79|#F3B229|#F3B229|',
  'celtic|hoops|#FFFFFF|#018749||',
  'inter|vstripes|#0068A8|#111111||',
  'milan|vstripes|#111111|#FB090B||',
  'mancity|solid|#6CABDD||#FFFFFF|',
  'chelsea|solid|#034694||#FFFFFF|',
  'liverpool|solid|#C8102E||#F6EB61|',
  'ahly|solid|#E30613||#FFFFFF|',
  'hilal|solid|#1F4FA0||#FFFFFF|',
  'psg|centerband|#004170|#DA291C|#FFFFFF|',
  'riverplate|sash|#FFFFFF|#E2001A||',
  'fenerbahce|vstripes|#163962|#FFED00||',
  'esperance|vstripes|#E2001A|#FFD700||',
  'raja|solid|#00843D||#FFFFFF|',
  'ittihad|vstripes|#111111|#FFD100||',
  'flamengo|hoops|#C4161C|#111111||',
  'bayern|solid|#DC052D||#FFFFFF|'
)
foreach ($k in $kits) {
  $f = $k.Split('|')
  [Kit]::Draw((Join-Path $Out ("kit_" + $f[0] + ".png")), $f[1], $f[2], $f[3], $f[4], $f[5])
}
"drew $($kits.Count)"

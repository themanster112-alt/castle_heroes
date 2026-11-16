// Builds the app icon layers from assets/icon/icon_full.png (square artwork):
//   icon.png            1024 full artwork (web, legacy Android, stores)
//   icon_background.png 1024 blurred, enlarged artwork (adaptive background)
//   icon_foreground.png 1024 transparent, sharp artwork at 68% in a rounded
//                       square, inside Android's safe zone (adaptive foreground)
//   play_store_512.png  512 square for the Google Play listing
// Run: dart run tool/make_icons.dart, then dart run flutter_launcher_icons
import 'dart:io';
import 'dart:math';

import 'package:image/image.dart' as img;

void main() {
  final source = img.decodePng(File('assets/icon/icon_full.png').readAsBytesSync())!;
  final full = img.copyResize(source, width: 1024, height: 1024, interpolation: img.Interpolation.cubic);
  File('assets/icon/icon.png').writeAsBytesSync(img.encodePng(full));
  File('assets/icon/play_store_512.png').writeAsBytesSync(
    img.encodePng(img.copyResize(source, width: 512, height: 512, interpolation: img.Interpolation.cubic)),
  );

  // Background: the artwork enlarged and blurred, a little darker.
  final big = img.copyResize(source, width: 1300, height: 1300);
  final crop = img.copyCrop(big, x: 138, y: 138, width: 1024, height: 1024);
  final blurred = img.gaussianBlur(crop, radius: 24);
  img.adjustColor(blurred, brightness: .85);
  File('assets/icon/icon_background.png').writeAsBytesSync(img.encodePng(blurred));

  // Foreground: sharp artwork, 68% of the canvas, rounded corners.
  const size = 1024, inner = 696;
  final art = img.copyResize(source, width: inner, height: inner, interpolation: img.Interpolation.cubic);
  final fg = img.Image(width: size, height: size, numChannels: 4);
  const offset = (size - inner) ~/ 2, radius = 120.0;
  for (var y = 0; y < inner; y++) {
    for (var x = 0; x < inner; x++) {
      // Distance outside the rounded corner, for a soft 1.5 px edge.
      final cx = x < radius ? radius - x : (x > inner - radius ? x - (inner - radius) : 0.0);
      final cy = y < radius ? radius - y : (y > inner - radius ? y - (inner - radius) : 0.0);
      final d = sqrt(cx * cx + cy * cy) - radius;
      final alpha = d <= -1.5 ? 1.0 : (d >= 0 ? 0.0 : -d / 1.5);
      if (alpha == 0) continue;
      final p = art.getPixel(x, y);
      fg.setPixelRgba(x + offset, y + offset, p.r, p.g, p.b, (255 * alpha).round());
    }
  }
  File('assets/icon/icon_foreground.png').writeAsBytesSync(img.encodePng(fg));

  // Web "maskable" icons (installed web game on Android): the same picture
  // as the Android app icon, blurred background with the artwork inside the
  // safe zone, so the phone's circle or squircle never cuts the title.
  final maskable = img.compositeImage(blurred.clone(), fg);
  for (final side in [192, 512]) {
    File('web/icons/Icon-maskable-$side.png').writeAsBytesSync(
      img.encodePng(img.copyResize(maskable, width: side, height: side, interpolation: img.Interpolation.cubic)),
    );
  }
  stdout.writeln('icons written');
}

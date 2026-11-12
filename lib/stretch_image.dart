import 'dart:ui' show ImageFilter;

import 'package:flutter/widgets.dart';

/// An image drawn at the full width of its box, where only one horizontal
/// band ([bandTop]..[bandBottom], in image pixels) stretches to fill the
/// height; the parts above and below keep their shape. Used for the question
/// parchment (its rolls stay round) and the castle's sky.
class StretchBandImage extends StatelessWidget {
  final String asset;
  final Size imageSize;
  final double bandTop, bandBottom;
  final ColorFilter? colorFilter;

  /// Softens the stretched band (a sky reads as haze, not streaks).
  final double bandBlur;

  const StretchBandImage({
    super.key,
    required this.asset,
    required this.imageSize,
    required this.bandTop,
    required this.bandBottom,
    this.colorFilter,
    this.bandBlur = 0,
  });

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final width = box.maxWidth;
      final k = width / imageSize.width; // image pixels → logical pixels
      var above = bandTop * k;
      var below = (imageSize.height - bandBottom) * k;
      // A box too short for the fixed parts squeezes them instead.
      if (above + below > box.maxHeight) {
        final squeeze = box.maxHeight / (above + below);
        above *= squeeze;
        below *= squeeze;
      }
      final band = (box.maxHeight - above - below).clamp(0.0, double.infinity);
      // One slice: the image scaled so rows [from, to] fill [height].
      Widget slice(double from, double to, double height) {
        if (height <= 0 || to <= from) return const SizedBox.shrink();
        final scaleY = height / (to - from);
        final full = imageSize.height * scaleY;
        return SizedBox(
          width: width,
          height: height,
          child: ClipRect(
            child: OverflowBox(
              alignment: Alignment.topLeft,
              minWidth: width,
              maxWidth: width,
              minHeight: full,
              maxHeight: full,
              child: Transform.translate(
                offset: Offset(0, -from * scaleY),
                child: Image.asset(
                  asset,
                  width: width,
                  height: full,
                  fit: BoxFit.fill,
                  excludeFromSemantics: true,
                ),
              ),
            ),
          ),
        );
      }

      final column = Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          slice(0, bandTop, above),
          if (bandBlur > 0 && band > 0)
            ClipRect(
              child: ImageFiltered(
                imageFilter: ImageFilter.blur(
                  sigmaX: bandBlur,
                  sigmaY: bandBlur,
                  tileMode: TileMode.clamp,
                ),
                child: slice(bandTop, bandBottom, band),
              ),
            )
          else
            slice(bandTop, bandBottom, band),
          slice(bandBottom, imageSize.height, below),
        ],
      );
      return colorFilter == null
          ? column
          : ColorFiltered(colorFilter: colorFilter!, child: column);
    },
  );
}

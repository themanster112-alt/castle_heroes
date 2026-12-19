import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:share_plus/share_plus.dart';

import 'telemetry.dart';

const playStoreLink =
    'https://play.google.com/store/apps/details?id=com.castleheroes.game';

/// The text a player sends to a friend (WhatsApp and the like) after a stage.
String challengeText({
  required int stars,
  required String title,
  int? score,
}) {
  final starText = '⭐' * stars.clamp(1, 3);
  final points = score == null ? '' : ' وجمعت $score نقطة';
  return 'حصلت على $starText في «$title» بلعبة أبطال القلعة 🏰$points!\n'
      'قدّك تتغلب علي؟ 😎\n$playStoreLink';
}

/// Opens the phone's share sheet (not on the web).
Future<void> shareChallenge({
  required int stars,
  required String title,
  int? score,
}) async {
  if (kIsWeb) return;
  Telemetry.log('share_challenge', {'stars': stars});
  await SharePlus.instance.share(
    ShareParams(text: challengeText(stars: stars, title: title, score: score)),
  );
}

import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import 'menu_audio.dart';
import 'premium.dart';

/// Interstitial ads (AdMob), Android only: one ad after every [every]
/// questions, shown between questions so no player's timer is running, and
/// one after every [stagesEvery] stages of the kingdoms' journey (between
/// two stages, never inside a game), and one on every third helper used in
/// a local game (its timer is stopped meanwhile; never online).
///
/// Players are children, so every request asks for child treatment and
/// general-audience (G) content only; no personalized ads.
/// Builds made with --dart-define=ADS_TEST=true use Google's test ad unit,
/// so the owner can try the game without counting fake impressions.
class GameAds {
  /// Children see fewer ads: set when a game starts (true when any of its
  /// players is a child; the profile's age otherwise).
  static bool children = false;

  /// Questions, journey stages and helpers between two ads (fewer for
  /// children).
  static int get every => children ? 7 : 5;
  static int get stagesEvery => children ? 3 : 2;

  /// One ad on every [helpersEvery]-th helper used in a local game (shown
  /// before the helper works, while the question's time is stopped).
  static int get helpersEvery => children ? 4 : 3;
  static const _testUnit = 'ca-app-pub-3940256099942544/1033173712';
  static const _realUnit = 'ca-app-pub-3702137809964021/1962093475';
  static const _forceTest = bool.fromEnvironment('ADS_TEST');
  static String get _unit =>
      kReleaseMode && !_forceTest ? _realUnit : _testUnit;

  /// The paid version shows no ads at all.
  static bool get supported =>
      !kIsWeb && Platform.isAndroid && !Premium.owned.value;
  static bool _started = false;
  static InterstitialAd? _ad;
  static bool _loading = false;
  static int _sinceLast = 0;
  static int _stagesSinceLast = 0;
  static int _helpersSinceLast = 0;

  static Future<void> start() async {
    if (kIsWeb || !Platform.isAndroid || _started) return;
    _started = true;
    try {
      await MobileAds.instance.updateRequestConfiguration(
        RequestConfiguration(
          ageRestrictedTreatment: AgeRestrictedTreatment.child,
          maxAdContentRating: MaxAdContentRating.g,
        ),
      );
      await MobileAds.instance.initialize();
      _load();
    } catch (error) {
      debugPrint('Ads unavailable: $error');
    }
  }

  static void _load() {
    if (!_started || !supported || _ad != null || _loading) return;
    _loading = true;
    InterstitialAd.load(
      adUnitId: _unit,
      request: const AdRequest(nonPersonalizedAds: true),
      adLoadCallback: InterstitialAdLoadCallback(
        onAdLoaded: (ad) {
          _loading = false;
          _ad = ad;
        },
        onAdFailedToLoad: (error) {
          _loading = false;
          debugPrint('Ad failed to load: $error');
          // Try again later, without hammering the network.
          Timer(const Duration(minutes: 1), _load);
        },
      ),
    );
  }

  /// Counts one finished question. Returns when the ad (if one was due and
  /// ready) has been closed.
  static Future<void> questionDone() async {
    if (!supported) return;
    _sinceLast++;
    await showIfDue();
  }

  /// Shows an ad when [every] questions passed since the last one.
  static Future<void> showIfDue() async {
    if (!supported || _sinceLast < every) {
      _load();
      return;
    }
    await _show();
  }

  /// Counts one played journey stage; after [stagesEvery] of them, shows an
  /// ad before the map or the next stage. Returns when it was closed.
  static Future<void> stageDone() async {
    if (!supported) return;
    _stagesSinceLast++;
    if (_stagesSinceLast < stagesEvery) {
      _load();
      return;
    }
    await _show();
  }

  /// Counts one helper used; every [helpersEvery]-th shows an ad first.
  /// Returns when it was closed.
  static Future<void> helperUsed() async {
    if (!supported) return;
    _helpersSinceLast++;
    if (_helpersSinceLast < helpersEvery) {
      _load();
      return;
    }
    await _show();
  }

  /// Shows the loaded ad (if there is one) and starts the counts again.
  static Future<void> _show() async {
    final ad = _ad;
    if (ad == null) {
      _load();
      return;
    }
    _ad = null;
    _sinceLast = 0;
    _stagesSinceLast = 0;
    _helpersSinceLast = 0;
    final closed = Completer<void>();
    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (ad) {
        ad.dispose();
        if (!closed.isCompleted) closed.complete();
        _load();
      },
      onAdFailedToShowFullScreenContent: (ad, error) {
        ad.dispose();
        if (!closed.isCompleted) closed.complete();
        _load();
      },
    );
    // The game's music would play over the ad.
    await GameAudio.quiet(true);
    await ad.show();
    await closed.future;
    await GameAudio.quiet(false);
  }

  /// Online matches: count the question, but never interrupt the match
  /// (the other player's clock keeps running). The ad waits for the end.
  static void onlineQuestionSeen() {
    if (supported) _sinceLast++;
  }
}

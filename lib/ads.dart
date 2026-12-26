import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import 'menu_audio.dart';
import 'premium.dart';

/// Interstitial ads (AdMob), Android only, and only between games, never
/// while a clock runs (owner's plan of 2026-12-17):
/// - one after every [stagesEvery] stages of the kingdoms' journey, shown
///   when the result is left;
/// - one when a group match (local or online) is left or a rematch is asked,
///   whatever button is pressed on its result.
/// No ad comes between the questions or helpers of a match.
///
/// Players are children, so every request asks for child treatment and
/// general-audience (G) content only; no personalized ads.
/// Builds made with --dart-define=ADS_TEST=true use Google's test ad unit,
/// so the owner can try the game without counting fake impressions.
class GameAds {
  /// Children see fewer ads: set when a game starts (true when any of its
  /// players is a child; the profile's age otherwise).
  static bool children = false;

  /// Journey stages between two ads (the same for children and adults).
  static const stagesEvery = 10;
  static const _testRewarded = 'ca-app-pub-3940256099942544/5224354917';
  static const _realRewarded = 'ca-app-pub-3702137809964021/6345934262';
  static String get _rewardedUnit =>
      kReleaseMode && !_forceTest ? _realRewarded : _testRewarded;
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
  static RewardedAd? _rewarded;
  static bool _loadingRewarded = false;
  static bool _loading = false;
  static int _stagesSinceLast = 0;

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
      _loadRewarded();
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

  /// True when a rewarded ad can be shown now (never in the paid version).
  static bool get rewardedReady => supported && _rewarded != null;

  static void _loadRewarded() {
    if (!_started || !supported || _rewarded != null || _loadingRewarded) {
      return;
    }
    _loadingRewarded = true;
    RewardedAd.load(
      adUnitId: _rewardedUnit,
      request: const AdRequest(nonPersonalizedAds: true),
      rewardedAdLoadCallback: RewardedAdLoadCallback(
        onAdLoaded: (ad) {
          _loadingRewarded = false;
          _rewarded = ad;
        },
        onAdFailedToLoad: (error) {
          _loadingRewarded = false;
          debugPrint('Rewarded ad failed to load: $error');
          Timer(const Duration(minutes: 1), _loadRewarded);
        },
      ),
    );
  }

  /// Shows the rewarded ad the player chose to watch. True only when it was
  /// watched to the end (the reward was earned).
  static Future<bool> showRewarded() async {
    final ad = _rewarded;
    if (!supported || ad == null) return false;
    _rewarded = null;
    var earned = false;
    final closed = Completer<void>();
    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (ad) {
        ad.dispose();
        if (!closed.isCompleted) closed.complete();
        _loadRewarded();
      },
      onAdFailedToShowFullScreenContent: (ad, error) {
        ad.dispose();
        if (!closed.isCompleted) closed.complete();
        _loadRewarded();
      },
    );
    await GameAudio.quiet(true);
    try {
      await ad.show(onUserEarnedReward: (_, _) => earned = true);
      await closed.future;
    } catch (_) {
      // The ad could not be shown: the game goes on, the music comes back.
      ad.dispose();
      _loadRewarded();
    } finally {
      await GameAudio.quiet(false);
    }
    return earned;
  }

  /// A group match is over and its result is being left: always one ad (if
  /// one is ready). Returns when it was closed.
  static Future<void> afterMatch() async {
    if (!supported) return;
    await _show();
  }

  /// Shows the loaded ad (if there is one) and starts the count again.
  static Future<void> _show() async {
    final ad = _ad;
    if (ad == null) {
      _load();
      return;
    }
    _ad = null;
    _stagesSinceLast = 0;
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
    try {
      await ad.show();
      await closed.future;
    } catch (_) {
      // The ad could not be shown: the game goes on, the music comes back.
      ad.dispose();
      _load();
    } finally {
      await GameAudio.quiet(false);
    }
  }
}

import 'dart:async';

import 'package:flutter/material.dart';

/// Blocks play while everyone sees which player activated a helper.
Future<void> showHelperAnnouncement(
  BuildContext context, {
  required String player,
  required String helper,
  required String asset,
  String? title,
  String? note,
}) => showGeneralDialog<void>(
  context: context,
  barrierDismissible: false,
  barrierColor: const Color(0xDD07121F),
  transitionDuration: const Duration(milliseconds: 350),
  pageBuilder: (context, animation, secondaryAnimation) =>
      _HelperAnnouncement(
        player: player,
        helper: helper,
        asset: asset,
        title: title,
        note: note,
      ),
  transitionBuilder: (context, animation, secondaryAnimation, child) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    final curved = CurvedAnimation(
      parent: animation,
      curve: Curves.easeOutBack,
    );
    return FadeTransition(
      opacity: animation,
      child: ScaleTransition(
        scale: Tween<double>(begin: .65, end: 1).animate(curved),
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, .15),
            end: Offset.zero,
          ).animate(curved),
          child: child,
        ),
      ),
    );
  },
);

class _HelperAnnouncement extends StatefulWidget {
  final String player, helper, asset;
  final String? title, note;
  const _HelperAnnouncement({
    required this.player,
    required this.helper,
    required this.asset,
    this.title,
    this.note,
  });

  @override
  State<_HelperAnnouncement> createState() => _HelperAnnouncementState();
}

class _HelperAnnouncementState extends State<_HelperAnnouncement> {
  Timer? _dismissTimer;

  @override
  void initState() {
    super.initState();
    _dismissTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) Navigator.of(context).pop();
    });
  }

  @override
  void dispose() {
    _dismissTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    child: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Semantics(
            liveRegion: true,
            child: Material(
              key: const ValueKey('helper-announcement'),
              color: const Color(0xFF123D56),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(24),
                side: const BorderSide(color: Color(0xFFE9BD66), width: 3),
              ),
              child: Container(
                constraints: const BoxConstraints(maxWidth: 440),
                padding: const EdgeInsets.all(28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Image.asset(
                      widget.asset,
                      height: 140,
                      excludeFromSemantics: true,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      widget.title ?? '${widget.player} اختار',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontFamily: 'Amiri',
                        color: Colors.white,
                        fontSize: 26,
                      ),
                    ),
                    Text(
                      widget.helper,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontFamily: 'Amiri',
                        color: Color(0xFFE9BD66),
                        fontSize: 32,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    if (widget.note case final note?)
                      Text(
                        note,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 18,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Asks [stealer] whether to use the loot after the other player missed.
/// Nothing is spent unless they accept; no answer in [seconds] keeps it.
Future<bool> showLootOffer(
  BuildContext context, {
  required String stealer,
  required String missed,
  required int points,
  required String asset,
  int seconds = 10,
}) async =>
    await showGeneralDialog<bool>(
      context: context,
      barrierDismissible: false,
      barrierColor: const Color(0xDD07121F),
      transitionDuration: const Duration(milliseconds: 300),
      pageBuilder: (context, animation, secondaryAnimation) => _LootOffer(
        stealer: stealer,
        missed: missed,
        points: points,
        asset: asset,
        seconds: seconds,
      ),
    ) ??
    false;

class _LootOffer extends StatefulWidget {
  final String stealer, missed, asset;
  final int points, seconds;
  const _LootOffer({
    required this.stealer,
    required this.missed,
    required this.points,
    required this.asset,
    required this.seconds,
  });

  @override
  State<_LootOffer> createState() => _LootOfferState();
}

class _LootOfferState extends State<_LootOffer> {
  late int _left = widget.seconds;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() => _left--);
      if (_left <= 0) _close(false);
    });
  }

  void _close(bool accept) {
    _timer?.cancel();
    if (mounted) Navigator.of(context).pop(accept);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const gold = Color(0xFFE9BD66);
    const style = TextStyle(fontFamily: 'Amiri', color: Colors.white);
    return PopScope(
      canPop: false,
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Material(
              key: const ValueKey('loot-offer'),
              color: const Color(0xFF123D56),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(24),
                side: const BorderSide(color: gold, width: 3),
              ),
              child: Container(
                constraints: const BoxConstraints(maxWidth: 440),
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Image.asset(
                      widget.asset,
                      height: 110,
                      excludeFromSemantics: true,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'أخطأ ${widget.missed}!',
                      textAlign: TextAlign.center,
                      style: style.copyWith(fontSize: 22),
                    ),
                    Text(
                      'يا ${widget.stealer}، هل تسرق الغنيمة؟',
                      textAlign: TextAlign.center,
                      style: style.copyWith(
                        color: gold,
                        fontSize: 28,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      'أجب عن السؤال نفسه واكسب ${widget.points} نقطة. تُستخدم مرة واحدة في المباراة.',
                      textAlign: TextAlign.center,
                      style: style.copyWith(fontSize: 17),
                    ),
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      key: const ValueKey('loot-accept'),
                      onPressed: () => _close(true),
                      style: FilledButton.styleFrom(
                        backgroundColor: gold,
                        foregroundColor: const Color(0xFF35200D),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                      icon: const Icon(Icons.check),
                      label: const Text(
                        'نعم، أسرق الغنيمة',
                        style: TextStyle(fontSize: 20),
                      ),
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton(
                      key: const ValueKey('loot-decline'),
                      onPressed: () => _close(false),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                      ),
                      child: Text(
                        'لا، أحتفظ بها لوقت لاحق ($_left)',
                        style: const TextStyle(fontSize: 17),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

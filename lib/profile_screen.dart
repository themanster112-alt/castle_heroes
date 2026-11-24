import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'account.dart';
import 'castle_character.dart';
import 'main.dart' show IntroScreen;
import 'menu_audio.dart';
import 'motion.dart' show Confetti;
import 'player_profile.dart';
import 'player_setup.dart';
import 'race_game.dart';
import 'title_frame.dart';

const _tierColors = {
  BadgeTier.bronze: Color(0xFFCD7F32),
  BadgeTier.silver: Color(0xFFC9D3DC),
  BadgeTier.gold: Color(0xFFE9BD66),
};

/// The device owner's profile: identity, statistics and the badge grid.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});
  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  PlayerProfile? _profile;
  bool _editing = false;
  final _name = TextEditingController();
  WarriorAge? _age;
  CastleCharacter _character = CastleCharacter.guardian;

  @override
  void initState() {
    super.initState();
    unawaited(ProfileStore.clearUnseenBadges());
    ProfileStore.load().then((profile) {
      if (!mounted) return;
      setState(() {
        _profile = profile;
        _editing = !profile.isSet;
        _name.text = profile.name;
        _age = profile.age;
        _character = profile.character;
      });
    });
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final profile = _profile!;
    if (_name.text.trim().isEmpty || _age == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('اكتب اسمك واختر فئتك العمرية.')),
      );
      return;
    }
    profile
      ..name = _name.text.trim()
      ..age = _age
      ..character = _character;
    await ProfileStore.save(profile);
    if (mounted) setState(() => _editing = false);
  }

  /// Tapping the character opens the four characters; the choice is saved
  /// at once and used in every mode.
  Future<void> _chooseCharacter() async {
    final profile = _profile!;
    final chosen = await showCharacterSheet(context, profile.character);
    if (chosen == null || chosen == profile.character || !mounted) return;
    profile.character = chosen;
    await ProfileStore.save(profile);
    if (mounted) setState(() => _character = chosen);
  }

  bool _deleting = false;

  /// "حذف حسابي": asks first, then removes the Google account and its data.
  Future<void> _deleteAccount() async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('حذف حسابي'),
        content: const Text(
          'سيُحذف حسابك في اللعبة نهائيًا: اسمك وأوسمتك وإحصاءاتك والأسئلة التي رأيتها، على هذا الجهاز وعلى خوادم اللعبة. لا يمكن التراجع عن ذلك.\n\nقد يطلب منك Google اختيار حسابك مرة أخرى للتأكيد.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            key: const ValueKey('confirm-delete-account'),
            style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('احذف نهائيًا'),
          ),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    setState(() => _deleting = true);
    try {
      await Account.deleteAccount();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم حذف حسابك وكل بياناته.')),
      );
      await Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute<void>(builder: (_) => const IntroScreen()),
        (_) => false,
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _deleting = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(Account.deleteError(error))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final profile = _profile;
    if (profile == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final stats = profile.stats;
    final earned = badges.where((b) => b.earned(stats)).length;
    return PlayerSetupBackdrop(
      children: [
        const Text(
          'ملفي الشخصي',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 28, color: raceGold),
        ),
        const SizedBox(height: 12),
        if (_editing) ...[
          WarriorSetupCard(
            title: 'محاربك',
            controller: _name,
            young: _age == WarriorAge.child,
            veteran: _age == WarriorAge.adult,
            onYoungChanged: (_) => setState(() => _age = WarriorAge.child),
            onVeteranChanged: (_) => setState(() => _age = WarriorAge.adult),
            character: _character,
            onCharacterChanged: (value) => setState(() => _character = value),
          ),
          const Padding(
            padding: EdgeInsets.all(8),
            child: Text(
              'الأوسمة تُحسب لك في اللعب الفردي والأونلاين، وفي التحدي المحلي للفريق الذي تختار له «استخدم اسمي المحفوظ».',
              textAlign: TextAlign.center,
            ),
          ),
          Center(
            child: FilledButton(onPressed: _save, child: const Text('حفظ')),
          ),
        ] else
          _Header(
            profile: profile,
            onEdit: () => setState(() => _editing = true),
            onCharacter: _chooseCharacter,
          ),
        const SizedBox(height: 16),
        _StatsCard(stats: stats),
        const SizedBox(height: 16),
        Text(
          'الأوسمة ($earned من ${badges.length})',
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 22, color: raceGold),
        ),
        const SizedBox(height: 8),
        GridView.count(
          crossAxisCount: 3,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          childAspectRatio: .72,
          children: [
            // Bronze first, then silver, then gold.
            for (final tier in BadgeTier.values)
              for (final badge in badges)
                if (badge.tier == tier) BadgeTile(badge: badge, stats: stats),
          ],
        ),
        if (profile.google) ...[
          const SizedBox(height: 24),
          Center(
            child: _deleting
                ? const CircularProgressIndicator()
                : TextButton.icon(
                    key: const ValueKey('delete-account'),
                    onPressed: _deleteAccount,
                    style: TextButton.styleFrom(
                      foregroundColor: Colors.red.shade300,
                    ),
                    icon: const Icon(Icons.delete_forever),
                    label: const Text('حذف حسابي'),
                  ),
          ),
        ],
        const SizedBox(height: 24),
      ],
    );
  }
}

class _Header extends StatelessWidget {
  final PlayerProfile profile;
  final VoidCallback onEdit, onCharacter;
  const _Header({
    required this.profile,
    required this.onEdit,
    required this.onCharacter,
  });
  @override
  Widget build(BuildContext context) => Card(
    color: const Color(0xE610192E),
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          Tooltip(
            message: 'غيّر شخصيتك',
            child: InkWell(
              key: const ValueKey('profile-character'),
              onTap: onCharacter,
              customBorder: const CircleBorder(),
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  TitledPortrait(
                    character: profile.character,
                    rank: journeyRank(profile.stats.journeyStars),
                    size: 136,
                  ),
                  const PositionedDirectional(
                    top: 4,
                    end: 4,
                    child: CircleAvatar(
                      radius: 12,
                      backgroundColor: raceGold,
                      child: Icon(
                        Icons.swap_horiz,
                        size: 16,
                        color: Color(0xFF21170D),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  profile.name,
                  style: const TextStyle(fontSize: 24, color: raceGold),
                ),
                Text(
                  '${journeyTitle(profile.stats.journeyStars)} • ⭐ ${profile.stats.journeyStars}',
                  key: const ValueKey('profile-title'),
                  style: const TextStyle(fontSize: 15, color: Colors.white),
                ),
                Text(
                  '${profile.character.label} • ${profile.age == WarriorAge.child ? 'أطفال' : 'كبار'}',
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'تعديل',
            onPressed: onEdit,
            icon: const Icon(Icons.edit),
          ),
        ],
      ),
    ),
  );
}

class _StatsCard extends StatelessWidget {
  final PlayerStats stats;
  const _StatsCard({required this.stats});
  @override
  Widget build(BuildContext context) {
    final accuracy = stats.answered == 0
        ? '—'
        : '${(stats.correct * 100 / stats.answered).round()}%';
    final items = [
      ('المباريات', '${stats.matches}'),
      ('الانتصارات', '${stats.wins}'),
      ('انتصارات أونلاين', '${stats.onlineWins}'),
      ('إجابات صحيحة', '${stats.correct}'),
      ('نسبة الصحيح', accuracy),
      ('أطول سلسلة', '${stats.bestStreak}'),
      ('أقوى موضوع', stats.bestTopic ?? '—'),
    ];
    return Card(
      color: const Color(0xE610192E),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Wrap(
          alignment: WrapAlignment.center,
          spacing: 18,
          runSpacing: 10,
          children: [
            for (final (label, value) in items)
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    value,
                    style: const TextStyle(fontSize: 20, color: raceGold),
                  ),
                  Text(label, style: const TextStyle(fontSize: 12)),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

/// Placeholder until a badge has its picture.
const _badgeEmoji = {
  'visitor': '🏰',
  'loyal': '🛡️',
  'journey_stars_50': '⭐',
  'journey_stars_150': '🌟',
  'journey_stars_300': '👑',
  'castle_conqueror': '🏰',
  'spy_hunter': '🕵️',
  'vault_master': '💰',
  'iron_memory': '🧠',
};

/// A badge's picture, or its emoji on a medal while it has none yet.
class BadgeArt extends StatelessWidget {
  final BadgeDefinition badge;
  const BadgeArt(this.badge, {super.key});
  @override
  Widget build(BuildContext context) => Image.asset(
    badge.asset,
    fit: BoxFit.contain,
    semanticLabel: badge.title,
    errorBuilder: (_, error, trace) => FittedBox(
      child: Container(
        width: 100,
        height: 100,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: const Color(0xFF1B2A4A),
          border: Border.all(
            width: 6,
            color: switch (badge.tier) {
              BadgeTier.bronze => const Color(0xFFCD7F32),
              BadgeTier.silver => const Color(0xFFC0C0C0),
              BadgeTier.gold => raceGold,
            },
          ),
        ),
        child: Text(
          _badgeEmoji[badge.id] ?? '🏅',
          style: const TextStyle(fontSize: 48),
        ),
      ),
    ),
  );
}

/// One badge: coloured with "×N" when earned, grey with progress when locked.
class BadgeTile extends StatelessWidget {
  final BadgeDefinition badge;
  final PlayerStats stats;
  const BadgeTile({super.key, required this.badge, required this.stats});

  @override
  Widget build(BuildContext context) {
    final earned = badge.earned(stats);
    final times = badge.times(stats);
    final value = badge.value(stats);
    final image = BadgeArt(badge);
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(badge.title),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(height: 120, child: image),
              const SizedBox(height: 8),
              Text(badge.description, textAlign: TextAlign.center),
              if (badge.repeatable && earned) Text('حصلت عليه $times مرة'),
              if (!badge.repeatable && !earned)
                Text('التقدّم: $value من ${badge.target}'),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('إغلاق'),
            ),
          ],
        ),
      ),
      child: Container(
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: const Color(0xCC10192E),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: earned ? _tierColors[badge.tier]! : Colors.white24,
          ),
        ),
        child: Column(
          children: [
            Expanded(
              child: Stack(
                alignment: Alignment.center,
                children: [
                  if (earned)
                    image
                  else
                    Opacity(
                      opacity: .45,
                      child: ColorFiltered(
                        colorFilter: const ColorFilter.matrix([
                          .33, .33, .33, 0, 0, //
                          .33, .33, .33, 0, 0, //
                          .33, .33, .33, 0, 0, //
                          0, 0, 0, 1, 0,
                        ]),
                        child: image,
                      ),
                    ),
                  if (!earned) const Icon(Icons.lock, color: Colors.white70),
                  if (badge.repeatable && times > 1)
                    PositionedDirectional(
                      top: 0,
                      end: 0,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: raceGold,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          '×$times',
                          textDirection: TextDirection.ltr,
                          style: const TextStyle(
                            color: Colors.black,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Text(
              badge.title,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12),
            ),
            if (!badge.repeatable && !earned && badge.target > 1)
              Padding(
                padding: const EdgeInsets.only(top: 3),
                child: LinearProgressIndicator(
                  value: (value / badge.target).clamp(0, 1).toDouble(),
                  color: _tierColors[badge.tier],
                  backgroundColor: Colors.white12,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Announces badges earned by a finished match.
const _celebratedKey = 'title_celebrated_v1';

/// A party when the journey stars reach a new title: the hero in the new
/// clothes and frame, confetti, and the next title with the stars left.
/// Each title is celebrated once; the first call only remembers the title.
Future<void> celebrateNewTitle(BuildContext context) async {
  final prefs = await SharedPreferences.getInstance();
  final profile = await ProfileStore.load();
  final stars = profile.stats.journeyStars;
  final rank = journeyRank(stars);
  final shown = prefs.getInt(_celebratedKey);
  if (shown != rank) await prefs.setInt(_celebratedKey, rank);
  if (shown == null || rank <= shown || !context.mounted) return;
  unawaited(GameAudio.effect('medal'));
  unawaited(GameAudio.effect('gate_open'));
  final next = nextTitle(stars);
  await showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      key: const ValueKey('title-party'),
      backgroundColor: const Color(0xFFFFF4DC),
      title: const Text(
        '🎉 لقب جديد! 🎉',
        textAlign: TextAlign.center,
        style: TextStyle(
          fontWeight: FontWeight.w900,
          color: Color(0xFF6B4415),
        ),
      ),
      content: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.topCenter,
        children: [
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TitledPortrait(
                character: profile.character,
                rank: rank,
                size: 170,
                showTitle: false,
              ),
              const SizedBox(height: 8),
              Text(
                'أصبحت ${journeyTitle(stars)}',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w900,
                  color: Color(0xFF6B4415),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'جمعت ⭐ $stars نجمة في رحلة الممالك',
                style: const TextStyle(fontSize: 15, color: Color(0xFF3A2A12)),
              ),
              const SizedBox(height: 14),
              Container(
                key: const ValueKey('title-next'),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0x22C89232),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFC89232)),
                ),
                child: Text(
                  next == null
                      ? 'وصلت إلى أعلى لقب في القلعة! 👑'
                      : 'اللقب التالي: ${next.$2}\n'
                            'عند ⭐ ${next.$1}، بقي لك ${next.$1 - stars} نجمة',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF3A2A12),
                  ),
                ),
              ),
            ],
          ),
          const Positioned(
            top: -40,
            child: IgnorePointer(child: Confetti(size: Size(320, 300))),
          ),
        ],
      ),
      actionsAlignment: MainAxisAlignment.center,
      actions: [
        FilledButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('يا سلام! 🎊'),
        ),
      ],
    ),
  );
}

Future<void> showBadgeAwards(
  BuildContext context,
  List<BadgeAward> awards,
) async {
  if (awards.isEmpty || !context.mounted) return;
  unawaited(GameAudio.effect('medal'));
  await showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      // Many badges at once scroll instead of running under the button.
      scrollable: true,
      title: Text(
        awards.length == 1 ? '🏅 وسام جديد!' : '🏅 أوسمة جديدة!',
        textAlign: TextAlign.center,
      ),
      content: Wrap(
        alignment: WrapAlignment.center,
        spacing: 12,
        runSpacing: 12,
        children: [
          for (final award in awards)
            SizedBox(
              width: 150,
              child: Column(
                children: [
                  SizedBox(height: 96, child: BadgeArt(award.badge)),
                  Text(
                    award.badge.repeatable && award.times > 1
                        ? '${award.badge.title} ×${award.times}'
                        : award.badge.title,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    award.badge.earnedBecause,
                    key: ValueKey('badge-reason-${award.badge.id}'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 14),
                  ),
                ],
              ),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('رائع!'),
        ),
      ],
    ),
  );
}

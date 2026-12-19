import 'dart:async';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'ads.dart';
import 'premium.dart';
import 'sections.dart';
import 'castle_character.dart';
import 'title_frame.dart';
import 'helper_announcement.dart';
import 'helper_motion.dart';
import 'motion.dart';
import 'menu_audio.dart';
import 'read_aloud.dart';
import 'victory.dart';
import 'online_match.dart';
import 'online_service.dart';
import 'question_history.dart';
import 'player_profile.dart';
import 'player_setup.dart';
import 'profile_screen.dart' show showBadgeAwards;
import 'question_scroll.dart'
    show
        QuestionHelperButton,
        QuestionExplanation,
        QuestionParchment,
        parchmentInk,
        parchmentOptionStyle;
import 'game_information.dart';
import 'tutorial.dart';
import 'tournament_screen.dart';
import 'race_game.dart';
import 'question_report.dart';

String onlineError(Object error) {
  if (error is StateError) return error.message;
  if (error is FirebaseException) {
    return switch (error.code) {
      'permission-denied' => 'الغرفة غير متاحة أو انتهت صلاحيتها.',
      'unavailable' || 'network-request-failed' =>
        'تعذّر الاتصال. تأكد من الإنترنت وحاول مجددًا.',
      'operation-not-allowed' => 'تسجيل دخول الضيوف غير مفعّل في خدمة اللعب.',
      // "unknown" hides the cause; its message tells the developer what it was.
      'unknown' =>
        'تعذّر إكمال الطلب (unknown). حاول مجددًا.\n${error.message ?? ''}',
      _ => 'تعذّر إكمال الطلب (${error.code}). حاول مجددًا.',
    };
  }
  return 'تعذّر الاتصال بالغرفة. حاول مجددًا.';
}

class OnlineEntryScreen extends StatefulWidget {
  final bool join;

  /// Code picked from the public room list; hides the list on this screen.
  final String? initialCode;

  /// TV mode (web): the code shown on the TV. The player gives a name and a
  /// character, and the first phone opens the room while the second joins.
  final String? tvCode;

  /// Tournament (web): the code shown on the TV. The player gives a name and
  /// a character and joins the lobby of the tournament.
  final String? tournamentCode;
  const OnlineEntryScreen({
    super.key,
    required this.join,
    this.initialCode,
    this.tvCode,
    this.tournamentCode,
  });

  /// Widget tests turn this off so the join form does not reach Firebase.
  static bool loadLobby = true;
  @override
  State<OnlineEntryScreen> createState() => _OnlineEntryScreenState();
}

class _OnlineEntryScreenState extends State<OnlineEntryScreen> {
  final _name = TextEditingController(), _code = TextEditingController();
  WarriorAge? _age;
  CastleCharacter _character = CastleCharacter.guardian;
  bool _busy = false, _public = true;
  String? _error;
  Stream<List<PublicRoom>>? _lobby;

  @override
  void initState() {
    super.initState();
    ProfileStore.load().then((profile) {
      if (!mounted || !profile.isSet || _name.text.isNotEmpty) return;
      setState(() {
        _name.text = profile.name;
        _age = profile.age;
        _character = profile.character;
      });
    });
    if (widget.initialCode != null) _code.text = widget.initialCode!;
    if (widget.tvCode != null) _code.text = widget.tvCode!;
    if (widget.tournamentCode != null) _code.text = widget.tournamentCode!;
    if (widget.join &&
        widget.initialCode == null &&
        widget.tournamentCode == null &&
        OnlineEntryScreen.loadLobby) {
      // Connect early so the public room list appears while the player types.
      OnlineService.connect().then((service) {
        if (mounted) setState(() => _lobby = service.publicRooms());
      }, onError: (Object _) {});
    }
  }

  Future<void> _submit([String? roomCode]) async {
    if (_busy) return;
    if (roomCode != null) _code.text = roomCode;
    if (_name.text.trim().isEmpty ||
        _age == null ||
        (widget.join && !RegExp(r'^\d{5}$').hasMatch(_code.text))) {
      setState(
        () => _error =
            'أدخل اسمك وفئتك العمرية${widget.join && roomCode == null ? ' وكود الغرفة من 5 أرقام' : ''}.',
      );
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      unawaited(ProfileStore.adopt(_name.text, _age!, _character));
      var service = await OnlineService.connect();
      // Earned badges are shared so the opponent sees them on the map; the
      // Google photo is never sent (strangers may be children).
      final stats = (await ProfileStore.load()).stats;
      final earned = withRank(
        rankedBadges(stats),
        journeyRank(stats.journeyStars),
        character: _character,
      );
      final profile = {
        'name': _name.text.trim(),
        'age': _age!.index,
        'character': _character.onlineIndex,
        if (earned.isNotEmpty) 'badges': earned,
      };
      if (widget.tournamentCode != null) {
        await service.joinTournament(widget.tournamentCode!, profile);
        if (!mounted) return;
        await Navigator.of(context).pushReplacement(
          MaterialPageRoute<void>(
            builder: (_) => TournamentLobbyScreen(
              service: service,
              code: widget.tournamentCode!,
            ),
          ),
        );
        return;
      }
      final code = widget.join
          ? _code.text
          : await service.create(profile, public: _public);
      if (widget.tvCode != null) {
        try {
          await service.tvEnter(code, profile);
        } on BankMismatch {
          service = await OnlineService.connect(fresh: true);
          await service.tvEnter(code, profile);
        }
      } else if (widget.join) {
        try {
          await service.join(code, profile);
        } on BankMismatch {
          // The room has newer questions than this session: load them once.
          service = await OnlineService.connect(fresh: true);
          await service.join(code, profile);
        }
      }
      if (!mounted) return;
      await Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => OnlineRoomScreen(service: service, code: code),
        ),
      );
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = onlineError(error);
          _busy = false;
        });
      }
    }
  }

  /// The sections of the room: shown to everyone (locked before buying).
  /// Choosing them for an online room comes later.
  Future<void> _showSections() async {
    if (Premium.owned.value) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('اختيار الأقسام في الأونلاين قريبًا')),
      );
      return;
    }
    final age = _age ?? WarriorAge.adult;
    try {
      final banks = [(await const QuestionRepository().load(age)).questions];
      if (!mounted) return;
      await showSectionsSheet(
        context,
        banks: banks,
        current: null,
        locked: true,
      );
    } catch (_) {}
  }

  @override
  void dispose() {
    _name.dispose();
    _code.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PlayerSetupBackdrop(
    children: [
      Text(
        widget.tournamentCode != null
            ? '🏆 بطولة القلعة'
            : widget.tvCode != null
            ? '📺 العب على التلفزيون'
            : widget.join
            ? 'الدخول إلى غرفة'
            : 'إنشاء غرفة أونلاين',
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 28, color: raceGold),
      ),
      const SizedBox(height: 16),
      WarriorSetupCard(
        title: 'محاربك',
        controller: _name,
        young: _age == WarriorAge.child,
        veteran: _age == WarriorAge.adult,
        onYoungChanged: (_) => setState(() => _age = WarriorAge.child),
        onVeteranChanged: (_) => setState(() => _age = WarriorAge.adult),
      ),
      if (!widget.join) ...[
        const SizedBox(height: 8),
        SegmentedButton<bool>(
          segments: const [
            ButtonSegment(
              value: true,
              icon: Icon(Icons.public),
              label: Text('غرفة عامة'),
            ),
            ButtonSegment(
              value: false,
              icon: Icon(Icons.lock),
              label: Text('غرفة خاصة'),
            ),
          ],
          selected: {_public},
          onSelectionChanged: (value) => setState(() => _public = value.first),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Text(
            _public
                ? 'تظهر غرفتك في قائمة الغرف العامة ويقدر أي لاعب يدخلها، ولها كود كمان.'
                : 'غرفتك لا تظهر بالقائمة؛ يدخلها فقط من تعطيه الكود.',
            textAlign: TextAlign.center,
          ),
        ),
        if (!Premium.hidden)
          SectionsRow(chosen: null, total: 14, onTap: _showSections),
        const SizedBox(height: 8),
      ],
      if (widget.join &&
          widget.initialCode == null &&
          widget.tournamentCode == null) ...[
        const SizedBox(height: 8),
        const Text(
          'الغرف العامة',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 20, color: raceGold),
        ),
        PublicRoomList(
          lobby: _lobby,
          enabled: !_busy,
          onJoin: (code) => _submit(code),
        ),
        const SizedBox(height: 8),
        const Text('أو ادخل غرفة خاصة بالكود:', textAlign: TextAlign.center),
      ],
      if (widget.join &&
          widget.tvCode == null &&
          widget.tournamentCode == null)
        TextField(
          controller: _code,
          maxLength: 5,
          keyboardType: TextInputType.number,
          textDirection: TextDirection.ltr,
          textAlign: TextAlign.center,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: const InputDecoration(
            labelText: 'كود الغرفة — 5 أرقام',
            border: OutlineInputBorder(),
          ),
        ),
      if (_error != null)
        Padding(
          padding: const EdgeInsets.all(12),
          child: Text(
            _error!,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.redAccent),
          ),
        ),
      const GameInformationButton(privacy: true),
      FilledButton(
        onPressed: _busy ? null : _submit,
        child: _busy
            ? const SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(),
              )
            : Text(
                widget.tournamentCode != null
                    ? 'انضم إلى البطولة'
                    : widget.tvCode != null
                    ? 'ادخل المباراة'
                    : widget.join
                    ? 'انضمام'
                    : 'إنشاء غرفة',
              ),
      ),
      const SizedBox(height: 12),
      const Text(
        'استخدم اسمًا مستعارًا. اسمك يظهر للاعبين في الغرف العامة. لا يحتاج إنشاء حساب.',
        textAlign: TextAlign.center,
      ),
    ],
  );
}

class PublicRoomList extends StatelessWidget {
  final Stream<List<PublicRoom>>? lobby;
  final bool enabled;
  final ValueChanged<String> onJoin;
  const PublicRoomList({
    super.key,
    required this.lobby,
    required this.enabled,
    required this.onJoin,
  });

  @override
  Widget build(BuildContext context) {
    if (lobby == null) {
      return const Padding(
        padding: EdgeInsets.all(12),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    return StreamBuilder<List<PublicRoom>>(
      stream: lobby,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Padding(
            padding: EdgeInsets.all(12),
            child: Text(
              'تعذّر تحميل الغرف العامة. تقدر تدخل بالكود.',
              textAlign: TextAlign.center,
            ),
          );
        }
        final rooms = snapshot.data;
        if (rooms == null) {
          return const Padding(
            padding: EdgeInsets.all(12),
            child: Center(child: CircularProgressIndicator()),
          );
        }
        if (rooms.isEmpty) {
          return const Padding(
            padding: EdgeInsets.all(12),
            child: Text(
              'لا توجد غرف عامة الآن. أنشئ غرفة عامة أو انتظر قليلًا.',
              textAlign: TextAlign.center,
            ),
          );
        }
        return Column(
          children: [
            for (final room in rooms)
              Card(
                key: ValueKey('public-room-${room.code}'),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.public, color: raceGold),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              room.hostName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            Text(
                              '${room.hostAge == WarriorAge.child.index ? 'أطفال' : 'كبار'} • كود ${room.code}',
                              style: const TextStyle(color: Colors.white70),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      // The app theme stretches buttons to the full width,
                      // which squeezed the room's name into one letter per
                      // line: this one keeps its own size.
                      FilledButton(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(96, 44),
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                        ),
                        onPressed: enabled ? () => onJoin(room.code) : null,
                        child: const Text('انضمام'),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class OnlineRoomScreen extends StatefulWidget {
  final OnlineService service;
  final String code;

  /// A match inside a tournament: no rematch and no ad; the phone goes back
  /// to the tournament lobby by itself when the result has been shown.
  final bool tournament;
  const OnlineRoomScreen({
    super.key,
    required this.service,
    required this.code,
    this.tournament = false,
  });
  @override
  State<OnlineRoomScreen> createState() => _OnlineRoomScreenState();
}

class _OnlineRoomScreenState extends State<OnlineRoomScreen> {
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _subscription;
  Timer? _clock;
  Map<String, dynamic>? _data;
  OnlineMatch? _match;
  String? _error;
  bool _sending = false, _cached = true, _allowExit = false, _leaving = false;
  int _seenRevision = -1;

  /// Successful steals per lane already shown (the card motion plays once).
  List<int>? _stealsShown;
  bool _tutorialChecked = false;
  bool _recordedFinish = false;
  Timer? _tournamentExit;
  // Point helpers already announced in this room (see announceUnlockedHelpers).
  final _unlockAnnounced = <String>{};
  bool _announcingUnlocks = false;
  // The revision whose loot offer this player accepted.
  int? _lootAccepted;

  // Reactions (fixed emoji) and the rematch offer of this room.
  StreamSubscription<(String, String)>? _reactionSub;
  StreamSubscription<(String, String)?>? _rematchSub;
  (String, String)? _offer;
  final _bubbles = <({int id, int lane, String emoji})>[];
  int _bubbleId = 0;
  DateTime _lastReaction = DateTime.fromMillisecondsSinceEpoch(0);
  bool _rematching = false;

  /// This device's Google photo, shown only here for the player's own side.
  String? _myPhoto;
  Duration _lastClockAttempt = Duration.zero;
  Duration _automaticRetryAt = Duration.zero;
  int get _revision => _data?['revision'] as int? ?? 0;
  bool get _expired =>
      _data != null &&
      widget.service.expiry(_data!).isBefore(widget.service.clock.now);
  int get _lane => (_data!['players'] as List).indexWhere(
    (p) => p['uid'] == widget.service.uid,
  );
  int get _seconds {
    final deadline = _data == null ? null : widget.service.deadline(_data!);
    return deadline == null
        ? 0
        : max(
            0,
            (deadline.millisecondsSinceEpoch -
                    widget.service.clock.now.millisecondsSinceEpoch +
                    999) ~/
                1000,
          );
  }

  int _lastTick = -1;

  @override
  void setState(VoidCallback fn) {
    super.setState(fn);
    final game = _match?.game;
    if (game == null) return;
    GameAudio.react(game, key: this);
    final phase = _data?['phase'];
    final answering = phase == 'answer' || phase == 'loot';
    unawaited(GameAudio.quiet(answering));
    final seconds = _seconds;
    if (answering && seconds != _lastTick && seconds > 0 && seconds <= 10) {
      unawaited(
        GameAudio.effect(
          seconds <= 5 ? 'tick_urgent' : 'tick',
          volume: seconds <= 5 ? .5 : .3,
        ),
      );
    }
    _lastTick = seconds;
  }

  @override
  void initState() {
    super.initState();
    unawaited(GameAudio.music('castle'));
    _reactionSub = widget.service.reactions(widget.code).listen((reaction) {
      final players = (_data?['players'] as List?) ?? const [];
      final lane = players.indexWhere((p) => p['uid'] == reaction.$1);
      if (lane < 0 || !mounted) return;
      final bubble = (id: _bubbleId++, lane: lane, emoji: reaction.$2);
      setState(() => _bubbles.add(bubble));
      unawaited(GameAudio.effect('pop', volume: 1));
      Timer(const Duration(milliseconds: 2600), () {
        if (mounted) setState(() => _bubbles.remove(bubble));
      });
    }, onError: (Object _) {});
    _rematchSub = widget.service.rematchOffer(widget.code).listen((offer) {
      if (mounted) setState(() => _offer = offer);
    }, onError: (Object _) {});
    ProfileStore.load().then((profile) {
      if (mounted) setState(() => _myPhoto = profile.photoUrl);
    });
    _listen();
    _clock = Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (!mounted) return;
      setState(() {});
      final clock = widget.service.clock;
      if (!_cached &&
          clock.age > const Duration(minutes: 1) &&
          clock.elapsed - _lastClockAttempt > const Duration(minutes: 1)) {
        _lastClockAttempt = clock.elapsed;
        unawaited(widget.service.syncClock().catchError((Object _) {}));
      }
      if (_data?['status'] == 'playing' &&
          !_expired &&
          !_cached &&
          _seconds == 0) {
        final phase = _data!['phase'];
        if (phase == 'choose') _send('forfeit');
        if (phase == 'result') _send('next');
        if (phase == 'answer' || phase == 'loot') _send('timeout');
      }
    });
  }

  void _listen() {
    _subscription?.cancel();
    _subscription = widget.service.rooms
        .doc(widget.code)
        .snapshots(includeMetadataChanges: true)
        .listen(
          (snapshot) {
            if (!mounted) return;
            final data = snapshot.data();
            if (data == null) {
              setState(() => _error = 'الغرفة غير موجودة');
              return;
            }
            try {
              final match = OnlineMatch(data, widget.service.banks);
              // Remembered, so the next match (and a rematch) asks others.
              if (match.game.current case final question?) {
                unawaited(
                  QuestionHistory.load().then(
                    (history) => history.record(question.normalizedText),
                  ),
                );
              }
              final revision = data['revision'] as int;
              final events = data['events'] as Map;
              final last = events['${revision - 1}'] as Map?;
              final show =
                  _seenRevision >= 0 &&
                  revision > _seenRevision &&
                  last != null &&
                  // The loot is offered first (see _lootOffer), not announced.
                  last['kind'] == 'cannon';
              // The state before this update (for the cannon's result).
              final previous = _match?.game;
              setState(() {
                _data = data;
                _match = match;
                _cached = snapshot.metadata.isFromCache;
                _error = null;
              });
              final names = [
                for (final p in data['players'] as List) p['name'] as String,
              ];
              if (_seenRevision < 0) {
                // Opened mid-match: what was earned before is not news.
                final game = match.game;
                for (var lane = 0; lane < game.banks.length; lane++) {
                  if (game.unlocked[lane]) _unlockAnnounced.add('cannon$lane');
                  if (game.scores[lane] >= 50) {
                    _unlockAnnounced.add('loot$lane');
                  }
                }
              } else if (match.game.current == null &&
                  data['phase'] != 'finished' &&
                  !_announcingUnlocks) {
                _announcingUnlocks = true;
                WidgetsBinding.instance.addPostFrameCallback((_) async {
                  try {
                    if (mounted) {
                      await announceUnlockedHelpers(
                        context,
                        match.game,
                        names,
                        _unlockAnnounced,
                      );
                    }
                  } finally {
                    _announcingUnlocks = false;
                  }
                });
              }
              if (_seenRevision >= 0 &&
                  revision > _seenRevision &&
                  last?['kind'] == 'surrender') {
                final mine = last!['actor'] == _lane;
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted) {
                    showSurrenderMessage(
                      context,
                      mine ? surrenderComfort : surrenderPraise,
                    );
                  }
                });
              }
              // How to play, the first time this device plays online.
              if (!_tutorialChecked && data['status'] == 'playing') {
                _tutorialChecked = true;
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted) {
                    unawaited(
                      CastleTutorial.showIfFirstTime(context, mode: 'online'),
                    );
                  }
                });
              }
              // An answer with the cannon armed: hit or miss, for both players.
              if (_seenRevision >= 0 &&
                  revision == _seenRevision + 1 &&
                  previous != null &&
                  previous.cannonArmed &&
                  previous.current != null &&
                  last?['kind'] == 'answer') {
                final shooter = previous.team;
                final change =
                    match.game.scores[shooter] - previous.scores[shooter];
                final players = data['players'] as List;
                final name = players[shooter]['name'] as String;
                final hit = change > 0;
                final mine = shooter == _lane;
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (!mounted) return;
                  showCannonResult(
                    context,
                    lane: shooter,
                    hit: hit,
                    points: change.abs(),
                    message: switch ((hit, mine)) {
                      (true, true) =>
                        'ضربة موفقة! ربحت ${change.abs()} نقطة بالقذيفة المضاعفة 💥',
                      (true, false) =>
                        'أصاب $name بالقذيفة المضاعفة وربح ${change.abs()} نقطة! 💥',
                      (false, true) =>
                        'طاشت قذيفتك وخسرت ${change.abs()} نقطة.',
                      (false, false) =>
                        'طاشت قذيفة $name وخسر ${change.abs()} نقطة.',
                    },
                  );
                });
              }
              // A successful steal: the "سرقة الغنيمة" card for both players.
              final steals = List<int>.of(match.game.steals);
              final shown = _stealsShown;
              _stealsShown = steals;
              if (_seenRevision >= 0 && shown != null) {
                for (var lane = 0; lane < steals.length; lane++) {
                  if (steals[lane] <= shown[lane]) continue;
                  final players = data['players'] as List;
                  final thief = players[lane]['name'] as String;
                  final victim = players[1 - lane]['name'] as String;
                  final points = match.game.questionPoints;
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (!mounted) return;
                    showLootStolen(
                      context,
                      lane: lane,
                      points: points,
                      message: lane == _lane
                          ? 'نجحت بسرقة غنيمة $victim وأخذت نقاط السؤال! 🎉'
                          : 'لقد نجح $thief بسرقة غنيمتك وأخذ نقاط السؤال!',
                    );
                  });
                }
              }
              _seenRevision = revision;
              if (data['phase'] == 'finished' && !_recordedFinish) {
                _recordedFinish = true;
                if (widget.tournament) {
                  _tournamentExit = Timer(const Duration(seconds: 10), () {
                    if (mounted) Navigator.of(context).maybePop();
                  });
                }
                final lane = (data['players'] as List).indexWhere(
                  (p) => p['uid'] == widget.service.uid,
                );
                // A match ended by a missed deadline earns no badges.
                if (lane >= 0 && !match.game.forfeited) {
                  ProfileStore.recordMatch(
                    match.game,
                    lane,
                    matchKey: '${widget.code}-${data['seed']}',
                  ).then((awards) {
                    if (mounted) showBadgeAwards(context, awards);
                  });
                }
              }
              if (show) {
                final players = data['players'] as List;
                final cannon = last['kind'] == 'cannon';
                // The loot goes to the other player than the one who missed.
                final actor = cannon
                    ? last['actor'] as int
                    : 1 - (last['actor'] as int);
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (!mounted) return;
                  showHelperAnnouncement(
                    context,
                    player: players[actor]['name'] as String,
                    helper: cannon ? 'القذيفة المضاعفة' : 'سرقة الغنيمة',
                    asset:
                        'assets/helpers/${cannon ? 'cannon' : 'loot'}_${actor == 0 ? 'blue' : 'red'}.png',
                  );
                });
              }
            } catch (_) {
              setState(
                () => _error = 'تعذّرت مزامنة المباراة. تأكد أن الجهازين يستخدمان نفس النسخة.',
              );
            }
          },
          onError: (Object error) {
            if (mounted) setState(() => _error = onlineError(error));
          },
        );
  }

  /// The stealer chooses; nothing is spent unless they accept.
  Widget _lootOffer(RaceMatch game, List<String> names) => Padding(
    key: const ValueKey('online-loot-offer'),
    padding: const EdgeInsets.only(top: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'أخطأ ${names[game.team]}! هل تسرق الغنيمة؟',
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 22, color: Color(0xFF8A2C0B)),
        ),
        Text(
          'أجب عن السؤال نفسه واكسب ${game.questionPoints} نقطة. تُستخدم مرة واحدة في المباراة.',
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 10),
        FilledButton.icon(
          onPressed: _seconds > 0
              ? () => setState(() => _lootAccepted = _revision)
              : null,
          icon: const Icon(Icons.check),
          label: const Text('نعم، أسرق الغنيمة'),
        ),
        const SizedBox(height: 6),
        OutlinedButton(
          onPressed: () => _send('decline'),
          style: OutlinedButton.styleFrom(
            foregroundColor: parchmentInk,
            side: const BorderSide(color: Color(0xFF805321)),
          ),
          child: const Text('لا، أحتفظ بها لوقت لاحق'),
        ),
      ],
    ),
  );

  bool _askingCannon = false;

  /// Near the end of the castle, offers the unused cannon before the stone.
  Future<void> _chooseStone(RaceMatch game, int stone) async {
    if (_askingCannon || _sending) return;
    if (game.canChooseStone(stone) && offersCannon(game)) {
      _askingCannon = true;
      final fire = await askCannon(context);
      _askingCannon = false;
      if (!mounted) return;
      if (fire) {
        final revision = _revision;
        await _send('cannon');
        // The cannon moved the room one revision on; choose right after it.
        if (!mounted || _revision > revision + 1) return;
        return _send('choose', stone, revision + 1);
      }
    }
    await _send('choose', stone);
  }

  Future<void> _send(String kind, [int? value, int? revision]) async {
    if (_sending || _cached || _data == null) return;
    final automatic = ['timeout', 'next', 'forfeit'].contains(kind);
    if (automatic && widget.service.clock.elapsed < _automaticRetryAt) return;
    setState(() => _sending = true);
    try {
      await widget.service.command(
        widget.code,
        revision ?? _revision,
        kind,
        value,
      );
    } catch (error) {
      if (automatic) {
        _automaticRetryAt =
            widget.service.clock.elapsed + const Duration(seconds: 2);
        unawaited(widget.service.syncClock().catchError((Object _) {}));
      } else if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(onlineError(error))));
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _leave() async {
    if (_leaving) return;
    _leaving = true;
    if (widget.tournament && _data?['phase'] == 'finished') {
      if (mounted) Navigator.of(context).pop();
      return;
    }
    // A finished match: one ad when its result is left, whatever the button.
    if (_data?['phase'] == 'finished') await GameAds.afterMatch();
    if (!mounted) {
      _leaving = false;
      return;
    }
    final active = ['waiting', 'playing'].contains(_data?['status']);
    final confirmed =
        !active ||
        await showDialog<bool>(
              context: context,
              builder: (context) => AlertDialog(
                title: const Text('مغادرة الغرفة؟'),
                content: const Text(
                  'ستُغلق الغرفة ويُبلّغ اللاعب الآخر بالمغادرة.',
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(context, false),
                    child: const Text('البقاء'),
                  ),
                  TextButton(
                    onPressed: () => Navigator.pop(context, true),
                    child: const Text('مغادرة'),
                  ),
                ],
              ),
            ) ==
            true;
    if (!mounted) return;
    if (!confirmed) {
      _leaving = false;
      return;
    }
    if (active) {
      unawaited(
        widget.service.leave(widget.code).catchError((Object _) {
          // Firestore retains offline writes. A finished/closed room may reject a stale leave.
        }),
      );
    }
    setState(() => _allowExit = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Navigator.pop(context);
    });
  }

  void _react(String emoji) {
    final now = DateTime.now();
    if (now.difference(_lastReaction) < const Duration(seconds: 2)) return;
    _lastReaction = now;
    unawaited(
      widget.service.react(widget.code, emoji).catchError((Object _) {}),
    );
  }

  Future<void> _rematch() async {
    if (_rematching || _data == null) return;
    setState(() => _rematching = true);
    await GameAds.afterMatch();
    if (!mounted) return;
    try {
      final me = Map<String, dynamic>.from(
        (_data!['players'] as List)[_lane] as Map,
      )..remove('uid');
      final code = await widget.service.rematch(widget.code, me);
      if (!mounted) return;
      setState(() => _allowExit = true);
      await Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => OnlineRoomScreen(service: widget.service, code: code),
        ),
      );
    } catch (error) {
      if (mounted) {
        setState(() => _rematching = false);
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(onlineError(error))));
      }
    }
  }

  /// One small button on the castle's path; the emoji open when asked for.
  Widget _emojiButton() => Material(
    color: const Color(0xD910192E),
    shape: const StadiumBorder(side: BorderSide(color: raceGold)),
    child: InkWell(
      key: const ValueKey('emoji-button'),
      customBorder: const StadiumBorder(),
      onTap: _pickEmoji,
      child: const Padding(
        padding: EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text('😀', style: TextStyle(fontSize: 22)),
            SizedBox(width: 6),
            Text('إيموجي', style: TextStyle(fontSize: 16, color: raceGold)),
          ],
        ),
      ),
    ),
  );

  Future<void> _pickEmoji() async {
    final emoji = await showDialog<String>(
      context: context,
      builder: (context) => Dialog(
        backgroundColor: const Color(0xF210192E),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Wrap(
            key: const ValueKey('emoji-picker'),
            alignment: WrapAlignment.center,
            children: [
              for (final emoji in OnlineService.reactionEmoji)
                IconButton(
                  tooltip: 'إرسال $emoji',
                  onPressed: () => Navigator.pop(context, emoji),
                  icon: Text(emoji, style: const TextStyle(fontSize: 34)),
                ),
            ],
          ),
        ),
      ),
    );
    if (emoji != null && mounted) _react(emoji);
  }

  /// Emoji buttons; the opponent sees them float over the screen.
  Widget _reactionBar() => Wrap(
    key: const ValueKey('reaction-bar'),
    alignment: WrapAlignment.center,
    children: [
      for (final emoji in OnlineService.reactionEmoji)
        IconButton(
          tooltip: 'إرسال $emoji',
          onPressed: () => _react(emoji),
          icon: Text(emoji, style: const TextStyle(fontSize: 26)),
        ),
    ],
  );

  /// Grows from small with a bounce, holds, then swells as it fades.
  static double _bubbleScale(double t) => t < .2
      ? .2 + Curves.easeOutBack.transform(t / .2) * .8
      : t < .75
      ? 1
      : 1 + (t - .75) * 2;

  /// Reactions on the sender's side of the castle (blue left, red right).
  Widget _bubbleLayer(List<String> names) => IgnorePointer(
    child: Stack(
      children: [
        for (final bubble in _bubbles)
          Align(
            key: ValueKey('bubble-${bubble.id}'),
            alignment: Alignment(bubble.lane == 0 ? -.55 : .55, -.25),
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: 1),
              duration: const Duration(milliseconds: 2400),
              builder: (context, t, child) => Opacity(
                opacity: t < .75 ? 1 : ((1 - t) * 4).clamp(0.0, 1.0),
                child: Transform.scale(scale: _bubbleScale(t), child: child),
              ),
              child: Column(
                children: [
                  Text(
                    bubble.emoji,
                    style: const TextStyle(
                      fontSize: 96,
                      shadows: [Shadow(blurRadius: 18, color: Colors.black54)],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xCC10192E),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      bubble.lane < names.length ? names[bubble.lane] : '',
                      style: const TextStyle(fontSize: 13),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    ),
  );

  @override
  void dispose() {
    _tournamentExit?.cancel();
    _reactionSub?.cancel();
    _rematchSub?.cancel();
    _clock?.cancel();
    _subscription?.cancel();
    unawaited(GameAudio.quiet(false));
    unawaited(GameAudio.music('menu'));
    unawaited(ReadAloud.stop());
    super.dispose();
  }

  bool get _waiting => _data?['status'] == 'waiting' && !_expired;

  /// While nobody has joined, the player stays on the castle backdrop of the
  /// room setup, with the code, until the match opens on the castle.
  Widget _waitingRoom(Map<String, dynamic> data) => PlayerSetupBackdrop(
    children: [
      Container(
        key: const ValueKey('waiting-room'),
        padding: const EdgeInsets.fromLTRB(20, 22, 20, 18),
        decoration: BoxDecoration(
          color: const Color(0xE610192E),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: raceGold, width: 1.5),
          boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 18)],
        ),
        child: Column(
          children: [
            Text(
              data['visibility'] == 'public' ? '🌐 غرفة عامة' : '🔒 غرفة خاصة',
              style: const TextStyle(fontSize: 18, color: Colors.white70),
            ),
            const SizedBox(height: 6),
            const Text('كود الغرفة', style: TextStyle(fontSize: 22)),
            SelectableText(
              widget.code,
              key: const ValueKey('waiting-code'),
              textDirection: TextDirection.ltr,
              style: const TextStyle(
                fontSize: 56,
                letterSpacing: 8,
                color: raceGold,
                fontWeight: FontWeight.bold,
              ),
            ),
            OutlinedButton.icon(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: widget.code));
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('تم نسخ كود الغرفة')),
                  );
                }
              },
              style: OutlinedButton.styleFrom(
                foregroundColor: raceGold,
                side: const BorderSide(color: raceGold),
              ),
              icon: const Icon(Icons.copy),
              label: const Text('نسخ الكود'),
            ),
            const SizedBox(height: 18),
            const Icon(Icons.hourglass_top, size: 44, color: raceGold),
            const SizedBox(height: 10),
            const Text(
              'بانتظار اللاعب الثاني…',
              style: TextStyle(fontSize: 24),
            ),
            const SizedBox(height: 6),
            Text(
              data['visibility'] == 'public'
                  ? 'تظهر غرفتك في قائمة الغرف، وتقدر كمان تشارك الكود. أول ما يدخل لاعب بتنفتح القلعة.'
                  : 'شارك الكود مع صديقك. أول ما يدخل بتنفتح القلعة.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white70),
            ),
            const Text(
              'الكود صالح لمدة 30 دقيقة.',
              style: TextStyle(color: Colors.white54),
            ),
            if (_cached)
              const Text(
                'جاري الاتصال بالخادم…',
                style: TextStyle(color: Colors.white54),
              ),
          ],
        ),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: _allowExit,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) _leave();
    },
    child: _waiting
        ? _waitingRoom(_data!)
        : Scaffold(
            extendBodyBehindAppBar: true,
            appBar: floatingBar(
              leading: BackButton(onPressed: _leave),
              title: Text('غرفة ${widget.code}'),
              actions: [
                IconButton(
                  tooltip: 'كيف تلعب؟',
                  onPressed: () => CastleTutorial.show(context),
                  icon: const Icon(Icons.help_outline),
                ),
              ],
            ),
            body: _data == null
                ? Center(
                    child: _error == null
                        ? const CircularProgressIndicator()
                        : Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(_error!),
                              TextButton(
                                onPressed: _listen,
                                child: const Text('إعادة الاتصال'),
                              ),
                            ],
                          ),
                  )
                : Stack(
                    children: [
                      Positioned.fill(child: _content()),
                      Positioned.fill(
                        child: _bubbleLayer(
                          ((_data!['players'] as List).cast<Map>())
                              .map((p) => p['name'] as String)
                              .toList(),
                        ),
                      ),
                    ],
                  ),
          ),
  );

  Widget _content() {
    final data = _data!;
    final game = _match!.game;
    final players = (data['players'] as List).cast<Map>();
    final names = players.map((p) => p['name'] as String).toList();
    final characters = [
      for (final p in players)
        lookIn(List<String>.from(p['badges'] as List? ?? const [])) ??
            CastleCharacter.values[p['character'] as int].current,
    ];
    final looks = [
      for (final (i, p) in players.indexed)
        PlayerLook(
          photoUrl: i == _lane ? _myPhoto : null,
          badges: withoutRank(
            List<String>.from(p['badges'] as List? ?? const []),
          ),
          rank: rankIn(List<String>.from(p['badges'] as List? ?? const [])),
        ),
    ];
    if (_expired) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('انتهت صلاحية الغرفة. أنشئ غرفة جديدة.'),
            FilledButton(onPressed: _leave, child: const Text('العودة')),
          ],
        ),
      );
    }
    if (data['status'] == 'closed') {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'غادر أحد اللاعبين. أُغلقت الغرفة.',
              style: TextStyle(fontSize: 24),
            ),
            FilledButton(onPressed: _leave, child: const Text('العودة')),
          ],
        ),
      );
    }
    final myTurn =
        data['turnUid'] == widget.service.uid && !_sending && !_cached;
    final phase = data['phase'];
    final question = game.current;
    if (phase == 'finished') {
      final asked = _offer != null && _offer!.$2 != widget.service.uid;
      return VictoryPanel(
        game: game,
        names: names,
        characters: characters,
        looks: looks,
        myLane: _lane,
        onHome: _leave,
        onRematch: players.length == 2 && !_rematching && !widget.tournament
            ? _rematch
            : null,
        rematchLabel: asked ? 'انضم للمباراة الثانية' : 'مباراة ثانية',
        rematchNote: asked ? '${names[1 - _lane]} يريد مباراة ثانية! 🔁' : null,
        extra: Column(
          children: [
            if (game.forfeited)
              Text(game.feedback, textAlign: TextAlign.center),
            _reactionBar(),
          ],
        ),
      );
    }
    return ListView(
      padding: EdgeInsets.fromLTRB(
        16,
        16 + MediaQuery.paddingOf(context).top + 40,
        16,
        16,
      ),
      children: [
        if (_cached)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(12),
              child: Text(
                'الاتصال متوقف؛ جارٍ إعادة المزامنة…',
                textAlign: TextAlign.center,
              ),
            ),
          ),
        if (_error != null)
          Text(_error!, style: const TextStyle(color: Colors.redAccent)),
        if (question == null) ...[
          Text(
            game.inTiebreak
                ? 'مهلة بدء سؤال الحسم: $_seconds ثانية'
                : 'مهلة اختيار القطعة: $_seconds ثانية',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: _seconds <= 10 ? Colors.redAccent : raceGold,
            ),
          ),
          if (!game.inTiebreak)
            Text(
              myTurn
                  ? 'دورك الآن، اضغط على قطعة من قلعتك'
                  : 'بانتظار ${names[game.team]} لاختيار قطعة',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 20),
            ),
          if ((myTurn ? helperReminder(game, game.team) : null)
              case final reminder?)
            Text(
              reminder,
              key: const ValueKey('helper-reminder'),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 15),
            ),
          // (The explanation shows under the answer itself, not here.)
          // "سؤال الحسم" sits on the castle itself: every piece is played.
          Stack(
            alignment: Alignment.center,
            children: [
              RaceArena(
                game: game,
                names: names,
                characters: characters,
                ages: [
                  for (final p in players)
                    WarriorAge.values[(p['age'] as int).clamp(0, 1)],
                ],
                looks: looks,
                onStone: (stone) => _chooseStone(game, stone),
                enabled: myTurn,
                onCannon: (_) => _send('cannon'),
                // The surrender button sits under the emoji button, as wide.
                center: IntrinsicWidth(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _emojiButton(),
                      if (myTurn && game.canSurrender(_lane)) ...[
                        const SizedBox(height: 8),
                        surrenderButton(() async {
                          if (await askSurrender(context) && mounted) {
                            await _send('surrender');
                          }
                        }),
                      ],
                    ],
                  ),
                ),
              ),
              if (game.inTiebreak)
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 420),
                    child: TiebreakCard(
                      game: game,
                      names: names,
                      onStart: myTurn ? () => _send('tiebreak') : null,
                    ),
                  ),
                ),
            ],
          ),
          if (myTurn && !game.hasPlayableQuestion)
            FilledButton(
              onPressed: () => _send('skip'),
              child: const Text('تجاوز الدور'),
            ),
        ] else
          _questionParchment(
            game,
            question,
            names,
            characters,
            phase as String,
            myTurn,
          ),
      ],
    );
  }

  /// The question as the same parchment message as the local game: who it is
  /// for on the top roll, the helpers on the bottom roll.
  Widget _questionParchment(
    RaceMatch game,
    RaceQuestion question,
    List<String> names,
    List<CastleCharacter> characters,
    String phase,
    bool myTurn,
  ) {
    final loot = phase == 'loot';
    final answering = loot ? game.opponent : game.team;
    final offer = loot && myTurn && _lootAccepted != _revision;
    final helpers =
        (game.canEliminate || game.canExtend) && myTurn && phase == 'answer';
    final urgent = phase != 'result' && _seconds <= 5;
    // Only the answering player sees which answer was removed: the opponent
    // may steal this question, and must still choose between two.
    bool hidden(int i) =>
        i == game.eliminated && phase == 'answer' && game.team == _lane;
    final level = game.chosenLevel == null
        ? ''
        : '${['سهل', 'متوسط', 'صعب'][game.chosenLevel! - 1]} • ';
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: QuestionParchment(
          key: const ValueKey('online-question'),
          header: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              CharacterPortrait(character: characters[answering], size: 52),
              const SizedBox(width: 8),
              Text(
                loot
                    ? 'غنيمة المعركة • ${names[answering]}'
                    : 'رسالة إلى ${names[answering]}',
                style: const TextStyle(fontSize: 24),
              ),
            ],
          ),
          footer: helpers
              ? (size) => Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (game.canEliminate)
                      QuestionHelperButton.eliminate(
                        lane: game.team,
                        size: size,
                        onPressed: _seconds > 0
                            ? () => _send('eliminate', game.eliminationChoice)
                            : null,
                      ),
                    if (game.canEliminate && game.canExtend)
                      SizedBox(width: size * .8),
                    if (game.canExtend)
                      QuestionHelperButton.extend(
                        lane: game.team,
                        size: size,
                        onPressed: _seconds > 0 ? () => _send('extend') : null,
                      ),
                  ],
                )
              : null,
          children: [
            if (loot)
              Image.asset(
                'assets/helpers/loot_${game.opponent == 0 ? 'blue' : 'red'}.png',
                height: 64,
                excludeFromSemantics: true,
              ),
            Text(
              '$level${game.questionPoints} نقطة${game.cannonArmed ? ' • القذيفة مفعّلة ×2' : ''}',
              style: const TextStyle(fontSize: 16),
            ),
            Text(
              phase == 'result'
                  ? 'متابعة خلال $_seconds ثوانٍ'
                  : 'الوقت المتبقي: $_seconds ثانية',
              style: TextStyle(
                color: urgent ? const Color(0xFFB3261E) : parchmentInk,
                fontSize: urgent ? 24 : 19,
              ),
            ),
            const Divider(color: Color(0x805F3915), height: 24),
            if (question.flagAsset != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Image.asset(
                  question.flagAsset!,
                  height: question.imageHeight,
                  fit: BoxFit.contain,
                  semanticLabel: 'صورة السؤال',
                ),
              ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    question.text,
                    style: const TextStyle(fontSize: 25),
                  ),
                ),
                ReadAloudButton(
                  text: () => ReadAloud.questionText(question.text, [
                    for (final i in game.currentOptionOrder)
                      if (!hidden(i)) question.options[i],
                  ]),
                ),
              ],
            ),
            const SizedBox(height: 18),
            if (offer)
              _lootOffer(game, names)
            else if (loot && !myTurn && !game.answered)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                  '${names[game.opponent]} يقرر: هل يسرق الغنيمة؟',
                  style: const TextStyle(fontSize: 20),
                ),
              ),
            if (!offer)
              for (final i in game.currentOptionOrder)
                if (!hidden(i))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: OutlinedButton(
                      onPressed:
                          myTurn &&
                              !game.answered &&
                              i != game.wrongOption &&
                              _seconds > 0
                          ? () => _send('answer', i)
                          : null,
                      style: parchmentOptionStyle(
                        game.answered && i == question.answer
                            ? 1
                            : i == game.wrongOption
                            ? -1
                            : 0,
                      ),
                      child: Text(
                        question.options[i],
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ),
            if (loot && myTurn && _lootAccepted == _revision)
              TextButton(
                onPressed: () => _send('decline'),
                style: TextButton.styleFrom(foregroundColor: parchmentInk),
                child: const Text('الاحتفاظ بسرقة الغنيمة'),
              ),
            if (game.answered) Text(game.feedback),
            if (game.answered && question.explanation != null)
              QuestionExplanation(question.explanation!),
            if (game.answered)
              ReportQuestionButton(question: question, color: parchmentInk),
            if (!myTurn && !game.answered)
              const Text(
                'تابع السؤال، الإجابة عند اللاعب الآخر.',
                style: TextStyle(fontSize: 16),
              ),
          ],
        ),
      ),
    );
  }
}

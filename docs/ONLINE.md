# Online rooms

Firebase project: `castle-heroes-online-20261021` (separate from the question-bank project).

## Play

Question selection uses three difficulty buttons: easy, medium and hard. Medium opens after one easy answer, and hard after three medium answers, separately for each player. Answer counts include submitted wrong answers; timeouts do not count. The stones show score progress only and cannot be tapped. Protocol 3 keeps the command/state format and uses a fixed 20-second timer for questions and loot.

Difficulty buttons sit in the center of the map. Each player's cannon and loot cards remain fully visible above the map, including names and availability. A ready cannon activates on the first tap; locked and used helpers remain visible with their status. Local and online games share this layout.

### Protocol 4: helpers "حذف إجابة" and "وقت إضافي" (2026-11-11)

Each player may use each helper once per match, from the start, on their own unanswered question (not during loot).

- **Eliminate:** the client picks a wrong option deterministically (`RaceMatch.eliminationChoice`) and sends `{kind: eliminate, value}`. Rules check it is not the answer and keep `phaseStartedAt` (like the cannon). The removed option is replayed from the event, not stored in state. During loot it is shown again, so the stealer still picks between two.
- **Extra time:** `{kind: extend}` restarts the answer timer at the full 20 seconds (`phaseStartedAt = request.time`, the default for commands), so the rules need no special timing case.
- State adds one key, `helpersUsed` = [eliminate lane 0, eliminate lane 1, extend lane 0, extend lane 1]. Protocol 3 rooms keep working under the same rules. The catalog version prefix is now `4-`.

The answer transition sits near the Firestore limit of 1000 evaluated expressions; every state key adds cost. `move()` therefore omits checks implied elsewhere (whole-state key comparison, event count). `tools/test_online_rules_mocked.cjs` covers every exported transition plus tampering cases (read-only, through the rules test API) and must pass after any rules edit.

### Public and private rooms (2026-11-11)

The creator picks **غرفة عامة** (default) or **غرفة خاصة**. Both get a five-digit code. Public rooms also appear in the lobby list on the join screen (host name, age group and code) until someone joins or the 30-minute invitation expires; private rooms are reachable by code only. Rooms store `visibility: public|private`; rooms without it (older clients) behave as private. Rules allow `list` only for signed-in users, only for `visibility == public && status == waiting`, with `limit <= 30`. The lobby query needs the composite index in `firestore.online.indexes.json`.

After an answer, a short explanation (when the question has one) is shown in the result card and again while the next player chooses, since the online result phase is 3 seconds.

Open **تحدي 1×1 → اللعب أونلاين**. Choose **فتح غرفة**, enter your own name, age and character, and share the five-digit code. The other player chooses **الدخول إلى غرفة**, enters their own profile and the code. Both devices start automatically after the room is claimed. No account registration is required; Firebase signs each device in anonymously.

Codes expire after 30 minutes while waiting. Active rooms last up to three hours. Each stone-selection turn allows 60 seconds; if it expires, the other player wins for non-response. Activating the cannon does not restart that timer. Either connected participant can advance an expired question/result or claim the expired selection turn.

Closing a room requires confirmation and immediately returns to the previous screen, including offline. A direct Firestore write is queued with persistence enabled and closes the remote room when connectivity returns; the UI never waits for its acknowledgement. A finished room can reject a stale queued departure without blocking navigation. A temporary network interruption disables play inputs until Firestore reconnects. To rejoin after a page reload, enter the same code in the same browser profile; anonymous authentication persists there. Private browsing, clearing site data, or another device creates a different player identity.

Protocol 3 rooms store an ordered command journal, seed, participant profiles, revision and a validated state snapshot. Both clients replay the journal and compare it with the snapshot. A content fingerprint rejects incompatible bank versions. An explicit canonical question key makes replay independent of differences in random selection between platforms. Firestore transactions resolve simultaneous joins and duplicate commands.

Topic selection stays within the selected, unlocked difficulty. It avoids the previous delivered topic when alternatives exist, then favors the least-used available topics across both players. If only one topic remains, play continues from it. Every published question has an explicit category. Canonical replay records the delivered question's category, including older journals. Topic rotation is a client selection policy; rules validate the chosen question and game state.

All phase start timestamps are server-generated. Rules derive deadlines from those timestamps and fixed durations. Each client calibrates a monotonic clock against its own server-timestamped clock document; changing the device wall clock does not change the game clock. A connected room refreshes calibration periodically. Network latency can still cause small display differences; Firebase's server deadline decides whether a request is timely.

## Firebase configuration

- Anonymous Firebase Authentication enabled.
- Firestore Standard database in `europe-west1`, free tier.
- Web and Android applications registered; public SDK configuration in `lib/online_firebase_options.dart`.
- Active rules are `firestore.online.v3.rules`, referenced by the **separate** configuration below. Do not deploy `firestore.rules` from the original question-bank project here.
- Immutable versioned metadata for all 699 current questions is published under `online_catalog/{version}`. Current version (2026-11-12 release, protocol 5): `5-73355a00` (316 children; 383 adults). Previous catalogs remain for existing clients. It contains only normalized question texts, answer indices, difficulty and occurrence counts derived from bundled assets. It contains no administrator credentials or player data.

```powershell
node tools/publish_online_catalog.cjs --dry-run
# Publish metadata when changing bundled questions; requires the owner's Firebase CLI login.
node tools/publish_online_catalog.cjs
firebase deploy --only firestore:rules,firestore:indexes --config firebase.online.json --project castle-heroes-online-20261021
flutter build web --release
firebase deploy --only hosting --config firebase.online.json --project castle-heroes-online-20261021
```

Firebase client configuration is public identification, not an administrator credential. Administrative access continues to require the user's Firebase CLI login. No service-account key is included.

## Validation

```powershell
flutter analyze
flutter test
node tools/publish_online_catalog.cjs --dry-run
flutter test --dart-define=EXPORT_RULE_FIXTURES=true test/online_protocol_test.dart
node tools/test_online_rules_mocked.cjs
node tools/test_online_live.cjs
```

Live tests require the owner's Firebase CLI login. They use temporary anonymous users and newly-created random test rooms with a create-if-absent precondition. Administrative setup seeds only those test documents from Dart-generated fixtures, including expired phases so timeout checks need no real-time wait. Client requests then exercise the actual deployed rules. Cleanup deletes only the newly-created test documents and users.

`node tools/test_online_browser.cjs` checks the production UI using two dedicated headless Edge profiles with remote-debugging ports 8791 and 8792. Launch those profiles on the hosted URL first. It creates/joins a room through the actual forms, disconnects the host through DevTools, verifies immediate navigation after confirming departure, reconnects and checks delivery to the guest. It closes its test profiles and removes their temporary anonymous accounts. It never attaches to the user's ordinary browser profile.

## Scope

Rules validate exact score changes, difficulty unlocks, exhausted levels, cannon thresholds and single use, loot eligibility and rewards, surprise bonuses, winners, state-field types, immutable journal history, turn ownership and server-time deadlines against the immutable catalog. Client-suggested state changes that violate these checks are rejected. Repeated state lookups are cached inside rule functions to remain within Firebase's expression budget. Tests verify rejection of forged rewards, invalid helper payloads, floating-point fields that could break native replay, rewritten history, arbitrary turn changes, locked questions, forged clocks and extended deadlines.

Question content/answer indices are already public in the bundled app. These checks prevent invalid state changes; they do not conceal answers or prevent collusion or a modified client selecting a particular otherwise-valid question. This is a casual two-player game, not a system guaranteeing competitive secrecy.

Closed/expired room documents remain until cleanup runs. `node tools/cleanup_online_rooms.cjs --dry-run` previews eligible rooms; `--apply` removes only rooms at least 24 hours past expiry and last update, using update-time preconditions. A local daily Windows task was activated on 2026-10-25; the computer must be running with the owner logged in. Public website checks run locally every 15 minutes. See [OPERATIONS_2026-10-25.md](OPERATIONS_2026-10-25.md) for their limits and logs. Legacy protocol 2 rooms retain their original 15-second timer under the updated rules. Both players should refresh and create a protocol 3 room for the 20-second timer and topic-balanced banks.

Deployed rules restrict claimed/closed room reads to participants. Unexpired waiting invitations remain readable by anonymous authenticated users who know the five-digit code. These privacy rules passed the complete live security suite first in an isolated test collection, then again on production test rooms on 2026-10-25. This does not provide brute-force protection: a trusted rate-limited invitation service is still required before wide public release. See [OPERATIONS_2026-10-25.md](OPERATIONS_2026-10-25.md) for release and rollback details.

Other fixes included with online rooms: question identity distinguishes different content with the same numeric ID; text repeats still stay blocked. Exhaustion ends the match with the highest score, or a draw on equal scores. Leaving a local match requires confirmation.

## TV mode (web only, prototype)

- `/?tv` opens the television display (landscape): a QR code with a 5-digit code, two player slots, then the match. The TV never plays or writes into a room.
- The QR opens `/?room=CODE` on the phone: the normal online game, joined under that code. The first phone creates the room and claims the session; the second joins.
- Firestore: `tv_sessions/{code}` (`viewer`, `createdAt`, `expireAt`, later `host`). The TV reads `rooms/{code}` only when its session's `host` equals the room's first player. The rules are additions only; `tools/test_online_rules_mocked.cjs` covers them.
- Sessions expire after 6 hours (`expireAt`). To have Firestore delete them, enable a TTL policy on `tv_sessions.expireAt` (console: Firestore → TTL); without it they are only small leftovers.

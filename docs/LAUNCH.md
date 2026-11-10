# أبطال القلعة | castle heros

The approved English spelling is **castle heros**. Keep the Dart package name
`castle_heroes` and existing Firebase identifiers separate from the public name.

## Prepared locally

- Arabic and English web title, Arabic Android display name, matching PWA colors and descriptions.
- In-app game instructions and an explanation of anonymous authentication and stored data.
- Claimed/closed rooms readable only by participants. Unexpired waiting invitations remain readable to authenticated guests who know the code, because the current join transaction needs the initial room state.
- Private-code collisions retried during creation.
- Android release builds require a private upload key; debug signing is no longer used for release.
- Expired-room cleanup tool with a 24-hour grace period and update-time preconditions.

## Room cleanup

```powershell
node --test tools/cleanup_online_rooms.test.cjs
node tools/cleanup_online_rooms.cjs --dry-run
# Review the count before applying deletion.
node tools/cleanup_online_rooms.cjs --apply
```

Requires the owner's existing Firebase CLI login. Only five-digit room documents
in `castle-heroes-online-20261021` qualify. A room must be at least 24 hours past
both its expiry and last update. No users, clocks or question catalogs are deleted.
Rooms changed after scanning fail the update-time precondition. A failed deletion
stops the run. An always-on trusted runner remains preferable for public launch.
A local daily Windows task was activated on 2026-10-25; it requires this computer
to be running with the owner logged in. See [OPERATIONS_2026-10-25.md](OPERATIONS_2026-10-25.md).

## Android release

Copy `android/key.properties.example` to `android/key.properties`, fill in the
private upload-key path and passwords, and keep both files with secrets out of Git.
The example file contains no credentials. Build with `flutter build appbundle --release`.

The current Android application ID remains `com.example.castle_heroes` to preserve
its registered Firebase app and installed builds. Before a first store release,
choose an owned production ID and register that exact ID in the online Firebase
project, then update `applicationId`, `namespace`, the Kotlin activity package/path,
and `OnlineFirebaseOptions.android` together. Do not rename an already-published ID.
No signing key or store identity was invented for this change.

## Required before public launch

- Privacy rules were tested in an isolated live collection, deployed and verified
  again with the full security suite on 2026-10-25. Keep the saved rollback release.
- The five-digit waiting invitation is still a bearer invitation and can be
  guessed. Add a trusted join/create endpoint with rate limiting and minimized
  invitation data before a wide public launch. Client-side cooldowns alone do
  not provide abuse prevention. App attestation can supplement that endpoint.
- Cloud availability alerts are prepared for `themanster112@gmail.com`, but their
  creation requires billing (Google Cloud returned 403). Billing is still disabled.
  Cost/usage alerts and player error reporting remain pending.
- A local daily cleanup task is active; move it to a trusted always-on runner before wide release. Update the in-app
  privacy text to reflect the actual active retention schedule and support contact.
- Complete a two-phone game on separate networks: refresh/rejoin, background and
  return, airplane mode, departure, full room, expired code and final result.
- Measure cold loading on mobile data before deciding which artwork to compress.
  Validate any compressed assets visually, especially Arabic text in backgrounds.
- Replace and visually approve launcher/PWA artwork if the current icons are placeholders.
- Verify the public privacy text, support contact and release identity before store submission.

## Local validation and publishing

```powershell
flutter analyze --no-pub
flutter test --no-pub
node --test tools/cleanup_online_rooms.test.cjs
node tools/publish_online_catalog.cjs --dry-run
flutter test --no-pub --dart-define=EXPORT_RULE_FIXTURES=true test/online_protocol_test.dart
flutter build web --release --no-pub
```

Rules and hosting use **firebase.online.json**, not the original question-bank
project's firebase.json. Publish rules only after their independent security test;
local Flutter tests do not execute Firestore rules. Publishing is a separate step.

## Validation on 2026-10-25 before question cleanup

- `flutter analyze --no-pub`: no issues.
- `flutter test --no-pub`: all 51 tests passed.
- Room-cleanup tests: both passed; JavaScript syntax checks passed.
- Catalog dry run: 530 questions, version `3-204f53e0`.
- Release web build: succeeded (`build/web`).
- Authenticated cleanup preview: 13 eligible rooms; no deletions performed.
- No rules or hosting deployment performed. The updated security checks have
  not been run against a staged rules release. No Android release build tested.

## Approved question cleanup later on 2026-10-25

- Current banks: 201 children + 272 adults = 473 questions. Topics preserved.
- Analysis clean; all 54 Flutter tests passed. Cleanup synchronization tests passed.
- Applied 57 reviewed removals and 103 updates to the original Firebase bank in one atomic commit; read-back verification matched all local question fields.
- Published and verified catalog `3-3267c56b`; previous catalogs retained.
- Release web build succeeded and hosting was deployed as `c77ba30df8386f0a`.
  Hosted bank assets match local SHA-256 and all 473 catalog entries.
- The separate room-privacy rules are still unpublished and untested on a staged
  release. No Android release build tested.
- Full audit: [QUESTION_CLEANUP_2026-10-25.md](QUESTION_CLEANUP_2026-10-25.md).

## Adult easy-question replacement later on 2026-10-25

- Replaced 86 overly simple adult questions with 58 medium and 28 hard additions.
  Adult total remains 272: 45 easy, 151 medium, 76 hard. Child bank unchanged.
- Archived retired records; fresh IDs 312–397. All additions have answer explanations
  and references. Independent checks validate 22 calculations and enumerate the
  probability examples; the former bank is exactly reconstructible from the archive.
- Analysis clean; all 55 Flutter tests and 9 relevant Node tests passed.
- Firebase replacement applied as one atomic commit: 86 deletes + 86 creates.
  Full remote read-back matches local fields; subsequent preview has zero writes.
- Published catalog `3-2d2b6b04`; previous catalogs retained. Web build succeeded
  and hosting was deployed as `246c07ac31926e76`.
- Details and all new questions: [ADULT_REPLACEMENT_2026-10-25.md](ADULT_REPLACEMENT_2026-10-25.md).

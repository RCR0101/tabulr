# Tabulr browser stress harness (`e2e/`)

Browser-level regression/stress tests that can't run inside `flutter test` because
they need a real browser, real IndexedDB/Cache Storage, real service workers, and
network-level fault injection. These target the **loading / storage / multi-tab**
failure classes behind the original "Brave, non-incognito, 5–10 min, stuck on
loading" reports.

CI runs `smoke.spec.ts`, `offline.spec.ts` and the compatibility suite on every push
to `main`. The rest are run by hand.

## Compatibility suite (`compat/`)

Opens every student page and the main flows on 9 browser setups (Chrome, Edge,
Firefox, Safari, iPhone, iPad, Android, WhatsApp, Instagram). It uses fake data
in local Firebase emulators and never touches the live project.

```sh
flutter build web --wasm --release --source-maps --dart-define=E2E=true -o build/web-e2e
cd e2e
npx playwright test -c playwright.compat.config.ts --project Chrome --project Safari --project Firefox --reporter=./compat/table-reporter.ts
```

The table of results is written to `compat-results.md`. Stop it with Ctrl+C, or
the emulators keep running. Never deploy `build/web-e2e`.

`WORKERS=5` runs more at once. `crash.spec.ts` crashes the app on purpose and checks that the report names the
right Dart file, so that build also needs `--source-maps`. CI runs the suite in
all 9 setups on every push to `main`.

The Chrome job also pairs the desktop with a separate Pixel 7 browser context in [student-sync.spec.ts](compat/student-sync.spec.ts). It checks an offline selection, an online closure, reconnection, sign-out and return through another account, then simultaneous reopens. It checks both screens and the stored registration rows. From `e2e`, run it alone after the compatibility build.

```sh
npx playwright test -c playwright.compat.config.ts student-sync.spec.ts --project Chrome
```

## Crawler (`crawl/`)

Presses every button on every page, as a computer and as a phone, against the same local
build and made-up data. It writes `test-results/crawl.jsonl` and screenshots. It takes about
half an hour and is for hunting bugs, not for CI.

```sh
npx playwright test -c playwright.crawl.config.ts
```

## Profiler (`profile/`)

Where the time goes: opens the app and every page, scrolls, searches, edits a
timetable and generates one, recording the processor in Chrome each time.

```sh
flutter build web --wasm --release --no-strip-wasm --source-maps --dart-define=E2E=true -o build/web-profile
cd e2e
npx playwright test -c playwright.profile.config.ts   # -g editor for one part
node profile/report.mjs && open test-results/profile/report.html
```

The report ranks the paths and draws a flame graph for each. Every
`.cpuprofile` beside it also opens in Chrome DevTools (Performance) or
speedscope.app. The processor is slowed 4 times, like a cheap phone; `SLOWER=1`
turns that off. Each run starts with an empty browser, so graphics programs are
compiled from scratch, as on a first visit. The tests need Flutter's
screen-reader labels on, which adds some work students don't have. Compare two
runs on the same computer only, and never deploy `build/web-profile`.

### Firebase reads and writes

`profile/firebase.spec.ts` opens every page twice, then edits and saves a
timetable, counting the documents Firestore sends and receives. `report.mjs`
draws them in `test-results/firebase/report.html`. The made-up data is the size
of a real campus only where `profile/seed.ts` makes it so. For real use by day,
run `node scripts/firebase-usage.mjs`.

### Phone checks and install pictures

Both use the same config and build. `-g "tap areas"` lists anything under
44 px that a phone user has to hit. `profile/screens.spec.ts` retakes the
pictures shown before installing (`web/icons/screenshot-*.png`) with made-up
data; look at them before committing.

## Release check (`tests/smoke.spec.ts`)

Starts the real release build and fails on any crash. CI runs it on the files
that will go live. Deploy Production runs it on tabulr.net.

The release job also runs `tests/mobile-smoke.spec.ts` against the same build
with Pixel 7 Chromium and iPhone 14 WebKit emulation. One cold start per engine
checks the guest button, rotation and horizontal overflow, then verifies touch
actionability without signing in. The compatibility matrix still handles real
student workflows on seeded emulators, including iPad and in-app browsers.
The companion checks use a local test page and never contact ERP.

Run the quick checks from `e2e` against a local build on port 8080.

```sh
npx playwright test tests/mobile-smoke.spec.ts tests/registration-companion.spec.ts --project chromium --project webkit --project firefox
```

## Routing (`routing.spec.ts`)

URL behaviour that only exists in a browser: the path URL strategy, deep links
surviving the sign-in wall, and unknown paths not wedging the app.

Every test cold-loads its path, so the whole spec needs the SPA fallback that
Firebase Hosting provides and a plain `http.server` does not — run
`node e2e/serve.mjs` (serves `build/web`, rewrites unknown paths to
`index.html`) or point `BASE_URL` at a deployed build. Without it the spec
skips rather than failing.

One thing it deliberately does **not** cover: watching the browser back button
switch tabs. The shell only exists for a signed-in user — `AuthWrapper` sends
guests to `HomeScreen` and everyone else to the auth screen — so an
unauthenticated harness cannot reach a tab, leave it, and come back. A test
built on `history.pushState` would pass whether or not the app reacted at all,
which is worse than having no test. What *is* asserted is the precondition:
that the engine is in multi-entry history mode, without which Back leaves the
site no matter what the app does. Seeing the tab actually change needs a
signed-in session.

The specs drive the canvas through Flutter's semantics tree (clicking the
`flt-semantics-placeholder` that Flutter renders for screen readers), which is
the only way to see or click anything in a CanvasKit build.

## Prerequisites

- Node 18+.
- A **built, served web app** to point at:
  ```bash
  # from repo root
  flutter build web
  node e2e/serve.mjs     # port 8080
  # …or the fast path for iteration:
  flutter run -d web-server --web-port 8080
  ```
- Playwright + browsers:
  ```bash
  cd e2e
  npm install
  npm run install:browsers
  ```

## Running

```bash
cd e2e
BASE_URL=http://localhost:8080 npm test            # all projects
BASE_URL=http://localhost:8080 npx playwright test --project=chromium-brave-like
BASE_URL=https://your-deployed-build npm test      # against a deployed build
npm run report                                     # open the HTML report
```

The `chromium-brave-like` project approximates Brave's storage posture with
Chromium flags. For the **real** browser, install Brave and run headed against it
via `channel`/`executablePath` in `playwright.config.ts`, or drive it manually
with Shields on/off while watching the console.

## What maps to what (from the stress-test menu)

| # | Area | Where |
|---|------|-------|
| 9  | Network fault injection (stall / abort / latency on Firestore + version.json) | `tests/loading.spec.ts` (route interception — no emulator needed) |
| 10 | Cross-browser first-frame timing | `tests/loading.spec.ts` × the 4 Playwright projects |
| 11 | Corrupt-storage boot-watchdog recovery | `tests/corrupt-storage-recovery.spec.ts` |
| 12 | Multi-tab persistence-lock degradation | `tests/multi-tab.spec.ts` |
| 13 | Monkey / random-gesture soak | see **Flutter integration_test** below |
| 14 | Memory / leak soak | see **DevTools procedure** below |
| 15 | Generator combinatorial blow-up | see **DevTools procedure** below |
| 16 | Offline↔online flapping | Playwright `context.setOffline(true/false)` — extend `loading.spec.ts` |
| 17 | Clock-skew / timezone | launch context with `timezoneId` + a fake `Date` init script |

### #9 alternative — backend-side faults (Firebase emulator + toxiproxy)

Route interception (above) reproduces the *client-observed* stall faithfully and
needs no backend. If you also want to fault the **backend** (permission-denied
bursts, reordered responses, connection resets mid-write):

```bash
firebase emulators:start --only firestore          # emulator on :8080
toxiproxy-cli create fs -l 127.0.0.1:8666 -u 127.0.0.1:8080
toxiproxy-cli toxic add fs -t latency -a latency=300000   # 5-min stall
# point the app's Firestore host at 127.0.0.1:8666, then run the loading specs
```

### #13 — monkey soak (Flutter, not Playwright)

Add `integration_test` + a random-action driver (weighted toward the course-panel
collapse toggle, FAB, save, and back-button mid-save). Run for 30+ min on device/
emulator and watch for `setState after dispose`, double-pop, and animation-vs-
rebuild crashes. Skeleton lives in `integration_test/monkey_test.dart` once the
`integration_test` dev-dependency is added.

### #14 — memory / leak soak (DevTools)

Navigate every screen ~500× (or loop a script) with the DevTools memory profiler
attached; a monotonically climbing heap points at an undisposed `StreamSubscription`
(`_campusSubscription`, `_authSub`), `ValueNotifier`, or tutorial coach-mark
controller.

### #15 — generator blow-up (DevTools)

Feed the TT Generator a dense course set (many courses × many sections) and assert
it bounds its search (timeout/iteration cap) and stays responsive rather than
freezing the isolate or OOMing.

## Notes

- "First frame" is detected via the `#loading` spinner being removed — index.html
  removes it on `flutter-first-frame` and simultaneously clears the boot-watchdog
  counter, so it's a reliable single signal.
- Tests run **serially** (`workers: 1`) because the storage/watchdog tests mutate
  per-origin IndexedDB/localStorage and must not interleave.

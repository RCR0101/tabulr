# Tabulr browser stress harness (`e2e/`)

Browser-level regression/stress tests that can't run inside `flutter test` because
they need a real browser, real IndexedDB/Cache Storage, real service workers, and
network-level fault injection. These target the **loading / storage / multi-tab**
failure classes behind the original "Brave, non-incognito, 5–10 min, stuck on
loading" reports.

CI runs `smoke.spec.ts`, `offline.spec.ts` and the compatibility suite on every push
to `main`. The rest are run by hand.

## Compatibility suite (`compat/`)

Opens every student page and does every main task on 9 browser setups (Chrome, Edge,
Firefox, Safari, iPhone, iPad, Android, WhatsApp, Instagram). It uses fake data
in local Firebase emulators and never touches the live project.

```sh
flutter build web --wasm --release --source-maps --dart-define=E2E=true -o build/web-e2e
cd e2e
npx playwright test -c playwright.compat.config.ts --project Chrome --project Safari --project Firefox --reporter=./compat/table-reporter.ts
```

The table of results is written to `compat-results.md`. Stop it with Ctrl+C, or
the emulators keep running. Never deploy `build/web-e2e`.

| File | What it covers |
| --- | --- |
| `student.spec.ts` | Every page opens, and recovers after the server refuses or never answers |
| `registration.spec.ts` | Registration day: a full section, swapping in a backup course, the server going down or refusing everyone, a slow network, a new student, the window beside ERP, and wrong or late device clocks |
| `addresses.spec.ts` | Links to a timetable, its Registration page and a course: reload, Back, Forward and unsaved changes. Also backup files and jumping to a clash |
| `phone.spec.ts` | The editor at a phone's own size: the whole week, switching a section, free time, Undo, search |
| `keys.spec.ts` | The editor by keyboard and right-click on a computer, and details beside the list on a tablet |
| `tasks.spec.ts` | Every everyday task to the end: what was stored under the real security rules, and what the next visit shows. Also opens every admin tool |
| `admin.spec.ts`, `student-sync.spec.ts`, `crash.spec.ts` | The admin to-do list, two devices at once, crash reports |

The browsers run on Indian time, as students do. Use `laterVisit` for a second
visit: it closes the first window, and crashes in the new one still fail the test.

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
half an hour and is for hunting bugs, not for CI. A crash or a blank page fails the run.

```sh
npx playwright test -c playwright.crawl.config.ts
```

### Things that don't fit (overflows)

A release build never says when a page overflows: it just cuts the page off. So the suites
above can't see it. Run the crawler on a **debug** build instead. It uses four small windows (the last is a phone with its keyboard up):
a short laptop, a small phone and a phone held sideways. A page that doesn't fit then fails.

```sh
flutter build web --wasm --debug --dart-define=E2E=true -o build/web-debug
cd e2e && WEB_ROOT=../build/web-debug npx playwright test -c playwright.crawl.config.ts
```

GitHub does this on every push with less time per page (`layout.yml`). It never holds up a release. `BUDGET` is milliseconds per page.

## Profiler (`profile/`)

Where the time goes: opens the app and every page, scrolls, searches, edits a
timetable and generates one, recording the processor in Chrome each time.

```sh
flutter build web --wasm --release --no-strip-wasm --source-maps --dart-define=E2E=true -o build/web-profile
cd e2e
npx playwright test -c playwright.profile.config.ts profile.spec   # -g editor for one part
node profile/report.mjs && open test-results/profile/report.html
```

Name the file, as above: without it, `screens.spec.ts` runs too and replaces the
pictures in `web/icons`.

The report ranks the paths by longest freeze and draws a flame graph for each. Every
`.cpuprofile` beside it also opens in Chrome DevTools (Performance) or
speedscope.app. The processor is slowed 4 times, like a cheap phone; `SLOWER=1`
turns that off. Each run starts with an empty browser, so graphics programs are
compiled from scratch, as on a first visit. The tests need Flutter's
screen-reader labels on, which adds some work students don't have. Compare two
runs on the same computer only, and never deploy `build/web-profile`.

### Every interaction

`profile/interactions.spec.ts` records a flame graph for every button, text field
and scroll on every page, and for what each button opens, one level down. The
sidebar is measured once, on My timetables.

```sh
WORKERS=4 npx playwright test -c playwright.profile.config.ts interactions   # find the slow ones
npx playwright test -c playwright.profile.config.ts interactions -g "interactions guide"   # then measure
node profile/report.mjs && open test-results/interactions/report.html
```

Four at a time is for finding suspects only: on an M3 Max it read a median 1.55
times too high, and up to 2.8 times. Quote numbers from a run without `WORKERS`.
Each page has 150 seconds, and prints what it had no time for.

Check a long freeze before fixing it: the screen-reader labels can be the whole
cost. Scrolling the guide froze for about 500 ms with them on and 58 ms at most without.

### Smoothness

`profile/smooth.spec.ts` opens and closes what moves on the main pages and prints the longest
waits between two pictures, in about a minute. 17 ms is perfect; over 34 ms can be seen.
`PICTURES=1` also saves pictures part way through.

```sh
npx playwright test -c playwright.profile.config.ts smooth
```

`profile/scroll.spec.ts` scrolls every page, and what opens from them (pop-ups, side panels, admin
tools, generator results), on a laptop and a phone with a processor slowed `SLOWER` times (4 unless
set). It prints how many pictures came late and the longest wait.

```sh
npx playwright test -c playwright.profile.config.ts scroll.spec                      # everything, about 25 minutes
npx playwright test -c playwright.profile.config.ts scroll.spec -g "past papers"     # one place
```

`PICTURES=1` saves what was scrolled in `test-results/scroll`: look, as a tap that missed measures the
page behind. `CPU=<folder>` saves a CPU profile of each. If a page is slow only on the way down on a
phone, look at what rebuilds as the tab strip hides.

### Firebase reads and writes

`profile/firebase.spec.ts` opens every page twice, then edits and saves a
timetable, counting the documents Firestore sends and receives. `report.mjs`
draws them in `test-results/firebase/report.html`. It fails when a visit reads more
than `BUDGET` in the spec. The made-up lists are as long as the real ones were in
January 2027; one that isn't there reads as free, which hid 1,100 reads once. For
real use by day, run `node scripts/firebase-usage.mjs`.

### Phone checks and install pictures

Both use the same config and build. `-g "tap areas"` lists anything under
44 px that a phone user has to hit. `profile/screens.spec.ts` retakes the
pictures shown before installing (`web/icons/screenshot-*.png`) with made-up
data; look at them before committing.

## Stress

`stress/stress.spec.ts` is registration day with everyone on at once: eight
students in the app beside 200 loops of other loads and saves, a server that is
slow and drops requests, an outage with students reloading, taps as fast as they
go, and 41 timetables on a device slowed six times. It also fails if a normal
visit starts using the Workers, which share 100,000 requests a day.

```sh
npx playwright test -c playwright.stress.config.ts   # about 20 minutes, on the compatibility build
```

It runs on the emulators and a made-up campus of Hyderabad's size, one test at a
time. It shows that the app copes, not how fast Google's servers are. Never point
it at the live site.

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

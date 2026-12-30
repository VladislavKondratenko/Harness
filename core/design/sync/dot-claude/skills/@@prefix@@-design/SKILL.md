---
name: @@prefix@@-design
description: Design loop for the web app (web/) and, if present, the mobile app — designer brief first, then the implementation through @@prefix@@-implement, then a designer review on real screenshots, fixes and a second review until P1/P2 are closed. Also polishes an existing screen (review → fixes → review). Use for any new page, panel, chart or visible layout change, and whenever the user says a screen looks wrong.
argument-hint: "Screen or feature, and what is wrong or needed (screenshots welcome)"
user-invocable: true
---

Managed Harness file. First read the supplement `docs/engineering/local/skill-design.md`, if present; it wins on
conflict.

# Screen design: design brief → code → design review

## Input

```text
$ARGUMENTS
```

You are the coordinator. The design is done by the `@@prefix@@-designer` agent, the code by
`@@prefix@@-web-implementer` through the `@@prefix@@-implement` skill, the rule check by `@@prefix@@-reviewer` in React
mode. You set tasks, start the screen for screenshots, assemble the result and talk to the user. Who decides what —
`docs/engineering/design-workflow.md`.

## 0. Which mode

- **Redesign** (a new visual language) — the order from `design-workflow.md`: concept and rules → tokens → shared
  components → screens, each through §1 → §2 → §3. One session is one step or 1–3 screens.
- **New** (page, panel, chart, new screen state) — §1 → §2 → §3.
- **Polishing an existing one** («криво», «обрізається», «злипається», a screenshot) — straight to §3 on the current
  screen, then §2 only for the fixes, then §3 again.
- **Small change in an existing pattern** (field, button, column, menu item) — no design brief: code through
  `@@prefix@@-implement`, then one §3 review at 1280 px in light and dark themes; a second one only if there were P1 or
  P2.
- **Text or a single spacing** — no designer, `@@prefix@@-implement` directly.

A user remark that concerns more than one place: first a dated `LUX*` rule in `docs/engineering/local/design-style.md`,
then the screen fixes. You write the rule and the concept on the designer's explicit word; agents only propose text.

## 1. Design brief (before code)

1. Collect for the designer: the task in the user's words, paths of their screenshots, the reference (link to a Figma
   frame, Storybook, mockup screenshot), the feature brief, needed decisions, API data (endpoints and schema fields or a
   description of what will be). A frame without the `figma` server connected — ask for a screenshot.
2. Run `@@prefix@@-designer`, "Brief" mode. The result is `docs/design/<NN>-<feature>.md` with `UI*` criteria.
3. Read the whole design brief. Questions about the look go to the designer; about the API, dependencies and behaviour
   to the user. Decisions the agent made itself are for review, after approval they go to the decision log.
4. A new token is approved by the designer; a new dependency, API or behaviour change by the user (W34). Without consent
   no code starts.

## 2. Code

The `@@prefix@@-implement` skill, but add to the brief of each `web/` unit:

```text
Design: docs/design/<NN>-<feature>.md — composition, states, widths; acceptance criteria UI… are mandatory.
```

An implementer that cannot meet a criterion within `W*` returns a question and does not deviate silently.

## 3. Design review (on the real screen)

1. **Screen for screenshots.** `preview_start` with the name from `.claude/launch.json` (`npm run dev`). Data: both the
   ordinary and the "bad" states from the design brief: an API stub if the page has one, otherwise a dev server with the
   stack running. A built image does not show the branch code. The user signs in; you do not type passwords or put
   tokens into the browser.
2. Run `@@prefix@@-designer`, "Review" mode: screen address (or screenshots), design brief, `UI*`, the user's words, the
   UX22 and UX48 matrix.
3. P1 and P2 — a new `@@prefix@@-web-implementer` with a list `what — where — fix — criterion`; the same one only if its
   context is small (O9). P3: small ones together, the rest is debt in the design brief.
4. "Web" gates → second review **of the closed findings only** and the `UI*` criteria. Two iterations without closing P1
   and P2 — stop and give the user options with screenshots.

## 4. Documents

The design brief is updated after review: what changed, what remains as debt. Approved decisions go to the project's
decision log. A look the guide describes changed — update its screenshot and text. `*.md` format —
`python tools/check_markdown.py <files>`.

## 5. Report

What changed on the screen, `UI*` criteria (passed / not), "before" and "after" screenshots (paths; show the best to the
user), what remains as debt, questions to the user. Do not call the screen done while P1 or P2 are open or the "Web"
gates are red.

## Mobile app

Only if the project has the `@@prefix@@-mobile-designer` agent. Modes, procedure, priorities and report are the same,
otherwise:

- Designer — `@@prefix@@-mobile-designer`, code — `@@prefix@@-mobile-implementer`; rules — `UX*` per the "Mobile app"
  section and `MR*`; design brief — `docs/design/<NN>-mobile-<screen>.md`.
- **You take the screenshots, before starting the designer.** A new or noticeably changed page: Android and iOS × light
  and dark theme × ordinary and "bad" data (long names, the largest number), 200 % font in the light theme, states from
  the design brief. A small change: one platform, both themes and 200 % font. A screen longer than the window — one more
  shot after scrolling.
- **Data** — only made up. A "bad" state may be substituted in the working copy: the substitution is not committed, and
  the report names it.
- **Android** — first `adb devices`: do not take an emulator with someone else's app. Set the theme explicitly before
  each shot; how to build and run the app is in the supplement.

    ```bash
    adb -s <id> shell cmd uimode night no                       # dark: yes
    adb -s <id> shell settings put system font_scale 2.0        # restore 1.0
    adb -s <id> exec-out screencap -p > <scratchpad>/<screen>-android-light.png
    adb -s <id> exec-out uiautomator dump /dev/tty > <scratchpad>/<screen>-android.xml   # element bounds in px
    adb -s <id> shell wm density                                # to convert px to dp
    ```

- **iOS** — the iOS Simulator tool of the Claude app (`set_appearance`, `screenshot`, `inspect`); the user gives access.
  If the tool asks for permission or refuses, tell the user and wait, do not use `simctl` to get around it. No tool at all —
  `xcrun simctl`: `ui <udid> appearance dark`, `io <udid> screenshot <file>`,
  `ui <udid> content_size accessibility-extra-extra-extra-large` (restore `large`).
- After the screenshots restore theme and font, stop only what you started yourself. Screenshots go to the scratchpad,
  not git. Open them yourself: an empty or mixed-up shot is retaken.
- **Review brief:** screenshots labelled (platform, theme, data, font), screen density, the element bounds file, design
  brief and `UI*`, the user's words. A platform that could not be captured is not covered by the review: the screen is
  not done for it, and the report says so.

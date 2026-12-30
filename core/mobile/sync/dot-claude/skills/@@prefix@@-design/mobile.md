# Mobile app screen: design brief → code → design review

Managed Harness file, a part of the `@@prefix@@-design` skill. Modes, procedure, priorities and report are the same,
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
  If the tool asks for permission or refuses, tell the user and wait, do not use `simctl` to get around it. No tool at
  all — `xcrun simctl`: `ui <udid> appearance dark`, `io <udid> screenshot <file>`,
  `ui <udid> content_size accessibility-extra-extra-extra-large` (restore `large`).
- After the screenshots restore theme and font, stop only what you started yourself. Screenshots go to the scratchpad,
  not git. Open them yourself: an empty or mixed-up shot is retaken.
- **Review brief:** screenshots labelled (platform, theme, data, font), screen density, the element bounds file, design
  brief and `UI*`, the user's words. A platform that could not be captured is not covered by the review: the screen is
  not done for it, and the report says so.

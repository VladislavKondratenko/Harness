# UI/UX design rules

> Managed Harness file: do not edit in the project. Project supplement: `docs/engineering/local/design-style.md`, if
> present; it wins on conflict.
>
> `UX1`–`UX22` are the designer's rules; `UX23`–`UX49` were collected from the practice of several applications
> (2026-12-30), for review by the designer. On conflict, `UX1`–`UX22` win.

Rules for the look and behaviour of screens: what the person sees, how numbers read, how forms, dialogs and states
behave. How to write it in code is in `code-style-react.md` next to it (`W*`), if the project has web. Not here: what is
specific to each product — palette, font, radii, heights, column width, vocabulary. The theme and the project supplement
set them.

Numbers `UX*` are stable: `@@prefix@@-designer` design briefs and design reviews refer to them. Requirement strength:
**mandatory** — a violation only with an exception in the design brief or report (reason, boundary, removal condition);
the rest are defaults, departed from with an explanation. Who adds a new rule and where —
[design-workflow.md](design-workflow.md).

Names in parentheses such as `text.secondary` are from Material UI; in an own design system take its counterpart.

---

## Basics

- **UX1. Shared first (mandatory).** A screen is assembled from the design system or `components/base/`,
  `components/<Subject>/` and theme tokens. A page draws no own button, field, table, colour or spacing. A missing
  variant appears in the theme or a shared component, not on one page (W1, W30, W37).
- **UX2. Hierarchy.** One main question and one main action per screen; the most prominent is what the person looks for
  first. Secondary things use the secondary text colour (`text.secondary`) and quiet buttons (`text`).
- **UX3. 8 px grid.** Spacing is a multiple of `theme.spacing`; identical zones have identical spacing, edges are
  aligned.
- **UX4. Inner padding.** The content of a button, chip, card or row does not touch the border. The theme sets padding
  for the whole element type, not a page CSS module.

## Colour

- **UX5. WCAG 2.2 AA contrast (mandatory).** Text: at least 4.5 : 1 to its background; large text and control borders:
  at least 3 : 1, in both themes.
- **UX6. Colour is not the only carrier of meaning (mandatory).** A state is duplicated by a word, sign or icon; chart
  series differ also by label or shape.
- **UX7. The red rule.** `error` only for what really needs attention, and not on every element.
- **UX23. Surfaces.** A new colour appears as a token in both themes at once. A card is set apart by a thin border or
  soft shadow; noticeable shadows only for menus, lists and dialogs. The dark theme has no "glaring" panels: a banner is
  a faint status tint with the main text colour, and a menu and a list are lighter than the dialog they open over.
- **UX24. Shape by element type (mandatory).** The theme sets rounding and shadow per type: control, card, dialog, chip.
  A page has none of its own. The accent differs noticeably from colours with meaning (error, statuses, object marks):
  ΔE2000 of at least 10 in both themes.

## Numbers and text

- **UX8. Numbers are aligned (mandatory).** Tabular figures, no wrapping, right-aligned in tables; formatting only with
  `format/` functions. Units are those that read well («12 дн», not «288 год»).
- **UX9. Numbers and dates are not truncated (mandatory).** The name shrinks, not the value. Only a name may be
  truncated: `…` and the full text in a tooltip.
- **UX10. Explain in place.** A term or field whose meaning is not clear from its name is explained where the person
  sees it: a line under the field or a tooltip reachable by keyboard. Words follow the project vocabulary, if there is
  one (W29).
- **UX25. Locale format (mandatory).** In Ukrainian: a non-breaking space U+00A0 between thousands and before a unit,
  minus U+2212, date `дд.мм.рррр`. In English: `129,000`, `1 Dec 2026`. A number and the word after it («4 замовлення»)
  are also joined by a non-breaking space.
- **UX26. The longest number (mandatory).** A screen is checked with the largest possible number, not a typical one. A
  tile grows in height, the font does not shrink. A number wider than its tile wraps only between digit groups: the
  minus stays with the first group, the unit with the last. In a "label — value" row every flex wrapper down to the
  label has `min-width: 0`, otherwise it pushes the value off the edge.
- **UX27. Text levels.** Size, weight and font come from the theme `typography`, not set in place. A row status is not
  smaller than the main small level (`body2`). Explanations use the secondary colour, not the disabled one.
- **UX28. Text is optically centred.** The label of a button, chip or field sits in the middle of the height: the space
  above lowercase letters equals the space below the baseline (± 1 px). Fix it with font metrics (`ascent-override`,
  `descent-override`), not local padding. A new font only with such a check.
- **UX43. Same words, briefly.** One term is the same on all screens; an action with a different meaning gets a
  different word. A heading is a noun or question, a button a verb, a confirmation a question naming the object
  («Видалити товар «Лампа»?»). No jargon, decision numbers, codes or emoji. Translations carry the same meaning.
- **UX44. Hints.** One line under a field: what it is and when to change it, better with an example («ціна за упаковку:
  240 за 12 штук»). Longer goes behind a "?" icon by the label. Obvious fields have no hints; a hint does not repeat the
  label, does not go under the pinned header and disappears on touching the page or scrolling.
- **UX45. Show, don't tell.** How something is calculated is explained in the guide and onboarding by an example one can
  try: the person changes a number and sees the effect at once. In view: one or two sentences, the rest under
  «Докладніше». The example calculates like the application, changes no real data, has «Повернути приклад» and works
  from the keyboard.
- **UX49. Incomplete and prepared data do not pass as real (mandatory).** A total missing a component is not presented
  as complete: it shows what is missing. An approximate aggregate has "≈". Made-up or prepared data on screen is marked.

## Layout and controls

- **UX11. Working widths (mandatory).** 1280 px: everything visible, no clipping, no horizontal page scroll. 2000 px and
  wider: text and forms do not stretch into unreadable lines; only tables and charts take the full width.
- **UX12. Action row (mandatory).** Controls in one row have one height and sit on one line; the theme sets height and
  text size.
- **UX13. No browser duplicates.** If a field has its own control (clear, show password), the browser one is removed.
  Check in Edge and Chrome (W37).
- **UX14. A dropdown does not take over the screen.** 5–10 items, then it scrolls inside; the list does not cover its
  field's label.
- **UX29. Phone (mandatory if it is used).** From 360 px the page has no horizontal scroll. A wide table becomes a list
  with labels, a dialog with fields is full screen, the header fits one line. The project supplement says whether phones
  are a target.
- **UX30. Pinned elements do not hide focus.** Pinned headers and panels do not cover the focused element or a newly
  added row: `scroll-margin` / `scroll-padding` by their height.
- **UX31. Buttons.** No all-caps; the text is a verb and object («Додати товар»), "+" only as an icon. The same action
  appears once on a page.
- **UX32. Touch targets (mandatory).** An icon button is at least 40 × 40 px; in a dense action row, the row height
  (UX12). On a phone everything tappable is at least 44 × 44 px.
- **UX33. Search in long lists.** From 11 options: search by typed text, frequent options on top; fewer: a plain list or
  a switch. One control for both cases (W37). The list is no wider than the dialog it opens from.
- **UX34. Concentric content.** A round avatar or icon in a pill has equal offset left and top:
  `(element height − content size) / 2`. The element grows — the offset grows.

## Forms and dialogs

- **UX15. Visible label.** Every field has a label; a placeholder does not replace it, the focus ring or shadow does not
  overlap it.
- **UX16. Error at the field (mandatory).** Validation runs on leaving the field or on submit, not while typing. The
  text under the field says what is wrong and how to fix it; after submit, focus goes to the first field with an error
  (W28).
- **UX17. One main action in a dialog (mandatory).** A dangerous action stands apart, names the consequence and requires
  confirmation; the confirmation focuses «Скасувати» (W24). Esc closes, focus returns to the button that opened it.
- **UX35. Validation without nagging.** An error disappears as soon as the person starts fixing. Input is not blocked;
  the main button is active and pressing it shows what is missing. Fields that appeared after a failed press are not red
  until the next one.
- **UX36. Honest errors.** «Немає з'єднання» and «помилка на сервері» are different texts. On a form: the reason above
  the fields if it does not concern one field; outside a form: «Не вдалося <дія>» and the reason. No server internals or
  codes are visible (W26).
- **UX37. Autofill.** Sign-in and registration fields have `autocomplete` and stable `name` / `id`, a password manager
  works. Autofocus on the first field only on `pointer: fine` devices.
- **UX38. New password twice.** Where the person sets a password there is «Повторіть пароль»; a mismatch shows under it
  per UX35. Password requirements stand under the field before typing, not only in the error.
- **UX39. Dialog structure.** A shared layout: title, scrolling fields, buttons pinned below a line. Focus on the first
  field. During a request the main button shows loading and the dialog does not close. A dialog over a dialog only to
  confirm a dangerous action.
- **UX40. Undo instead of asking.** An action that can really be undone in one click is not confirmed; show «Повернути»
  in a notification instead. No real undo — no such button, UX17 applies.

## States

- **UX18. Loading without jumps.** A skeleton of the real content's size; a part that loads separately has a skeleton
  only within itself (W23).
- **UX19. Empty and error come with an action.** An empty state says what is missing and what to do; an error stays
  within its zone with «Спробувати ще раз», the rest of the screen works.
- **UX20. Success does not steal focus.** A message uses `role="status"`; a failed action is never shown as success
  (W24).

## Tables and lists

- **UX41. Table.** Real headers (`th scope`); a row is not a clickable `tr` but holds a link or button. What the work
  needs (filter, totals panel) is pinned and visible while scrolling. An empty cell is not marked with a dash. An empty
  table and "nothing matches the filter" are different states with different actions.
- **UX42. Long lists.** Up to ~100 rows in full (W31), beyond that in portions with «Показати ще», focus on the first
  new row. Many items and long names do not break tiles or rows.

## Accessibility and verification

- **UX21. Focus, keyboard, motion (mandatory).** Focus is visible on every element, Tab order matches the visual one, a
  chart has a text alternative; `prefers-reduced-motion` turns off non-essential motion (W27).
- **UX22. Screenshots of the real screen (mandatory).** Design review is on a live screen: light and dark themes, 1280
  and 2000 px, ordinary and "bad" data. Alignment, heights and clipping are measured in the DOM, not by eye.
- **UX46. Names for screen readers.** One `h1` per page; order is DOM order, not CSS `order`. An icon button has a name
  with the object («Історія: Лампа»), an icon next to a word has `aria-hidden`, expanding has `aria-expanded`. A live
  value uses `role="status"`, no more than once per save.
- **UX47. Motion.** Animation is short (up to ~200 ms) and explains a state change; nothing blinks or moves on its own.
  A longer drawing in the guide or onboarding plays once, and text and buttons do not wait for it.
- **UX48. Full matrix.** Added to UX22: phone at 360 and 375 px if it is a target (UX29); every language; empty and
  error; Edge and Chrome.

## Mobile app

The rules are written for web. In a native app the meaning applies, not the names of components, tokens and CSS: values
come from the mobile app theme (MR27). A rule not listed in any row is a question to the user.

| On mobile | Rules |
| --- | --- |
| Apply | UX1–UX8, UX10, UX15, UX16, UX18–UX20, UX23, UX25, UX26, UX31, UX33–UX36, UX40, UX42–UX44, UX49 |
| Apply with a difference | UX9, UX11, UX12, UX17, UX21, UX22, UX24, UX27, UX30, UX32, UX39, UX46–UX48 |
| Web only | UX13, UX14, UX28, UX29, UX37, UX38, UX41, UX45 |

- **UX9** — the same things may be truncated; there are no hover tooltips, the full text is on the object's own screen.
- **UX11** — only "no horizontal scroll from 360"; desktop widths do not apply.
- **UX12, UX32** — touch target at least 48 dp (MR29); an action row has one height.
- **UX17, UX39** — the form is full screen; instead of Esc, the system "back".
- **UX21** — no focus rings or Tab; a chart has a text alternative, motion is turned off by the system setting.
- **UX22, UX48** — the screenshot matrix is in `mobile.md` of the `@@prefix@@-design` skill.
- **UX24** — rounding and accent come from the app theme; it also decides shadows and field height.
- **UX27** — levels and colours apply; the font is the one in the mobile theme.
- **UX30** — a focused field is also not hidden behind the keyboard; content stays within system safe areas.
- **UX46** — button names, order and live values are for TalkBack and VoiceOver; `h1` and `aria-*` are web only.
- **UX47** — the same duration; the guide and onboarding exceptions are web only.

## A screen is done when

1. Only shared components and tokens — UX1, UX4, UX23, UX24.
2. One main action, hierarchy readable at first glance, equal spacing — UX2, UX3, UX12, UX17.
3. Contrast in both themes, colour not alone, red used sparingly — UX5–UX7.
4. Numbers aligned, whole and in locale format — UX8, UX9, UX25, UX26.
5. 1280 and 2000 px, and phone where needed — UX11, UX29, UX32.
6. All states exist: loading, empty, nothing found, error, long data — UX18–UX20, UX41, UX42.
7. Forms and dialogs: labels, errors, focus, Esc — UX15–UX17, UX35, UX36, UX39.
8. A repeated click during a request does nothing; a stale response does not overwrite a new one — W24, W19.
9. Everything works from the keyboard, focus is visible — UX21, UX46.
10. Words are consistent, the non-obvious is explained — UX10, UX43, UX44.
11. Screenshots per UX22 and UX48; the report says what is on prepared data (UX49).

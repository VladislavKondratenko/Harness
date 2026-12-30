---
name: harness-sync
description: Roll the current core out to all connected projects, each on its own branch in a separate worktree, run the project's gates and report. Use when the user says "онови проєкти", "синхронізуй", "рознеси зміни", or after core/ changed and the projects should receive it.
---

# Рознести ядро по проєктах

Потрібне слово людини на оновлення. Воно не дозволяє злиття й push у проєктах.

## 1. Перед початком

- Ядро закомічене, ворота зелені.
- `python tools/harness.py news`: є незібране — спершу `harness-collect`, інакше проєкти отримають старіше за власне.
- `python tools/harness.py status -v`: `modified`, `diverged`, `removed-modified` — теж `harness-collect`.

## 2. Кожен проєкт — у своєму worktree

Основної теки не чіпай: там може бути чужа робота.

```sh
git -C <тека> worktree add <тимчасова тека> -b harness/sync-<дата> <робоча гілка>
python tools/harness.py apply <проєкт> --into <тимчасова тека> --dry-run
python tools/harness.py apply <проєкт> --into <тимчасова тека>
```

Код виходу 2 — щось пропущено: назви файли у звіті, `--take-core` без згоди людини не став.

Далі в тій самій теці:

1. Прочитай диф. Змінився номер чи зміст правила — перевір посилання в `CLAUDE.md` і `docs/engineering/local/`.
2. Ворота проєкту. Нове правило ламає старий код — код не переписуй: порахуй порушення й повернися з питанням.
3. Коміт `Update harness` у гілку. Назва коміту й гілки проєкту — за його правилами, якщо вони інші.

Worktree створюєш ти; кроки в ньому для двох і більше проєктів віддай `harness-syncer`, по одному на проєкт. Проте збірки кількох проєктів одночасно не запускай: вони забивають одну машину.

## 3. Звіт людині

Для кожного проєкту: гілка, скільки файлів, ворота (або чому не запускалися), що пропущено, що потребує рішення. Запитай, які гілки зливати.
Після злиття прибери worktree й гілку, переконавшись через `git merge-base --is-ancestor`, що все злито.

# Harness

Спільні правила й інструменти для роботи з [Claude Code](https://claude.com/claude-code) у кількох проєктах: кодстайли, архітектура,
оркестрація агентів, скіли, агенти й перевірки. Зміну роблять тут один раз і розносять по всіх проєктах.

## Модулі

| Модуль | Що дає |
| --- | --- |
| `base` | принципи коду, оркестрація, Git, скіли реалізації, рев'ю й документації |
| `pipeline` | шлях від ідеї до плану: намір → архітектура → roadmap |
| `csharp` | стиль і тести C#, вертикальні зрізи, перевіряльник стилю на Roslyn |
| `services` | gRPC, події, база даних, розгортання на спільній платформі |
| `web` | React і TypeScript |
| `design` | правила UX, робота з дизайнером, дизайн-рев'ю |
| `python`, `rust` | стиль, ворота й агент-виконавець |
| `mobile` | Kotlin Multiplatform і Compose; чернетка |
| `devops` | кластер, GitOps, пайплайни |

## Як почати

Потрібні Git і Python 3.12+; для перевірок C# — .NET 10.

```sh
git config core.hooksPath .githooks
cp .claude/skills/harness-connect-project/projects.example.json projects.local.json
```

Відкрий теку в Claude Code й попроси підключити свій проєкт: скіл `harness-connect-project` заповнить реєстр і проведе далі.
`projects.local.json` ігнорується git, тож твої проєкти в репозиторій не потрапляють.

```sh
python tools/harness.py news          # що нового в harness проєктів
python tools/harness.py status -v     # чим проєкти відрізняються від ядра
python tools/harness.py apply shop    # оновити проєкт із ядра
```

`apply` не перезаписує файли, які правили в проєкті. Як це влаштовано — [docs/harness-format.md](docs/harness-format.md).

## Ліцензія

[MIT](LICENSE).

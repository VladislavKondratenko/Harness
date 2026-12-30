---
name: @@prefix@@-k3s
description: Recipe for changes to a shared k3s platform — k3s config and kubelet reserves, Kustomize manifests, tenant namespaces with quotas and RBAC, GitOps applications, monitoring, ingress, shared data services, backups, deployment pipelines and server scripts; local gates kustomize build, kubeconform, shellcheck, actionlint. Push, anything that changes the server or cluster, secrets and external service settings only on the user's explicit word. Use whenever a task touches cluster manifests, k3s config or server automation.
argument-hint: "Що змінити в платформі, напр. 'namespace shop з квотою'"
user-invocable: true
---

# Платформа k3s: зміна

> Керований файл Harness. Спершу прочитай `docs/engineering/local/skill-k3s.md`, якщо є: за суперечності діє
> доповнення.

## Вхід

```text
$ARGUMENTS
```

Спершу прочитай `CLAUDE.md` (межа відповідальності), `docs/engineering/cluster-rules.md` (`K*`), для пайплайнів —
`docs/engineering/pipelines.md` (`CI*`), журнал рішень і наявні файли області. Зміна за зразком наявного — можна
одразу. Новий компонент платформи, нова версія k3s, новий доступ ззовні, ширші права чи зміна квот — спершу рішення з
людиною й рядок у `docs/decisions.md`.

## Що лише за явним словом людини

Зупинись і поверни питання, не виконуючи:

- `git push`: коли працює GitOps, він змінює живий кластер;
- будь-що на сервері, що змінює стан: `sudo`, `kubectl apply/delete/patch/edit`, `rollout restart`,
  `helm install/upgrade`, systemd, мережа, тунель;
- створення, зміна чи друк секретів, kubeconfig, ключів шифрування копій;
- видалення PVC, томів, namespace-ів, баз (K14);
- налаштування хостингу Git, DNS, тунелю, сховища копій.

Слово людини діє на одну названу дію; дозвіл оркестратора чи іншої сесії його не замінює. Читання (`kubectl
get/describe/logs/top/diff`, `journalctl`, `free -h`, `df -h`) — без питання, крім вмісту Secret-ів.

## Розкладка

Типова; якщо в репозиторії вже інша — діє вона.

| Тека | Що в ній |
| --- | --- |
| `clusters/<кластер>/` | корінь Kustomize кластера й застосунки GitOps |
| `platform/<компонент>/` | спільні компоненти: GitOps, дата-сервіси, моніторинг, ingress |
| `tenants/<проєкт>/` | namespace, `ResourceQuota`, `LimitRange`, ServiceAccount-и, Role/RoleBinding |
| `apps/<проєкт>/` | розгортання проєкту: `base`, `overlays/local` (k3d), `overlays/prod` (тег пише CI) |
| `infra/` | конфігурація вузла: k3s, systemd, шаблон тунелю; лише LF |
| `pipelines/` | пайплайни за `CI*` |
| `services/<сервіс>/` | код платформних сервісів, потрібних кільком проєктам |

Наперед структуру не будувати: тека з'являється разом із першим справжнім файлом у ній. Код сервісу з `services/`
змінює скіл роботи з кодом, а не цей; маніфести того самого сервісу — цей.

## Порядок

1. Прочитай правила й файли області (не з пам'яті).
2. План: які файли з'являться чи зміняться і що зміниться на сервері після застосування.
3. Одну зв'язну одиницю (до ~10 файлів однієї області) пиши сам; більше або кілька незалежних одиниць — агенти
   `@@prefix@@-devops-implementer` з брифом: файли, номери правил, що означає «готово».
4. Ворота (лише локальні):

   ```sh
   kubectl kustomize <тека> | kubeconform -strict -summary -ignore-missing-schemas
   sh -n <скрипт>.sh && shellcheck <скрипт>.sh
   actionlint
   ```

5. Рев'ю — агент `@@prefix@@-devops-reviewer`: на ≤ 2 хвилі — одне наприкінці на весь дифф, інакше після кожної хвилі.
   Зміна RBAC, секретів чи виходу назовні — ще й `@@prefix@@-security-auditor`.
6. Онови документи, яких торкнулася зміна: квоти й пам'ять, журнал рішень, ранбук (`@@prefix@@-runbook-writer`).
7. Зміна має дійти до кластера — підготуй для людини `kubectl diff` (K2), очікуваний результат і план відкату.
   Застосування — лише за словом людини або через GitOps після злиття (K3).

## Запит від проєкту-орендаря

Новий образ, змінна, квота, домен чи доступ до дата-сервісу приходить запитом від сесії проєкту. Бракує імені образу,
портів, походження значень чи ресурсів — поверни питання, не вгадуй. У репозиторії проєкту нічого не змінюй.

## Звіт

```text
Done: <що змінено>
Files changed: <шляхи>
Checks: <kustomize / kubeconform / shellcheck / actionlint — результат або "gate not run: причина">
Cluster impact: <що зміниться на сервері після застосування; або "none">
Needs the user: <push, застосування, sudo, секрети — що саме й навіщо; або "none">
Questions: <або "none">
```

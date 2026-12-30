---
name: @@prefix@@-diagnose
description: Read-only diagnosis of the server and k3s cluster — pods in CrashLoopBackOff or Pending, OOMKilled, memory or disk pressure, site not reachable through the tunnel or ingress, GitOps out of sync, node or hardware health. Uses only reading commands (kubectl get/describe/logs/top/events, journalctl, free, df); returns the cause and a proposed fix that the user approves. Use when something on the server or in the cluster misbehaves.
argument-hint: "Що не так, напр. 'под orders у CrashLoopBackOff'"
user-invocable: true
---

# Діагностика сервера й кластера (лише читання)

> Керований файл Harness. Спершу прочитай `docs/engineering/local/skill-diagnose.md`, якщо є: за суперечності діє
> доповнення.

## Вхід

```text
$ARGUMENTS
```

Як підключитися до сервера — у доповненні або в `CLAUDE.md` проєкту; немає — спитай, не вгадуй. Нічого не змінюй: ні
в кластері, ні в системі, ні у файлах. Фікс пропонуєш, застосовують за словом людини — через Git (K1, K3) або руками
після `kubectl diff` (K2).

## Команди

Дозволено:

- `kubectl get|describe|logs|top|events|diff|auth can-i`, `kubectl get ... -o yaml` — крім Secret-ів: їхнього вмісту
  не читати й не друкувати (K4);
- `systemctl status`, `journalctl -u <юніт> --since ...`, `free -h`, `df -h`, `du -sh`, `uptime`, `sensors`,
  `ss -ltnp`, `crictl ps|logs|images`;
- `sudo -n` — лише для читання і лише для команд, на які людина вже дала дозвіл (наприклад, `smartctl -a`).

Заборонено: `apply`, `delete`, `patch`, `edit`, `rollout`, `scale`, `exec`, `cp`, будь-яке редагування й перезапуск.

У журналах трапляються токени й персональні дані: у звіт — лише потрібний рядок, чутливе замасковане.

## Порядок

1. Симптом → зріз: `kubectl get nodes,pods -A -o wide`, `kubectl top nodes`, `kubectl top pods -A`,
   `kubectl get events -A --sort-by=.lastTimestamp | tail -40`.
2. Звузити до об'єкта: `describe` (причина рестартів, `OOMKilled`, `FailedScheduling`, проби), `logs --previous`.
3. Ресурси: чи впирається под у `limits`, чи вистачає квоти namespace-у, чи нода під `MemoryPressure`/`DiskPressure`
   (K6–K9).
4. Вхід ззовні — ланцюжком: DNS → тунель чи проксі → ingress-контролер → Service/Endpoints → под.
5. Розгортання: що застосував GitOps останнім, чи збігається з Git, чим завершився Job міграцій.
6. Залізо: живлення, температура, стан дисків.

## Звіт

```text
Symptom: <що бачимо>
Cause: <причина з доказом: команда й рядок виводу>
Fix: <що змінити — файл у Git (якого репозиторію) чи дія на сервері; команда kubectl diff для перевірки>
Rollback: <як повернути>
Needs the user: <яка дія потребує слова людини; або "none">
Not checked: <що не вдалося перевірити й чому>
```

Причина в коді чи образі застосунку — фікс у репозиторії проєкту; скажи, в якому й який файл. Проблема повторюється —
запропонуй правило.

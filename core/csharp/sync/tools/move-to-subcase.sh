#!/usr/bin/env sh
# Керований файл Harness: у проєкті не правити.
# Перенесення файлів C# у теки за предметом (A2) без агента: теки, простір імен (S3) і `using` у всьому рішенні.
# Вміст файлів, крім рядків `namespace` і `using`, не змінюється. Робота — в tools/move_to_subcase.py, триває секунди.
#
#   sh tools/move-to-subcase.sh <план>             — виконати план
#   sh tools/move-to-subcase.sh <план> --dry-run   — лише перевірити план
#
# План — текстовий файл, рядок на файл: «старий шлях», пробіл, «новий шлях» (від кореня репозиторію).
# Тести переносяться тим самим планом. Далі — збірка і `sh tools/check-structure.sh --summary`.

set -eu

PYTHONIOENCODING=utf-8 python "$(dirname "$0")/move_to_subcase.py" "$@"

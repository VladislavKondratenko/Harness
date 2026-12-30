#!/usr/bin/env sh
# Managed Harness file: do not edit in the project.
# Moving C# files into folders by subject (A2) without an agent: folders, namespace (S3), `using` across the solution.
# File content is unchanged except `namespace` and `using` lines. tools/move_to_subcase.py does it, in seconds.
#
#   sh tools/move-to-subcase.sh <plan>             — execute the plan
#   sh tools/move-to-subcase.sh <plan> --dry-run   — only check the plan
#
# A plan is a text file, one line per file: "old path", a space, "new path" (from the repository root).
# Tests move with the same plan. Then build and `sh tools/check-structure.sh --summary`.

set -eu

PYTHONIOENCODING=utf-8 python "$(dirname "$0")/move_to_subcase.py" "$@"

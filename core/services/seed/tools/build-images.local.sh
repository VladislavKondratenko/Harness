# shellcheck shell=sh
# What tools/build-images.sh has to know about this project. Harness seed: the file belongs to the project.

# Sites built by npm in web/, one per line: "<target> <npm script> <output folder>".
# More than one is possible: "admin-web build:admin dist-admin".
SITES="web build dist"

# Names of environment variables that change a built site. Their values count as its sources and are never printed.
SITE_VARIABLES=""

# Extra properties of dotnet, for example -p:OpenApiGenerateDocuments=false.
DOTNET_PROPERTIES=""

# Migration bundles of the target `migrate`, one per line: "<bundle> <project folder> <startup project folder>", with the
# same bundle names as in its Dockerfile. Empty: Docker builds that image itself.
# Example: "orders src/Services/Shop.Orders src/Services/Shop.Orders".
MIGRATIONS=""

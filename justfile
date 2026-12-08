# SPDX-FileCopyrightText: 2023 - 2024 Nikita Chernyi
# SPDX-FileCopyrightText: 2023 - 2024 Slavi Pantaleev
# SPDX-FileCopyrightText: 2024 Suguru Hirahara
#
# SPDX-License-Identifier: AGPL-3.0-or-later

# Set inventory from $ANSIBLE_INVENTORY if set, otherwise set the default
inventory := env("ANSIBLE_INVENTORY", "inventory/hosts")

# mise (dev tool version manager)
mise_data_dir := env("MISE_DATA_DIR", justfile_directory() / "var/mise")
mise_trusted_config_paths := justfile_directory() / "mise.toml"
prek_home := env("PREK_HOME", justfile_directory() / "var/prek")
# Environment for project tools and Git hooks: mise and prek keep their data under var/ instead of global directories
mise_env := "env " + quote("MISE_DATA_DIR=" + mise_data_dir) + " " + quote("MISE_TRUSTED_CONFIG_PATHS=" + mise_trusted_config_paths) + " MISE_YES=1" + " " + quote("PREK_HOME=" + prek_home)

# Versions and checksums of the roles installed into roles/galaxy, for detecting local changes to them
installed_roles_file_path := justfile_directory() / "run/installed-roles.yml"

# Shows help
default:
    @{{ quote(just_executable()) }} --list --justfile {{ quote(justfile()) }}

# Adds a new host to the inventory, creating the inventory files if necessary (e.g. `just add-inventory-host example.com 1.2.3.4`)
add-inventory-host domain server_address:
    @{{ quote(justfile_directory() / "bin/add-inventory-host.sh") }} {{ quote(domain) }} {{ quote(server_address) }}

# Pulls external Ansible roles (--force also replaces roles with local changes)
roles *flags:
    @echo "[NOTE] This command just updates the roles, but if you want to update everything at once (playbook, roles, etc.) - use 'just update'"
    @{{ quote(just_executable()) }} --justfile {{ quote(justfile()) }} _install-roles {{ flags }}

# Updates the playbook and installs the necessary Ansible roles pinned in requirements.yml. If a -u flag is passed, also updates the requirements.yml file with new role versions (if available)
update *flags:
    #!/usr/bin/env sh
    set -eu
    if [ -n "{{ flags }}" ] && [ "{{ flags }}" != "-u" ]; then
        echo "Unknown flags passed: {{ flags }}" >&2
        exit 1
    fi
    if [ "{{ flags }}" = "-u" ] && ! [ -x "$(command -v agru)" ]; then
        echo "Updating role versions (-u) requires the agru tool: https://github.com/etkecc/agru#where-to-get" >&2
        exit 1
    fi

    {{ quote(just_executable()) }} --justfile {{ quote(justfile()) }} update-playbook-only

    if [ "{{ flags }}" = "-u" ]; then
        # Only updates the versions pinned in requirements.yml. The roles are installed below.
        echo "Pinning new role versions in requirements.yml…"
        agru -p roles/galaxy/ -no-tui -i=false -u
    fi
    {{ quote(just_executable()) }} --justfile {{ quote(justfile()) }} _install-roles

# Updates the playbook without installing/updating Ansible roles
update-playbook-only:
    @echo "Updating playbook…"
    @git stash -q
    @git pull -q
    @-git stash pop -q

# Invokes mise with the project-local data directory
mise *args: _ensure_mise_data_directory
    @{{ mise_env }} mise {{ args }}

# Runs prek (pre-commit hooks manager) with the given arguments
prek *args: _ensure_mise_tools_installed
    @{{ mise_env }} mise exec -- prek {{ args }}

# Runs pre-commit hooks on staged files
prek-run-on-staged *args: _ensure_mise_tools_installed
    @{{ mise_env }} mise exec -- prek run {{ args }}

# Runs pre-commit hooks on all files
prek-run-on-all *args: _ensure_mise_tools_installed
    @{{ mise_env }} mise exec -- prek run --all-files {{ args }}

# Installs the git hooks for all worktrees. They use the mise shim, so they follow the prek version in mise.toml.
prek-install-git-pre-commit-hook: _ensure_mise_tools_installed
    @{{ mise_env }} mise exec -- prek install --scope repo --hook-command {{ quote(mise_env + " " + quote(mise_data_dir / "shims/prek")) }}

# Runs the playbook with --tags=install-all,ensure-matrix-users-created,start and optional arguments
install-all *extra_args: (run-tags "install-all,ensure-matrix-users-created,start" extra_args)

# Runs installation tasks for a single service
install-service service *extra_args:
    {{ quote(just_executable()) }} --justfile {{ quote(justfile()) }} run \
    --tags=install-{{ service }},start-group \
    --extra-vars=group={{ service }} {{ extra_args }}

# Runs the playbook with --tags=setup-all,ensure-matrix-users-created,start and optional arguments
setup-all *extra_args: (run-tags "setup-all,ensure-matrix-users-created,start" extra_args)

# Runs the playbook with the given list of arguments
run +extra_args: (_install-roles "--quiet")
    ansible-playbook -i {{ inventory }} setup.yml {{ extra_args }}

# Runs the playbook with the given list of comma-separated tags and optional arguments
run-tags tags *extra_args:
    {{ quote(just_executable()) }} --justfile {{ quote(justfile()) }} run --tags={{ tags }} {{ extra_args }}

# Lists all playbook tags, one per line
list-tags: (_install-roles "--quiet")
    #!/usr/bin/env sh
    set -eu
    output=$(ansible-playbook -i {{ quote(inventory) }} setup.yml --list-tags)
    printf '%s\n' "$output" | sed -n 's/.*TASK TAGS: \[\(.*\)\]/\1/p' | tr ',' '\n' | sed 's/^ *//' | sort -u

# Runs the playbook in user-registration mode
register-user username password admin_yes_or_no *extra_args: (_install-roles "--quiet")
    ansible-playbook -i {{ inventory }} setup.yml --tags=register-user --extra-vars="username={{ username }} password={{ password }} admin={{ admin_yes_or_no }}" {{ extra_args }}

# Starts all services
start-all *extra_args: (run-tags "start-all" extra_args)

# Starts a specific service group
start-group group *extra_args:
    @{{ quote(just_executable()) }} --justfile {{ quote(justfile()) }} run-tags start-group --extra-vars="group={{ group }}" {{ extra_args }}

# Stops all services
stop-all *extra_args: (run-tags "stop-all" extra_args)

# Stops a specific service group
stop-group group *extra_args:
    @{{ quote(just_executable()) }} --justfile {{ quote(justfile()) }} run-tags stop-group --extra-vars="group={{ group }}" {{ extra_args }}

# Runs a role's Molecule scenario locally (no argument lists the roles that have one)
molecule *args:
    @{{ quote(justfile_directory() / "bin/molecule.sh") }} {{ args }}

# Removes the Molecule virtualenv and per-role Ansible homes from var/
molecule-clean *args:
    @{{ quote(justfile_directory() / "bin/molecule-clean.sh") }} {{ args }}

# Internal - installs the roles in requirements.yml, keeping roles with local changes
_install-roles *flags:
    @{{ quote(justfile_directory() / "bin/ansible-python.sh") }} {{ quote(justfile_directory() / "bin/install-roles.py") }} \
    --requirements-path={{ quote(justfile_directory() / "requirements.yml") }} \
    --roles-path={{ quote(justfile_directory() / "roles/galaxy") }} \
    --state-path={{ quote(installed_roles_file_path) }} \
    {{ flags }}

# Internal - ensures var/mise and var/prek directories exist
_ensure_mise_data_directory:
    @mkdir -p {{ quote(mise_data_dir) }} {{ quote(prek_home) }}

# Internal - ensures mise tools are installed
_ensure_mise_tools_installed: _ensure_mise_data_directory
    @{{ mise_env }} mise install --quiet

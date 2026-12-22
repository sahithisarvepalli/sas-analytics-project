#!/bin/bash
# Runs once after the container is created (postCreateCommand). Installs what make lint, make
# test, make validate and make sas-run need. The SAS login is asked for later, by
# login_prompt.sh, because this step cannot be relied on to accept typing.
set -euo pipefail

# The workspace is a bind mount owned by the host user.
git config --global --add safe.directory "$PWD"
# A Windows checkout mounted from /mnt/c reports every file as mode-changed.
git config core.fileMode false

# SASPy reaches SAS OnDemand through Java.
sudo apt-get update -qq
sudo apt-get install -y -qq --no-install-recommends default-jre-headless

# pip installs into ~/.local; devcontainer.json puts its bin on PATH.
export PATH="$HOME/.local/bin:$PATH"
# Wheels only: no package setup scripts run at install time.
python -m pip install --no-cache-dir --disable-pip-version-check --only-binary :all: \
    -r ci/requirements.txt -r ondemand/requirements.txt

# saspy.SASsession() finds its settings here without arguments.
mkdir -p ~/.config/saspy
ln -sf "$PWD/ondemand/sascfg_oda.py" ~/.config/saspy/sascfg_personal.py

for rc in ~/.bashrc ~/.zshrc; do
    grep -qs login_prompt.sh "$rc" || echo ". '$PWD/.devcontainer/login_prompt.sh'" >> "$rc"
done

pre-commit install

echo "Dev container ready. Open a new terminal to enter your SAS OnDemand login."

# shellcheck shell=bash
# Sourced from ~/.bashrc and ~/.zshrc, which setup.sh arranges. Asks for the SAS OnDemand login in
# the first VS Code terminal. postAttachCommand did not show the question reliably.
if [ "$TERM_PROGRAM" = vscode ] && [ -t 0 ] && [ ! -f ~/.authinfo ] && [ -z "$SAS_LOGIN_ASKED" ]; then
    export SAS_LOGIN_ASKED=1
    python /workspaces/sas-analytics-project/ondemand/sas_login.py --if-missing
fi

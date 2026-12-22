.PHONY: help install lint lint-python lint-docs lint-sas lint-config test validate site sas-setup sas-login sas-check sas-run

SASJS_CLI = @sasjs/cli@10.12.1

help:
	@echo "  make install   - Install the Python CI tools (ci/requirements.txt)"
	@echo "  make lint      - Lint Python, Markdown, SAS, shell scripts and the workflow"
	@echo "  make test      - Test the SAS log checker"
	@echo "  make validate  - Run the SAS source, saved-log and repo checks"
	@echo "  make site      - Draw the committed results as web pages in site/"
	@echo "  make sas-setup - Install SASPy on your computer (ondemand/requirements.txt)"
	@echo "  make sas-login - Save your SAS OnDemand login and region, outside the repo"
	@echo "  make sas-check - Sign in to SAS OnDemand and show its release"
	@echo "  make sas-run   - Run this branch in SAS OnDemand, check and push the logs"

install:
	python -m pip install -r ci/requirements.txt

# The pre-commit hooks call these targets, so both use the same tools and versions.
lint: lint-python lint-docs lint-sas lint-config

lint-python:
	ruff check ci ondemand
	ruff format --check ci ondemand

lint-docs:
	npx --yes markdownlint-cli@0.50.1 "**/*.md" --ignore node_modules
	python ci/check_doc_links.py

lint-sas:
	npx --yes $(SASJS_CLI) lint

lint-config:
	shellcheck .devcontainer/*.sh
	check-jsonschema --builtin-schema vendor.github-workflows .github/workflows/*.yml

test:
	pytest

validate:
	python ci/check_sas_static.py
	python ci/check_sas_logs.py
	python ci/check_repo_guardrails.py

site:
	python ci/render/build_site.py

sas-setup:
	python -m pip install -r ondemand/requirements.txt

sas-login:
	python ondemand/sas_login.py

sas-check:
	@python ondemand/sas_login.py --if-missing
	python ondemand/run_on_sas.py --check

sas-run:
	@python ondemand/sas_login.py --if-missing
	python ondemand/run_on_sas.py

.PHONY: help install lint test validate sas-setup sas-run

SASJS_CLI = @sasjs/cli@10.12.1

help:
	@echo "  make install   - Install the Python CI tools (ci/requirements.txt)"
	@echo "  make lint      - Lint Python, Markdown and SAS"
	@echo "  make test      - Run the tests of the CI checks"
	@echo "  make validate  - Run the SAS source, saved-log and repo checks"
	@echo "  make sas-setup - Install SASPy on your computer (ondemand/requirements.txt)"
	@echo "  make sas-run   - Run this branch in SAS OnDemand, check and push the logs"

install:
	python -m pip install -r ci/requirements.txt

lint:
	ruff check ci ondemand
	ruff format --check ci ondemand
	npx --yes markdownlint-cli@0.50.1 "**/*.md" --ignore node_modules
	npx --yes $(SASJS_CLI) lint

test:
	pytest

validate:
	python ci/check_sas_static.py
	python ci/check_sas_logs.py
	python ci/check_repo_guardrails.py

sas-setup:
	python -m pip install -r ondemand/requirements.txt

sas-run:
	python ondemand/run_on_sas.py

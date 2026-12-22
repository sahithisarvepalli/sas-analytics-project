.PHONY: help install lint test validate

SASJS_CLI = @sasjs/cli@10.12.1

help:
	@echo "  make install   - Install the Python CI tools (ci/requirements.txt)"
	@echo "  make lint      - Lint Python, Markdown and SAS"
	@echo "  make test      - Run the tests of the CI checks"
	@echo "  make validate  - Run the SAS source, saved-log and repo checks"

install:
	python -m pip install -r ci/requirements.txt

lint:
	ruff check ci
	ruff format --check ci
	npx --yes markdownlint-cli@0.50.1 "**/*.md" --ignore node_modules
	npx --yes $(SASJS_CLI) lint

test:
	pytest

validate:
	python ci/check_sas_static.py
	python ci/check_sas_logs.py
	python ci/check_repo_guardrails.py

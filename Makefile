PY ?= python3

.PHONY: test demo eval check-licenses export-logs all
all: test check-licenses demo

test:
	$(PY) -m unittest discover -s tests -v

check-licenses:
	$(PY) scripts/check_licenses.py

# Offline: match the sample log, build build/report.html. No network, no API keys.
demo:
	$(PY) -m tracelight.cli match data/sample_queries.jsonl --json build/detected.json --report build/report.html
	@echo "open build/report.html"

eval:
	$(PY) -m tracelight.cli eval

# AdGuard Home log -> JSONL (run on the harness host)
export-logs:
	$(PY) -m tracelight.cli export-adguard harness/work/data/querylog.json --out harness/queries.jsonl

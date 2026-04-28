#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

PYTHON_BIN="${PYTHON_BIN:-python3.11}"
VENV_DIR="${VENV_DIR:-.venv311}"
LITEDRAM_CFG="${LITEDRAM_CFG:-configs/litedram_ulx3s_sdr_60_mt48lc.yml}"

if ! command -v "${PYTHON_BIN}" >/dev/null 2>&1; then
  echo "error: ${PYTHON_BIN} not found (set PYTHON_BIN to a Python 3.11+ interpreter)" >&2
  exit 1
fi

if [[ ! -d "${VENV_DIR}" ]]; then
  "${PYTHON_BIN}" -m venv "${VENV_DIR}"
fi

source "${VENV_DIR}/bin/activate"

if ! python - <<'PY'
import importlib.util
import sys
mods = ("litedram", "litex", "migen", "yaml")
missing = [m for m in mods if importlib.util.find_spec(m) is None]
sys.exit(1 if missing else 0)
PY
then
  python -m pip install --upgrade pip setuptools wheel
  python -m pip install litedram litex migen pyyaml
fi

python scripts/patch_litedram_env.py

litedram_gen \
  --name litedram_core \
  --output-dir build/litedram \
  --no-compile \
  "${LITEDRAM_CFG}"

python scripts/postprocess_litedram_core.py build/litedram/gateware/litedram_core.v "${LITEDRAM_CFG}"

echo "Generated: build/litedram/gateware/litedram_core.v"

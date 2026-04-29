#!/usr/bin/env bash
set -euo pipefail

CFG="${LITEDRAM_CFG:-configs/litedram_ulx3s_sdr_25_w9825.yml}"
OUT="build/litedram"
CORE_V="${OUT}/gateware/litedram_core.v"

if [[ -x ".venv311/bin/litedram_gen" ]]; then
  LITEDRAM_GEN=".venv311/bin/litedram_gen"
elif [[ -x ".venv/bin/litedram_gen" ]]; then
  LITEDRAM_GEN=".venv/bin/litedram_gen"
else
  echo "error: litedram_gen not found in .venv311 or .venv." >&2
  exit 1
fi

mkdir -p "${OUT}"

"${LITEDRAM_GEN}" "${CFG}" \
  --name litedram_core \
  --output-dir "${OUT}" \
  --gateware-dir "${OUT}/gateware" \
  --software-dir "${OUT}/software"

python3 scripts/postprocess_litedram_core.py "${CORE_V}"
echo "Generated: ${CORE_V}"

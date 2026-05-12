#!/usr/bin/env bash
set -u -o pipefail

BASE_CFG="${BASE_CFG:-configs/litedram_ulx3s_sdr_25_w9825_safe_native16.yml}"
READ_LATENCIES="${READ_LATENCIES:-2 3 4 5 6}"
WRITE_LATENCIES="${WRITE_LATENCIES:-0}"
LISTEN_SECONDS="${LISTEN_SECONDS:-10}"
SWEEP_ROOT="${SWEEP_ROOT:-build/litedram_sweep}"
CORE_V="build/litedram/gateware/litedram_core.v"
TOP_BIT="top_litedram_clean_25.bit"
RTL_DEFINES="${RTL_DEFINES:--DCPU_NATIVE_16}"
PROGRAM_RETRIES="${PROGRAM_RETRIES:-3}"
PROGRAM_RETRY_DELAY="${PROGRAM_RETRY_DELAY:-2}"

mkdir -p "${SWEEP_ROOT}"

printf "base=%s read_latencies=\"%s\" write_latencies=\"%s\"\n" \
  "${BASE_CFG}" "${READ_LATENCIES}" "${WRITE_LATENCIES}"

for rdlat in ${READ_LATENCIES}; do
  for wrlat in ${WRITE_LATENCIES}; do
    name="rd${rdlat}_wr${wrlat}"
    cfg="${SWEEP_ROOT}/${name}.yml"
    build_dir="build/fpga_litedram_sweep_${name}"
    gen_log="${SWEEP_ROOT}/${name}.gen.log"
    build_log="${SWEEP_ROOT}/${name}.build.log"
    uart_log="${SWEEP_ROOT}/${name}.uart.log"

    sed \
      -e "s/^sdram_phy_read_latency:.*/sdram_phy_read_latency: ${rdlat}/" \
      -e "s/^sdram_phy_write_latency:.*/sdram_phy_write_latency: ${wrlat}/" \
      "${BASE_CFG}" > "${cfg}"

    printf "\n[%s] generate\n" "${name}"
    if ! env LITEDRAM_LOCAL_MODULES=1 LITEDRAM_CFG="${cfg}" ./scripts/gen_litedram_clean25.sh > "${gen_log}" 2>&1; then
      printf "[%s] GEN_FAIL log=%s\n" "${name}" "${gen_log}"
      continue
    fi
    if ! grep -q "inout  wire   \\[15:0\\] sdram_dq" "${CORE_V}" &&
       ! grep -q "input  wire   \\[15:0\\] sdram_dq_i" "${CORE_V}"; then
      printf "[%s] GEN_FAIL no supported SDRAM DQ port found log=%s\n" "${name}" "${gen_log}"
      continue
    fi

    printf "[%s] build\n" "${name}"
    if ! make bit RTL_DEFINES="${RTL_DEFINES}" CLEAN25_CORE="${CORE_V}" BUILD_DIR="${build_dir}" > "${build_log}" 2>&1; then
      printf "[%s] BUILD_FAIL log=%s\n" "${name}" "${build_log}"
      continue
    fi

    printf "[%s] program/listen\n" "${name}"
    prog_rc=1
    attempt=1
    while [[ "${attempt}" -le "${PROGRAM_RETRIES}" ]]; do
      python3 scripts/program_and_listen.py \
        --bit "${build_dir}/${TOP_BIT}" \
        --seconds "${LISTEN_SECONDS}" > "${uart_log}" 2>&1
      prog_rc=$?
      if [[ "${prog_rc}" -ne 1 ]] || ! grep -q "Cannot find JTAG cable" "${uart_log}"; then
        break
      fi
      printf "[%s] program retry %d/%d after JTAG miss\n" \
        "${name}" "${attempt}" "${PROGRAM_RETRIES}"
      sleep "${PROGRAM_RETRY_DELAY}"
      attempt=$((attempt + 1))
    done

    verdict="$(awk -F': ' '/^Verdict:/ {v=$2} END {print v}' "${uart_log}")"
    got="$(awk -F'=' '/first_error_got=/ {print $2}' "${uart_log}" | tail -1)"
    exp="$(awk -F'=' '/first_error_expected=/ {print $2}' "${uart_log}" | tail -1)"
    samples="$(awk '/S0=/ {line=$0} END {print line}' "${uart_log}")"

    printf "[%s] rc=%d verdict=%s got=%s expected=%s\n" \
      "${name}" "${prog_rc}" "${verdict:-UNKNOWN}" "${got:-?}" "${exp:-?}"
    if [[ -n "${samples}" ]]; then
      printf "[%s] %s\n" "${name}" "${samples}"
    fi

    if [[ "${verdict}" == "BIST PASS" ]]; then
      printf "[%s] PASS bit=%s log=%s\n" "${name}" "${build_dir}/${TOP_BIT}" "${uart_log}"
      exit 0
    fi
  done
done

printf "\nNo passing latency point found. Logs are under %s.\n" "${SWEEP_ROOT}"
exit 1

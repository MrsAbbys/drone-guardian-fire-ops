#!/usr/bin/env bash
set -Eeuo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

CC="${CC:-gcc}"
MPI_CC="${MPI_CC:-mpicc}"
MPI_RUNNER="${MPI_RUNNER:-mpirun}"
SIZES="${SIZES:-600}"
STEPS="${STEPS:-150}"
SEED="${SEED:-20260117}"
REPETITIONS="${REPETITIONS:-3}"
WARMUPS="${WARMUPS:-1}"
OMP_THREAD_COUNTS="${OMP_THREAD_COUNTS:-${OMP_NUM_THREADS:-1,2,4,8}}"
MPI_PROCESS_COUNTS="${MPI_PROCESS_COUNTS:-2,4,6}"
OUTPUT_CSV="${OUTPUT_CSV:-results/parallel_benchmark.csv}"
BUILD_DIR="${BUILD_DIR:-.build/fireops-benchmark}"
SMOKE_SIZE="${SMOKE_SIZE:-32}"
SMOKE_STEPS="${SMOKE_STEPS:-12}"

for tool in "$CC" "$MPI_CC" "$MPI_RUNNER"; do
	if ! command -v "$tool" >/dev/null 2>&1; then
		printf 'Error: no se encontró %s en PATH.\n' "$tool" >&2
		exit 1
	fi
done

positive_integer() {
	[[ "$1" =~ ^[1-9][0-9]*$ ]]
}

for value_name in STEPS REPETITIONS SMOKE_SIZE SMOKE_STEPS; do
	value="${!value_name}"
	if ! positive_integer "$value"; then
		printf 'Error: %s debe ser un entero positivo (recibido: %s).\n' \
			"$value_name" "$value" >&2
		exit 1
	fi
done
if (( SMOKE_SIZE < 3 )); then
	printf 'Error: SMOKE_SIZE debe ser al menos 3.\n' >&2
	exit 1
fi
if [[ ! "$WARMUPS" =~ ^(0|[1-9][0-9]*)$ ]]; then
	printf 'Error: WARMUPS debe ser un entero no negativo.\n' >&2
	exit 1
fi

IFS=',' read -r -a SIZE_VALUES <<< "$SIZES"
IFS=',' read -r -a OMP_VALUES <<< "$OMP_THREAD_COUNTS"
IFS=',' read -r -a MPI_VALUES <<< "$MPI_PROCESS_COUNTS"
for value in "${SIZE_VALUES[@]}" "${OMP_VALUES[@]}" "${MPI_VALUES[@]}"; do
	if ! positive_integer "$value"; then
		printf 'Error: tamaños, hilos y procesos deben ser enteros positivos (recibido: %s).\n' \
			"$value" >&2
		exit 1
	fi
done

mkdir -p "$BUILD_DIR" "$(dirname "$OUTPUT_CSV")"
case "$OUTPUT_CSV" in
	/*) ;;
	*) OUTPUT_CSV="$ROOT_DIR/$OUTPUT_CSV" ;;
esac

COMMON_SOURCES=(
	src/common/fire_model.c
	src/common/benchmark_support.c
)
COMMON_FLAGS=(
	-std=c11
	-O3
	-Wall
	-Wextra
	-Wpedantic
	-Werror
	-I src/common
)

"$CC" "${COMMON_FLAGS[@]}" "${COMMON_SOURCES[@]}" src/sequential/main.c \
	-o "$BUILD_DIR/fire_seq"
"$CC" "${COMMON_FLAGS[@]}" -fopenmp "${COMMON_SOURCES[@]}" \
	src/parallel/openmp_main.c -o "$BUILD_DIR/fire_openmp"
"$MPI_CC" "${COMMON_FLAGS[@]}" "${COMMON_SOURCES[@]}" \
	src/parallel/mpi_main.c -o "$BUILD_DIR/fire_mpi"

MPI_EXTRA_ARGS=()
if [[ -n "${MPI_EXTRA_ARGS_TEXT:-}" ]]; then
	read -r -a MPI_EXTRA_ARGS <<< "$MPI_EXTRA_ARGS_TEXT"
fi
MPI_VERSION="$("$MPI_RUNNER" --version 2>&1 || true)"
if [[ "$MPI_VERSION" == *"Open MPI"* ]]; then
	MPI_EXTRA_ARGS+=(--oversubscribe)
	if [[ "$(id -u)" -eq 0 ]]; then
		MPI_EXTRA_ARGS+=(--allow-run-as-root)
	fi
fi

printf 'Validando resultados exactos en grilla %s, pasos %s...\n' \
	"$SMOKE_SIZE" "$SMOKE_STEPS"
"$BUILD_DIR/fire_seq" "$SMOKE_SIZE" "$SMOKE_STEPS" "$SEED" >/dev/null
for threads in "${OMP_VALUES[@]}"; do
	"$BUILD_DIR/fire_openmp" "$SMOKE_SIZE" "$SMOKE_STEPS" "$SEED" "$threads" >/dev/null
done
for processes in "${MPI_VALUES[@]}"; do
	if (( processes > SMOKE_SIZE )); then
		printf 'Error: MPI_PROCESS_COUNTS incluye %s, superior a SMOKE_SIZE=%s.\n' \
			"$processes" "$SMOKE_SIZE" >&2
		exit 1
	fi
	"$MPI_RUNNER" "${MPI_EXTRA_ARGS[@]}" -np "$processes" \
		"$BUILD_DIR/fire_mpi" "$SMOKE_SIZE" "$SMOKE_STEPS" "$SEED" >/dev/null
done

printf 'paradigma,unidades,N,steps,semilla,tiempo_segundos,celdas_quemadas,checksum\n' \
	> "$OUTPUT_CSV"
printf 'Midiendo; CSV: %s\n' "$OUTPUT_CSV"

record_run() {
	local label="$1"
	shift
	local run
	local output
	printf '  %s\n' "$label"
	for ((run = 0; run < WARMUPS; ++run)); do
		"$@" >/dev/null
	done
	for ((run = 0; run < REPETITIONS; ++run)); do
		output="$("$@")"
		if [[ "$(printf '%s\n' "$output" | awk -F, 'NF == 8 {print 1}')" != "1" ]]; then
			printf 'Error: salida CSV inválida del comando: %s\n' "$*" >&2
			exit 1
		fi
		printf '%s\n' "$output" | tee -a "$OUTPUT_CSV"
	done
}

for n in "${SIZE_VALUES[@]}"; do
	if ! positive_integer "$n" || (( n < 3 )); then
		printf 'Error: cada tamaño de grilla N debe ser >= 3 (recibido: %s).\n' "$n" >&2
		exit 1
	fi
	record_run "secuencial" "$BUILD_DIR/fire_seq" "$n" "$STEPS" "$SEED"
	for threads in "${OMP_VALUES[@]}"; do
		record_run "openmp" "$BUILD_DIR/fire_openmp" "$n" "$STEPS" "$SEED" "$threads"
	done
	for processes in "${MPI_VALUES[@]}"; do
		if (( processes > n )); then
			printf 'Error: MPI_PROCESS_COUNTS incluye %s, superior a N=%s.\n' \
				"$processes" "$n" >&2
			exit 1
		fi
		record_run "mpi" "$MPI_RUNNER" "${MPI_EXTRA_ARGS[@]}" -np "$processes" \
			"$BUILD_DIR/fire_mpi" "$n" "$STEPS" "$SEED"
	done
done

printf 'Benchmark completo. Resultados guardados en %s\n' "$OUTPUT_CSV"

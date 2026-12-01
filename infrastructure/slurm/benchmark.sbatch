#!/usr/bin/env bash
#SBATCH --job-name=fireops-benchmark
#SBATCH --nodes=2
#SBATCH --ntasks=6
#SBATCH --cpus-per-task=1
#SBATCH --time=00:20:00
#SBATCH --output=fireops-benchmark-%j.log

set -Eeuo pipefail

module load gcc
module load openmpi

cd "${SLURM_SUBMIT_DIR:?Submit this job from the repository root}"
SIZES="${SIZES:-600}" \
STEPS="${STEPS:-150}" \
REPETITIONS="${REPETITIONS:-3}" \
MPI_PROCESS_COUNTS="${MPI_PROCESS_COUNTS:-2,4,6}" \
	bash scripts/benchmark.sh

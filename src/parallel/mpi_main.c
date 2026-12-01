#include "benchmark_support.h"
#include "fire_model.h"

#include <mpi.h>

#include <inttypes.h>
#include <limits.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>

static void abort_job(const char *message, int rank)
{
	if (rank == 0) {
		fprintf(stderr, "%s\n", message);
	}
	MPI_Abort(MPI_COMM_WORLD, EXIT_FAILURE);
	exit(EXIT_FAILURE);
}

int main(int argc, char **argv)
{
	int rank;
	int world_size;
	int threads;
	int local_success;
	int global_success;
	int verification_success = 1;
	size_t n;
	size_t steps;
	size_t local_rows;
	size_t y_start;
	size_t base_rows;
	size_t remainder;
	size_t step;
	uint64_t seed;
	size_t local_cells;
	size_t buffer_cells;
	uint8_t *state = NULL;
	uint8_t *age = NULL;
	uint8_t *next_state = NULL;
	uint8_t *next_age = NULL;
	uint8_t *swap_buffer;
	uint8_t *gathered_state = NULL;
	uint8_t *gathered_age = NULL;
	int *counts = NULL;
	int *displacements = NULL;
	double started;
	double elapsed = 0.0;
	fire_summary summary;

	MPI_Init(&argc, &argv);
	MPI_Comm_rank(MPI_COMM_WORLD, &rank);
	MPI_Comm_size(MPI_COMM_WORLD, &world_size);
	if (!benchmark_parse_args(argc, argv, 0, &n, &steps, &seed, &threads)) {
		abort_job("Uso: fire_mpi N PASOS SEMILLA", rank);
	}
	(void)threads;
	if ((size_t)world_size > n) {
		abort_job("El número de procesos no puede superar el tamaño N.", rank);
	}

	base_rows = n / (size_t)world_size;
	remainder = n % (size_t)world_size;
	local_rows = base_rows + ((size_t)rank < remainder ? 1U : 0U);
	y_start = (size_t)rank * base_rows
		+ ((size_t)rank < remainder ? (size_t)rank : remainder);
	local_cells = local_rows * n;
	buffer_cells = (local_rows + 2U) * n;

	MPI_Barrier(MPI_COMM_WORLD);
	started = MPI_Wtime();
	state = (uint8_t *)calloc(buffer_cells, sizeof(*state));
	age = (uint8_t *)calloc(buffer_cells, sizeof(*age));
	next_state = (uint8_t *)calloc(buffer_cells, sizeof(*next_state));
	next_age = (uint8_t *)calloc(buffer_cells, sizeof(*next_age));
	local_success = state != NULL && age != NULL
		&& next_state != NULL && next_age != NULL;
	MPI_Allreduce(
		&local_success,
		&global_success,
		1,
		MPI_INT,
		MPI_MIN,
		MPI_COMM_WORLD
	);
	if (!global_success) {
		abort_job("No hay memoria suficiente para la partición MPI.", rank);
	}
	fire_initialize_partition(state, age, n, y_start, local_rows, seed);

	if (rank == 0) {
		counts = (int *)malloc((size_t)world_size * sizeof(*counts));
		displacements = (int *)malloc((size_t)world_size * sizeof(*displacements));
		gathered_state = (uint8_t *)malloc(n * n * sizeof(*gathered_state));
		gathered_age = (uint8_t *)malloc(n * n * sizeof(*gathered_age));
		if (counts == NULL || displacements == NULL
			|| gathered_state == NULL || gathered_age == NULL) {
			abort_job("No hay memoria suficiente para reunir la salida MPI.", rank);
		}
		{
			size_t process;
			size_t offset = 0U;
			for (process = 0; process < (size_t)world_size; ++process) {
				size_t process_rows = base_rows + (process < remainder ? 1U : 0U);
				size_t process_cells = process_rows * n;
				if (process_cells > (size_t)INT_MAX || offset > (size_t)INT_MAX) {
					abort_job("La grilla excede el límite de MPI_Gatherv.", rank);
				}
				counts[process] = (int)process_cells;
				displacements[process] = (int)offset;
				offset += process_cells;
			}
		}
	}

	for (step = 0; step < steps; ++step) {
		int upper_rank = rank > 0 ? rank - 1 : MPI_PROC_NULL;
		int lower_rank = rank + 1 < world_size ? rank + 1 : MPI_PROC_NULL;

		MPI_Sendrecv(
			state + n,
			(int)n,
			MPI_UNSIGNED_CHAR,
			upper_rank,
			0,
			state + (local_rows + 1U) * n,
			(int)n,
			MPI_UNSIGNED_CHAR,
			lower_rank,
			0,
			MPI_COMM_WORLD,
			MPI_STATUS_IGNORE
		);
		MPI_Sendrecv(
			state + local_rows * n,
			(int)n,
			MPI_UNSIGNED_CHAR,
			lower_rank,
			1,
			state,
			(int)n,
			MPI_UNSIGNED_CHAR,
			upper_rank,
			1,
			MPI_COMM_WORLD,
			MPI_STATUS_IGNORE
		);
		fire_step_partition(
			state,
			age,
			next_state,
			next_age,
			n,
			y_start,
			local_rows,
			step,
			seed,
			0
		);
		swap_buffer = state;
		state = next_state;
		next_state = swap_buffer;
		swap_buffer = age;
		age = next_age;
		next_age = swap_buffer;
	}
	MPI_Gatherv(
		state + n,
		(int)local_cells,
		MPI_UNSIGNED_CHAR,
		gathered_state,
		counts,
		displacements,
		MPI_UNSIGNED_CHAR,
		0,
		MPI_COMM_WORLD
	);
	MPI_Gatherv(
		age + n,
		(int)local_cells,
		MPI_UNSIGNED_CHAR,
		gathered_age,
		counts,
		displacements,
		MPI_UNSIGNED_CHAR,
		0,
		MPI_COMM_WORLD
	);

	MPI_Barrier(MPI_COMM_WORLD);
	if (rank == 0) {
		summary = fire_summarize(gathered_state, gathered_age, n * n);
		elapsed = MPI_Wtime() - started;
		verification_success = benchmark_matches_reference(
			n,
			steps,
			seed,
			gathered_state,
			gathered_age
		);
		if (verification_success) {
			printf(
				"mpi,%d,%zu,%zu,%" PRIu64 ",%.9f,%zu,%" PRIu64 "\n",
				world_size,
				n,
				steps,
				seed,
				elapsed,
				summary.burned_cells,
				summary.checksum
			);
		}
	}
	MPI_Bcast(
		&verification_success,
		1,
		MPI_INT,
		0,
		MPI_COMM_WORLD
	);

	free(state);
	free(age);
	free(next_state);
	free(next_age);
	free(gathered_state);
	free(gathered_age);
	free(counts);
	free(displacements);
	MPI_Finalize();
	return verification_success ? EXIT_SUCCESS : EXIT_FAILURE;
}

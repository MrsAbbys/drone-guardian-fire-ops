#include "benchmark_support.h"
#include "fire_model.h"

#include <inttypes.h>
#include <stdio.h>
#include <stdlib.h>

int main(int argc, char **argv)
{
	size_t n;
	size_t steps;
	uint64_t seed;
	int threads;
	uint8_t *state = NULL;
	uint8_t *age = NULL;
	fire_summary summary;
	double started;
	double elapsed;

	if (!benchmark_parse_args(argc, argv, 0, &n, &steps, &seed, &threads)) {
		fprintf(stderr, "Uso: fire_seq N PASOS SEMILLA\n");
		return EXIT_FAILURE;
	}
	(void)threads;
	started = benchmark_monotonic_seconds();
	if (started < 0.0
		|| !fire_simulate(n, steps, seed, 0, &state, &age, &summary)) {
		fprintf(stderr, "No se pudo ejecutar la simulación secuencial.\n");
		return EXIT_FAILURE;
	}
	elapsed = benchmark_monotonic_seconds() - started;
	if (elapsed < 0.0) {
		fprintf(stderr, "No se pudo medir el tiempo monotónico.\n");
		free(state);
		free(age);
		return EXIT_FAILURE;
	}
	printf(
		"secuencial,1,%zu,%zu,%" PRIu64 ",%.9f,%zu,%" PRIu64 "\n",
		n,
		steps,
		seed,
		elapsed,
		summary.burned_cells,
		summary.checksum
	);
	free(state);
	free(age);
	return EXIT_SUCCESS;
}

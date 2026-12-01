#ifndef BENCHMARK_SUPPORT_H
#define BENCHMARK_SUPPORT_H

#include <stddef.h>
#include <stdint.h>

int benchmark_parse_args(
	int argc,
	char **argv,
	int require_threads,
	size_t *n,
	size_t *steps,
	uint64_t *seed,
	int *threads
);

double benchmark_monotonic_seconds(void);
int benchmark_matches_reference(
	size_t n,
	size_t steps,
	uint64_t seed,
	const uint8_t *state,
	const uint8_t *age
);

#endif

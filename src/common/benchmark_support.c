#define _POSIX_C_SOURCE 200809L

#include "benchmark_support.h"

#include "fire_model.h"

#include <errno.h>
#include <limits.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

static int parse_unsigned(const char *text, uint64_t *value)
{
	char *end = NULL;
	unsigned long long parsed;

	if (text == NULL || text[0] == '\0' || text[0] == '-') {
		return 0;
	}
	errno = 0;
	parsed = strtoull(text, &end, 10);
	if (errno != 0 || end == text || *end != '\0') {
		return 0;
	}
	*value = (uint64_t)parsed;
	return 1;
}

int benchmark_parse_args(
	int argc,
	char **argv,
	int require_threads,
	size_t *n,
	size_t *steps,
	uint64_t *seed,
	int *threads
)
{
	uint64_t parsed_n;
	uint64_t parsed_steps;
	uint64_t parsed_seed;
	uint64_t parsed_threads = 1U;
	int expected_argc = require_threads ? 5 : 4;

	if (argc != expected_argc
		|| !parse_unsigned(argv[1], &parsed_n)
		|| !parse_unsigned(argv[2], &parsed_steps)
		|| !parse_unsigned(argv[3], &parsed_seed)
		|| (require_threads && !parse_unsigned(argv[4], &parsed_threads))
		|| parsed_n < 3U
		|| parsed_n > (uint64_t)INT_MAX
		|| parsed_n > (uint64_t)INT_MAX / parsed_n
		|| parsed_steps == 0U
		|| parsed_steps > (uint64_t)SIZE_MAX
		|| parsed_n > (uint64_t)SIZE_MAX
		|| parsed_threads == 0U
		|| parsed_threads > (uint64_t)INT_MAX) {
		return 0;
	}

	*n = (size_t)parsed_n;
	*steps = (size_t)parsed_steps;
	*seed = parsed_seed;
	*threads = (int)parsed_threads;
	return 1;
}

double benchmark_monotonic_seconds(void)
{
	struct timespec now;
	if (clock_gettime(CLOCK_MONOTONIC, &now) != 0) {
		return -1.0;
	}
	return (double)now.tv_sec + (double)now.tv_nsec / 1000000000.0;
}

int benchmark_matches_reference(
	size_t n,
	size_t steps,
	uint64_t seed,
	const uint8_t *state,
	const uint8_t *age
)
{
	uint8_t *reference_state = NULL;
	uint8_t *reference_age = NULL;
	size_t cells = n * n;
	int matches = 0;

	if (!fire_simulate(
			n,
			steps,
			seed,
			0,
			&reference_state,
			&reference_age,
			NULL
		)) {
		fprintf(stderr, "No se pudo calcular la referencia secuencial.\n");
		return 0;
	}
	matches = memcmp(state, reference_state, cells) == 0
		&& memcmp(age, reference_age, cells) == 0;
	free(reference_state);
	free(reference_age);
	if (!matches) {
		fprintf(stderr, "La salida paralela difiere de la referencia secuencial.\n");
	}
	return matches;
}

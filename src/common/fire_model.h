#ifndef FIRE_MODEL_H
#define FIRE_MODEL_H

#include <stddef.h>
#include <stdint.h>

enum fire_state {
	FIRE_HEALTHY = 0,
	FIRE_BURNING = 1,
	FIRE_BURNED = 2,
	FIRE_NO_FUEL = 3
};

typedef struct {
	size_t burned_cells;
	uint64_t checksum;
} fire_summary;

void fire_initialize_partition(
	uint8_t *state,
	uint8_t *age,
	size_t n,
	size_t y_start,
	size_t local_rows,
	uint64_t seed
);

void fire_step_partition(
	const uint8_t *state,
	const uint8_t *age,
	uint8_t *next_state,
	uint8_t *next_age,
	size_t n,
	size_t y_start,
	size_t local_rows,
	size_t step,
	uint64_t seed,
	int use_openmp
);

int fire_simulate(
	size_t n,
	size_t steps,
	uint64_t seed,
	int use_openmp,
	uint8_t **result_state,
	uint8_t **result_age,
	fire_summary *summary
);

fire_summary fire_summarize(const uint8_t *state, const uint8_t *age, size_t cells);

#endif

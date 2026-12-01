#include "fire_model.h"

#include <stdint.h>
#include <stdlib.h>
#include <string.h>

enum {
	FIRE_INITIAL_WIDTH = 3,
	FIRE_BURN_DURATION = 4,
	FIRE_FUEL_PERCENT = 92,
	FIRE_IGNITION_PERMYRIAD = 2200
};

static uint64_t fire_mix64(uint64_t value)
{
	value += UINT64_C(0x9e3779b97f4a7c15);
	value = (value ^ (value >> 30)) * UINT64_C(0xbf58476d1ce4e5b9);
	value = (value ^ (value >> 27)) * UINT64_C(0x94d049bb133111eb);
	return value ^ (value >> 31);
}

static int fire_has_fuel(size_t x, size_t y, size_t n, uint64_t seed)
{
	uint64_t index = (uint64_t)y * (uint64_t)n + (uint64_t)x;
	uint64_t sample = fire_mix64(seed ^ (index * UINT64_C(0xd6e8feb86659fd93)));
	return sample % 100U < FIRE_FUEL_PERCENT;
}

void fire_initialize_partition(
	uint8_t *state,
	uint8_t *age,
	size_t n,
	size_t y_start,
	size_t local_rows,
	uint64_t seed
)
{
	size_t center = n / 2;
	size_t start = center - (FIRE_INITIAL_WIDTH / 2);
	size_t end = start + FIRE_INITIAL_WIDTH;
	size_t row;

	memset(state, FIRE_NO_FUEL, (local_rows + 2U) * n * sizeof(*state));
	memset(age, 0, (local_rows + 2U) * n * sizeof(*age));

	for (row = 0; row < local_rows; ++row) {
		size_t y = y_start + row;
		size_t x;
		uint8_t *state_row = state + (row + 1U) * n;

		for (x = 0; x < n; ++x) {
			state_row[x] = fire_has_fuel(x, y, n, seed)
				? FIRE_HEALTHY
				: FIRE_NO_FUEL;
			if (x >= start && x < end && y >= start && y < end) {
				state_row[x] = FIRE_BURNING;
			}
		}
	}
}

static void fire_update_cell(
	const uint8_t *state,
	const uint8_t *age,
	uint8_t *next_state,
	uint8_t *next_age,
	size_t n,
	size_t local_row,
	size_t global_y,
	size_t x,
	size_t step,
	uint64_t seed
)
{
	size_t row_index = local_row + 1U;
	size_t cell_index = global_y * n + x;
	uint8_t current_state = state[row_index * n + x];

	if (current_state == FIRE_BURNING) {
		uint8_t current_age = age[row_index * n + x];
		if ((unsigned)current_age + 1U >= FIRE_BURN_DURATION) {
			next_state[row_index * n + x] = FIRE_BURNED;
			next_age[row_index * n + x] = 0;
		} else {
			next_state[row_index * n + x] = FIRE_BURNING;
			next_age[row_index * n + x] = (uint8_t)(current_age + 1U);
		}
		return;
	}

	if (current_state != FIRE_HEALTHY) {
		next_state[row_index * n + x] = current_state;
		next_age[row_index * n + x] = 0;
		return;
	}

	{
		int dy;
		for (dy = -1; dy <= 1; ++dy) {
			size_t neighbor_y;
			size_t neighbor_row_index;
			const uint8_t *neighbor_row;
			int dx;

			if ((dy < 0 && global_y == 0U)
				|| (dy > 0 && global_y + 1U >= n)) {
				continue;
			}
			neighbor_y = dy < 0 ? global_y - 1U : global_y + (size_t)dy;
			neighbor_row_index = dy < 0 ? row_index - 1U : row_index + (size_t)dy;
			neighbor_row = state + neighbor_row_index * n;
			for (dx = -1; dx <= 1; ++dx) {
				size_t neighbor_x;
				size_t neighbor_index;
				uint64_t sample;

				if ((dx == 0 && dy == 0)
					|| (dx < 0 && x == 0U)
					|| (dx > 0 && x + 1U >= n)) {
					continue;
				}
				neighbor_x = dx < 0 ? x - 1U : x + (size_t)dx;
				if (neighbor_row[neighbor_x] != FIRE_BURNING) {
					continue;
				}
				neighbor_index = neighbor_y * n + neighbor_x;
				sample = fire_mix64(
					seed
					^ ((uint64_t)cell_index * UINT64_C(0xa0761d6478bd642f))
					^ ((uint64_t)neighbor_index * UINT64_C(0xe7037ed1a0b428db))
					^ ((uint64_t)step * UINT64_C(0x8ebc6af09c88c6e3))
				);
				if (sample % 10000U < FIRE_IGNITION_PERMYRIAD) {
					next_state[row_index * n + x] = FIRE_BURNING;
					next_age[row_index * n + x] = 0;
					return;
				}
			}
		}
	}

	next_state[row_index * n + x] = FIRE_HEALTHY;
	next_age[row_index * n + x] = 0;
}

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
)
{
	long long row;
	long long row_count = (long long)local_rows;

#ifdef _OPENMP
#pragma omp parallel for schedule(static) if (use_openmp)
#else
	(void)use_openmp;
#endif
	for (row = 0; row < row_count; ++row) {
		size_t x;
		size_t global_y = y_start + (size_t)row;
		size_t local_row = (size_t)row;
		for (x = 0; x < n; ++x) {
			fire_update_cell(
				state,
				age,
				next_state,
				next_age,
				n,
				local_row,
				global_y,
				x,
				step,
				seed
			);
		}
	}
}

int fire_simulate(
	size_t n,
	size_t steps,
	uint64_t seed,
	int use_openmp,
	uint8_t **result_state,
	uint8_t **result_age,
	fire_summary *summary
)
{
	size_t rows_with_halo;
	size_t buffer_cells;
	size_t result_cells;
	size_t step;
	uint8_t *state = NULL;
	uint8_t *age = NULL;
	uint8_t *next_state = NULL;
	uint8_t *next_age = NULL;
	uint8_t *swap_buffer;
	uint8_t *output_state = NULL;
	uint8_t *output_age = NULL;

	if (n < FIRE_INITIAL_WIDTH || n > (size_t)-1 / n - 2U) {
		return 0;
	}
	rows_with_halo = n + 2U;
	buffer_cells = rows_with_halo * n;
	result_cells = n * n;
	if (result_cells > (size_t)-1 / sizeof(*output_state)) {
		return 0;
	}

	state = (uint8_t *)calloc(buffer_cells, sizeof(*state));
	age = (uint8_t *)calloc(buffer_cells, sizeof(*age));
	next_state = (uint8_t *)calloc(buffer_cells, sizeof(*next_state));
	next_age = (uint8_t *)calloc(buffer_cells, sizeof(*next_age));
	output_state = (uint8_t *)malloc(result_cells * sizeof(*output_state));
	output_age = (uint8_t *)malloc(result_cells * sizeof(*output_age));
	if (state == NULL || age == NULL || next_state == NULL || next_age == NULL
		|| output_state == NULL || output_age == NULL) {
		free(state);
		free(age);
		free(next_state);
		free(next_age);
		free(output_state);
		free(output_age);
		return 0;
	}

	fire_initialize_partition(state, age, n, 0U, n, seed);
	for (step = 0; step < steps; ++step) {
		fire_step_partition(
			state,
			age,
			next_state,
			next_age,
			n,
			0U,
			n,
			step,
			seed,
			use_openmp
		);
		swap_buffer = state;
		state = next_state;
		next_state = swap_buffer;
		swap_buffer = age;
		age = next_age;
		next_age = swap_buffer;
	}

	memcpy(output_state, state + n, result_cells * sizeof(*output_state));
	memcpy(output_age, age + n, result_cells * sizeof(*output_age));
	if (summary != NULL) {
		*summary = fire_summarize(output_state, output_age, result_cells);
	}
	free(state);
	free(age);
	free(next_state);
	free(next_age);
	*result_state = output_state;
	*result_age = output_age;
	return 1;
}

fire_summary fire_summarize(const uint8_t *state, const uint8_t *age, size_t cells)
{
	fire_summary summary = {0U, UINT64_C(14695981039346656037)};
	size_t index;

	for (index = 0; index < cells; ++index) {
		if (state[index] == FIRE_BURNED) {
			++summary.burned_cells;
		}
		summary.checksum ^= state[index];
		summary.checksum *= UINT64_C(1099511628211);
		summary.checksum ^= age[index];
		summary.checksum *= UINT64_C(1099511628211);
	}
	return summary;
}

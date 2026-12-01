# DRONE GUARDIAN: FIRE OPS

Proyecto académico de simulación individual y respuesta a incendios forestales
con drones, desarrollado en Godot. El repositorio también incluye un benchmark
C reproducible, separado del modelo FireGrid del juego, para comparar una
implementación secuencial con OpenMP y MPI.

## Estructura del repositorio

```text
.
├── project.godot
├── scenes/                       # Escenas del juego Godot
├── scripts/                      # Lógica del juego y herramientas
│   └── benchmark.sh              # Compilación, validación y medición HPC
├── data/
│   └── benchmark_results.csv     # Datos históricos; no son resultados nuevos
├── src/
│   ├── common/                   # Modelo y utilidades compartidas en C
│   ├── sequential/main.c         # Referencia secuencial
│   └── parallel/                 # Versiones OpenMP y MPI
├── infrastructure/
│   ├── hpc/Dockerfile            # Entorno reproducible con GCC y Open MPI
│   └── slurm/benchmark.sbatch    # Ejemplo de envío a un clúster Slurm
├── docker-compose.yml
└── results/                      # CSV generado al ejecutar el benchmark
```

## Clonar y arrancar

Con Docker Desktop (o Docker Engine y Compose) iniciado, desde una terminal:

```bash
git clone https://github.com/MrsAbbys/drone-guardian-fire-ops.git
cd drone-guardian-fire-ops
docker compose up --build --abort-on-container-exit --exit-code-from fireops-benchmark
```

El comando construye el contenedor, ejecuta el benchmark sin interacción y
propaga el resultado del proceso. Al finalizar, las métricas quedan en
`results/parallel_benchmark.csv`. Esta receta ejecuta el benchmark en un
contenedor; no crea el clúster de tres nodos ni valida SSH entre nodos.

## Benchmark secuencial/OpenMP/MPI

El benchmark usa un autómata celular determinista de ocho vecinos, con grilla,
semilla y número de pasos configurables. Cada implementación paralela calcula
su resultado secuencial de referencia y compara **todas** las celdas y sus
edades de combustión antes de reportar un tiempo. MPI distribuye filas e
intercambia halos; OpenMP paraleliza las filas con planificación estática.

Es un modelo sintético para experimentar con paralelismo, no una predicción
física ni el mismo simulador FireGrid integrado al juego. El CSV histórico
[`data/benchmark_results.csv`](data/benchmark_results.csv) se conserva intacto:
sus fuentes originales no están en este repositorio y sus tiempos no son
resultados de la implementación nueva.

### Ejecutar en Linux

Requisitos: Bash, GCC con OpenMP y una instalación MPI con `mpicc` y `mpirun`.

```bash
./scripts/benchmark.sh
```

El script compila los tres binarios, verifica primero la equivalencia exacta en
una grilla pequeña y después ejecuta calentamiento y repeticiones medidas. Los
resultados se escriben en `results/parallel_benchmark.csv`; no se modifica el
CSV histórico.

Parámetros configurables por variables de entorno:

| Variable | Valor predeterminado | Uso |
|---|---:|---|
| `SIZES` | `600` | Lista de tamaños de grilla separados por coma. |
| `STEPS` | `150` | Pasos por ejecución. |
| `SEED` | `20260117` | Semilla determinista. |
| `REPETITIONS` | `3` | Repeticiones medidas por configuración. |
| `WARMUPS` | `1` | Calentamientos no incluidos en el CSV. |
| `OMP_THREAD_COUNTS` | `1,2,4,8` | Cantidad de hilos OpenMP. |
| `OMP_NUM_THREADS` | — | Alternativa de un solo valor cuando no se define `OMP_THREAD_COUNTS`. |
| `MPI_PROCESS_COUNTS` | `2,4,6` | Cantidad de procesos MPI. |
| `OUTPUT_CSV` | `results/parallel_benchmark.csv` | Ruta del CSV de salida. |

Ejemplo corto para comprobar la herramienta:

```bash
SIZES=64 STEPS=20 REPETITIONS=1 WARMUPS=0 \
OMP_THREAD_COUNTS=1,2 MPI_PROCESS_COUNTS=2,4 \
bash scripts/benchmark.sh
```

### Ejecutar con Docker Compose

Desde la raíz del repositorio:

```bash
docker compose up --build --abort-on-container-exit --exit-code-from fireops-benchmark
```

El servicio construye un entorno Ubuntu con GCC, OpenMP y Open MPI, ejecuta el
mismo script y deja el CSV en `results/` del host.

### Informe y resultados entregados

El informe está en `docs/informe-final-equipo07.pdf`. El CSV en
`results/parallel_benchmark.csv` corresponde a una ejecución posterior de
Docker Compose con la configuración predeterminada del script (tres
repeticiones). No debe confundirse con la Tabla 2 del informe, que documenta
otra campaña de diez repeticiones en Windows/MS-MPI. La ejecución Docker quedó
verificada después de generar el informe; Slurm y la ejecución multinodo siguen
sin validarse.

### Ejecutar en Slurm

`infrastructure/slurm/benchmark.sbatch` es un ejemplo para un clúster que
proporcione los módulos `gcc` y `openmpi`. Los nombres de módulos y las
asignaciones de nodos deben ajustarse a las políticas del clúster:

```bash
sbatch infrastructure/slurm/benchmark.sbatch
```

El ejemplo no demuestra que este repositorio se haya ejecutado en un clúster
Slurm ni que se hayan usado nodos físicos independientes.

## Juego y pruebas

Las pruebas Godot se ejecutan con Godot 4.7:

```bash
godot --headless --path . --script res://tests/test_fire_grid.gd
godot --headless --path . --script res://tests/test_fire_grid_firebreak.gd
godot --headless --path . --script res://tests/test_mission_launch_options.gd
godot --headless --path . --script res://tests/test_poisson_disk_sampler.gd
godot --headless --path . --script res://tests/test_wind_system.gd
godot --headless --path . --scene res://tests/test_results_scoring.tscn
godot --headless --path . --scene res://tests/test_fire_grid_runtime.tscn
```

La integración headless conserva las verificaciones del modelo y escenarios;
las comprobaciones de renderizado y partículas se realizan solo cuando existe
`FireGridView`.

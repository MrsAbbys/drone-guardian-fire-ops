# Verificación operativa del Hito 2

- **Fecha:** 2026-12-01 (hora local UTC-04).
- **Rama:** `fix-restaurar-hito2`.
- **Compose evaluado:** `infrastructure/cluster/docker-compose.yml`.
- **Host:** tres contenedores en un mismo equipo Docker; esto no acredita tres nodos físicos.
- **Alcance:** salidas reales de comandos en esta sesión. Las tablas de rendimiento son ejecuciones únicas, no promedios estadísticos.

## 1. Liberar nombres y levantar el Compose restaurado

Se inspeccionaron las etiquetas del contenedor `fireops-master`: el clúster antiguo pertenecía al proyecto Compose `infrastructure` y el comando se ejecutó desde su directorio de trabajo verificado.

```text
docker compose -p infrastructure config --services
fireops-master
fireops-worker1
fireops-worker2
config_exit=0

docker compose -p infrastructure down
Container fireops-master Stopping
Container fireops-worker2 Stopping
Container fireops-worker1 Stopping
Container fireops-master Stopped
Container fireops-master Removing
Container fireops-master Removed
Container fireops-worker2 Stopped
Container fireops-worker2 Removing
Container fireops-worker2 Removed
Container fireops-worker1 Stopped
Container fireops-worker1 Removing
Container fireops-worker1 Removed
Network infrastructure_fireops-net Removing
Network infrastructure_fireops-net Removed
down_exit=0
```

No se usó `-v`; no se borraron volúmenes ni imágenes.

```text
docker ps --filter name=fireops- --format '{{.Names}} {{.Status}}'
(sin salida)

docker ps -a --filter name=fireops- --format '{{.Names}} {{.Status}}'
drone-guardian-fire-ops-fireops-benchmark-1 Exited (0) 22 hours ago
```

El contenedor `fireops-benchmark` está detenido y no es uno de los tres nodos del clúster anterior.

**Estado: CUMPLE** — clúster viejo detenido; no quedan `fireops-master/worker1/worker2`.

El primer `up` antes de bajar el clúster antiguo falló por el nombre fijo del contenedor:

```text
Error response from daemon: Conflict.
The container name "/fireops-master" is already in use.
```

Se resolvió deteniendo únicamente el proyecto antiguo; no se borraron imágenes ni volúmenes.

El nuevo Compose se levantó con el comando solicitado:

```text
docker compose -f infrastructure/cluster/docker-compose.yml up -d --build
Image cluster-fireops-master Built
Image cluster-fireops-worker1 Built
Image cluster-fireops-worker2 Built
Container fireops-master Started
Container fireops-worker1 Started
Container fireops-worker2 Started
```

`docker compose -f infrastructure/cluster/docker-compose.yml ps`:

```text
NAME              IMAGE                     STATUS
fireops-master    cluster-fireops-master    Up
fireops-worker1   cluster-fireops-worker1   Up
fireops-worker2   cluster-fireops-worker2   Up
```

**Estado: CUMPLE** — las tres imágenes se construyeron y los tres servicios quedaron activos.

## 2. Red, resolución de nombres, SSH y toolchain

```text
docker network inspect cluster_fireops-net --format 'name={{.Name}} driver={{.Driver}} containers={{len .Containers}}'
name=cluster_fireops-net driver=bridge containers=3
```

El `docker network inspect cluster_fireops-net` completo mostró los tres miembros: `fireops-master`, `fireops-worker1` y `fireops-worker2`.

```text
docker compose -f infrastructure/cluster/docker-compose.yml exec fireops-master ping -c 1 worker1
PING worker1 (172.20.0.3)
1 packets transmitted, 1 received, 0% packet loss
exit=0

docker compose -f infrastructure/cluster/docker-compose.yml exec fireops-master ping -c 1 worker2
PING worker2 (172.20.0.2)
1 packets transmitted, 1 received, 0% packet loss
exit=0
```

```text
docker compose -f infrastructure/cluster/docker-compose.yml exec --user mpiuser fireops-master ssh -o BatchMode=yes worker1 hostname
worker1
exit=0

docker compose -f infrastructure/cluster/docker-compose.yml exec --user mpiuser fireops-master ssh -o BatchMode=yes worker2 hostname
worker2
exit=0
```

Versiones reales dentro del nuevo contenedor:

```text
gcc --version:   gcc (Ubuntu 13.3.0-6ubuntu2~24.04.1) 13.3.0
g++ --version:   g++ (Ubuntu 13.3.0-6ubuntu2~24.04.1) 13.3.0
mpirun --version: mpirun (Open MPI) 4.1.6
gcc -fopenmp -dM -E -x c /dev/null:
#define _OPENMP 201511
```

**Estado: CUMPLE** — bridge con tres contenedores, DNS/ping entre nodos, SSH por clave y compiladores/MPI/OpenMP presentes.

## 3. Smoke test MPI

El test se compiló desde el repositorio montado:

```text
mpicc /workspace/scripts/smoke_test.c -o /workspace/.build/hito2/smoke_test
exit=0
```

Comando para cuatro ranks, distribuidos entre nodos:

```text
mpirun --hostfile /workspace/infrastructure/cluster/hosts --map-by node -np 4 /workspace/.build/hito2/smoke_test
[DRONE GUARDIAN] Proceso MPI 0 de 4 activo en el nodo: master
[DRONE GUARDIAN] Proceso MPI 3 de 4 activo en el nodo: master
[DRONE GUARDIAN] Proceso MPI 1 de 4 activo en el nodo: worker1
[DRONE GUARDIAN] Proceso MPI 2 de 4 activo en el nodo: worker2
exit=0
```

Comando para doce ranks:

```text
mpirun --hostfile /workspace/infrastructure/cluster/hosts -np 12 /workspace/.build/hito2/smoke_test
Procesos observados: 4 en master, 4 en worker1 y 4 en worker2
exit=0
```

**Estado: CUMPLE** — ambos tamaños finalizaron correctamente. El hostfile se mantiene en LF mediante `infrastructure/cluster/.gitattributes`; sin ello, Open MPI rechazó el archivo CRLF procedente del checkout Windows.

Fallo inicial observado antes de normalizar el hostfile:

```text
Open RTE detected a parse error in the hostfile:
/tmp/.../hosts
It occured on line number 1 on token 1.
```

Se repitieron ambos tamaños con el hostfile LF de la rama y pasaron. También hubo un primer intento de macro OpenMP con comillas mal escapadas en PowerShell (`Syntax error: Unterminated quoted string`, exit 2); la comprobación directa `gcc -fopenmp -dM -E -x c /dev/null` corrigió el método y devolvió `_OPENMP 201511`.

## 4. Compilación, tiempos y conteos

Las fuentes secuencial y OpenMP fueron seleccionadas por historial y resultados
del commit `39170c3862429b6b53b20f0365ef7e4bf973962f` (Moico1, 2026-11-11).
El CSV y el informe técnico que existen en ese mismo commit registran
`T_1=0.117626` s para 600×600 y 150 pasos. En la repetición actual dentro del
contenedor se observó otro tiempo; son mediciones individuales y no se
interpretan como una igualdad de rendimiento entre máquinas.

Se compilaron las tres fuentes seleccionadas dentro del master:

```text
docker compose -f infrastructure/cluster/docker-compose.yml exec fireops-master gcc -O3 -Wall -Wextra -o /tmp/worktree-fire-sim-seq /workspace/src/hito2/sequential/fire_sim_seq.c -lm
docker compose -f infrastructure/cluster/docker-compose.yml exec fireops-master gcc -O3 -Wall -Wextra -fopenmp -o /tmp/worktree-fire-sim-omp /workspace/src/hito2/parallel/fire_sim_omp.c -lm
docker compose -f infrastructure/cluster/docker-compose.yml exec fireops-master mpicc -O3 -Wall -Wextra -o /tmp/worktree-fire-sim-mpi /workspace/src/hito2/parallel/fire_sim_mpi.c
docker compose -f infrastructure/cluster/docker-compose.yml exec fireops-worker1 mpicc -O3 -Wall -Wextra -o /tmp/worktree-fire-sim-mpi /workspace/src/hito2/parallel/fire_sim_mpi.c
docker compose -f infrastructure/cluster/docker-compose.yml exec fireops-worker2 mpicc -O3 -Wall -Wextra -o /tmp/worktree-fire-sim-mpi /workspace/src/hito2/parallel/fire_sim_mpi.c
Resultado: los cinco comandos terminaron con exit 0.
```

Entradas: grilla `600 x 600`, `150` pasos; viento predeterminado `(0.500, 0.500)`, gradiente `0.000`. Cada medición es una ejecución; los tiempos son los impresos por cada programa.

Secuencial se ejecutó como `/tmp/worktree-fire-sim-seq 600 150`. OpenMP se
ejecutó con `OMP_NUM_THREADS=1,2,4,8` y los mismos argumentos. MPI se ejecutó
por separado con `mpirun --hostfile /workspace/infrastructure/cluster/hosts
-np 2`, `-np 4` y `-np 6`, también con `600 150`.

| Versión | Unidades | Tiempo actual (s) | Celdas consumidas | Focos activos |
|---|---:|---:|---:|---:|
| Secuencial | 1 | 0.155579 | 10440 | 1036 |
| OpenMP | 1 hilo | 0.122549 | 10440 | 1036 |
| OpenMP | 2 hilos | 0.079553 | 10440 | 1036 |
| OpenMP | 4 hilos | 0.052256 | 10440 | 1036 |
| OpenMP | 8 hilos | 0.053777 | 10440 | 1036 |
| MPI | 2 procesos | 0.078309 | 10440 | 1036 |
| MPI | 4 procesos | 0.060416 | 10440 | 1036 |
| MPI | 6 procesos | 0.055294 | 10440 | 1036 |

Salidas representativas del programa:

```text
[RESULTADOS T_1] / Tiempo Secuencial (T_1): 0.155579 segundos
Celdas Consumidas: 10440 | Focos Activos: 1036

[RESULTADOS OPENMP T_p] / Tiempo Paralelo (T_p): 0.053777 segundos (8 hilos)
Celdas Consumidas: 10440 | Focos Activos: 1036

[DRONE GUARDIAN: FIRE OPS] Motor Distribuido OpenMPI
Grilla: 600 x 600 | Pasos: 150 | Procesos Clúster: 6
Tiempo Distribuido (T_p): 0.055294 segundos
Celdas Consumidas: 10440 | Focos Activos: 1036
```

**Comparación de correctitud:**

- **Secuencial, OpenMP y MPI: mismos conteos agregados en esta prueba.** Las ocho ejecuciones produjeron `10440` celdas consumidas y `1036` focos activos.
- Las fuentes secuencial/OpenMP elegidas usan el mismo modelo que el MPI restaurado en esta configuración: cuatro vecinos ortogonales, viento, consumo de 15 unidades de combustible por paso y umbral de calor `1.2`.
- Se buscaron todas las versiones del historial de las fuentes originales. `4a776c7` también produjo esos conteos; `39170c3` y `5548e2d` contienen el mismo contenido de fuente y coinciden con el CSV/informe histórico que registra `T_1=0.117626` s. Se seleccionó `39170c3`. La versión posterior `35e3251` produjo `3` consumidas y `688` activas; `4fff7c6` eliminó esos archivos.
- Esta comprobación compara los conteos finales impresos, no el estado de cada celda ni todos los tamaños/parámetros posibles.

| Fuente candidata | Ejecución secuencial | OpenMP, 1 hilo | Resultado |
|---|---|---|---|
| `4a776c7` (2026-11-10, Moico1) | 10440/1036, 0.120725 s | 10440/1036, 0.097211 s | Coincide en conteos; versión anterior. |
| `39170c3` (2026-11-11, Moico1); mismo blob que `5548e2d` (2026-11-25, Abigail) | 10440/1036, 0.155579 s | 10440/1036, 0.122549 s | Seleccionada; su commit incluye el informe/CSV original con `T_1=0.117626` s. |
| `35e3251` (2026-11-26, Abigail) | 3/688, 0.471506 s | 3/688, 0.421768 s | No coincide con el Hito 2 reportado. |

## 5. Huella de memoria

Se añadió el paquete Ubuntu `time` a la imagen del clúster para poder ejecutar `/usr/bin/time -v`.

La primera comprobación de disponibilidad devolvió `test -x /usr/bin/time`, exit `1` (no estaba instalado). Se añadió `time` al Dockerfile del clúster, se reconstruyeron y reiniciaron los tres servicios, y las mediciones siguientes usaron la imagen reconstruida.

`sizeof(Cell)` medido incluyendo la definición de la fuente secuencial:

```text
sizeof(Cell)=12 bytes
```

Huella teórica de los dos arreglos completos secuencial/OpenMP:
`2 * 600 * 600 * 12 = 8,640,000 bytes` (aprox. `8.24 MiB`).

Máximo RSS observado con `/usr/bin/time -v`:

| Programa/configuración | Maximum resident set size |
|---|---:|
| Secuencial | 10056 KiB |
| OpenMP 1 hilo | 10384 KiB |
| OpenMP 2 hilos | 10320 KiB |
| OpenMP 4 hilos | 10360 KiB |
| OpenMP 8 hilos | 10380 KiB |

Para MPI se envolvió cada rank individualmente con `/usr/bin/time -v`; los valores son por proceso, no el total del contenedor:

| MPI ranks | RSS por rank (KiB) | Máximo del grupo |
|---:|---|---:|
| 2 | 18640, 18992 | 18992 KiB |
| 4 | 16560, 16648, 16932, 16756 | 16932 KiB |
| 6 | 16196, 15792, 15996, 15932, 15904, 16076 | 16196 KiB |

Cada wrapper terminó con `Exit status: 0`. Estos RSS incluyen runtime y bibliotecas MPI/OpenMP; no son solo memoria de celdas.

**Estado: CUMPLE** — tamaño de celda, RSS secuencial/OpenMP y RSS individual MPI medidos.

Un primer colector PowerShell mal formado llamó a `docker` sin sus argumentos y devolvió su texto de ayuda; esos datos se descartaron. Las ocho ejecuciones de la tabla se repitieron con comandos corregidos y cada una terminó con exit `0`. La salida `time -v` de MPI se guardó por rank para evitar mezclar las líneas concurrentes.

## 6. CPU con carga MPI y `docker stats`

Se lanzó en segundo plano desde el master:

```text
mpirun --hostfile /workspace/infrastructure/cluster/hosts --map-by node -np 6 /workspace/.build/hito2/fire_sim_mpi 4200 3000
```

Durante esa ejecución (grilla divisible entre 6), `docker stats --no-stream` devolvió:

```text
NAME              CPU %     MEM USAGE / LIMIT     MEM %
fireops-master    200.01%   171.1MiB / 6.669GiB   2.51%
fireops-worker1   200.55%   157.8MiB / 6.669GiB   2.31%
fireops-worker2   200.69%   152.6MiB / 6.669GiB   2.24%
```

El proceso MPI terminó con exit `0`; tiempo distribuido `95.860351` s, `3682490` celdas consumidas y `8407` focos activos. Los tres porcentajes de CPU fueron distintos de cero.

**Estado: CUMPLE**.

## 7. Alcance Git y estado final

```text
git diff --quiet main -- docker-compose.yml scripts/benchmark.sh
protected files unchanged: True
```

También se ejecutó `git diff main --stat`; el conjunto de cambios contiene el README, la infraestructura restaurada, los fuentes Hito 2 y este informe, pero no `docker-compose.yml` de raíz ni `scripts/benchmark.sh`.

El clúster probado es contenerizado y corre en el mismo host Docker. Esta comprobación no valida Slurm ni nodos físicos independientes.

## Resumen

| Requisito | Estado | Evidencia | Qué falló |
|---|---|---|---|
| Bajar solo el proyecto viejo | CUMPLE | `docker compose -p infrastructure down`, exit 0 | Quedó un contenedor benchmark detenido ajeno a los tres nodos. |
| Levantar el Compose restaurado | CUMPLE | Build y `ps`: los tres servicios Up | Primer intento chocó con los nombres del clúster viejo; se resolvió tras `down`. |
| Bridge con tres contenedores | CUMPLE | `cluster_fireops-net`, driver bridge, 3 contenedores | Nada en la ejecución final. |
| DNS, ping y SSH | CUMPLE | Ping 0% pérdida; SSH BatchMode devolvió ambos hostnames | Nada en la ejecución final. |
| GCC/G++, OpenMP y Open MPI | CUMPLE | GCC/G++ 13.3.0, Open MPI 4.1.6, `_OPENMP 201511` | `/usr/bin/time` faltaba al inicio; añadido al Dockerfile y reconstruido. |
| Smoke test MPI, 4 y 12 ranks | CUMPLE | Exit 0; ranks distribuidos por master/worker1/worker2 | Hostfile CRLF falló; corregido con LF persistente. |
| Conteos secuencial/OpenMP/MPI | CUMPLE en esta muestra | Todas las configuraciones: 10440 consumidas, 1036 activas | Se compararon conteos agregados, no el estado celda por celda ni otros parámetros. |
| Memoria y RSS | CUMPLE | `sizeof(Cell)=12`; `/usr/bin/time -v` en seq, OMP y cada rank MPI | RSS incluye runtimes; no es solo la grilla. |
| CPU durante MPI y docker stats | CUMPLE | 200.01%, 200.55%, 200.69% durante ejecución activa | Carga de estrés de 4200×4200 y 3000 pasos, no el caso de 600×600. |
| Archivos protegidos de main | CUMPLE | `git diff --quiet main -- docker-compose.yml scripts/benchmark.sh` | Ninguno. |

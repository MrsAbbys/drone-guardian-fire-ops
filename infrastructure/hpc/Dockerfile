FROM ubuntu:24.04

ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update \
	&& apt-get install -y --no-install-recommends \
		bash \
		build-essential \
		coreutils \
		openmpi-bin \
		libopenmpi-dev \
	&& rm -rf /var/lib/apt/lists/*

WORKDIR /workspace
COPY . /workspace
RUN chmod +x scripts/benchmark.sh \
	&& mkdir -p results

CMD ["./scripts/benchmark.sh"]

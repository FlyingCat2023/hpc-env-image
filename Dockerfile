FROM runpod/base:2.1.1-cuda1320-ubuntu2404

ENV DEBIAN_FRONTEND=noninteractive

# Base toolchain + MPI + BLAS/LAPACK + PETSc
RUN apt-get update -y && apt-get install -y --no-install-recommends \
    build-essential gfortran git cmake ninja-build pkg-config \
    ca-certificates curl wget unzip \
    openmpi-bin libopenmpi-dev \
    libopenblas-dev liblapack-dev \
    petsc-dev \
 && apt-get clean && rm -rf /var/lib/apt/lists/*

# Kokkos 4.4.0 (CUDA) — A40 is Ampere (sm_86)
ARG KOKKOS_TAG=4.4.0
RUN git clone --depth 1 --branch ${KOKKOS_TAG} https://github.com/kokkos/kokkos.git /tmp/kokkos \
 && cmake -S /tmp/kokkos -B /tmp/kokkos/build -G Ninja \
    -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_INSTALL_PREFIX=/opt/hpc/kokkos \
    -DKokkos_ENABLE_CUDA=ON \
    -DKokkos_ENABLE_OPENMP=ON \
    -DKokkos_ENABLE_SERIAL=ON \
    -DKokkos_ARCH_AMPERE86=ON \
 && cmake --build /tmp/kokkos/build \
 && cmake --install /tmp/kokkos/build \
 && rm -rf /tmp/kokkos

# Your Cabana (build from your repo main)
ARG CABANA_REPO=https://github.com/FlyingCat2023/cabana-custom.git
ARG CABANA_REF=main
RUN git clone --depth 1 --branch ${CABANA_REF} ${CABANA_REPO} /tmp/Cabana \
 && cmake -S /tmp/Cabana -B /tmp/Cabana/build -G Ninja \
    -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_INSTALL_PREFIX=/opt/hpc/cabana \
    -DCMAKE_PREFIX_PATH="/opt/hpc/kokkos" \
    -DCMAKE_CXX_COMPILER=mpicxx \
 && cmake --build /tmp/Cabana/build \
 && cmake --install /tmp/Cabana/build \
 && rm -rf /tmp/Cabana

# Make builds find Kokkos + Cabana
ENV CMAKE_PREFIX_PATH=/opt/hpc/cabana:/opt/hpc/kokkos:${CMAKE_PREFIX_PATH}
ENV LD_LIBRARY_PATH=/opt/hpc/cabana/lib:/opt/hpc/cabana/lib64:/opt/hpc/kokkos/lib:/opt/hpc/kokkos/lib64:${LD_LIBRARY_PATH}

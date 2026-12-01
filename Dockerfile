# ============================================================
# HPC CUDA image for A100 (sm_80) with:
#   - Kokkos 4.4.00 (CUDA enabled)
#   - Cabana (from https://github.com/FlyingCat2023/cabana-custom.git, main)
#   - PETSc release branch (CUDA enabled)
#   - Ginkgo v1.9.0 (CUDA enabled)
#
# Base: nvidia/cuda:12.2.0-devel-ubuntu22.04
#
# Install prefixes:
#   /opt/hpc-stack/kokkos
#   /opt/hpc-stack/cabana
#   /opt/hpc-stack/petsc
#   /opt/hpc-stack/ginkgo
# ============================================================

FROM nvidia/cuda:12.2.0-devel-ubuntu22.04

ENV DEBIAN_FRONTEND=noninteractive

# ---- system dependencies ----
RUN apt-get update && apt-get install -y --no-install-recommends \
    build-essential \
    cmake \
    git \
    wget \
    curl \
    ca-certificates \
    pkg-config \
    python3 \
    python3-pip \
    gfortran \
    openmpi-bin \
    libopenmpi-dev \
    libopenblas-dev \
    liblapack-dev \
    && rm -rf /var/lib/apt/lists/*

# Where everything installs
ENV HPC_ROOT=/opt/hpc-stack
RUN mkdir -p ${HPC_ROOT}

# Use MPI compiler wrappers by default (good default for PETSc + MPI apps)
ENV CC=mpicc \
    CXX=mpicxx \
    FC=mpif90

# Optional: pass build parallelism at build time, e.g.
#   docker build --build-arg MAKEFLAGS="-j16" ...
ARG MAKEFLAGS=-j

# ============================================================
# Kokkos 4.4.00
# ============================================================
ARG KOKKOS_VERSION=4.4.00

WORKDIR /tmp
RUN git clone --branch ${KOKKOS_VERSION} --depth 1 https://github.com/kokkos/kokkos.git

WORKDIR /tmp/kokkos
RUN cmake -B build -S . \
      -DCMAKE_BUILD_TYPE=Release \
      -DCMAKE_INSTALL_PREFIX=${HPC_ROOT}/kokkos \
      -DCMAKE_CXX_STANDARD=17 \
      -DKokkos_ENABLE_SERIAL=ON \
      -DKokkos_ENABLE_CUDA=ON \
      -DKokkos_ARCH_AMPERE80=ON \
      -DKokkos_ENABLE_CUDA_LAMBDA=ON \
  && cmake --build build ${MAKEFLAGS} \
  && cmake --install build

# ============================================================
# Cabana (custom repo) - main
# Depends on: Kokkos (find_package(Kokkos 4.1 REQUIRED))
# ============================================================
ARG CABANA_REPO=https://github.com/FlyingCat2023/cabana-custom.git
ARG CABANA_REF=main

WORKDIR /tmp
RUN git clone --branch ${CABANA_REF} --depth 1 ${CABANA_REPO} cabana-custom

# If the repo uses submodules, uncomment:
# RUN cd /tmp/cabana-custom && git submodule update --init --recursive

WORKDIR /tmp/cabana-custom
RUN cmake -B build -S . \
      -DCMAKE_BUILD_TYPE=Release \
      -DCMAKE_INSTALL_PREFIX=${HPC_ROOT}/cabana \
      -DCMAKE_CXX_STANDARD=17 \
      -DCMAKE_PREFIX_PATH=${HPC_ROOT}/kokkos \
      -DCabana_ENABLE_MPI=ON \
      -DCabana_ENABLE_GRID=ON \
      -DCabana_ENABLE_TESTING=OFF \
      -DCabana_ENABLE_EXAMPLES=OFF \
  && cmake --build build ${MAKEFLAGS} \
  && cmake --install build

# ============================================================
# PETSc (release branch)
# ============================================================
ARG PETSC_VERSION=release

WORKDIR /tmp
RUN git clone --branch ${PETSC_VERSION} --depth 1 https://gitlab.com/petsc/petsc.git petsc

WORKDIR /tmp/petsc
RUN ./configure \
      --with-cc=${CC} \
      --with-cxx=${CXX} \
      --with-fc=${FC} \
      --with-cuda=1 \
      --with-debugging=0 \
      --with-blaslapack-lib="-lopenblas" \
      --COPTFLAGS="-O3" \
      --CXXOPTFLAGS="-O3" \
      --FOPTFLAGS="-O3" \
      --prefix=${HPC_ROOT}/petsc \
  && make all ${MAKEFLAGS} \
  && make install

# ============================================================
# Ginkgo v1.9.0
# ============================================================
ARG GINKGO_VERSION=v1.9.0

WORKDIR /tmp
RUN git clone --branch ${GINKGO_VERSION} --depth 1 https://github.com/ginkgo-project/ginkgo.git

WORKDIR /tmp/ginkgo
RUN cmake -B build -S . \
      -DCMAKE_BUILD_TYPE=Release \
      -DCMAKE_INSTALL_PREFIX=${HPC_ROOT}/ginkgo \
      -DCMAKE_CXX_STANDARD=17 \
      -DGINKGO_BUILD_CUDA=ON \
      -DGINKGO_BUILD_REFERENCE=ON \
      -DGINKGO_BUILD_OMP=ON \
      -DGINKGO_CUDA_ARCH="80" \
  && cmake --build build ${MAKEFLAGS} \
  && cmake --install build

# ---- cleanup to reduce image size ----
RUN rm -rf /tmp/*

# ---- environment for downstream builds ----
ENV KOKKOS_ROOT=${HPC_ROOT}/kokkos \
    CABANA_ROOT=${HPC_ROOT}/cabana \
    PETSC_DIR=${HPC_ROOT}/petsc \
    GINKGO_ROOT=${HPC_ROOT}/ginkgo

# Runtime link paths (include both lib and lib64 to be robust)
ENV LD_LIBRARY_PATH=${PETSC_DIR}/lib:${KOKKOS_ROOT}/lib:${CABANA_ROOT}/lib:${CABANA_ROOT}/lib64:${GINKGO_ROOT}/lib:${GINKGO_ROOT}/lib64:${LD_LIBRARY_PATH}

# Handy PATH additions (PETSc ships helper scripts/bins here)
ENV PATH=${PETSC_DIR}/bin:${PATH}

# Default working directory (Runpod typically mounts persistent storage at /workspace)
WORKDIR /workspace

CMD ["bash"]

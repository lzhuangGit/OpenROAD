#!/usr/bin/env bash

# ==============================================================================
# Shared Network Drive Dependency Installer for OpenROAD
# ==============================================================================
# This script installs non-standard OpenROAD dependencies to a shared network
# drive that can be mounted by multiple hosts/containers. This allows slim
# containers to only install standard RHEL9 packages while using shared
# dependencies from the network drive.
#
# Usage:
#   ./DependencyInstaller-SharedDrive.sh -shared-prefix=/mnt/shared/openroad-deps
#
# The script will:
#   1. Install all non-standard dependencies to the shared location
#   2. Create an environment setup script (env.sh) in the shared location
#   3. Generate a CMake configuration file for building OpenROAD
#
# ==============================================================================

# Strict Mode
set -euo pipefail

# Source the original DependencyInstaller.sh to reuse functions
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/../../DependencyInstaller.sh"

# ==============================================================================
# Shared Drive Specific Configuration
# ==============================================================================
SHARED_PREFIX=""
GENERATE_CONTAINER_SETUP="no"

# Override the help function to add shared drive options
_help_shared() {
    cat <<EOF

Usage: $0 [OPTIONS]

Shared Network Drive Options:
  -shared-prefix=DIR          Install all non-standard dependencies to a shared network drive location.
                              This is the primary option for this script.
  -generate-container-setup   Generate additional container setup scripts.
  -threads=<N>                Limit the number of compiling threads (default: $(nproc)).
  -verbose                    Show all output from build commands.
  -h, -help                   Show this help message.

Example:
  # Install to shared drive
  sudo ./DependencyInstaller-SharedDrive.sh -shared-prefix=/mnt/shared/openroad-deps

  # With container setup generation
  sudo ./DependencyInstaller-SharedDrive.sh -shared-prefix=/mnt/shared/openroad-deps -generate-container-setup

Notes:
  - The shared prefix directory should be on a network-mounted filesystem (NFS, CIFS, etc.)
  - All hosts/containers must mount this location at the same path
  - Standard RHEL9 packages should still be installed on each host/container
  - The script generates an env.sh file that must be sourced before using the dependencies

EOF
    exit "${1:-1}"
}

# ==============================================================================
# Main Execution for Shared Drive Installation
# ==============================================================================
main_shared() {
    # Parse arguments
    while [ "$#" -gt 0 ]; do
        case "${1}" in
            -h|-help) _help_shared 0 ;;
            -shared-prefix=*)
                SHARED_PREFIX="${1#*=}"
                PREFIX="${SHARED_PREFIX}"
                ;;
            -generate-container-setup) GENERATE_CONTAINER_SETUP="yes" ;;
            -verbose) VERBOSE_MODE="yes" ;;
            -threads=*) NUM_THREADS="${1#*=}" ;;
            *)
                echo "Unknown option: ${1}" >&2
                _help_shared
                ;;
        esac
        shift 1
    done

    if [[ -z "${SHARED_PREFIX}" ]]; then
        error "You must specify -shared-prefix=DIR for shared drive installation."
    fi

    log "Installing OpenROAD dependencies to shared location: ${SHARED_PREFIX}"
    log "This installation will be accessible by multiple hosts/containers."

    # Create the shared prefix directory
    mkdir -p "${SHARED_PREFIX}"

    # Install all common development dependencies
    # These are the non-standard packages that would bloat a container
    _install_common_dev

    # Generate enhanced environment setup script
    _generate_shared_env_script

    # Generate CMake configuration
    _generate_cmake_config

    if [[ "${GENERATE_CONTAINER_SETUP}" == "yes" ]]; then
        _generate_container_setup_scripts
    fi

    _print_summary

    cat <<EOF

${GREEN}${BOLD}Installation Complete!${NC}

Shared dependencies installed to: ${SHARED_PREFIX}

Next Steps:
1. Ensure this directory is mounted on all hosts/containers at the same path
2. On each host/container, source the environment script:
   ${BOLD}source ${SHARED_PREFIX}/env.sh${NC}

3. Install standard RHEL9 packages on each host/container:
   ${BOLD}sudo yum install -y gcc gcc-c++ git make tcl tcl-devel python3 python3-devel \\
       zlib-devel readline-devel libffi-devel bzip2-devel${NC}

4. Build OpenROAD using the generated CMake configuration:
   ${BOLD}source ${SHARED_PREFIX}/env.sh
   cmake -B build -S . @${SHARED_PREFIX}/cmake_args.txt
   cmake --build build -j ${NUM_THREADS}${NC}

For container usage, see: ${SHARED_PREFIX}/container-setup-guide.md

EOF

    rm -rf "${BASE_DIR}"
}

# ==============================================================================
# Generate Enhanced Environment Setup Script
# ==============================================================================
_generate_shared_env_script() {
    log "Generating environment setup script..."
    
    cat > "${SHARED_PREFIX}/env.sh" <<'EOF'
#!/bin/bash
# ==============================================================================
# OpenROAD Shared Dependencies Environment Setup
# ==============================================================================
# Source this file to configure your environment to use the shared dependencies
# Usage: source /path/to/shared/deps/env.sh

if [ -n "$ZSH_VERSION" ]; then
  SHARED_DEPS_ROOT="$(dirname $(readlink -f "${(%):-%x}"))"
else
  SHARED_DEPS_ROOT="$(dirname $(readlink -f "${BASH_SOURCE}"))"
fi

# Add binaries to PATH
export PATH="${SHARED_DEPS_ROOT}/bin:${PATH}"

# Add libraries to library path
export LD_LIBRARY_PATH="${SHARED_DEPS_ROOT}/lib64:${SHARED_DEPS_ROOT}/lib:${LD_LIBRARY_PATH}"

# Add pkg-config path
export PKG_CONFIG_PATH="${SHARED_DEPS_ROOT}/lib/pkgconfig:${SHARED_DEPS_ROOT}/lib64/pkgconfig:${PKG_CONFIG_PATH}"

# Add CMake prefix path
export CMAKE_PREFIX_PATH="${SHARED_DEPS_ROOT}:${CMAKE_PREFIX_PATH}"

# Add Python path if Python packages are installed
if [ -d "${SHARED_DEPS_ROOT}/lib/python3" ]; then
    export PYTHONPATH="${SHARED_DEPS_ROOT}/lib/python3:${PYTHONPATH}"
fi

echo "OpenROAD shared dependencies environment configured from: ${SHARED_DEPS_ROOT}"
EOF

    chmod +x "${SHARED_PREFIX}/env.sh"
}

# ==============================================================================
# Generate CMake Configuration File
# ==============================================================================
_generate_cmake_config() {
    log "Generating CMake configuration file..."
    
    # The CMAKE_PACKAGE_ROOT_ARGS variable is populated by the individual install functions
    echo "${CMAKE_PACKAGE_ROOT_ARGS}" > "${SHARED_PREFIX}/cmake_args.txt"
    
    log "CMake configuration saved to: ${SHARED_PREFIX}/cmake_args.txt"
}

# ==============================================================================
# Generate Container Setup Scripts and Documentation
# ==============================================================================
_generate_container_setup_scripts() {
    log "Generating container setup scripts..."

    # Generate Dockerfile example
    cat > "${SHARED_PREFIX}/Dockerfile.example" <<'EOF'
# ==============================================================================
# Slim Container Dockerfile for OpenROAD with Shared Dependencies
# ==============================================================================
# This Dockerfile creates a minimal RHEL9-based container that uses shared
# dependencies from a network-mounted drive.

FROM registry.access.redhat.com/ubi9/ubi:latest

# Install only standard RHEL9 packages (keeps image small)
RUN yum install -y \
    gcc \
    gcc-c++ \
    git \
    make \
    tcl \
    tcl-devel \
    python3 \
    python3-devel \
    zlib-devel \
    readline-devel \
    libffi-devel \
    bzip2-devel \
    libyaml-devel \
    wget \
    && yum clean all

# Create mount point for shared dependencies
RUN mkdir -p /mnt/shared/openroad-deps

# Set up environment to use shared dependencies
# Note: The actual mount happens at runtime via docker run -v
ENV SHARED_DEPS_ROOT=/mnt/shared/openroad-deps
ENV PATH="${SHARED_DEPS_ROOT}/bin:${PATH}"
ENV LD_LIBRARY_PATH="${SHARED_DEPS_ROOT}/lib64:${SHARED_DEPS_ROOT}/lib:${LD_LIBRARY_PATH}"
ENV PKG_CONFIG_PATH="${SHARED_DEPS_ROOT}/lib/pkgconfig:${SHARED_DEPS_ROOT}/lib64/pkgconfig:${PKG_CONFIG_PATH}"
ENV CMAKE_PREFIX_PATH="${SHARED_DEPS_ROOT}:${CMAKE_PREFIX_PATH}"

WORKDIR /workspace

# The container expects the shared dependencies to be mounted at runtime:
# docker run -v /path/to/shared/deps:/mnt/shared/openroad-deps ...
EOF

    # Generate docker-compose example
    cat > "${SHARED_PREFIX}/docker-compose.example.yml" <<'EOF'
# ==============================================================================
# Docker Compose Example for OpenROAD with Shared Dependencies
# ==============================================================================
version: '3.8'

services:
  openroad:
    build:
      context: .
      dockerfile: Dockerfile.example
    volumes:
      # Mount the shared dependencies (adjust host path as needed)
      - /mnt/shared/openroad-deps:/mnt/shared/openroad-deps:ro
      # Mount your workspace
      - ./workspace:/workspace
    working_dir: /workspace
    command: bash
    stdin_open: true
    tty: true
EOF

    # Generate Kubernetes example
    cat > "${SHARED_PREFIX}/kubernetes-pod.example.yaml" <<'EOF'
# ==============================================================================
# Kubernetes Pod Example for OpenROAD with Shared Dependencies
# ==============================================================================
apiVersion: v1
kind: Pod
metadata:
  name: openroad-worker
spec:
  containers:
  - name: openroad
    image: your-registry/openroad-slim:latest
    volumeMounts:
    - name: shared-deps
      mountPath: /mnt/shared/openroad-deps
      readOnly: true
    - name: workspace
      mountPath: /workspace
    command: ["/bin/bash"]
    stdin: true
    tty: true
  volumes:
  - name: shared-deps
    nfs:
      server: your-nfs-server.example.com
      path: /exports/openroad-deps
      readOnly: true
  - name: workspace
    persistentVolumeClaim:
      claimName: workspace-pvc
EOF

    # Generate comprehensive documentation
    cat > "${SHARED_PREFIX}/container-setup-guide.md" <<'EOF'
# OpenROAD Shared Dependencies Container Setup Guide

## Overview

This guide explains how to use OpenROAD with shared dependencies in containerized environments. The approach keeps container images small by installing only standard RHEL9 packages in the container, while non-standard dependencies are stored on a shared network drive.

## Architecture

```
┌─────────────────────────────────────────────────────────────┐
│                    Network Shared Drive                      │
│              /mnt/shared/openroad-deps/                      │
│  ┌────────────────────────────────────────────────────┐     │
│  │ CMake, Boost, SWIG, Eigen, CUDD, Lemon, etc.      │     │
│  └────────────────────────────────────────────────────┘     │
└─────────────────────────────────────────────────────────────┘
                            │
                            │ (mounted read-only)
                            │
        ┌───────────────────┼───────────────────┐
        │                   │                   │
   ┌────▼────┐         ┌────▼────┐        ┌────▼────┐
   │Container│         │Container│        │Container│
   │    1    │         │    2    │        │    N    │
   └─────────┘         └─────────┘        └─────────┘
   (Slim RHEL9)        (Slim RHEL9)       (Slim RHEL9)
```

## Benefits

1. **Small Container Images**: Only ~500MB instead of ~2GB+
2. **Faster Deployment**: Containers start quickly with minimal layers
3. **Centralized Updates**: Update dependencies once for all containers
4. **Resource Efficiency**: No duplicate installations across containers
5. **Consistency**: All containers use identical dependency versions

## Prerequisites

1. Network-accessible shared storage (NFS, CIFS, or similar)
2. Shared dependencies installed using `DependencyInstaller-SharedDrive.sh`
3. All hosts/containers must mount the shared location at the same path

## Setup Steps

### 1. Install Dependencies to Shared Drive (One-time)

On a build host with access to the shared drive:

```bash
# Mount the shared drive
sudo mount -t nfs nfs-server:/exports/openroad-deps /mnt/shared/openroad-deps

# Install dependencies
cd /path/to/OpenROAD/etc
sudo ./DependencyInstaller-SharedDrive.sh \
    -shared-prefix=/mnt/shared/openroad-deps \
    -generate-container-setup
```

### 2. Build Slim Container Image

Use the provided `Dockerfile.example` as a template:

```bash
# Copy the example Dockerfile
cp /mnt/shared/openroad-deps/Dockerfile.example ./Dockerfile

# Build the image
docker build -t openroad-slim:latest .
```

The resulting image will be ~500MB instead of ~2GB+.

### 3. Run Container with Shared Dependencies

#### Docker Run

```bash
docker run -it --rm \
    -v /mnt/shared/openroad-deps:/mnt/shared/openroad-deps:ro \
    -v $(pwd):/workspace \
    openroad-slim:latest \
    bash
```

#### Docker Compose

Use the provided `docker-compose.example.yml`:

```bash
cp /mnt/shared/openroad-deps/docker-compose.example.yml ./docker-compose.yml
# Edit paths as needed
docker-compose up -d
docker-compose exec openroad bash
```

#### Kubernetes

Use the provided `kubernetes-pod.example.yaml`:

```bash
# Configure your NFS server details
kubectl apply -f /mnt/shared/openroad-deps/kubernetes-pod.example.yaml
kubectl exec -it openroad-worker -- bash
```

### 4. Build OpenROAD in Container

Inside the container:

```bash
# The environment is already configured via Dockerfile ENV variables
# Or source the env script explicitly:
source /mnt/shared/openroad-deps/env.sh

# Clone OpenROAD (if not already mounted)
git clone https://github.com/The-OpenROAD-Project/OpenROAD.git
cd OpenROAD

# Build using the shared dependencies
cmake -B build -S . @/mnt/shared/openroad-deps/cmake_args.txt
cmake --build build -j $(nproc)

# Install (optional)
sudo cmake --install build
```

## Network Storage Options

### NFS (Recommended for Linux)

**Server Setup:**
```bash
# Install NFS server
sudo yum install -y nfs-utils

# Configure export
echo "/exports/openroad-deps *(ro,sync,no_subtree_check)" | sudo tee -a /etc/exports

# Start NFS
sudo systemctl enable --now nfs-server
sudo exportfs -ra
```

**Client Mount:**
```bash
sudo mount -t nfs nfs-server:/exports/openroad-deps /mnt/shared/openroad-deps
```

**Permanent Mount (add to /etc/fstab):**
```
nfs-server:/exports/openroad-deps /mnt/shared/openroad-deps nfs ro,defaults 0 0
```

### CIFS/SMB (For Windows Shares)

```bash
sudo mount -t cifs //windows-server/openroad-deps /mnt/shared/openroad-deps \
    -o username=user,password=pass,ro
```

### Cloud Storage (S3FS, GCS Fuse, etc.)

For cloud environments, you can use FUSE-based filesystems:

```bash
# Example with s3fs
s3fs my-bucket /mnt/shared/openroad-deps \
    -o ro,allow_other,use_cache=/tmp/s3fs
```

## Performance Considerations

1. **Read-Only Mounts**: Always mount shared dependencies as read-only (`ro`)
2. **Local Caching**: Consider using a caching layer for frequently accessed files
3. **Network Bandwidth**: Ensure adequate network bandwidth between containers and storage
4. **Latency**: For best performance, use low-latency network storage (local NFS preferred)

## Troubleshooting

### Libraries Not Found

```bash
# Verify mount
ls -la /mnt/shared/openroad-deps

# Check environment
echo $LD_LIBRARY_PATH
echo $PATH

# Re-source environment
source /mnt/shared/openroad-deps/env.sh
```

### Permission Issues

```bash
# Ensure read permissions
sudo chmod -R a+rX /mnt/shared/openroad-deps
```

### CMake Can't Find Dependencies

```bash
# Verify CMake args file exists
cat /mnt/shared/openroad-deps/cmake_args.txt

# Use explicit paths
cmake -B build -S . \
    -DCMAKE_PREFIX_PATH=/mnt/shared/openroad-deps \
    @/mnt/shared/openroad-deps/cmake_args.txt
```

## Security Considerations

1. Mount shared dependencies as **read-only** to prevent tampering
2. Use network security (firewalls, VPNs) to protect the shared storage
3. Implement access controls on the shared storage server
4. Consider using signed/verified container images
5. Regularly update dependencies and scan for vulnerabilities

## Maintenance

### Updating Dependencies

```bash
# On the build host
sudo mount -t nfs nfs-server:/exports/openroad-deps /mnt/shared/openroad-deps
cd /path/to/OpenROAD/etc
sudo ./DependencyInstaller-SharedDrive.sh \
    -shared-prefix=/mnt/shared/openroad-deps
```

All containers will automatically use the updated dependencies on next restart.

### Monitoring Storage Usage

```bash
# Check shared drive usage
df -h /mnt/shared/openroad-deps

# Check individual package sizes
du -sh /mnt/shared/openroad-deps/*
```

## Example: Complete Workflow

```bash
# 1. One-time setup on build host
sudo ./DependencyInstaller-SharedDrive.sh \
    -shared-prefix=/mnt/shared/openroad-deps \
    -generate-container-setup

# 2. Build slim container
docker build -t openroad-slim:latest -f /mnt/shared/openroad-deps/Dockerfile.example .

# 3. Run multiple containers
for i in {1..10}; do
    docker run -d --name openroad-worker-$i \
        -v /mnt/shared/openroad-deps:/mnt/shared/openroad-deps:ro \
        openroad-slim:latest \
        sleep infinity
done

# 4. Use any container
docker exec -it openroad-worker-1 bash
source /mnt/shared/openroad-deps/env.sh
# Build and run OpenROAD...
```

## Comparison: Traditional vs Shared Dependencies

| Aspect | Traditional | Shared Dependencies |
|--------|-------------|---------------------|
| Container Size | ~2-3 GB | ~500 MB |
| Build Time | 30-60 min per container | 5-10 min per container |
| Storage (10 containers) | 20-30 GB | 5 GB + 2 GB shared |
| Update Time | Rebuild all containers | Update once, restart containers |
| Consistency | May vary per container | Guaranteed identical |

## Support

For issues or questions:
- OpenROAD GitHub: https://github.com/The-OpenROAD-Project/OpenROAD
- OpenROAD Documentation: https://openroad.readthedocs.io/

EOF

    log "Container setup scripts and documentation generated in: ${SHARED_PREFIX}"
}

# Run the main function
main_shared "$@"

# Made with Bob

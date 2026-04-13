# OpenROAD Shared Dependencies Guide

## Overview

This guide explains how to install OpenROAD dependencies to a shared network drive and use them across multiple hosts and containers. This approach is ideal for:

- **Container environments**: Keep container images slim (~500MB vs ~2GB+)
- **Multi-host deployments**: Share dependencies across multiple physical/virtual machines
- **Development teams**: Ensure consistent dependency versions across all developers
- **CI/CD pipelines**: Reduce build times and storage requirements

## Architecture

```
┌─────────────────────────────────────────────────────────────────┐
│                    Shared Network Drive (NFS/CIFS)               │
│                  /mnt/shared/openroad-deps/                      │
│  ┌──────────────────────────────────────────────────────────┐   │
│  │ Non-Standard Dependencies (installed once):              │   │
│  │ - CMake 3.31.9                                           │   │
│  │ - Boost 1.89.0                                           │   │
│  │ - SWIG 4.3.0                                             │   │
│  │ - Eigen 3.4                                              │   │
│  │ - CUDD 3.0.0                                             │   │
│  │ - Lemon 1.3.1                                            │   │
│  │ - spdlog 1.15.0                                          │   │
│  │ - gtest 1.17.0                                           │   │
│  │ - Abseil 20260107.0                                      │   │
│  │ - Bison 3.8.2                                            │   │
│  │ - Flex 2.6.4                                             │   │
│  │ - OR-Tools 9.14.6206                                     │   │
│  └──────────────────────────────────────────────────────────┘   │
└─────────────────────────────────────────────────────────────────┘
                            │
                            │ (mounted read-only)
                            │
        ┌───────────────────┼───────────────────┬──────────────────┐
        │                   │                   │                  │
   ┌────▼────┐         ┌────▼────┐        ┌────▼────┐       ┌────▼────┐
   │ Host 1  │         │Container│        │Container│       │ Host N  │
   │         │         │    1    │        │    2    │       │         │
   └─────────┘         └─────────┘        └─────────┘       └─────────┘
   Standard RHEL9      Slim RHEL9         Slim RHEL9        Standard RHEL9
   packages only       image (~500MB)     image (~500MB)    packages only
```

## Quick Start

### 1. Install Dependencies to Shared Drive (One-Time Setup)

On a build host with access to the shared network drive:

```bash
# Clone OpenROAD repository
git clone https://github.com/The-OpenROAD-Project/OpenROAD.git
cd OpenROAD/etc

# Make scripts executable
chmod +x DependencyInstaller-SharedDrive.sh configure-host-for-shared-deps.sh

# Mount your shared drive (example with NFS)
sudo mkdir -p /mnt/shared/openroad-deps
sudo mount -t nfs nfs-server.example.com:/exports/openroad-deps /mnt/shared/openroad-deps

# Install dependencies to shared location
sudo ./DependencyInstaller-SharedDrive.sh \
    -shared-prefix=/mnt/shared/openroad-deps \
    -generate-container-setup \
    -threads=$(nproc)
```

This will take 30-60 minutes and install all non-standard dependencies to the shared location.

### 2. Configure Hosts to Use Shared Dependencies

On each host that needs to use OpenROAD:

```bash
# Mount the shared drive
sudo mount -t nfs nfs-server.example.com:/exports/openroad-deps /mnt/shared/openroad-deps

# Configure the host
sudo ./configure-host-for-shared-deps.sh \
    -shared-path=/mnt/shared/openroad-deps

# Or with auto-mount configuration
sudo ./configure-host-for-shared-deps.sh \
    -shared-path=/mnt/shared/openroad-deps \
    -setup-auto-mount \
    -nfs-server=nfs-server.example.com \
    -nfs-export=/exports/openroad-deps
```

### 3. Build OpenROAD

```bash
# Source the environment
source /mnt/shared/openroad-deps/env.sh

# Clone and build OpenROAD
git clone https://github.com/The-OpenROAD-Project/OpenROAD.git
cd OpenROAD
cmake -B build -S . @/mnt/shared/openroad-deps/cmake_args.txt
cmake --build build -j $(nproc)
```

## Detailed Setup Instructions

### Setting Up the Shared Network Drive

#### Option 1: NFS (Recommended for Linux)

**On the NFS Server:**

```bash
# Install NFS server
sudo yum install -y nfs-utils  # RHEL/CentOS
# or
sudo apt-get install -y nfs-kernel-server  # Ubuntu/Debian

# Create export directory
sudo mkdir -p /exports/openroad-deps
sudo chmod 755 /exports/openroad-deps

# Configure NFS export
echo "/exports/openroad-deps *(ro,sync,no_subtree_check,no_root_squash)" | \
    sudo tee -a /etc/exports

# Apply configuration
sudo exportfs -ra

# Start NFS service
sudo systemctl enable --now nfs-server
```

**On Client Hosts:**

```bash
# Install NFS client
sudo yum install -y nfs-utils  # RHEL/CentOS
# or
sudo apt-get install -y nfs-common  # Ubuntu/Debian

# Create mount point
sudo mkdir -p /mnt/shared/openroad-deps

# Mount (temporary)
sudo mount -t nfs nfs-server:/exports/openroad-deps /mnt/shared/openroad-deps

# Mount (permanent - add to /etc/fstab)
echo "nfs-server:/exports/openroad-deps /mnt/shared/openroad-deps nfs ro,defaults 0 0" | \
    sudo tee -a /etc/fstab
sudo mount -a
```

#### Option 2: CIFS/SMB (For Windows Shares)

```bash
# Install CIFS utilities
sudo yum install -y cifs-utils

# Mount Windows share
sudo mount -t cifs //windows-server/openroad-deps /mnt/shared/openroad-deps \
    -o username=user,password=pass,ro

# Permanent mount (add to /etc/fstab)
echo "//windows-server/openroad-deps /mnt/shared/openroad-deps cifs username=user,password=pass,ro 0 0" | \
    sudo tee -a /etc/fstab
```

#### Option 3: Cloud Storage (S3, GCS, Azure)

**AWS S3 with s3fs:**

```bash
# Install s3fs
sudo yum install -y s3fs-fuse

# Configure credentials
echo "ACCESS_KEY:SECRET_KEY" > ~/.passwd-s3fs
chmod 600 ~/.passwd-s3fs

# Mount S3 bucket
s3fs my-bucket /mnt/shared/openroad-deps \
    -o passwd_file=~/.passwd-s3fs,ro,allow_other,use_cache=/tmp/s3fs
```

**Google Cloud Storage with gcsfuse:**

```bash
# Install gcsfuse
export GCSFUSE_REPO=gcsfuse-`lsb_release -c -s`
echo "deb http://packages.cloud.google.com/apt $GCSFUSE_REPO main" | \
    sudo tee /etc/apt/sources.list.d/gcsfuse.list
curl https://packages.cloud.google.com/apt/doc/apt-key.gpg | sudo apt-key add -
sudo apt-get update
sudo apt-get install -y gcsfuse

# Mount GCS bucket
gcsfuse --implicit-dirs --only-dir openroad-deps my-bucket /mnt/shared/openroad-deps
```

### Container Usage

#### Building a Slim Container Image

Create a `Dockerfile`:

```dockerfile
FROM registry.access.redhat.com/ubi9/ubi:latest

# Install only standard RHEL9 packages
RUN yum install -y \
    gcc gcc-c++ git make \
    tcl tcl-devel \
    python3 python3-devel \
    zlib-devel readline-devel libffi-devel bzip2-devel \
    && yum clean all

# Create mount point for shared dependencies
RUN mkdir -p /mnt/shared/openroad-deps

# Configure environment
ENV SHARED_DEPS_ROOT=/mnt/shared/openroad-deps
ENV PATH="${SHARED_DEPS_ROOT}/bin:${PATH}"
ENV LD_LIBRARY_PATH="${SHARED_DEPS_ROOT}/lib64:${SHARED_DEPS_ROOT}/lib:${LD_LIBRARY_PATH}"
ENV PKG_CONFIG_PATH="${SHARED_DEPS_ROOT}/lib/pkgconfig:${SHARED_DEPS_ROOT}/lib64/pkgconfig:${PKG_CONFIG_PATH}"
ENV CMAKE_PREFIX_PATH="${SHARED_DEPS_ROOT}:${CMAKE_PREFIX_PATH}"

WORKDIR /workspace
```

Build the image:

```bash
docker build -t openroad-slim:latest .
```

#### Running Containers

**Docker:**

```bash
docker run -it --rm \
    -v /mnt/shared/openroad-deps:/mnt/shared/openroad-deps:ro \
    -v $(pwd):/workspace \
    openroad-slim:latest \
    bash
```

**Docker Compose:**

```yaml
version: '3.8'
services:
  openroad:
    image: openroad-slim:latest
    volumes:
      - /mnt/shared/openroad-deps:/mnt/shared/openroad-deps:ro
      - ./workspace:/workspace
    working_dir: /workspace
```

**Kubernetes:**

```yaml
apiVersion: v1
kind: Pod
metadata:
  name: openroad-worker
spec:
  containers:
  - name: openroad
    image: openroad-slim:latest
    volumeMounts:
    - name: shared-deps
      mountPath: /mnt/shared/openroad-deps
      readOnly: true
  volumes:
  - name: shared-deps
    nfs:
      server: nfs-server.example.com
      path: /exports/openroad-deps
      readOnly: true
```

## Benefits and Trade-offs

### Benefits

1. **Reduced Container Size**: ~500MB vs ~2-3GB (75-80% reduction)
2. **Faster Deployment**: Containers start in seconds instead of minutes
3. **Centralized Updates**: Update dependencies once for all hosts/containers
4. **Storage Efficiency**: No duplicate installations across containers
5. **Consistency**: Guaranteed identical dependency versions everywhere
6. **Cost Savings**: Reduced storage and bandwidth costs

### Trade-offs

1. **Network Dependency**: Requires reliable network access to shared storage
2. **Single Point of Failure**: Shared storage must be highly available
3. **Initial Setup**: More complex initial configuration
4. **Performance**: Slight overhead from network filesystem (mitigated by caching)

### Performance Considerations

- **Use Local NFS**: Keep NFS server on same network segment as clients
- **Enable Caching**: Use filesystem caching for frequently accessed files
- **Read-Only Mounts**: Always mount shared dependencies as read-only
- **Network Bandwidth**: Ensure adequate bandwidth (1Gbps+ recommended)
- **Latency**: Keep latency under 1ms for best performance

## Maintenance

### Updating Dependencies

To update dependencies to newer versions:

```bash
# On the build host
sudo mount -t nfs nfs-server:/exports/openroad-deps /mnt/shared/openroad-deps

# Re-run the installer
cd OpenROAD/etc
sudo ./DependencyInstaller-SharedDrive.sh \
    -shared-prefix=/mnt/shared/openroad-deps \
    -threads=$(nproc)

# All hosts/containers will use updated dependencies on next restart
```

### Monitoring Storage Usage

```bash
# Check total usage
df -h /mnt/shared/openroad-deps

# Check individual package sizes
du -sh /mnt/shared/openroad-deps/*

# Expected size: ~2-3GB for all dependencies
```

### Backup and Recovery

```bash
# Backup shared dependencies
sudo tar -czf openroad-deps-backup-$(date +%Y%m%d).tar.gz \
    -C /mnt/shared openroad-deps

# Restore from backup
sudo tar -xzf openroad-deps-backup-20260413.tar.gz \
    -C /mnt/shared
```

## Troubleshooting

### Dependencies Not Found

**Symptom**: CMake or build tools can't find dependencies

**Solution**:
```bash
# Verify mount
ls -la /mnt/shared/openroad-deps

# Check environment
echo $PATH
echo $LD_LIBRARY_PATH

# Re-source environment
source /mnt/shared/openroad-deps/env.sh

# Verify CMake can find packages
cmake --system-information | grep -i "CMAKE_PREFIX_PATH"
```

### Permission Denied Errors

**Symptom**: Cannot access files in shared directory

**Solution**:
```bash
# On NFS server, ensure proper permissions
sudo chmod -R a+rX /exports/openroad-deps

# Check NFS export options
sudo exportfs -v

# On client, verify mount options
mount | grep openroad-deps
```

### Slow Performance

**Symptom**: Build or execution is slower than expected

**Solution**:
```bash
# Enable attribute caching
sudo mount -o remount,ac,actimeo=60 /mnt/shared/openroad-deps

# Use local caching (if available)
# Consider using CacheFS or similar

# Check network latency
ping nfs-server.example.com

# Monitor network bandwidth
iftop -i eth0
```

### Container Can't Access Shared Drive

**Symptom**: Container starts but can't see shared dependencies

**Solution**:
```bash
# Verify volume mount in docker run
docker run -it --rm \
    -v /mnt/shared/openroad-deps:/mnt/shared/openroad-deps:ro \
    openroad-slim:latest \
    ls -la /mnt/shared/openroad-deps

# For Kubernetes, verify PV/PVC configuration
kubectl describe pv openroad-deps-pv
kubectl describe pvc openroad-deps-pvc

# Check SELinux context (if enabled)
sudo chcon -R -t svirt_sandbox_file_t /mnt/shared/openroad-deps
```

## Security Best Practices

1. **Read-Only Mounts**: Always mount shared dependencies as read-only
2. **Network Security**: Use VPN or private network for NFS traffic
3. **Access Control**: Implement proper NFS export restrictions
4. **Regular Updates**: Keep dependencies updated for security patches
5. **Audit Logging**: Enable logging on shared storage server
6. **Backup**: Maintain regular backups of shared dependencies

## Comparison: Traditional vs Shared Dependencies

| Aspect | Traditional Approach | Shared Dependencies |
|--------|---------------------|---------------------|
| Container Image Size | 2-3 GB | 500 MB |
| Initial Setup Time | 30-60 min per host | 30-60 min once + 5 min per host |
| Storage (10 containers) | 20-30 GB | 5 GB + 2-3 GB shared |
| Update Time | Rebuild all containers | Update once, restart containers |
| Consistency | May vary per container | Guaranteed identical |
| Network Dependency | None | Required |
| Complexity | Low | Medium |
| Best For | Single host, standalone | Multi-host, containers, teams |

## Example Workflows

### Workflow 1: Development Team Setup

```bash
# 1. DevOps sets up shared storage (once)
sudo ./DependencyInstaller-SharedDrive.sh \
    -shared-prefix=/mnt/shared/openroad-deps \
    -generate-container-setup

# 2. Each developer configures their workstation
./configure-host-for-shared-deps.sh \
    -shared-path=/mnt/shared/openroad-deps \
    -setup-auto-mount \
    -nfs-server=nfs.company.com \
    -nfs-export=/exports/openroad-deps

# 3. Developers build OpenROAD
source /mnt/shared/openroad-deps/env.sh
git clone https://github.com/The-OpenROAD-Project/OpenROAD.git
cd OpenROAD
cmake -B build -S . @/mnt/shared/openroad-deps/cmake_args.txt
cmake --build build -j $(nproc)
```

### Workflow 2: CI/CD Pipeline

```yaml
# .gitlab-ci.yml or similar
build:
  image: openroad-slim:latest
  before_script:
    - mount -t nfs nfs-server:/exports/openroad-deps /mnt/shared/openroad-deps
    - source /mnt/shared/openroad-deps/env.sh
  script:
    - cmake -B build -S . @/mnt/shared/openroad-deps/cmake_args.txt
    - cmake --build build -j $(nproc)
    - cmake --build build --target test
```

### Workflow 3: Multi-Container Deployment

```bash
# Deploy 10 OpenROAD workers
for i in {1..10}; do
    docker run -d --name openroad-worker-$i \
        -v /mnt/shared/openroad-deps:/mnt/shared/openroad-deps:ro \
        -v /data/workspace-$i:/workspace \
        openroad-slim:latest \
        /workspace/run-job.sh
done

# All workers share the same dependencies
# Total storage: 5GB (containers) + 2.5GB (shared) = 7.5GB
# vs Traditional: 10 × 2.5GB = 25GB
```

## FAQ

**Q: Can I use this with Docker Desktop on macOS/Windows?**
A: Yes, but you'll need to mount the shared drive on your host OS first, then share it with Docker Desktop.

**Q: What happens if the shared drive becomes unavailable?**
A: Running processes will continue, but new processes won't start. Implement high availability for the shared storage.

**Q: Can I mix different dependency versions?**
A: No, all hosts/containers using the same shared location will use the same versions. Use separate shared locations for different versions.

**Q: Does this work with Podman?**
A: Yes, Podman supports volume mounts the same way as Docker.

**Q: Can I use this in production?**
A: Yes, with proper high-availability setup for the shared storage and adequate network infrastructure.

**Q: How do I handle different architectures (x86_64 vs ARM)?**
A: Install dependencies separately for each architecture in different shared locations (e.g., `/mnt/shared/openroad-deps-x86_64` and `/mnt/shared/openroad-deps-arm64`).

## Support and Resources

- **OpenROAD GitHub**: https://github.com/The-OpenROAD-Project/OpenROAD
- **OpenROAD Documentation**: https://openroad.readthedocs.io/
- **Issue Tracker**: https://github.com/The-OpenROAD-Project/OpenROAD/issues

## License

This guide and associated scripts are part of the OpenROAD project and follow the same license terms.
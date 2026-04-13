# Shared Dependencies Installation for OpenROAD

## Quick Reference

This directory contains scripts for installing OpenROAD dependencies to a shared network drive, enabling slim containers and multi-host deployments.

### Files

- **`DependencyInstaller-SharedDrive.sh`** - Installs non-standard dependencies to a shared location
- **`configure-host-for-shared-deps.sh`** - Configures hosts/containers to use shared dependencies
- **`SHARED-DEPENDENCIES-GUIDE.md`** - Comprehensive guide with examples and troubleshooting

### Quick Start

```bash
# 1. Install to shared drive (one-time, ~30-60 minutes)
sudo ./DependencyInstaller-SharedDrive.sh -shared-prefix=/mnt/shared/openroad-deps

# 2. Configure each host (~5 minutes)
sudo ./configure-host-for-shared-deps.sh -shared-path=/mnt/shared/openroad-deps

# 3. Build OpenROAD
source /mnt/shared/openroad-deps/env.sh
cmake -B build -S . @/mnt/shared/openroad-deps/cmake_args.txt
cmake --build build -j $(nproc)
```

## What Gets Installed Where?

### Shared Drive (Non-Standard Packages)
These are installed to the shared location and accessed by all hosts:
- CMake 3.31.9
- Boost 1.89.0
- SWIG 4.3.0
- Eigen 3.4
- CUDD 3.0.0
- Lemon 1.3.1
- spdlog 1.15.0
- gtest 1.17.0
- Abseil 20260107.0
- Bison 3.8.2
- Flex 2.6.4
- OR-Tools 9.14.6206

**Total Size**: ~2-3 GB

### Each Host/Container (Standard RHEL9 Packages)
These must be installed on each host using the system package manager:
- gcc, gcc-c++, git, make
- tcl, tcl-devel
- python3, python3-devel
- zlib-devel, readline-devel, libffi-devel, bzip2-devel

**Total Size**: ~200-300 MB

## Use Cases

### 1. Slim Containers
**Problem**: Traditional OpenROAD containers are 2-3 GB  
**Solution**: Use shared dependencies, containers become ~500 MB  
**Savings**: 75-80% reduction in image size

### 2. Multi-Host Deployment
**Problem**: Installing dependencies on 10 hosts = 10× build time  
**Solution**: Install once to shared drive, configure hosts in minutes  
**Savings**: 90% reduction in setup time

### 3. Development Teams
**Problem**: Inconsistent dependency versions across team members  
**Solution**: Everyone uses identical versions from shared location  
**Benefit**: Eliminates "works on my machine" issues

### 4. CI/CD Pipelines
**Problem**: Long build times due to dependency installation  
**Solution**: Pre-installed dependencies on shared drive  
**Savings**: Faster pipeline execution, reduced resource usage

## Architecture Diagram

```
┌─────────────────────────────────────────────────────────┐
│           Shared Network Drive (NFS/CIFS)               │
│         /mnt/shared/openroad-deps/ (~2.5 GB)            │
│  ┌──────────────────────────────────────────────────┐   │
│  │ CMake, Boost, SWIG, Eigen, CUDD, Lemon, etc.    │   │
│  │ + env.sh (environment setup)                     │   │
│  │ + cmake_args.txt (build configuration)           │   │
│  └──────────────────────────────────────────────────┘   │
└─────────────────────────────────────────────────────────┘
                         │
                         │ (mounted read-only)
                         │
     ┌───────────────────┼───────────────────┐
     │                   │                   │
┌────▼────┐         ┌────▼────┐        ┌────▼────┐
│ Host 1  │         │Container│        │ Host N  │
│ (~300MB)│         │ (~500MB)│        │ (~300MB)│
└─────────┘         └─────────┘        └─────────┘
Standard RHEL9      Slim RHEL9         Standard RHEL9
packages only       image              packages only
```

## Comparison: Traditional vs Shared

| Metric | Traditional | Shared Dependencies |
|--------|-------------|---------------------|
| Container Size | 2-3 GB | 500 MB |
| Setup Time (10 hosts) | 5-10 hours | 1 hour + 50 minutes |
| Storage (10 containers) | 20-30 GB | 5 GB + 2.5 GB shared |
| Update Time | Rebuild all | Update once |
| Consistency | Variable | Guaranteed |

## Network Storage Options

### NFS (Recommended)
- Best for Linux environments
- Low latency, high performance
- Native support in all Linux distributions

### CIFS/SMB
- Best for Windows file servers
- Good compatibility
- Slightly higher latency than NFS

### Cloud Storage (S3, GCS, Azure)
- Best for cloud-native deployments
- Requires FUSE filesystem
- Higher latency, but globally accessible

## Step-by-Step Guide

### Step 1: Set Up Shared Storage

**NFS Server Setup:**
```bash
# On NFS server
sudo yum install -y nfs-utils
sudo mkdir -p /exports/openroad-deps
echo "/exports/openroad-deps *(ro,sync,no_subtree_check)" | sudo tee -a /etc/exports
sudo exportfs -ra
sudo systemctl enable --now nfs-server
```

**Client Mount:**
```bash
# On each client
sudo mkdir -p /mnt/shared/openroad-deps
sudo mount -t nfs nfs-server:/exports/openroad-deps /mnt/shared/openroad-deps
```

### Step 2: Install Dependencies to Shared Drive

```bash
# On build host (with write access to shared drive)
cd OpenROAD/etc
chmod +x DependencyInstaller-SharedDrive.sh

sudo ./DependencyInstaller-SharedDrive.sh \
    -shared-prefix=/mnt/shared/openroad-deps \
    -generate-container-setup \
    -threads=$(nproc)
```

**What this does:**
- Downloads and builds all non-standard dependencies
- Installs them to `/mnt/shared/openroad-deps`
- Creates `env.sh` for environment configuration
- Creates `cmake_args.txt` for CMake configuration
- Generates container setup examples (if `-generate-container-setup` used)

**Time**: 30-60 minutes  
**Disk Space**: ~2-3 GB

### Step 3: Configure Hosts

**Option A: Basic Configuration**
```bash
sudo ./configure-host-for-shared-deps.sh \
    -shared-path=/mnt/shared/openroad-deps
```

**Option B: With Auto-Mount**
```bash
sudo ./configure-host-for-shared-deps.sh \
    -shared-path=/mnt/shared/openroad-deps \
    -setup-auto-mount \
    -nfs-server=nfs-server.example.com \
    -nfs-export=/exports/openroad-deps
```

**Option C: Container (Skip Package Installation)**
```bash
./configure-host-for-shared-deps.sh \
    -shared-path=/mnt/shared/openroad-deps \
    -skip-packages
```

### Step 4: Build OpenROAD

```bash
# Source environment
source /mnt/shared/openroad-deps/env.sh

# Clone and build
git clone https://github.com/The-OpenROAD-Project/OpenROAD.git
cd OpenROAD
cmake -B build -S . @/mnt/shared/openroad-deps/cmake_args.txt
cmake --build build -j $(nproc)
```

## Container Usage

### Dockerfile Example

```dockerfile
FROM registry.access.redhat.com/ubi9/ubi:latest

# Install only standard packages
RUN yum install -y gcc gcc-c++ git make tcl tcl-devel \
    python3 python3-devel zlib-devel readline-devel \
    libffi-devel bzip2-devel && yum clean all

# Configure for shared dependencies
RUN mkdir -p /mnt/shared/openroad-deps
ENV PATH="/mnt/shared/openroad-deps/bin:${PATH}"
ENV LD_LIBRARY_PATH="/mnt/shared/openroad-deps/lib64:/mnt/shared/openroad-deps/lib:${LD_LIBRARY_PATH}"

WORKDIR /workspace
```

### Running Container

```bash
docker run -it --rm \
    -v /mnt/shared/openroad-deps:/mnt/shared/openroad-deps:ro \
    -v $(pwd):/workspace \
    openroad-slim:latest bash
```

## Troubleshooting

### Issue: Dependencies Not Found

```bash
# Check mount
ls -la /mnt/shared/openroad-deps

# Re-source environment
source /mnt/shared/openroad-deps/env.sh

# Verify paths
echo $PATH
echo $LD_LIBRARY_PATH
```

### Issue: Permission Denied

```bash
# On NFS server
sudo chmod -R a+rX /exports/openroad-deps

# On client
sudo mount -o remount,ro /mnt/shared/openroad-deps
```

### Issue: Slow Performance

```bash
# Enable caching
sudo mount -o remount,ac,actimeo=60 /mnt/shared/openroad-deps

# Check network
ping nfs-server
```

## Best Practices

1. **Always mount read-only** - Prevents accidental modifications
2. **Use high-availability storage** - Ensure shared drive is always accessible
3. **Monitor storage usage** - Keep track of disk space
4. **Regular backups** - Backup shared dependencies periodically
5. **Version control** - Document which dependency versions are installed
6. **Network security** - Use VPN or private network for NFS traffic

## Maintenance

### Updating Dependencies

```bash
# Re-run installer with same prefix
sudo ./DependencyInstaller-SharedDrive.sh \
    -shared-prefix=/mnt/shared/openroad-deps
```

All hosts/containers will automatically use updated versions.

### Checking Storage Usage

```bash
df -h /mnt/shared/openroad-deps
du -sh /mnt/shared/openroad-deps/*
```

### Backup

```bash
sudo tar -czf openroad-deps-backup-$(date +%Y%m%d).tar.gz \
    -C /mnt/shared openroad-deps
```

## Security Considerations

- Mount shared dependencies as **read-only**
- Use network security (firewalls, VPNs)
- Implement access controls on storage server
- Regular security updates
- Audit logging on storage server

## Performance Tips

- Use local NFS server (same network segment)
- Enable filesystem caching
- Ensure adequate network bandwidth (1Gbps+)
- Keep latency under 1ms
- Consider using SSD storage on NFS server

## Support

For detailed information, see **SHARED-DEPENDENCIES-GUIDE.md**

For issues:
- GitHub: https://github.com/The-OpenROAD-Project/OpenROAD/issues
- Documentation: https://openroad.readthedocs.io/

## License

Part of the OpenROAD project - see LICENSE file
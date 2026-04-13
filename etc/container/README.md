# OpenROAD Container and Shared Dependencies

This directory contains scripts and documentation for deploying OpenROAD with shared dependencies, enabling slim containers and multi-host deployments.

## Directory Structure

```
container/
├── README.md                           # This file
├── scripts/                            # Installation and configuration scripts
│   ├── DependencyInstaller-SharedDrive.sh
│   └── configure-host-for-shared-deps.sh
└── doc/                                # Documentation
    ├── README-SHARED-DEPS.md           # Quick reference guide
    └── SHARED-DEPENDENCIES-GUIDE.md    # Comprehensive guide
```

## Quick Start

### 1. Install Dependencies to Shared Drive (One-Time)

```bash
cd OpenROAD/etc/container/scripts

# Install to shared network location
sudo ./DependencyInstaller-SharedDrive.sh \
    -shared-prefix=/mnt/shared/openroad-deps \
    -generate-container-setup
```

**Time**: 30-60 minutes  
**Storage**: ~2-3 GB

### 2. Configure Each Host

```bash
# Basic configuration
sudo ./configure-host-for-shared-deps.sh \
    -shared-path=/mnt/shared/openroad-deps

# Or with auto-mount setup
sudo ./configure-host-for-shared-deps.sh \
    -shared-path=/mnt/shared/openroad-deps \
    -setup-auto-mount \
    -nfs-server=nfs.example.com \
    -nfs-export=/exports/openroad-deps
```

**Time**: 5 minutes per host

### 3. Build OpenROAD

```bash
source /mnt/shared/openroad-deps/env.sh
git clone https://github.com/The-OpenROAD-Project/OpenROAD.git
cd OpenROAD
cmake -B build -S . @/mnt/shared/openroad-deps/cmake_args.txt
cmake --build build -j $(nproc)
```

## What This Solves

### Problem: Large Container Images
- **Traditional**: OpenROAD containers are 2-3 GB
- **Solution**: Slim containers using shared dependencies are ~500 MB
- **Savings**: 75-80% reduction in image size

### Problem: Duplicate Installations
- **Traditional**: Installing on 10 hosts = 10× build time and storage
- **Solution**: Install once to shared drive, configure hosts in minutes
- **Savings**: 90% reduction in setup time and storage

### Problem: Inconsistent Versions
- **Traditional**: Different dependency versions across hosts
- **Solution**: All hosts use identical versions from shared location
- **Benefit**: Eliminates "works on my machine" issues

## Architecture

```
┌─────────────────────────────────────────────────────────┐
│         Shared Network Drive (NFS/CIFS/Cloud)           │
│       /mnt/shared/openroad-deps/ (~2.5 GB)              │
│  ┌──────────────────────────────────────────────────┐   │
│  │ Non-Standard Dependencies (installed once):      │   │
│  │ CMake, Boost, SWIG, Eigen, CUDD, Lemon, etc.    │   │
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
```

## Scripts

### DependencyInstaller-SharedDrive.sh

Installs non-standard OpenROAD dependencies to a shared network location.

**Usage:**
```bash
./DependencyInstaller-SharedDrive.sh -shared-prefix=/path/to/shared/location [OPTIONS]
```

**Key Options:**
- `-shared-prefix=DIR` - Required: where to install dependencies
- `-generate-container-setup` - Generate container examples and docs
- `-threads=N` - Number of build threads (default: nproc)
- `-verbose` - Show detailed build output

**What it installs:**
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

### configure-host-for-shared-deps.sh

Configures a host or container to use shared dependencies.

**Usage:**
```bash
./configure-host-for-shared-deps.sh -shared-path=/path/to/shared/deps [OPTIONS]
```

**Key Options:**
- `-shared-path=DIR` - Required: path to shared dependencies
- `-skip-packages` - Don't install standard packages (for containers)
- `-setup-auto-mount` - Configure automatic NFS mounting
- `-nfs-server=SERVER` - NFS server address
- `-nfs-export=PATH` - NFS export path
- `-validate-only` - Only validate, don't make changes

**What it does:**
- Installs standard RHEL9 packages (gcc, tcl, python3, etc.)
- Configures environment variables
- Sets up automatic mounting (optional)
- Validates the configuration

## Documentation

### README-SHARED-DEPS.md
Quick reference guide with:
- Quick start instructions
- Use case examples
- Comparison tables
- Troubleshooting tips

### SHARED-DEPENDENCIES-GUIDE.md
Comprehensive guide with:
- Detailed architecture explanation
- Network storage setup (NFS, CIFS, Cloud)
- Container usage examples (Docker, Kubernetes)
- Security best practices
- Performance optimization
- Complete troubleshooting section

## Use Cases

### 1. Development Team
All developers use consistent dependency versions from shared location.

### 2. CI/CD Pipeline
Fast builds with pre-installed dependencies on shared drive.

### 3. Container Deployment
Deploy many slim containers (~500MB) sharing dependencies.

### 4. Multi-Host Setup
Configure multiple physical/virtual machines quickly.

## Benefits Summary

| Aspect | Traditional | Shared Dependencies |
|--------|-------------|---------------------|
| Container Size | 2-3 GB | 500 MB |
| Setup Time (10 hosts) | 5-10 hours | 1 hour + 50 min |
| Storage (10 containers) | 20-30 GB | 5 GB + 2.5 GB shared |
| Update Time | Rebuild all | Update once |
| Consistency | Variable | Guaranteed |

## Network Storage Options

- **NFS** (Recommended for Linux) - Low latency, high performance
- **CIFS/SMB** (For Windows shares) - Good compatibility
- **Cloud Storage** (S3, GCS, Azure) - Globally accessible

## Support

For detailed information, see the documentation in the `doc/` directory.

For issues:
- GitHub: https://github.com/The-OpenROAD-Project/OpenROAD/issues
- Documentation: https://openroad.readthedocs.io/

## License

Part of the OpenROAD project - see LICENSE file in the repository root.
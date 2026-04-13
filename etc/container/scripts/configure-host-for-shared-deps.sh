#!/usr/bin/env bash

# ==============================================================================
# Host Configuration Script for OpenROAD Shared Dependencies
# ==============================================================================
# This script configures a host (physical or container) to use OpenROAD
# dependencies from a shared network drive.
#
# Usage:
#   ./configure-host-for-shared-deps.sh -shared-path=/mnt/shared/openroad-deps
#
# What this script does:
#   1. Installs standard RHEL9 packages (if needed)
#   2. Configures environment to use shared dependencies
#   3. Optionally sets up automatic mounting of shared drive
#   4. Validates the configuration
#
# ==============================================================================

set -euo pipefail

# ==============================================================================
# Configuration
# ==============================================================================
SHARED_PATH=""
INSTALL_STANDARD_PACKAGES="yes"
SETUP_AUTO_MOUNT="no"
NFS_SERVER=""
NFS_EXPORT_PATH=""
MOUNT_OPTIONS="ro,defaults"
VALIDATE_ONLY="no"
ADD_TO_PROFILE="yes"

# Colors
if [[ -t 1 ]]; then
    RED=$(tput setaf 1)
    GREEN=$(tput setaf 2)
    YELLOW=$(tput setaf 3)
    BLUE=$(tput setaf 4)
    BOLD=$(tput bold)
    NC=$(tput sgr0)
else
    RED=""
    GREEN=""
    YELLOW=""
    BLUE=""
    BOLD=""
    NC=""
fi

# ==============================================================================
# Helper Functions
# ==============================================================================
log() {
    echo "${BLUE}${BOLD}[INFO]${NC} $1"
}

warn() {
    echo "${YELLOW}${BOLD}[WARNING]${NC} $1" >&2
}

error() {
    echo "${RED}${BOLD}[ERROR]${NC} $1" >&2
    exit 1
}

success() {
    echo "${GREEN}${BOLD}[SUCCESS]${NC} $1"
}

# ==============================================================================
# Validation Functions
# ==============================================================================
validate_shared_path() {
    log "Validating shared dependencies path: ${SHARED_PATH}"
    
    if [[ ! -d "${SHARED_PATH}" ]]; then
        error "Shared path does not exist: ${SHARED_PATH}"
    fi
    
    if [[ ! -f "${SHARED_PATH}/env.sh" ]]; then
        error "env.sh not found in ${SHARED_PATH}. Did you run DependencyInstaller-SharedDrive.sh?"
    fi
    
    if [[ ! -f "${SHARED_PATH}/cmake_args.txt" ]]; then
        warn "cmake_args.txt not found in ${SHARED_PATH}"
    fi
    
    # Check for key dependencies
    local missing_deps=()
    [[ ! -d "${SHARED_PATH}/bin" ]] && missing_deps+=("bin/")
    [[ ! -d "${SHARED_PATH}/lib" ]] && [[ ! -d "${SHARED_PATH}/lib64" ]] && missing_deps+=("lib/")
    [[ ! -d "${SHARED_PATH}/include" ]] && missing_deps+=("include/")
    
    if [[ ${#missing_deps[@]} -gt 0 ]]; then
        warn "Some expected directories are missing: ${missing_deps[*]}"
    fi
    
    success "Shared dependencies path validated"
}

validate_environment() {
    log "Validating environment configuration..."
    
    # Source the environment
    source "${SHARED_PATH}/env.sh"
    
    # Check PATH
    if [[ ":${PATH}:" != *":${SHARED_PATH}/bin:"* ]]; then
        error "PATH not configured correctly"
    fi
    
    # Check LD_LIBRARY_PATH
    if [[ ":${LD_LIBRARY_PATH:-}:" != *":${SHARED_PATH}/lib"* ]]; then
        warn "LD_LIBRARY_PATH may not be configured correctly"
    fi
    
    # Check for key executables
    local key_executables=("cmake" "swig")
    for exe in "${key_executables[@]}"; do
        if command -v "${exe}" &> /dev/null; then
            local exe_path=$(command -v "${exe}")
            if [[ "${exe_path}" == "${SHARED_PATH}"* ]]; then
                log "✓ ${exe} found at ${exe_path}"
            else
                warn "${exe} found but not from shared path: ${exe_path}"
            fi
        else
            warn "${exe} not found in PATH"
        fi
    done
    
    success "Environment validation complete"
}

# ==============================================================================
# Installation Functions
# ==============================================================================
detect_os() {
    if [[ -f /etc/os-release ]]; then
        . /etc/os-release
        echo "${ID}"
    else
        error "Cannot detect OS. /etc/os-release not found."
    fi
}

install_rhel_packages() {
    log "Installing standard RHEL9 packages..."
    
    if [[ $(id -u) -ne 0 ]]; then
        error "Root privileges required to install packages. Run with sudo."
    fi
    
    yum install -y \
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
        curl \
        which \
        findutils
    
    success "Standard packages installed"
}

install_ubuntu_packages() {
    log "Installing standard Ubuntu packages..."
    
    if [[ $(id -u) -ne 0 ]]; then
        error "Root privileges required to install packages. Run with sudo."
    fi
    
    export DEBIAN_FRONTEND=noninteractive
    apt-get update
    apt-get install -y --no-install-recommends \
        gcc \
        g++ \
        git \
        make \
        tcl \
        tcl-dev \
        python3 \
        python3-dev \
        zlib1g-dev \
        libreadline-dev \
        libffi-dev \
        libbz2-dev \
        libyaml-dev \
        wget \
        curl \
        ca-certificates
    
    success "Standard packages installed"
}

install_standard_packages() {
    local os=$(detect_os)
    
    case "${os}" in
        rhel|centos|rocky|almalinux)
            install_rhel_packages
            ;;
        ubuntu|debian)
            install_ubuntu_packages
            ;;
        *)
            warn "Unsupported OS: ${os}. Skipping package installation."
            warn "Please install standard development packages manually."
            ;;
    esac
}

# ==============================================================================
# Mount Configuration
# ==============================================================================
setup_auto_mount() {
    log "Setting up automatic mount for shared dependencies..."
    
    if [[ $(id -u) -ne 0 ]]; then
        error "Root privileges required to configure auto-mount. Run with sudo."
    fi
    
    if [[ -z "${NFS_SERVER}" ]] || [[ -z "${NFS_EXPORT_PATH}" ]]; then
        error "NFS server and export path required for auto-mount setup."
    fi
    
    # Create mount point if it doesn't exist
    mkdir -p "${SHARED_PATH}"
    
    # Check if already in fstab
    if grep -q "${SHARED_PATH}" /etc/fstab; then
        warn "Entry for ${SHARED_PATH} already exists in /etc/fstab"
        return
    fi
    
    # Add to fstab
    local fstab_entry="${NFS_SERVER}:${NFS_EXPORT_PATH} ${SHARED_PATH} nfs ${MOUNT_OPTIONS} 0 0"
    echo "${fstab_entry}" >> /etc/fstab
    
    # Test mount
    if mount "${SHARED_PATH}"; then
        success "Auto-mount configured and tested successfully"
    else
        error "Failed to mount ${SHARED_PATH}. Check NFS server and network connectivity."
    fi
}

# ==============================================================================
# Profile Configuration
# ==============================================================================
add_to_user_profile() {
    log "Adding shared dependencies to user profile..."
    
    local profile_file=""
    if [[ -f "${HOME}/.bashrc" ]]; then
        profile_file="${HOME}/.bashrc"
    elif [[ -f "${HOME}/.bash_profile" ]]; then
        profile_file="${HOME}/.bash_profile"
    elif [[ -f "${HOME}/.profile" ]]; then
        profile_file="${HOME}/.profile"
    else
        warn "No profile file found. Creating ${HOME}/.bashrc"
        profile_file="${HOME}/.bashrc"
        touch "${profile_file}"
    fi
    
    # Check if already configured
    if grep -q "OpenROAD shared dependencies" "${profile_file}"; then
        warn "Profile already configured for OpenROAD shared dependencies"
        return
    fi
    
    # Add configuration
    cat >> "${profile_file}" <<EOF

# OpenROAD shared dependencies
if [ -f "${SHARED_PATH}/env.sh" ]; then
    source "${SHARED_PATH}/env.sh"
fi
EOF
    
    success "Added to ${profile_file}"
    log "Run 'source ${profile_file}' or start a new shell to apply changes"
}

add_to_system_profile() {
    log "Adding shared dependencies to system-wide profile..."
    
    if [[ $(id -u) -ne 0 ]]; then
        error "Root privileges required to configure system-wide profile. Run with sudo."
    fi
    
    local profile_d="/etc/profile.d/openroad-shared-deps.sh"
    
    cat > "${profile_d}" <<EOF
#!/bin/bash
# OpenROAD shared dependencies
if [ -f "${SHARED_PATH}/env.sh" ]; then
    source "${SHARED_PATH}/env.sh"
fi
EOF
    
    chmod +x "${profile_d}"
    success "Added to ${profile_d}"
}

# ==============================================================================
# Help
# ==============================================================================
show_help() {
    cat <<EOF

Usage: $0 [OPTIONS]

Configure a host to use OpenROAD dependencies from a shared network drive.

Required Options:
  -shared-path=DIR            Path where shared dependencies are mounted
                              (e.g., /mnt/shared/openroad-deps)

Optional Options:
  -skip-packages              Skip installation of standard packages
  -setup-auto-mount           Configure automatic mounting of shared drive
  -nfs-server=SERVER          NFS server address (required with -setup-auto-mount)
  -nfs-export=PATH            NFS export path (required with -setup-auto-mount)
  -mount-options=OPTS         Mount options (default: ro,defaults)
  -validate-only              Only validate configuration, don't make changes
  -skip-profile               Don't add to user profile
  -system-wide                Add to system-wide profile (requires root)
  -h, -help                   Show this help message

Examples:

  # Basic configuration (user must manually mount shared drive)
  ./configure-host-for-shared-deps.sh -shared-path=/mnt/shared/openroad-deps

  # Full configuration with auto-mount
  sudo ./configure-host-for-shared-deps.sh \\
      -shared-path=/mnt/shared/openroad-deps \\
      -setup-auto-mount \\
      -nfs-server=nfs.example.com \\
      -nfs-export=/exports/openroad-deps

  # Validate existing configuration
  ./configure-host-for-shared-deps.sh \\
      -shared-path=/mnt/shared/openroad-deps \\
      -validate-only

  # Container configuration (skip packages, already in image)
  ./configure-host-for-shared-deps.sh \\
      -shared-path=/mnt/shared/openroad-deps \\
      -skip-packages

EOF
    exit "${1:-1}"
}

# ==============================================================================
# Main
# ==============================================================================
main() {
    local system_wide="no"
    
    # Parse arguments
    while [[ $# -gt 0 ]]; do
        case "${1}" in
            -h|-help) show_help 0 ;;
            -shared-path=*) SHARED_PATH="${1#*=}" ;;
            -skip-packages) INSTALL_STANDARD_PACKAGES="no" ;;
            -setup-auto-mount) SETUP_AUTO_MOUNT="yes" ;;
            -nfs-server=*) NFS_SERVER="${1#*=}" ;;
            -nfs-export=*) NFS_EXPORT_PATH="${1#*=}" ;;
            -mount-options=*) MOUNT_OPTIONS="${1#*=}" ;;
            -validate-only) VALIDATE_ONLY="yes" ;;
            -skip-profile) ADD_TO_PROFILE="no" ;;
            -system-wide) system_wide="yes" ;;
            *)
                echo "Unknown option: ${1}" >&2
                show_help
                ;;
        esac
        shift
    done
    
    # Validate required arguments
    if [[ -z "${SHARED_PATH}" ]]; then
        error "You must specify -shared-path=DIR"
    fi
    
    # Print configuration
    cat <<EOF
${BOLD}OpenROAD Host Configuration${NC}
================================
Shared Path: ${SHARED_PATH}
Install Packages: ${INSTALL_STANDARD_PACKAGES}
Setup Auto-Mount: ${SETUP_AUTO_MOUNT}
Validate Only: ${VALIDATE_ONLY}
Add to Profile: ${ADD_TO_PROFILE}

EOF
    
    # Validate shared path
    validate_shared_path
    
    if [[ "${VALIDATE_ONLY}" == "yes" ]]; then
        validate_environment
        success "Validation complete. No changes made."
        exit 0
    fi
    
    # Install standard packages
    if [[ "${INSTALL_STANDARD_PACKAGES}" == "yes" ]]; then
        install_standard_packages
    fi
    
    # Setup auto-mount if requested
    if [[ "${SETUP_AUTO_MOUNT}" == "yes" ]]; then
        setup_auto_mount
    fi
    
    # Add to profile
    if [[ "${ADD_TO_PROFILE}" == "yes" ]]; then
        if [[ "${system_wide}" == "yes" ]]; then
            add_to_system_profile
        else
            add_to_user_profile
        fi
    fi
    
    # Validate environment
    validate_environment
    
    # Print summary
    cat <<EOF

${GREEN}${BOLD}Configuration Complete!${NC}

Next Steps:
1. Source the environment in your current shell:
   ${BOLD}source ${SHARED_PATH}/env.sh${NC}

2. Or start a new shell to automatically load the environment

3. Verify the configuration:
   ${BOLD}cmake --version${NC}
   ${BOLD}swig -version${NC}

4. Build OpenROAD:
   ${BOLD}git clone https://github.com/The-OpenROAD-Project/OpenROAD.git
   cd OpenROAD
   source ${SHARED_PATH}/env.sh
   cmake -B build -S . @${SHARED_PATH}/cmake_args.txt
   cmake --build build -j \$(nproc)${NC}

EOF
}

main "$@"

# Made with Bob

#!/usr/bin/env bash
# =============================================================================
# Phase 1: Environment Preparation
# Sets up Docker Engine + Docker Compose plugin on a CentOS / RHEL 9 system.
# Reference: https://docs.docker.com/engine/install/centos/
# =============================================================================
set -euo pipefail

echo "==> Installing dnf-plugins-core..."
sudo dnf -y install dnf-plugins-core

echo "==> Adding Docker CE repository..."
sudo dnf config-manager --add-repo https://download.docker.com/linux/centos/docker-ce.repo

echo "==> Installing Docker Engine & Compose plugin..."
sudo dnf install -y \
    docker-ce \
    docker-ce-cli \
    containerd.io \
    docker-buildx-plugin \
    docker-compose-plugin

echo "==> Enabling and starting Docker..."
sudo systemctl enable --now docker

echo "==> Verifying Docker installation..."
sudo docker version
sudo docker compose version

# Add current user (vagrant) to docker group to run docker commands without sudo
sudo usermod -aG docker "$USER" 2>/dev/null || true
if id "vagrant" &>/dev/null; then
    sudo usermod -aG docker vagrant 2>/dev/null || true
fi

echo "==> Environment preparation complete."

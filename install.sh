#!/bin/bash

# WireGuard Plex Plugin Installation Script
# Supports both standalone service and Plex plugin installation

set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Configuration
INSTALL_DIR="/opt/wireguard-plex"
CONFIG_DIR="/etc/wireguard-plex"
LOG_DIR="/var/log/wireguard-plex"
DATA_DIR="/var/lib/wireguard-plex"
SYSTEMD_DIR="/etc/systemd/system"

echo -e "${BLUE}╔════════════════════════════════════════╗${NC}"
echo -e "${BLUE}║  WireGuard Plex Plugin Installer       ║${NC}"
echo -e "${BLUE}╚════════════════════════════════════════╝${NC}"
echo

# Check if running as root
if [ "$EUID" -ne 0 ]; then 
    echo -e "${RED}❌ This script must be run as root${NC}"
    echo "   Run with: sudo bash install.sh"
    exit 1
fi

# Detect Linux distribution
detect_distro() {
    if [ -f /etc/os-release ]; then
        . /etc/os-release
        echo $ID
    else
        echo "unknown"
    fi
}

# Install system dependencies
install_dependencies() {
    echo -e "${BLUE}📦 Installing system dependencies...${NC}"
    
    DISTRO=$(detect_distro)
    
    case $DISTRO in
        ubuntu|debian)
            apt-get update
            apt-get install -y python3 python3-pip wireguard wireguard-tools curl iptables-persistent
            ;;
        rhel|centos|fedora)
            dnf install -y python3 python3-pip wireguard-tools curl
            ;;
        arch)
            pacman -Sy python python-pip wireguard-tools curl
            ;;
        *)
            echo -e "${YELLOW}⚠️  Unknown distribution. Skipping automatic dependency installation.${NC}"
            echo "   Please install: python3, python3-pip, wireguard-tools, curl manually"
            ;;
    esac
    
    echo -e "${GREEN}✓ Dependencies installed${NC}"
}

# Create directories
create_directories() {
    echo -e "${BLUE}📁 Creating directories...${NC}"
    
    mkdir -p "$INSTALL_DIR"
    mkdir -p "$CONFIG_DIR"
    mkdir -p "$LOG_DIR"
    mkdir -p "$DATA_DIR"
    
    chmod 755 "$INSTALL_DIR"
    chmod 755 "$CONFIG_DIR"
    chmod 755 "$LOG_DIR"
    chmod 755 "$DATA_DIR"
    
    echo -e "${GREEN}✓ Directories created${NC}"
}

# Copy service files
copy_service_files() {
    echo -e "${BLUE}📄 Copying service files...${NC}"
    
    cp wireguard-service/wg_service.py "$INSTALL_DIR/"
    cp WireGuardVPN.bundle/Contents/Code/wireguard_manager.py "$INSTALL_DIR/"
    cp wireguard-service/requirements.txt "$INSTALL_DIR/"
    cp config.example.json "$CONFIG_DIR/config.json.example"
    
    chmod 755 "$INSTALL_DIR/wg_service.py"
    chmod 755 "$INSTALL_DIR/wireguard_manager.py"
    chmod 644 "$CONFIG_DIR/config.json.example"
    
    echo -e "${GREEN}✓ Service files copied${NC}"
}

# Install Python dependencies
install_python_deps() {
    echo -e "${BLUE}🐍 Installing Python dependencies...${NC}"
    
    pip3 install --upgrade pip
    pip3 install -r "$INSTALL_DIR/requirements.txt"
    
    echo -e "${GREEN}✓ Python dependencies installed${NC}"
}

# Install systemd service
install_systemd_service() {
    echo -e "${BLUE}🔧 Installing systemd service...${NC}"
    
    cp wireguard-service/systemd/wireguard-plex.service "$SYSTEMD_DIR/"
    
    # Update paths in service file if needed
    sed -i "s|/opt/wireguard-plex|$INSTALL_DIR|g" "$SYSTEMD_DIR/wireguard-plex.service"
    sed -i "s|/etc/wireguard-plex|$CONFIG_DIR|g" "$SYSTEMD_DIR/wireguard-plex.service"
    
    chmod 644 "$SYSTEMD_DIR/wireguard-plex.service"
    
    systemctl daemon-reload
    
    echo -e "${GREEN}✓ Systemd service installed${NC}"
}

# Install Plex plugin
install_plex_plugin() {
    echo
    echo -e "${BLUE}❓ Install Plex plugin? (y/n)${NC}"
    read -p "   > " install_plugin
    
    if [ "$install_plugin" = "y" ] || [ "$install_plugin" = "Y" ]; then
        # Try to find Plex plugins directory
        PLEX_DIRS=(
            "/var/lib/plexmediaserver/Library/Application Support/Plex Media Server/Plug-ins"
            "$HOME/.config/Plex Media Server/Plug-ins"
            "$HOME/Library/Application Support/Plex Media Server/Plug-ins"
        )
        
        PLEX_PLUGIN_DIR=""
        for dir in "${PLEX_DIRS[@]}"; do
            if [ -d "$dir" ]; then
                PLEX_PLUGIN_DIR="$dir"
                break
            fi
        done
        
        if [ -z "$PLEX_PLUGIN_DIR" ]; then
            echo -e "${YELLOW}⚠️  Could not find Plex plugins directory${NC}"
            echo -e "${BLUE}   Enter path to Plex plugins directory:${NC}"
            read -p "   > " PLEX_PLUGIN_DIR
        fi
        
        if [ -d "$PLEX_PLUGIN_DIR" ]; then
            echo -e "${BLUE}📦 Installing plugin to: $PLEX_PLUGIN_DIR${NC}"
            
            cp -r WireGuardVPN.bundle "$PLEX_PLUGIN_DIR/"
            
            # Fix permissions if Plex user exists
            if id -u plex > /dev/null 2>&1; then
                chown -R plex:plex "$PLEX_PLUGIN_DIR/WireGuardVPN.bundle"
            fi
            
            echo -e "${GREEN}✓ Plex plugin installed${NC}"
            echo -e "${YELLOW}   Note: Restart Plex to activate the plugin${NC}"
        else
            echo -e "${RED}✗ Invalid Plex plugins directory${NC}"
        fi
    fi
}

# Create default configuration
create_default_config() {
    if [ ! -f "$CONFIG_DIR/config.json" ]; then
        echo -e "${BLUE}⚙️  Creating default configuration...${NC}"
        
        cp "$CONFIG_DIR/config.json.example" "$CONFIG_DIR/config.json"
        chmod 600 "$CONFIG_DIR/config.json"
        
        echo -e "${YELLOW}   Edit configuration: sudo nano $CONFIG_DIR/config.json${NC}"
    fi
}

# Setup sudo access for Plex user
setup_sudo_access() {
    echo
    echo -e "${BLUE}❓ Grant sudo access for Plex user? (recommended) (y/n)${NC}"
    read -p "   > " setup_sudo
    
    if [ "$setup_sudo" = "y" ] || [ "$setup_sudo" = "Y" ]; then
        if id -u plex > /dev/null 2>&1; then
            echo "plex ALL=(ALL) NOPASSWD: /usr/bin/iptables, /usr/bin/sysctl, /usr/bin/ip, /usr/bin/wg" | \
                tee /etc/sudoers.d/plex-wireguard > /dev/null
            chmod 440 /etc/sudoers.d/plex-wireguard
            echo -e "${GREEN}✓ Sudo access configured${NC}"
        else
            echo -e "${YELLOW}⚠️  Plex user not found, skipping sudo setup${NC}"
        fi
    fi
}

# Enable and start service
enable_service() {
    echo
    echo -e "${BLUE}❓ Enable and start wireguard-plex service now? (y/n)${NC}"
    read -p "   > " enable_service
    
    if [ "$enable_service" = "y" ] || [ "$enable_service" = "Y" ]; then
        systemctl enable wireguard-plex.service
        systemctl start wireguard-plex.service
        
        sleep 2
        
        if systemctl is-active --quiet wireguard-plex.service; then
            echo -e "${GREEN}✓ Service enabled and started${NC}"
        else
            echo -e "${YELLOW}⚠️  Service failed to start${NC}"
            echo "   Check logs: sudo journalctl -u wireguard-plex.service -n 50"
        fi
    fi
}

# Print summary
print_summary() {
    echo
    echo -e "${GREEN}╔════════════════════════════════════════╗${NC}"
    echo -e "${GREEN}║  Installation Complete! ✓              ║${NC}"
    echo -e "${GREEN}╚════════════════════════════════════════╝${NC}"
    echo
    echo -e "${BLUE}Installation Summary:${NC}"
    echo "  Installation Dir:  $INSTALL_DIR"
    echo "  Config Dir:        $CONFIG_DIR"
    echo "  Log Dir:           $LOG_DIR"
    echo "  Data Dir:          $DATA_DIR"
    echo
    echo -e "${BLUE}Next Steps:${NC}"
    echo "  1. Edit configuration:"
    echo "     ${YELLOW}sudo nano $CONFIG_DIR/config.json${NC}"
    echo
    echo "  2. View service logs:"
    echo "     ${YELLOW}sudo journalctl -u wireguard-plex.service -f${NC}"
    echo
    echo "  3. Check service status:"
    echo "     ${YELLOW}sudo systemctl status wireguard-plex.service${NC}"
    echo
    echo "  4. Manage service:"
    echo "     ${YELLOW}sudo systemctl {start|stop|restart} wireguard-plex.service${NC}"
    echo
    echo -e "${BLUE}CLI Commands:${NC}"
    echo "  Check VPN status:"
    echo "     ${YELLOW}sudo python3 $INSTALL_DIR/wg_service.py status${NC}"
    echo
    echo "  Add port forward:"
    echo "     ${YELLOW}sudo python3 $INSTALL_DIR/wg_service.py add-forward \\${NC}"
    echo "       ${YELLOW}--external-port 32400 \\${NC}"
    echo "       ${YELLOW}--internal-ip 192.168.1.100 \\${NC}"
    echo "       ${YELLOW}--internal-port 32400${NC}"
    echo
    echo "  List port forwards:"
    echo "     ${YELLOW}sudo python3 $INSTALL_DIR/wg_service.py list-forwards${NC}"
    echo
    echo -e "${BLUE}Documentation:${NC}"
    echo "  README:  https://github.com/torrentingbig420-cloud/plex-wireguard-plugin"
    echo
}

# Main installation flow
main() {
    install_dependencies
    create_directories
    copy_service_files
    install_python_deps
    install_systemd_service
    install_plex_plugin
    create_default_config
    setup_sudo_access
    enable_service
    print_summary
}

# Run main installation
main

exit 0

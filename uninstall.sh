#!/usr/bin/env bash
#
# hwcloud-console 卸载脚本
#
# 功能：
#   - 停止所有服务
#   - 删除 systemd 服务文件
#   - 删除程序文件
#   - 可选：删除依赖软件
#
# 使用方法：
#   sudo bash uninstall.sh
#

set -euo pipefail

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;36m'
NC='\033[0m'

INSTALL_DIR="/opt/hwcloud-demo"

info() { echo -e "${BLUE}[INFO]${NC} $*"; }
success() { echo -e "${GREEN}[SUCCESS]${NC} $*"; }
warn() { echo -e "${YELLOW}[WARN]${NC} $*"; }
error() { echo -e "${RED}[ERROR]${NC} $*" >&2; }
die() { error "$*"; exit 1; }

check_root() {
    if [ "$EUID" -ne 0 ]; then
        die "请使用 root 用户运行此脚本，或使用 sudo"
    fi
}

confirm() {
    echo ""
    echo -e "${YELLOW}警告：此操作将删除所有数据！${NC}"
    echo ""
    echo "即将卸载 hwcloud-console，包括："
    echo "  - 停止并删除所有服务"
    echo "  - 删除程序文件 ($INSTALL_DIR)"
    echo "  - 删除账号数据和配置"
    echo ""
    read -p "确定要继续吗？[y/N] " -n 1 -r
    echo ""
    if [[ ! $REPLY =~ ^[Yy]$ ]]; then
        echo "已取消卸载"
        exit 0
    fi
}

backup_data() {
    info "是否需要备份数据？"
    read -p "备份到 /root/hwcloud-backup-$(date +%Y%m%d_%H%M%S).tar.gz？[y/N] " -n 1 -r
    echo ""

    if [[ $REPLY =~ ^[Yy]$ ]]; then
        local backup_file="/root/hwcloud-backup-$(date +%Y%m%d_%H%M%S).tar.gz"
        info "正在备份数据..."
        tar -czf "$backup_file" \
            "$INSTALL_DIR/accounts" \
            "$INSTALL_DIR/state" \
            2>/dev/null || true
        success "数据已备份到: $backup_file"
    fi
}

stop_services() {
    info "停止所有服务..."

    local services=(
        "hwcloud-console"
        "hwcloud-camoufox"
        "hwcloud-novnc"
        "hwcloud-vnc"
        "hwcloud-xvfb"
        "hwcloud-websockify"
    )

    for service in "${services[@]}"; do
        if systemctl is-active --quiet "$service.service" 2>/dev/null; then
            systemctl stop "$service.service"
            echo "  已停止: $service"
        fi

        if systemctl is-enabled --quiet "$service.service" 2>/dev/null; then
            systemctl disable "$service.service"
            echo "  已禁用: $service"
        fi
    done

    success "所有服务已停止"
}

remove_services() {
    info "删除服务文件..."

    rm -f /etc/systemd/system/hwcloud-*.service
    systemctl daemon-reload

    success "服务文件已删除"
}

remove_files() {
    info "删除程序文件..."

    if [ -d "$INSTALL_DIR" ]; then
        rm -rf "$INSTALL_DIR"
        success "程序文件已删除: $INSTALL_DIR"
    else
        warn "程序目录不存在: $INSTALL_DIR"
    fi

    # 删除 install.sh 创建的 hwcloud 命令包装脚本
    if [ -L "/usr/local/bin/hwcloud" ] || [ -f "/usr/local/bin/hwcloud" ]; then
        rm -f /usr/local/bin/hwcloud
        success "已删除命令: /usr/local/bin/hwcloud"
    fi
}

remove_dependencies() {
    echo ""
    info "是否删除依赖软件（Go、Node.js、Python 包等）？"
    echo "  注意：如果系统中其他程序需要这些依赖，请选择 N"
    read -p "删除依赖？[y/N] " -n 1 -r
    echo ""

    if [[ $REPLY =~ ^[Yy]$ ]]; then
        info "删除依赖软件..."

        # 删除 Go
        if [ -d "/usr/local/go" ]; then
            rm -rf /usr/local/go
            sed -i '/\/usr\/local\/go\/bin/d' /etc/profile
            echo "  已删除: Go"
        fi
        # 删除 Go 自动下载的 toolchain 缓存（版本不匹配时曾多装的那份）
        rm -rf "$HOME/go/pkg/mod/golang.org/toolchain@"* 2>/dev/null || true

        # 删除 Node.js
        if command -v node &> /dev/null; then
            if [ -x "/usr/local/bin/node" ]; then
                # install.sh 从华为云镜像解压到 /usr/local 的 Node
                rm -f /usr/local/bin/node /usr/local/bin/npm /usr/local/bin/npx /usr/local/bin/corepack
                rm -rf /usr/local/lib/node_modules /usr/local/include/node
            elif command -v apt-get &> /dev/null; then
                apt-get remove -y nodejs
            elif command -v yum &> /dev/null; then
                yum remove -y nodejs
            fi
            echo "  已删除: Node.js"
        fi

        success "依赖软件已删除"
    else
        info "保留依赖软件"
    fi
}

clean_firewall() {
    info "清理防火墙规则..."

    if command -v ufw &> /dev/null; then
        ufw delete allow 8899/tcp 2>/dev/null || true
        ufw delete allow 5901/tcp 2>/dev/null || true
        success "UFW 规则已清理"
    elif command -v firewall-cmd &> /dev/null; then
        firewall-cmd --permanent --remove-port=8899/tcp 2>/dev/null || true
        firewall-cmd --permanent --remove-port=5901/tcp 2>/dev/null || true
        firewall-cmd --reload 2>/dev/null || true
        success "firewalld 规则已清理"
    fi
}

main() {
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    echo "  hwcloud-console 卸载脚本"
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"

    check_root
    confirm
    backup_data

    echo ""
    stop_services
    remove_services
    remove_files
    remove_dependencies
    clean_firewall

    echo ""
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    success "卸载完成！"
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    echo ""
    echo "感谢使用 hwcloud-console！"
}

main "$@"

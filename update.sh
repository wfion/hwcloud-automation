#!/usr/bin/env bash
#
# hwcloud-console 更新脚本
#
# 功能：
#   - 拉取最新代码
#   - 重新编译
#   - 备份旧版本
#   - 重启服务
#
# 使用方法：
#   sudo bash update.sh
#

set -euo pipefail

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;36m'
NC='\033[0m'

INSTALL_DIR="/opt/hwcloud-demo"
GO_BIN="/usr/local/go/bin/go"
# 与 install.sh 保持一致：大陆服务器走 Go 模块代理，禁止自动切换 toolchain
GOPROXY_MIRROR="${GOPROXY_MIRROR:-https://goproxy.cn|https://mirrors.aliyun.com/goproxy/|direct}"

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

check_installation() {
    if [ ! -d "$INSTALL_DIR" ]; then
        die "未找到 hwcloud-console 安装目录: $INSTALL_DIR"
    fi

    if [ ! -f "$INSTALL_DIR/go/bin/hwcloud" ]; then
        die "未找到 hwcloud 程序文件"
    fi

    if ! command -v "$GO_BIN" &> /dev/null; then
        die "未找到 Go 编译器: $GO_BIN"
    fi

    # 校验本机 Go 版本，避免 GOTOOLCHAIN=local 时 build 才报错
    local required current
    required=$(awk '/^go[[:space:]]/{print $2; exit}' "$INSTALL_DIR/go/go.mod" 2>/dev/null || true)
    current=$("$GO_BIN" version | awk '{print $3}' | sed 's/^go//')
    if [ -n "$required" ] && \
       [ "$(printf '%s\n%s\n' "$current" "$required" | sort -V | head -n1)" != "$required" ]; then
        die "Go 版本 $current 低于 go.mod 要求的 $required。请先执行 install.sh 升级 Go。"
    fi
}

get_current_version() {
    cd "$INSTALL_DIR"
    if [ -d .git ]; then
        git rev-parse --short HEAD 2>/dev/null || echo "unknown"
    else
        echo "unknown"
    fi
}

pull_latest_code() {
    info "拉取最新代码..."
    cd "$INSTALL_DIR"

    if [ ! -d .git ]; then
        warn "不是 Git 仓库，无法更新"
        return 1
    fi

    # 保存当前版本
    local old_version=$(get_current_version)

    # 拉取更新
    git fetch origin
    git pull origin main

    local new_version=$(get_current_version)

    if [ "$old_version" = "$new_version" ]; then
        info "已是最新版本 ($new_version)"
        return 2
    else
        success "代码已更新: $old_version -> $new_version"
        return 0
    fi
}

backup_binary() {
    info "备份当前版本..."

    local backup_name="hwcloud.bak.$(date +%Y%m%d_%H%M%S)"
    cp "$INSTALL_DIR/go/bin/hwcloud" "$INSTALL_DIR/go/bin/$backup_name"

    local size=$(du -h "$INSTALL_DIR/go/bin/$backup_name" | cut -f1)
    success "已备份到: $backup_name ($size)"

    # 只保留最近5个备份
    cd "$INSTALL_DIR/go/bin"
    ls -t hwcloud.bak.* 2>/dev/null | tail -n +6 | xargs -r rm
}

compile_binary() {
    info "编译新版本..."

    cd "$INSTALL_DIR/go"

    # 大陆网络：Go 依赖走国内代理，并禁止 go 命令再下载 toolchain
    export GOPROXY="$GOPROXY_MIRROR"
    export GOTOOLCHAIN=local

    # 下载依赖
    "$GO_BIN" mod download

    # 编译
    "$GO_BIN" build -trimpath -ldflags="-s -w" \
        -o /tmp/hwcloud.new ./cmd/hwcloud

    if [ $? -ne 0 ]; then
        die "编译失败"
    fi

    local size=$(du -h /tmp/hwcloud.new | cut -f1)
    success "编译成功 ($size)"
}

deploy_binary() {
    info "部署新版本..."

    # 停止服务
    systemctl stop hwcloud-console.service

    # 替换二进制文件
    if [ -d "$INSTALL_DIR/go/bin/hwcloud" ]; then
        rm -rf "$INSTALL_DIR/go/bin/hwcloud"
    fi
    mv -f /tmp/hwcloud.new "$INSTALL_DIR/go/bin/hwcloud"
    chmod +x "$INSTALL_DIR/go/bin/hwcloud"

    success "新版本已部署"
}

restart_service() {
    info "重启服务..."

    systemctl start hwcloud-console.service
    sleep 3

    if systemctl is-active --quiet hwcloud-console.service; then
        success "服务已启动"
        systemctl status hwcloud-console.service --no-pager -l | head -15
    else
        error "服务启动失败"
        systemctl status hwcloud-console.service --no-pager -l
        return 1
    fi
}

rollback() {
    warn "更新失败，正在回滚..."

    local latest_backup=$(ls -t "$INSTALL_DIR/go/bin/hwcloud.bak."* 2>/dev/null | head -1)
    if [ -n "$latest_backup" ]; then
        cp "$latest_backup" "$INSTALL_DIR/go/bin/hwcloud"
        systemctl start hwcloud-console.service
        error "已回滚到备份版本: $(basename $latest_backup)"
    else
        error "未找到备份文件，无法回滚"
    fi
}

update_dependencies() {
    echo ""
    info "是否更新 Python 依赖（Playwright 等）？"
    read -p "更新依赖？[y/N] " -n 1 -r
    echo ""

    if [[ $REPLY =~ ^[Yy]$ ]]; then
        info "更新 Python 依赖..."
        source "$INSTALL_DIR/venv/bin/activate"
        pip install --upgrade playwright camoufox
        playwright install chromium
        success "依赖已更新"
    fi
}

show_summary() {
    local new_version=$(get_current_version)

    cat << EOF

━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
✅ 更新完成！
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

📦 当前版本: $new_version

🌐 访问地址: http://$(hostname -I | awk '{print $1}'):8899

💡 提示:
  • 使用 Ctrl+Shift+R 强制刷新浏览器
  • 查看更新日志: cat $INSTALL_DIR/UI-UPDATE.md
  • 查看服务日志: tail -f $INSTALL_DIR/logs/service.log

EOF
}

main() {
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    echo "  hwcloud-console 更新脚本"
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    echo ""

    check_root
    check_installation

    local old_version=$(get_current_version)
    echo "当前版本: $old_version"
    echo ""

    # 拉取代码
    if ! pull_latest_code; then
        local ret=$?
        if [ $ret -eq 2 ]; then
            info "无需更新"
            exit 0
        else
            die "拉取代码失败"
        fi
    fi

    echo ""

    # 备份
    backup_binary

    # 编译
    if ! compile_binary; then
        die "编译失败"
    fi

    # 部署
    if ! deploy_binary; then
        rollback
        die "部署失败"
    fi

    # 重启
    if ! restart_service; then
        rollback
        die "服务启动失败"
    fi

    # 可选：更新依赖
    update_dependencies

    show_summary
    success "更新完成！"
}

# 错误处理
trap 'error "更新过程中发生错误"' ERR

main "$@"

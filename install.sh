#!/usr/bin/env bash
#
# hwcloud-console 一键部署脚本
#
# 功能：
#   - 检查系统环境
#   - 安装所有依赖（Go、Node.js、Python、浏览器等）
#   - 克隆项目代码
#   - 编译程序
#   - 配置 systemd 服务
#   - 启动服务
#
# 使用方法：
#   curl -fsSL https://raw.githubusercontent.com/wfion/hwcloud-automation/main/install.sh | bash
#
# 大陆服务器如果 raw.githubusercontent.com 打不开，可改走 gh-proxy：
#   curl -fsSL https://gh-proxy.com/https://raw.githubusercontent.com/wfion/hwcloud-automation/main/install.sh | bash
#
# 或者：
#   wget -qO- https://raw.githubusercontent.com/wfion/hwcloud-automation/main/install.sh | bash
#

set -euo pipefail

# 颜色定义
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;36m'
BOLD='\033[1m'
NC='\033[0m' # No Color

# 配置变量
INSTALL_DIR="/opt/hwcloud-demo"
REPO_URL="${REPO_URL:-https://github.com/wfion/hwcloud-automation.git}"
REPO_BRANCH="${REPO_BRANCH:-main}"
SERVICE_PORT="8899"

# 注意：必须与 go/go.mod 里声明的 Go 版本一致（当前 go 1.23.1）。
# 以前这里写 1.22.0，而 go.mod 要求 1.23.1，Go 1.21+ 的自动 toolchain
# 切换会再去 proxy.golang.org 下载一份 go1.23.1，于是机器上会同时出现
# 两个 Go；大陆网络访问 proxy.golang.org / go.dev 会卡住甚至超时。
GO_VERSION="1.23.1"
NODE_VERSION="20.20.2"
NODE_BIN=""   # 实际 node 可执行文件路径，install_nodejs 检测后填充
VNC_PASSWORD_VALUE=""   # setup_vnc 生成，setup_vnc/show_completion 共用

# Playwright 版本必须与 go/go.mod 里的 playwright-go v0.6100.0 对齐：
# Go driver 1.61.1 使用 Chromium revision 1228；
# Python playwright 1.61.0 下载的也是 revision 1228，两者才共用同一份浏览器。
PLAYWRIGHT_PY_VERSION="1.61.0"
CAMOUFOX_VERSION="0.5.8"

# ── 大陆镜像 ─────────────────────────────────────────────────
# 默认全部走国内镜像。需要直连官方源时，在执行前覆盖对应环境变量即可。
# 镜像对应关系与说明见 docs/大陆网络镜像.md。
GO_DOWNLOAD_MIRROR="${GO_DOWNLOAD_MIRROR:-https://mirrors.aliyun.com/golang}"
GO_DOWNLOAD_FALLBACK="${GO_DOWNLOAD_FALLBACK:-https://golang.google.cn/dl}"
GOPROXY_MIRROR="${GOPROXY_MIRROR:-https://goproxy.cn|https://mirrors.aliyun.com/goproxy/|direct}"
NODE_DIST_MIRROR="${NODE_DIST_MIRROR:-https://mirrors.huaweicloud.com/nodejs}"
NODE_DIST_FALLBACK="${NODE_DIST_FALLBACK:-https://registry.npmmirror.com/-/binary/node}"
NPM_REGISTRY="${NPM_REGISTRY:-https://registry.npmmirror.com}"
PIP_INDEX="${PIP_INDEX:-https://pypi.tuna.tsinghua.edu.cn/simple}"
PLAYWRIGHT_DOWNLOAD_HOST="${PLAYWRIGHT_DOWNLOAD_HOST:-https://registry.npmmirror.com/-/binary/playwright}"
GH_PROXY="${GH_PROXY:-https://gh-proxy.com}"
GH_PROXY_FALLBACK="${GH_PROXY_FALLBACK:-https://ghfast.top}"

# 日志函数
info() { echo -e "${BLUE}[INFO]${NC} $*"; }
success() { echo -e "${GREEN}[SUCCESS]${NC} $*"; }
warn() { echo -e "${YELLOW}[WARN]${NC} $*"; }
error() { echo -e "${RED}[ERROR]${NC} $*" >&2; }
die() { error "$*"; exit 1; }

# version_ge A B：A >= B 时返回 0
version_ge() {
    [ "$(printf '%s\n%s\n' "$1" "$2" | sort -V | head -n1)" = "$2" ]
}

# 把 Go 的模块代理和 toolchain 策略固定下来。
# GOTOOLCHAIN=local 很关键：它禁止 Go 因为 go.mod 版本更高而偷偷
# 再下载一个 Go（那一步默认走 proxy.golang.org，大陆会卡死）。
configure_go_env() {
    local gobin="/usr/local/go/bin/go"
    [ -x "$gobin" ] || gobin="$(command -v go)"
    export GOPROXY="$GOPROXY_MIRROR"
    export GOTOOLCHAIN=local
    if [ -n "$gobin" ]; then
        "$gobin" env -w GOPROXY="$GOPROXY_MIRROR" GOTOOLCHAIN=local >/dev/null 2>&1 || true
    fi
}

# 显示欢迎信息
show_banner() {
    cat << 'EOF'
╔════════════════════════════════════════════════════════════╗
║                                                            ║
║          hwcloud-console 一键部署脚本                      ║
║                                                            ║
║          华为云账号管理 & 自动化任务平台                   ║
║                                                            ║
╚════════════════════════════════════════════════════════════╝
EOF
    echo ""
}

# 检查是否为 root 用户
check_root() {
    if [ "$EUID" -ne 0 ]; then
        die "请使用 root 用户运行此脚本，或使用 sudo"
    fi
}

# 检测操作系统
detect_os() {
    info "检测操作系统..."

    if [ -f /etc/os-release ]; then
        . /etc/os-release
        OS=$ID
        OS_VERSION=$VERSION_ID
    else
        die "无法检测操作系统类型"
    fi

    case $OS in
        ubuntu|debian)
            PKG_MANAGER="apt-get"
            success "检测到系统: $OS $OS_VERSION"
            ;;
        centos|rhel|rocky|almalinux)
            PKG_MANAGER="yum"
            success "检测到系统: $OS $OS_VERSION"
            ;;
        *)
            die "不支持的操作系统: $OS"
            ;;
    esac
}

# 检查系统要求
check_requirements() {
    info "检查系统要求..."

    # 检查内存（至少 2GB）
    total_mem=$(free -m | awk '/^Mem:/{print $2}')
    if [ "$total_mem" -lt 1800 ]; then
        warn "系统内存较低 (${total_mem}MB)，建议至少 2GB"
    else
        success "内存检查通过 (${total_mem}MB)"
    fi

    # 检查磁盘空间（至少 5GB）
    free_space=$(df -BG / | awk 'NR==2 {print $4}' | sed 's/G//')
    if [ "$free_space" -lt 5 ]; then
        die "磁盘空间不足，需要至少 5GB 可用空间"
    else
        success "磁盘空间检查通过 (${free_space}GB 可用)"
    fi
}

# 安装基础依赖
install_base_deps() {
    info "更新系统包管理器..."

    if [ "$PKG_MANAGER" = "apt-get" ]; then
        apt-get update -qq
        apt-get install -y -qq curl wget git build-essential \
            python3 python3-pip python3-venv \
            xvfb x11vnc supervisor \
            fonts-wqy-zenhei fonts-noto-cjk \
            ca-certificates gnupg lsb-release
    else
        yum update -y -q
        yum install -y -q curl wget git gcc gcc-c++ make \
            python3 python3-pip \
            xorg-x11-server-Xvfb x11vnc supervisor \
            wqy-zenhei-fonts \
            ca-certificates
    fi

    success "基础依赖安装完成"
}

# 安装 Go
install_go() {
    if command -v go &> /dev/null; then
        local current_version
        current_version=$(go version | awk '{print $3}' | sed 's/^go//')
        if version_ge "$current_version" "$GO_VERSION"; then
            info "Go 已安装 (版本: $current_version，满足 >= $GO_VERSION)"
            configure_go_env
            return
        fi
        warn "已安装 Go $current_version 低于 go.mod 要求的 $GO_VERSION，将升级"
    fi

    info "安装 Go $GO_VERSION（从大陆镜像下载）..."

    local arch=$(uname -m)
    case $arch in
        x86_64) arch="amd64" ;;
        aarch64) arch="arm64" ;;
        armv7l) arch="armv6l" ;;
        *) die "不支持的架构: $arch" ;;
    esac

    local pkg="go${GO_VERSION}.linux-${arch}.tar.gz"
    local urls=(
        "${GO_DOWNLOAD_MIRROR%/}/${pkg}"
        "${GO_DOWNLOAD_FALLBACK%/}/${pkg}"
        "https://go.dev/dl/${pkg}"
    )

    local ok=0 url
    for url in "${urls[@]}"; do
        info "尝试下载: $url"
        if wget -q --timeout=30 --tries=2 "$url" -O /tmp/go.tar.gz \
            && [ -s /tmp/go.tar.gz ] \
            && tar -tzf /tmp/go.tar.gz >/dev/null 2>&1; then
            ok=1
            break
        fi
        warn "下载失败: $url"
    done

    if [ "$ok" != "1" ]; then
        die "Go 下载失败。可设置 GO_DOWNLOAD_MIRROR 指向可用镜像后重试。"
    fi

    rm -rf /usr/local/go
    tar -C /usr/local -xzf /tmp/go.tar.gz
    rm -f /tmp/go.tar.gz

    # 清掉以前版本不一致时 Go 自动下载的 toolchain 缓存（就是多出来的那份 Go）
    rm -rf "$HOME/go/pkg/mod/golang.org/toolchain@"* 2>/dev/null || true

    # 添加到 PATH
    if ! grep -q "/usr/local/go/bin" /etc/profile; then
        echo 'export PATH=$PATH:/usr/local/go/bin' >> /etc/profile
    fi
    configure_go_env

    success "Go 安装完成 (版本: $(/usr/local/go/bin/go version | awk '{print $3}'))"
}

# 安装 Node.js (用于 Playwright driver)
install_nodejs() {
    if command -v node &> /dev/null; then
        local current_version
        current_version=$(node -v)
        local major
        major=$(echo "$current_version" | sed 's/^v//' | cut -d. -f1)
        if [ "${major:-0}" -ge 18 ] 2>/dev/null; then
            NODE_BIN="$(command -v node)"
            info "Node.js 已安装 (版本: $current_version，路径: $NODE_BIN)"
            return
        fi
        warn "Node.js $current_version 过旧（需要 >= 18），将升级"
    fi

    info "安装 Node.js v$NODE_VERSION（从大陆镜像下载）..."

    local arch=$(uname -m)
    case $arch in
        x86_64) arch="x64" ;;
        aarch64) arch="arm64" ;;
        armv7l) arch="armv7l" ;;
        *) die "不支持的架构: $arch" ;;
    esac

    local pkg="node-v${NODE_VERSION}-linux-${arch}.tar.gz"
    # 华为云 Node 镜像路径形如 /nodejs/v20.20.2/node-v20.20.2-linux-x64.tar.gz
    local urls=(
        "${NODE_DIST_MIRROR%/}/v${NODE_VERSION}/${pkg}"
        "${NODE_DIST_FALLBACK%/}/v${NODE_VERSION}/${pkg}"
        "https://nodejs.org/dist/v${NODE_VERSION}/${pkg}"
    )

    local ok=0 url
    for url in "${urls[@]}"; do
        info "尝试下载: $url"
        if wget -q --timeout=30 --tries=2 "$url" -O /tmp/node.tar.gz \
            && [ -s /tmp/node.tar.gz ] \
            && tar -tzf /tmp/node.tar.gz >/dev/null 2>&1; then
            ok=1
            break
        fi
        warn "下载失败: $url"
    done

    if [ "$ok" != "1" ]; then
        die "Node.js 下载失败。可设置 NODE_DIST_MIRROR 指向可用镜像后重试。"
    fi

    # 解压到 /usr/local，得到 /usr/local/bin/node 和 npm
    tar -C /usr/local --strip-components=1 -xzf /tmp/node.tar.gz
    rm -f /tmp/node.tar.gz

    NODE_BIN="/usr/local/bin/node"
    [ -x "$NODE_BIN" ] || die "Node.js 安装后仍找不到 $NODE_BIN"

    success "Node.js 安装完成 (版本: $("$NODE_BIN" -v)，路径: $NODE_BIN)"
}

# 安装 Playwright 和浏览器
install_playwright() {
    info "安装 Playwright 和 Chromium 浏览器..."

    # 创建 Python 虚拟环境
    python3 -m venv "$INSTALL_DIR/venv"
    source "$INSTALL_DIR/venv/bin/activate"

    # PyPI 走清华镜像；npm 走 npmmirror，避免 registry.npmjs.org 卡住
    export PIP_INDEX_URL="$PIP_INDEX"
    export npm_config_registry="$NPM_REGISTRY"
    pip3 install --quiet --upgrade pip
    # 版本锁定：playwright 1.61.0 对应 Chromium 1228，与 Go 侧 driver 1.61.1 一致
    pip3 install --quiet \
        "playwright==${PLAYWRIGHT_PY_VERSION}" \
        "camoufox[geoip]==${CAMOUFOX_VERSION}" \
        "websockify==0.13.0"

    # Playwright 浏览器默认从 cdn.playwright.dev 下载，大陆经常卡死。
    # 这里改走 npmmirror 的 playwright 镜像，并装到服务实际读取的目录。
    export PLAYWRIGHT_DOWNLOAD_HOST
    export PLAYWRIGHT_BROWSERS_PATH="$INSTALL_DIR/browsers"
    mkdir -p "$PLAYWRIGHT_BROWSERS_PATH"

    playwright install chromium
    playwright install-deps

    success "Playwright 和浏览器安装完成"
}

# 克隆项目代码
clone_repository() {
    info "克隆项目代码..."

    if [ -d "$INSTALL_DIR/.git" ]; then
        warn "项目目录已存在，拉取最新代码..."
        cd "$INSTALL_DIR"
        if ! git pull --ff-only origin "$REPO_BRANCH"; then
            warn "直连 GitHub 拉取失败，尝试 gh-proxy 镜像..."
            git remote set-url origin "${GH_PROXY%/}/${REPO_URL}" || true
            git pull --ff-only origin "$REPO_BRANCH" || die "拉取代码失败，请检查网络或设置 GH_PROXY"
            git remote set-url origin "$REPO_URL" || true
        fi
    else
        rm -rf "$INSTALL_DIR"
        if ! git clone --branch "$REPO_BRANCH" "$REPO_URL" "$INSTALL_DIR"; then
            warn "直连 GitHub 克隆失败，改走大陆 gh-proxy 镜像..."
            local mirror ok=0
            for mirror in "$GH_PROXY" "$GH_PROXY_FALLBACK"; do
                info "尝试: ${mirror%/}/${REPO_URL} (分支 $REPO_BRANCH)"
                rm -rf "$INSTALL_DIR"
                if git clone --branch "$REPO_BRANCH" "${mirror%/}/${REPO_URL}" "$INSTALL_DIR"; then
                    ok=1
                    # 把 origin 还原成官方地址，后续 update.sh 仍按原逻辑工作
                    git -C "$INSTALL_DIR" remote set-url origin "$REPO_URL" || true
                    break
                fi
            done
            [ "$ok" = "1" ] || die "克隆失败。可设置 GH_PROXY 或 REPO_URL 后重试。"
        fi
    fi

    cd "$INSTALL_DIR"
    success "代码克隆完成"
}

# 编译程序
build_project() {
    info "编译 hwcloud 程序..."

    cd "$INSTALL_DIR/go"

    # 强制走大陆 Go 模块代理，并禁止 Go 自动下载 toolchain
    export GOPROXY="$GOPROXY_MIRROR"
    export GOTOOLCHAIN=local

    # 下载 Go 依赖
    /usr/local/go/bin/go mod download

    # 编译
    mkdir -p "$INSTALL_DIR/go/bin"
    local tmp_bin="$INSTALL_DIR/go/bin/.hwcloud.new"
    rm -f "$tmp_bin"
    /usr/local/go/bin/go build -trimpath -ldflags="-s -w" \
        -o "$tmp_bin" ./cmd/hwcloud

    chmod +x "$tmp_bin"
    # 不要直接覆盖正在运行的二进制：先删掉异常的旧路径（可能是目录），
    # 再用 mv 原子替换，避免 "build output ... already exists / text file busy"
    if [ -d "$INSTALL_DIR/go/bin/hwcloud" ]; then
        rm -rf "$INSTALL_DIR/go/bin/hwcloud"
    fi
    mv -f "$tmp_bin" "$INSTALL_DIR/go/bin/hwcloud"

    # 安装 hwcloud 命令。
    # 不能只做软链：交互式 CLI 的 shell 环境没有 systemd 里的
    # PLAYWRIGHT_BROWSERS_PATH，会去 /root/.cache/ms-playwright 找浏览器，
    # 报 "Executable doesn't exist at .../chromium-1228/..."。
    # 这里写一个包装脚本，把所有运行环境都补齐，再 exec 真正的二进制。
    cat > /usr/local/bin/hwcloud <<WRAPPER
#!/usr/bin/env bash
export HOME="\${HOME:-/root}"
export HWCLOUD_HOME="$INSTALL_DIR"
# 新版安装把浏览器放在 $INSTALL_DIR/browsers；旧版可能还在
# /root/.cache/ms-playwright。哪个存在就用哪个，避免 CLI 找不到浏览器。
if [ -d "$INSTALL_DIR/browsers/chromium-1228" ]; then
    export PLAYWRIGHT_BROWSERS_PATH="$INSTALL_DIR/browsers"
elif [ -d "\$HOME/.cache/ms-playwright/chromium-1228" ]; then
    export PLAYWRIGHT_BROWSERS_PATH="\$HOME/.cache/ms-playwright"
else
    export PLAYWRIGHT_BROWSERS_PATH="$INSTALL_DIR/browsers"
fi
export PLAYWRIGHT_GO_NPM_REGISTRY="$NPM_REGISTRY"
export NODE_MIRROR="$NODE_DIST_MIRROR"
# 不写死 Node 路径：旧安装可能是 /usr/bin/node，新安装是 /usr/local/bin/node。
unset PLAYWRIGHT_NODEJS_PATH
NODE_EXE="\$(command -v node 2>/dev/null || true)"
[ -n "\$NODE_EXE" ] || NODE_EXE="$NODE_BIN"
if [ -x "\$NODE_EXE" ]; then
    export PLAYWRIGHT_NODEJS_PATH="\$NODE_EXE"
fi
if [ -z "\${DISPLAY:-}" ] && [ -e /tmp/.X11-unix/X99 ]; then
    export DISPLAY=:99
fi
exec "$INSTALL_DIR/go/bin/hwcloud" "\$@"
WRAPPER
    chmod +x /usr/local/bin/hwcloud

    local file_size=$(du -h "$INSTALL_DIR/go/bin/hwcloud" | cut -f1)
    success "程序编译完成 (大小: $file_size)"
}

# 配置 Xvfb (虚拟显示)
setup_xvfb() {
    info "配置虚拟显示 (Xvfb)..."

    cat > /etc/systemd/system/hwcloud-xvfb.service << 'EOF'
[Unit]
Description=Xvfb virtual display for hwcloud
After=network.target

[Service]
Type=simple
ExecStart=/usr/bin/Xvfb :99 -screen 0 1920x1080x24 -ac +extension GLX +render -noreset
Restart=always
RestartSec=10

[Install]
WantedBy=multi-user.target
EOF

    systemctl daemon-reload
    systemctl enable hwcloud-xvfb.service
    systemctl start hwcloud-xvfb.service

    success "Xvfb 配置完成"
}

# 配置 VNC (用于验证码处理)
setup_vnc() {
    info "配置 VNC 服务..."

    # 每次安装生成随机 VNC 密码，不再用固定弱密码。
    # 明文写入 state/vnc_password.txt 供面板 /api/vnc 读取并自动填充 noVNC。
    if [ -n "${VNC_PASSWORD:-}" ]; then
        VNC_PASSWORD_VALUE="$VNC_PASSWORD"
    else
        VNC_PASSWORD_VALUE="$(head -c 24 /dev/urandom | base64 | tr -dc 'A-Za-z0-9' | head -c 16)"
    fi
    [ -n "$VNC_PASSWORD_VALUE" ] || die "生成 VNC 密码失败"

    mkdir -p "$INSTALL_DIR/state" ~/.vnc
    x11vnc -storepasswd "$VNC_PASSWORD_VALUE" "$INSTALL_DIR/state/x11vnc.pass" >/dev/null
    chmod 600 "$INSTALL_DIR/state/x11vnc.pass"

    printf '%s\n' "$VNC_PASSWORD_VALUE" > "$INSTALL_DIR/state/vnc_password.txt"
    chmod 600 "$INSTALL_DIR/state/vnc_password.txt"

    cat > /etc/systemd/system/hwcloud-vnc.service << EOF
[Unit]
Description=x11vnc for hwcloud manual captcha solving
After=hwcloud-xvfb.service
Requires=hwcloud-xvfb.service

[Service]
Type=simple
Environment=DISPLAY=:99
# -localhost：5901 只监听本机，公网只能经面板 /vnc/ 访问（面板有登录鉴权）
ExecStart=/usr/bin/x11vnc -display :99 -forever -shared -rfbauth $INSTALL_DIR/state/x11vnc.pass -rfbport 5901 -localhost
Restart=always
RestartSec=10

[Install]
WantedBy=multi-user.target
EOF

    systemctl daemon-reload
    systemctl enable hwcloud-vnc.service
    systemctl start hwcloud-vnc.service

    success "VNC 配置完成 (端口: 5901，仅本机监听，密码已写入 state/vnc_password.txt)"
}

# 配置 noVNC (网页版 VNC)
setup_novnc() {
    info "配置 noVNC (网页版 VNC)..."

    if [ -d "$INSTALL_DIR/deploy/novnc" ]; then
        rm -rf "$INSTALL_DIR/noVNC-1.5.0"
        cp -a "$INSTALL_DIR/deploy/novnc" "$INSTALL_DIR/noVNC-1.5.0"
    else
        warn "未找到 $INSTALL_DIR/deploy/novnc，网页版 VNC 可能无法使用"
    fi

    cat > /etc/systemd/system/hwcloud-novnc.service << EOF
[Unit]
Description=noVNC websockify for hwcloud
After=hwcloud-vnc.service
Requires=hwcloud-vnc.service

[Service]
Type=simple
Environment=HOME=/root
Environment=XDG_CACHE_HOME=/root/.cache
ExecStart=$INSTALL_DIR/venv/bin/python -m websockify --web $INSTALL_DIR/noVNC-1.5.0 6080 127.0.0.1:5901
Restart=always
RestartSec=10

[Install]
WantedBy=multi-user.target
EOF

    systemctl daemon-reload
    systemctl enable hwcloud-novnc.service
    systemctl start hwcloud-novnc.service

    success "noVNC 配置完成 (http://服务器IP:${SERVICE_PORT}/vnc/)"
}

# 配置 Camoufox (浏览器指纹伪装)
setup_camoufox() {
    info "配置 Camoufox 服务..."

    cat > /etc/systemd/system/hwcloud-camoufox.service << EOF
[Unit]
Description=Camoufox login service for hwcloud-console
After=network.target hwcloud-xvfb.service
Requires=hwcloud-xvfb.service

[Service]
Type=simple
WorkingDirectory=$INSTALL_DIR
Environment=DISPLAY=:99
Environment=HOME=/root
Environment=XDG_CACHE_HOME=/root/.cache
Environment=PYTHONUNBUFFERED=1
ExecStart=$INSTALL_DIR/venv/bin/python $INSTALL_DIR/camoufox_server.py
Restart=always
RestartSec=10
StandardOutput=append:$INSTALL_DIR/logs/camoufox.log
StandardError=append:$INSTALL_DIR/logs/camoufox.log

[Install]
WantedBy=multi-user.target
EOF

    systemctl daemon-reload
    systemctl enable hwcloud-camoufox.service
    systemctl start hwcloud-camoufox.service

    success "Camoufox 配置完成"
}

# 配置主服务
setup_main_service() {
    info "配置 hwcloud-console 主服务..."

    mkdir -p "$INSTALL_DIR/logs"
    mkdir -p "$INSTALL_DIR/state"

    cat > /etc/systemd/system/hwcloud-console.service << EOF
[Unit]
Description=hwcloud web console
After=network.target hwcloud-xvfb.service hwcloud-camoufox.service
Requires=hwcloud-xvfb.service

[Service]
Type=simple
WorkingDirectory=$INSTALL_DIR
Environment=DISPLAY=:99
# systemd 不保证设置 HOME；playwright-go 取默认缓存目录时会报 $HOME is not defined
Environment=HOME=/root
Environment=XDG_CACHE_HOME=/root/.cache
Environment=HWCLOUD_HOME=$INSTALL_DIR
Environment=PLAYWRIGHT_BROWSERS_PATH=$INSTALL_DIR/browsers
# 首次运行浏览器任务时 playwright-go 需要下载 driver：
# 这两个镜像分别替代 registry.npmjs.org 和 nodejs.org（大陆直连会卡住）。
Environment=PLAYWRIGHT_GO_NPM_REGISTRY=$NPM_REGISTRY
Environment=NODE_MIRROR=$NODE_DIST_MIRROR
# 复用系统 Node，省掉 playwright-go 再下载一份 Node
Environment=PLAYWRIGHT_NODEJS_PATH=$NODE_BIN
ExecStart=$INSTALL_DIR/go/bin/hwcloud serve --addr :$SERVICE_PORT
Restart=always
RestartSec=10
StandardOutput=append:$INSTALL_DIR/logs/service.log
StandardError=append:$INSTALL_DIR/logs/service.log

[Install]
WantedBy=multi-user.target
EOF

    systemctl daemon-reload
    systemctl enable hwcloud-console.service
    systemctl start hwcloud-console.service

    success "主服务配置完成"
}

# 配置防火墙
setup_firewall() {
    info "配置防火墙..."

    if command -v ufw &> /dev/null; then
        ufw allow "$SERVICE_PORT/tcp" comment "hwcloud-console"
        success "UFW 防火墙规则已添加"
    elif command -v firewall-cmd &> /dev/null; then
        firewall-cmd --permanent --add-port="$SERVICE_PORT/tcp"
        firewall-cmd --reload
        success "firewalld 防火墙规则已添加"
    else
        warn "未检测到防火墙，请手动开放端口 $SERVICE_PORT"
    fi
}

# 检查服务状态
check_services() {
    info "检查服务状态..."
    echo ""

    local services=(
        "hwcloud-xvfb"
        "hwcloud-vnc"
        "hwcloud-novnc"
        "hwcloud-camoufox"
        "hwcloud-console"
    )

    local all_ok=true
    for service in "${services[@]}"; do
        if systemctl is-active --quiet "$service.service"; then
            echo -e "  ${GREEN}✓${NC} $service.service - ${GREEN}运行中${NC}"
        else
            echo -e "  ${RED}✗${NC} $service.service - ${RED}已停止${NC}"
            all_ok=false
        fi
    done

    echo ""

    if $all_ok; then
        success "所有服务运行正常"
    else
        warn "部分服务未正常启动，请检查日志"
    fi
}

# 显示安装完成信息
show_completion() {
    local server_ip=$(hostname -I | awk '{print $1}')

    cat << EOF

╔════════════════════════════════════════════════════════════╗
║                                                            ║
║                  🎉 安装完成！🎉                           ║
║                                                            ║
╚════════════════════════════════════════════════════════════╝

📦 安装目录: $INSTALL_DIR

🌐 访问地址:
   • Web 控制台: http://${server_ip}:${SERVICE_PORT}
   • 网页版 VNC: http://${server_ip}:${SERVICE_PORT}/vnc/ （需先登录面板）
   • 原生 VNC: 127.0.0.1:5901（仅本机，建议 SSH 隧道；密码见 state/vnc_password.txt）

📋 服务管理命令:
   • 查看状态: systemctl status hwcloud-console
   • 重启服务: systemctl restart hwcloud-console
   • 查看日志: tail -f $INSTALL_DIR/logs/service.log

📂 重要目录:
   • 日志目录: $INSTALL_DIR/logs/
   • 数据目录: $INSTALL_DIR/state/
   • 账号数据: $INSTALL_DIR/accounts/

⚙️  下一步操作:
   1. 在浏览器中访问 http://${server_ip}:${SERVICE_PORT}
   2. 首次访问会要求设置管理员账号
   3. 添加华为云账号开始使用

📖 文档地址:
   • GitHub: https://github.com/wfion/hwcloud-automation
   • 更新文档: $INSTALL_DIR/UI-UPDATE.md

💡 提示:
   • 使用 Ctrl+Shift+R 强制刷新浏览器查看最新 UI
   • VNC 可用于手动处理验证码
   • 所有服务都已配置开机自启

EOF
}

# 主安装流程
main() {
    show_banner

    info "开始安装 hwcloud-console..."
    echo ""

    check_root
    detect_os
    check_requirements

    echo ""
    info "开始安装依赖包，这可能需要几分钟..."
    echo ""

    install_base_deps
    install_go
    install_nodejs

    echo ""
    clone_repository

    echo ""
    install_playwright

    echo ""
    build_project

    echo ""
    info "配置系统服务..."
    echo ""

    setup_xvfb
    setup_vnc
    setup_novnc
    setup_camoufox
    setup_main_service

    echo ""
    setup_firewall

    echo ""
    sleep 3  # 等待服务启动
    check_services

    show_completion

    success "安装完成！"
}

# 错误处理
trap 'error "安装过程中发生错误"; exit 1' ERR

# 执行主流程
main "$@"

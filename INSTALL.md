# hwcloud-console 快速部署指南

## 📋 系统要求

### 最低配置
- **操作系统**: Ubuntu 20.04+ / Debian 11+ / CentOS 8+ / Rocky Linux 8+
- **CPU**: 2 核心
- **内存**: 2 GB
- **磁盘**: 5 GB 可用空间
- **网络**: 能够访问外网（下载依赖）

### 推荐配置
- **CPU**: 4 核心或更多
- **内存**: 4 GB 或更多
- **磁盘**: 10 GB 或更多

### 端口需求
- **8899**: Web 控制台（必需）
- **5901**: VNC 服务器（可选，用于手动处理验证码）

## 🌏 大陆服务器的下载镜像

`install.sh` 已经默认使用国内镜像，不需要手动设置。它解决的典型问题：

- **为什么装了两个 Go**：脚本以前固定装 Go `1.22.0`，而 `go/go.mod` 要求 `go 1.23.1`。Go 1.21+ 的 toolchain 机制发现版本不够，会再去 `proxy.golang.org` 下载一个 `go1.23.1`，于是 `/usr/local/go` 是 1.22.0，模块缓存里又多一份 1.23.1，并且这一步在大陆网络会卡住。
- 现在脚本直接安装 `1.23.1`，并设置 `GOTOOLCHAIN=local`，不会再自动下载第二个 Go。

| 下载内容 | 官方地址（大陆常卡） | 默认使用的镜像 |
| --- | --- | --- |
| Go 二进制包 | `https://go.dev/dl/` | `https://mirrors.aliyun.com/golang/` |
| Go 模块 | `https://proxy.golang.org` | `https://goproxy.cn`（备用：`https://mirrors.aliyun.com/goproxy/`） |
| Node.js | `https://nodejs.org/dist/` | `https://mirrors.huaweicloud.com/nodejs/`（备用：`https://registry.npmmirror.com/-/binary/node`） |
| npm / Playwright driver | `https://registry.npmjs.org` | `https://registry.npmmirror.com` |
| Playwright 浏览器 | `https://cdn.playwright.dev` | `https://registry.npmmirror.com/-/binary/playwright` |
| Python 包（pip） | `https://pypi.org/simple` | `https://pypi.tuna.tsinghua.edu.cn/simple` |
| GitHub 源码 / raw | `https://github.com` | `https://gh-proxy.com/https://github.com/...` |

需要临时直连官方源时，可以在执行脚本前覆盖对应变量，例如：

```bash
GO_DOWNLOAD_MIRROR=https://go.dev/dl \
GOPROXY_MIRROR=https://proxy.golang.org,direct \
NODE_DIST_MIRROR=https://nodejs.org/dist \
sudo -E bash install.sh
```

更完整的说明见 [docs/大陆网络镜像.md](./docs/大陆网络镜像.md)。

## 🚀 一键安装

### 方法一：使用 curl

```bash
curl -fsSL https://raw.githubusercontent.com/wfion/hwcloud-automation/main/install.sh | sudo bash
```

### 方法二：使用 wget

```bash
wget -qO- https://raw.githubusercontent.com/wfion/hwcloud-automation/main/install.sh | sudo bash
```

> 大陆服务器若无法访问 `raw.githubusercontent.com`，在 URL 前加
> `https://gh-proxy.com/` 即可，例如：
> `curl -fsSL https://gh-proxy.com/https://raw.githubusercontent.com/wfion/hwcloud-automation/main/install.sh | sudo bash`

### 方法三：手动下载执行

```bash
# 下载脚本
wget https://raw.githubusercontent.com/wfion/hwcloud-automation/main/install.sh

# 添加执行权限
chmod +x install.sh

# 执行安装
sudo ./install.sh
```

## 📦 自动安装的组件

安装脚本会自动安装以下所有组件：

### 1. 编程语言和运行时
- **Go 1.23.1**: 用于编译主程序（与 `go/go.mod` 一致）
- **Node.js 20**: 用于某些辅助脚本
- **Python 3**: 用于浏览器自动化

### 2. 浏览器和自动化工具
- **Playwright 1.61.0**: 浏览器自动化框架（Chromium revision 1228，与 Go 侧 driver 1.61.1 对齐）
- **Chromium**: 无头浏览器
- **Camoufox**: 浏览器指纹伪装工具
- **Xvfb**: 虚拟显示服务器（无桌面环境运行浏览器）
- **x11vnc**: VNC 服务器（远程查看浏览器画面）

### 3. 系统服务
安装脚本会自动配置以下 systemd 服务：

- `hwcloud-xvfb.service` - 虚拟显示
- `hwcloud-vnc.service` - VNC 远程访问
- `hwcloud-novnc.service` - 网页版 VNC（面板 /vnc/ 使用）
- `hwcloud-camoufox.service` - 浏览器服务
- `hwcloud-console.service` - 主控制台服务

所有服务都配置为**开机自启动**。

### 4. 中文字体
- 文泉驿正黑字体
- Noto CJK 字体

确保浏览器能够正确显示中文界面。

## ⏱️ 安装时间

根据网络速度和服务器性能，完整安装大约需要：
- **快速网络**: 5-10 分钟
- **一般网络**: 10-20 分钟
- **较慢网络**: 20-30 分钟

主要时间消耗在下载 Chromium 浏览器（约 300MB）。

## 🎯 安装后的第一步

### 1. 访问 Web 控制台

安装完成后，在浏览器中访问：

```
http://你的服务器IP:8899
```

**重要**: 首次访问请使用 `Ctrl+Shift+R` 强制刷新浏览器。

### 命令行（可选）

安装脚本会创建 `/usr/local/bin/hwcloud` 命令（包装脚本会自动设置
`PLAYWRIGHT_BROWSERS_PATH` 等环境变量），安装完成后可直接执行：

```bash
hwcloud --help
hwcloud login
hwcloud check
```

如果提示 `hwcloud: command not found`，见下方「常见问题」第 0 条。

### 2. 创建管理员账号

首次访问会要求设置管理员账号：
- 用户名：至少 3 位
- 密码：至少 6 位

### 3. 添加华为云账号

登录后点击「添加账号」：
- 输入华为云账号（手机号）
- 输入密码
- 完成设备信任验证

### 4. 配置定时任务（可选）

在「定时任务」页面：
- 点击「新增调度」
- 选择任务类型（每日/每周/每月）
- 设置执行时间和账号

## 🛠️ 服务管理

### 查看所有服务状态

```bash
systemctl status hwcloud-*
```

### 查看主服务状态

```bash
systemctl status hwcloud-console
```

### 重启主服务

```bash
sudo systemctl restart hwcloud-console
```

### 查看服务日志

```bash
# 实时查看日志
tail -f /opt/hwcloud-demo/logs/service.log

# 查看最近100行日志
tail -n 100 /opt/hwcloud-demo/logs/service.log

# 使用 journalctl 查看
journalctl -u hwcloud-console -f
```

### 停止/启动服务

```bash
# 停止所有服务
sudo systemctl stop hwcloud-console hwcloud-camoufox hwcloud-vnc hwcloud-xvfb

# 启动所有服务
sudo systemctl start hwcloud-xvfb hwcloud-vnc hwcloud-camoufox hwcloud-console
```

## 📂 重要目录说明

```
/opt/hwcloud-demo/
├── go/                     # Go 源代码
│   └── bin/
│       └── hwcloud         # 主程序二进制文件
├── accounts/               # 账号数据（包含 cookies）
├── state/                  # 程序状态数据
│   ├── panel_users.json   # 面板用户信息
│   └── scheduler_v2_config.json  # 定时任务配置
├── logs/                   # 日志目录
│   ├── service.log        # 主服务日志
│   ├── daily.log          # 日常任务日志
│   ├── weekly.log         # 周常任务日志
│   └── camoufox.log       # 浏览器服务日志
├── browsers/              # Playwright 浏览器
├── playwright-driver/     # Playwright 驱动
└── venv/                  # Python 虚拟环境
```

## 🔧 常见问题

### 0. 提示 `hwcloud: command not found`

**症状**: 安装完成后执行 `hwcloud login`，zsh/bash 提示找不到命令。

**原因**: `hwcloud` 二进制在 `/opt/hwcloud-demo/go/bin/hwcloud`，旧版安装脚本没有把它放进 PATH。

**解决方案**:

```bash
# 先确认文件存在
ls -l /opt/hwcloud-demo/go/bin/hwcloud

# 创建命令包装脚本（新版 install.sh 会自动做这一步）
sudo tee /usr/local/bin/hwcloud >/dev/null <<'EOF'
#!/usr/bin/env bash
export HWCLOUD_HOME=/opt/hwcloud-demo
export PLAYWRIGHT_BROWSERS_PATH=/opt/hwcloud-demo/browsers
export PLAYWRIGHT_NODEJS_PATH="$(command -v node)"
[ -z "${DISPLAY:-}" ] && [ -e /tmp/.X11-unix/X99 ] && export DISPLAY=:99
exec /opt/hwcloud-demo/go/bin/hwcloud "$@"
EOF
sudo chmod +x /usr/local/bin/hwcloud

# 刷新 shell 命令缓存；或者直接重开终端
hash -r

hwcloud --help
```

如果 `ls` 看不到文件，说明安装/编译没有成功，先看安装日志或执行：
`cd /opt/hwcloud-demo/go && sudo /usr/local/go/bin/go build -o bin/hwcloud ./cmd/hwcloud`

### 0.1 `hwcloud login` 报 `Executable doesn't exist at .../chromium-1228/...`

**原因**: 交互式 SSH 环境没有 systemd 服务里的 `PLAYWRIGHT_BROWSERS_PATH`，
Playwright 会去默认的 `/root/.cache/ms-playwright` 找浏览器，而安装时浏览器在
`/opt/hwcloud-demo/browsers`。

**解决**: 用新版安装脚本创建的 `/usr/local/bin/hwcloud` 包装命令（会自动带路径），
或者临时手动设置：

```bash
export PLAYWRIGHT_BROWSERS_PATH=/opt/hwcloud-demo/browsers
export PLAYWRIGHT_NODEJS_PATH="$(command -v node)"
export DISPLAY=:99
hwcloud login
```

确认浏览器存在：

```bash
ls -l /opt/hwcloud-demo/browsers/chromium-1228/chrome-linux64/chrome
```

如果不存在，按对应 revision 安装（走国内镜像）：

```bash
cd /opt/hwcloud-demo/go
sudo -E env \
  PLAYWRIGHT_BROWSERS_PATH=/opt/hwcloud-demo/browsers \
  PLAYWRIGHT_GO_NPM_REGISTRY=https://registry.npmmirror.com \
  NODE_MIRROR=https://mirrors.huaweicloud.com/nodejs \
  GOPROXY='https://goproxy.cn|https://mirrors.aliyun.com/goproxy/|direct' \
  /usr/local/go/bin/go run ./third_party/playwright-go/cmd/playwright install chromium
```

> 另外 `hwcloud login` 是**有头浏览器手动登录**，服务器上必须有 Xvfb 和 VNC：
> `sudo systemctl start hwcloud-xvfb`，然后用 VNC 连 `服务器IP:5901` 操作。
> 只想在终端登录可改用 `hwcloud login-pw --account 手机号 --password 密码`。

### 0.2 面板创建管理员/登录后仍然回到登录页

**原因**: 旧代码无条件把面板 Cookie 设成 `Secure`。一键安装后如果用
`http://服务器IP:8899` 访问，浏览器会拒绝保存 Secure Cookie，于是
「创建/登录成功」的响应看起来正常，但下一次请求又没有 Cookie，前端重新显示登录页。

**解决**:
- 用 HTTPS 访问面板（Nginx/Caddy 反向代理）；或
- 更新到当前代码后重新编译，Cookie 会自动按访问协议选择：
  HTTP 用 `SameSite=Lax`，HTTPS 用 `SameSite=None; Secure`。

```bash
cd /opt/hwcloud-demo
git pull
cd go
sudo /usr/local/go/bin/go build -trimpath -ldflags="-s -w" -o bin/hwcloud ./cmd/hwcloud
sudo systemctl restart hwcloud-console
```

### 0.3 面板登录报 `could not get user home directory: $HOME is not defined`

**原因**: systemd 服务默认不保证设置 `HOME`，而 playwright-go 初始化时要靠
`$HOME` 找驱动缓存目录。

**解决**: 给服务补上 `HOME` 和 `XDG_CACHE_HOME`：

```bash
sudo mkdir -p /etc/systemd/system/hwcloud-console.service.d
sudo tee /etc/systemd/system/hwcloud-console.service.d/home.conf >/dev/null <<'EOF'
[Service]
Environment=HOME=/root
Environment=XDG_CACHE_HOME=/root/.cache
EOF

sudo systemctl daemon-reload
sudo systemctl restart hwcloud-console
```

新版安装脚本生成的 unit 已自带这两项，重新安装或重新生成服务即可。
当前代码还在 `internal/browser` 初始化时做了兜底：即使服务环境漏了 `HOME`，
也会自动使用 `HWCLOUD_HOME` 或 `/root`，需要重新编译后生效。

如果加了 drop-in 仍然报错，先确认真正运行面板的是哪个服务/进程：

```bash
systemctl list-units 'hwcloud*' --all
ps -ef | grep 'hwcloud serve' | grep -v grep
sudo systemctl show hwcloud-console -p Environment
```

如果面板不是由 `hwcloud-console` 启动的，把同样的 `home.conf` 加到实际 unit 对应的
`/etc/systemd/system/<实际服务名>.service.d/home.conf`，再 `daemon-reload` 并重启。

### 0.4 点击浏览器登录提示 `noVNC 未运行` / `hwcloud-novnc.service not found`

**原因**: 旧版一键安装脚本没有创建 noVNC/websockify 服务，但面板的浏览器登录依赖
`127.0.0.1:6080` 的网页版 VNC。

**解决**: 手动补一个 noVNC 服务：

```bash
# 1. 安装 websockify（venv 里）
sudo /opt/hwcloud-demo/venv/bin/pip install websockify \
  -i https://pypi.tuna.tsinghua.edu.cn/simple

# 2. 复制 noVNC 页面（仓库自带 deploy/novnc）
sudo rm -rf /opt/hwcloud-demo/noVNC-1.5.0
sudo cp -a /opt/hwcloud-demo/deploy/novnc /opt/hwcloud-demo/noVNC-1.5.0

# 3. 创建 systemd 服务
sudo tee /etc/systemd/system/hwcloud-novnc.service >/dev/null <<'EOF'
[Unit]
Description=noVNC websockify for hwcloud
After=hwcloud-vnc.service
Requires=hwcloud-vnc.service

[Service]
Type=simple
Environment=HOME=/root
Environment=XDG_CACHE_HOME=/root/.cache
ExecStart=/opt/hwcloud-demo/venv/bin/python -m websockify --web /opt/hwcloud-demo/noVNC-1.5.0 6080 127.0.0.1:5901
Restart=always
RestartSec=10

[Install]
WantedBy=multi-user.target
EOF

sudo systemctl daemon-reload
sudo systemctl enable --now hwcloud-novnc
sudo systemctl status hwcloud-novnc --no-pager
```

验证端口：

```bash
ss -lntp | grep 6080
```

然后刷新面板，再点「浏览器中登录」。

### 0.5 重新安装/编译报 `build output ... already exists and is not an object file`

**原因**: 旧安装脚本直接把 `go build -o` 指向正在运行的
`/opt/hwcloud-demo/go/bin/hwcloud`。目标文件正在被服务占用，或者该路径是异常目录时，
Go 会拒绝覆盖，安装脚本随后退出，8899 就不可访问了。

**解决**: 停止服务，先确认路径类型，再编译到临时文件后原子替换：

```bash
sudo systemctl stop hwcloud-console

ls -ld /opt/hwcloud-demo/go/bin /opt/hwcloud-demo/go/bin/hwcloud
# 如果 /opt/hwcloud-demo/go/bin/hwcloud 是目录，先删除：
# sudo rm -rf /opt/hwcloud-demo/go/bin/hwcloud

sudo mkdir -p /opt/hwcloud-demo/go/bin
cd /opt/hwcloud-demo/go

sudo env \
  GOPROXY='https://goproxy.cn|https://mirrors.aliyun.com/goproxy/|direct' \
  GOTOOLCHAIN=local \
  /usr/local/go/bin/go build -trimpath -ldflags="-s -w" \
  -o /tmp/hwcloud.new ./cmd/hwcloud

sudo chmod +x /tmp/hwcloud.new
sudo mv -f /tmp/hwcloud.new /opt/hwcloud-demo/go/bin/hwcloud

sudo systemctl start hwcloud-console
sudo systemctl status hwcloud-console --no-pager
```

新版安装脚本已改成「先编译到临时文件，再 mv 替换」，不会再踩这个问题。

### 1. 安装失败：内存不足

**症状**: 编译或安装浏览器时失败

**解决方案**:
```bash
# 创建 swap 空间（如果内存小于 2GB）
sudo fallocate -l 2G /swapfile
sudo chmod 600 /swapfile
sudo mkswap /swapfile
sudo swapon /swapfile
echo '/swapfile none swap sw 0 0' | sudo tee -a /etc/fstab
```

### 2. 端口被占用

**症状**: 服务启动失败，提示端口 8899 被占用

**解决方案**:
```bash
# 查看占用端口的进程
sudo lsof -i :8899

# 修改服务端口（编辑服务文件）
sudo systemctl edit hwcloud-console --full
# 修改 --addr 参数为其他端口，如 :9000
```

### 3. 浏览器启动失败

**症状**: 日志显示浏览器无法启动

**解决方案**:
```bash
# 检查 Xvfb 服务
sudo systemctl status hwcloud-xvfb

# 重新安装浏览器依赖
source /opt/hwcloud-demo/venv/bin/activate
playwright install-deps chromium
```

### 4. VNC 无法连接

**症状**: VNC 客户端无法连接到服务器

**解决方案**:
```bash
# 检查 VNC 服务状态
sudo systemctl status hwcloud-vnc

# 检查防火墙
sudo ufw status  # Ubuntu/Debian
sudo firewall-cmd --list-ports  # CentOS/Rocky

# 开放 VNC 端口
sudo ufw allow 5901/tcp
# 或
sudo firewall-cmd --permanent --add-port=5901/tcp
sudo firewall-cmd --reload
```

### 5. 验证码无法自动通过

**症状**: 登录时卡在滑块验证码

**解决方案**:
1. 使用 VNC 查看器连接到 `服务器IP:5901`
2. 密码: `hwcloud`
3. 在 VNC 窗口中手动完成滑块验证
4. 或者在 Web 控制台点击「手动登录」按钮

## 🔄 更新程序

### 自动更新（推荐）

```bash
cd /opt/hwcloud-demo
git pull origin main
cd go
/usr/local/go/bin/go build -trimpath -ldflags="-s -w" -o /opt/hwcloud-demo/go/bin/hwcloud ./cmd/hwcloud
sudo systemctl restart hwcloud-console
```

### 使用更新脚本

如果项目提供了更新脚本：

```bash
cd /opt/hwcloud-demo
bash update.sh
```

## 🗑️ 卸载

### 完全卸载

```bash
# 停止并禁用所有服务
sudo systemctl stop hwcloud-console hwcloud-camoufox hwcloud-vnc hwcloud-xvfb
sudo systemctl disable hwcloud-console hwcloud-camoufox hwcloud-vnc hwcloud-xvfb

# 删除服务文件
sudo rm /etc/systemd/system/hwcloud-*.service
sudo systemctl daemon-reload

# 删除程序目录（会删除所有数据！）
sudo rm -rf /opt/hwcloud-demo

# 可选：删除 Go 和 Node.js（如果不需要）
# sudo rm -rf /usr/local/go
# sudo apt remove nodejs  # Ubuntu/Debian
# sudo yum remove nodejs  # CentOS/Rocky
```

### 保留数据的卸载

如果希望保留账号数据和配置：

```bash
# 备份数据
sudo cp -r /opt/hwcloud-demo/accounts /backup/
sudo cp -r /opt/hwcloud-demo/state /backup/

# 然后执行完全卸载

# 重新安装后恢复数据
sudo cp -r /backup/accounts /opt/hwcloud-demo/
sudo cp -r /backup/state /opt/hwcloud-demo/
sudo systemctl restart hwcloud-console
```

## 🔒 安全建议

### VNC 访问控制

- 网页版 VNC 走面板反向代理 `/vnc/`，复用面板管理员登录态；没登录面板打不开。
- 原生 x11vnc 只监听 `127.0.0.1:5901`，不要在云安全组/防火墙里对公网开放 5901。
- 安装脚本会生成随机 VNC 密码，明文存在
  `/opt/hwcloud-demo/state/vnc_password.txt`（权限 600），面板 `/api/vnc` 读取后
  自动填入 noVNC，不需要手动输入。
- 如果坚持用原生 VNC 客户端，走 SSH 隧道：
  `ssh -L 5901:127.0.0.1:5901 root@服务器IP`。

### 1. 修改默认端口

```bash
sudo systemctl edit hwcloud-console --full
# 修改 --addr :8899 为 --addr :端口号
sudo systemctl restart hwcloud-console
```

### 2. 配置防火墙

```bash
# 仅允许特定 IP 访问（Ubuntu/Debian）
sudo ufw allow from 你的IP地址 to any port 8899

# 或使用 iptables
sudo iptables -A INPUT -p tcp -s 你的IP地址 --dport 8899 -j ACCEPT
sudo iptables -A INPUT -p tcp --dport 8899 -j DROP
```

### 3. 使用反向代理

推荐使用 Nginx 或 Caddy 作为反向代理，启用 HTTPS：

```nginx
# /etc/nginx/sites-available/hwcloud
server {
    listen 443 ssl http2;
    server_name your-domain.com;

    ssl_certificate /path/to/cert.pem;
    ssl_certificate_key /path/to/key.pem;

    location / {
        proxy_pass http://127.0.0.1:8899;
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
    }
}
```

### 4. 定期备份

```bash
# 创建备份脚本
cat > /root/backup-hwcloud.sh << 'EOF'
#!/bin/bash
DATE=$(date +%Y%m%d_%H%M%S)
tar -czf /backup/hwcloud-$DATE.tar.gz \
    /opt/hwcloud-demo/accounts \
    /opt/hwcloud-demo/state
# 保留最近7天的备份
find /backup -name "hwcloud-*.tar.gz" -mtime +7 -delete
EOF

chmod +x /root/backup-hwcloud.sh

# 添加到 crontab（每天凌晨2点备份）
echo "0 2 * * * /root/backup-hwcloud.sh" | crontab -
```

## 📞 获取帮助

- **GitHub Issues**: https://github.com/wfion/hwcloud-automation/issues
- **文档**: https://github.com/wfion/hwcloud-automation
- **更新日志**: 查看 `UI-UPDATE.md`

## 📄 许可证

本项目遵循项目仓库中的开源许可证。

---

**祝使用愉快！如有问题欢迎提交 Issue。**

# 华为云成长中心自动化工具

华为云开发者成长中心的自动化任务工具，支持自动完成每日、每周任务，包括签到、浏览案例、Star仓库、提Issue等。

## 🚀 快速开始

### 一键安装（推荐）

在 Ubuntu/Debian/CentOS/Rocky Linux 服务器上执行：

```bash
curl -fsSL https://raw.githubusercontent.com/wfion/hwcloud-automation/main/install.sh | sudo bash
```

或使用 wget：

```bash
wget -qO- https://raw.githubusercontent.com/wfion/hwcloud-automation/main/install.sh | sudo bash
```

> 如果 `raw.githubusercontent.com` 打不开（大陆常见），把地址前面加上
> `https://gh-proxy.com/`，例如：
> `curl -fsSL https://gh-proxy.com/https://raw.githubusercontent.com/wfion/hwcloud-automation/main/install.sh | sudo bash`

**安装脚本会自动完成以下操作：**
- ✅ 安装所有依赖（Go、Node.js、Python、Playwright、Chromium）
- ✅ 默认使用大陆镜像下载依赖（Go / Go modules / Node / npm / Playwright / pip）
- ✅ 克隆项目代码并编译
- ✅ 创建 `hwcloud` 命令（自动带上 Playwright 浏览器路径）
- ✅ 配置 systemd 服务（开机自启）
- ✅ 启动 Web 控制台（默认端口 8899）
- ✅ 配置 VNC 服务（用于手动处理验证码）

> 大陆网络说明：脚本会装 Go 1.23.1（与 `go/go.mod` 一致），并固定 `GOTOOLCHAIN=local`，
> 不会再因为版本不一致去 `proxy.golang.org` 下载第二个 Go。镜像对照见
> [docs/大陆网络镜像.md](./docs/大陆网络镜像.md)。

安装完成后访问 `http://你的服务器IP:8899` 即可使用。安装脚本会创建 `/usr/local/bin/hwcloud`
命令（内部会设置好 `PLAYWRIGHT_BROWSERS_PATH`），命令行可直接执行 `hwcloud --help`、`hwcloud login` 等命令。

📖 **详细安装指南**：查看 [INSTALL.md](./INSTALL.md)

## 功能特性

### 自动化任务
- ✅ **每日任务**：自动签到、体验AI DevSpace、浏览鸿蒙案例、Star代码仓
- ✅ **每周任务**：云实验、提Issue、Star仓库、开发者活动、赛事报名
- ✅ **每月任务**：作品展览馆发布
- ✅ **新增**：AI云原生实践中心任务支持

### 核心优化
- 🚀 **智能Star管理**：本地记录已Star仓库，避免重复检查
- 🔄 **自动登录**：会话过期时自动使用账密重新登录
- 📊 **Web管理面板**：可视化管理多账号，实时查看任务进度
- 🎯 **多账号支持**：支持管理多个华为云账号

## 项目结构

```
.
├── go/                  # Go语言主项目
│   ├── cmd/hwcloud/    # 主程序入口
│   ├── internal/       # 内部包
│   │   ├── task/      # 任务实现（包括新增的AI云原生任务）
│   │   ├── huawei/    # 华为云API封装
│   │   ├── browser/   # 浏览器自动化
│   │   └── web/       # Web管理面板
│   └── go.mod
├── deploy/             # 部署相关
│   ├── *.service      # systemd服务文件
│   ├── *.sh           # 自动化脚本
│   └── Dockerfile     # Docker配置
├── install.sh          # 🆕 一键安装脚本
├── update.sh           # 🆕 更新脚本
├── uninstall.sh        # 🆕 卸载脚本
├── INSTALL.md          # 🆕 详细安装指南
└── tools/              # 辅助工具脚本
```

## 技术栈

- **语言**：Go 1.23.1+（与 `go/go.mod` 保持一致）
- **浏览器自动化**：Playwright + Camoufox
- **Web框架**：自建HTTP服务器
- **部署**：systemd / Docker
- **虚拟显示**：Xvfb + VNC

## 最近更新

### 2026-01-XX - v2.0.0 重大更新 🎉

#### 全新 UI 设计
- ✨ 现代化深色主题设计系统
- 🎨 侧边栏导航布局
- 💎 精美的账号卡片和状态指示
- 📊 优化的调度任务界面
- 🎯 响应式设计，支持移动端

#### 一键部署
- 🚀 全自动安装脚本（install.sh）
- 🔄 智能更新脚本（update.sh）
- 🗑️ 安全卸载脚本（uninstall.sh）
- 📖 完整的部署文档（INSTALL.md）

#### 技术改进
- 🔧 优化浏览器指纹伪装
- 🛡️ 增强会话保活机制
- 📝 完善日志输出
- ⚡ 提升整体性能

### 2026-12-03

#### 新增功能
- ✨ 实现AI云原生实践中心任务自动化
  - 体验AI云原生实践案例（每日+30积分）
  - 给AI云原生开发实践中心提Issue（每周+60积分）

### 优化改进
- 🎯 鸿蒙Star任务智能优化
  - 新增本地已Star仓库记录机制
  - 自动过滤已Star仓库，避免重复检查
  - 核验成功后自动保存到记录
  - 30天自动重置或超过100个仓库时重置
  - 显著减少任务执行时间

### 技术改进
- 🔧 优化Star按钮检测逻辑
- 📝 完善日志输出，便于诊断问题
- 🚀 提升任务执行效率

## 使用说明

### 命令行使用

```bash
# 查看帮助
hwcloud --help

# 登录华为云账号
hwcloud login

# 查看任务状态
hwcloud check

# 执行每日任务
hwcloud daily

# 执行每周任务
hwcloud weekly

# 自动保活（会话过期时自动登录）
hwcloud keepalive --auto-login
```

### Web管理面板

```bash
# 启动Web服务（默认端口8899）
hwcloud serve --addr :8899
```

然后访问 `http://localhost:8899` 使用可视化管理界面。

## 部署

### 一键安装（推荐）

使用自动化安装脚本，5-15分钟完成所有配置：

```bash
curl -fsSL https://raw.githubusercontent.com/wfion/hwcloud-automation/main/install.sh | sudo bash
```

详细安装指南请查看 [INSTALL.md](./INSTALL.md)

### 服务管理

安装完成后，所有服务已配置为开机自启。常用管理命令：

```bash
# 查看服务状态
systemctl status hwcloud-console

# 重启服务
sudo systemctl restart hwcloud-console

# 查看实时日志
tail -f /opt/hwcloud-demo/logs/service.log

# 停止服务
sudo systemctl stop hwcloud-console
```

### 更新程序

使用更新脚本更新到最新版本：

```bash
cd /opt/hwcloud-demo
sudo bash update.sh
```

更新脚本会自动：
- 拉取最新代码
- 备份当前版本
- 重新编译
- 重启服务
- 可选更新 Python 依赖

### 卸载

使用卸载脚本完全移除：

```bash
cd /opt/hwcloud-demo
sudo bash uninstall.sh
```

卸载脚本支持：
- 可选数据备份
- 停止并删除所有服务
- 清理程序文件
- 可选删除依赖软件

### 手动部署

如果需要手动部署或自定义安装，详见 [INSTALL.md](./INSTALL.md) 的"手动部署"部分。

## 注意事项

⚠️ **重要提示**
- 请勿在公开仓库中提交账号密码等敏感信息
- 建议使用环境变量或配置文件管理敏感数据
- 本工具仅供学习交流使用

## 开发

### 编译

```bash
cd go
go build -o hwcloud ./cmd/hwcloud
```

### 交叉编译（Linux）

```bash
CGO_ENABLED=0 GOOS=linux GOARCH=amd64 go build -trimpath -ldflags="-s -w" -o hwcloud ./cmd/hwcloud
```

## 许可证

本项目仅供学习交流使用。

## 更新日志

### 2026-01-XX - v2.0.0
- 🎨 全新 UI 设计：深色主题 + 侧边栏导航
- 🚀 一键安装脚本：5-15分钟完成所有配置
- 🔄 智能更新脚本：自动备份 + 回滚机制
- 🗑️ 安全卸载脚本：可选数据备份
- 📖 完整部署文档：涵盖安装、更新、故障排除
- ⚡ 性能优化：更快的任务执行

### 2026-12-03
- 新增AI云原生实践中心任务支持
- 优化鸿蒙Star任务，实现本地记录机制
- 改进自动登录逻辑
- 完善日志输出

---

**Made with ❤️ for Huawei Cloud Developers**

# ProxySetter

一键安装 v2rayA，并提供 `proxyon`/`proxyoff` 命令以快速切换代理（支持用户级与系统级环境、git、apt、docker）。

## 快速开始

```bash
# 安装（需要 root）
sudo chmod +x ./install.sh && sudo ./install.sh

# 启动 v2rayA 并提示 Web UI（默认 2017）
sudo proxystart start

# 一键开启 127.0.0.1:7890 代理（用户级）
proxystart on

# 系统级一键代理
sudo proxystart on --system

# 也可直接使用 proxyon/proxyoff（从配置或参数读取）
proxyon
sudo proxyon --system
proxyoff
sudo proxyoff --system
```

## 使用国内镜像加速（可选）
运行安装脚本时可指定镜像源（会备份 `/etc/apt/sources.list` 为 `/etc/apt/sources.list.backup.proxysetter`）：

```bash
sudo ./install.sh --mirror tsinghua
# 或
sudo ./install.sh --mirror tencent
```

## 中国大陆环境加速核心安装（避免 v2ray/xray 大包慢速）
`apt.v2raya.org` 上的核心包（约 18MB）在部分网络环境下下载较慢。可以改为使用上游官方脚本安装核心，并开启国内加速，同时只通过 APT 安装体积较小的 v2rayA 本体：

```bash
sudo ./install.sh --core-source script --cn
# 指定核心为 xray（默认 v2ray）
sudo ./install.sh --core-source script --cn --xray
```

说明：
- `--core-source script`：核心(v2ray/xray)通过官方安装脚本安装，APT 仅安装 `v2raya`。
- `--cn`：为官方脚本的下载启用国内加速链接。
- 安装后会禁用 `v2ray.service`/`xray.service`，由 `v2raya` 统一管理核心进程。

## 支持内容
- 安装 v2rayA 与 v2ray（可通过安装参数切换为 xray）
- 安装 `proxyon`、`proxyoff`、`proxystart` 到 /usr/local/bin
- 配置环境变量 http_proxy、https_proxy、all_proxy、NO_PROXY（含大小写）
- 配置 git 代理/取消代理（全局或系统级）
- 配置 apt 代理（/etc/apt/apt.conf.d/99proxy）
- 配置 Docker 引擎代理（/etc/systemd/system/docker.service.d/http-proxy.conf）
- 支持用户级与系统级（--system）两种模式

## 配置来源（优先级从低到高）
1. /etc/proxysetter/config.env （系统默认配置）
2. ~/.proxysetter （用户私有配置）
3. 环境变量（PROXY_HOST/PORT/SCHEME/NO_PROXY）
4. 命令行参数（--host/--port/--scheme/--no-proxy）

变量：
- PROXY_HOST  例如 127.0.0.1
- PROXY_PORT  例如 7890
- PROXY_SCHEME  http 或 socks5（默认 http）
- NO_PROXY     默认 "localhost,127.0.0.1,::1,*.local,10.0.0.0/8,172.16.0.0/12,192.168.0.0/16"

## v2rayA 安装与服务
本仓库遵循官方文档流程：
- 添加密钥与软件源：`https://apt.v2raya.org/`
- 安装 `v2raya` 以及核心（默认 `v2ray`，可选 `xray`）
- 启动并设为开机自启：
  - `sudo systemctl start v2raya.service`
  - `sudo systemctl enable v2raya.service`
- 使用 nftables 时，可通过 `V2RAYA_NFTABLES_SUPPORT=1` 影响 v2rayA 行为

## 注意
- 修改 apt/docker 或系统环境后，对应服务会 reload/restart；新 shell 才会读取新环境。
- 系统级开关需以 root 执行：`sudo proxyon --system` / `sudo proxyoff --system`。
- 若仅需当前会话生效，可手动 `export`，但脚本提供的是持久化配置。

## 卸载
- 删除 /usr/local/bin/proxyon 与 /usr/local/bin/proxyoff
- 删除 apt 与 docker 的代理配置文件并重载
- 可选：移除 /etc/proxysetter 与 ~/.proxysetter
```

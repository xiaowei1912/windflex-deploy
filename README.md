# windflex-deploy

Windflex 自动化测试系统 - 一键部署脚本仓库

## 快速部署

```bash
git clone https://github.com/xiaowei1912/windflex-deploy.git
cd windflex-deploy

# 一键部署（自动检测环境、配置权限、拉取系统代码、启动服务）
sudo ./scripts/deploy.sh

# 验证部署
./tests/verify-deployment.sh
```

## 脚本说明

| 脚本 | 说明 |
|------|------|
| `scripts/check-prerequisites.sh` | 检查 Docker/Git/ADB 等依赖 |
| `scripts/setup-usb-permissions.sh` | 配置 USB/串口设备 udev 规则 |
| `scripts/deploy.sh` | 一键部署主脚本 |
| `tests/verify-deployment.sh` | 验证服务健康状态 |

## 功能
- 服务器环境检测和配置
- Docker 和依赖安装
- 电源驱动安装（如需要）
- 一键部署脚本

## 快速开始

```bash
sudo ./scripts/deploy.sh
```

更多信息请参考完整文档。


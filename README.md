# NomadHub 东南亚服务器部署方案

NomadHub + NEWAPI + VPN 一键部署，基于 Contabo Singapore 4C8G 服务器。

## 服务架构

| 服务 | 端口 | 说明 |
|------|------|------|
| Nginx | 80/443 | Web统一入口，SSL终止 |
| NomadHub API | 8000 | FastAPI后端（内部） |
| PostgreSQL | 5432 | NomadHub数据库（内部） |
| NEWAPI | 3000 | API转发服务（内部） |
| MySQL | 3306 | NEWAPI数据库（内部） |
| Redis | 6379 | 共享缓存 db0=NomadHub db1=NEWAPI（内部） |
| 3x-ui面板 | 2053 | VPN管理面板（Nginx反代） |
| VLESS+Reality | 44301 | VPN对外端口 |

## 域名规划

- `nomad001.com` — 展示网站
- `www.nomad001.com` — 跳转到主站
- `api.nomad001.com` — 后端API
- `admin.nomad001.com` — 商家后台
- `newapi.nomad001.com` — NEWAPI（可自定义）
- `xui.nomad001.com` — VPN管理面板（可自定义）

## 快速部署

### 1. 准备服务器

购买 Contabo Singapore 4C8G（约40-50元/月），系统选 Ubuntu 22.04。

### 2. 上传部署包

```bash
# 方式A: git clone
git clone https://github.com/nomadhubcn/nomad001-deploy.git
cd nomad001-deploy

# 方式B: scp上传
scp -r ./ root@你的服务器IP:/opt/nomhub/
```

### 3. 配置环境变量

```bash
cp .env.example .env
vim .env  # 修改密码和密钥
```

### 4. 一键部署

```bash
sudo bash deploy.sh
```

脚本会交互式询问：
- 是否部署 NEWAPI？→ 输入域名
- 是否部署 VPN？→ 输入面板域名
- DNS是否就绪？→ 确认后自动申请SSL

### 5. DNS解析

在域名管理后台添加A记录：

| 主机记录 | 记录值 |
|----------|--------|
| @ | 服务器IP |
| www | 服务器IP |
| api | 服务器IP |
| admin | 服务器IP |
| newapi | 服务器IP |
| xui | 服务器IP |

### 6. VPN配置

详见 [VPN配置指南.md](./VPN配置指南.md)

## 文件说明

```
├── .env.example          # 环境变量模板（复制为.env后修改）
├── docker-compose.yml    # Docker编排（NomadHub+NEWAPI+VPN）
├── deploy.sh             # 一键部署脚本
├── ops.sh                # 运维脚本
├── README.md             # 本文件
├── VPN配置指南.md         # VPN首次配置+客户端设置
└── nginx/
    ├── nomad001.com.conf # NomadHub Web站Nginx配置
    ├── newapi.conf       # NEWAPI Nginx配置
    └── xui.conf          # VPN面板Nginx配置
```

## 运维命令

```bash
bash ops.sh status         # 查看状态
bash ops.sh logs           # 查看日志
bash ops.sh restart        # 重启服务
bash ops.sh db-backup      # 备份数据库
bash ops.sh update-newapi  # 更新NEWAPI
bash ops.sh disk           # 查看磁盘
```

## 服务器配置

- **推荐**: Contabo Cloud VPS S (4C8G)
- **区域**: Singapore
- **系统**: Ubuntu 22.04
- **流量**: 不限
- **带宽**: 200Mbps
- **价格**: 约€4.50/月（新加坡区域有附加费，实际约€6-8/月）

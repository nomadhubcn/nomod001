#!/bin/bash
# ============================================================
# NomadHub + NEWAPI + VPN 东南亚服务器一键部署脚本
# 服务器: Contabo Singapore 4C8G
# 域名: nomad001.com + NEWAPI域名 + VPN
# 使用方法: sudo bash deploy.sh
# ============================================================

set -e

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

echo -e "${BLUE}"
echo "╔═══════════════════════════════════════════════════╗"
echo "║  NomadHub + NEWAPI + VPN 东南亚服务器一键部署    ║"
echo "║  服务器: Contabo Singapore 4C8G                   ║"
echo "║  域名: nomad001.com                               ║"
echo "╚═══════════════════════════════════════════════════╝"
echo -e "${NC}"

if [ "$EUID" -ne 0 ]; then
    echo -e "${RED}请使用 sudo 运行此脚本${NC}"
    exit 1
fi

# ===== 配置变量 =====
DEPLOY_DIR="/opt/nomhub"
DOMAIN="nomad001.com"
WEB_DIR="$DEPLOY_DIR/web"
ADMIN_DIR="$DEPLOY_DIR/admin"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"

# ===== 交互选项 =====
echo -e "${YELLOW}是否同时部署 NEWAPI？(y/n)${NC}"
read -p "> " DEPLOY_NEWAPI

if [ "$DEPLOY_NEWAPI" = "y" ]; then
    echo -e "${YELLOW}请输入NEWAPI域名（如 newapi.nomad001.com 或其他）:${NC}"
    read -p "> " NEWAPI_DOMAIN
    if [ -z "$NEWAPI_DOMAIN" ]; then
        NEWAPI_DOMAIN="newapi.nomad001.com"
        echo -e "${BLUE}使用默认: $NEWAPI_DOMAIN${NC}"
    fi
fi

echo -e "${YELLOW}是否部署 VPN（3x-ui + Xray）？(y/n)${NC}"
read -p "> " DEPLOY_VPN

if [ "$DEPLOY_VPN" = "y" ]; then
    echo -e "${YELLOW}请输入VPN管理面板域名（如 xui.nomad001.com）:${NC}"
    read -p "> " VPN_DOMAIN
    if [ -z "$VPN_DOMAIN" ]; then
        VPN_DOMAIN="xui.nomad001.com"
        echo -e "${BLUE}使用默认: $VPN_DOMAIN${NC}"
    fi
fi

# ===== [1/10] 系统依赖 =====
echo -e "${YELLOW}[1/10] 安装系统依赖...${NC}"
apt update && apt upgrade -y
apt install -y curl wget git unzip nginx certbot python3-certbot-nginx apt-transport-https ca-certificates

# ===== [2/10] Docker =====
echo -e "${YELLOW}[2/10] 安装 Docker...${NC}"
if ! command -v docker &> /dev/null; then
    curl -fsSL https://get.docker.com | sh
    usermod -aG docker $SUDO_USER
    systemctl enable docker
    systemctl start docker
    echo -e "${GREEN}Docker 安装完成${NC}"
else
    echo -e "${GREEN}Docker 已安装，跳过${NC}"
fi

if ! docker compose version &> /dev/null; then
    apt install -y docker-compose-plugin 2>/dev/null || {
        mkdir -p /usr/local/lib/docker/cli-plugins
        curl -SL "https://github.com/docker/compose/releases/latest/download/docker-compose-linux-x86_64" \
            -o /usr/local/lib/docker/cli-plugins/docker-compose
        chmod +x /usr/local/lib/docker/cli-plugins/docker-compose
    }
    echo -e "${GREEN}Docker Compose 安装完成${NC}"
else
    echo -e "${GREEN}Docker Compose 已安装，跳过${NC}"
fi

# ===== [3/10] Swap =====
echo -e "${YELLOW}[3/10] 检查 Swap...${NC}"
SWAP_SIZE=$(swapon --show=SIZE --noheadings 2>/dev/null | awk '{sum+=$1} END {print sum}')
if [ -z "$SWAP_SIZE" ] || [ "$SWAP_SIZE" -lt 2000000000 ]; then
    echo -e "${BLUE}创建 2G swap 文件...${NC}"
    fallocate -l 2G /swapfile
    chmod 600 /swapfile
    mkswap /swapfile
    swapon /swapfile
    echo '/swapfile none swap sw 0 0' >> /etc/fstab
    sysctl vm.swappiness=10
    echo 'vm.swappiness=10' >> /etc/sysctl.conf
    echo -e "${GREEN}Swap 创建完成${NC}"
else
    echo -e "${GREEN}Swap 已存在（$(free -h | awk '/Swap/{print $2}'）），跳过${NC}"
fi

# ===== [4/10] 防火墙放行 =====
echo -e "${YELLOW}[4/10] 配置防火墙...${NC}"
if command -v ufw &> /dev/null; then
    ufw allow 22/tcp      # SSH
    ufw allow 80/tcp      # HTTP
    ufw allow 443/tcp     # HTTPS
    if [ "$DEPLOY_VPN" = "y" ]; then
        ufw allow 44301/tcp  # VLESS+Reality
    fi
    ufw --force enable
    echo -e "${GREEN}防火墙规则已配置${NC}"
elif command -v iptables &> /dev/null; then
    iptables -A INPUT -p tcp --dport 22 -j ACCEPT
    iptables -A INPUT -p tcp --dport 80 -j ACCEPT
    iptables -A INPUT -p tcp --dport 443 -j ACCEPT
    if [ "$DEPLOY_VPN" = "y" ]; then
        iptables -A INPUT -p tcp --dport 44301 -j ACCEPT
    fi
    echo -e "${GREEN}iptables 规则已配置${NC}"
else
    echo -e "${YELLOW}未检测到防火墙，请手动放行端口${NC}"
    echo "  必须放行: 22, 80, 443"
    if [ "$DEPLOY_VPN" = "y" ]; then
        echo "  VPN额外: 44301"
    fi
fi

# ===== [5/10] 创建目录 =====
echo -e "${YELLOW}[5/10] 创建部署目录...${NC}"
mkdir -p $DEPLOY_DIR
mkdir -p $WEB_DIR
mkdir -p $ADMIN_DIR
mkdir -p $DEPLOY_DIR/uploads
mkdir -p $DEPLOY_DIR/logs
mkdir -p $DEPLOY_DIR/app/server

# ===== [6/10] 复制项目文件 =====
echo -e "${YELLOW}[6/10] 复制项目文件...${NC}"

# 展示网站
if [ -d "$SCRIPT_DIR/../05_展示网站" ]; then
    cp -r $SCRIPT_DIR/../05_展示网站/* $WEB_DIR/
    echo -e "${GREEN}  ✓ 展示网站已复制${NC}"
elif [ -d "$SCRIPT_DIR/web" ]; then
    cp -r $SCRIPT_DIR/web/* $WEB_DIR/
    echo -e "${GREEN}  ✓ 展示网站已复制${NC}"
else
    echo -e "${RED}  ✗ 找不到展示网站文件，请手动复制到 $WEB_DIR${NC}"
fi

# 商家后台
if [ -d "$SCRIPT_DIR/../05_商家后台" ]; then
    cp -r $SCRIPT_DIR/../05_商家后台/* $ADMIN_DIR/
    echo -e "${GREEN}  ✓ 商家后台已复制${NC}"
elif [ -d "$SCRIPT_DIR/admin" ]; then
    cp -r $SCRIPT_DIR/admin/* $ADMIN_DIR/
    echo -e "${GREEN}  ✓ 商家后台已复制${NC}"
else
    echo -e "${RED}  ✗ 找不到商家后台文件，请手动复制到 $ADMIN_DIR${NC}"
fi

# API代码
if [ -d "$SCRIPT_DIR/../04_APP代码/server" ]; then
    cp -r $SCRIPT_DIR/../04_APP代码/server/* $DEPLOY_DIR/app/server/
    echo -e "${GREEN}  ✓ API代码已复制${NC}"
elif [ -d "$SCRIPT_DIR/app/server" ]; then
    cp -r $SCRIPT_DIR/app/server/* $DEPLOY_DIR/app/server/
    echo -e "${GREEN}  ✓ API代码已复制${NC}"
else
    echo -e "${RED}  ✗ 找不到API代码，请手动复制到 $DEPLOY_DIR/app/server${NC}"
fi

# .env 和 docker-compose
cp $SCRIPT_DIR/.env $DEPLOY_DIR/.env
cp $SCRIPT_DIR/docker-compose.yml $DEPLOY_DIR/docker-compose.yml

# ===== [7/10] 配置环境变量 =====
echo -e "${YELLOW}[7/10] 配置环境变量...${NC}"

SECRET_KEY=$(python3 -c "import secrets; print(secrets.token_urlsafe(64))")
sed -i "s|REPLACE_ME_WITH_RANDOM_64CHAR_STRING|$SECRET_KEY|" $DEPLOY_DIR/.env

NEWAPI_SECRET=$(python3 -c "import secrets; print(secrets.token_urlsafe(64))")
sed -i "s|REPLACE_ME_NEWAPI_SESSION|$NEWAPI_SECRET|" $DEPLOY_DIR/.env

echo -e "${GREEN}  ✓ 密钥已自动生成${NC}"

# ===== [8/10] 启动 Docker 服务 =====
echo -e "${YELLOW}[8/10] 启动 Docker 服务...${NC}"
cd $DEPLOY_DIR

if [ "$DEPLOY_VPN" != "y" ] && [ "$DEPLOY_NEWAPI" != "y" ]; then
    echo -e "${BLUE}仅启动 NomadHub 服务...${NC}"
    docker compose up -d nomhub-api nomhub-db redis
elif [ "$DEPLOY_VPN" != "y" ]; then
    echo -e "${BLUE}启动 NomadHub + NEWAPI...${NC}"
    docker compose up -d nomhub-api nomhub-db new-api newapi-db redis
elif [ "$DEPLOY_NEWAPI" != "y" ]; then
    echo -e "${BLUE}启动 NomadHub + VPN...${NC}"
    docker compose up -d nomhub-api nomhub-db redis xui
else
    echo -e "${BLUE}启动全部服务（NomadHub + NEWAPI + VPN）...${NC}"
    docker compose up -d
fi

# 等待数据库就绪
echo -e "${BLUE}  等待数据库启动...${NC}"
for i in {1..30}; do
    if docker exec nomhub-db pg_isready -U nomhub &> /dev/null; then
        echo -e "${GREEN}  ✓ PostgreSQL 已就绪${NC}"
        break
    fi
    sleep 2
    echo -n "."
done

if [ "$DEPLOY_NEWAPI" = "y" ]; then
    echo ""
    echo -e "${BLUE}  等待 MySQL 启动...${NC}"
    for i in {1..30}; do
        if docker exec newapi-db mysqladmin ping -h localhost --silent &> /dev/null; then
            echo -e "${GREEN}  ✓ MySQL 已就绪${NC}"
            break
        fi
        sleep 2
        echo -n "."
    done
fi

if [ "$DEPLOY_VPN" = "y" ]; then
    echo ""
    echo -e "${BLUE}  等待 3x-ui 启动...${NC}"
    for i in {1..20}; do
        if curl -s -o /dev/null -w "%{http_code}" http://127.0.0.1:2053/ 2>/dev/null | grep -q "200\|301\|302"; then
            echo -e "${GREEN}  ✓ 3x-ui 面板已就绪${NC}"
            break
        fi
        sleep 3
        echo -n "."
    done
fi

# ===== [9/10] Nginx + SSL =====
echo -e "\n${YELLOW}[9/10] 配置 Nginx...${NC}"
cp $SCRIPT_DIR/nginx/nomad001.com.conf /etc/nginx/sites-available/nomad001.com
ln -sf /etc/nginx/sites-available/nomad001.com /etc/nginx/sites-enabled/

if [ "$DEPLOY_NEWAPI" = "y" ]; then
    sed "s/newapi.nomad001.com/$NEWAPI_DOMAIN/g" $SCRIPT_DIR/nginx/newapi.conf > /etc/nginx/sites-available/newapi
    ln -sf /etc/nginx/sites-available/newapi /etc/nginx/sites-enabled/
    echo -e "${GREEN}  ✓ NEWAPI Nginx 配置已安装${NC}"
fi

if [ "$DEPLOY_VPN" = "y" ]; then
    sed "s/xui.nomad001.com/$VPN_DOMAIN/g" $SCRIPT_DIR/nginx/xui.conf > /etc/nginx/sites-available/xui
    ln -sf /etc/nginx/sites-available/xui /etc/nginx/sites-enabled/
    echo -e "${GREEN}  ✓ VPN 面板 Nginx 配置已安装${NC}"
fi

rm -f /etc/nginx/sites-enabled/default
nginx -t
systemctl reload nginx
echo -e "${GREEN}  ✓ Nginx 配置完成${NC}"

# SSL
echo -e "${YELLOW}申请 SSL 证书...${NC}"
echo -e "${BLUE}  请确保所有域名 DNS 已解析到本服务器 IP${NC}"
read -p "  DNS已解析？继续申请证书？(y/n): " confirm

if [ "$confirm" = "y" ]; then
    DOMAINS="-d nomad001.com -d www.nomad001.com -d api.nomad001.com -d admin.nomad001.com"
    if [ "$DEPLOY_NEWAPI" = "y" ]; then
        DOMAINS="$DOMAINS -d $NEWAPI_DOMAIN"
    fi
    if [ "$DEPLOY_VPN" = "y" ]; then
        DOMAINS="$DOMAINS -d $VPN_DOMAIN"
    fi
    certbot --nginx $DOMAINS --non-interactive --agree-tos --email admin@nomad001.com
    echo -e "${GREEN}  ✓ SSL证书已安装${NC}"
    
    (crontab -l 2>/dev/null; echo "0 0 * * 0 certbot renew --quiet && systemctl reload nginx") | crontab -
    echo -e "${GREEN}  ✓ SSL自动续期已配置${NC}"
fi

# ===== [10/10] VPN 初始配置 =====
if [ "$DEPLOY_VPN" = "y" ]; then
    echo -e "${YELLOW}[10/10] VPN 初始配置...${NC}"
    
    # 获取服务器公网IP
    SERVER_IP=$(curl -s https://api.ipify.org 2>/dev/null || curl -s https://ifconfig.me 2>/dev/null)
    
    # 生成随机面板密码
    XUI_PASSWORD=$(python3 -c "import secrets; print(secrets.token_urlsafe(12))")
    
    echo ""
    echo -e "${GREEN}╔═══════════════════════════════════════════════════╗${NC}"
    echo -e "${GREEN}║  VPN 部署完成！                                   ║${NC}"
    echo -e "${GREEN}╠═══════════════════════════════════════════════════╣${NC}"
    echo -e "${GREEN}║                                                   ║${NC}"
    echo -e "${YELLOW}║  管理面板地址：${NC}"
    echo -e "  ${BLUE}https://$VPN_DOMAIN${NC}"
    echo -e "  ${BLUE}（或 http://$SERVER_IP:2053，首次配置用这个）${NC}"
    echo ""
    echo -e "${YELLOW}║  默认账号密码：${NC}"
    echo -e "  用户名: ${BLUE}admin${NC}"
    echo -e "  密码: ${BLUE}admin${NC}  ${RED}← 登录后立即修改！${NC}"
    echo ""
    echo -e "${YELLOW}║  下一步操作：${NC}"
    echo -e "  1. 浏览器打开面板，用 admin/admin 登录"
    echo -e "  2. 修改面板用户名和密码"
    echo -e "  3. 面板设置 → 监听IP改为 0.0.0.0"
    echo -e "  4. 添加入站协议："
    echo -e "     ${BLUE}推荐: VLESS + Reality${NC}"
    echo -e "     - 端口: 44301"
    echo -e "     - 传输: tcp"
    echo -e "     - Reality: 开启"
    echo -e "     - dest: www.microsoft.com:443"
    echo -e "     - serverNames: www.microsoft.com"
    echo -e "     - 私钥/密钥: 面板自动生成"
    echo -e "  5. 获取客户端配置（扫码/链接）"
    echo -e "  6. 客户端推荐: v2rayN(Windows) / Shadowrocket(iOS) / v2rayNG(Android)"
    echo ""
    echo -e "${YELLOW}║  客户端连接参数：${NC}"
    echo -e "  地址: ${BLUE}$SERVER_IP${NC}"
    echo -e "  端口: ${BLUE}44301${NC}"
    echo -e "  协议: ${BLUE}VLESS${NC}"
    echo -e "  传输: ${BLUE}Reality${NC}"
    echo ""
    echo -e "${GREEN}╚═══════════════════════════════════════════════════╝${NC}"
else
    echo -e "${YELLOW}[10/10] 验证部署...${NC}"
fi

# ===== 全局验证 =====
echo ""
echo -e "${YELLOW}服务状态检查：${NC}"

FAIL=0

if curl -s -o /dev/null -w "%{http_code}" http://nomad001.com 2>/dev/null | grep -q "200\|301\|302"; then
    echo -e "${GREEN}  ✓ 展示网站 — 正常${NC}"
else
    echo -e "${RED}  ✗ 展示网站 — 异常${NC}"
    FAIL=1
fi

if curl -s -o /dev/null -w "%{http_code}" http://api.nomad001.com 2>/dev/null | grep -q "200\|301\|302\|404"; then
    echo -e "${GREEN}  ✓ API服务 — 正常${NC}"
else
    echo -e "${RED}  ✗ API服务 — 异常${NC}"
    FAIL=1
fi

if curl -s -o /dev/null -w "%{http_code}" http://admin.nomad001.com 2>/dev/null | grep -q "200\|301\|302"; then
    echo -e "${GREEN}  ✓ 商家后台 — 正常${NC}"
else
    echo -e "${RED}  ✗ 商家后台 — 异常${NC}"
    FAIL=1
fi

if [ "$DEPLOY_NEWAPI" = "y" ]; then
    if curl -s -o /dev/null -w "%{http_code}" http://$NEWAPI_DOMAIN 2>/dev/null | grep -q "200\|301\|302"; then
        echo -e "${GREEN}  ✓ NEWAPI — 正常${NC}"
    else
        echo -e "${RED}  ✗ NEWAPI — 异常${NC}"
        FAIL=1
    fi
fi

if [ "$DEPLOY_VPN" = "y" ]; then
    if curl -s -o /dev/null -w "%{http_code}" http://127.0.0.1:2053/ 2>/dev/null | grep -q "200\|301\|302"; then
        echo -e "${GREEN}  ✓ VPN面板 — 正常${NC}"
    else
        echo -e "${RED}  ✗ VPN面板 — 异常${NC}"
        FAIL=1
    fi
fi

echo ""
docker compose -f $DEPLOY_DIR/docker-compose.yml ps --format "table {{.Name}}\t{{.Status}}" 2>/dev/null || \
    docker ps --format "table {{.Names}}\t{{.Status}}" | head -10

# ===== 最终输出 =====
echo ""
echo "============================================================"
if [ $FAIL -eq 0 ]; then
    echo -e "${GREEN}全部部署成功！${NC}"
else
    echo -e "${YELLOW}部署基本完成，部分检查未通过（可能DNS/SSL未就绪）${NC}"
fi
echo ""
echo "端口映射："
echo "  80/443    → Nginx（Web服务统一入口）"
echo "  8000      → NomadHub API（内部）"
echo "  3000      → NEWAPI（内部）"
echo "  5432      → PostgreSQL（内部）"
echo "  3306      → MySQL（内部）"
echo "  6379      → Redis（内部，db0=NomadHub db1=NEWAPI）"
if [ "$DEPLOY_VPN" = "y" ]; then
    echo "  2053      → 3x-ui 管理面板（内部，Nginx反代）"
    echo "  44301     → VLESS+Reality VPN（对外）"
fi
echo ""
echo "运维命令："
echo "  bash /opt/nomhub/ops.sh status     — 查看状态"
echo "  bash /opt/nomhub/ops.sh logs       — 查看日志"
echo "  bash /opt/nomhub/ops.sh db-backup  — 备份数据库"
echo "============================================================"

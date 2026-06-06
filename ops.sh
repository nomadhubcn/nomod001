#!/bin/bash
# ============================================================
# NomadHub + NEWAPI 运维脚本
# 使用方法: bash ops.sh [命令]
# ============================================================

DEPLOY_DIR="/opt/nomhub"
cd $DEPLOY_DIR 2>/dev/null || { echo "部署目录 $DEPLOY_DIR 不存在"; exit 1; }

case "$1" in
    status)
        echo "===== Docker 容器状态 ====="
        docker compose ps
        echo ""
        echo "===== 资源占用 ====="
        docker stats --no-stream --format "table {{.Name}}\t{{.CPUPerc}}\t{{.MemUsage}}\t{{.NetIO}}"
        ;;
    logs)
        SERVICE=$2
        if [ -z "$SERVICE" ]; then
            docker compose logs -f --tail=100
        else
            docker compose logs -f --tail=100 "$SERVICE"
        fi
        ;;
    restart)
        SERVICE=$2
        if [ -z "$SERVICE" ]; then
            echo "重启所有服务..."
            docker compose restart
        else
            echo "重启 $SERVICE..."
            docker compose restart "$SERVICE"
        fi
        ;;
    rebuild)
        echo "重新构建并启动 NomadHub API..."
        docker compose up -d --build nomhub-api
        ;;
    update-newapi)
        echo "更新 NEWAPI 到最新版..."
        docker compose pull new-api
        docker compose up -d new-api
        echo "清理旧镜像..."
        docker image prune -f
        ;;
    db-backup)
        BACKUP_DIR="$DEPLOY_DIR/backups"
        mkdir -p $BACKUP_DIR
        TIMESTAMP=$(date +%Y%m%d_%H%M%S)
        
        echo "备份 PostgreSQL (NomadHub)..."
        docker exec nomhub-db pg_dump -U nomhub nomhub | gzip > "$BACKUP_DIR/nomhub_pg_$TIMESTAMP.sql.gz"
        echo "  ✓ $BACKUP_DIR/nomhub_pg_$TIMESTAMP.sql.gz"
        
        echo "备份 MySQL (NEWAPI)..."
        docker exec newapi-db mysqldump -u root -p${NEWAPI_DB_PASSWORD:-NewApi2026Prod} new_api | gzip > "$BACKUP_DIR/newapi_mysql_$TIMESTAMP.sql.gz" 2>/dev/null
        echo "  ✓ $BACKUP_DIR/newapi_mysql_$TIMESTAMP.sql.gz"
        
        # 保留最近7天备份
        find $BACKUP_DIR -name "*.sql.gz" -mtime +7 -delete
        echo "已清理7天前的旧备份"
        ;;
    db-restore)
        echo "用法: bash ops.sh db-restore nomhub|newapi <备份文件>"
        TYPE=$2
        FILE=$3
        if [ -z "$TYPE" ] || [ -z "$FILE" ]; then
            echo "例: bash ops.sh db-restore nomhub /opt/nomhub/backups/nomhub_pg_20260606.sql.gz"
            exit 1
        fi
        if [ "$TYPE" = "nomhub" ]; then
            gunzip -c "$FILE" | docker exec -i nomhub-db psql -U nomhub nomhub
            echo "NomadHub PostgreSQL 恢复完成"
        elif [ "$TYPE" = "newapi" ]; then
            gunzip -c "$FILE" | docker exec -i newapi-db mysql -u root -p${NEWAPI_DB_PASSWORD:-NewApi2026Prod} new_api
            echo "NEWAPI MySQL 恢复完成"
        fi
        ;;
    nginx-test)
        nginx -t && echo "Nginx 配置正常" || echo "Nginx 配置有误！"
        ;;
    nginx-reload)
        nginx -t && systemctl reload nginx && echo "Nginx 已重载"
        ;;
    ssl-renew)
        certbot renew --quiet && systemctl reload nginx && echo "SSL 证书已续期"
        ;;
    disk)
        echo "===== 磁盘使用 ====="
        df -h / /opt
        echo ""
        echo "===== Docker 磁盘 ====="
        docker system df
        ;;
    clean)
        echo "清理 Docker 无用资源..."
        docker system prune -f
        docker volume prune -f
        echo "清理完成"
        ;;
    *)
        echo "NomadHub + NEWAPI 运维脚本"
        echo ""
        echo "命令列表:"
        echo "  status          — 查看容器状态和资源占用"
        echo "  logs [服务名]    — 查看日志（可指定服务）"
        echo "  restart [服务名] — 重启服务"
        echo "  rebuild         — 重新构建 NomadHub API"
        echo "  update-newapi   — 更新 NEWAPI 到最新版"
        echo "  db-backup       — 备份数据库（保留7天）"
        echo "  db-restore      — 恢复数据库"
        echo "  nginx-test      — 测试 Nginx 配置"
        echo "  nginx-reload    — 重载 Nginx"
        echo "  ssl-renew       — 续期 SSL 证书"
        echo "  disk            — 查看磁盘使用"
        echo "  clean           — 清理 Docker 无用资源"
        echo ""
        echo "服务名: nomhub-api, nomhub-db, new-api, newapi-db, redis"
        ;;
esac

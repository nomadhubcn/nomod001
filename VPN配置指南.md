# VPN 配置指南（3x-ui + Xray）

## 架构说明

- **3x-ui**: Xray 可视化管理面板，支持多协议
- **Xray-core**: 高性能代理核心，抗封锁能力优于V2Ray
- **协议推荐**: VLESS + Reality（最抗封锁，无需域名证书）

---

## 部署后首次配置

### 1. 登录面板

方式A（推荐，有SSL后）：
- 访问 `https://xui.nomad001.com`
- 默认账号: `admin`
- 默认密码: `admin` ← 登录后立即修改

方式B（SSL未配置或调试）：
- 访问 `http://服务器IP:2053`
- 账号密码同上

### 2. 修改面板密码

- 进入「面板设置」
- 修改用户名和密码（防止被扫）
- **监听IP** 改为 `0.0.0.0`（允许外部访问）

---

## 添加入站协议

### 方案A: VLESS + Reality（强烈推荐）

Reality 协议优势：
- 无需购买域名和SSL证书
- 流量伪装成访问知名网站（如 www.microsoft.com）
- 极难被检测和封锁
- 速度快，延迟低

**配置步骤：**

1. 进入「入站列表」→「添加入站」

2. 基础设置：
   - **备注**: VLESS-Reality-新加坡
   - **协议**: vless
   - **端口**: 44301
   - **传输方式**: tcp

3. TLS/Reality 设置（关键）：
   - **TLS**: 开启
   - **Reality**: 开启
   - **dest**: `www.microsoft.com:443`（或其他知名网站）
   - **serverNames**: `www.microsoft.com`
   - **private key** 和 **public key**: 点击「生成」即可

4. 用户设置（添加客户端）：
   - 点击「添加用户」
   - Email: 填入用户标识（如 user1）
   - Flow: `xtls-rprx-vision`（推荐，增强性能）
   - 保存

5. 保存入站配置

6. 导出客户端配置：
   - 用户列表中点击「二维码」或「链接」
   - 用客户端扫码或复制导入

---

### 方案B: VMess + WebSocket + TLS（备选）

适用于已有域名SSL证书，需要通过域名访问的场景。

**配置步骤：**

1. 入站配置：
   - **协议**: vmess
   - **端口**: 44302（或其他）
   - **传输方式**: ws（WebSocket）

2. WebSocket 设置：
   - **路径**: `/ray`（或其他自定义路径）

3. TLS 设置：
   - **TLS**: 开启
   - **域名**: xui.nomad001.com
   - **证书**: 使用 Nginx 的 Let's Encrypt 证书

4. Nginx 额外配置（非必须，Reality协议不需要）：
   ```nginx
   location /ray {
       proxy_pass http://127.0.0.1:44302;
       proxy_http_version 1.1;
       proxy_set_header Upgrade $http_upgrade;
       proxy_set_header Connection "upgrade";
       proxy_set_header Host $host;
   }
   ```

---

## 客户端配置

### Windows: v2rayN

1. 下载: https://github.com/2dust/v2rayN/releases
2. 导入配置: 从剪贴板导入 或 扫描二维码
3. 选择节点，右键「设置为活动服务器」
4. 开启「系统代理」

### macOS: ClashX Pro / V2Box

1. 下载对应客户端
2. 导入配置
3. 启用系统代理

### iOS: Shadowrocket

1. App Store 购买 Shadowrocket
2. 添加节点：从剪贴板导入
3. 连接：顶部开关开启

### Android: v2rayNG

1. 下载: https://github.com/2dust/v2rayNG/releases
2. 导入配置
3. 长按节点选择「测试延迟」
4. 点击右侧箭头连接

---

## 常见问题

### Q: Reality 协议需要域名吗？

A: **不需要**。Reality 协议不需要域名和SSL证书，直接用服务器IP+端口连接即可。这是它最大的优势。

### Q: 端口 44301 会被封锁吗？

A: 比较小。Reality 的抗封锁能力不取决于端口，而在于流量伪装。端口 44301 看起来像自定义端口，反而比标准 443 更难被识别。

### Q: 可以更换伪装目标（dest）吗？

A: 可以。如果某个 dest 被封锁或速度慢，可以换其他知名网站：
- `www.microsoft.com:443`
- `www.apple.com:443`
- `www.google.com:443`
- `www.amazon.com:443`

更换后需要重新生成 private/public key，更新客户端配置。

### Q: 如何查看连接日志？

A: 在面板「入站列表」点击「日志」，或用命令：
```bash
docker logs -f x-ui
```

### Q: 如何限速或流量控制？

A: 3x-ui 支持在用户设置中配置：
- 限速：每秒流量上限
- 流量上限：月度/日度流量限制

---

## 安全建议

1. **修改默认密码**: 面板登录后立即修改 admin/admin
2. **限制面板访问**: 面板仅允许国内IP访问，或使用 VPN 后再访问
3. **定期更新**: 保持 Xray-core 最新版本（面板会提示更新）
4. **监控日志**: 定期查看入站日志，发现异常IP及时封禁

---

## 运维命令

```bash
# 查看VPN容器状态
docker ps | grep x-ui

# 查看日志
docker logs -f x-ui

# 重启VPN服务
docker restart x-ui

# 备份VPN配置
docker exec x-ui cat /etc/x-ui/x-ui.db > /opt/nomhub/backups/xui_$(date +%Y%m%d).db

# 更新Xray到最新版
cd /opt/nomhub && docker compose pull xui && docker compose up -d xui
```

---

## 端口总结

| 端口 | 用途 | 方向 | 说明 |
|------|------|------|------|
| 80 | HTTP | 对外 | Web服务统一入口 |
| 443 | HTTPS | 对外 | Web服务统一入口 |
| 44301 | VLESS+Reality | 对外 | VPN客户端连接端口 |
| 2053 | 3x-ui面板 | 内部 | Nginx反代，通过域名访问 |
| 8000 | NomadHub API | 内部 | 仅本地访问 |
| 3000 | NEWAPI | 内部 | 仅本地访问 |
| 5432 | PostgreSQL | 内部 | 仅本地访问 |
| 3306 | MySQL | 内部 | 仅本地访问 |
| 6379 | Redis | 内部 | 仅本地访问 |

---

## 故障排查

### VPN连接失败

1. 检查端口是否放行：
   ```bash
   # UFW
   ufw status
   ufw allow 44301/tcp
   
   # iptables
   iptables -L -n | grep 44301
   ```

2. 检查容器状态：
   ```bash
   docker ps | grep x-ui
   docker logs x-ui
   ```

3. 测试端口连通性：
   ```bash
   # 服务器上测试
   curl http://127.0.0.1:44301
   
   # 客户端测试（替代方式）
   telnet 服务器IP 44301
   ```

### 面板无法访问

1. 检查Nginx配置：
   ```bash
   nginx -t
   systemctl status nginx
   ```

2. 直接测试内部端口：
   ```bash
   curl http://127.0.0.1:2053
   ```

3. 检查容器日志：
   ```bash
   docker logs x-ui
   ```

### 速度慢

1. 检查服务器负载：
   ```bash
   htop
   docker stats
   ```

2. 检查网络带宽（Contabo 200Mbps）：
   ```bash
   curl -s https://raw.githubusercontent.com/sivel/speedtest-cli/master/speedtest.py | python3
   ```

3. 尝试更换 Reality 的 dest 目标网站

---

## 参考资源

- 3x-ui 官方: https://github.com/MHSanaei/3x-ui
- Xray 官方: https://github.com/XTLS/Xray-core
- v2rayN 客户端: https://github.com/2dust/v2rayN
- Reality 协议原理: https://xtls.github.io/document/level-2/reality
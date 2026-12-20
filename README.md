# 企业服务部署与监控平台

基于 Docker Compose 的小型企业级服务部署 + 监控方案：反向代理 → 应用服务 → 数据库 → 指标采集 → 可视化告警，一条命令完成整栈编排。

> 这是一个从零搭建的完整运维环境，所有组件在 Ubuntu 22.04 虚拟机中实际运行验证通过。

## 架构

```
        ┌──────────┐
 用户 → │  Nginx   │ :8080  反向代理 / 静态页面
        └────┬─────┘
             │ /api/  /health
        ┌────▼─────┐
        │  Node.js │ :3000  Express API
        │  +mysql2 │
        └────┬─────┘
        ┌────▼─────┐
        │  MySQL 8 │        业务数据 + 健康检查
        └──────────┘

 监控链路:
 Node Exporter :9100 ──采集主机指标──→ Prometheus :9090 ──→ Grafana :3000
                                          │
                                     CPU / 磁盘告警规则
 全部容器通过自定义 bridge 网络 ops-net 互通，仅 Nginx / Prometheus / Grafana 暴露到宿主机。
```

## 技术栈

| 组件 | 版本 | 作用 |
|---|---|---|
| Docker Compose | v2.40 | 多容器编排、服务依赖、健康检查 |
| Nginx | 1.27-alpine | 反向代理 + 静态资源 |
| Node.js / Express | 20 / 4.21 | 业务 API |
| MySQL | 8.0 | 数据存储，`mysql2` 连接池 |
| Prometheus | 2.54 | 指标采集、PromQL、告警规则 |
| Node Exporter | 1.8 | 主机 CPU / 内存 / 磁盘指标暴露 |
| Grafana | 11.2 | 监控可视化面板 |

## 快速启动

```bash
cd ops-deploy-monitor
docker compose up -d      # 首次会构建 app 镜像并拉取依赖，稍慢
docker compose ps         # 查看状态，全部 Up（MySQL 显示 healthy）即成功
```

等待约 30 秒，MySQL 完成健康检查后应用自动连接。

## 访问入口

| 服务 | 地址 | 账号 |
|---|---|---|
| 前端页面 | http://`<IP>`:8080 | 无 |
| 健康检查 | http://`<IP>`:8080/health | 无 |
| 用户 API | http://`<IP>`:8080/api/users | 无 |
| Prometheus | http://`<IP>`:9090 | 无 |
| Grafana | http://`<IP>`:3000 | admin / admin123 |

## 运行截图

**1. 服务首页（Nginx 反代入口）**
![首页](docs/screenshots/01-homepage.png)

**2. 接口读写验证 —— 完整链路 Nginx → App → MySQL 通**
![接口验证](docs/screenshots/02-api-verification.png)

**3. Prometheus Targets —— 两个采集端点均 UP**
![Prometheus Targets](docs/screenshots/03-prometheus-targets.png)

**4. Grafana 数据源连通性测试成功**
![Grafana 数据源](docs/screenshots/04-grafana-datasource.png)

**5. Grafana CPU 使用率监控面板（PromQL 实时采集）**
![CPU 面板](docs/screenshots/05-cpu-dashboard.png)

面板查询语句：
```promql
100 - (avg by (instance) (rate(node_cpu_seconds_total{mode="idle"}[5m])) * 100)
```

## 功能验证清单

```bash
# 健康检查 —— 期望 {"status":"healthy","db":"connected"}
curl http://localhost:8080/health

# 查询用户 —— 期望返回 alice / bob / charlie
curl http://localhost:8080/api/users

# 新增用户（验证写库）
curl -X POST http://localhost:8080/api/users \
  -H "Content-Type: application/json" \
  -d '{"name":"test"}'

# 再次查询，确认新增成功（count +1）
curl http://localhost:8080/api/users
```

## 监控面板配置

1. 登录 Grafana (`:3000`)，Compass → Data sources → Add data source → Prometheus
2. URL 填 `http://prometheus:9090`（**容器间用服务名通信，不是 localhost**）
3. Save & test，出现绿色 "Data source is working"
4. Dashboards → New → Add visualization，数据源选 prometheus，切到 **Code** 模式输入上面的 PromQL
5. 保存面板；Prometheus → Alerts 可查看 CPU / 磁盘告警规则

## 备份与恢复

```bash
chmod +x scripts/*.sh
./scripts/backup.sh         # mysqldump + gzip，自动清理 7 天前旧备份
./scripts/restore-drill.sh  # 删表 → 恢复 → 校验行数，验证备份可用
```

定时任务（`crontab -e`）：
```
0 2 * * * cd /path/to/ops-deploy-monitor && ./scripts/backup.sh >> ./backups/cron.log 2>&1
```

## 搭建过程排障记录

真实环境中遇到的问题及解决，也是本项目最有价值的部分：

| 问题 | 现象 | 解决 |
|---|---|---|
| 虚拟机无默认网关 | `ping 8.8.8.8` 报 `Network is unreachable`，`ip route` 无 default | VMware 网络适配器切 NAT，DHCP 重新分配网关 |
| apt 安装被锁 | `Could not get lock /var/lib/dpkg/lock-frontend` | `systemctl stop unattended-upgrades` 停掉后台自动更新 |
| Docker 权限不足 | `permission denied ... docker.sock` | `usermod -aG docker $USER` 后 `newgrp docker` 刷新用户组 |
| Docker Hub 拉不动 | `connection refused` / `TLS handshake timeout` | 配置国内镜像源；单镜像逐个拉取避免限流；必要时前缀拉取后 `docker tag` 改名 |
| 容器间通信 | Grafana 连 Prometheus 填 localhost 不通 | 用 Compose 服务名 `http://prometheus:9090` |

## 项目亮点

- 一条命令完成整栈部署，容器间通过自定义 bridge 网络通信，端口最小化暴露
- MySQL 配置健康检查 + `depends_on: service_healthy`，保证应用启动时数据库已就绪
- Prometheus 配置 CPU / 磁盘告警规则，Grafana 实时可视化主机指标
- mysqldump + gzip 定时备份，含删表恢复演练与数据校验闭环
- 完整记录从断网、权限到镜像限流的排障过程，体现真实问题定位能力

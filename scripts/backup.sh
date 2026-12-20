#!/bin/bash
# MySQL 定时备份脚本
# 用法: ./backup.sh
# 备份文件保留 7 天

set -e

BACKUP_DIR="./backups"
CONTAINER="ops-mysql"
DB_USER="root"
DB_PASS="rootpass123"
DB_NAME="appdb"
RETENTION_DAYS=7

mkdir -p "$BACKUP_DIR"

FILE="$BACKUP_DIR/db_$(date +%Y%m%d_%H%M%S).sql"

echo "[$(date '+%F %T')] Starting backup..."

docker exec "$CONTAINER" mysqldump -u"$DB_USER" -p"$DB_PASS" \
  --single-transaction --routines --triggers "$DB_NAME" > "$FILE"

gzip "$FILE"

echo "[$(date '+%F %T')] Backup done: ${FILE}.gz"

find "$BACKUP_DIR" -name "db_*.sql.gz" -mtime +$RETENTION_DAYS -delete

echo "[$(date '+%F %T')] Old backups cleaned (older than ${RETENTION_DAYS} days)"

#!/bin/bash
# 故障恢复演练脚本
# 演示: 删除一张表 -> 从备份恢复 -> 验证数据
# 这是简历里"故障场景下的服务恢复与数据回滚"的证据来源

set -e

CONTAINER="ops-mysql"
DB_USER="root"
DB_PASS="rootpass123"
DB_NAME="appdb"

LATEST_BACKUP=$(ls -t ./backups/db_*.sql.gz 2>/dev/null | head -n 1)

if [ -z "$LATEST_BACKUP" ]; then
  echo "No backup found. Run ./backup.sh first."
  exit 1
fi

echo "=== Step 1: Simulate data loss (drop users table) ==="
docker exec "$CONTAINER" mysql -u"$DB_USER" -p"$DB_PASS" "$DB_NAME" -e "DROP TABLE users;"
echo "Table dropped."

echo "=== Step 2: Restore from backup ==="
gunzip -c "$LATEST_BACKUP" | docker exec -i "$CONTAINER" mysql -u"$DB_USER" -p"$DB_PASS" "$DB_NAME"
echo "Restore from $LATEST_BACKUP done."

echo "=== Step 3: Verify data ==="
docker exec "$CONTAINER" mysql -u"$DB_USER" -p"$DB_PASS" "$DB_NAME" -e "SELECT COUNT(*) AS restored_rows FROM users;"
echo "=== Drill complete ==="

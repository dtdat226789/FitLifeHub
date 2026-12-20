#!/usr/bin/env bash
# Cài procedure của ứng dụng lên 2 CSDL của nhóm.
# Dùng: SQLCMD="sqlcmd -S localhost -U sa -P <mk> -C" ./setup-app.sh   (BO_QUA_DEMO=1 để bỏ dữ liệu demo)
set -euo pipefail
cd "$(dirname "$0")"
S="${SQLCMD:-sqlcmd -S localhost -E -C} -b -I -f 65001"
ORIG="${ORIGINAL:-FitLifeHub_Original}"; OPT="${OPTIMIZED:-FitLifeHub}"
run() { echo ">> $2 ($1)"; $S -d "$1" -i "$2"; }
run "$ORIG" 01_app_chung.sql
run "$OPT"  01_app_chung.sql
run "$ORIG" 02_app_original.sql
run "$OPT"  03_app_optimized.sql
if [ "${BO_QUA_DEMO:-0}" != "1" ]; then
  run "$ORIG" 04_du_lieu_demo.sql
  run "$OPT"  04_du_lieu_demo.sql
fi
echo "Xong."

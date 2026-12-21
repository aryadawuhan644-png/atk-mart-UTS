#!/usr/bin/env bash
set -Eeuo pipefail
umask 077

BACKEND_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
COMPOSE_FILE="${COMPOSE_FILE:-$BACKEND_DIR/docker-compose.prod.vps2.yml}"
ENV_FILE="${ENV_FILE:-$BACKEND_DIR/.env.production}"
DB_RESTORE_MODE="${DB_RESTORE_MODE:-docker}" # docker | direct

BACKUP_DIR="${BACKUP_DIR:-/var/backups/atk-mart}"
RCLONE_REMOTE="${RCLONE_REMOTE:-gdrive-crypt:atk-mart-backups}"
TIMESTAMP=""
FROM_REMOTE=0
DB_FILE=""
STORAGE_FILE=""
MANIFEST_FILE=""
TARGET_DB=""
TARGET_STORAGE_DIR=""
ALLOW_ACTIVE_DB=0
CONFIRM_DATABASE=""
ALLOW_NONEMPTY_STORAGE=0
SKIP_CHECKSUM=0

TMP_DOWNLOAD_DIR=""

cleanup() {
    if [[ -n "$TMP_DOWNLOAD_DIR" && -d "$TMP_DOWNLOAD_DIR" ]]; then
        rm -rf "$TMP_DOWNLOAD_DIR"
    fi
}
trap cleanup EXIT

log() {
    printf '[%s] %s\n' "$(date +%Y-%m-%dT%H:%M:%S%z)" "$*"
}

fail() {
    printf '[%s] ERROR: %s\n' "$(date +%Y-%m-%dT%H:%M:%S%z)" "$*" >&2
    exit 1
}

usage() {
    cat <<'EOF'
Penggunaan aman restore-vps2.sh:
  restore-vps2.sh --timestamp YYYYMMDD-HHMMSS --target-db <db_uji> --target-storage-dir <dir_uji> [opsi]
  restore-vps2.sh --from-remote --timestamp YYYYMMDD-HHMMSS --target-db <db_uji> --target-storage-dir <dir_uji> [opsi]

Opsi:
  --backup-dir <dir>            Direktori backup lokal (default: /var/backups/atk-mart)
  --timestamp <ts>              Timestamp backup (format: YYYYMMDD-HHMMSS)
  --from-remote                 Unduh arsip dari remote rclone sebelum restore
  --remote <remote:path>        Remote rclone (default: gdrive-crypt:atk-mart-backups)
  --db-file <path>              Path file database-*.sql.gz (alternatif --timestamp)
  --storage-file <path>         Path file storage-*.tar.gz (alternatif --timestamp)
  --manifest-file <path>        Path file manifest-*.sha256 (opsional)
  --target-db <nama_db>         Nama database tujuan (WAJIB; menolak DB aktif/sistem secara default)
  --target-storage-dir <dir>    Direktori tujuan ekstraksi storage (WAJIB; harus kosong/baru secara default)
  --mode <docker|direct>        Mode koneksi MySQL (default: docker)
  --skip-checksum               Lewati verifikasi SHA-256 bila manifest tidak tersedia
  --allow-active-db             Break-glass: izinkan restore ke DB aktif (harus disertai --confirm-database)
  --confirm-database <nama_db>  Konfirmasi eksplisit nama DB aktif untuk break-glass
  --allow-nonempty-storage      Break-glass: izinkan ekstraksi ke direktori yang tidak kosong
  -h, --help                    Tampilkan bantuan ini
EOF
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --backup-dir) BACKUP_DIR="$2"; shift 2 ;;
        --timestamp) TIMESTAMP="$2"; shift 2 ;;
        --from-remote) FROM_REMOTE=1; shift ;;
        --remote) RCLONE_REMOTE="$2"; shift 2 ;;
        --db-file) DB_FILE="$2"; shift 2 ;;
        --storage-file) STORAGE_FILE="$2"; shift 2 ;;
        --manifest-file) MANIFEST_FILE="$2"; shift 2 ;;
        --target-db) TARGET_DB="$2"; shift 2 ;;
        --target-storage-dir) TARGET_STORAGE_DIR="$2"; shift 2 ;;
        --mode) DB_RESTORE_MODE="$2"; shift 2 ;;
        --skip-checksum) SKIP_CHECKSUM=1; shift ;;
        --allow-active-db) ALLOW_ACTIVE_DB=1; shift ;;
        --confirm-database) CONFIRM_DATABASE="$2"; shift 2 ;;
        --allow-nonempty-storage) ALLOW_NONEMPTY_STORAGE=1; shift ;;
        -h|--help) usage; exit 0 ;;
        *) fail "Argumen tidak dikenal: $1" ;;
    esac
done

[[ -n "$TARGET_DB" ]] || fail "--target-db wajib diisi."
[[ -n "$TARGET_STORAGE_DIR" ]] || fail "--target-storage-dir wajib diisi."

if [[ ! "$TARGET_DB" =~ ^[A-Za-z0-9_]+$ ]]; then
    fail "Nama database tujuan tidak valid: '$TARGET_DB' (hanya huruf, angka, dan underscore)."
fi

if [[ "$DB_RESTORE_MODE" != "docker" && "$DB_RESTORE_MODE" != "direct" ]]; then
    fail "--mode tidak valid: '$DB_RESTORE_MODE' (gunakan 'docker' atau 'direct')."
fi

# ---------------------------------------------------------------------------
# 1. Pengaman Target Database & Storage (tolak DB aktif & path produksi)
# ---------------------------------------------------------------------------
case "$TARGET_DB" in
    mysql|information_schema|performance_schema|sys)
        fail "Menolak restore ke database sistem MySQL: '$TARGET_DB'."
        ;;
esac

read_env_db_name() {
    local file="$1"
    local key="$2"
    [[ -f "$file" ]] || return 0
    (grep -E "^${key}=" "$file" || true) | tail -n 1 | cut -d'=' -f2- | tr -d '"\r'\'' '
}

PROTECTED_DBS=("atk_mart" "atk_mart_prod" "atk_mart_production")
for f in "$ENV_FILE" "$BACKEND_DIR/.env"; do
    for k in MYSQL_DATABASE DB_DATABASE; do
        val="$(read_env_db_name "$f" "$k")"
        if [[ -n "$val" ]]; then
            PROTECTED_DBS+=("$val")
        fi
    done
done
if [[ -n "${ACTIVE_DATABASE:-}" ]]; then
    PROTECTED_DBS+=("$ACTIVE_DATABASE")
fi

IS_PROTECTED_DB=0
for pdb in "${PROTECTED_DBS[@]}"; do
    if [[ "$TARGET_DB" == "$pdb" ]]; then
        IS_PROTECTED_DB=1
        break
    fi
done

if [[ "$IS_PROTECTED_DB" -eq 1 ]]; then
    if [[ "$ALLOW_ACTIVE_DB" -ne 1 || "$CONFIRM_DATABASE" != "$TARGET_DB" ]]; then
        fail "MENOLAK restore ke database aktif/terlindungi '$TARGET_DB'. Gunakan database pengujian terpisah (atau break-glass --allow-active-db --confirm-database='$TARGET_DB' saat pemulihan darurat terencana)."
    fi
    log "PERINGATAN: Break-glass aktif untuk database '$TARGET_DB'."
fi

NORMALIZED_STORAGE="${TARGET_STORAGE_DIR%/}"
if [[ "$NORMALIZED_STORAGE" == "/srv/atk-mart/storage-app" || "$NORMALIZED_STORAGE" == "/" || "$NORMALIZED_STORAGE" == "/srv/atk-mart" ]]; then
    if [[ "$ALLOW_NONEMPTY_STORAGE" -ne 1 ]]; then
        fail "MENOLAK restore langsung ke direktori storage aktif/sistem: '$TARGET_STORAGE_DIR'. Ekstrak ke direktori baru terlebih dahulu."
    fi
fi

if [[ -d "$TARGET_STORAGE_DIR" ]] && [[ -n "$(ls -A "$TARGET_STORAGE_DIR" 2>/dev/null)" ]]; then
    if [[ "$ALLOW_NONEMPTY_STORAGE" -ne 1 ]]; then
        fail "MENOLAK restore ke direktori yang sudah berisi file: '$TARGET_STORAGE_DIR'. Gunakan direktori baru/kosong."
    fi
fi

# ---------------------------------------------------------------------------
# 2. Resolusi file backup (lokal atau unduh dari gdrive-crypt)
# ---------------------------------------------------------------------------
if [[ "$FROM_REMOTE" -eq 1 ]]; then
    [[ -n "$TIMESTAMP" ]] || fail "--timestamp wajib diisi saat menggunakan --from-remote."
    command -v rclone >/dev/null 2>&1 || fail "rclone tidak ditemukan di PATH."

    TMP_DOWNLOAD_DIR="$(mktemp -d)"
    log "Mengunduh backup timestamp=${TIMESTAMP} dari ${RCLONE_REMOTE} ke direktori temporer..."
    for fname in "database-${TIMESTAMP}.sql.gz" "storage-${TIMESTAMP}.tar.gz" "manifest-${TIMESTAMP}.sha256"; do
        rclone copyto "${RCLONE_REMOTE%/}/${fname}" "${TMP_DOWNLOAD_DIR}/${fname}" \
            --retries 3 \
            --low-level-retries 5 \
            --ask-password=false \
            || fail "Gagal mengunduh ${fname} dari ${RCLONE_REMOTE}."
    done

    DB_FILE="${TMP_DOWNLOAD_DIR}/database-${TIMESTAMP}.sql.gz"
    STORAGE_FILE="${TMP_DOWNLOAD_DIR}/storage-${TIMESTAMP}.tar.gz"
    MANIFEST_FILE="${TMP_DOWNLOAD_DIR}/manifest-${TIMESTAMP}.sha256"
else
    if [[ -n "$TIMESTAMP" ]]; then
        DB_FILE="${DB_FILE:-${BACKUP_DIR}/database-${TIMESTAMP}.sql.gz}"
        STORAGE_FILE="${STORAGE_FILE:-${BACKUP_DIR}/storage-${TIMESTAMP}.tar.gz}"
        if [[ -z "$MANIFEST_FILE" && -f "${BACKUP_DIR}/manifest-${TIMESTAMP}.sha256" ]]; then
            MANIFEST_FILE="${BACKUP_DIR}/manifest-${TIMESTAMP}.sha256"
        fi
    fi
fi

[[ -n "$DB_FILE" && -f "$DB_FILE" ]] || fail "File backup database tidak ditemukan: ${DB_FILE:-<kosong>}"
[[ -n "$STORAGE_FILE" && -f "$STORAGE_FILE" ]] || fail "File backup storage tidak ditemukan: ${STORAGE_FILE:-<kosong>}"

# ---------------------------------------------------------------------------
# 3. Validasi integritas arsip sebelum menyentuh target DB/storage
# ---------------------------------------------------------------------------
command -v gzip >/dev/null 2>&1 || fail "gzip tidak ditemukan di PATH."
command -v tar >/dev/null 2>&1 || fail "tar tidak ditemukan di PATH."

if [[ -n "$MANIFEST_FILE" && -f "$MANIFEST_FILE" ]]; then
    command -v sha256sum >/dev/null 2>&1 || fail "sha256sum tidak ditemukan di PATH."
    log "Memverifikasi SHA-256 manifest: $(basename "$MANIFEST_FILE")..."
    (
        cd "$(dirname "$MANIFEST_FILE")"
        sha256sum -c "$(basename "$MANIFEST_FILE")" >/dev/null
    ) || fail "Verifikasi SHA-256 GAGAL. Restore dibatalkan."
elif [[ "$SKIP_CHECKSUM" -ne 1 ]]; then
    fail "Manifest SHA-256 tidak ditemukan. Sertakan --manifest-file atau gunakan --skip-checksum secara eksplisit."
fi

log "Memvalidasi arsip database..."
[[ -s "$DB_FILE" ]] || fail "Arsip database kosong."
gzip -t "$DB_FILE" || fail "Arsip database korup (gzip -t gagal)."
gzip -dc "$DB_FILE" | head -n 20 | grep -q "MySQL dump" || fail "Header SQL dump tidak valid."
gzip -dc "$DB_FILE" | tail -n 20 | grep -q -- "-- Dump completed" || fail "Footer SQL dump tidak lengkap ('-- Dump completed' tidak ditemukan)."

log "Memvalidasi arsip storage..."
[[ -s "$STORAGE_FILE" ]] || fail "Arsip storage kosong."
gzip -t "$STORAGE_FILE" || fail "Arsip storage korup (gzip -t gagal)."
tar -tzf "$STORAGE_FILE" >/dev/null || fail "Arsip tar storage korup."

# ---------------------------------------------------------------------------
# 4. Restore Database ke Target Terisolasi
# ---------------------------------------------------------------------------
log "Memulihkan database ke target '${TARGET_DB}' (mode=${DB_RESTORE_MODE})..."
if [[ "$DB_RESTORE_MODE" == "docker" ]]; then
    [[ -f "$ENV_FILE" ]] || fail "File environment tidak ditemukan: $ENV_FILE"
    docker compose --env-file "$ENV_FILE" -f "$COMPOSE_FILE" exec -T mysql sh -c \
        "MYSQL_PWD=\"\$MYSQL_ROOT_PASSWORD\" mysql -u root -e \"CREATE DATABASE IF NOT EXISTS \\\`${TARGET_DB}\\\` CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;\""
    gzip -dc "$DB_FILE" | docker compose --env-file "$ENV_FILE" -f "$COMPOSE_FILE" exec -T mysql sh -c \
        "MYSQL_PWD=\"\$MYSQL_ROOT_PASSWORD\" mysql -u root \"${TARGET_DB}\""
    TABLE_COUNT="$(docker compose --env-file "$ENV_FILE" -f "$COMPOSE_FILE" exec -T mysql sh -c \
        "MYSQL_PWD=\"\$MYSQL_ROOT_PASSWORD\" mysql -N -s -u root -e \"SELECT COUNT(*) FROM information_schema.tables WHERE table_schema='${TARGET_DB}';\"" | tr -d '[:space:]')"
else
    MYSQL_HOST="${MYSQL_HOST:-127.0.0.1}"
    MYSQL_PORT="${MYSQL_PORT:-3306}"
    [[ -n "${MYSQL_USER:-}" ]] || fail "MYSQL_USER wajib diisi pada --mode direct."
    command -v mysql >/dev/null 2>&1 || fail "mysql client tidak ditemukan di PATH."

    mysql --host="$MYSQL_HOST" --port="$MYSQL_PORT" --user="$MYSQL_USER" \
        -e "CREATE DATABASE IF NOT EXISTS \`${TARGET_DB}\` CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;"
    gzip -dc "$DB_FILE" | mysql --host="$MYSQL_HOST" --port="$MYSQL_PORT" --user="$MYSQL_USER" "$TARGET_DB"
    TABLE_COUNT="$(mysql --host="$MYSQL_HOST" --port="$MYSQL_PORT" --user="$MYSQL_USER" -N -s \
        -e "SELECT COUNT(*) FROM information_schema.tables WHERE table_schema='${TARGET_DB}';" | tr -d '[:space:]')"
fi

log "Database '${TARGET_DB}' selesai dipulihkan (${TABLE_COUNT} tabel)."

# ---------------------------------------------------------------------------
# 5. Restore Storage ke Direktori Tujuan Terisolasi
# ---------------------------------------------------------------------------
log "Mengekstrak arsip storage ke '${TARGET_STORAGE_DIR}'..."
mkdir -p "$TARGET_STORAGE_DIR"
tar -xzf "$STORAGE_FILE" -C "$TARGET_STORAGE_DIR"

RESTORED_FILES="$(find "$TARGET_STORAGE_DIR" -type f | wc -l | tr -d '[:space:]')"
log "Storage selesai dipulihkan (${RESTORED_FILES} file di ${TARGET_STORAGE_DIR})."
log "RESTORE SELESAI SUKSES (db=${TARGET_DB}, tables=${TABLE_COUNT}, files=${RESTORED_FILES})."

#!/usr/bin/env bash
set -Eeuo pipefail
umask 077

BACKEND_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BACKUP_DIR="${BACKUP_DIR:-/var/backups/atk-mart}"
STORAGE_DIR="${STORAGE_DIR:-/srv/atk-mart/storage-app}"
COMPOSE_FILE="${COMPOSE_FILE:-$BACKEND_DIR/docker-compose.prod.vps2.yml}"
ENV_FILE="${ENV_FILE:-$BACKEND_DIR/.env.production}"
DB_BACKUP_MODE="${DB_BACKUP_MODE:-docker}" # docker | direct

RCLONE_REMOTE="${RCLONE_REMOTE:-gdrive-crypt:atk-mart-backups}"
ALLOW_UNENCRYPTED_REMOTE="${ALLOW_UNENCRYPTED_REMOTE:-0}"
LOCAL_RETENTION_DAYS="${LOCAL_RETENTION_DAYS:-7}"
REMOTE_RETENTION_DAYS="${REMOTE_RETENTION_DAYS:-14}"
MIN_LOCAL_BACKUPS="${MIN_LOCAL_BACKUPS:-3}"
MIN_REMOTE_BACKUPS="${MIN_REMOTE_BACKUPS:-3}"
SKIP_REMOTE_UPLOAD="${SKIP_REMOTE_UPLOAD:-0}"
TIMESTAMP="${BACKUP_TIMESTAMP:-$(date +%Y%m%d-%H%M%S)}"

DB_BASENAME="database-${TIMESTAMP}.sql.gz"
STORAGE_BASENAME="storage-${TIMESTAMP}.tar.gz"
MANIFEST_BASENAME="manifest-${TIMESTAMP}.sha256"

DB_FILE="${BACKUP_DIR}/${DB_BASENAME}"
STORAGE_FILE="${BACKUP_DIR}/${STORAGE_BASENAME}"
MANIFEST_FILE="${BACKUP_DIR}/${MANIFEST_BASENAME}"

TMP_DB_FILE="${DB_FILE}.tmp"
TMP_STORAGE_FILE="${STORAGE_FILE}.tmp"
TMP_MANIFEST_FILE="${MANIFEST_FILE}.tmp"
LOCK_FILE="${BACKUP_DIR}/.backup-vps2.lock"

cleanup() {
    rm -f "$TMP_DB_FILE" "$TMP_STORAGE_FILE" "$TMP_MANIFEST_FILE"
}
trap cleanup EXIT

log() {
    printf '[%s] %s\n' "$(date +%Y-%m-%dT%H:%M:%S%z)" "$*"
}

fail() {
    printf '[%s] ERROR: %s\n' "$(date +%Y-%m-%dT%H:%M:%S%z)" "$*" >&2
    exit 1
}

file_size_bytes() {
    wc -c < "$1" | tr -d '[:space:]'
}

timestamp_to_epoch() {
    local ts="$1"
    date -d "${ts:0:4}-${ts:4:2}-${ts:6:2} ${ts:9:2}:${ts:11:2}:${ts:13:2}" +%s
}

validate_positive_int() {
    local name="$1"
    local val="$2"
    if [[ ! "$val" =~ ^[0-9]+$ ]]; then
        fail "${name} harus berupa bilangan bulat >= 0 (diterima: '${val}')."
    fi
}

validate_positive_int "LOCAL_RETENTION_DAYS" "$LOCAL_RETENTION_DAYS"
validate_positive_int "REMOTE_RETENTION_DAYS" "$REMOTE_RETENTION_DAYS"
validate_positive_int "MIN_LOCAL_BACKUPS" "$MIN_LOCAL_BACKUPS"
validate_positive_int "MIN_REMOTE_BACKUPS" "$MIN_REMOTE_BACKUPS"

if [[ "$DB_BACKUP_MODE" != "docker" && "$DB_BACKUP_MODE" != "direct" ]]; then
    fail "DB_BACKUP_MODE tidak valid: '$DB_BACKUP_MODE' (gunakan 'docker' atau 'direct')."
fi

if [[ "$DB_BACKUP_MODE" == "docker" && ! -f "$ENV_FILE" ]]; then
    fail "File environment tidak ditemukan: $ENV_FILE"
fi

if [[ "$DB_BACKUP_MODE" == "direct" ]]; then
    MYSQL_HOST="${MYSQL_HOST:-127.0.0.1}"
    MYSQL_PORT="${MYSQL_PORT:-3306}"
    [[ -n "${MYSQL_USER:-}" ]] || fail "MYSQL_USER wajib diisi pada DB_BACKUP_MODE=direct."
    [[ -n "${MYSQL_DATABASE:-}" ]] || fail "MYSQL_DATABASE wajib diisi pada DB_BACKUP_MODE=direct."
    command -v mysqldump >/dev/null 2>&1 || fail "mysqldump tidak ditemukan di PATH."
fi

if [[ ! -d "$STORAGE_DIR" ]]; then
    fail "Direktori storage tidak ditemukan: $STORAGE_DIR"
fi

command -v gzip >/dev/null 2>&1 || fail "gzip tidak ditemukan di PATH."
command -v tar >/dev/null 2>&1 || fail "tar tidak ditemukan di PATH."
command -v sha256sum >/dev/null 2>&1 || fail "sha256sum tidak ditemukan di PATH."

mkdir -p "$BACKUP_DIR"
chmod 700 "$BACKUP_DIR"

if command -v flock >/dev/null 2>&1; then
    exec 9>"$LOCK_FILE"
    flock -n 9 || fail "Proses backup lain sedang berjalan ($LOCK_FILE)."
fi

# ---------------------------------------------------------------------------
# 1. Backup Database MySQL secara konsisten
# ---------------------------------------------------------------------------
log "Memulai backup database (mode=${DB_BACKUP_MODE})..."
if [[ "$DB_BACKUP_MODE" == "docker" ]]; then
    docker compose --env-file "$ENV_FILE" -f "$COMPOSE_FILE" exec -T mysql sh -c \
        'MYSQL_PWD="$MYSQL_PASSWORD" mysqldump --single-transaction --quick --no-tablespaces --routines --triggers --events --hex-blob --set-gtid-purged=OFF -u"$MYSQL_USER" "$MYSQL_DATABASE"' \
        | gzip -9 > "$TMP_DB_FILE"
else
    mysqldump \
        --host="$MYSQL_HOST" \
        --port="$MYSQL_PORT" \
        --user="$MYSQL_USER" \
        --single-transaction \
        --quick \
        --no-tablespaces \
        --routines \
        --triggers \
        --events \
        --hex-blob \
        --set-gtid-purged=OFF \
        "$MYSQL_DATABASE" \
        | gzip -9 > "$TMP_DB_FILE"
fi

# ---------------------------------------------------------------------------
# 2. Validasi arsip database sebelum finalisasi & upload
# ---------------------------------------------------------------------------
[[ -s "$TMP_DB_FILE" ]] || fail "Arsip database kosong: $TMP_DB_FILE"
gzip -t "$TMP_DB_FILE" || fail "Validasi gzip arsip database gagal."

if ! gzip -dc "$TMP_DB_FILE" | head -n 20 | grep -q "MySQL dump"; then
    fail "Header SQL dump tidak valid (tidak ditemukan penanda 'MySQL dump')."
fi
if ! gzip -dc "$TMP_DB_FILE" | tail -n 20 | grep -q -- "-- Dump completed"; then
    fail "Footer SQL dump tidak lengkap (tidak ditemukan '-- Dump completed')."
fi

mv "$TMP_DB_FILE" "$DB_FILE"
chmod 600 "$DB_FILE"
log "Backup database tervalidasi: $DB_BASENAME ($(file_size_bytes "$DB_FILE") bytes)"

# ---------------------------------------------------------------------------
# 3. Backup seluruh storage (public & private) + validasi arsip
# ---------------------------------------------------------------------------
log "Memulai backup storage ($STORAGE_DIR)..."
STORAGE_PARENT="$(dirname "$STORAGE_DIR")"
STORAGE_NAME="$(basename "$STORAGE_DIR")"

if [[ ! -d "$STORAGE_DIR/public" || ! -d "$STORAGE_DIR/private" ]]; then
    log "PERINGATAN: Subdirektori public/ atau private/ tidak lengkap di $STORAGE_DIR; seluruh isi $STORAGE_DIR tetap diarsipkan."
fi

tar -czf "$TMP_STORAGE_FILE" -C "$STORAGE_PARENT" "$STORAGE_NAME"

[[ -s "$TMP_STORAGE_FILE" ]] || fail "Arsip storage kosong: $TMP_STORAGE_FILE"
gzip -t "$TMP_STORAGE_FILE" || fail "Validasi gzip arsip storage gagal."
STORAGE_ENTRY_COUNT="$(tar -tzf "$TMP_STORAGE_FILE" | wc -l | tr -d '[:space:]')"
if [[ "${STORAGE_ENTRY_COUNT:-0}" -lt 1 ]]; then
    fail "Arsip storage tidak memiliki entri."
fi

mv "$TMP_STORAGE_FILE" "$STORAGE_FILE"
chmod 600 "$STORAGE_FILE"
log "Backup storage tervalidasi: $STORAGE_BASENAME (${STORAGE_ENTRY_COUNT} entri, $(file_size_bytes "$STORAGE_FILE") bytes)"

# ---------------------------------------------------------------------------
# 4. Buat & verifikasi manifest SHA-256
# ---------------------------------------------------------------------------
(
    cd "$BACKUP_DIR"
    sha256sum "$DB_BASENAME" "$STORAGE_BASENAME" > "$TMP_MANIFEST_FILE"
    sha256sum -c "$TMP_MANIFEST_FILE" >/dev/null
)
mv "$TMP_MANIFEST_FILE" "$MANIFEST_FILE"
chmod 600 "$MANIFEST_FILE"
log "Manifest SHA-256 tervalidasi: $MANIFEST_BASENAME"

# ---------------------------------------------------------------------------
# 5. Upload terenkripsi ke rclone remote + verifikasi pasca-upload
# ---------------------------------------------------------------------------
upload_and_verify() {
    local local_path="$1"
    local filename
    filename="$(basename "$local_path")"
    local remote_target="${RCLONE_REMOTE%/}/${filename}"
    local local_size remote_size

    local_size="$(file_size_bytes "$local_path")"

    rclone copyto "$local_path" "$remote_target" \
        --retries 3 \
        --low-level-retries 5 \
        --ask-password=false \
        || fail "Upload gagal untuk $filename. Backup lokal dan backup lama tetap dipertahankan."

    remote_size="$(rclone lsl "$remote_target" --ask-password=false | awk 'NR==1 { print $1 }')"
    if [[ -z "$remote_size" ]]; then
        fail "Verifikasi pasca-upload gagal: $filename tidak ditemukan di $RCLONE_REMOTE. Retensi dibatalkan."
    fi
    if [[ "$remote_size" != "$local_size" ]]; then
        fail "Verifikasi ukuran pasca-upload tidak cocok untuk $filename (lokal=${local_size}, remote=${remote_size}). Retensi dibatalkan."
    fi
    log "Terverifikasi di remote: $filename (${remote_size} bytes)"
}

if [[ "$SKIP_REMOTE_UPLOAD" != "1" ]]; then
    command -v rclone >/dev/null 2>&1 || fail "rclone belum terpasang. Backup lokal tetap tersimpan di $BACKUP_DIR."

    REMOTE_NAME="${RCLONE_REMOTE%%:*}:"
    REMOTE_TYPE="$(rclone listremotes --long --ask-password=false | awk -v r="$REMOTE_NAME" '$1 == r { print $2; exit }')"
    if [[ -z "$REMOTE_TYPE" ]]; then
        fail "Remote rclone '$REMOTE_NAME' belum dikonfigurasi. Backup lokal tetap tersimpan di $BACKUP_DIR."
    fi
    if [[ "$REMOTE_TYPE" != "crypt" && "$ALLOW_UNENCRYPTED_REMOTE" != "1" ]]; then
        fail "Remote rclone '$REMOTE_NAME' bukan bertipe crypt (tipe: '$REMOTE_TYPE'). Upload dibatalkan demi keamanan enkripsi."
    fi

    log "Mengunggah backup terenkripsi ke $RCLONE_REMOTE (tipe=${REMOTE_TYPE})..."
    upload_and_verify "$DB_FILE"
    upload_and_verify "$STORAGE_FILE"
    upload_and_verify "$MANIFEST_FILE"

    # -----------------------------------------------------------------------
    # 6. Retensi remote (hanya berjalan setelah upload & verifikasi sukses)
    # -----------------------------------------------------------------------
    log "Menerapkan retensi remote (>${REMOTE_RETENTION_DAYS} hari, minimal simpan ${MIN_REMOTE_BACKUPS} set terbaru)..."
    NOW_EPOCH="$(date +%s)"
    REMOTE_CUTOFF_SEC=$((REMOTE_RETENTION_DAYS * 86400))
    REMOTE_RANK=0

    while IFS= read -r ts; do
        [[ -n "$ts" ]] || continue
        REMOTE_RANK=$((REMOTE_RANK + 1))

        if [[ "$ts" == "$TIMESTAMP" ]]; then
            continue
        fi
        if [[ "$REMOTE_RANK" -le "$MIN_REMOTE_BACKUPS" ]]; then
            continue
        fi

        ts_epoch="$(timestamp_to_epoch "$ts" 2>/dev/null || echo "")"
        [[ -n "$ts_epoch" ]] || continue
        age_sec=$((NOW_EPOCH - ts_epoch))

        if [[ "$age_sec" -gt "$REMOTE_CUTOFF_SEC" ]]; then
            log "Menghapus backup remote kedaluwarsa: $ts"
            for f in "database-${ts}.sql.gz" "storage-${ts}.tar.gz" "manifest-${ts}.sha256"; do
                rclone deletefile "${RCLONE_REMOTE%/}/${f}" --ask-password=false 2>/dev/null || true
            done
        fi
    done < <(
        rclone lsf --files-only "$RCLONE_REMOTE" --ask-password=false \
            | sed -nE 's/^database-([0-9]{8}-[0-9]{6})\.sql\.gz$/\1/p' \
            | sort -r
    )
else
    log "SKIP_REMOTE_UPLOAD=1: upload remote & retensi remote dilewati."
fi

# ---------------------------------------------------------------------------
# 7. Retensi lokal (selalu melindungi backup terbaru & minimal MIN_LOCAL_BACKUPS)
# ---------------------------------------------------------------------------
log "Menerapkan retensi lokal (>${LOCAL_RETENTION_DAYS} hari, minimal simpan ${MIN_LOCAL_BACKUPS} set terbaru)..."
NOW_EPOCH="$(date +%s)"
LOCAL_CUTOFF_SEC=$((LOCAL_RETENTION_DAYS * 86400))
LOCAL_RANK=0

while IFS= read -r ts; do
    [[ -n "$ts" ]] || continue
    LOCAL_RANK=$((LOCAL_RANK + 1))

    if [[ "$ts" == "$TIMESTAMP" ]]; then
        continue
    fi
    if [[ "$LOCAL_RANK" -le "$MIN_LOCAL_BACKUPS" ]]; then
        continue
    fi

    ts_epoch="$(timestamp_to_epoch "$ts" 2>/dev/null || echo "")"
    [[ -n "$ts_epoch" ]] || continue
    age_sec=$((NOW_EPOCH - ts_epoch))

    if [[ "$age_sec" -gt "$LOCAL_CUTOFF_SEC" ]]; then
        log "Menghapus backup lokal kedaluwarsa: $ts"
        rm -f \
            "${BACKUP_DIR}/database-${ts}.sql.gz" \
            "${BACKUP_DIR}/storage-${ts}.tar.gz" \
            "${BACKUP_DIR}/manifest-${ts}.sha256"
    fi
done < <(
    find "$BACKUP_DIR" -maxdepth 1 -type f -name 'database-*.sql.gz' -printf '%f\n' \
        | sed -nE 's/^database-([0-9]{8}-[0-9]{6})\.sql\.gz$/\1/p' \
        | sort -r
)

log "Backup selesai sukses untuk timestamp=${TIMESTAMP}."
ls -lh "$DB_FILE" "$STORAGE_FILE" "$MANIFEST_FILE"

#!/bin/bash

# exit setup
set -eo pipefail
# [-e] - immediately exit if any command has a non-zero exit status
# [-x] - all executed commands are printed to the terminal [not secure]
# [-o pipefail] - if any command in a pipeline fails, that return code will be used as the return code of the whole pipeline

if [ "${TZ}" != "${TIME_ZONE}" ]; then
  export TZ="${TIME_ZONE}"
fi

YA_DISK_URL="https://cloud-api.yandex.net/v1/disk"
YA_DISK_ENABLED="${YA_DISK_ENABLED:-true}"
S3_ENABLED="${S3_ENABLED:-false}"

if [ "${S3_ENABLED}" == "true" ]; then
  mcli alias set s3bkp "${S3_ENDPOINT:-https://s3.amazonaws.com}" \
    "${S3_ACCESS_KEY}" "${S3_SECRET_KEY}" --api S3v4 >/dev/null
fi

rm -rf /tmp/.backup.*

if [ "${BACKUP_ASAP_ENABLED}" == "true" ]; then
  if [ -z "${BACKUP_ASAP_TEMPLATE}" ]; then
    export BACKUP_ASAP_TEMPLATE="%Y-%m-%d"
  fi

  echo "backup with [soon as possible mode]..."
  # shellcheck disable=SC2001
  BACKUP_DATE_NEXT_TEMPLATE=$(echo "${BACKUP_ASAP_TEMPLATE}" | sed 's|T| |')
  BACKUP_DATE_NEXT="$(date +"${BACKUP_DATE_NEXT_TEMPLATE}")"
  BACKUP_DATE_FILE="$(date -d "${BACKUP_DATE_NEXT}" +"%Y-%m-%dT%H-%M")"
  echo "  next backup template: ${BACKUP_DATE_NEXT}"

  NEXT_DATE_TIME=$(date -d "${BACKUP_DATE_NEXT}" +"%Y-%m-%dT%H-%M-%S")
  echo "  next date time: ${NEXT_DATE_TIME}"

  CURRENT_DATE_TIME=$(date +"%Y-%m-%dT%H-%M-%S")
  CUR_SEC=$(date +"%s")
  echo "  current date time: ${CURRENT_DATE_TIME}"

  NEXT_SEC=$(date -d "${BACKUP_DATE_NEXT}" +"%s")
  if [ "${CUR_SEC}" -lt "${NEXT_SEC}" ]; then
    echo "  next backup date time is in the future, skip..."
    exit 0
  fi
fi

BACKUP_DATE=$(date +"%Y-%m-%dT%H-%M")
if [ "${BACKUP_ASAP_ENABLED}" == "true" ]; then
  BACKUP_DATE="${BACKUP_DATE_FILE}"
fi

UPLOAD_FILE="${BACKUP_PREFIX}-${BACKUP_DATE}.tar.lz4"

if [ "${BACKUP_ASAP_ENABLED}" == "true" ]; then
  CURRENT_DATE_TIME=$(date +"%Y-%m-%dT%H-%M-%S")
  echo "backup check: ${CURRENT_DATE_TIME}"
  echo "  path prefix: ${STORAGE_PREFIX}"
  echo "  file: ${UPLOAD_FILE}"

  BACKUP_EXISTS="false"

  if [ "${YA_DISK_ENABLED}" == "true" ]; then
    STORAGE_PREFIX_URI=$(jq -rn --arg X "${STORAGE_PREFIX}" '$X|@uri')
    DISK_ITEMS=$(curl -s -H "Authorization: OAuth ${YA_DISK_TOKEN}" "${YA_DISK_URL}/resources?path=${STORAGE_PREFIX_URI}")
    DISK_ITEMS=$(echo "${DISK_ITEMS}" | jq -r '._embedded.items | map(select(.type=="file")) | .[].path' | sed 's|disk:/||' | { grep -F "${STORAGE_PREFIX}/${BACKUP_PREFIX}-" || true; } | sort)
    if echo "${DISK_ITEMS}" | grep -qFs "${STORAGE_PREFIX}/${UPLOAD_FILE}"; then
      BACKUP_EXISTS="true"
    else
      BACKUP_EXISTS="false"
    fi
  fi

  if [ "${S3_ENABLED}" == "true" ]; then
    S3_ITEMS=$(mcli ls --json "s3bkp/${S3_BUCKET}/${STORAGE_PREFIX}/" 2>/dev/null |
      jq -r 'select(.type=="file") | .key' |
      { grep "^${BACKUP_PREFIX}-" || true; } | sort)
    if echo "${S3_ITEMS}" | grep -qFs "${UPLOAD_FILE}"; then
      if [ "${YA_DISK_ENABLED}" != "true" ] || [ "${BACKUP_EXISTS}" == "true" ]; then
        BACKUP_EXISTS="true"
      fi
    else
      BACKUP_EXISTS="false"
    fi
  fi

  if [ "${BACKUP_EXISTS}" == "true" ]; then
    echo "  backup file already exists, skip..."
    exit 0
  fi
fi

TEMP_DATE_TIME_FILE=$(mktemp /tmp/.backup.date.XXXXXX)
TEMP_BACKUP_FILE=$(mktemp /tmp/.backup.XXXXXX)
TEMP_BACKUP_LZ4_FILE=$(mktemp /tmp/.backup.XXXXXX)

cleanup() {
  echo "cleanup temp files, exit..."
  rm -rf /tmp/.backup.*
}
trap 'cleanup' EXIT

BACKUP_FOLDERS=(
  ".alias"
  ".appimage"
  ".bun/bin"
  ".bash_aliases"
  ".bashrc"
  ".docker/cli-plugins"
  ".flutter"
  ".local/bin"
  ".n"
  ".npmrc"
  ".oh-my-zsh"
  ".ssh"
  ".terraformrc"
  ".tofurc"
  ".vscode"
  ".zshrc"
  "development"
  "Development"
  "Documents"
  "Music"
  "Pictures"
)

BACKUP_EXCLUDES=(
  "node_modules"
  "build"
  "dist"
  "target/debug"
  "target/release"
  ".mobile-prototype-runtime"
  ".e2e-runtime"
  "kiri/guest/out"
  ".terraform"
  "cache"
  "sock"
  "ctl.sock"
)

if [ -n "${BACKUP_EXCLUDES_EXTRA}" ]; then
  read -ra EXCLUDES_EXTRA <<<"${BACKUP_EXCLUDES_EXTRA}"
  BACKUP_EXCLUDES+=("${EXCLUDES_EXTRA[@]}")
fi

CURRENT_DATE_TIME=$(date +"%Y-%m-%dT%H-%M-%S")
echo "backup start: ${CURRENT_DATE_TIME}"

echo ""
echo "excludes:"

BACKUP_EXCLUDE=""
for EXCLUDE in "${BACKUP_EXCLUDES[@]}"; do
  echo "  exclude: ${EXCLUDE}"
  # shellcheck disable=SC2089
  BACKUP_EXCLUDE="${BACKUP_EXCLUDE} --exclude=${EXCLUDE}"
done

echo ""
echo "backups:"

echo "${CURRENT_DATE_TIME}" >"${TEMP_DATE_TIME_FILE}"
tar --format=gnu -cPf "${TEMP_BACKUP_FILE}.tar" "${TEMP_DATE_TIME_FILE}"

for FOLDER in "${BACKUP_FOLDERS[@]}"; do
  if [ ! -d "/backup/${FOLDER}" ] && [ ! -f "/backup/${FOLDER}" ]; then
    continue
  fi
  echo "  backup: ${FOLDER}"
  # shellcheck disable=SC2086 disable=SC2090
  tar --format=gnu ${BACKUP_EXCLUDE} -rPf "${TEMP_BACKUP_FILE}.tar" "/backup/${FOLDER}"
done

echo ""
echo "  compress archive to lz4..."
lz4 "${TEMP_BACKUP_FILE}.tar" "${TEMP_BACKUP_LZ4_FILE}.lz4"
rm -rf "${TEMP_BACKUP_FILE}.tar"
echo ""

# --- upload ---

if [ "${YA_DISK_ENABLED}" == "true" ]; then
  echo ""
  echo "  upload archive to yandex disk..."
  UPLOAD_URL=$(curl -s -H "Authorization: OAuth ${YA_DISK_TOKEN}" -G "${YA_DISK_URL}/resources/upload" --data-urlencode "path=${STORAGE_PREFIX}/${UPLOAD_FILE}" | jq -r '.href')
  curl "${UPLOAD_URL}" -T "${TEMP_BACKUP_LZ4_FILE}.lz4"
fi

if [ "${S3_ENABLED}" == "true" ]; then
  echo ""
  echo "  upload archive to s3..."
  mcli cp "${TEMP_BACKUP_LZ4_FILE}.lz4" "s3bkp/${S3_BUCKET}/${STORAGE_PREFIX}/${UPLOAD_FILE}"
fi

rm -rf "${TEMP_BACKUP_LZ4_FILE}"

# --- cleanup ---

if [ "${YA_DISK_ENABLED}" == "true" ]; then
  echo "  disk path clear: ${STORAGE_PREFIX}"
  STORAGE_PREFIX_URI=$(jq -rn --arg X "${STORAGE_PREFIX}" '$X|@uri')
  DISK_ITEMS=$(curl -s -H "Authorization: OAuth ${YA_DISK_TOKEN}" "${YA_DISK_URL}/resources?path=${STORAGE_PREFIX_URI}")
  DISK_ITEMS=$(echo "${DISK_ITEMS}" | jq -r '._embedded.items | map(select(.type=="file")) | .[].path' | sed 's|disk:/||' | grep -F "${STORAGE_PREFIX}/${BACKUP_PREFIX}-" | sort)

  DISK_ITEMS_COUNT=$(echo "${DISK_ITEMS}" | wc -l)
  echo "  disk items count: ${DISK_ITEMS_COUNT}"
  echo "  backups safe count: ${BACKUPS_COUNT}"

  DISK_ITEMS_SAFE=$(echo "${DISK_ITEMS}" | tail -n "-${BACKUPS_COUNT}")
  echo "${DISK_ITEMS_SAFE}"

  IFS=$'\n'
  for DISK_ITEM in ${DISK_ITEMS}; do
    if echo "${DISK_ITEMS_SAFE}" | grep -qFs "${DISK_ITEM}"; then
      echo "  safe: ${DISK_ITEM}"
      continue
    fi
    echo "  delete: ${DISK_ITEM}"
    DISK_ITEM_URI=$(jq -rn --arg X "${DISK_ITEM}" '$X|@uri')
    curl -s -H "Authorization: OAuth ${YA_DISK_TOKEN}" -X DELETE "${YA_DISK_URL}/resources?path=${DISK_ITEM_URI}&permanently=true" >/dev/null
  done
  unset IFS
fi

if [ "${S3_ENABLED}" == "true" ]; then
  echo "  s3 path clear: s3://${S3_BUCKET}/${STORAGE_PREFIX}/"
  S3_ITEMS=$(mcli ls --json "s3bkp/${S3_BUCKET}/${STORAGE_PREFIX}/" 2>/dev/null |
    jq -r 'select(.type=="file") | .key' |
    { grep "^${BACKUP_PREFIX}-" || true; } | sort)

  S3_ITEMS_COUNT=$(echo "${S3_ITEMS}" | wc -l)
  echo "  s3 items count: ${S3_ITEMS_COUNT}"
  echo "  backups safe count: ${BACKUPS_COUNT}"

  S3_ITEMS_SAFE=$(echo "${S3_ITEMS}" | tail -n "-${BACKUPS_COUNT}")
  echo "${S3_ITEMS_SAFE}"

  IFS=$'\n'
  for S3_ITEM in ${S3_ITEMS}; do
    if echo "${S3_ITEMS_SAFE}" | grep -qFs "${S3_ITEM}"; then
      echo "  safe: ${S3_ITEM}"
      continue
    fi
    echo "  delete: ${S3_ITEM}"
    mcli rm "s3bkp/${S3_BUCKET}/${STORAGE_PREFIX}/${S3_ITEM}" >/dev/null
  done
  unset IFS
fi

CURRENT_DATE_TIME=$(date +"%Y-%m-%dT%H-%M-%S")
echo "backup end: ${CURRENT_DATE_TIME}"

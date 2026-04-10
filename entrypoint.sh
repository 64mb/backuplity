#!/bin/bash

echo "clean old cron..."
rm -rf /tmp/cron.*
rm -rf /tmp/.backup.*

echo "setup timezone..."
echo "  timezone: ${TIME_ZONE}"
export TZ="${TIME_ZONE}"

if [ "${BACKUP_ASAP_ENABLED}" == "true" ]; then
  echo "override cron config with every hour run..."
  echo "  mode [backup as soon as possible] enabled..."
  export CRON="0 * * * *"
  echo "  cron: ${CRON}"
else
  echo "load cron config from env..."
  echo "  cron: ${CRON}"
fi

CRONTAB=$(echo "{CRON} /bin/bash /backuplity/backup.sh >>/proc/1/fd/1 2>&1" | sed "s|{CRON}|${CRON}|")
echo "${CRONTAB}" | /usr/bin/crontab -

echo "check environment variables..."
if [ -z "${BACKUP_PREFIX}" ]; then
  echo "  env [BACKUP_PREFIX] is not set, exit..."
  exit 1
fi
if [ -z "${STORAGE_PREFIX}" ]; then
  echo "  env [STORAGE_PREFIX] is not set, exit..."
  exit 1
fi

YA_DISK_ENABLED="${YA_DISK_ENABLED:-true}"
S3_ENABLED="${S3_ENABLED:-false}"

if [ "${YA_DISK_ENABLED}" != "true" ] && [ "${S3_ENABLED}" != "true" ]; then
  echo "  no storage enabled: set YA_DISK_ENABLED=true or S3_ENABLED=true, exit..."
  exit 1
fi

if [ "${YA_DISK_ENABLED}" == "true" ]; then
  if [ -z "${YA_DISK_TOKEN}" ]; then
    echo "  env [YA_DISK_TOKEN] is not set, exit..."
    exit 1
  fi
fi

if [ "${S3_ENABLED}" == "true" ]; then
  if [ -z "${S3_BUCKET}" ]; then
    echo "  env [S3_BUCKET] is not set, exit..."
    exit 1
  fi
  if [ -z "${S3_ACCESS_KEY}" ]; then
    echo "  env [S3_ACCESS_KEY] is not set, exit..."
    exit 1
  fi
  if [ -z "${S3_SECRET_KEY}" ]; then
    echo "  env [S3_SECRET_KEY] is not set, exit..."
    exit 1
  fi
fi

# set environment variables from main process to cron
printenv >>/etc/environment
chmod 600 /etc/environment

echo "cron loop..."
CURRENT_DATE_TIME=$(date +"%Y-%m-%dT%H-%M-%S")
echo "  date: ${CURRENT_DATE_TIME}"

terminate() {
  echo "caught SIGTERM signal, exit..."
  kill -TERM "${CHILD_PROCESS}" 2>/dev/null
}
trap terminate SIGTERM

if [ "${BACKUP_ASAP_ENABLED}" == "true" ]; then
  echo "run backup immediately before cron cycle init..."
  echo "  mode [backup as soon as possible] enabled..."
  /backuplity/backup.sh || true
fi

/usr/sbin/crond -f -l 2 &

CHILD_PROCESS="$!"
wait "${CHILD_PROCESS}"

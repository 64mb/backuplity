# 🗄️ backuplity

Docker-based home directory backup tool. Archives selected folders with `tar + lz4` and uploads to **Yandex Disk**, **S3-compatible storage**, or both simultaneously. Old backups are pruned automatically.

---

## ✨ Features

- 📦 Incremental-style archive per run (`tar + lz4`)
- ☁️ Yandex Disk upload via REST API
- 🪣 S3 upload via [minio-client](https://min.io/docs/minio/linux/reference/minio-mc.html) (`mcli`) — works with AWS S3, Yandex Object Storage, Selectel, and any S3-compatible service
- 🔁 Both storages can be active at the same time
- 🧹 Auto-cleanup: keeps the N most recent backups per storage
- ⏰ ASAP mode: runs immediately on container start, deduplicates by time window
- 🚫 Configurable exclude patterns (`node_modules`, `build`, etc.)

---

## 🚀 Quick start

```bash
cp .env.example .env
# fill in the required variables
docker compose up -d
```

---

## ⚙️ Environment variables

### General

| Variable                | Default         | Required | Description                                             |
| ----------------------- | --------------- | -------- | ------------------------------------------------------- |
| `BACKUP_PREFIX`         | `backup`        | ✅        | Prefix for archive filenames                            |
| `BACKUPS_COUNT`         | `7`             | —        | Number of recent backups to keep per storage            |
| `STORAGE_PREFIX`        | —               | ✅        | Destination folder path used in both Yandex Disk and S3 |
| `TIME_ZONE`             | `Europe/Moscow` | —        | Container timezone                                      |
| `CRON`                  | `0 * * * *`     | —        | Cron schedule (ignored when `BACKUP_ASAP_ENABLED=true`) |
| `BACKUP_ASAP_ENABLED`   | `false`         | —        | Run backup immediately on start, then hourly            |
| `BACKUP_ASAP_TEMPLATE`  | `%Y-%m-%d`      | —        | Date template for ASAP deduplication window             |
| `BACKUP_EXCLUDES_EXTRA` | —               | —        | Space-separated extra exclude patterns                  |

### 🟡 Yandex Disk

| Variable          | Default | Required   | Description                     |
| ----------------- | ------- | ---------- | ------------------------------- |
| `YA_DISK_ENABLED` | `true`  | —          | Enable Yandex Disk uploads      |
| `YA_DISK_TOKEN`   | —       | if enabled | OAuth token for Yandex Disk API |

### 🪣 S3

| Variable        | Default | Required   | Description                                                  |
| --------------- | ------- | ---------- | ------------------------------------------------------------ |
| `S3_ENABLED`    | `false` | —          | Enable S3 uploads                                            |
| `S3_BUCKET`     | —       | if enabled | Bucket name                                                  |
| `S3_ENDPOINT`   | AWS     | —          | Custom endpoint URL (e.g. `https://storage.yandexcloud.net`) |
| `S3_ACCESS_KEY` | —       | if enabled | Access key ID                                                |
| `S3_SECRET_KEY` | —       | if enabled | Secret access key                                            |

---

## 📁 What gets backed up

Configured in `backup.sh` → `BACKUP_FOLDERS`:

```
.alias  .appimage  .bun/bin  .bash_aliases  .bashrc
.docker/cli-plugins  .flutter  .local/bin  .n  .npmrc
.oh-my-zsh  .ssh  .terraformrc  .tofurc  .vscode  .zshrc
development  Development  Documents  Music  Pictures
```

### 🚫 Built-in excludes

`node_modules` · `build` · `dist` · `target/debug` · `target/release` · `.mobile-prototype-runtime` · `.e2e-runtime` · `kiri/guest/out` · `.terraform` · `cache` · `sock` · `ctl.sock`

Extra excludes can be added via `BACKUP_EXCLUDES_EXTRA`.

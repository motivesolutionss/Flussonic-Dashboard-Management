# Flussonic Customer Dashboard 1.3

This package is a portable copy of the working dashboard. It includes the customer
records, the administrator account database, category mappings, current stream
inventory, and one-click deployment scripts.

Existing browser login sessions are removed from the portable database. User accounts
and password hashes remain intact.

## New in 1.3

Every row under **Allowed Channel Categories** has independent download buttons:

- **HLS M3U**
- **MPEG-TS M3U**
- **CSV**

The server rechecks the selected customer's permissions before generating a category
file. The category name from the browser is never trusted on its own.

## Upgrade the current server

Extract the package on the current machine and run:

```bash
cd flussonic-live-dashboard-v1.3
sudo ./upgrade_existing.sh
```

Default current project path:

```text
/root/flussonic-live-dashboard
```

Override it when necessary:

```bash
sudo TARGET_DIR=/another/path APP_PORT=8090 ./upgrade_existing.sh
```

The script creates a timestamped backup, preserves `.env`, `customers.json`,
`channel_categories.json`, and `data/`, runs tests, restarts the dashboard, and checks
`/health`.

## Install on another Ubuntu/Debian server

```bash
tar -xzf flussonic-live-dashboard-v1.3-portable.tar.gz
cd flussonic-live-dashboard-v1.3
sudo ./install.sh
```

The installer asks for:

- dashboard port
- Flussonic API URL
- Flussonic `view_auth` username and password
- public playback URL used in playlists
- Flussonic configuration path
- whether secure cookies are enabled

Optional Flussonic stream-control environment values:

- `FLUSSONIC_STREAM_RESTART_PATH`
- `FLUSSONIC_STREAM_RESTART_METHOD`
- `FLUSSONIC_STREAM_STOP_PATH`
- `FLUSSONIC_STREAM_STOP_METHOD`
- `FLUSSONIC_STREAM_START_PATH`
- `FLUSSONIC_STREAM_START_METHOD`

The dashboard uses these only for the per-channel reload action. They are not
required for read-only monitoring. If the direct restart endpoint is absent,
configure stop and start endpoints instead.

Default install path and service:

```text
/opt/flussonic-live-dashboard
flussonic-dashboard.service
```

### Non-interactive installation

```bash
sudo \
  NON_INTERACTIVE=1 \
  FLUSSONIC_PASSWORD='YOUR_VIEW_AUTH_PASSWORD' \
  FLUSSONIC_URL='http://127.0.0.1:8080' \
  FLUSSONIC_USER='dashboard_view' \
  PUBLIC_STREAM_BASE_URL='http://NEW-SERVER-IP:8080' \
  ./install.sh
```

Optional overrides include `INSTALL_DIR`, `SERVICE_NAME`, `APP_PORT`,
`FLUSSONIC_CONFIG_FILE`, and `COOKIE_SECURE`.

## Service commands

```bash
sudo systemctl status flussonic-dashboard
sudo systemctl restart flussonic-dashboard
sudo journalctl -u flussonic-dashboard -f
```

## Back up an installed server

```bash
sudo /opt/flussonic-live-dashboard/backup.sh
```

## Update an installed server from a newer package

```bash
sudo ./update.sh
```

Application data and local environment settings are preserved.

## Reset the dashboard administrator password

```bash
cd /opt/flussonic-live-dashboard
sudo ./manage_users.py list
sudo ./manage_users.py reset-password ADMIN_USERNAME
sudo systemctl restart flussonic-dashboard
```

## Security

This private package contains customer tokens and password hashes. Store it securely and
do not publish it. The Flussonic API password is deliberately not embedded; it is entered
during installation and saved in `.env` with mode `0600`.

For Internet access, place the dashboard behind HTTPS and set:

```ini
COOKIE_SECURE=true
```

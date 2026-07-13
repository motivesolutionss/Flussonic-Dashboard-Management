# Update to v1.3

Version 1.3 adds category-specific playlist downloads. Every category row now has:

- HLS M3U
- MPEG-TS M3U
- CSV

The server validates the requested category against the selected customer's resolved
categories and then intersects it with that customer's allowed channels. A crafted URL
cannot download another category or channels outside the account.

## Recommended update

Extract the v1.3 package and run:

```bash
sudo ./upgrade_existing.sh
```

The script backs up the current application, preserves `.env`, `customers.json`,
`channel_categories.json`, and `data/`, checks Python syntax, restarts the service or
current port-8090 process, and runs a health check.

## Manual update

```bash
cd /root/flussonic-live-dashboard
cp app.py app.py.before-v1.3
# Copy the new app.py into this directory.
python3 -m py_compile app.py manage_users.py
sudo systemctl restart flussonic-dashboard
```

After restart, refresh the browser and use the new buttons in **Allowed Channel
Categories**.

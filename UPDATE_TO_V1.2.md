# Update an existing v1.1 installation to v1.2

Version 1.2 removes browser HTTP Basic Authentication and adds private user accounts.
A normal customer can see only the customer profile linked to their approved account.

## 1. Back up

```bash
cd /root/flussonic-live-dashboard
cp app.py app.py.v1.1.backup
cp .env .env.v1.1.backup
cp -a data data.v1.1.backup
```

## 2. Copy the update files

Copy the new `app.py`, `manage_users.py`, and documentation into the existing directory.
Do not replace `customers.json`, `channel_categories.json`, or `.env`.

## 3. Add authentication settings to `.env`

The existing `DASHBOARD_USER` and `DASHBOARD_PASSWORD` are accepted as one-time
bootstrap aliases, but the new names are recommended:

```ini
ADMIN_USERNAME=admin
ADMIN_PASSWORD='use-a-new-long-random-password'
SELF_REGISTRATION_ENABLED=true
REGISTRATION_REQUIRES_APPROVAL=true
REGISTRATION_INVITE_CODE=
PASSWORD_MIN_LENGTH=12
SESSION_HOURS=12
COOKIE_SECURE=false
```

Use `COOKIE_SECURE=false` while accessing `http://10.20.30.5:8090` directly.
After placing the dashboard behind HTTPS, change it to `true`.

## 4. Restart

```bash
cd /root/flussonic-live-dashboard
python3 -m py_compile app.py manage_users.py
systemctl restart flussonic-dashboard
systemctl status flussonic-dashboard --no-pager
journalctl -u flussonic-dashboard -n 60 --no-pager
```

On the first start, the administrator account is created in SQLite. The old browser
Basic Auth prompt will no longer appear. Open:

```text
http://10.20.30.5:8090/login
```

## 5. Registration and approval flow

1. Customer opens `/register`.
2. Customer chooses a separate username/password and enters their customer token once.
3. The account stays `pending`.
4. Administrator signs in and opens **User Management**.
5. Administrator approves the request.
6. Customer signs in and sees only their own dashboard.

The token is masked in the dashboard. The raw token is still embedded in the customer's
own HLS/MPEG-TS/DASH links because playback requires it.

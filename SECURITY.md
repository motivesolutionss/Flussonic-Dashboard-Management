# Security notes

## Account isolation

- Playback tokens are not login passwords.
- Customers authenticate with separate usernames and password hashes.
- New registrations are pending until an administrator approves them.
- A normal account is linked to one customer reference and cannot select or query other customers.
- Customer-list API responses do not contain raw playback tokens.
- The dashboard displays only a masked token.

## Password and session storage

- Passwords are hashed using Python `hashlib.scrypt` with a unique random salt.
- Session cookies are random, `HttpOnly`, and `SameSite=Strict`.
- Only a SHA-256 digest of each session token is stored in SQLite.
- Administrative write actions require a CSRF token.
- Login and registration requests have basic per-IP rate limits.

## HTTPS

Direct HTTP on port 8090 does not encrypt usernames, passwords, cookies, or generated
playback links on the network. For Internet access, put the service behind an HTTPS
reverse proxy or VPN and set:

```ini
COOKIE_SECURE=true
```

Do not enable `COOKIE_SECURE=true` while accessing the dashboard only by plain HTTP,
because the browser will not send the secure session cookie.

## Bootstrap administrator

`ADMIN_USERNAME` and `ADMIN_PASSWORD` create the first administrator only when no admin
exists in the database. After the first successful start, the password is stored only as
a hash. You can remove `ADMIN_PASSWORD` from `.env` after confirming the admin login,
provided the database is backed up.

Use `manage_users.py` for password resets and emergency account administration.

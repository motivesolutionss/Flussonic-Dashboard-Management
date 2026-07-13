# Motive Solutions Pvt. Ltd. Customer Dashboard — Full Package

This ZIP contains the complete dashboard project with every update completed so far.

## Included functionality

- Customer and administrator login
- Flussonic API monitoring through `view_auth`
- Customer token/category resolution
- Full-list HLS M3U, MPEG-TS M3U and CSV downloads
- Per-category HLS M3U, MPEG-TS M3U and CSV downloads
- Category permission checks on download routes
- Active connections, active channels, unused channels and newly added streams
- User Management page
- Motive Solutions Pvt. Ltd. Customer Dashboard branding
- Mapping Source column removed
- Explicit 584-channel category mapping
- Binding-safe operation: the dashboard does not rewrite Flussonic playback rules
- Fresh installation, upgrade, backup and uninstall scripts
- Unit tests and mapping integrity tests

## Current 584-channel mapping

| Category | Channels |
|---|---:|
| Afghan | 8 |
| Bangla | 58 |
| Indian_HD | 88 |
| Indian_SD | 120 |
| Kanada | 20 |
| Malayalam | 42 |
| Nepali | 6 |
| Pakistani | 93 |
| Persian | 2 |
| Punjabi | 17 |
| RD_USA | 14 |
| Tamil | 74 |
| Telugu | 42 |
| **Total** | **584** |

For token `aGeuNOgsH21`, the uploaded reference configuration grants 12
categories and 570 channels; RD_USA is excluded for that token.

## Fresh installation

```bash
unzip motive-flussonic-dashboard-v1.3.2-full.zip
cd motive-flussonic-dashboard-v1.3.2-full
sudo ./install.sh
```

Use:

- Dashboard port: `8090`
- Internal Flussonic API: `http://127.0.0.1:8080`
- Public playback URL: your public Flussonic address
- Config file: `/etc/flussonic/flussonic.conf`

## Upgrade an existing `/opt/flussonic-live-dashboard` installation

```bash
sudo ./upgrade_existing.sh
```

## Apply only the current mapping

```bash
sudo ./apply_584_mapping_to_existing_server.sh
```

## Important binding guarantee

The supplied dashboard installers do not edit or restart Flussonic and do not
replace this kind of playback authorization rule:

```conf
on_play http://127.0.0.1:8091/auth session_keys=ip,name,proto,token;
```

## Security

The full package contains the portable `customers.json` and SQLite database from
the existing project package. Treat the ZIP as confidential. Rotate credentials
if the package is shared outside the trusted administration team.

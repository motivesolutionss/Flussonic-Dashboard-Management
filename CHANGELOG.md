# Full-package update

- Added the explicit 584-channel category mapping.
- Added expected dashboard statistics and mapping integrity tests.
- Added a safe existing-server mapping installer.
- Updated fresh-install defaults to disable legacy category fallback.
- Updated existing-install upgrade logic for `/opt/flussonic-live-dashboard`.
- Removed the obsolete logo asset.
- Preserved all Flussonic token/IP binding behavior by not editing Flussonic.

# Changelog

## 1.3.0

- Added HLS M3U, MPEG-TS M3U, and CSV buttons to every allowed category row.
- Added secure server-side category filtering for downloads.
- Category download filenames include customer and category names.
- Added explicit category mapping file for Bangla, Indian_HD, Indian_SD, Pakistan, and RD_USA.
- Added portable install, update, uninstall, backup, and current-server upgrade scripts.
- Added category download tests and deployment documentation.
- Portable database copy signs out existing browser sessions while preserving accounts.

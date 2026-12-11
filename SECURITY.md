# Security Policy

## Supported versions

| Version | Supported |
| ------- | --------- |
| 1.0.x   | Yes       |
| < 1.0   | No        |

## Reporting a vulnerability

Do not open a public issue with exploit details, credentials, cookies, or private links. Use GitHub's private vulnerability reporting on this repository (Security → Report a vulnerability) if enabled; otherwise open an issue asking for a private contact channel, with no sensitive details, and the maintainer will follow up.

In the private report include: affected version, operating system and version, reproduction steps, and observed impact. Redact private links, cookies and logs.

## Notes

- Settings, queue and history are stored locally; Jazb has no server. Cookies stay on your machine.
- App updates are fetched from this repository's GitHub Releases and verified by SHA-512 against `latest.yml`. The app is not Authenticode-signed; see `UPDATE-AR.md`.

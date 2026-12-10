# Security Policy

## Supported versions

| Version | Supported |
| ------- | --------- |
| 1.0.x   | Yes       |
| < 1.0   | No        |

## Reporting a vulnerability

Please do **not** open a public issue with exploit details, credentials, cookies, or private links.

- Preferred: use GitHub's private vulnerability reporting on this repository (Security → Report a vulnerability), if enabled.
- Otherwise, open a regular issue that only says you have a security report and asks for a private contact channel — without any sensitive details — and the maintainer (Bakr Fayez, [@BakrFayez](https://github.com/BakrFayez)) will follow up.

Include, in the private report: the affected version, your Windows version, steps to reproduce, and the impact you observed. Redact private links, cookies and logs before sharing anything.

## Scope notes

- Jazb stores its settings, queue and history locally and has no server of its own; cookies you choose to use stay on your machine and are never uploaded to a Jazb server.
- Application updates are fetched from this repository's GitHub Releases and verified by SHA-512 against `latest.yml` before install. The app is not Authenticode-signed; see `UPDATE-AR.md` for the update security model and its limits.
- Download only content you are authorized to save. Jazb does not bypass DRM or access controls.

---

<div dir="rtl">

## الإبلاغ عن ثغرة

لا تفتح بلاغًا عامًا فيه تفاصيل استغلال أو بيانات اعتماد أو كوكيز أو روابط خاصة. استخدم الإبلاغ الخاص عن الثغرات في GitHub إن كان مفعّلًا، أو افتح بلاغًا يطلب قناة تواصل خاصة دون أي تفاصيل حساسة. اذكر في التقرير الخاص: إصدار التطبيق وإصدار ويندوز وخطوات الإعادة والأثر، مع تنقيح الروابط والكوكيز والسجلات قبل المشاركة.

</div>

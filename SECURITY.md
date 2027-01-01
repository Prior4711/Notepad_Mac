# Security Policy

## Supported versions

Security fixes are provided for the latest release (currently 0.4.x).

## Reporting a vulnerability

Please do not open a public issue for security-sensitive reports.
Use GitHub's private vulnerability reporting ("Report a vulnerability" under
the Security tab) or contact the maintainer privately. Include the affected
version, macOS version, reproduction steps, and potential impact.

Please avoid including real credentials; FTP/SFTP passwords and SSH keys are
stored outside the repository in the application support directory.

## Hardening (0.3.x / 0.4.0)

- Update feed/package URLs require HTTPS; the manifest needs a valid `sha256`
  and downloaded packages are verified before they are shown.
- UDL XML import rejects `DOCTYPE`/`ENTITY`; XML parsing never resolves external
  entities or DTDs.
- Run dialog variables are shell-escaped according to quoting context; shell
  auto tasks pass paths as positional parameters instead of interpolating them.
- Tab-transfer notifications require a per-instance token; transfer payloads and
  the window registry are private `0600` files inside `0700` directories and are
  validated before use/deletion.
- Sensitive files (FTP credentials, recovery snapshots, transfer payloads,
  registry) are created with `0600` from the start; recovery directories use
  `0700`.
- Recovery manifests, session data from `NSUserDefaults`, and DAP responses are
  type-checked and normalized before use.
- Plugins are native code loaded with `dlopen` from the app's
  `Contents/PlugIns` folder and the user's `NppMac/plugins` folder only.
  By design they run with the app's full privileges (like Notepad++ plugins
  on Windows); only install plugins from trusted sources.

Details and test switches are documented in `docs/en/DEVELOPER_GUIDE.md` and
`docs/en/TESTS.md` (German: `docs/de/`).

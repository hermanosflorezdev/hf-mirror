**English** · [Español](SECURITY.es.md)

# Security policy

## Supported versions

Only the latest version published in [Releases](../../releases/latest) receives security fixes.

## How to report a vulnerability

**Do not open a public *issue*.** Email us at **contacto@hermanosflorez.com** with the subject `Seguridad HF Mirror` and include:

- What you found and what its impact is.
- The steps to reproduce it (a proof of concept if you have one).
- The HF Mirror version, the Windows version and, if relevant, the Android version.

You can also use this repository's **Security → Report a vulnerability** (GitHub private advisory).

We will confirm that we received your report within **5 business days** and keep you updated while we fix it. When we publish the fix, we will credit you in the release notes if you wish.

## What we are especially interested in

- Any way to make HF Mirror send network requests other than the update `version.json`.
- Update verification: the installer's SHA-256 and the allowed domain (`hermanosflorez.com`).
- Running commands on the phone or the PC through file names, paths or clipboard text (injection into `adb shell`).
- Handling of malformed data in the scrcpy and ADB protocols.
- The clipboard: text marked as private by password managers must not be sent automatically.

## Out of scope

- Anything that requires USB debugging to already be authorized for that PC: by design, ADB gives broad access to the phone.
- Vulnerabilities in scrcpy, FFmpeg or platform-tools. Report them to those projects, and let us know if we need to update the version we use.
- The "Windows protected your PC" warning caused by the unsigned installer.

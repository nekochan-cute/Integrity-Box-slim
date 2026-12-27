# Integrity Box Slim

A stripped-down [Integrity Box](https://github.com/MeowDump/Integrity-Box).

It is based on the upstream [PlayIntegrityFork](https://github.com/osm0sis/PlayIntegrityFork) by osm0sis (included as a submodule) plus a few small scripts that set up the Tricky Store keybox and target list. The module ID is still `playintegrityfix`, so it installs over Integrity Box or PIF.

## Requirements

- Magisk, KernelSU or APatch
- Zygisk (built into Magisk, or Zygisk Next etc.)
- [Tricky Store OSS](https://github.com/beakthoven/TrickyStoreOSS) or a compatible module
- For the WebUI's "Use Device RKP" button: a ROM with Device RKP (DuckRkp) and a device whose RKP provisioning is accepted by Google

## Usage

Flash the zip, reboot, then press the module's Action button. The action:

1. downloads the Integrity Box keybox to `/data/adb/tricky_store/keybox.xml`
2. writes `/data/adb/tricky_store/target.txt` (Google apps, key attestation apps and all user apps)
3. runs PIF's `autopif4.sh`, which fetches a Pixel Canary fingerprint
4. applies the integrity setup below and restarts Play Services and the Play Store

On KernelSU and APatch the Action dialog closes 5 seconds after it finishes.

Nothing is downloaded during installation. No fingerprint is bundled, so spoofing starts after the first Action.

An existing `custom.pif.prop` from Integrity Box is kept; its `spoofPixel` and `spoofApps` entries are removed since upstream PIF does not use them. A legacy `custom.pif.json` is converted with upstream PIF's migration script when Tricky Store is active, with the original saved as `custom.pif.json.bak`.

## Integrity setup

Installation, Action and the post-boot service apply the same setup:

- Disable a conflicting ROM PIF profile stored in the owner user's `Settings.Secure.spoof_pif_config`. The original is saved in `/data/adb/Box-Brain/rom-pif-config`. `skippersistprop` opts out of this, and scripts-only mode leaves ROM spoofing alone.
- Set `spoofProvider=0` when Tricky Store is enabled and a keybox is present, so PIF does not replace the Keystore provider needed for hardware attestation. Other PIF options are preserved.
- Create a missing `security_patch.txt` using the fingerprint's patch date. Tricky Store OSS and compatible TEE simulators also get the upstream `[com.google.android.gms]` / `system=no` default.
- Keep global patch dates aligned after Action, even if data directories from a removed OMK or TEE-SIM installation remain. Existing `all=device_default` and per-package patch overrides are preserved.

The boot service restarts DroidGuard and the Play Store only if this setup changed a setting. It does not clear app data or download anything.

## WebUI

KernelSU, APatch and MMRL open it from the module list. On Magisk use [KsuWebUI Standalone](https://github.com/5ec1cff/KsuWebUIStandalone) or MMRL.

It shows the module, fingerprint and keybox state, runs the Action, checks the keybox against Google's revocation list, loads a keybox file from `/sdcard` (which turns on `keep-keybox`), imports the ROM's Google-signed Device RKP keybox when available, generates a self-signed keybox on-device with WebCrypto (not trusted by Google; for testing or software attestation), applies the Hide My Applist config, and edits the options below and `target.txt`.

"Use Device RKP" runs `rkp.sh`. It checks that no keybox was imported in ROM Settings, enables the ROM's Device RKP setting when needed, waits for `/data/system/duck_rkp.xml` (up to two minutes), and loads that keybox into `/data/adb/tricky_store/keybox.xml`. The keybox comes from the ROM's RKP provisioning and requires that ROM and the device's hardware provisioning, so it is not generated offline and is not available on ROMs without Device RKP.

The page is available in English and Japanese. It follows the system language by default; the selector in the header overrides it.

The Action, the revocation check, Device RKP import, keybox generation and the HMA config run through the manager's `ksu.spawn`, so the page stays responsive and the Action log is shown while it runs. Other controls are disabled until the Action finishes. Managers without `ksu.spawn` fall back to `ksu.exec`, which blocks the page until the command ends.

## Daily auto update

The "Daily auto update" option (`/data/adb/Box-Brain/auto-update`) starts `autoupdate.sh` at boot, or right away when it is turned on in the WebUI. It runs the Action with `--auto` once a day, retrying hourly after a failure, and stops when the option is turned off.

- The keybox is downloaded as usual unless `keep-keybox` is set.
- The fingerprint is only replaced when a newer Pixel Canary build is out, so a random Pixel is not picked again every day.
- Play Services and the Play Store are restarted only when the keybox, fingerprint or integrity setup changed.

The last successful update, including a manual Action, is stored in `last-update` and shown in the WebUI. The output of the last automatic run is kept in `auto-update.log`.

## Hide My Applist

`hma-config.json` is Integrity Box's Hide My Applist config (Meow Blacklist v10.1 / Meow Whitelist v10.1 templates). The WebUI's "Apply HMA config" runs `hma.sh`, which picks the first installed app of HMA-OSS (`org.frknkrc44.hma_oss`), `com.google.android.hmal` and Hide My Applist (`com.tsng.hidemyapplist`):

- Hide My Applist and `com.google.android.hmal` load `files/config.json` from their app data on launch and sync it to their service. The script writes the config there, launches the app and waits until the app has rewritten the file. If it does not, the previous config is restored.
- HMA-OSS keeps the config in its service directory `/data/misc/hide_my_applist_*`. The service reads it on boot, so the config applies after a reboot; long-pressing the status card in HMA-OSS reloads it right away.

The current config is first saved as `/data/adb/HMA/config_<date>.json`, which is kept on uninstall. The new config is written into the existing file so it keeps its owner and SELinux label. If no HMA app is installed, the HMA-OSS releases page is opened. HMA itself still has to be enabled in LSPosed.

## Options

Files in `/data/adb/Box-Brain`:

- `keep-keybox`: do not download the keybox
- `auto-update`: update the keybox and fingerprint daily, see above
- `blacklist.txt`: package names to leave out of `target.txt`, one per line
- `hash.txt`: VBMeta digest (SHA-256) to set as `ro.boot.vbmeta.digest` on boot
- `NoLineageProp`: delete properties with `lineage` in their name on boot
- `zygisk`: switch to PIF's scripts-only mode on the next install

If `/data/adb/tricky_store/tee_status` contains `teeBroken=true`, every `target.txt` entry gets a `!` suffix.

PIF settings (`custom.pif.prop`, `skipaddprop`, `skipmatchdevice`, `skipdelprop`, `skippersistprop`, ...) otherwise work as described in the [PlayIntegrityFork README](https://github.com/osm0sis/PlayIntegrityFork#readme). The integrity setup reapplies `spoofProvider=0` while Tricky Store and a keybox are active.

The first `keybox.xml` and `target.txt` that get replaced are saved as `.bak` and restored on uninstall, together with removing `/data/adb/Box-Brain`. A saved ROM PIF profile is restored only if the ROM setting is still empty; a newer user-selected profile is not overwritten.

## Differences from Integrity Box

- Upstream PlayIntegrityFork instead of the MeowDump fork, so no `spoofPixel`, per-app spoofing or pause switch
- A single-page WebUI instead of the 24-page one, no images or install animation, and only English and Japanese
- No Telegram link opened on install, no removal of other modules
- No DNS changes, direct IP downloads or `setenforce 0` while fetching the keybox or applying the HMA config
- No forced `system.prop`, root manager file mover or TWRP folder renamer, and no background process unless the daily auto update is turned on
- No `updateJson`, so root managers do not offer the full Integrity Box as an update

## Building

```sh
git submodule update --init --recursive
sh build.sh --gradle
```

Needs JDK 21 and the Android SDK. The zip is written to `out/`. GitHub Actions builds the same way.

Pushing a tag named after `module.prop`'s version (for example `v45-slim.2`) builds the zip on GitHub Actions and publishes it as a GitHub release, using that version's entry below as the release notes.

## Changes

### v45-slim.4

- Added a WebUI "Use Device RKP" button that imports the ROM's Google-signed Device RKP keybox, enabling Device RKP and waiting for provisioning when needed. This requires the ROM's Device RKP support and Google accepting the device's RKP provisioning.
- Added a WebUI "Generate keybox" button that creates a self-signed ECDSA/RSA keybox on-device with WebCrypto and loads it, backing up the previous keybox. The certificates are not Google-trusted, so this is for testing or software attestation.
- Updated the bundled PlayIntegrityFork to the upstream v19 base while keeping the `playintegrityfix` module ID, and added the `skipaddprop` switch and upstream autopif4, migration and cleanup fixes.
- Applied Integrity Box's keybox validation (SEC1 EC private key and a certificate chain of at least three entries) to downloaded and loaded keyboxes, and updated the bundled Hide My Applist config to v10.1.

### v45-slim.3

- Added an optional daily auto update of the keybox and fingerprint.
- Added a Japanese WebUI with a language selector.
- Removed the PIF Advanced Settings from the WebUI.
- Shortened the Action dialog wait from 20 to 5 seconds.

### v45-slim.2

- Added Integrity Box's Hide My Applist config with an "Apply HMA config" WebUI button that also supports Hide My Applist (`com.tsng.hidemyapplist`).
- Kept the WebUI responsive while the Action, the revocation check and the HMA config run, showing the Action log live.

### v45-slim.1

- Fixed Keep keybox appearing enabled when all option flags are absent.
- Prevented ROM PIF profiles and Keystore provider replacement from interfering with Tricky Store.
- Restored missing attestation patch configuration and kept global dates updated despite leftover OMK/TEE-SIM directories.

## Credits

- [MeowDump](https://github.com/MeowDump) for Integrity Box
- [osm0sis](https://github.com/osm0sis) and chiteroman for PlayIntegrityFork

Licensed under GPL-3.0.

# ScanSnap + Paperless for Omarchy

One-button document scanning from the Omarchy bar for Fujitsu ScanSnap and fi-series
scanners, with the clean-up ScanSnap Manager does on Windows:

- duplex scanning; blank pages are kept unless Skip blank pages is on
- deskew, crop to the paper, despeckle
- automatic colour: pages without colour are stored as grey
- auto-rotation of pages fed upside down or sideways
- one searchable PDF per batch (OCR with tesseract), named like ScanSnap Manager
  (`YYYY_MM_DD_HH_MM_SS.pdf`)
- optional upload of each finished PDF to a Paperless-ngx server (off by default)
- optional capture of the scanner's hardware Scan button (off by default)

The panel has a **Scan** button with sides, colour and quality choices, and your most
recent scans with thumbnails: click one to open it, or edit its pages in
[PDF Arranger](https://github.com/pdfarranger/pdfarranger) (handy for deleting
bleed-through pages). The trash button moves a scan to the desktop Trash, after a
confirmation. Middle-click the bar icon to scan straight away. Right-click the
bar icon, or use the pop-out button in the panel, to open the same controls in
a standalone window. Closing that window does not stop a scan that is already
running. Left-click still opens the bar dropdown. With **Scan button starts scan**
turned on, the physical Scan button on a ScanSnap starts the same scan while the
scanner is found and ready, including when the panel is closed.

## Requirements

```
sudo pacman -S sane imagemagick tesseract tesseract-data-eng poppler
sudo pacman -S pdfarranger   # optional, for the Edit button
sudo pacman -S curl jq       # needed only if you turn on Paperless upload
```

The scanner must show up in `scanimage -L` as a `fujitsu:` device. The ScanSnap S1500
works with SANE's built-in `fujitsu` backend; no firmware or extra driver is needed.

## Install

This fork uses its own plugin id, `io.github.negdb.scansnap-paperless`, so it
can sit beside Todd A. Wood's original ScanSnap plugin
(`io.github.tawman.scansnap`).

```bash
omarchy plugin add https://github.com/negDb/omarchy-scansnap-paperless.git --enable
```

## Migrating from io.github.tawman.scansnap

Settings live on the bar widget id. After you switch plugins, re-apply them
with the new id. Your scans and the token file are left in place.

```bash
omarchy plugin remove io.github.tawman.scansnap
omarchy plugin add https://github.com/negDb/omarchy-scansnap-paperless.git --enable
```

Then set the keys you care about:

```bash
omarchy bar set io.github.negdb.scansnap-paperless outputDir ~/Documents/ScanSnap
omarchy bar set io.github.negdb.scansnap-paperless sides "Both sides"
omarchy bar set io.github.negdb.scansnap-paperless color Auto
omarchy bar set io.github.negdb.scansnap-paperless resolution "300 dpi"
omarchy bar set io.github.negdb.scansnap-paperless afterScan "Open in viewer"
omarchy bar set io.github.negdb.scansnap-paperless ocrLanguage eng
omarchy bar set io.github.negdb.scansnap-paperless recentCount 6
omarchy bar set io.github.negdb.scansnap-paperless paperlessUrl https://paperless.example.com
omarchy bar set io.github.negdb.scansnap-paperless paperlessTokenFile ~/.config/scansnap/paperless-token
omarchy bar set io.github.negdb.scansnap-paperless paperlessTags Inbox
omarchy bar set io.github.negdb.scansnap-paperless paperlessCorrespondent ""
omarchy bar set io.github.negdb.scansnap-paperless paperlessDocumentType ""
omarchy bar set io.github.negdb.scansnap-paperless paperlessAfterUpload "Archive to sent folder"
omarchy bar set io.github.negdb.scansnap-paperless paperlessEnabled On
```

Setting keys: `outputDir`, `sides`, `color`, `resolution`, `afterScan`,
`ocrLanguage`, `recentCount`, `paperlessEnabled`, `paperlessUrl`,
`paperlessTokenFile`, `paperlessTags`, `paperlessCorrespondent`,
`paperlessDocumentType`, `paperlessAfterUpload`, `paperlessAutoDelete`,
`paperlessAutoClear`, `paperlessClearRetention`, `paperlessClearDuplicates`,
`scanButtonEnabled`, `paperSize`, `multifeed`, `skipBlankPages`.

## Remove

```bash
omarchy plugin remove io.github.negdb.scansnap-paperless
```

Removing the plugin leaves your scans and the thumbnail cache (`~/.cache/scansnap`) in place.

## Settings

| Setting | Default |
|---|---|
| Save scans to | `~/Documents/ScanSnap` |
| Default sides | Both sides |
| Default colour | Auto |
| Default quality | 300 dpi |
| After a scan | Open in viewer (or PDF Arranger, or nothing) |
| OCR language | `eng` (any tesseract code, e.g. `eng+deu`) |
| Recent scans to show | 6 |
| Upload to Paperless | Off |
| Paperless URL | (empty until you set it) |
| Paperless token file | `~/.config/scansnap/paperless-token` |
| Paperless tags | (empty) |
| Paperless correspondent | (empty) |
| Paperless document type | (empty) |
| After Paperless upload | Archive to sent folder |
| Auto-delete after sending | Off |
| Auto-clear sent folder | Off |
| Keep sent files (days) | 7 days |
| Also clear duplicates folder | Off |
| Scan button starts scan | Off |
| Paper size | Auto |
| Multifeed | Stop |
| Skip blank pages | Off |

Sides, colour and quality chosen in the panel last until the shell restarts; the settings
are the defaults. The panel's THEN choice, paper size, multifeed and skip-blank choices are saved.

If the scans folder is on a separate drive whose top folder belongs to root, the
desktop can't create that drive's Trash folder and the trash button reports an error.
Create it once:

```
sudo install -d -m 700 -o $USER -g $USER /mnt/yourdrive/.Trash-$(id -u)
```

## Changing settings

Omarchy keeps these settings in `~/.config/omarchy/shell.json`. The panel sets
"After a scan", paper size, multifeed and skip blank pages itself; change the
others from a terminal:

```
omarchy bar set io.github.negdb.scansnap-paperless outputDir ~/Scans
omarchy bar set io.github.negdb.scansnap-paperless ocrLanguage eng+deu
omarchy bar set io.github.negdb.scansnap-paperless scanButtonEnabled On
omarchy bar set io.github.negdb.scansnap-paperless paperSize Auto
omarchy bar set io.github.negdb.scansnap-paperless multifeed Stop
omarchy bar set io.github.negdb.scansnap-paperless skipBlankPages Off
```

## Privacy and limits

- New scans are saved readable by you only (`600`), and a scans folder the plugin
  creates is private (`700`). Page images while scanning and the thumbnail cache live
  in `~/.cache/scansnap`, also private. Those cache folders must be real folders owned by
  you; a symbolic link or someone else's folder there is refused. Files already in your
  scans folder are left as they are.
- Every helper (scanner, ImageMagick, tesseract, poppler) runs with a time limit, and
  **Cancel** stops them all, not just the script; if anything is still running ten
  seconds later it is killed.
- One scan is limited to 300 pages, 20 minutes in the feeder, 2 minutes of clean-up per
  page, OCR time in proportion to the pages, one hour overall, and 8 GB of temporary
  space (less if the disk is fuller). The space limit holds for the whole job, clean-up and
  OCR included. Raw page images are deleted as each page is done.
- The recent-scans list gives each PDF 10 seconds for its page count and thumbnail,
  30 seconds for the whole list (from the start), and skips both for PDFs over 200 MB.

To change a limit, set the variable in the shell's environment: `SCANSNAP_MAX_PAGES`,
`SCANSNAP_SCAN_SECONDS`, `SCANSNAP_PAGE_SECONDS`, `SCANSNAP_OCR_PAGE_SECONDS`,
`SCANSNAP_TOTAL_SECONDS`, `SCANSNAP_TMP_MB`, `SCANSNAP_PROBE_SECONDS`,
`SCANSNAP_LIST_SECONDS`, `SCANSNAP_THUMB_MAX_MB`.

## Command line

The plugin's engine is the bundled `scansnap` script, which also works on its own, for
example from a keybinding:

```
scansnap -O                 # scan the feeder, open the PDF
scansnap -s -g -n receipt   # front only, greyscale, named receipt.pdf
scansnap -h                 # all options
```

Command-line scans can upload too. The script reads the same plugin settings
when `omarchy` is available. Without the bar, set `SCANSNAP_PAPERLESS=On` and
the `PAPERLESS_URL` / `PAPERLESS_TOKEN_FILE` environment variables (see below).
The panel runs `scansnap -P` and starts the upload itself so it can notify you
from the exit code.

## Paper size and multifeed

The scanner is asked only for options that `scanimage -A` reports for that
device. The option list is cached per device under `~/.cache/scansnap/options`.

On the iX500, with colour, 300 dpi and duplex, the choices produce these
`scanimage` arguments (the script also adds `--format=pnm --batch=… --batch-print`):

| Choice | Extra `scanimage` arguments |
|---|---|
| Paper **Auto** (default) | `--page-width 215.872 --page-height 876.695 -y 876.695 --ald=yes --swcrop=yes` |
| Paper **Letter** | `--page-width 215.872 --page-height 279.364 -y 279.364 --ald=yes --swcrop=yes` |
| Paper **Legal** | `--page-width 215.872 --page-height 355.6 -y 355.6 --ald=yes --swcrop=yes` |
| Multifeed **Stop** (default) | no `--df-action` (same abort-on-double-feed behaviour as before) |
| Multifeed **Continue** | `--df-action Continue --df-thickness=yes --df-length=yes` |
| Multifeed **Off** | `--df-action Continue --df-thickness=no --df-length=no --df-skew=no` |
| Skip blank **Off** (default) | no `--swskip` |
| Skip blank **On** | `--swskip=5` |

Auto raises the page height to the device maximum so legal and other long pages
are not cut off at 11 inches. `--ald=yes` asks the scanner to stop at the real
lower edge. `--swcrop=yes` stays on as a fallback if automatic length detection
leaves extra blank paper. Each PDF page keeps the image size that comes back
from the scanner.

The fujitsu backend leaves double-feed detection at the scanner default until
`--df-action` is set. **Stop** therefore passes no double-feed options.
**Continue** turns detection on and tells the scanner to keep feeding.
**Off** also uses Continue, and turns the thickness and length checks off, so a
page with a removed staple or an uneven length does not abort the batch. If the
backend still reports a jam while Continue or Off is selected, the script
resumes the batch at the next page.

```bash
omarchy bar set io.github.negdb.scansnap-paperless paperSize Auto
omarchy bar set io.github.negdb.scansnap-paperless multifeed Continue
omarchy bar set io.github.negdb.scansnap-paperless skipBlankPages Off
```

## Scan button

This is optional and **off by default**. Turn it on in the panel (**Scan button
starts scan**) or with:

```bash
omarchy bar set io.github.negdb.scansnap-paperless scanButtonEnabled On
```

SANE's `fujitsu` backend exposes the iX500 Scan button as a read-only hardware
sensor, `--scan`. The plugin reads that sensor with `scanimage -A` about once a
second. A press starts the same job as the panel **Scan** button: current sides,
colour, quality, OCR language, after-scan action, and Paperless upload /
auto-delete settings.

The watcher lives in the always-loaded panel controller, so it works with the
dropdown closed, open, or popped out. It runs only while the scanner state is
**Ready to scan** (the green state):

- Scanner not found, missing tools, scan failed, or a scan in progress: polling
  stops completely. No sensor reads and no device opens for the button.
- A scan never starts while a sensor poll still has the device open. The poll
  is stopped first, then `scanimage` scans.
- A press is ignored while a Paperless upload is running.
- The first reading after polling starts only arms the watcher, so a button
  that is still held or latched does not start a second scan. Later presses
  are edge-detected and debounced.
- If a sensor read is slow, the interval backs off to two seconds.
- If the scanner sleeps, the lid closes, or the device disappears, the plugin
  falls back to **Scanner not found** and stops the watcher. While the setting
  is on and the scanner is missing, the plugin rechecks `scanimage -L` every
  15 seconds so the watcher can resume when the scanner returns. That presence
  check does not read the Scan button.

Fujitsu hardware and the SANE backend usually hold a Scan press for a short
time, so a one-second poll can still see a tap. Confirm that on the real iX500.

### Hardware checks

These need a real ScanSnap iX500 (or another `fujitsu:` device that exposes
`--scan`):

1. `scanimage -L` shows `fujitsu:ScanSnap iX500:…`.
2. `scanimage -d 'fujitsu:ScanSnap iX500:…' -A` lists `--scan[=(yes|no)] [no] [hardware]`.
3. Pressing Scan changes that value to `[yes]`, and it returns to `[no]` after release.
4. A short tap is still visible on the next one-second poll.
5. With the setting on and the panel closed, Scan starts a scan using the current panel settings.
6. The same press works with the dropdown open and with the pop-out window open.
7. Closing the lid or letting the scanner sleep changes the state to **Scanner not found** and stops polling (`scanimage -L` no longer lists the device, or the sensor read fails).
8. Opening the lid / waking the scanner brings **Ready to scan** back and polling resumes without opening the panel.
9. A press during a scan is ignored and does not start a second scan.
10. Polling stops before the scan opens the device; the scan itself still completes.
11. If the device stays listed in power-save, confirm whether `--scan` still reports presses or whether the plugin should treat `--power-save` as not ready.

## Paperless-ngx upload

This is optional and **off by default**. When it is off, scanning behaves as
before: one searchable PDF per batch in the output folder, mode 600.

When it is on, the plugin saves the PDF first, then uploads it in the
background through the Paperless REST API (`POST /api/documents/post_document/`
with `Authorization: Token …`). A slow or unreachable server does not hold up
the next scan. Success or failure is shown with a desktop notification.

The token is read from a file. It is never stored in plugin settings, never
passed on a command line, and never written to the log.

### Paperless server

Keep the plugin's text layer:

- `PAPERLESS_OCR_MODE=auto` so Paperless does not OCR plugin scans again.
  Paperless-ngx v3 removed the old `skip` mode; `auto` keeps an existing text
  layer and still OCRs files that have none.
- Prefer `PAPERLESS_ARCHIVE_FILE_GENERATION=always` if you want a PDF/A copy
  while keeping that text.

Create a dedicated low-privilege account; do not reuse a personal or admin token.

1. As a Paperless admin, create a group **`scanners`** with **Add** on
   Document. If you set tags, correspondent, or document type by name, also
   give the group **View** on Tags, Correspondents, or Document Types.
2. Create a user **`scanner`**, active, with no staff or admin rights, and put
   it in `scanners`.
3. Sign in as `scanner` and create an API token under **My Profile → API Auth
   Token**.
4. Save the token on this machine, readable only by you:

```bash
mkdir -p ~/.config/scansnap
install -m 600 /dev/null ~/.config/scansnap/paperless-token
nano ~/.config/scansnap/paperless-token      # paste the token, save
chmod 600 ~/.config/scansnap/paperless-token
```

Documents uploaded through the API are owned by `scanner`. If your other
Paperless users cannot see them, add a Paperless workflow that clears the
owner on API uploads from that user.

### Turn upload on

```bash
omarchy bar set io.github.negdb.scansnap-paperless paperlessUrl https://paperless.example.com
omarchy bar set io.github.negdb.scansnap-paperless paperlessTokenFile ~/.config/scansnap/paperless-token
omarchy bar set io.github.negdb.scansnap-paperless paperlessTags Inbox
omarchy bar set io.github.negdb.scansnap-paperless paperlessCorrespondent ""
omarchy bar set io.github.negdb.scansnap-paperless paperlessDocumentType ""
omarchy bar set io.github.negdb.scansnap-paperless paperlessAfterUpload "Archive to sent folder"
omarchy bar set io.github.negdb.scansnap-paperless paperlessEnabled On
```

Tags, correspondent and document type are names. The uploader looks each name
up and sends the matching id. A name that is missing, or not visible to the
scanner user, is skipped and the file is still uploaded.

Check the setup without scanning:

```bash
~/.config/omarchy/plugins/io.github.negdb.scansnap-paperless/paperless-upload --check
```

### After a successful upload

| Result | Local file |
|---|---|
| Paperless reports consumption SUCCESS | Moved to `sent/` (default), or deleted if auto-delete is on |
| Paperless reports a duplicate | Moved to `duplicates/`, or deleted if auto-delete is on |
| Upload accepted but processing is not confirmed | Archived to `sent/` even if auto-delete is on |
| Upload fails | Left in the scans folder |

Auto-delete removes the local copy only after Paperless reports the
consumption task SUCCESS, or a duplicate already in Paperless. If the wait
times out or processing is not confirmed, the file is archived to `sent/`
instead of deleted, and the notification and log say so. Archive is the safer
choice for papers you may need again. Subfolders are never uploaded, so
archived files are not sent twice. The recent-scans list still shows PDFs in
`sent/` and `duplicates/`.

### Auto-clear sent scans

Both cleanup switches default to Off. The panel has the same toggles.

```bash
omarchy bar set io.github.negdb.scansnap-paperless paperlessAutoDelete On
omarchy bar set io.github.negdb.scansnap-paperless paperlessAutoClear On
omarchy bar set io.github.negdb.scansnap-paperless paperlessClearRetention "7 days"
omarchy bar set io.github.negdb.scansnap-paperless paperlessClearDuplicates Off
```

`paperlessClearRetention` is `Immediately`, `1 day`, `7 days`, or `30 days`.
The panel shows those choices as **Now**, **1**, **7**, and **30** under
**Keep sent files (days)**.
Auto-clear runs after each upload and when the panel or window opens. It only
deletes regular PDF files directly inside `sent/`, and optionally
`duplicates/`. It never touches unsent scans in the top-level output folder.

### Pop-out window

Right-click the bar icon, or click the pop-out button in the dropdown. The
window is a normal movable desktop window: drag the title bar, or use
Hyprland's usual move bindings. A default size of about 552×720 is used.
Closing the window leaves any in-progress scan running.

Failed uploads stay in the output folder. The plugin does not install a
retry service. You can retry by hand:

```bash
~/.config/omarchy/plugins/io.github.negdb.scansnap-paperless/paperless-upload
```

### Optional systemd user units

The repository ships user units that retry leftover PDFs. They are **not**
installed with the plugin. Enable them only if you want a safety net when the
panel is closed or an upload failed:

```bash
plugin=~/.config/omarchy/plugins/io.github.negdb.scansnap-paperless
mkdir -p ~/.config/systemd/user ~/Documents/ScanSnap
install -m 644 "$plugin/systemd/scansnap-paperless.service" \
  "$plugin/systemd/scansnap-paperless.path" \
  "$plugin/systemd/scansnap-paperless.timer" \
  ~/.config/systemd/user/
# If outputDir is not ~/Documents/ScanSnap, edit PathChanged in the path unit.
systemctl --user daemon-reload
systemctl --user enable --now scansnap-paperless.path scansnap-paperless.timer
```

The path unit watches the output folder. The timer retries every 5 minutes.
A lock stops the plugin upload and a unit run from sending the same file at
once.

To remove the units later:

```bash
systemctl --user disable --now scansnap-paperless.path scansnap-paperless.timer
rm -f ~/.config/systemd/user/scansnap-paperless.{service,path,timer}
systemctl --user daemon-reload
```

### Troubleshooting

| Symptom | What to check |
|---|---|
| Upload skipped: missing curl or jq | `sudo pacman -S curl jq`, then scan again or run `paperless-upload`. |
| Token file mode error | `chmod 600 ~/.config/scansnap/paperless-token` (400 is also accepted). |
| Upload 401 | Token wrong, revoked, or the `scanner` user is inactive. Recreate the token and save it again with mode 600. |
| Upload 403 | The `scanners` group lacks **Add** on Document, or a reverse proxy blocked the request. |
| Upload 413 | The PDF is larger than the proxy allows. Raise `client_max_body_size` on the reverse proxy (for example Nginx Proxy Manager). |
| Could not reach the server | Check the Paperless URL, DNS, VPN, and that the server is up. The scan stays in the output folder. |
| Tag, correspondent or document type not applied | The name does not exist, or the scanner user cannot view it. |
| Upload succeeds but you cannot see the document | API uploads are owned by `scanner`. Clear the owner with a workflow, or view as that user. |
| File moved to `duplicates/` | Paperless already has this file. Delete the local copy if that is right. |
| `--check` fails | Read `~/.local/state/scansnap/upload.log`. The token is never written there. |
| Scan button does nothing | Turn **Scan button starts scan** on. The status line must be **Ready to scan**. Confirm `scanimage -A` shows `--scan`. A press during a scan or Paperless upload is ignored. |
| Scan button stops after sleep | Open the lid and wait for **Ready to scan**. The watcher stays off while the scanner is missing. |
| Legal paper stops at 11 inches | Leave **Paper size** on **Auto**, or choose **Legal**. |
| Scan stops on a double feed | Set **Multifeed** to **Continue**, or **Off** for pages with uneven thickness or length. |

## License

MIT. Original ScanSnap plugin by Todd A. Wood
([tawman/omarchy-scansnap](https://github.com/tawman/omarchy-scansnap)).
This fork adds optional Paperless-ngx upload, optional Scan-button capture, and
uses the plugin id `io.github.negdb.scansnap-paperless`.

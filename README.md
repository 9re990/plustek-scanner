# OpticFilm 7300 on Apple Silicon

This project gives a Plustek OpticFilm 7300 a native Apple Silicon scanning path on modern macOS.

## What the bundled CDs contain

Both discs that came with this scanner are Windows media:

- `SilverFast UScan`: SilverFast SE 6.6.0r2 Windows installers
- `Plustek Scanner`: Windows WIA/TWAIN drivers for the OpticFilm 7200i, 7300, and 7500i

The Windows driver disc identifies this scanner as:

- Model: OpticFilm 7300
- USB ID: `07b3:0c12`
- Controller: Genesys Logic GL843

Those Windows binaries cannot be rebuilt into an Apple Silicon driver. This Mac also has no vendor ICA/TWAIN driver for the scanner.

## Driver

The userspace driver is the Apple Silicon build of SANE `genesys`, which already supports this exact USB ID. It talks to the scanner over USB with libusb. No kernel extension is required.

```bash
brew install sane-backends
scanimage -L
```

On macOS the USB address in that name changes after every open, so the app opens the scanner by backend name instead of caching the address.

A detected scanner looks like:

```text
device `genesys:libusb:001:001' is a PLUSTEK OpticFilm 7300 flatbed scanner
```

## Scanning app

Build the native app:

```bash
./Scripts/build-app.sh
open "build/OpticFilm Scan.app"
```

The app can refresh the scanner list, preview at 900 dpi, scan at 900/1800/3600/7200 dpi, invert a negative, rotate the frame, and save TIFF, PNG, or JPEG. Preview and Scan use the scanner one at a time, and the controls stay disabled until the current operation finishes.

7200 dpi scans are large. Start with Preview or 1800 dpi.

A 900 dpi preview on this scanner completed successfully and produced a 1272×850 film frame.

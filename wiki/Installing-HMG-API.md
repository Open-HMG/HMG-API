# Installing HMG-API

You need a USB stick (1 GB or more), a computer to write it, and about 15 minutes in the car.
The same steps update an older HMG-API.

> [!IMPORTANT]
> **Is NEMESIS on the head unit?** Read [this first](#if-the-head-unit-has-nemesis-on-it).

## Put it on a stick

1. Download `hmgapi-<version>.img.xz` from
   [Releases](https://github.com/Open-HMG/HMG-API/releases). For 2.0.0-beta.1, which has only a
   zip, see [Or copy the files](#or-copy-the-files).
2. Open it in [Rufus](https://rufus.ie), [balenaEtcher](https://etcher.io) or
   [USBImager](https://gitlab.com/bztsrc/usbimager), pick your stick and write it. **This erases
   the stick, so check you picked the right drive.**

### Or copy the files

1. Format the stick as **exFAT**. On a Mac, use Disk Utility with the scheme **Master Boot
   Record**. **Nothing else may be on the stick**, above all no car software update (`G5W_…`).
2. Download `hmgapi-<version>.7z` and unpack it. Windows 11 does it with **Extract All…**;
   Windows 10 needs [7-Zip](https://www.7-zip.org). For 2.0.0-beta.1, unzip
   `hmgapi-2.0.0-beta.1.zip`.
3. Copy all the files to the top level of the stick. Leave the `.tar` files as they are.

## Install it

**Keep the car in P and switched on until the last step is done**, except where a restart needs
it off.

To **restart the head unit**, press the reset pinhole near the screen, if your car has one. Or
switch the car off, open the driver's door, wait for the screen to go dark, and switch it on again.

1. Put the stick in, **restart the head unit** and wait three minutes. "No update files found" is
   normal.
2. **Take the stick out** and **restart** again.
3. Wait about two minutes. HMG-API installs and shows its progress. **Don't switch the car off or
   press the reset pinhole while it's installing.**
4. When it says it's installed, put the stick back in for a minute. HMG-API saves a recovery copy
   on it, which can get the head unit going again if it ever stops starting.
5. **Take the stick out**, keep it, and **restart** once more. HMG-API is in the app menu.

**Nothing happened at step 3, or it failed?** See
[The install didn't work](Troubleshooting#the-install-didnt-work).

> [!CAUTION]
> **If the screen says "don't restart the head unit", don't.** It may not start again. If the
> message names HMG-API 1.1.0, install
> [1.1.0](https://github.com/Open-HMG/HMG-API/releases/tag/v1.1.0) now, which repairs it, then
> follow [the NEMESIS steps](#if-the-head-unit-has-nemesis-on-it). If it doesn't,
> [open an issue](https://github.com/Open-HMG/HMG-API/issues) with the log from the stick before
> any restart.

## After installing

Open HMG-API and look at the top bar:

- **Hooks on:** you're done. [Add some mods](Installing-and-removing-mods).
- **Hooks off for this car:** HMG-API works, but mods that change the car's own apps don't yet. See
  [Supported cars](Supported-cars).

## If the head unit has NEMESIS on it

HMG-API doesn't install alongside NEMESIS. The stick changes nothing until NEMESIS is gone.

> [!WARNING]
> **HMG-API older than 1.1.0 on the head unit too? Update it to
> [1.1.0](https://github.com/Open-HMG/HMG-API/releases/tag/v1.1.0) before you wipe NEMESIS.**
> Otherwise the head unit may not start again
> ([#397](https://github.com/Open-HMG/HMG-API/issues/397)).

1. Turn off **ADB over USB** in NEMESIS Manager (or in the ADB mod), then check that the car reads
   a stick with music on it. While ADB over USB is on, the car reads no sticks.
2. **NEMESIS Manager → Wipe NEMESIS.** This also removes HMG-API 1.x and its mods.
3. Restart the head unit and let it start fully.
4. [Install HMG-API](#install-it), then get your mods again from **Get mods**.

**Installed NEMESIS after HMG-API 2.0?** Keep one: wipe NEMESIS, or uninstall HMG-API in its
Settings. Then restart. HMG-API can't be updated while both are there.

## Updating later

**HMG-API → Get mods**, under **Updates**, over home Wi-Fi. Your mods and settings stay.

Without Wi-Fi, put `hmgapi-<version>-update.zip` in a folder named `HMGAPI/updates` on a USB stick,
plug it in and tap **Check the USB stick** (**Check USB updates** on 1.1.0). Take the stick out
before you restart.

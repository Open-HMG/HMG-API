# Supported cars

HMG-API installs and runs on any **Hyundai, Kia, or Genesis Gen5W navigation head unit**. What your car gets depends on its **hook map**, which tells HMG-API where things are in your car's exact software. Without one, mods still install and run, but the parts that change the car's own apps stay off, and the app says which.

Find your car and 6-digit head unit software suffix (**Settings → General → Software info**):

- **✅ checked on a car:** an owner ran the map check on that car and software, and it passed.
- **Mapped from stock files:** the map was made from that software's own files and is waiting for an on-car check. It still works: HMG-API turns it on when your car's files match it.

All maps were rebuilt for HMG-API 2.0 across **55 system builds** and **641 hook points**.

## Interactive Car Search

<SupportedCarsTable />

## Good to know

**Update the head unit first.** Only the newest software for each car and region is supported, and new maps are made for that ([Updating the head unit software](updating-head-unit.md)).

**Your car isn't listed?** You can still install HMG-API, and mods that don't change the car's own apps work. New cars and Car Reports are paused while the maps are finished for 2.0, and a report sent now is closed automatically. We'll announce when they open again.

**Not supported:** head units without navigation ("Display Audio"). They're a different system.

**Korean EV6:** has the only map that isn't complete — it was made on an owner's car and has about two thirds of the places. The app says what stays off.

**India V102 vs V010:** your software version says which one you have, for example `BN7.IND.0000.V102`. The V102 cars run the same software as the Creta Electric it was checked on, but haven't been checked themselves.

**Wireless CarPlay and Android Auto:** Korean cars and some older North American builds have the Wi-Fi chip unpowered in stock software. HMG-API 2.0 enables the hotspot feature automatically when a wireless mod asks for it, on units with Wi-Fi hardware. Check each mod's own supported car list in the [Mod Catalog](../mods/catalog.md).

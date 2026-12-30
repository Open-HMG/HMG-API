# Supported cars

HMG-API installs and runs on any Gen5W navigation head unit. What your car gets depends
on its **hook map**, which tells HMG-API where things are in your car's exact software.
Without one, mods still install and run, but the parts that change the car's own apps
stay off, and the app says which.

Find your car, then its head unit software:

- **✅ checked on a car:** an owner ran the map check on that car and software, and it passed.
- **No mark:** the map was made from that software's own files and is waiting for a check on a
  car. It still works: HMG-API turns it on when your car's files match it.

The maps were made again for HMG-API 2.0, so an older check may cover only part of a map.

## USA and Canada

| Car | Newest software with a map | Older software with a map |
|---|---|---|
| Hyundai Ioniq 5 (all trims) | 260903 ✅ | USA 260507; Canada 260206 |
| Hyundai Ioniq 6 | 260903 ✅ | USA 260507; 260206 |
| Hyundai Elantra 2024 facelift (and Hybrid, N) | 260903 | USA 260507, Elantra only |
| Hyundai Elantra (and Hybrid), Sonata (and Hybrid), Santa Fe (and Hybrid, Plug-in Hybrid), Kona, Kona Electric 2020-21, Ioniq (Electric, Hybrid, Plug-in Hybrid), Venue 2020-22, Veloster N, Palisade 2020-22 | 260903 | USA 260507; Canada 260206 |
| Hyundai Tucson (and Hybrid, Plug-in Hybrid), Santa Cruz, Palisade 2023, Kona Electric 2022-23, Kona N, Elantra N before the facelift, Venue 2023 on | 260903 | USA 260507, Palisade only |
| Kia EV6 | 260903 | USA 260507 ✅; Canada 260206 |
| Kia K5, Sorento (and Hybrid, Plug-in Hybrid), Stinger, Soul (and EV), Seltos 2021, Niro 2020-22 (EV, Hybrid, Plug-in Hybrid), Cadenza, Telluride 2020-21 | 260903 | USA 260507; Canada 260206 |
| Kia Sportage (and Hybrid, Plug-in Hybrid), Carnival, Forte, Soul, Seltos 2024, Telluride 2023, Niro 2023 (EV, Hybrid, Plug-in Hybrid) | 260903 | USA 260507; Canada 260206 |
| Kia Niro 2025-26 (EV, Hybrid, Plug-in Hybrid) | 261020 | Canada 260206, EV only |
| Genesis G70 | 260903 | USA 260507 |
| Genesis G70 2025-26 | 260903 |  |

## Korea

| Car | Newest software with a map |
|---|---|
| Hyundai Ioniq 5 | 260902 |
| Hyundai Ioniq 6 | 260902 |
| Hyundai Avante (and Hybrid), Sonata (and Hybrid), Grandeur (and Hybrid), Santa Fe (and Hybrid), Palisade, Ioniq (Electric, Hybrid, Plug-in Hybrid), Kona (Electric, Hybrid), Veloster N, Venue | 260902 |
| Hyundai Avante 2023 on (and Hybrid, N), Casper Electric, Porter II | 260902 |
| Hyundai Tucson (and Hybrid), Palisade, Staria, Casper, Venue, Avante N, Kona N, Porter II EV | 261103; older: 260902 |
| Kia EV6 (part of the map only, see below) | 260902 |
| Kia K5 (and Hybrid), Sorento (and Hybrid), Stinger, Seltos, Soul, Niro (EV, Hybrid, Plug-in Hybrid), Mohave, K7 (and Hybrid), Morning, Ray | 260902 |
| Kia K3, K8 (and Hybrid), Carnival, Sportage (and Hybrid), Niro (EV, Hybrid), Mohave, Seltos, Ray (and EV), Bongo III EV | 260902 |
| Kia Niro 2025 (EV, Hybrid), Bongo III | 260902 |
| Genesis G70 | 260902 |
| Genesis G70 2023 | 260902 |

**The Korean EV6** has the only map that isn't complete: it was made on an owner's car and has about
two thirds of the places. The app says what stays off.

## India

| Car | Newest software with a map | Older software with a map |
|---|---|---|
| Hyundai Creta Electric | 260902 | 260430 ✅ |
| Hyundai Alcazar, Tucson, Verna, Exter, i20 with a V102 version | 260430 |  |
| Hyundai Creta, Tucson, Venue, Verna, Exter, i20 with a V010 version | 260430 |  |
| Hyundai Creta 2025, and the Exter and Verna facelifts | 260430 |  |
| Kia EV6 | 260430 |  |

Your software version says which one you have, for example `BN7.IND.0000.V102`. The V102 cars run
the same software as the Creta Electric it was checked on, but haven't been checked themselves.

## Other regions

| Car | Newest software with a map |
|---|---|
| Genesis G70 (Middle East) | 260326 |
| Genesis G70 2024 (Middle East) | 260326 |
| Genesis G70 (Brazil) | 260415 |
| Hyundai Creta, Kona Electric, Palisade (Brazil) | 260415 |
| Hyundai Inster (Japan) | 260729 |
| Hyundai Ioniq 6 (Singapore) | 260907 |
| Hyundai Stargazer Cartenz X (Indonesia) | 260907 |

## Good to know

**Update the head unit first.** Only the newest software for each car and region is
supported, and new maps are made for that
([Updating the head unit software](Updating-the-head-unit-software)).

**Your car isn't listed?** You can still install HMG-API, and mods that don't change the car's
own apps work. New cars and Car Reports are paused while the maps are finished for 2.0, and a
report sent now is closed automatically. We'll announce when they open again.

**Not supported:** head units without navigation ("Display Audio"). They're a different
system.

**Wireless CarPlay and Android Auto:** Korean cars, and the older Hyundai and Kia cars in the
USA and Canada (the rows that start with the Hyundai Elantra (and Hybrid) and the Kia K5),
come without the Wi-Fi hotspot these need. HMG-API turns it on, but they aren't confirmed on
these cars yet.

**Every hook point, car by car:**
[docs/hook-points.md](https://github.com/Open-HMG/HMG-API/blob/main/docs/hook-points.md).

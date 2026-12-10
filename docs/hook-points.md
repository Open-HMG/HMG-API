# Hook points

<!-- Made by tools/mkhookdoc.py from core/hookpoints/*.json and maps/. Don't edit by hand: change
     the catalogue, then run tools/mkhookdoc.py. -->

A hook point is a stable name for a class, method, constructor or field in the car's
own software. A mod uses the name, never the app's own (often obfuscated, per-build)
one, and each car's map says what the name is on that car. In a mod's hooks:
`ctx.hook(cl, "<point>", new MethodHook() {...})` to hook a method, and
`hmgapi.hook.Points` (`call`, `get`, `cls`, `method`, `field`, `newInstance`, `has`) to
use one. A point a car's map lacks is off on that car, and the HMG-API app says so.

How points are described and found: [core/hookpoints/README.md](../core/hookpoints/README.md).
Need one that isn't here? Open a "New hook point" issue.

Every point and map lives here, in HMG-API, including the ones only a mod in its own repo
uses (the wireless mod's, for one): a mod gets new points through an HMG-API release and its
mod SDK ([mod-repos.md](mod-repos.md), section 4).

436 hook points. **Cars** (`maps/`):

| Car | Map | Points |
|---|---|---|
| Genesis G70 BRA 260415 | mapped from stock files | 423 of 436 |
| Genesis G70 CAN 260903 | mapped on cars by HMG-API's own mapper | 423 of 436 |
| Genesis G70 KOR 260902 | mapped on cars by HMG-API's own mapper | 423 of 436 |
| Genesis G70 MES 260326 | mapped from stock files | 423 of 436 |
| Genesis G70 USA 260507 | mapped on cars by HMG-API's own mapper | 357 of 436 |
| Genesis G70 2023 KOR 260902 | mapped from stock files | 423 of 436 |
| Genesis G70 2024 MES 260326 | mapped from stock files | 423 of 436 |
| Genesis G70 2025-26 USA 260903 | mapped from stock files | 423 of 436 |
| Hyundai Inster JPN 260729 | mapped from stock files | 395 of 436 |
| Hyundai Ioniq 6 CAN 260206 | checked on a car | 397 of 436 |
| Hyundai Ioniq 6 KOR 260902 | mapped on cars by HMG-API's own mapper | 423 of 436 |
| Hyundai Ioniq 6 SGP 260907 | mapped on cars by HMG-API's own mapper | 385 of 436 |
| Hyundai Ioniq 6 USA 260507 | mapped from stock files | 357 of 436 |
| Hyundai Ioniq 6 USA 260903 | checked on a car | 423 of 436 |
| Hyundai Elantra N USA 260903 | mapped on cars by HMG-API's own mapper | 423 of 436 |
| Hyundai Avante 2023+, Casper Electric, Porter II KOR 260902 | mapped on cars by HMG-API's own mapper | 423 of 436 |
| Hyundai Elantra USA 260507 | mapped on cars by HMG-API's own mapper | 397 of 436 |
| Hyundai Creta, Kona Electric, Palisade BRA 260415 | mapped from stock files | 423 of 436 |
| Hyundai Elantra, Sonata, Santa Fe, Kona, Ioniq, Venue, Veloster N, Palisade 2020-22 CAN 260206 | mapped from stock files | 423 of 436 |
| Hyundai Avante, Sonata, Grandeur, Santa Fe, Palisade, Ioniq, Kona, Veloster N, Venue KOR 260902 | mapped on cars by HMG-API's own mapper | 423 of 436 |
| Hyundai Elantra, Sonata, Santa Fe, Kona, Ioniq, Venue, Veloster N, Palisade 2020-22 USA 260507 | mapped from stock files | 423 of 436 |
| Hyundai Elantra, Sonata, Santa Fe, Kona, Ioniq, Venue, Veloster N, Palisade 2020-22 USA 260903 | mapped from stock files | 423 of 436 |
| Hyundai Stargazer Cartenz X IDN 260907 | mapped from stock files | 385 of 436 |
| Hyundai Palisade USA 260507 | mapped from stock files | 357 of 436 |
| Hyundai Tucson (and Hybrid, Plug-in Hybrid), Santa Cruz, Palisade 2023, Kona Electric 2022-23, Kona N, Elantra N, Venue USA 260903 | mapped on cars by HMG-API's own mapper | 423 of 436 |
| Hyundai Ioniq 5 CAN 260206 | mapped from stock files | 423 of 436 |
| Hyundai Ioniq 5 KOR 260902 | mapped from stock files | 423 of 436 |
| Hyundai Ioniq 5 USA 260507 | mapped from stock files | 423 of 436 |
| Hyundai Ioniq 5 USA 260903 | checked on a car | 423 of 436 |
| Hyundai Tucson, Palisade, Staria, Casper, Venue, Avante N, Kona N, Porter II EV KOR 260902 | mapped from stock files | 423 of 436 |
| Hyundai Kona USA 260903 | mapped on cars by HMG-API's own mapper | 423 of 436 |
| Hyundai Creta 2025, Exter, Verna IND 260430 | mapped from stock files | 436 of 436 |
| Hyundai Creta Electric, Alcazar, Tucson, Verna, Exter, i20 (V102) IND 260430 | checked on a car | 436 of 436 |
| Hyundai Creta Electric IND 260902 | mapped from stock files | 395 of 436 |
| Hyundai Creta, Tucson, Venue, Verna, Exter, i20 (V010) IND 260430 | mapped on cars by HMG-API's own mapper | 436 of 436 |
| Kia K3, K8, Carnival, Sportage, Niro, Mohave, Seltos, Ray, Bongo III EV KOR 260902 | mapped on cars by HMG-API's own mapper | 423 of 436 |
| Kia EV6 CAN 260206 | mapped from stock files | 423 of 436 |
| Kia EV6 IND 260430 | mapped on cars by HMG-API's own mapper | 357 of 436 |
| Kia EV6 KOR 260902 | mapped on cars by HMG-API's own mapper | 324 of 436 |
| Kia EV6 USA 260507 | checked on a car | 423 of 436 |
| Kia EV6 USA 260903 | mapped from stock files | 423 of 436 |
| Kia Carnival USA 260507 | mapped from stock files | 423 of 436 |
| Kia K5, Sorento, Stinger, Soul, Seltos 2021, Niro 2020-21, Telluride 2020-21 CAN 260206 | mapped from stock files | 423 of 436 |
| Kia K5, Sorento, Stinger, Seltos, Soul, Niro, Mohave, K7, Morning, Ray KOR 260902 | mapped from stock files | 423 of 436 |
| Kia K5, Sorento, Stinger, Soul, Seltos 2021, Niro 2020-22, Cadenza, Telluride 2020-21 USA 260507 | mapped from stock files | 423 of 436 |
| Kia K5, Sorento, Stinger, Soul, Seltos 2021, Niro 2020-22, Cadenza, Telluride 2020-21 USA 260903 | mapped from stock files | 423 of 436 |
| Kia Sportage (and Hybrid, Plug-in Hybrid), Forte, Carnival 2022, Niro Hybrid and Plug-in Hybrid, Soul, Seltos 2024 USA 260507 | mapped from stock files | 423 of 436 |
| Kia Sportage (and Hybrid, Plug-in Hybrid), Carnival, Forte, Soul, Seltos 2024, Telluride 2023, Niro 2023 USA 260903 | mapped from stock files | 423 of 436 |
| Kia Telluride USA 260507 | mapped from stock files | 423 of 436 |
| Kia Niro EV CAN 260206 | mapped on cars by HMG-API's own mapper | 357 of 436 |
| Kia Niro 2025, Bongo III KOR 260902 | mapped from stock files | 423 of 436 |
| Kia Niro 2025-26 (EV, Hybrid, Plug-in Hybrid) USA 261020 | mapped from stock files | 423 of 436 |
| Kia Niro, Sportage, Carnival, Telluride, Forte, Soul, Seltos 2024 CAN 260206 | mapped from stock files | 423 of 436 |
| Kia Niro EV USA 260507 | mapped from stock files | 423 of 436 |

In the tables, **Cars** is "all" when every car above has the point, otherwise the cars without it.

## framework

Android framework and the car's service interfaces (any process).

| Point | Kind | Looks for | About | Cars |
|---|---|---|---|---|
| `framework.Activity` | class | `android.app.Activity` | Android's activity class: every screen of every app | all |
| `framework.Activity.startActivityForResult` | method | `startActivityForResult(android.content.Intent, int, android.os.Bundle)` → void | an activity starts another (startActivity comes through here too); the Wireless mod: the car's "connect a phone" popup opens the Phone Projection settings these builds have | all |
| `framework.ActivityThread` | class | `android.app.ActivityThread` | Android's per-process main thread; every app's start goes through it | all |
| `framework.ActivityThread.handleBindApplication` | method | `handleBindApplication(framework.AppBindData)` → void | an app process starts: HMG-API gives mods the app (LoadedApp) | all |
| `framework.ActivityThread.initialApplication` | field | `mInitialApplication`: android.app.Application |  | all |
| `framework.AppBindData` | class | `android.app.ActivityThread$AppBindData` |  | all |
| `framework.AppBindData.appInfo` | field | `appInfo`: android.content.pm.ApplicationInfo |  | all |
| `framework.AppBindData.processName` | field | `processName`: String |  | all |
| `framework.Resources` | class | `android.content.res.Resources` |  | all |
| `framework.Resources.getDrawable` | method | `getDrawable(int)` → android.graphics.drawable.Drawable | HMG-API answers its own resource ids (launcher tile icons) | all |
| `framework.Resources.getText` | method | `getText(int)` → CharSequence |  | all |
| `framework.ContextImpl` | class | `android.app.ContextImpl` |  | all |
| `framework.ContextImpl.startService` | method | `startService(android.content.Intent)` → android.content.ComponentName | an app starts a service (the Wireless mod: no wired Android Auto for USB drives) | all |
| `framework.IoBridge` | class | `libcore.io.IoBridge` |  | all |
| `framework.IoBridge.connect` | method | `static connect(java.io.FileDescriptor, java.net.InetAddress, int)` → boolean | a socket connects (HMG-API's over-the-air update block) | all |
| `framework.IoBridge.connectTimeout` | method | `static connect(java.io.FileDescriptor, java.net.InetAddress, int, int)` → boolean |  | all |
| `framework.NetworkManagementService` | class | `com.android.server.NetworkManagementService` | Android's network management service (services.jar, in system_server): it tells netd how to run the hotspot | not on Genesis G70 USA 260507, Hyundai Ioniq 6 USA 260507, Hyundai Palisade USA 260507, Kia EV6 IND 260430, Kia EV6 KOR 260902, Kia Niro EV CAN 260206 |
| `framework.NetworkManagementService.startAccessPoint` | method | `startAccessPoint(android.net.wifi.WifiConfiguration, String)` → void | the head unit's access point starts (config, interface). Some builds start the projection AP (apMode 2) with the hotspot's name and key instead of the connectivity ones the phone is given; HMG-API puts those in | not on Genesis G70 USA 260507, Hyundai Ioniq 6 USA 260507, Hyundai Palisade USA 260507, Kia EV6 IND 260430, Kia EV6 KOR 260902, Kia Niro EV CAN 260206 |
| `framework.WifiConfiguration` | class | `android.net.wifi.WifiConfiguration` |  | not on Genesis G70 USA 260507, Hyundai Ioniq 6 USA 260507, Hyundai Palisade USA 260507, Kia EV6 IND 260430, Kia EV6 KOR 260902, Kia Niro EV CAN 260206 |
| `framework.WifiConfiguration.apMode` | field | `apMode`: int | HKMC's access point mode: 2 is the AP for wireless CarPlay and Android Auto (setWifiApEnabledForConnectivity) | not on Genesis G70 USA 260507, Hyundai Ioniq 6 USA 260507, Hyundai Palisade USA 260507, Kia EV6 IND 260430, Kia EV6 KOR 260902, Kia Niro EV CAN 260206 |
| `framework.WifiConfiguration.connectivitySsid` | field | `ConnectivitySSID`: String | the projection AP's network name, the one the phone is given | not on Genesis G70 USA 260507, Hyundai Ioniq 6 USA 260507, Hyundai Palisade USA 260507, Kia EV6 IND 260430, Kia EV6 KOR 260902, Kia Niro EV CAN 260206 |
| `framework.WifiConfiguration.connectivityPsk` | field | `ConnectivityPSK`: String | the projection AP's key, the one the phone is given | not on Genesis G70 USA 260507, Hyundai Ioniq 6 USA 260507, Hyundai Palisade USA 260507, Kia EV6 IND 260430, Kia EV6 KOR 260902, Kia Niro EV CAN 260206 |
| `framework.WifiConfiguration.is24GhzBand` | field | `is24GHzBand`: boolean | the hotspot runs on 2.4 GHz (channel24GHzBand) instead of channel; newer builds ignore it for the projection AP | not on Genesis G70 USA 260507, Hyundai Ioniq 6 USA 260507, Hyundai Palisade USA 260507, Kia EV6 IND 260430, Kia EV6 KOR 260902, Kia Niro EV CAN 260206 |
| `framework.NavigationCluster` | class | `com.hkmc.cluster.NavigationCluster` | Hyundai/Kia's API to the instrument cluster and HUD (navigation data) | all |
| `framework.GpmManager` | class | `com.hkmc.gpm.GpmManager` | the Android Auto (GPM) service's API | all |
| `framework.GpmManager.new` | ctor | `new (android.content.Context)` |  | all |
| `framework.GpmManager.isGuiding` | method | `isGpmNaviGuidance()` → boolean | Android Auto is guiding | all |
| `framework.GpmManager.isActivated` | method | `isGpmActivated()` → boolean | Android Auto is connected | all |
| `framework.GpmManager.isInCall` | method | `isGpmCall()` → boolean | an Android Auto call | all |
| `framework.GpmManager.isAssistantOpen` | method | `isGpmVR()` → boolean | Android Auto's assistant is open (the voice button then goes to Android Auto only) | all |
| `framework.DipoManager` | class | `android.dipo.DiPOManager` | CarPlay's (DiPO) API; Context.getSystemService("dipo") | all |
| `framework.DipoManager.isTurnByTurn` | method | `isDiPOTurnByTurnMode()` → boolean | CarPlay is guiding | all |
| `framework.DipoManager.connectionState` | method | `getCurrentDiPOStat()` → int | 1: CarPlay is connected | all |
| `framework.DipoManager.currentMode` | method | `getCurrentDiPOMode()` → framework.DipoMode |  | all |
| `framework.DipoMode` | class | `android.dipo.DiPOMode` | CarPlay's current resources (speech, phone call) | all |
| `framework.DipoMode.phoneCall` | method | `getPhoneCall()` → int | not 0: a CarPlay call | all |
| `framework.DipoMode.speech` | method | `getSpeech()` → int | 1: Siri is open (the voice button then goes to CarPlay only) | all |
| `framework.NavigationCluster.updateNextTurn` | method | `updateTBTInfo(int, int, float, float, int, int, int, int, int)` → void | turn-by-turn to the cluster/HUD | all |
| `framework.NavigationCluster.updateArrival` | method | `updateTBTSubInfo(float, int, int, int, int, int, int, float, int)` → void | turn-by-turn to the cluster/HUD | all |
| `framework.NavigationCluster.updateArrivalWithPoint` | method | `updateTBTSubInfo(float, int, int, int, int, int, int, float, int, int)` → void | turn-by-turn to the cluster/HUD | all |
| `framework.NavigationCluster.updateTbtSubInfo2` | method | `updateTBTSubInfo2(float, int, float, int, float, int, int)` → void | turn-by-turn to the cluster/HUD | all |
| `framework.NavigationCluster.updateTbtSubInfo2B` | method | `updateTBTSubInfo2(float, int, int, float, int, int, float, int, int)` → void | turn-by-turn to the cluster/HUD | all |
| `framework.NavigationCluster.updateHudDistance` | method | `updateTBTSubInfo2C(int, int, int, int, int, int, int, int, int)` → void | turn-by-turn to the cluster/HUD | all |
| `framework.NavigationCluster.updateRemainingDistance` | method | `updateRemainDis(int, int, int, int)` → void | turn-by-turn to the cluster/HUD | all |
| `framework.NavigationCluster.updateCrossroadName` | method | `updateTPCrossroadName(com.hkmc.cluster.NavigationCluster$CrossroadName)` → void | turn-by-turn to the cluster/HUD | all |
| `framework.NavigationCluster.updateDestinationName` | method | `updateTPFlexibleDestinationName(com.hkmc.cluster.NavigationCluster$DestinationName)` → void | turn-by-turn to the cluster/HUD | all |
| `framework.NavigationCluster.updateTurnList` | method | `updateTPTurnList(com.hkmc.cluster.NavigationCluster$TurnList[])` → void | turn-by-turn to the cluster/HUD | all |
| `framework.NavigationCluster.updateHudTurnList` | method | `updateTPTurnListNew(byte[])` → void | turn-by-turn to the cluster/HUD | all |
| `framework.NavigationCluster.updateLanes` | method | `updateTPLaneInfo(com.hkmc.cluster.NavigationCluster$LaneInformation)` → void | turn-by-turn to the cluster/HUD | all |
| `framework.NavigationCluster.new` | ctor | `new (android.content.Context)` |  | all |
| `framework.NavigationCluster.updateLaneFrame` | method | `updateLaneInfo(byte[])` → void | lanes to the cluster/HUD as raw bytes (Android Auto's lane format) | all |
| `framework.TurnList` | class | `com.hkmc.cluster.NavigationCluster$TurnList` | one upcoming turn in the cluster's turn list | all |
| `framework.TurnList.new` | ctor | `new ()` |  | all |
| `framework.TurnList.type` | field | `type`: int |  | all |
| `framework.TurnList.direction` | field | `direction`: int |  | all |
| `framework.TurnList.traffic` | field | `traffic`: int |  | all |
| `framework.TurnList.number` | field | `no`: int |  | all |
| `framework.TurnList.name` | field | `name`: String |  | all |
| `framework.TurnList.exitNumber` | field | `exitNumber`: String |  | all |
| `framework.TurnList.distance` | field | `distance`: float |  | all |
| `framework.TurnList.unit` | field | `unit`: int |  | all |
| `framework.DestinationName` | class | `com.hkmc.cluster.NavigationCluster$DestinationName` |  | all |
| `framework.DestinationName.new` | ctor | `new ()` |  | all |
| `framework.DestinationName.type` | field | `type`: int |  | all |
| `framework.DestinationName.name` | field | `name`: String |  | all |
| `framework.CrossroadName` | class | `com.hkmc.cluster.NavigationCluster$CrossroadName` |  | all |
| `framework.CrossroadName.new` | ctor | `new ()` |  | all |
| `framework.CrossroadName.name` | field | `name`: String |  | all |
| `framework.UsmManager` | class | `com.hkmc.usm.USMManager` | the owner's settings (USM): units and the like | all |
| `framework.UsmManager.new` | ctor | `new (android.content.Context)` |  | all |
| `framework.UsmManager.distanceSpeedUnit` | method | `getDistanceSpeedUnit()` → int | the owner's distance unit: 0 km, 1 miles | all |
| `framework.BuildInfo` | class | `com.hkmc.BuildInfo` | Hyundai/Kia's build info | all |
| `framework.BuildInfo.region` | field | `static REGION`: int | the head unit's region code (1 US, 4 Canada; see Car.region) | all |
| `framework.SystemProperties` | class | `android.os.SystemProperties` |  | all |
| `framework.SystemProperties.getInt` | method | `static getInt(String, int)` → int | reads a system property (HMG-API never sets ro.* ones) | all |
| `framework.Runtime` | class | `java.lang.Runtime` | the VM's runtime: native library loading | all |
| `framework.Runtime.loadLibrary` | method | `loadLibrary(String, ClassLoader)` → void | System.loadLibrary(name) lands here, with the caller's class loader (its dependencies load too) | all |
| `framework.Runtime.load` | method | `load(String, ClassLoader)` → void | System.load(path) lands here | all |
| `framework.ServiceManager` | class | `android.os.ServiceManager` |  | all |
| `framework.ServiceManager.getService` | method | `static getService(String)` → android.os.IBinder | a system service by its registered name | all |
| `framework.SystemService` | class | `com.hkmc.micom.ISystemService` | the car system service (com.hkmc.micom.system) | all |
| `framework.SystemServiceStub` | class | `com.hkmc.micom.ISystemService$Stub` |  | all |
| `framework.SystemServiceStub.asInterface` | method | `static asInterface(android.os.IBinder)` → framework.SystemService |  | all |
| `framework.SystemService.gearParkStatus` | method | `getGearPStatus()` → int | 1 when the gear is in P | all |
| `framework.SystemService.parkingBrakeStatus` | method | `getEPBStatus()` → int | electronic parking brake status (2 with it on, EV6 2026-10-31; getParkingBrakeStatus stays 0 on the EV6) | all |
| `framework.HevService` | class | `com.hkmc.hev.IHEVService` | the EV/hybrid service (com.hkmc.micom.hev) | all |
| `framework.HevServiceStub` | class | `com.hkmc.hev.IHEVService$Stub` |  | all |
| `framework.HevServiceStub.asInterface` | method | `static asInterface(android.os.IBinder)` → framework.HevService |  | all |
| `framework.HevService.hevStatus` | method | `getHEVStatus(int)` → int | one HEV value by its HEVFlag | all |
| `framework.HevService.canDbGeneration` | method | `getCanDBGenerationInfo()` → int | the car's CAN database generation: the stock apps (EV, navigation, launcher, settings) pick which signals to read by it; 2 on E-GMP | not on Genesis G70 BRA 260415, Genesis G70 CAN 260903, Genesis G70 KOR 260902, Genesis G70 MES 260326, Genesis G70 USA 260507, Genesis G70 2023 KOR 260902, Genesis G70 2024 MES 260326, Genesis G70 2025-26 USA 260903, Hyundai Inster JPN 260729, Hyundai Ioniq 6 CAN 260206, Hyundai Ioniq 6 KOR 260902, Hyundai Ioniq 6 SGP 260907, Hyundai Ioniq 6 USA 260507, Hyundai Ioniq 6 USA 260903, Hyundai Elantra N USA 260903, Hyundai Avante 2023+, Casper Electric, Porter II KOR 260902, Hyundai Elantra USA 260507, Hyundai Creta, Kona Electric, Palisade BRA 260415, Hyundai Elantra, Sonata, Santa Fe, Kona, Ioniq, Venue, Veloster N, Palisade 2020-22 CAN 260206, Hyundai Avante, Sonata, Grandeur, Santa Fe, Palisade, Ioniq, Kona, Veloster N, Venue KOR 260902, Hyundai Elantra, Sonata, Santa Fe, Kona, Ioniq, Venue, Veloster N, Palisade 2020-22 USA 260507, Hyundai Elantra, Sonata, Santa Fe, Kona, Ioniq, Venue, Veloster N, Palisade 2020-22 USA 260903, Hyundai Stargazer Cartenz X IDN 260907, Hyundai Palisade USA 260507, Hyundai Tucson (and Hybrid, Plug-in Hybrid), Santa Cruz, Palisade 2023, Kona Electric 2022-23, Kona N, Elantra N, Venue USA 260903, Hyundai Ioniq 5 CAN 260206, Hyundai Ioniq 5 KOR 260902, Hyundai Ioniq 5 USA 260507, Hyundai Ioniq 5 USA 260903, Hyundai Tucson, Palisade, Staria, Casper, Venue, Avante N, Kona N, Porter II EV KOR 260902, Hyundai Kona USA 260903, Kia K3, K8, Carnival, Sportage, Niro, Mohave, Seltos, Ray, Bongo III EV KOR 260902, Kia EV6 CAN 260206, Kia EV6 IND 260430, Kia EV6 KOR 260902, Kia EV6 USA 260507, Kia EV6 USA 260903, Kia Carnival USA 260507, Kia K5, Sorento, Stinger, Soul, Seltos 2021, Niro 2020-21, Telluride 2020-21 CAN 260206, Kia K5, Sorento, Stinger, Seltos, Soul, Niro, Mohave, K7, Morning, Ray KOR 260902, Kia K5, Sorento, Stinger, Soul, Seltos 2021, Niro 2020-22, Cadenza, Telluride 2020-21 USA 260507, Kia K5, Sorento, Stinger, Soul, Seltos 2021, Niro 2020-22, Cadenza, Telluride 2020-21 USA 260903, Kia Sportage (and Hybrid, Plug-in Hybrid), Forte, Carnival 2022, Niro Hybrid and Plug-in Hybrid, Soul, Seltos 2024 USA 260507, Kia Sportage (and Hybrid, Plug-in Hybrid), Carnival, Forte, Soul, Seltos 2024, Telluride 2023, Niro 2023 USA 260903, Kia Telluride USA 260507, Kia Niro EV CAN 260206, Kia Niro 2025, Bongo III KOR 260902, Kia Niro 2025-26 (EV, Hybrid, Plug-in Hybrid) USA 261020, Kia Niro, Sportage, Carnival, Telluride, Forte, Soul, Seltos 2024 CAN 260206, Kia Niro EV USA 260507 |
| `framework.HevFlag` | class | `com.hkmc.hev.HEVManager$HEVFlag` | names of the HEV values | all |
| `framework.HevFlag.displayStateOfCharge` | field | `static DISPLAY_SOC`: int | state of charge as shown, 0.5% steps | all |
| `framework.HevFlag.evReady` | field | `static EV_RDY`: int |  | all |
| `framework.HevFlag.batteryConditioning` | field | `static EV_BATTERYCONDITIONING`: int |  | all |
| `framework.HevFlag.odometer` | field | `static ODOMETER`: int | 0.1 km | all |
| `framework.HevFlag.energyMap` | field | `static ENERGYMAP_1000MS`: int | usable energy left in the battery, 2 Wh steps (0xffff: not known); the same value as the cluster battery info's EV_AVLBL_ENRG | not on Genesis G70 USA 260507, Hyundai Ioniq 6 CAN 260206, Hyundai Ioniq 6 USA 260507, Hyundai Elantra USA 260507, Hyundai Palisade USA 260507, Kia EV6 IND 260430, Kia EV6 KOR 260902, Kia Niro EV CAN 260206 |
| `framework.HevFlag.energyCapacity` | field | `static BMS_EVENERGYCAPA`: int | the battery's nominal energy, 2 Wh steps (38700 on a 77.4 kWh Ioniq 5); doesn't follow wear | not on Genesis G70 USA 260507, Hyundai Ioniq 6 CAN 260206, Hyundai Ioniq 6 USA 260507, Hyundai Elantra USA 260507, Hyundai Palisade USA 260507, Kia EV6 IND 260430, Kia EV6 KOR 260902, Kia Niro EV CAN 260206 |
| `framework.HevFlag.acChargeTarget` | field | `static TARGET_SOC_SLOW`: int | AC charging target (the EV settings' charge limit), 0.5% steps | not on Genesis G70 USA 260507, Hyundai Ioniq 6 CAN 260206, Hyundai Ioniq 6 USA 260507, Hyundai Elantra USA 260507, Hyundai Palisade USA 260507, Kia EV6 IND 260430, Kia EV6 KOR 260902, Kia Niro EV CAN 260206 |
| `framework.HevFlag.dcChargeTarget` | field | `static TARGET_SOC_QUICK`: int | DC fast charging target (the EV settings' charge limit), 0.5% steps | not on Genesis G70 USA 260507, Hyundai Ioniq 6 CAN 260206, Hyundai Ioniq 6 USA 260507, Hyundai Elantra USA 260507, Hyundai Palisade USA 260507, Kia EV6 IND 260430, Kia EV6 KOR 260902, Kia Niro EV CAN 260206 |
| `framework.HevFlag.dcChargeMinutes` | field | `static NOT_CHAR_QUICK_REM_TIME_EV`: int | the car's estimate of a DC fast charge to the DC target, minutes (the EV screen's estimate) | not on Genesis G70 USA 260507, Hyundai Ioniq 6 CAN 260206, Hyundai Ioniq 6 USA 260507, Hyundai Elantra USA 260507, Hyundai Palisade USA 260507, Kia EV6 IND 260430, Kia EV6 KOR 260902, Kia Niro EV CAN 260206 |
| `framework.HevFlag.climatePower` | field | `static DATC_CLMTPWRCNSMPTN_W`: int | climate control's power draw now, 20 W steps | not on Genesis G70 USA 260507, Hyundai Ioniq 6 CAN 260206, Hyundai Ioniq 6 USA 260507, Hyundai Elantra USA 260507, Hyundai Palisade USA 260507, Kia EV6 IND 260430, Kia EV6 KOR 260902, Kia Niro EV CAN 260206 |
| `framework.HevFlag.otherElectronicsPower` | field | `static PWR_OTHER_ECU`: int | the electronics' and accessories' power draw now, 10 W steps | not on Genesis G70 USA 260507, Hyundai Ioniq 6 CAN 260206, Hyundai Ioniq 6 USA 260507, Hyundai Elantra USA 260507, Hyundai Palisade USA 260507, Kia EV6 IND 260430, Kia EV6 KOR 260902, Kia Niro EV CAN 260206 |
| `framework.HevFlag.compressorPower` | field | `static PWR_E_COMPRESSOR`: int | the A/C compressor's power draw now, 10 W steps (the Creta Electric's consumption screen shows it as Climate) | not on Genesis G70 BRA 260415, Genesis G70 CAN 260903, Genesis G70 KOR 260902, Genesis G70 MES 260326, Genesis G70 USA 260507, Genesis G70 2023 KOR 260902, Genesis G70 2024 MES 260326, Genesis G70 2025-26 USA 260903, Hyundai Inster JPN 260729, Hyundai Ioniq 6 CAN 260206, Hyundai Ioniq 6 KOR 260902, Hyundai Ioniq 6 SGP 260907, Hyundai Ioniq 6 USA 260507, Hyundai Ioniq 6 USA 260903, Hyundai Elantra N USA 260903, Hyundai Avante 2023+, Casper Electric, Porter II KOR 260902, Hyundai Elantra USA 260507, Hyundai Creta, Kona Electric, Palisade BRA 260415, Hyundai Elantra, Sonata, Santa Fe, Kona, Ioniq, Venue, Veloster N, Palisade 2020-22 CAN 260206, Hyundai Avante, Sonata, Grandeur, Santa Fe, Palisade, Ioniq, Kona, Veloster N, Venue KOR 260902, Hyundai Elantra, Sonata, Santa Fe, Kona, Ioniq, Venue, Veloster N, Palisade 2020-22 USA 260507, Hyundai Elantra, Sonata, Santa Fe, Kona, Ioniq, Venue, Veloster N, Palisade 2020-22 USA 260903, Hyundai Stargazer Cartenz X IDN 260907, Hyundai Palisade USA 260507, Hyundai Tucson (and Hybrid, Plug-in Hybrid), Santa Cruz, Palisade 2023, Kona Electric 2022-23, Kona N, Elantra N, Venue USA 260903, Hyundai Ioniq 5 CAN 260206, Hyundai Ioniq 5 KOR 260902, Hyundai Ioniq 5 USA 260507, Hyundai Ioniq 5 USA 260903, Hyundai Tucson, Palisade, Staria, Casper, Venue, Avante N, Kona N, Porter II EV KOR 260902, Hyundai Kona USA 260903, Kia K3, K8, Carnival, Sportage, Niro, Mohave, Seltos, Ray, Bongo III EV KOR 260902, Kia EV6 CAN 260206, Kia EV6 IND 260430, Kia EV6 KOR 260902, Kia EV6 USA 260507, Kia EV6 USA 260903, Kia Carnival USA 260507, Kia K5, Sorento, Stinger, Soul, Seltos 2021, Niro 2020-21, Telluride 2020-21 CAN 260206, Kia K5, Sorento, Stinger, Seltos, Soul, Niro, Mohave, K7, Morning, Ray KOR 260902, Kia K5, Sorento, Stinger, Soul, Seltos 2021, Niro 2020-22, Cadenza, Telluride 2020-21 USA 260507, Kia K5, Sorento, Stinger, Soul, Seltos 2021, Niro 2020-22, Cadenza, Telluride 2020-21 USA 260903, Kia Sportage (and Hybrid, Plug-in Hybrid), Forte, Carnival 2022, Niro Hybrid and Plug-in Hybrid, Soul, Seltos 2024 USA 260507, Kia Sportage (and Hybrid, Plug-in Hybrid), Carnival, Forte, Soul, Seltos 2024, Telluride 2023, Niro 2023 USA 260903, Kia Telluride USA 260507, Kia Niro EV CAN 260206, Kia Niro 2025, Bongo III KOR 260902, Kia Niro 2025-26 (EV, Hybrid, Plug-in Hybrid) USA 261020, Kia Niro, Sportage, Carnival, Telluride, Forte, Soul, Seltos 2024 CAN 260206, Kia Niro EV USA 260507 |
| `framework.HevFlag.addedRangeClimateOff` | field | `static ADDED_DIST_DATC_OFF`: int | bits 8-23: the range now, km; bits 0-7: the km the climate's off would add (the Creta Electric's EV app reads its range here) | not on Genesis G70 BRA 260415, Genesis G70 CAN 260903, Genesis G70 KOR 260902, Genesis G70 MES 260326, Genesis G70 USA 260507, Genesis G70 2023 KOR 260902, Genesis G70 2024 MES 260326, Genesis G70 2025-26 USA 260903, Hyundai Inster JPN 260729, Hyundai Ioniq 6 CAN 260206, Hyundai Ioniq 6 KOR 260902, Hyundai Ioniq 6 SGP 260907, Hyundai Ioniq 6 USA 260507, Hyundai Ioniq 6 USA 260903, Hyundai Elantra N USA 260903, Hyundai Avante 2023+, Casper Electric, Porter II KOR 260902, Hyundai Elantra USA 260507, Hyundai Creta, Kona Electric, Palisade BRA 260415, Hyundai Elantra, Sonata, Santa Fe, Kona, Ioniq, Venue, Veloster N, Palisade 2020-22 CAN 260206, Hyundai Avante, Sonata, Grandeur, Santa Fe, Palisade, Ioniq, Kona, Veloster N, Venue KOR 260902, Hyundai Elantra, Sonata, Santa Fe, Kona, Ioniq, Venue, Veloster N, Palisade 2020-22 USA 260507, Hyundai Elantra, Sonata, Santa Fe, Kona, Ioniq, Venue, Veloster N, Palisade 2020-22 USA 260903, Hyundai Stargazer Cartenz X IDN 260907, Hyundai Palisade USA 260507, Hyundai Tucson (and Hybrid, Plug-in Hybrid), Santa Cruz, Palisade 2023, Kona Electric 2022-23, Kona N, Elantra N, Venue USA 260903, Hyundai Ioniq 5 CAN 260206, Hyundai Ioniq 5 KOR 260902, Hyundai Ioniq 5 USA 260507, Hyundai Ioniq 5 USA 260903, Hyundai Tucson, Palisade, Staria, Casper, Venue, Avante N, Kona N, Porter II EV KOR 260902, Hyundai Kona USA 260903, Kia K3, K8, Carnival, Sportage, Niro, Mohave, Seltos, Ray, Bongo III EV KOR 260902, Kia EV6 CAN 260206, Kia EV6 IND 260430, Kia EV6 KOR 260902, Kia EV6 USA 260507, Kia EV6 USA 260903, Kia Carnival USA 260507, Kia K5, Sorento, Stinger, Soul, Seltos 2021, Niro 2020-21, Telluride 2020-21 CAN 260206, Kia K5, Sorento, Stinger, Seltos, Soul, Niro, Mohave, K7, Morning, Ray KOR 260902, Kia K5, Sorento, Stinger, Soul, Seltos 2021, Niro 2020-22, Cadenza, Telluride 2020-21 USA 260507, Kia K5, Sorento, Stinger, Soul, Seltos 2021, Niro 2020-22, Cadenza, Telluride 2020-21 USA 260903, Kia Sportage (and Hybrid, Plug-in Hybrid), Forte, Carnival 2022, Niro Hybrid and Plug-in Hybrid, Soul, Seltos 2024 USA 260507, Kia Sportage (and Hybrid, Plug-in Hybrid), Carnival, Forte, Soul, Seltos 2024, Telluride 2023, Niro 2023 USA 260903, Kia Telluride USA 260507, Kia Niro EV CAN 260206, Kia Niro 2025, Bongo III KOR 260902, Kia Niro 2025-26 (EV, Hybrid, Plug-in Hybrid) USA 261020, Kia Niro, Sportage, Carnival, Telluride, Forte, Soul, Seltos 2024 CAN 260206, Kia Niro EV USA 260507 |
| `framework.HevFlag.rangeHidden` | field | `static DISPLAY_DTE_OFF`: int | 1 while the cluster hides its range | not on Genesis G70 BRA 260415, Genesis G70 CAN 260903, Genesis G70 KOR 260902, Genesis G70 MES 260326, Genesis G70 USA 260507, Genesis G70 2023 KOR 260902, Genesis G70 2024 MES 260326, Genesis G70 2025-26 USA 260903, Hyundai Inster JPN 260729, Hyundai Ioniq 6 CAN 260206, Hyundai Ioniq 6 KOR 260902, Hyundai Ioniq 6 SGP 260907, Hyundai Ioniq 6 USA 260507, Hyundai Ioniq 6 USA 260903, Hyundai Elantra N USA 260903, Hyundai Avante 2023+, Casper Electric, Porter II KOR 260902, Hyundai Elantra USA 260507, Hyundai Creta, Kona Electric, Palisade BRA 260415, Hyundai Elantra, Sonata, Santa Fe, Kona, Ioniq, Venue, Veloster N, Palisade 2020-22 CAN 260206, Hyundai Avante, Sonata, Grandeur, Santa Fe, Palisade, Ioniq, Kona, Veloster N, Venue KOR 260902, Hyundai Elantra, Sonata, Santa Fe, Kona, Ioniq, Venue, Veloster N, Palisade 2020-22 USA 260507, Hyundai Elantra, Sonata, Santa Fe, Kona, Ioniq, Venue, Veloster N, Palisade 2020-22 USA 260903, Hyundai Stargazer Cartenz X IDN 260907, Hyundai Palisade USA 260507, Hyundai Tucson (and Hybrid, Plug-in Hybrid), Santa Cruz, Palisade 2023, Kona Electric 2022-23, Kona N, Elantra N, Venue USA 260903, Hyundai Ioniq 5 CAN 260206, Hyundai Ioniq 5 KOR 260902, Hyundai Ioniq 5 USA 260507, Hyundai Ioniq 5 USA 260903, Hyundai Tucson, Palisade, Staria, Casper, Venue, Avante N, Kona N, Porter II EV KOR 260902, Hyundai Kona USA 260903, Kia K3, K8, Carnival, Sportage, Niro, Mohave, Seltos, Ray, Bongo III EV KOR 260902, Kia EV6 CAN 260206, Kia EV6 IND 260430, Kia EV6 KOR 260902, Kia EV6 USA 260507, Kia EV6 USA 260903, Kia Carnival USA 260507, Kia K5, Sorento, Stinger, Soul, Seltos 2021, Niro 2020-21, Telluride 2020-21 CAN 260206, Kia K5, Sorento, Stinger, Seltos, Soul, Niro, Mohave, K7, Morning, Ray KOR 260902, Kia K5, Sorento, Stinger, Soul, Seltos 2021, Niro 2020-22, Cadenza, Telluride 2020-21 USA 260507, Kia K5, Sorento, Stinger, Soul, Seltos 2021, Niro 2020-22, Cadenza, Telluride 2020-21 USA 260903, Kia Sportage (and Hybrid, Plug-in Hybrid), Forte, Carnival 2022, Niro Hybrid and Plug-in Hybrid, Soul, Seltos 2024 USA 260507, Kia Sportage (and Hybrid, Plug-in Hybrid), Carnival, Forte, Soul, Seltos 2024, Telluride 2023, Niro 2023 USA 260903, Kia Telluride USA 260507, Kia Niro EV CAN 260206, Kia Niro 2025, Bongo III KOR 260902, Kia Niro 2025-26 (EV, Hybrid, Plug-in Hybrid) USA 261020, Kia Niro, Sportage, Carnival, Telluride, Forte, Soul, Seltos 2024 CAN 260206, Kia Niro EV USA 260507 |
| `framework.HevFlag.batteryCompressorPower` | field | `static DATC_BATTERYCOMPPWRCON_W`: int | the compressor's power draw for the battery now (conditioning or cooling), 20 W steps | not on Genesis G70 USA 260507, Hyundai Ioniq 6 CAN 260206, Hyundai Ioniq 6 USA 260507, Hyundai Elantra USA 260507, Hyundai Palisade USA 260507, Kia EV6 IND 260430, Kia EV6 KOR 260902, Kia Niro EV CAN 260206 |
| `framework.RegulationActivityManager` | class | `com.hkmc.regulation.RegulationActivityManager` | the car's driving restriction (video and the like while moving) | all |
| `framework.RegulationActivityManager.getInstance` | method | `static getInstance(android.content.Context)` → framework.RegulationActivityManager |  | all |
| `framework.RegulationActivityManager.status` | method | `getStatus()` → int | 1 while the driving restriction is on | all |
| `framework.RegulationActivityManager.showPopup` | method | `showRegulationPopup(String)` → void | the car's own "not while driving" popup | all |
| `framework.HscanService` | class | `com.hkmc.telematics.hscan.tm_interface.ITM_HSCANService` | the telematics CAN readings (tm_hscan_service, com.hkmc.ext.hcan library) | all |
| `framework.HscanServiceStub` | class | `com.hkmc.telematics.hscan.tm_interface.ITM_HSCANService$Stub` |  | all |
| `framework.HscanServiceStub.asInterface` | method | `static asInterface(android.os.IBinder)` → framework.HscanService |  | all |
| `framework.HscanService.carSpeed` | method | `getCarSpeed(byte)` → float | speed; argument 0 = km/h | all |
| `framework.HscanService.isMoving` | method | `IsCarMoving()` → boolean |  | all |
| `framework.HscanService.steeringAngle` | method | `navi_getSasAngleVal()` → float | raw steering angle: signed 16-bit, 0.1 degree (Steering Arcade's, checked on a car; getSasAngleVal gives degrees but its left-turn form is unseen) | all |
| `framework.HscanService.acceleratorPedal` | method | `getAccelPdlVal()` → float |  | all |
| `framework.HscanService.brakePressure` | method | `getCylPrsrVal()` → float |  | all |
| `framework.HscanService.battery12vStateOfCharge` | method | `getBatSoc()` → int | 12V battery state of charge, % | all |
| `framework.HscanService.highVoltageBatteryHealth` | method | `getXEV_Bms_GDS_SOH()` → int |  | all |
| `framework.HscanService.chargingStatus` | method | `getChargingStatus()` → int |  | all |
| `framework.HscanService.battery12vSensorState` | method | `getBATSNSRState()` → byte | 12V battery sensor's state (raw) | not on Kia EV6 KOR 260902 |
| `framework.HscanService.battery12vSensorInvalid` | method | `getBATSNSRInvalid()` → byte | 12V battery sensor's invalid flag (raw) | not on Kia EV6 KOR 260902 |
| `framework.HscanService.battery12vSensorError` | method | `getBATSNSRError()` → byte | 12V battery sensor's error flag (raw) | not on Kia EV6 KOR 260902 |
| `framework.HscanService.battery12vSaver` | method | `get_BAT_AuxBattOpt()` → byte | the Auxiliary Battery Saver option (raw) | not on Kia EV6 KOR 260902 |
| `framework.HscanService.driverSeatBelt` | method | `getDrvStBltSwSta()` → int | driver's seat belt switch: 1 buckled | not on Genesis G70 BRA 260415, Genesis G70 CAN 260903, Genesis G70 KOR 260902, Genesis G70 MES 260326, Genesis G70 USA 260507, Genesis G70 2023 KOR 260902, Genesis G70 2024 MES 260326, Genesis G70 2025-26 USA 260903, Hyundai Inster JPN 260729, Hyundai Ioniq 6 CAN 260206, Hyundai Ioniq 6 KOR 260902, Hyundai Ioniq 6 SGP 260907, Hyundai Ioniq 6 USA 260507, Hyundai Ioniq 6 USA 260903, Hyundai Elantra N USA 260903, Hyundai Avante 2023+, Casper Electric, Porter II KOR 260902, Hyundai Elantra USA 260507, Hyundai Creta, Kona Electric, Palisade BRA 260415, Hyundai Elantra, Sonata, Santa Fe, Kona, Ioniq, Venue, Veloster N, Palisade 2020-22 CAN 260206, Hyundai Avante, Sonata, Grandeur, Santa Fe, Palisade, Ioniq, Kona, Veloster N, Venue KOR 260902, Hyundai Elantra, Sonata, Santa Fe, Kona, Ioniq, Venue, Veloster N, Palisade 2020-22 USA 260507, Hyundai Elantra, Sonata, Santa Fe, Kona, Ioniq, Venue, Veloster N, Palisade 2020-22 USA 260903, Hyundai Stargazer Cartenz X IDN 260907, Hyundai Palisade USA 260507, Hyundai Tucson (and Hybrid, Plug-in Hybrid), Santa Cruz, Palisade 2023, Kona Electric 2022-23, Kona N, Elantra N, Venue USA 260903, Hyundai Ioniq 5 CAN 260206, Hyundai Ioniq 5 KOR 260902, Hyundai Ioniq 5 USA 260507, Hyundai Ioniq 5 USA 260903, Hyundai Tucson, Palisade, Staria, Casper, Venue, Avante N, Kona N, Porter II EV KOR 260902, Hyundai Kona USA 260903, Kia K3, K8, Carnival, Sportage, Niro, Mohave, Seltos, Ray, Bongo III EV KOR 260902, Kia EV6 CAN 260206, Kia EV6 IND 260430, Kia EV6 KOR 260902, Kia EV6 USA 260507, Kia EV6 USA 260903, Kia Carnival USA 260507, Kia K5, Sorento, Stinger, Soul, Seltos 2021, Niro 2020-21, Telluride 2020-21 CAN 260206, Kia K5, Sorento, Stinger, Seltos, Soul, Niro, Mohave, K7, Morning, Ray KOR 260902, Kia K5, Sorento, Stinger, Soul, Seltos 2021, Niro 2020-22, Cadenza, Telluride 2020-21 USA 260507, Kia K5, Sorento, Stinger, Soul, Seltos 2021, Niro 2020-22, Cadenza, Telluride 2020-21 USA 260903, Kia Sportage (and Hybrid, Plug-in Hybrid), Forte, Carnival 2022, Niro Hybrid and Plug-in Hybrid, Soul, Seltos 2024 USA 260507, Kia Sportage (and Hybrid, Plug-in Hybrid), Carnival, Forte, Soul, Seltos 2024, Telluride 2023, Niro 2023 USA 260903, Kia Telluride USA 260507, Kia Niro EV CAN 260206, Kia Niro 2025, Bongo III KOR 260902, Kia Niro 2025-26 (EV, Hybrid, Plug-in Hybrid) USA 261020, Kia Niro, Sportage, Carnival, Telluride, Forte, Soul, Seltos 2024 CAN 260206, Kia Niro EV USA 260507 |
| `framework.HscanService.passengerSeatBelt` | method | `getAsstStBltSwSta()` → int | front passenger's seat belt switch: 1 buckled (0 with the ignition off on the Creta Electric) | not on Genesis G70 BRA 260415, Genesis G70 CAN 260903, Genesis G70 KOR 260902, Genesis G70 MES 260326, Genesis G70 USA 260507, Genesis G70 2023 KOR 260902, Genesis G70 2024 MES 260326, Genesis G70 2025-26 USA 260903, Hyundai Inster JPN 260729, Hyundai Ioniq 6 CAN 260206, Hyundai Ioniq 6 KOR 260902, Hyundai Ioniq 6 SGP 260907, Hyundai Ioniq 6 USA 260507, Hyundai Ioniq 6 USA 260903, Hyundai Elantra N USA 260903, Hyundai Avante 2023+, Casper Electric, Porter II KOR 260902, Hyundai Elantra USA 260507, Hyundai Creta, Kona Electric, Palisade BRA 260415, Hyundai Elantra, Sonata, Santa Fe, Kona, Ioniq, Venue, Veloster N, Palisade 2020-22 CAN 260206, Hyundai Avante, Sonata, Grandeur, Santa Fe, Palisade, Ioniq, Kona, Veloster N, Venue KOR 260902, Hyundai Elantra, Sonata, Santa Fe, Kona, Ioniq, Venue, Veloster N, Palisade 2020-22 USA 260507, Hyundai Elantra, Sonata, Santa Fe, Kona, Ioniq, Venue, Veloster N, Palisade 2020-22 USA 260903, Hyundai Stargazer Cartenz X IDN 260907, Hyundai Palisade USA 260507, Hyundai Tucson (and Hybrid, Plug-in Hybrid), Santa Cruz, Palisade 2023, Kona Electric 2022-23, Kona N, Elantra N, Venue USA 260903, Hyundai Ioniq 5 CAN 260206, Hyundai Ioniq 5 KOR 260902, Hyundai Ioniq 5 USA 260507, Hyundai Ioniq 5 USA 260903, Hyundai Tucson, Palisade, Staria, Casper, Venue, Avante N, Kona N, Porter II EV KOR 260902, Hyundai Kona USA 260903, Kia K3, K8, Carnival, Sportage, Niro, Mohave, Seltos, Ray, Bongo III EV KOR 260902, Kia EV6 CAN 260206, Kia EV6 IND 260430, Kia EV6 KOR 260902, Kia EV6 USA 260507, Kia EV6 USA 260903, Kia Carnival USA 260507, Kia K5, Sorento, Stinger, Soul, Seltos 2021, Niro 2020-21, Telluride 2020-21 CAN 260206, Kia K5, Sorento, Stinger, Seltos, Soul, Niro, Mohave, K7, Morning, Ray KOR 260902, Kia K5, Sorento, Stinger, Soul, Seltos 2021, Niro 2020-22, Cadenza, Telluride 2020-21 USA 260507, Kia K5, Sorento, Stinger, Soul, Seltos 2021, Niro 2020-22, Cadenza, Telluride 2020-21 USA 260903, Kia Sportage (and Hybrid, Plug-in Hybrid), Forte, Carnival 2022, Niro Hybrid and Plug-in Hybrid, Soul, Seltos 2024 USA 260507, Kia Sportage (and Hybrid, Plug-in Hybrid), Carnival, Forte, Soul, Seltos 2024, Telluride 2023, Niro 2023 USA 260903, Kia Telluride USA 260507, Kia Niro EV CAN 260206, Kia Niro 2025, Bongo III KOR 260902, Kia Niro 2025-26 (EV, Hybrid, Plug-in Hybrid) USA 261020, Kia Niro, Sportage, Carnival, Telluride, Forte, Soul, Seltos 2024 CAN 260206, Kia Niro EV USA 260507 |
| `framework.CarServices` | class | `com.hkmc.Service` | the car services' registered names | all |
| `framework.CarServices.system` | field | `static SYSTEM_SERVICE`: String |  | all |
| `framework.CarServices.hev` | field | `static HEV_SERVICE`: String |  | all |
| `framework.CarServices.regulation` | field | `static REGULATION_SERVICE`: String |  | all |
| `framework.HscanAdapter` | class | `com.hkmc.telematics.hscan.tm_interface.TM_HSCANAdapter` |  | all |
| `framework.HscanAdapter.serviceName` | field | `static TM_HSCAN_SERVICE`: String | tm_hscan_service | all |
| `framework.RegulationService` | class | `com.hkmc.regulation.IRegulationManager` |  | all |
| `framework.RegulationServiceStub` | class | `com.hkmc.regulation.IRegulationManager$Stub` |  | all |
| `framework.RegulationServiceStub.asInterface` | method | `static asInterface(android.os.IBinder)` → framework.RegulationService |  | all |
| `framework.RegulationService.status` | method | `getStatus()` → int | 1 while the driving restriction is on | all |
| `framework.HkmcLoader` | class | `com.hkmc.internal.Loader` | loads the car's own framework jars in system_server | all |
| `framework.HkmcLoader.automotiveService` | method | `static getAutomotiveServiceJar(android.content.Context)` → framework.HkmcLoader | system_server's loader for automotive-service.jar (the car services, key dispatch) | all |
| `framework.HkmcLoader.classLoader` | field | `mClassLoader`: ClassLoader |  | all |
| `framework.ModeManagerService` | class | `com.hkmc.micom.ModeManagerService` | the car's mode and key service (automotive-service.jar, in system_server) | all |
| `framework.ModeManagerService.interceptKeyQueueing` | method | `interceptKeyBeforeQueueing(android.view.InputChannel, int, int, int, int, int, int, int, int)` → int | every key, first: (focus, action, flags, deviceId, keyCode, scanCode, metaState, repeatCount, policyFlags); -1 drops it | all |
| `framework.WindowManagerService` | class | `com.android.server.wm.WindowManagerService` | Android's window manager (services.jar, in system_server) | all |
| `framework.WindowManagerService.interceptKey` | method | `interceptKey(android.view.KeyEvent)` → int | HKMC's key entry: the key policy's dispatch step hands it every key once Android is up and it passes the key to the car's key dispatcher; negative: the key is used up. A key put back with InputManager.injectInputEvent comes through here again | all |
| `framework.ModeKeyDispatcher` | class | `com.hkmc.micom.ModeKeyDispatcher` | the car's key dispatcher (automotive-service.jar, in system_server): WindowManagerService.interceptKey hands it every key | all |
| `framework.ModeKeyDispatcher.interceptKey` | method | `interceptKeyFromAndroid(android.view.InputChannel, int, int, int, int, int, int, int, int)` → int | every key once Android is up, from the key policy's dispatch step (the queueing step calls it only before boot): (focus, action, flags, deviceId, keyCode, scanCode, metaState, repeatCount, 0); negative: the key is used up. ModeManagerService.interceptKeyBefore* aren't called on 260507 | all |
| `framework.ModeManagerService.interceptKeyDispatching` | method | `interceptKeyBeforeDispatching(android.view.InputChannel, int, int, int, int, int, int, int, int)` → int |  | all |
| `framework.CarServices.bcm` | field | `static BCM_SERVICE`: String |  | all |
| `framework.CarServices.usm` | field | `static USM_SERVICE`: String |  | all |
| `framework.CarServices.vr` | field | `static VR_SERVICE`: String |  | all |
| `framework.CarServices.pgs` | field | `static PGS_SERVICE`: String |  | all |
| `framework.CarServices.factory` | field | `static FACTORY_SERVICE`: String |  | all |
| `framework.BcmService` | class | `com.hkmc.bcm.IBCMService` | body control (doors, lights) | all |
| `framework.BcmServiceStub` | class | `com.hkmc.bcm.IBCMService$Stub` |  | all |
| `framework.BcmServiceStub.asInterface` | method | `static asInterface(android.os.IBinder)` → framework.BcmService |  | all |
| `framework.BcmService.chargeDoor` | method | `requestChargeLockDoor(boolean)` → void | the charge door, as Kia Connect's remote command (false opens, per Charge Port Button) | all |
| `framework.UsmService` | class | `com.hkmc.usm.IUSMService` | the owner's vehicle settings (USM) | all |
| `framework.UsmServiceStub` | class | `com.hkmc.usm.IUSMService$Stub` |  | all |
| `framework.UsmServiceStub.asInterface` | method | `static asInterface(android.os.IBinder)` → framework.UsmService |  | all |
| `framework.UsmService.driverSeatHeat` | method | `setFrontSeatHeatDrvStep(int)` → void | driver seat heat step: 2 off, 6 low, 7 medium, 8 high (Cold-start Heat, on a car) | all |
| `framework.UsmService.passengerSeatHeat` | method | `setFrontSeatHeatAstStep(int)` → void |  | all |
| `framework.UsmService.driverSeatHeatState` | method | `getFrontSeatHeat_DrvState()` → int |  | all |
| `framework.UsmService.passengerSeatHeatState` | method | `getFrontSeatHeat_AstState()` → int |  | all |
| `framework.UsmService.driverSeatHeatOption` | method | `getFrontSeatHeat_DrvOption()` → int |  | all |
| `framework.UsmService.passengerSeatHeatOption` | method | `getFrontSeatHeat_AstOption()` → int |  | all |
| `framework.VrService` | class | `com.hkmc.vr.IVRService` | voice commands' vehicle path | all |
| `framework.VrServiceStub` | class | `com.hkmc.vr.IVRService$Stub` |  | all |
| `framework.VrServiceStub.asInterface` | method | `static asInterface(android.os.IBinder)` → framework.VrService |  | all |
| `framework.VrService.wheelHeat` | method | `set_StrgWhlHeated_Cmd_AVN(int)` → void | steering wheel heat, 1 on 0 off: what "turn on the heated steering wheel" sends | all |
| `framework.SystemService.ambientLightSetting` | method | `setSMLConfiguration(int, int)` → void | ambient light setting (5: brightness) | all |
| `framework.SystemService.ambientLightColor` | method | `setSMLRGB(byte[], byte[], byte[])` → void | ambient light colour: {0,r},{0,g},{0,b} | all |
| `framework.SystemService.ambientLightStatus` | method | `requestSMLStatus()` → void |  | all |
| `framework.HevService.batteryConditioningStation` | method | `setBattCondEvStation(int, int)` → void | battery conditioning: "routed to a charging station" (2,3 start; 0,0 stop), as the navigation sends | all |
| `framework.HevService.batteryConditioningRouteDistance` | method | `setBattCondRouteDis(int)` → void |  | all |
| `framework.HevService.batteryConditioningRemainingTime` | method | `setBattCondRemainTime(int)` → void |  | all |
| `framework.PgsService` | class | `com.hkmc.pgs.IPgsService` | parking guidance (cameras) | all |
| `framework.PgsServiceStub` | class | `com.hkmc.pgs.IPgsService$Stub` |  | all |
| `framework.PgsServiceStub.asInterface` | method | `static asInterface(android.os.IBinder)` → framework.PgsService |  | all |
| `framework.PgsService.requestGuideLines` | method | `requestGuideLineState(int)` → void | rear camera guide lines: 1 off, 2 on | all |
| `framework.PgsService.guideLines` | method | `getRvmGuideLineState()` → int |  | all |
| `framework.FactoryService` | class | `com.hkmc.factory.IMicomFactoryService` | factory functions (Engineering Mode) | all |
| `framework.FactoryServiceStub` | class | `com.hkmc.factory.IMicomFactoryService$Stub` |  | all |
| `framework.FactoryServiceStub.asInterface` | method | `static asInterface(android.os.IBinder)` → framework.FactoryService |  | all |
| `framework.FactoryService.hideConsentScreen` | method | `hideConsentScreen()` → void | hides the startup notice; no known inverse | all |
| `framework.CarServices.micomData` | field | `static MICOMDATA_SERVICE`: String |  | all |
| `framework.MicomDataService` | class | `com.hkmc.micom.IMicomDataService` | the car's raw MICOM data service: per-category frame callbacks (HMG-API only listens; its send method isn't mapped) | all |
| `framework.MicomDataServiceStub` | class | `com.hkmc.micom.IMicomDataService$Stub` |  | all |
| `framework.MicomDataServiceStub.asInterface` | method | `static asInterface(android.os.IBinder)` → framework.MicomDataService |  | all |
| `framework.MicomDataService.register` | method | `registerCallback(String, byte, com.hkmc.micom.IMicomDataCallback)` → boolean | frames of one category (CID) to a callback: onEvent(cid, funcH, funcL, data) | all |
| `framework.MicomDataService.unregister` | method | `unregisterCallback(String, byte, com.hkmc.micom.IMicomDataCallback)` → boolean |  | all |
| `framework.MicomDataCallbackStub` | class | `com.hkmc.micom.IMicomDataCallback$Stub` | HMG-API's MICOM watch extends it (compiled against core/runtime/stubs) | all |
| `framework.BcmService.driverSeatHeatState` | method | `getDrvSeatHeatState()` → int | driver seat climate step: 2 off, 3-5 ventilation low-high, 6-8 heater low-high (BCMConstants DrvSeatHeatState; the settings service answers -1 on the EV6) | all |
| `framework.BcmService.passengerSeatHeatState` | method | `getAstSeatHeatState()` → int |  | all |
| `framework.BcmService.rearLeftSeatHeatState` | method | `getRLSeatHeatState()` → int |  | all |
| `framework.BcmService.rearRightSeatHeatState` | method | `getRRSeatHeatState()` → int |  | all |
| `framework.UsmService.rearLeftSeatHeat` | method | `setRearSeatHeatLeftStep(int)` → void | rear left seat climate step (as the front ones) | all |
| `framework.UsmService.rearRightSeatHeat` | method | `setRearSeatHeatRightStep(int)` → void |  | all |
| `framework.BcmListener` | class | `com.hkmc.bcm.IBCMListener` |  | all |
| `framework.BcmListenerStub` | class | `com.hkmc.bcm.IBCMListener$Stub` | HMG-API answers its callbacks with a plain binder (only the ones it reads) | all |
| `framework.BcmListenerStub.asInterface` | method | `static asInterface(android.os.IBinder)` → framework.BcmListener |  | all |
| `framework.BcmListenerStub.heating` | field | `static TRANSACTION_onRemoteTeleHeatingStatusChanged`: int | onRemoteTeleHeatingStatusChanged(steering wheel heat state, rear defogger state): sent on registration and on change; no getter has it | all |
| `framework.BcmListenerStub.driveMode` | field | `static TRANSACTION_onDriveModeChanged`: int | onDriveModeChanged(drive mode): sent on registration and on change; never call getDriveMode, which asks the car and can show the drive mode pop-up | not on Genesis G70 USA 260507, Hyundai Ioniq 6 CAN 260206, Hyundai Ioniq 6 USA 260507, Hyundai Elantra USA 260507, Hyundai Palisade USA 260507, Kia EV6 IND 260430, Kia EV6 KOR 260902, Kia Niro EV CAN 260206 |
| `framework.BcmService.registerListener` | method | `registerBCMListener(framework.BcmListener, android.os.IBinder)` → void |  | all |
| `framework.CarServices.datc` | field | `static DATC_SERVICE`: String |  | all |
| `framework.DatcService` | class | `com.hkmc.datc.IDATCService` | climate control | all |
| `framework.DatcServiceStub` | class | `com.hkmc.datc.IDATCService$Stub` |  | all |
| `framework.DatcServiceStub.asInterface` | method | `static asInterface(android.os.IBinder)` → framework.DatcService |  | all |
| `framework.DatcListener` | class | `com.hkmc.datc.IDATCListener` |  | all |
| `framework.DatcListenerStub` | class | `com.hkmc.datc.IDATCListener$Stub` |  | all |
| `framework.DatcListenerStub.asInterface` | method | `static asInterface(android.os.IBinder)` → framework.DatcListener |  | all |
| `framework.DatcListenerStub.status` | field | `static TRANSACTION_onDatcStatus`: int | onDatcStatus(DatcStatus): the climate status, sent on registration and on change | all |
| `framework.DatcListenerStub.temperature` | field | `static TRANSACTION_onTemperatureInformation`: int | onTemperatureInformation's transaction code: (float, int) pairs, the driver's set temperature first, the front passenger's third | not on Genesis G70 BRA 260415, Genesis G70 CAN 260903, Genesis G70 KOR 260902, Genesis G70 MES 260326, Genesis G70 USA 260507, Genesis G70 2023 KOR 260902, Genesis G70 2024 MES 260326, Genesis G70 2025-26 USA 260903, Hyundai Inster JPN 260729, Hyundai Ioniq 6 CAN 260206, Hyundai Ioniq 6 KOR 260902, Hyundai Ioniq 6 SGP 260907, Hyundai Ioniq 6 USA 260507, Hyundai Ioniq 6 USA 260903, Hyundai Elantra N USA 260903, Hyundai Avante 2023+, Casper Electric, Porter II KOR 260902, Hyundai Elantra USA 260507, Hyundai Creta, Kona Electric, Palisade BRA 260415, Hyundai Elantra, Sonata, Santa Fe, Kona, Ioniq, Venue, Veloster N, Palisade 2020-22 CAN 260206, Hyundai Avante, Sonata, Grandeur, Santa Fe, Palisade, Ioniq, Kona, Veloster N, Venue KOR 260902, Hyundai Elantra, Sonata, Santa Fe, Kona, Ioniq, Venue, Veloster N, Palisade 2020-22 USA 260507, Hyundai Elantra, Sonata, Santa Fe, Kona, Ioniq, Venue, Veloster N, Palisade 2020-22 USA 260903, Hyundai Stargazer Cartenz X IDN 260907, Hyundai Palisade USA 260507, Hyundai Tucson (and Hybrid, Plug-in Hybrid), Santa Cruz, Palisade 2023, Kona Electric 2022-23, Kona N, Elantra N, Venue USA 260903, Hyundai Ioniq 5 CAN 260206, Hyundai Ioniq 5 KOR 260902, Hyundai Ioniq 5 USA 260507, Hyundai Ioniq 5 USA 260903, Hyundai Tucson, Palisade, Staria, Casper, Venue, Avante N, Kona N, Porter II EV KOR 260902, Hyundai Kona USA 260903, Kia K3, K8, Carnival, Sportage, Niro, Mohave, Seltos, Ray, Bongo III EV KOR 260902, Kia EV6 CAN 260206, Kia EV6 IND 260430, Kia EV6 KOR 260902, Kia EV6 USA 260507, Kia EV6 USA 260903, Kia Carnival USA 260507, Kia K5, Sorento, Stinger, Soul, Seltos 2021, Niro 2020-21, Telluride 2020-21 CAN 260206, Kia K5, Sorento, Stinger, Seltos, Soul, Niro, Mohave, K7, Morning, Ray KOR 260902, Kia K5, Sorento, Stinger, Soul, Seltos 2021, Niro 2020-22, Cadenza, Telluride 2020-21 USA 260507, Kia K5, Sorento, Stinger, Soul, Seltos 2021, Niro 2020-22, Cadenza, Telluride 2020-21 USA 260903, Kia Sportage (and Hybrid, Plug-in Hybrid), Forte, Carnival 2022, Niro Hybrid and Plug-in Hybrid, Soul, Seltos 2024 USA 260507, Kia Sportage (and Hybrid, Plug-in Hybrid), Carnival, Forte, Soul, Seltos 2024, Telluride 2023, Niro 2023 USA 260903, Kia Telluride USA 260507, Kia Niro EV CAN 260206, Kia Niro 2025, Bongo III KOR 260902, Kia Niro 2025-26 (EV, Hybrid, Plug-in Hybrid) USA 261020, Kia Niro, Sportage, Carnival, Telluride, Forte, Soul, Seltos 2024 CAN 260206, Kia Niro EV USA 260507 |
| `framework.DatcService.registerListener` | method | `registerDATCListener(framework.DatcListener, android.os.IBinder)` → void |  | all |
| `framework.DatcService.voiceClimateValue` | method | `getVRClimateStatus(int)` → float | (DATCFlag) one climate value from the service's cache: 2 driver set temperature, 5 blower, 6 mode, 8 auto, 9 A/C, 12 on/off, 13 unit; -1 an unsupported flag | not on Genesis G70 USA 260507, Hyundai Ioniq 6 CAN 260206, Hyundai Ioniq 6 USA 260507, Hyundai Elantra USA 260507, Hyundai Palisade USA 260507, Kia EV6 IND 260430, Kia EV6 KOR 260902, Kia Niro EV CAN 260206 |
| `framework.DatcService.isUnitCelsius` | method | `isUnitCelsius(int)` → boolean | (unit) whether climate control's temperature unit is Celsius | not on Genesis G70 USA 260507, Hyundai Ioniq 6 CAN 260206, Hyundai Ioniq 6 USA 260507, Hyundai Elantra USA 260507, Hyundai Palisade USA 260507, Kia EV6 IND 260430, Kia EV6 KOR 260902, Kia Niro EV CAN 260206 |
| `framework.DatcStatus` | class | `com.hkmc.datc.DatcStatus` |  | all |
| `framework.DatcStatus.creator` | field | `static CREATOR`: android.os.Parcelable$Creator |  | all |
| `framework.DatcStatus.outsideTempFahrenheit` | method | `getAmbientTempF()` → float | outside temperature, Fahrenheit (what the cluster shows on a US car: 73.0 for 73 F) | all |
| `framework.DatcStatus.outsideTempCelsius` | method | `getAmbientTempC()` → float |  | all |
| `framework.DatcStatus.outsideTempCelsiusState` | method | `getAmbientTempStateC()` → int | 255: the Celsius value isn't valid (a US car fills Fahrenheit) | all |
| `framework.DatcStatus.operation` | method | `getOperationStatus()` → int | DatcOperationState: 0 off, 1 normal (on), 2 system off, 3 self-diagnosis, 4 AQS, 7 invalid | not on Genesis G70 BRA 260415, Genesis G70 CAN 260903, Genesis G70 KOR 260902, Genesis G70 MES 260326, Genesis G70 USA 260507, Genesis G70 2023 KOR 260902, Genesis G70 2024 MES 260326, Genesis G70 2025-26 USA 260903, Hyundai Inster JPN 260729, Hyundai Ioniq 6 CAN 260206, Hyundai Ioniq 6 KOR 260902, Hyundai Ioniq 6 SGP 260907, Hyundai Ioniq 6 USA 260507, Hyundai Ioniq 6 USA 260903, Hyundai Elantra N USA 260903, Hyundai Avante 2023+, Casper Electric, Porter II KOR 260902, Hyundai Elantra USA 260507, Hyundai Creta, Kona Electric, Palisade BRA 260415, Hyundai Elantra, Sonata, Santa Fe, Kona, Ioniq, Venue, Veloster N, Palisade 2020-22 CAN 260206, Hyundai Avante, Sonata, Grandeur, Santa Fe, Palisade, Ioniq, Kona, Veloster N, Venue KOR 260902, Hyundai Elantra, Sonata, Santa Fe, Kona, Ioniq, Venue, Veloster N, Palisade 2020-22 USA 260507, Hyundai Elantra, Sonata, Santa Fe, Kona, Ioniq, Venue, Veloster N, Palisade 2020-22 USA 260903, Hyundai Stargazer Cartenz X IDN 260907, Hyundai Palisade USA 260507, Hyundai Tucson (and Hybrid, Plug-in Hybrid), Santa Cruz, Palisade 2023, Kona Electric 2022-23, Kona N, Elantra N, Venue USA 260903, Hyundai Ioniq 5 CAN 260206, Hyundai Ioniq 5 KOR 260902, Hyundai Ioniq 5 USA 260507, Hyundai Ioniq 5 USA 260903, Hyundai Tucson, Palisade, Staria, Casper, Venue, Avante N, Kona N, Porter II EV KOR 260902, Hyundai Kona USA 260903, Kia K3, K8, Carnival, Sportage, Niro, Mohave, Seltos, Ray, Bongo III EV KOR 260902, Kia EV6 CAN 260206, Kia EV6 IND 260430, Kia EV6 KOR 260902, Kia EV6 USA 260507, Kia EV6 USA 260903, Kia Carnival USA 260507, Kia K5, Sorento, Stinger, Soul, Seltos 2021, Niro 2020-21, Telluride 2020-21 CAN 260206, Kia K5, Sorento, Stinger, Seltos, Soul, Niro, Mohave, K7, Morning, Ray KOR 260902, Kia K5, Sorento, Stinger, Soul, Seltos 2021, Niro 2020-22, Cadenza, Telluride 2020-21 USA 260507, Kia K5, Sorento, Stinger, Soul, Seltos 2021, Niro 2020-22, Cadenza, Telluride 2020-21 USA 260903, Kia Sportage (and Hybrid, Plug-in Hybrid), Forte, Carnival 2022, Niro Hybrid and Plug-in Hybrid, Soul, Seltos 2024 USA 260507, Kia Sportage (and Hybrid, Plug-in Hybrid), Carnival, Forte, Soul, Seltos 2024, Telluride 2023, Niro 2023 USA 260903, Kia Telluride USA 260507, Kia Niro EV CAN 260206, Kia Niro 2025, Bongo III KOR 260902, Kia Niro 2025-26 (EV, Hybrid, Plug-in Hybrid) USA 261020, Kia Niro, Sportage, Carnival, Telluride, Forte, Soul, Seltos 2024 CAN 260206, Kia Niro EV USA 260507 |
| `framework.DatcStatus.sync` | method | `getSyncDisp()` → int | Sync shown: 1 on | not on Genesis G70 BRA 260415, Genesis G70 CAN 260903, Genesis G70 KOR 260902, Genesis G70 MES 260326, Genesis G70 USA 260507, Genesis G70 2023 KOR 260902, Genesis G70 2024 MES 260326, Genesis G70 2025-26 USA 260903, Hyundai Inster JPN 260729, Hyundai Ioniq 6 CAN 260206, Hyundai Ioniq 6 KOR 260902, Hyundai Ioniq 6 SGP 260907, Hyundai Ioniq 6 USA 260507, Hyundai Ioniq 6 USA 260903, Hyundai Elantra N USA 260903, Hyundai Avante 2023+, Casper Electric, Porter II KOR 260902, Hyundai Elantra USA 260507, Hyundai Creta, Kona Electric, Palisade BRA 260415, Hyundai Elantra, Sonata, Santa Fe, Kona, Ioniq, Venue, Veloster N, Palisade 2020-22 CAN 260206, Hyundai Avante, Sonata, Grandeur, Santa Fe, Palisade, Ioniq, Kona, Veloster N, Venue KOR 260902, Hyundai Elantra, Sonata, Santa Fe, Kona, Ioniq, Venue, Veloster N, Palisade 2020-22 USA 260507, Hyundai Elantra, Sonata, Santa Fe, Kona, Ioniq, Venue, Veloster N, Palisade 2020-22 USA 260903, Hyundai Stargazer Cartenz X IDN 260907, Hyundai Palisade USA 260507, Hyundai Tucson (and Hybrid, Plug-in Hybrid), Santa Cruz, Palisade 2023, Kona Electric 2022-23, Kona N, Elantra N, Venue USA 260903, Hyundai Ioniq 5 CAN 260206, Hyundai Ioniq 5 KOR 260902, Hyundai Ioniq 5 USA 260507, Hyundai Ioniq 5 USA 260903, Hyundai Tucson, Palisade, Staria, Casper, Venue, Avante N, Kona N, Porter II EV KOR 260902, Hyundai Kona USA 260903, Kia K3, K8, Carnival, Sportage, Niro, Mohave, Seltos, Ray, Bongo III EV KOR 260902, Kia EV6 CAN 260206, Kia EV6 IND 260430, Kia EV6 KOR 260902, Kia EV6 USA 260507, Kia EV6 USA 260903, Kia Carnival USA 260507, Kia K5, Sorento, Stinger, Soul, Seltos 2021, Niro 2020-21, Telluride 2020-21 CAN 260206, Kia K5, Sorento, Stinger, Seltos, Soul, Niro, Mohave, K7, Morning, Ray KOR 260902, Kia K5, Sorento, Stinger, Soul, Seltos 2021, Niro 2020-22, Cadenza, Telluride 2020-21 USA 260507, Kia K5, Sorento, Stinger, Soul, Seltos 2021, Niro 2020-22, Cadenza, Telluride 2020-21 USA 260903, Kia Sportage (and Hybrid, Plug-in Hybrid), Forte, Carnival 2022, Niro Hybrid and Plug-in Hybrid, Soul, Seltos 2024 USA 260507, Kia Sportage (and Hybrid, Plug-in Hybrid), Carnival, Forte, Soul, Seltos 2024, Telluride 2023, Niro 2023 USA 260903, Kia Telluride USA 260507, Kia Niro EV CAN 260206, Kia Niro 2025, Bongo III KOR 260902, Kia Niro 2025-26 (EV, Hybrid, Plug-in Hybrid) USA 261020, Kia Niro, Sportage, Carnival, Telluride, Forte, Soul, Seltos 2024 CAN 260206, Kia Niro EV USA 260507 |
| `framework.DatcStatus.driverOnly` | method | `getDriverOnly()` → int | Driver Only shown: 1 on | not on Genesis G70 BRA 260415, Genesis G70 CAN 260903, Genesis G70 KOR 260902, Genesis G70 MES 260326, Genesis G70 USA 260507, Genesis G70 2023 KOR 260902, Genesis G70 2024 MES 260326, Genesis G70 2025-26 USA 260903, Hyundai Inster JPN 260729, Hyundai Ioniq 6 CAN 260206, Hyundai Ioniq 6 KOR 260902, Hyundai Ioniq 6 SGP 260907, Hyundai Ioniq 6 USA 260507, Hyundai Ioniq 6 USA 260903, Hyundai Elantra N USA 260903, Hyundai Avante 2023+, Casper Electric, Porter II KOR 260902, Hyundai Elantra USA 260507, Hyundai Creta, Kona Electric, Palisade BRA 260415, Hyundai Elantra, Sonata, Santa Fe, Kona, Ioniq, Venue, Veloster N, Palisade 2020-22 CAN 260206, Hyundai Avante, Sonata, Grandeur, Santa Fe, Palisade, Ioniq, Kona, Veloster N, Venue KOR 260902, Hyundai Elantra, Sonata, Santa Fe, Kona, Ioniq, Venue, Veloster N, Palisade 2020-22 USA 260507, Hyundai Elantra, Sonata, Santa Fe, Kona, Ioniq, Venue, Veloster N, Palisade 2020-22 USA 260903, Hyundai Stargazer Cartenz X IDN 260907, Hyundai Palisade USA 260507, Hyundai Tucson (and Hybrid, Plug-in Hybrid), Santa Cruz, Palisade 2023, Kona Electric 2022-23, Kona N, Elantra N, Venue USA 260903, Hyundai Ioniq 5 CAN 260206, Hyundai Ioniq 5 KOR 260902, Hyundai Ioniq 5 USA 260507, Hyundai Ioniq 5 USA 260903, Hyundai Tucson, Palisade, Staria, Casper, Venue, Avante N, Kona N, Porter II EV KOR 260902, Hyundai Kona USA 260903, Kia K3, K8, Carnival, Sportage, Niro, Mohave, Seltos, Ray, Bongo III EV KOR 260902, Kia EV6 CAN 260206, Kia EV6 IND 260430, Kia EV6 KOR 260902, Kia EV6 USA 260507, Kia EV6 USA 260903, Kia Carnival USA 260507, Kia K5, Sorento, Stinger, Soul, Seltos 2021, Niro 2020-21, Telluride 2020-21 CAN 260206, Kia K5, Sorento, Stinger, Seltos, Soul, Niro, Mohave, K7, Morning, Ray KOR 260902, Kia K5, Sorento, Stinger, Soul, Seltos 2021, Niro 2020-22, Cadenza, Telluride 2020-21 USA 260507, Kia K5, Sorento, Stinger, Soul, Seltos 2021, Niro 2020-22, Cadenza, Telluride 2020-21 USA 260903, Kia Sportage (and Hybrid, Plug-in Hybrid), Forte, Carnival 2022, Niro Hybrid and Plug-in Hybrid, Soul, Seltos 2024 USA 260507, Kia Sportage (and Hybrid, Plug-in Hybrid), Carnival, Forte, Soul, Seltos 2024, Telluride 2023, Niro 2023 USA 260903, Kia Telluride USA 260507, Kia Niro EV CAN 260206, Kia Niro 2025, Bongo III KOR 260902, Kia Niro 2025-26 (EV, Hybrid, Plug-in Hybrid) USA 261020, Kia Niro, Sportage, Carnival, Telluride, Forte, Soul, Seltos 2024 CAN 260206, Kia Niro EV USA 260507 |
| `framework.DatcStatus.driverTempCelsius` | method | `getDrTempC()` → float | the driver's set temperature, Celsius | not on Genesis G70 BRA 260415, Genesis G70 CAN 260903, Genesis G70 KOR 260902, Genesis G70 MES 260326, Genesis G70 USA 260507, Genesis G70 2023 KOR 260902, Genesis G70 2024 MES 260326, Genesis G70 2025-26 USA 260903, Hyundai Inster JPN 260729, Hyundai Ioniq 6 CAN 260206, Hyundai Ioniq 6 KOR 260902, Hyundai Ioniq 6 SGP 260907, Hyundai Ioniq 6 USA 260507, Hyundai Ioniq 6 USA 260903, Hyundai Elantra N USA 260903, Hyundai Avante 2023+, Casper Electric, Porter II KOR 260902, Hyundai Elantra USA 260507, Hyundai Creta, Kona Electric, Palisade BRA 260415, Hyundai Elantra, Sonata, Santa Fe, Kona, Ioniq, Venue, Veloster N, Palisade 2020-22 CAN 260206, Hyundai Avante, Sonata, Grandeur, Santa Fe, Palisade, Ioniq, Kona, Veloster N, Venue KOR 260902, Hyundai Elantra, Sonata, Santa Fe, Kona, Ioniq, Venue, Veloster N, Palisade 2020-22 USA 260507, Hyundai Elantra, Sonata, Santa Fe, Kona, Ioniq, Venue, Veloster N, Palisade 2020-22 USA 260903, Hyundai Stargazer Cartenz X IDN 260907, Hyundai Palisade USA 260507, Hyundai Tucson (and Hybrid, Plug-in Hybrid), Santa Cruz, Palisade 2023, Kona Electric 2022-23, Kona N, Elantra N, Venue USA 260903, Hyundai Ioniq 5 CAN 260206, Hyundai Ioniq 5 KOR 260902, Hyundai Ioniq 5 USA 260507, Hyundai Ioniq 5 USA 260903, Hyundai Tucson, Palisade, Staria, Casper, Venue, Avante N, Kona N, Porter II EV KOR 260902, Hyundai Kona USA 260903, Kia K3, K8, Carnival, Sportage, Niro, Mohave, Seltos, Ray, Bongo III EV KOR 260902, Kia EV6 CAN 260206, Kia EV6 IND 260430, Kia EV6 KOR 260902, Kia EV6 USA 260507, Kia EV6 USA 260903, Kia Carnival USA 260507, Kia K5, Sorento, Stinger, Soul, Seltos 2021, Niro 2020-21, Telluride 2020-21 CAN 260206, Kia K5, Sorento, Stinger, Seltos, Soul, Niro, Mohave, K7, Morning, Ray KOR 260902, Kia K5, Sorento, Stinger, Soul, Seltos 2021, Niro 2020-22, Cadenza, Telluride 2020-21 USA 260507, Kia K5, Sorento, Stinger, Soul, Seltos 2021, Niro 2020-22, Cadenza, Telluride 2020-21 USA 260903, Kia Sportage (and Hybrid, Plug-in Hybrid), Forte, Carnival 2022, Niro Hybrid and Plug-in Hybrid, Soul, Seltos 2024 USA 260507, Kia Sportage (and Hybrid, Plug-in Hybrid), Carnival, Forte, Soul, Seltos 2024, Telluride 2023, Niro 2023 USA 260903, Kia Telluride USA 260507, Kia Niro EV CAN 260206, Kia Niro 2025, Bongo III KOR 260902, Kia Niro 2025-26 (EV, Hybrid, Plug-in Hybrid) USA 261020, Kia Niro, Sportage, Carnival, Telluride, Forte, Soul, Seltos 2024 CAN 260206, Kia Niro EV USA 260507 |
| `framework.DatcStatus.passengerTempCelsius` | method | `getPsTempC()` → float | the front passenger's set temperature, Celsius | not on Genesis G70 BRA 260415, Genesis G70 CAN 260903, Genesis G70 KOR 260902, Genesis G70 MES 260326, Genesis G70 USA 260507, Genesis G70 2023 KOR 260902, Genesis G70 2024 MES 260326, Genesis G70 2025-26 USA 260903, Hyundai Inster JPN 260729, Hyundai Ioniq 6 CAN 260206, Hyundai Ioniq 6 KOR 260902, Hyundai Ioniq 6 SGP 260907, Hyundai Ioniq 6 USA 260507, Hyundai Ioniq 6 USA 260903, Hyundai Elantra N USA 260903, Hyundai Avante 2023+, Casper Electric, Porter II KOR 260902, Hyundai Elantra USA 260507, Hyundai Creta, Kona Electric, Palisade BRA 260415, Hyundai Elantra, Sonata, Santa Fe, Kona, Ioniq, Venue, Veloster N, Palisade 2020-22 CAN 260206, Hyundai Avante, Sonata, Grandeur, Santa Fe, Palisade, Ioniq, Kona, Veloster N, Venue KOR 260902, Hyundai Elantra, Sonata, Santa Fe, Kona, Ioniq, Venue, Veloster N, Palisade 2020-22 USA 260507, Hyundai Elantra, Sonata, Santa Fe, Kona, Ioniq, Venue, Veloster N, Palisade 2020-22 USA 260903, Hyundai Stargazer Cartenz X IDN 260907, Hyundai Palisade USA 260507, Hyundai Tucson (and Hybrid, Plug-in Hybrid), Santa Cruz, Palisade 2023, Kona Electric 2022-23, Kona N, Elantra N, Venue USA 260903, Hyundai Ioniq 5 CAN 260206, Hyundai Ioniq 5 KOR 260902, Hyundai Ioniq 5 USA 260507, Hyundai Ioniq 5 USA 260903, Hyundai Tucson, Palisade, Staria, Casper, Venue, Avante N, Kona N, Porter II EV KOR 260902, Hyundai Kona USA 260903, Kia K3, K8, Carnival, Sportage, Niro, Mohave, Seltos, Ray, Bongo III EV KOR 260902, Kia EV6 CAN 260206, Kia EV6 IND 260430, Kia EV6 KOR 260902, Kia EV6 USA 260507, Kia EV6 USA 260903, Kia Carnival USA 260507, Kia K5, Sorento, Stinger, Soul, Seltos 2021, Niro 2020-21, Telluride 2020-21 CAN 260206, Kia K5, Sorento, Stinger, Seltos, Soul, Niro, Mohave, K7, Morning, Ray KOR 260902, Kia K5, Sorento, Stinger, Soul, Seltos 2021, Niro 2020-22, Cadenza, Telluride 2020-21 USA 260507, Kia K5, Sorento, Stinger, Soul, Seltos 2021, Niro 2020-22, Cadenza, Telluride 2020-21 USA 260903, Kia Sportage (and Hybrid, Plug-in Hybrid), Forte, Carnival 2022, Niro Hybrid and Plug-in Hybrid, Soul, Seltos 2024 USA 260507, Kia Sportage (and Hybrid, Plug-in Hybrid), Carnival, Forte, Soul, Seltos 2024, Telluride 2023, Niro 2023 USA 260903, Kia Telluride USA 260507, Kia Niro EV CAN 260206, Kia Niro 2025, Bongo III KOR 260902, Kia Niro 2025-26 (EV, Hybrid, Plug-in Hybrid) USA 261020, Kia Niro, Sportage, Carnival, Telluride, Forte, Soul, Seltos 2024 CAN 260206, Kia Niro EV USA 260507 |
| `framework.BcmService.driverSeatHeatOption` | method | `getDrvSeatHeatOption()` → int | what the seat has: 1 heater with 2 levels (HEATER_ONLY_2STEP), 2 heater with 3, 6 heater and ventilation (EV6 front) | all |
| `framework.BcmService.passengerSeatHeatOption` | method | `getAstSeatHeatOption()` → int |  | all |
| `framework.BcmService.rearLeftSeatHeatOption` | method | `getRLSeatHeatOption()` → int | 1 on the EV6: 2 levels, no ventilation | all |
| `framework.BcmService.rearRightSeatHeatOption` | method | `getRRSeatHeatOption()` → int |  | all |
| `framework.BcmService.batteryConditioningIndicator` | method | `getBattCondIndSta()` → int | battery conditioning indicator: 1 conditioning, 0 not (as Launchpad reads it) | not on Kia EV6 KOR 260902 |
| `framework.BcmService.isIgnitionOn` | method | `getIGNStatus()` → boolean | ignition on (accessory reads false) | not on Genesis G70 BRA 260415, Genesis G70 CAN 260903, Genesis G70 KOR 260902, Genesis G70 MES 260326, Genesis G70 USA 260507, Genesis G70 2023 KOR 260902, Genesis G70 2024 MES 260326, Genesis G70 2025-26 USA 260903, Hyundai Inster JPN 260729, Hyundai Ioniq 6 CAN 260206, Hyundai Ioniq 6 KOR 260902, Hyundai Ioniq 6 SGP 260907, Hyundai Ioniq 6 USA 260507, Hyundai Ioniq 6 USA 260903, Hyundai Elantra N USA 260903, Hyundai Avante 2023+, Casper Electric, Porter II KOR 260902, Hyundai Elantra USA 260507, Hyundai Creta, Kona Electric, Palisade BRA 260415, Hyundai Elantra, Sonata, Santa Fe, Kona, Ioniq, Venue, Veloster N, Palisade 2020-22 CAN 260206, Hyundai Avante, Sonata, Grandeur, Santa Fe, Palisade, Ioniq, Kona, Veloster N, Venue KOR 260902, Hyundai Elantra, Sonata, Santa Fe, Kona, Ioniq, Venue, Veloster N, Palisade 2020-22 USA 260507, Hyundai Elantra, Sonata, Santa Fe, Kona, Ioniq, Venue, Veloster N, Palisade 2020-22 USA 260903, Hyundai Stargazer Cartenz X IDN 260907, Hyundai Palisade USA 260507, Hyundai Tucson (and Hybrid, Plug-in Hybrid), Santa Cruz, Palisade 2023, Kona Electric 2022-23, Kona N, Elantra N, Venue USA 260903, Hyundai Ioniq 5 CAN 260206, Hyundai Ioniq 5 KOR 260902, Hyundai Ioniq 5 USA 260507, Hyundai Ioniq 5 USA 260903, Hyundai Tucson, Palisade, Staria, Casper, Venue, Avante N, Kona N, Porter II EV KOR 260902, Hyundai Kona USA 260903, Kia K3, K8, Carnival, Sportage, Niro, Mohave, Seltos, Ray, Bongo III EV KOR 260902, Kia EV6 CAN 260206, Kia EV6 IND 260430, Kia EV6 KOR 260902, Kia EV6 USA 260507, Kia EV6 USA 260903, Kia Carnival USA 260507, Kia K5, Sorento, Stinger, Soul, Seltos 2021, Niro 2020-21, Telluride 2020-21 CAN 260206, Kia K5, Sorento, Stinger, Seltos, Soul, Niro, Mohave, K7, Morning, Ray KOR 260902, Kia K5, Sorento, Stinger, Soul, Seltos 2021, Niro 2020-22, Cadenza, Telluride 2020-21 USA 260507, Kia K5, Sorento, Stinger, Soul, Seltos 2021, Niro 2020-22, Cadenza, Telluride 2020-21 USA 260903, Kia Sportage (and Hybrid, Plug-in Hybrid), Forte, Carnival 2022, Niro Hybrid and Plug-in Hybrid, Soul, Seltos 2024 USA 260507, Kia Sportage (and Hybrid, Plug-in Hybrid), Carnival, Forte, Soul, Seltos 2024, Telluride 2023, Niro 2023 USA 260903, Kia Telluride USA 260507, Kia Niro EV CAN 260206, Kia Niro 2025, Bongo III KOR 260902, Kia Niro 2025-26 (EV, Hybrid, Plug-in Hybrid) USA 261020, Kia Niro, Sportage, Carnival, Telluride, Forte, Soul, Seltos 2024 CAN 260206, Kia Niro EV USA 260507 |
| `framework.HevFlag.batteryConditioningFailure` | field | `static BMS_BATTCONDFAILPOPUP`: int | battery conditioning failure popup (raw; -1 seen when nothing's wrong) | not on Kia EV6 KOR 260902 |
| `framework.CarServices.cluster` | field | `static CLUSTER_SERVICE`: String |  | not on Kia EV6 KOR 260902 |
| `framework.ClusterService` | class | `com.hkmc.cluster.IClusterService` |  | not on Kia EV6 KOR 260902 |
| `framework.ClusterServiceStub` | class | `com.hkmc.cluster.IClusterService$Stub` |  | not on Kia EV6 KOR 260902 |
| `framework.ClusterServiceStub.asInterface` | method | `static asInterface(android.os.IBinder)` → framework.ClusterService |  | not on Kia EV6 KOR 260902 |
| `framework.ClusterListener` | class | `com.hkmc.cluster.INavigationClusterListener` |  | not on Kia EV6 KOR 260902 |
| `framework.ClusterListenerStub` | class | `com.hkmc.cluster.INavigationClusterListener$Stub` | HMG-API answers its callbacks with a plain binder (only the ones it reads) | not on Kia EV6 KOR 260902 |
| `framework.ClusterListenerStub.asInterface` | method | `static asInterface(android.os.IBinder)` → framework.ClusterListener |  | not on Kia EV6 KOR 260902 |
| `framework.ClusterListenerStub.batteryInfo` | field | `static TRANSACTION_onHandleBatteryInfoResp`: int | onHandleBatteryInfoResp(int[8]): [1] minimum pack temperature (whole C), [5] conditioning indicator; the answer to requestBatteryInfoReq, sent to every listener | not on Kia EV6 KOR 260902 |
| `framework.ClusterService.addListener` | method | `addNavigationClusterListener(framework.ClusterListener)` → void | the service keeps a list and calls every listener: the navigation's own stays registered | not on Kia EV6 KOR 260902 |
| `framework.ClusterService.batteryInfo` | method | `requestBatteryInfoReq()` → void | asks the cluster for the battery info; answered through onHandleBatteryInfoResp | not on Kia EV6 KOR 260902 |
| `framework.CarServices.power` | field | `static POWER_SERVICE`: String |  | not on Genesis G70 USA 260507, Hyundai Ioniq 6 USA 260507, Hyundai Palisade USA 260507, Kia EV6 IND 260430, Kia EV6 KOR 260902, Kia Niro EV CAN 260206 |
| `framework.PowerService` | class | `com.hkmc.power.IMicomPowerService` | the head unit's power service (com.hkmc.micom.power): power status, and the system-off responders it waits for before it shuts down | not on Genesis G70 USA 260507, Hyundai Ioniq 6 USA 260507, Hyundai Palisade USA 260507, Kia EV6 IND 260430, Kia EV6 KOR 260902, Kia Niro EV CAN 260206 |
| `framework.PowerServiceStub` | class | `com.hkmc.power.IMicomPowerService$Stub` |  | not on Genesis G70 USA 260507, Hyundai Ioniq 6 USA 260507, Hyundai Palisade USA 260507, Kia EV6 IND 260430, Kia EV6 KOR 260902, Kia Niro EV CAN 260206 |
| `framework.PowerServiceStub.asInterface` | method | `static asInterface(android.os.IBinder)` → framework.PowerService |  | not on Genesis G70 USA 260507, Hyundai Ioniq 6 USA 260507, Hyundai Palisade USA 260507, Kia EV6 IND 260430, Kia EV6 KOR 260902, Kia Niro EV CAN 260206 |
| `framework.PowerService.powerStatus` | method | `getPowerStatus()` → int | 0 ACC on (the car is on), 1 logic on (off, the head unit still up), 2 ADM, 5 system ready, 6 delay mode, 7 preparing system off, 255 off (MicomPowerConstants.AccStatus) | not on Genesis G70 USA 260507, Hyundai Ioniq 6 USA 260507, Hyundai Palisade USA 260507, Kia EV6 IND 260430, Kia EV6 KOR 260902, Kia Niro EV CAN 260206 |
| `framework.PowerService.registerSystemOffResponder` | method | `registerSystemOffResponder(framework.PowerListener, String)` → void | the service then tells the listener onSystemOff and waits for its confirmSystemOff (10 s at most) before it shuts the system down; dropped when the listener's process dies | not on Genesis G70 USA 260507, Hyundai Ioniq 6 USA 260507, Hyundai Palisade USA 260507, Kia EV6 IND 260430, Kia EV6 KOR 260902, Kia Niro EV CAN 260206 |
| `framework.PowerService.unregisterSystemOffResponder` | method | `unregisterSystemOffResponder(framework.PowerListener, String)` → void |  | not on Genesis G70 USA 260507, Hyundai Ioniq 6 USA 260507, Hyundai Palisade USA 260507, Kia EV6 IND 260430, Kia EV6 KOR 260902, Kia Niro EV CAN 260206 |
| `framework.PowerService.confirmSystemOff` | method | `confirmSystemOff(framework.PowerListener, String)` → void | a responder is done: once every responder has confirmed, the shutdown starts | not on Genesis G70 USA 260507, Hyundai Ioniq 6 USA 260507, Hyundai Palisade USA 260507, Kia EV6 IND 260430, Kia EV6 KOR 260902, Kia Niro EV CAN 260206 |
| `framework.PowerListener` | class | `com.hkmc.power.IMicomPowerStatusListener` |  | not on Genesis G70 USA 260507, Hyundai Ioniq 6 USA 260507, Hyundai Palisade USA 260507, Kia EV6 IND 260430, Kia EV6 KOR 260902, Kia Niro EV CAN 260206 |
| `framework.PowerListenerStub` | class | `com.hkmc.power.IMicomPowerStatusListener$Stub` | HMG-API answers its callbacks with a plain binder (only the ones it reads); every callback is one-way | not on Genesis G70 USA 260507, Hyundai Ioniq 6 USA 260507, Hyundai Palisade USA 260507, Kia EV6 IND 260430, Kia EV6 KOR 260902, Kia Niro EV CAN 260206 |
| `framework.PowerListenerStub.asInterface` | method | `static asInterface(android.os.IBinder)` → framework.PowerListener |  | not on Genesis G70 USA 260507, Hyundai Ioniq 6 USA 260507, Hyundai Palisade USA 260507, Kia EV6 IND 260430, Kia EV6 KOR 260902, Kia Niro EV CAN 260206 |
| `framework.PowerListenerStub.powerStatusChanged` | field | `static TRANSACTION_onPowerStatusChanged`: int | onPowerStatusChanged(status): sent on registration and on every change | not on Genesis G70 USA 260507, Hyundai Ioniq 6 USA 260507, Hyundai Palisade USA 260507, Kia EV6 IND 260430, Kia EV6 KOR 260902, Kia Niro EV CAN 260206 |
| `framework.PowerListenerStub.systemOff` | field | `static TRANSACTION_onSystemOff`: int | onSystemOff(): the head unit is about to shut down; responders confirm with confirmSystemOff | not on Genesis G70 USA 260507, Hyundai Ioniq 6 USA 260507, Hyundai Palisade USA 260507, Kia EV6 IND 260430, Kia EV6 KOR 260902, Kia Niro EV CAN 260206 |
| `framework.BcmListenerStub.doors` | field | `static TRANSACTION_onDoorAllStateChanged`: int | onDoorAllStateChanged(unlock: driver, passenger, rear left, rear right; open: driver, passenger, rear left, rear right, trunk; hood): open 1, closed 0, -1 unknown; sent on registration and on change | not on Genesis G70 USA 260507, Hyundai Ioniq 6 USA 260507, Hyundai Palisade USA 260507, Kia EV6 IND 260430, Kia EV6 KOR 260902, Kia Niro EV CAN 260206 |
| `framework.PhoneProjectionService` | class | `com.android.server.phoneprojection.PPService` | Phone Projection's service (services.jar, in system_server, binder "phoneprojection"): every CarPlay / Android Auto connect, disconnect and session report goes through it | not on Genesis G70 USA 260507, Hyundai Ioniq 6 USA 260507, Hyundai Palisade USA 260507, Kia EV6 IND 260430, Kia EV6 KOR 260902, Kia Niro EV CAN 260206 |
| `framework.PhoneProjectionService.connect` | method | `connectPP(int, String, String, int)` → void | a projection connect: (type 1 CarPlay / 2 Android Auto, Bluetooth address, name, connection 0 USB / 1 wireless), from any app (Device Connections, Phone Projection, auto connection) | not on Genesis G70 USA 260507, Hyundai Ioniq 6 USA 260507, Hyundai Palisade USA 260507, Kia EV6 IND 260430, Kia EV6 KOR 260902, Kia Niro EV CAN 260206 |
| `framework.PhoneProjectionService.disconnect` | method | `disconnectPP(int, String, String, int)` → void |  | not on Genesis G70 USA 260507, Hyundai Ioniq 6 USA 260507, Hyundai Palisade USA 260507, Kia EV6 IND 260430, Kia EV6 KOR 260902, Kia Niro EV CAN 260206 |
| `framework.PhoneProjectionService.cancelConnection` | method | `cancelConnectionPP(int, String, String, int)` → void |  | not on Genesis G70 USA 260507, Hyundai Ioniq 6 USA 260507, Hyundai Palisade USA 260507, Kia EV6 IND 260430, Kia EV6 KOR 260902, Kia Niro EV CAN 260206 |
| `framework.PhoneProjectionService.connectFromBluetooth` | method | `sendConnectPPFromBT(String, String)` → void | Bluetooth settings' Device Connections connects a phone for projection (address, type) | not on Genesis G70 USA 260507, Hyundai Ioniq 6 USA 260507, Hyundai Palisade USA 260507, Kia EV6 IND 260430, Kia EV6 KOR 260902, Kia Niro EV CAN 260206 |
| `framework.PhoneProjectionService.onWirelessConnected` | method | `onWirelessConnected(int, String)` → void | a wireless session is up (type, Bluetooth address) | not on Genesis G70 USA 260507, Hyundai Ioniq 6 USA 260507, Hyundai Palisade USA 260507, Kia EV6 IND 260430, Kia EV6 KOR 260902, Kia Niro EV CAN 260206 |
| `framework.PhoneProjectionService.onWirelessDisconnected` | method | `onWirelessDisconnected(int, String)` → void | a wireless session ended (type, Bluetooth address) | not on Genesis G70 USA 260507, Hyundai Ioniq 6 USA 260507, Hyundai Palisade USA 260507, Kia EV6 IND 260430, Kia EV6 KOR 260902, Kia Niro EV CAN 260206 |
| `framework.PhoneProjectionService.androidAutoAddress` | method | `getAAConnectedBTAddress()` → String |  | not on Genesis G70 USA 260507, Hyundai Ioniq 6 USA 260507, Hyundai Palisade USA 260507, Kia EV6 IND 260430, Kia EV6 KOR 260902, Kia Niro EV CAN 260206 |
| `framework.PhoneProjectionService.carPlayAddress` | method | `getCPConnectedBTAddress()` → String |  | not on Genesis G70 USA 260507, Hyundai Ioniq 6 USA 260507, Hyundai Palisade USA 260507, Kia EV6 IND 260430, Kia EV6 KOR 260902, Kia Niro EV CAN 260206 |
| `framework.PgsService.isReverseStatus` | method | `isReverseStatus()` → boolean | true while reverse camera / reverse gear view is active | not on Genesis G70 USA 260507, Hyundai Ioniq 6 CAN 260206, Hyundai Ioniq 6 USA 260507, Hyundai Elantra USA 260507, Hyundai Palisade USA 260507, Hyundai Creta Electric IND 260902, Kia EV6 IND 260430, Kia EV6 KOR 260902, Kia Niro EV CAN 260206 |
| `framework.PgsService.isDrivingRearViewOn` | method | `isDrivingRearViewOn()` → boolean | true while Driving Rear View Monitor (DRVM) is on screen | not on Genesis G70 USA 260507, Hyundai Ioniq 6 CAN 260206, Hyundai Ioniq 6 USA 260507, Hyundai Elantra USA 260507, Hyundai Palisade USA 260507, Hyundai Creta Electric IND 260902, Kia EV6 IND 260430, Kia EV6 KOR 260902, Kia Niro EV CAN 260206 |
| `framework.PgsService.isFrontViewOn` | method | `isFrontViewOn()` → boolean | true while front / surround camera view is on screen | not on Genesis G70 USA 260507, Hyundai Ioniq 6 CAN 260206, Hyundai Ioniq 6 USA 260507, Hyundai Elantra USA 260507, Hyundai Palisade USA 260507, Hyundai Creta Electric IND 260902, Kia EV6 IND 260430, Kia EV6 KOR 260902, Kia Niro EV CAN 260206 |
| `framework.ModeManager` | class | `com.hkmc.mode.ModeManager` | the car's foreground mode API (media, radio, projection) | not on Genesis G70 USA 260507, Hyundai Ioniq 6 CAN 260206, Hyundai Ioniq 6 USA 260507, Hyundai Elantra USA 260507, Hyundai Palisade USA 260507, Hyundai Creta Electric IND 260902, Kia EV6 IND 260430, Kia EV6 KOR 260902, Kia Niro EV CAN 260206 |
| `framework.ModeManager.new` | ctor | `new (android.content.Context)` |  | not on Genesis G70 USA 260507, Hyundai Ioniq 6 CAN 260206, Hyundai Ioniq 6 USA 260507, Hyundai Elantra USA 260507, Hyundai Palisade USA 260507, Hyundai Creta Electric IND 260902, Kia EV6 IND 260430, Kia EV6 KOR 260902, Kia Niro EV CAN 260206 |
| `framework.ModeManager.currentMode` | method | `getCurrentMode()` → int | active foreground mode (54 Bluetooth Audio, 115 CarPlay, 116 Android Auto on US Ioniq 5 260507/260903); read-only query, do not hook as change/replace | not on Genesis G70 USA 260507, Hyundai Ioniq 6 CAN 260206, Hyundai Ioniq 6 USA 260507, Hyundai Elantra USA 260507, Hyundai Palisade USA 260507, Hyundai Creta Electric IND 260902, Kia EV6 IND 260430, Kia EV6 KOR 260902, Kia Niro EV CAN 260206 |
| `framework.ModeService` | class | `com.hkmc.mode.IModeManager` | mode binder interface | not on Genesis G70 USA 260507, Hyundai Ioniq 6 CAN 260206, Hyundai Ioniq 6 USA 260507, Hyundai Elantra USA 260507, Hyundai Palisade USA 260507, Hyundai Creta Electric IND 260902, Kia EV6 IND 260430, Kia EV6 KOR 260902, Kia Niro EV CAN 260206 |
| `framework.ModeServiceStub` | class | `com.hkmc.mode.IModeManager$Stub` |  | not on Genesis G70 USA 260507, Hyundai Ioniq 6 CAN 260206, Hyundai Ioniq 6 USA 260507, Hyundai Elantra USA 260507, Hyundai Palisade USA 260507, Hyundai Creta Electric IND 260902, Kia EV6 IND 260430, Kia EV6 KOR 260902, Kia Niro EV CAN 260206 |
| `framework.ModeServiceStub.asInterface` | method | `static asInterface(android.os.IBinder)` → framework.ModeService |  | not on Genesis G70 USA 260507, Hyundai Ioniq 6 CAN 260206, Hyundai Ioniq 6 USA 260507, Hyundai Elantra USA 260507, Hyundai Palisade USA 260507, Hyundai Creta Electric IND 260902, Kia EV6 IND 260430, Kia EV6 KOR 260902, Kia Niro EV CAN 260206 |
| `framework.ModeService.currentMode` | method | `getCurrentMode()` → int |  | not on Genesis G70 USA 260507, Hyundai Ioniq 6 CAN 260206, Hyundai Ioniq 6 USA 260507, Hyundai Elantra USA 260507, Hyundai Palisade USA 260507, Hyundai Creta Electric IND 260902, Kia EV6 IND 260430, Kia EV6 KOR 260902, Kia Niro EV CAN 260206 |
| `framework.MicomAudioManager` | class | `com.hkmc.media.MicomAudioManager` | the car's MICOM audio routing API | not on Genesis G70 USA 260507, Hyundai Ioniq 6 CAN 260206, Hyundai Ioniq 6 USA 260507, Hyundai Elantra USA 260507, Hyundai Palisade USA 260507, Hyundai Creta Electric IND 260902, Kia EV6 IND 260430, Kia EV6 KOR 260902, Kia Niro EV CAN 260206 |
| `framework.MicomAudioManager.new` | ctor | `new (android.content.Context)` |  | not on Genesis G70 USA 260507, Hyundai Ioniq 6 CAN 260206, Hyundai Ioniq 6 USA 260507, Hyundai Elantra USA 260507, Hyundai Palisade USA 260507, Hyundai Creta Electric IND 260902, Kia EV6 IND 260430, Kia EV6 KOR 260902, Kia Niro EV CAN 260206 |
| `framework.MicomAudioManager.audioMode` | method | `getAudioMode()` → int | active MICOM audio mode (14 Bluetooth Audio, 22 CarPlay, 23 Android Auto on US Ioniq 5 260507/260903); read-only query, do not hook as change/replace | not on Genesis G70 USA 260507, Hyundai Ioniq 6 CAN 260206, Hyundai Ioniq 6 USA 260507, Hyundai Elantra USA 260507, Hyundai Palisade USA 260507, Hyundai Creta Electric IND 260902, Kia EV6 IND 260430, Kia EV6 KOR 260902, Kia Niro EV CAN 260206 |

## androidauto

App `com.google.android.projection.sink`.

| Point | Kind | Looks for | About | Cars |
|---|---|---|---|---|
| `androidauto.NavigationStatus` | class | `com.google.android.projection.protocol.NavigationStatus` |  | all |
| `androidauto.NavigationStatus.init` | method | `init(int, long, int, com.google.android.projection.proto.Protos$NavigationStatusService$InstrumentClusterType, int, int, int)` → boolean | tells the phone what the cluster takes: IMAGE (pictures) or ENUM (turn data) | all |
| `androidauto.NavigationStatus.nextTurn` | method | `navigationNextTurnCallback(String, int, int, byte[], int, int)` → void | the phone's next turn (road, side, event, image, angle, number), from the AA library | all |
| `androidauto.NavigationStatus.nextTurnDistance` | method | `navigationNextTurnDistanceCallback(int, int, int, int)` → void | distance to the next turn (meters, time, display distance x1000, unit) | all |
| `androidauto.NavigationStatus.status` | method | `navigationStatusCallback(int)` → void | the phone's guidance status (1 active, 2 inactive, 3 rerouting) | all |
| `androidauto.NavigationStatus.receiver` | field | `mGalReceiver`: androidauto.Receiver |  | all |
| `androidauto.ClusterType` | class | `com.google.android.projection.proto.Protos$NavigationStatusService$InstrumentClusterType` |  | all |
| `androidauto.ClusterType.turnData` | field | `static ENUM`: androidauto.ClusterType |  | all |
| `androidauto.ClusterType.pictures` | field | `static IMAGE`: androidauto.ClusterType |  | all |
| `androidauto.Receiver` | class | `com.google.android.projection.protocol.GalReceiver` | GPM's link to the AA library for one connection | all |
| `androidauto.Receiver.sendNavigationFocus` | method | `sendNavigationFocusState(int)` → void | the car answers who navigates: the car's own navigation (native) or the phone (projected) | all |
| `androidauto.Receiver.focusNative` | field | `static NAVIGATION_FOCUS_STATE_NATIVE`: int |  | all |
| `androidauto.Receiver.destroy` | method | `destroy()` → void | the connection ends | all |
| `androidauto.ReceiverService` | class | `com.google.android.projection.service.GalReceiverService` | GPM's service: Android Auto sessions (wired, wireless) | all |
| `androidauto.ReceiverService.disconnected` | method | `onDisconnected(int, boolean, int)` → void | a session ended, also when the phone is just gone (ping timeout, Wi-Fi off), where destroy isn't called | all |
| `androidauto.VideoSink` | class | `com.google.android.projection.protocol.VideoSink` | Android Auto's video sink (what the car offers the phone) | all |
| `androidauto.VideoSink.nearest` | method | `nearestVideoConfiguration(int, int, int, int, int, int)` → void | one video setting: (width, height, density, real density, fps, depth); density is what AA DPI changes | all |
| `androidauto.SensorSource` | class | `com.google.android.projection.protocol.SensorSource` | Android Auto's sensor service | all |
| `androidauto.SensorSource.init` | method | `init(int, long, int[], int, int[], int[])` → boolean | (type, native, sensors offered to the phone, location, fuel types, EV connector types): once per connection | all |
| `androidauto.SensorSource.shutdown` | method | `shutdown()` → void | the sensor service ends, before nativeShutdown frees its native object: a mod sending through it stops here | not on Genesis G70 USA 260507, Hyundai Ioniq 6 CAN 260206, Hyundai Ioniq 6 USA 260507, Hyundai Elantra USA 260507, Hyundai Palisade USA 260507, Kia EV6 IND 260430, Kia EV6 KOR 260902, Kia Niro EV CAN 260206 |
| `androidauto.SensorSource.reportDiagnostics` | method | `nativeReportDiagnosticsData(byte[])` → int | (bytes) the native diagnostics send; nothing calls it in stock GPM. A mod whose memory recipe repoints the library's reportDiagnosticsData sends raw sensor data through it | not on Genesis G70 USA 260507, Hyundai Ioniq 6 CAN 260206, Hyundai Ioniq 6 USA 260507, Hyundai Elantra USA 260507, Hyundai Palisade USA 260507, Kia EV6 IND 260430, Kia EV6 KOR 260902, Kia Niro EV CAN 260206 |
| `androidauto.SensorSource.speed` | field | `static SENSOR_TYPE_SPEED`: int | the speed sensor (offered: the phone limits taps while moving) | all |
| `androidauto.ConnectionManager` | class | `com.google.android.projection.service.GalConnectionManager` | GPM's Android Auto session manager | not on Genesis G70 USA 260507, Hyundai Ioniq 6 USA 260507, Hyundai Palisade USA 260507, Kia EV6 IND 260430, Kia EV6 KOR 260902, Kia Niro EV CAN 260206 |
| `androidauto.ConnectionManager.sendByeBye` | method | `sessionSendByeByeRequest(int)` → void | ends the session the way the protocol does (ByeByeRequest, reason: 1 user selection; this GPM knows 1-5) | not on Genesis G70 USA 260507, Hyundai Ioniq 6 USA 260507, Hyundai Palisade USA 260507, Kia EV6 IND 260430, Kia EV6 KOR 260902, Kia Niro EV CAN 260206 |
| `androidauto.ReceiverService.connectionManager` | field | `mConnectionManager`: androidauto.ConnectionManager |  | not on Genesis G70 USA 260507, Hyundai Ioniq 6 USA 260507, Hyundai Palisade USA 260507, Kia EV6 IND 260430, Kia EV6 KOR 260902, Kia Niro EV CAN 260206 |
| `androidauto.ReceiverService.onCreate` | method | `onCreate()` → void | GPM's service starts (once per GPM process) | not on Genesis G70 USA 260507, Hyundai Ioniq 6 USA 260507, Hyundai Palisade USA 260507, Kia EV6 IND 260430, Kia EV6 KOR 260902, Kia Niro EV CAN 260206 |
| `androidauto.WirelessExplorer` | class | `com.google.android.projection.protocol.WirelessExplorer` | GPM's wireless Android Auto (Bluetooth start, Wi-Fi session) | not on Genesis G70 USA 260507, Hyundai Ioniq 6 USA 260507, Hyundai Palisade USA 260507, Kia EV6 IND 260430, Kia EV6 KOR 260902, Kia Niro EV CAN 260206 |
| `androidauto.ReceiverService.wirelessExplorer` | field | `mWirelessExplorer`: androidauto.WirelessExplorer |  | not on Genesis G70 USA 260507, Hyundai Ioniq 6 USA 260507, Hyundai Palisade USA 260507, Kia EV6 IND 260430, Kia EV6 KOR 260902, Kia Niro EV CAN 260206 |
| `androidauto.WirelessExplorer.connectedDevice` | method | `getConnectedDevice()` → String | the Bluetooth address of the phone on wireless Android Auto, or null | not on Genesis G70 USA 260507, Hyundai Ioniq 6 USA 260507, Hyundai Palisade USA 260507, Kia EV6 IND 260430, Kia EV6 KOR 260902, Kia Niro EV CAN 260206 |
| `androidauto.ReceiverService.connectWirelessSession` | method | `connectWirelessSession(String)` → void | starts wireless Android Auto with the phone at this Bluetooth address (what Phone Projection's connect does) | not on Genesis G70 USA 260507, Hyundai Ioniq 6 USA 260507, Hyundai Palisade USA 260507, Kia EV6 IND 260430, Kia EV6 KOR 260902, Kia Niro EV CAN 260206 |
| `androidauto.BtcmManager` | class | `com.broadcom.bt.hfdevice.hfbtcm.HfDeviceBTCMManager` | Broadcom's Bluetooth connection manager in GPM's process (library com.broadcom.bt, one per process; dipo.btcm is DiPO's) | all |
| `androidauto.BtcmManager.connectivityStatus` | method | `IbtcmSetupConnectivityConnectionStatus(int, boolean, int)` → void | GPM tells the Bluetooth manager a projection connection is up or down (true when the phone's Android Auto pairing request comes in, on the session's reader thread; false at the session's end): a synchronous binder call | all |

## bluetoothsettings

App `com.android.btsettings`.

| Point | Kind | Looks for | About | Cars |
|---|---|---|---|---|
| `bluetoothsettings.ProjectionHelper` | class | a class in `com.android.settings2.bluetooth` (no fixed name) | BtSettings' static helper that opens the Phone Projection pages | not on Kia EV6 KOR 260902 |
| `bluetoothsettings.ProjectionHelper.openWirelessPage` | method | `static ?(android.content.Context)` → void | opens the wireless projection page (its only caller is the Phone Projection menu) | not on Kia EV6 KOR 260902 |
| `bluetoothsettings.ProjectionHelper.deviceConnectionsAvailable` | method | `static ?()` → boolean |  | not on Kia EV6 KOR 260902 |
| `bluetoothsettings.ProjectionHelper.openDeviceConnections` | method | `static ?(android.content.Context, int)` → void |  | not on Kia EV6 KOR 260902 |
| `bluetoothsettings.ProjectionHelper.openOtherPage` | method | `static ?(android.content.Context)` → void |  | not on Kia EV6 KOR 260902 |

## buttonsettings

App `com.android.buttonsettings`.

| Point | Kind | Looks for | About | Cars |
|---|---|---|---|---|
| `buttonsettings.Item` | class | `com.android.buttonsettings.customviews.CustomItem` | one ★ key choice: title, summary and icon resource ids, and the action it stores | not on Hyundai Inster JPN 260729, Hyundai Ioniq 6 SGP 260907, Hyundai Stargazer Cartenz X IDN 260907, Hyundai Creta Electric IND 260902 |
| `buttonsettings.Item.new` | ctor | `new (int, int, int, String)` |  | not on Hyundai Inster JPN 260729, Hyundai Ioniq 6 SGP 260907, Hyundai Stargazer Cartenz X IDN 260907, Hyundai Creta Electric IND 260902 |
| `buttonsettings.Item.getShortcut` | method | `getShortCut()` → String |  | not on Hyundai Inster JPN 260729, Hyundai Ioniq 6 SGP 260907, Hyundai Stargazer Cartenz X IDN 260907, Hyundai Creta Electric IND 260902 |
| `buttonsettings.Row` | class | `com.android.buttonsettings.util.IconTextItem` |  | not on Hyundai Inster JPN 260729, Hyundai Ioniq 6 SGP 260907, Hyundai Stargazer Cartenz X IDN 260907, Hyundai Creta Electric IND 260902 |
| `buttonsettings.Row.setCheck` | method | `setCheck(boolean)` → void |  | not on Hyundai Inster JPN 260729, Hyundai Ioniq 6 SGP 260907, Hyundai Stargazer Cartenz X IDN 260907, Hyundai Creta Electric IND 260902 |
| `buttonsettings.Row.isCheck` | method | `isCheck()` → boolean |  | not on Hyundai Inster JPN 260729, Hyundai Ioniq 6 SGP 260907, Hyundai Stargazer Cartenz X IDN 260907, Hyundai Creta Electric IND 260902 |
| `buttonsettings.Adapter` | class | `com.android.buttonsettings.util.IconTextListAdapter` |  | not on Hyundai Inster JPN 260729, Hyundai Ioniq 6 SGP 260907, Hyundai Stargazer Cartenz X IDN 260907, Hyundai Creta Electric IND 260902 |
| `buttonsettings.Adapter.setBooleanList` | method | `setBooleanList(boolean[])` → void |  | not on Hyundai Inster JPN 260729, Hyundai Ioniq 6 SGP 260907, Hyundai Stargazer Cartenz X IDN 260907, Hyundai Creta Electric IND 260902 |
| `buttonsettings.Adapter.setListItems` | method | `setListItems(java.util.List)` → void |  | not on Hyundai Inster JPN 260729, Hyundai Ioniq 6 SGP 260907, Hyundai Stargazer Cartenz X IDN 260907, Hyundai Creta Electric IND 260902 |
| `buttonsettings.HeadScreen` | class | `com.android.buttonsettings.CustomButtonSetting` | the head unit ★ key's list of choices | all |
| `buttonsettings.HeadScreen.menuList` | field | `mMenuList`: java.util.ArrayList |  | not on Hyundai Inster JPN 260729, Hyundai Ioniq 6 SGP 260907, Hyundai Stargazer Cartenz X IDN 260907, Hyundai Creta Electric IND 260902 |
| `buttonsettings.HeadScreen.curList` | field | `mCurList`: java.util.List |  | not on Hyundai Inster JPN 260729, Hyundai Ioniq 6 SGP 260907, Hyundai Stargazer Cartenz X IDN 260907, Hyundai Creta Electric IND 260902 |
| `buttonsettings.HeadScreen.titleList` | field | `mCustomKeyTitleList`: int[] |  | not on Hyundai Inster JPN 260729, Hyundai Ioniq 6 SGP 260907, Hyundai Stargazer Cartenz X IDN 260907, Hyundai Creta Electric IND 260902 |
| `buttonsettings.HeadScreen.checkedList` | field | `mCheckedList`: boolean[] |  | not on Hyundai Inster JPN 260729, Hyundai Ioniq 6 SGP 260907, Hyundai Stargazer Cartenz X IDN 260907, Hyundai Creta Electric IND 260902 |
| `buttonsettings.HeadScreen.adapter` | field | `adapter`: buttonsettings.Adapter |  | not on Hyundai Inster JPN 260729, Hyundai Ioniq 6 SGP 260907, Hyundai Stargazer Cartenz X IDN 260907, Hyundai Creta Electric IND 260902 |
| `buttonsettings.HeadScreen.keycode` | field | `static mKeycode`: String |  | not on Hyundai Inster JPN 260729, Hyundai Ioniq 6 SGP 260907, Hyundai Stargazer Cartenz X IDN 260907, Hyundai Creta Electric IND 260902 |
| `buttonsettings.HeadScreen.initList` | method | `initList()` → void |  | all |
| `buttonsettings.HeadScreen.initCustomKey` | method | `initCustomKey()` → void |  | not on Hyundai Inster JPN 260729, Hyundai Ioniq 6 SGP 260907, Hyundai Stargazer Cartenz X IDN 260907, Hyundai Creta Electric IND 260902 |
| `buttonsettings.HeadScreen.listItem` | method | `getListItem(int, String, int)` → buttonsettings.Row |  | not on Hyundai Inster JPN 260729, Hyundai Ioniq 6 SGP 260907, Hyundai Stargazer Cartenz X IDN 260907, Hyundai Creta Electric IND 260902 |
| `buttonsettings.HeadScreen.setSelected` | method | `setSelectedIdem(int)` → void |  | not on Hyundai Inster JPN 260729, Hyundai Ioniq 6 SGP 260907, Hyundai Stargazer Cartenz X IDN 260907, Hyundai Creta Electric IND 260902 |
| `buttonsettings.WheelScreen` | class | `com.android.buttonsettings.CustomButtonSettingSWRC` | the steering wheel ★ key's list of choices | all |
| `buttonsettings.WheelScreen.menuList` | field | `mMenuList`: java.util.ArrayList |  | not on Hyundai Inster JPN 260729, Hyundai Ioniq 6 SGP 260907, Hyundai Stargazer Cartenz X IDN 260907, Hyundai Creta Electric IND 260902 |
| `buttonsettings.WheelScreen.curList` | field | `mCurList`: java.util.List |  | not on Hyundai Inster JPN 260729, Hyundai Ioniq 6 SGP 260907, Hyundai Stargazer Cartenz X IDN 260907, Hyundai Creta Electric IND 260902 |
| `buttonsettings.WheelScreen.titleList` | field | `mCustomKeyTitleList`: int[] |  | not on Hyundai Inster JPN 260729, Hyundai Ioniq 6 SGP 260907, Hyundai Stargazer Cartenz X IDN 260907, Hyundai Creta Electric IND 260902 |
| `buttonsettings.WheelScreen.checkedList` | field | `mCheckedList`: boolean[] |  | not on Hyundai Inster JPN 260729, Hyundai Ioniq 6 SGP 260907, Hyundai Stargazer Cartenz X IDN 260907, Hyundai Creta Electric IND 260902 |
| `buttonsettings.WheelScreen.adapter` | field | `adapter`: buttonsettings.Adapter |  | not on Hyundai Inster JPN 260729, Hyundai Ioniq 6 SGP 260907, Hyundai Stargazer Cartenz X IDN 260907, Hyundai Creta Electric IND 260902 |
| `buttonsettings.WheelScreen.keycode` | field | `static mKeycode`: String |  | not on Hyundai Inster JPN 260729, Hyundai Ioniq 6 SGP 260907, Hyundai Stargazer Cartenz X IDN 260907, Hyundai Creta Electric IND 260902 |
| `buttonsettings.WheelScreen.initList` | method | `initList()` → void |  | all |
| `buttonsettings.WheelScreen.initCustomKey` | method | `initCustomKey()` → void |  | not on Hyundai Inster JPN 260729, Hyundai Ioniq 6 SGP 260907, Hyundai Stargazer Cartenz X IDN 260907, Hyundai Creta Electric IND 260902 |
| `buttonsettings.WheelScreen.listItem` | method | `getListItem(int, String, int)` → buttonsettings.Row |  | not on Hyundai Inster JPN 260729, Hyundai Ioniq 6 SGP 260907, Hyundai Stargazer Cartenz X IDN 260907, Hyundai Creta Electric IND 260902 |
| `buttonsettings.WheelScreen.setSelected` | method | `setSelectedIdem(int)` → void |  | not on Hyundai Inster JPN 260729, Hyundai Ioniq 6 SGP 260907, Hyundai Stargazer Cartenz X IDN 260907, Hyundai Creta Electric IND 260902 |

## carplay

App `com.daudio.app.dipo`.

| Point | Kind | Looks for | About | Cars |
|---|---|---|---|---|
| `carplay.CarPlayService` | class | `com.daudio.app.dipo.telechips.CarPlayService` | DiPO's CarPlay session service: the CarPlay library's callbacks (readable names) | all |
| `carplay.CarPlayService.sessionCreated` | method | `onSessionCreated()` → void | a CarPlay session was created | all |
| `carplay.CarPlayService.sessionStarted` | method | `onSessionStarted(int)` → void | a CarPlay session started (argument: transport, 1 wireless) | all |
| `carplay.CarPlayService.sessionFinalized` | method | `onSessionFinalized(int)` → void | a CarPlay session ended | all |
| `carplay.CarPlayService.iapMessage` | method | `oniAPSendMessage(byte[], int)` → void | iAP2 bytes the phone sent over the CarPlay session's own channel | all |
| `carplay.CarPlayService.nativeIapSend` | method | `TccCarPlayNativeMethod_iAPSendMessage(byte[], int)` → int | sends iAP2 bytes to the phone over the CarPlay session's channel (0: sent) | all |
| `carplay.CarPlayService.disableBluetooth` | method | `onDisableBluetooth(String)` → void | the CarPlay library's disableBluetooth, about 80 ms into a session: DiPO then disconnects the phone's Bluetooth (wired CarPlay's way) | not on Kia EV6 KOR 260902 |
| `carplay.CarPlayService.decodeFailure` | method | `onNotifyDecodeFailure(int)` → void | the CarPlay video decoder reported a failure (1 no output frame, 2 sequence header failed, 3 black screen; 0 resets the black-screen count). Stock DiPO only logs it | not on Kia EV6 KOR 260902 |
| `carplay.CarPlayService.screenTimeout` | method | `onScreenTimeout()` → void | the CarPlay screen stream got no data for the library's timeout (10 s on these units). Stock DiPO only sets a flag | not on Kia EV6 KOR 260902 |
| `carplay.CarPlayService.forceKeyFrame` | method | `forceKeyFrame()` → com.daudio.app.dipo.telechips.CarPlayReturn | asks the phone for a new key frame (IDR) on the CarPlay screen stream. Stock DiPO never calls it | not on Kia EV6 KOR 260902 |
| `carplay.Iap2Listener` | class | a class in `com.daudio.app.dipo` (no fixed name) | DiPO's own iAP2 listener (connected, disconnected, notify from the iAP2 server) | all |
| `carplay.Iap2Listener.connected` | method | `connected(int, String)` → void | an iAP2 session is up (component: 1 USB, 4 Bluetooth CarPlay, 5 the CarPlay session's channel) | all |
| `carplay.Iap2Listener.disconnected` | method | `disconnected(int)` → void | an iAP2 session ended (component) | all |
| `carplay.Iap2Listener.notify` | method | `notify(int, int, int, com.tcc.iap2.Iap2NotiMsg)` → void | an iAP2 notification (what, arg1, arg2, message) | all |
| `carplay.Iap2Client` | class | a class in `com.daudio.app.dipo` (no fixed name) | the class that owns DiPO's iAP2 listener | all |
| `carplay.Iap2Listener.owner` | field | `?`: carplay.Iap2Client | the listener's owner | all |
| `carplay.Iap2Manager` | class | a class in `com.daudio.app.dipo` (no fixed name) | DiPO's iAP2 manager (binds the iAP2 server, starts and stops route guidance) | all |
| `carplay.Iap2Client.manager` | field | `?`: carplay.Iap2Manager | the iAP2 manager the listener belongs to | all |
| `carplay.Iap2Manager.setNotifications` | method | `static ?(carplay.Iap2Manager, boolean)` → boolean | static setter (manager, on): DiPO takes iAP2 notifications while on (set on connect, cleared on disconnect) | all |
| `carplay.SessionListener` | class | a class in `com.daudio.app.dipo` (no fixed name) | DipoService's CarPlay session listener | all |
| `carplay.SessionListener.sessionDetails` | method | `?(String, String, String, String)` → void | onSessionDetails(device id, ...): saves the CarPlay phone's Bluetooth address | all |
| `carplay.Iap2Manager.bluetoothAddress` | method | `?()` → String | the phone's Bluetooth address from iAP2 identification (null after an iAP2 drop) | all |
| `carplay.Bluetooth` | class | a class in `com.daudio.app.dipo` (no fixed name) | DiPO's Bluetooth manager | all |
| `carplay.Bluetooth.setCarPlayAddress` | method | `?(String)` → void | stores the CarPlay phone's Bluetooth address (null: kept) | all |
| `carplay.Utils` | class | a class in `com.daudio.app.dipo` (no fixed name) | DiPO's utilities (region and feature checks) | all |
| `carplay.Utils.isWirelessCarPlaySupported` | method | `isSupportWirelessCarPlay()` → boolean | DiPO's own wireless CarPlay (Hyundai's): the feature file com.hkmc.software.connectivity.carplay_wireless | all |
| `carplay.BtcmManager` | class | `com.broadcom.bt.hfdevice.hfbtcm.HfDeviceBTCMManager` | Broadcom's Bluetooth connection manager (library com.broadcom.bt, one per process) | all |
| `carplay.BtcmManager.registerListener` | method | `registerHfDeviceStatusListener(com.broadcom.bt.hfdevice.hfbtcm.HfDeviceStatusListener)` → void | a status listener is registered (DiPO does once the Bluetooth service is connected) | all |
| `carplay.Iap2Proxy` | class | `com.tcc.iap2.IIap2Service$Stub$Proxy` | the iAP2 server's binder proxy (library com.tcc.iap2) | all |
| `carplay.Iap2Proxy.stopRouteGuidance` | method | `Iap2SvcStopRouteGuidanceUpdate(String[])` → boolean | stop the phone's route guidance updates (DiPO: the car's navigation took turn-by-turn back) | all |
| `carplay.CarPlayService.disconnect` | method | `disconnectCarPlay()` → com.daudio.app.dipo.telechips.CarPlayReturn | ends the CarPlay session; DiPO then doesn't advertise CarPlay again (restartBonjour off) until something does | not on Genesis G70 USA 260507, Hyundai Ioniq 6 USA 260507, Hyundai Palisade USA 260507, Kia EV6 IND 260430, Kia EV6 KOR 260902, Kia Niro EV CAN 260206 |
| `carplay.CarPlayService.restartBonjour` | method | `restartBonjour()` → com.daudio.app.dipo.telechips.CarPlayReturn | advertises CarPlay again (Bonjour), as DiPO does after a session it didn't end itself: the phone can come back | not on Genesis G70 USA 260507, Hyundai Ioniq 6 USA 260507, Hyundai Palisade USA 260507, Kia EV6 IND 260430, Kia EV6 KOR 260902, Kia Niro EV CAN 260206 |
| `carplay.DipoService` | class | `com.daudio.app.dipo.service.DipoService` | DiPO's main service (DipoService) | all |
| `carplay.DipoService.resetUsb` | method | `?()` → void | resetUSB(): power-cycles the USB port through the micom (requestVBusOffOn), about 6 s into a CarPlay session start; part of the wired handshake, and it drops a USB Wi-Fi adapter on that port | all |

## homesettings

App `com.hkmc.system.app.homesetting`.

| Point | Kind | Looks for | About | Cars |
|---|---|---|---|---|
| `homesettings.EditList` | class | a class in `com.hkmc.system.app.homesetting` (no fixed name) | Edit menu's list of entries (as the launcher's, so the tile can be moved and saved) | all |
| `homesettings.EditList.load` | method | `load()` → boolean |  | all |
| `homesettings.EditList.items` | field | `static ?`: java.util.List |  | all |
| `homesettings.EditList.getContext` | method | `getContext()` → android.content.Context |  | all |
| `homesettings.EditEntry` | class | a class in `com.hkmc.system.app.homesetting` (no fixed name) |  | all |
| `homesettings.EditEntry.new` | ctor | `new (homesettings.EditList, android.content.Context, String, String, int, int, int)` |  | all |
| `homesettings.EditEntry.getClassName` | method | `getClassName()` → String |  | all |

## iap2

App `com.tcc.iap2server`.

| Point | Kind | Looks for | About | Cars |
|---|---|---|---|---|
| `iap2.InitInfo` | class | `com.tcc.iap2server.Iap2InitInformationMsg` | what the head unit tells an iPhone it supports (iAP2 identification) | not on Hyundai Ioniq 6 SGP 260907, Hyundai Stargazer Cartenz X IDN 260907 |
| `iap2.InitInfo.checkSupportsFeatures` | method | `checkSupportsFeatures()` → void | sets the supported-feature flags; route guidance only if stepofspec >= 999 (US/Canada: 105) | not on Hyundai Ioniq 6 SGP 260907, Hyundai Stargazer Cartenz X IDN 260907 |
| `iap2.InitInfo.routeGuidance` | field | `static iAP2UsedRouteGuidance`: int | 1: offer RouteGuidance (CarPlay turn-by-turn) to the iPhone | not on Hyundai Ioniq 6 SGP 260907, Hyundai Stargazer Cartenz X IDN 260907 |
| `iap2.Iap2Service` | class | `com.tcc.iap2server.Iap2Service` | the iAP2 server (CarPlay's control link) | all |
| `iap2.Iap2Service.onCreate` | method | `onCreate()` → void |  | all |
| `iap2.Iap2Service.isConnected` | method | `static isConnected()` → boolean |  | all |
| `iap2.Iap2Service.getComponent` | method | `static getComponent()` → int |  | not on Hyundai Ioniq 6 SGP 260907, Hyundai Stargazer Cartenz X IDN 260907 |
| `iap2.Iap2Service.setDeviceSerial` | method | `setDeviceSerial(String)` → void |  | not on Hyundai Ioniq 6 SGP 260907, Hyundai Stargazer Cartenz X IDN 260907 |
| `iap2.Iap2Service.receiveConnect` | method | `receiveConnect(int)` → void | start an iAP2 session on a transport component (3..5: Bluetooth) | not on Hyundai Ioniq 6 SGP 260907, Hyundai Stargazer Cartenz X IDN 260907 |
| `iap2.Iap2Service.receiveDisconnect` | method | `receiveDisconnect(int)` → void |  | not on Hyundai Ioniq 6 SGP 260907, Hyundai Stargazer Cartenz X IDN 260907 |
| `iap2.ServiceReceiver` | class | a class in `com.tcc.iap2server` (no fixed name) | the iAP2 service's own broadcast receiver (USB CarPlay attach and more); an inner class, so its number can differ | all |
| `iap2.ServiceReceiver.onReceive` | method | `onReceive(android.content.Context, android.content.Intent)` → void |  | all |
| `iap2.ServiceReceiver.service` | field | `?`: iap2.Iap2Service |  | all |
| `iap2.Iap2Service.onDestroy` | method | `onDestroy()` → void |  | not on Kia EV6 KOR 260902 |
| `iap2.Iap2Service.onBind` | method | `onBind(android.content.Intent)` → android.os.IBinder |  | not on Kia EV6 KOR 260902 |
| `iap2.Iap2Service.nativeHandle` | field | `static mHandleIap2`: long |  | not on Hyundai Ioniq 6 SGP 260907, Hyundai Stargazer Cartenz X IDN 260907, Kia EV6 KOR 260902 |
| `iap2.Iap2Service.nativeLock` | field | `static mLock`: Object |  | not on Kia EV6 KOR 260902 |
| `iap2.InitInfo.useVehicleInformation` | field | `static iAP2UsedVehicelInformation`: int |  | not on Hyundai Ioniq 6 SGP 260907, Hyundai Stargazer Cartenz X IDN 260907, Kia EV6 KOR 260902 |
| `iap2.InitInfo.useVehicleStatus` | field | `static iAP2UsedVehicleStatus`: int |  | not on Hyundai Ioniq 6 SGP 260907, Hyundai Stargazer Cartenz X IDN 260907, Kia EV6 KOR 260902 |

## launcher

App `com.android.launcher3`.

| Point | Kind | Looks for | About | Cars |
|---|---|---|---|---|
| `launcher.MenuList` | class | a class in `com.android.launcher3` (no fixed name) | the all-apps menu's list of built-in entries (the launcher drops saved entries not in it) | all |
| `launcher.MenuList.load` | method | `load()` → boolean | fills the list; HMG-API adds mod entries after it | all |
| `launcher.MenuList.items` | field | `?`: java.util.List |  | all |
| `launcher.MenuList.lock` | field | `mLock`: Object |  | all |
| `launcher.MenuList.getContext` | method | `getContext()` → android.content.Context |  | all |
| `launcher.MenuEntry` | class | a class in `com.android.launcher3` (no fixed name) | one menu entry: package, activity, enabled/disabled icon and title resource ids | all |
| `launcher.MenuEntry.new` | ctor | `new (launcher.MenuList, android.content.Context, String, String, int, int, int)` |  | all |

## rightscreen

App `com.mobis.splitscreen.right`.

| Point | Kind | Looks for | About | Cars |
|---|---|---|---|---|
| `rightscreen.Home` | class | `com.mobis.splitscreen.right.SplitScreenHome` | the right-hand split-screen panel (a persistent system service drawing its own window) | all |
| `rightscreen.Page` | class | a class in `com.mobis.splitscreen.right` (no fixed name) | base class of every panel page | all |
| `rightscreen.Page.viewId` | field | `viewId`: int |  | all |
| `rightscreen.Page.view` | field | `mView`: android.view.View |  | all |
| `rightscreen.Page.context` | field | `mContext`: android.content.Context |  | all |
| `rightscreen.Page.handler` | field | `mHandler`: android.os.Handler |  | all |
| `rightscreen.Home.pageForId` | method | `?(int)` → rightscreen.Page | the page for a view id | all |
| `rightscreen.Home.buildViews` | method | `?(int, boolean, int)` → void | builds the panel's view list by id (slot 22 is the test page's) | all |
| `rightscreen.TestPage` | class | a class in `com.mobis.splitscreen.right` (no fixed name) | Mobis' unused test page (slot 22, getView returns null): HMG-API's page | all |
| `rightscreen.TestPage.getView` | method | `getView()` → android.view.View |  | all |
| `rightscreen.Home.testPage` | field | `?`: rightscreen.TestPage | never set by stock code | all |
| `rightscreen.TestGate` | class | a class in `com.mobis.splitscreen.right` (no fixed name) |  | all |
| `rightscreen.TestGate.on` | method | `static ?()` → boolean | Mobis' test switch for slot 22 (always off on a car; HMG-API answers true only inside page_for_id and build_views) | not on Kia EV6 KOR 260902 |

## systemsettings

App `com.android.settings`.

| Point | Kind | Looks for | About | Cars |
|---|---|---|---|---|
| `systemsettings.SplitScreenUtils` | class | `com.android.settings.util.SplitScreenUtils` | Settings' split-screen page list helpers | all |
| `systemsettings.SplitScreenUtils.supported` | method | `static isSupportViewId(android.content.Context, int)` → boolean | is a panel view id supported here (unsupported ones are dropped from the page lists) | not on Hyundai Inster JPN 260729, Hyundai Ioniq 6 SGP 260907, Hyundai Stargazer Cartenz X IDN 260907, Hyundai Creta Electric IND 260902 |

## themesettings

App `com.android.themesettings`.

| Point | Kind | Looks for | About | Cars |
|---|---|---|---|---|
| `themesettings.SplitItem` | class | `com.android.themesettings.splitscreensettings.SplitScreenItem` | one page in the split-screen page editor | all |
| `themesettings.SplitItem.new` | ctor | `new (int, String, boolean)` | (view id, title, on) | all |
| `themesettings.SplitItem.type` | method | `?()` → int |  | not on Kia EV6 KOR 260902 |
| `themesettings.SplitItems` | class | a class in `com.android.themesettings.splitscreensettings` (no fixed name) | the editor's page list helpers | all |
| `themesettings.SplitItems.make` | method | `static ?(android.content.Context, java.util.LinkedHashMap)` → java.util.ArrayList | the editor's items from {view id: on/off}; unknown ids are skipped | all |
| `themesettings.SplitItems.viewName` | method | `static ?(android.content.Context, int)` → String |  | all |
| `themesettings.SplitItems.stringId` | method | `static ?(int)` → int | a page's title (string resource id) by view id; 0 for an id it doesn't know, which the saved-list builder passes to getString | all |
| `themesettings.SplitItems.available` | method | `static ?(int, android.content.Context)` → boolean | whether the editor keeps a page (view id); false for ids it doesn't know, and the editor then saves its list without them | all |

# Car Sound

**Repository:** [`AwsomeFox/hmgapi-car-sound`](https://github.com/AwsomeFox/hmgapi-car-sound) · **Mod ID:** `car-sound` · **License:** AGPL-3.0

Upgrades audio quality on Gen5W head units with a **5-band equalizer**, **bass boost**, **custom speed-sensitive volume/bass/treble curves**, **low-volume loudness compensation**, and **real hardware amplifier boosts** (tuned on a 2024 Ioniq 5 Limited with the Bose system).

![Car Sound equalizer page on a 2024 Ioniq 5 Limited](../img/mods/car-sound/equalizer.png)

---

## Key Features

- **5-Band Equalizer & Presets:** 60 Hz, 230 Hz, 910 Hz, 3.6 kHz, and 14 kHz bands plus Bass Boost, with built-in presets: *Recommended*, *Deep bass*, *Harman car*, *Highway*, *Clear*, *Low volume*, *Voices*, and *Flat*.
- **Speed Tuning Curves:** Automatically scales **volume**, **bass**, and **treble** with vehicle speed (`hmgapid vehicle speed`). Choose *Low*, *Medium*, *High*, or *Max* — or drag individual control points at **20, 35, 50, 65, and 80 mph**.
- **Low-Volume Loudness Lift:** Boosts bass and treble gently at low listening volumes and tapers out smoothly as you turn the volume up.
- **Real Car Amplifier Integration (Bose Default):** Android 4.4's built-in equalizer fakes boosts by turning *everything else down*. Car Sound splits your curve so **boosts use the car's own hardware Bass, Mid, Treble, and Volume controls** through Hyundai/Kia's native audio service, while Android's EQ only handles cuts — delivering genuine headroom across every audio source. Turning Car Sound off restores your stock sound settings automatically.
- **All Android Audio From Boot + Clip Guard:** Attaches to Android's output mix at startup so audio doesn't jump when music begins, includes a real-time Visualizer clip guard, and optionally limits tuning to **Phone audio only** (CarPlay & Android Auto).
- **Speed Compensation Control:** Automatically detects whether your car has Bose Dynamic Speed Compensation (DSC) or Speed Dependent Volume, letting you leave it as-is, disable it while Car Sound runs, or keep it on.

---

## Screenshots (2024 Ioniq 5 Limited — Bose)

<div class="screenshot-grid">
  <div class="screenshot-card">
    <img src="../img/mods/car-sound/speed.png" alt="Car Sound Speed tuning curves" />
    <p><strong>Speed page:</strong> Pick a preset or drag points at 20–80 mph for volume, bass, and treble curves.</p>
  </div>
  <div class="screenshot-card">
    <img src="../img/mods/car-sound/loudness.png" alt="Car Sound Loudness lift settings" />
    <p><strong>Loudness page:</strong> Low-volume bass and treble lift with a customizable taper volume slider.</p>
  </div>
  <div class="screenshot-card">
    <img src="../img/mods/car-sound/car.png" alt="Car Sound Car and Amplifier settings" />
    <p><strong>Car page:</strong> Choose car amplifier vs Android-alone mode, Bose DSC / SDV control, audio scope, and clip guard.</p>
  </div>
  <div class="screenshot-card">
    <img src="../img/mods/car-sound/launcher.png" alt="Car Sound tile in Gen5W app menu" />
    <p><strong>App menu tile:</strong> Appears natively in the Gen5W launcher after the first restart.</p>
  </div>
</div>

---

## Compatibility & Other Amplifiers

- **Needs no hook points:** Works on Gen5W head units even without a car-specific hook map, adapting its 5 bands across whatever frequencies your head unit's Android equalizer supports.
- **Non-Bose amplifiers (Stock / Mobis / Harman):** Starts safely in **Android alone** mode (you can opt into the car's amplifier on the **Car** page). Use **Save car report** inside Car Sound and open a [Car report issue](https://github.com/AwsomeFox/hmgapi-car-sound/issues/new?template=car-report.yml) to help calibrate step sizes for other trims.
- **Install:** Download `car-sound-<version>.zip` from [Car Sound Releases](https://github.com/AwsomeFox/hmgapi-car-sound/releases) (or via **Get mods** once catalog PR `#681` merges), install in HMG-API, tap **Apply changes**, and restart once so the **Car Sound** tile appears in the app menu.

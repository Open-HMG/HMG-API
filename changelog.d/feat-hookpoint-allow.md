- **Hook points can limit what a mod does with them, and carry safety tags** (#529). A point's
  `"allow"` in the catalogue is the highest mode a mod may declare for it (`observe` or
  `change`). A mod that declares more doesn't hook that point. The plan, the Car Report and
  the mod's log say why, and the mod's other hooks load as usual. HMG-API's own hooks and
  calls through `Points` aren't limited. `"safety"` tags what a point touches that the car
  relies on (`camera`, `call_audio`, `driving`, `power`, `telematics`). Both are checked by
  `tools/check-maps.py` and shown in `docs/hook-points.md`.
  - Observe-only from now on:
    - the gear, parking brake, speed, steering, pedal and brake readings;
    - the driving restriction's status and its popup;
    - the rear camera guide lines' hook points (state and request). Mods still turn guide
      lines on and off with the `guide_lines` command, which keeps the owner's setting and
      puts it back.
    - the power state;
    - whether an Android Auto or CarPlay call is on.
  - No mod in the catalogue declared more than that on any of them. Tested off-car only.

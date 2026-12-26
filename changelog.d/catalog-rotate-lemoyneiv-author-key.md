- **Rotated lemoyneiv's author key in the catalogue (`hmgapi-comfort` 1.2.4,
  `hmgapi-tile-manager` 1.0.8).** Replaces the lost earlier key (`28ad71e0-…`) in
  `maps/authors.json` with lemoyneiv's new backed-up key (`5aa22839-…`) and updates
  `hmgapi-comfort` (1.1.8 → 1.2.4, locking its daemon bridge down to a peer-UID-checked
  `LocalSocket` and refusing standalone vehicle/settings RPCs under HMG-API) and
  `hmgapi-tile-manager` (1.0.7 → 1.0.8) to releases signed by it. Because the earlier key is
  unrecoverable, no key handover is possible; owners updating from an older release remove
  the previous install first. `hmgapi-comfort` 1.2.4 off-car tested only; 1.2.3 and
  `hmgapi-tile-manager` 1.0.8 tested on a US 2023 Ioniq 5 (`NEEV23SE`, 260903).

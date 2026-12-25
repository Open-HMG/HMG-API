- **A long car name no longer hides the status or pushes the app's buttons off the screen**
  (#495). The header gives Restart unit and Apply changes their full width first, then the car's
  name at most half of the rest, on up to two lines, so the first status always shows. Before, a
  map listing many cars took the whole line: on a 1280x720 screen (8-inch, Kia Ray) the status was
  gone and the buttons could end up past the right edge (in 1.1.0 the tabs disappeared too), and on
  a 1920-pixel screen a US Tucson showed no status. "Don't restart: ask for help first" now comes
  before every other status, so a narrow screen shows it too.
- **The Mods screen no longer crashes the app** when it opens a mod that is in conflict, not
  running, limited on this car or withdrawn (since 2.0.0-alpha.1). It shows why, as meant.
- **1280-pixel screens: no more squeezed buttons and titles.** The buttons in Settings, Hook map and
  in a mod's Updates part are stacked where they don't fit side by side, and a mod setting's
  choices go under its title when they'd leave it no room (Korean ones too, whose letters are
  wider). The USB updates screen shows a long error in a dialog that scrolls, not above the list.
  Off-car only.

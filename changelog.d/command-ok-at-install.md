- **A mod's car commands are allowed when you install it, not by a popup while you drive.**
  "Apply these changes?" now lists each car command a turned-on mod asks for that has no answer
  yet (a new mod, or an update that adds one), each with a switch that starts on; Mods has the
  same switch on every command, to change it at any time. A command you haven't allowed is
  refused, and the vehicle service no longer opens a question on screen: before, a mod's first
  command put one up wherever the car was, moving or in R over the reverse camera. A mod
  installed over adb gets no apply screen: allow its commands in Mods, or, on your own unit,
  `hmgapi-mod install --adb --allow-commands`. While a command waits for an answer (after an adb
  install, or "Forget my answers"), a line at the top of Mods says so and asks. Answers you already gave are kept; Settings →
  Vehicle's switch to allow every mod's commands stays. Off-car only.

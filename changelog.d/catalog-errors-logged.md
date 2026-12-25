- **Failed catalogue checks and engine errors are in HMG-API's Logs.** A check that failed
  showed only in the app, so the Logs tab and the Car Report never had it. Now each catalogue
  check (Check now, the automatic one) leaves a line with what came of it, an engine error
  says where it happened, a refused engine step gives its exit code, and the first line of an
  installer's FAIL and warning lines is there too. What a command printed stays on the screen
  and in `install.log`: the engine's output has setting values. The install screen now says
  where the full log is. Off-car only.

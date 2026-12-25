- **Failed catalogue checks and engine errors are in HMG-API's Logs.** A check that failed
  showed only in the app, so the Logs tab and the Car Report never had it. Now each catalogue
  check (Check now, the automatic one) leaves a line with what came of it, an engine error
  says where it happened, a refused engine step gives its exit code, and an installer's FAIL
  and warning lines are there too. None of them carries setting values or Wi-Fi names.
  The install screen now says where the full log is. Off-car only.

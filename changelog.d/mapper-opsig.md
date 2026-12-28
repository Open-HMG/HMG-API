- **The car's own mapper finds a hidden method whose code only moved.** For a method only a
  pattern in the stock code can find, the mapper on the car (used for a build no map covers)
  compares the method's code with what other maps record. An obfuscated build can name its
  fields in another order, which moves where unchanged code reads a field, so the same
  method stopped matching: on the Korean Tucson's 261103 build, one split-screen hook point.
  Maps now also keep each such method's code without those offsets (`opsig`), and when no
  method matches exactly, the mapper takes the one method of the right shape with that code,
  under the name other maps give it. Two look-alike methods, or another name, still leave the
  point out, as before. Every map with a stock tree carries it; no point any map had changes.
  Off-car only.

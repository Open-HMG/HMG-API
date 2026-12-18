- **Smoother scrolling in the app.** The app is drawn by the GPU again. Since 2.0.0-alpha.1 it
  was drawn in software (for red and blue swapped, since fixed), which redrew the whole screen on
  the CPU for each frame of a scroll, the full-screen background glow and the panels' gradients
  worked out pixel by pixel each time. Those two are also drawn once at their size now and copied
  after, so scrolling stays smooth if the app ever has to be drawn in software again.

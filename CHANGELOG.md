# Changelog

## Unreleased

- **Control Monitors with Keyboard** (Apple silicon, off until turned on in the
  menu): the brightness keys change the brightness of the external monitor
  under the pointer, and the volume and mute keys change the volume of the
  monitor that sound plays through, over DDC/CI. Volume steps are small at
  the quiet end (0, 1, 2, 4, 6, 10, …); ⌥⇧ takes finer steps.
  Monitors that do not answer DDC (common behind hubs' HDMI ports) are
  dimmed instead; screenshots are not affected.
  The new level shows on that monitor in the same indicator macOS uses for
  its own displays and speakers. Needs Accessibility access.

## 1.0.2

- Signed with a Developer ID and notarized by Apple: no more "cannot be opened"
  warning on first launch.
- Updates keep the Screen Recording permission. Coming from 1.0.1 or earlier,
  macOS asks for it one last time.

## 1.0.1

- English-only interface; screenshots are named "Screenshot <date>".

## 1.0.0

First release.

- ⌘⇧3 captures only the display the pointer is on.
- Floating thumbnail after each capture: click to open, drag to drop the
  screenshot somewhere without saving it, swipe to dismiss.
- Takes over the system ⌘⇧3 shortcut while running and hands it back on quit.
- Launch at login.
- English and Turkish.

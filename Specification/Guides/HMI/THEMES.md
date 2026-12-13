# Themes and appearance

**Settings, Appearance** (also page 2 of the setup wizard) sets this panel's
theme and control size. It changes nothing on the PLC. A station can require a
minimum access level to change it.

## Themes

The picker groups the themes:

- **Industrial standard**: flat, conventional colours with colour reserved for
  status. The ISA-101 high-performance greys, **Process Grey** and **Process
  Grey Dark**, come first and carry an ISA-101 badge. The group also holds
  light and dark colour variants, **OLED Black**, and high-contrast light and
  dark themes for sunlit or hard-to-read screens.
- **Modern**: decorated finishes such as glow, glass, a drafting grid, paper
  and reflections.
- **Industry inspired**: themes modelled on familiar industrial interfaces,
  with their own window frame.

Whatever the theme, the meaning of a status colour stays the same: READY, BUSY,
DONE, ERROR and ABORTED, and high, medium and low severity. Only the shade
changes, chosen so every indicator stays readable on its own background in
every theme. When the operating system asks for reduced motion, decorated
panels drop their blur and blinking indicators hold steady.

## Control size

**Compact**, **Medium** and **Large** set the size of buttons, tree rows, the
mode rail and the on-screen keyboard. Use a larger size on a high-resolution
panel or for gloved operation.

## The top-bar logo

The top bar shows the Fraktal logo at its left; tapping it opens the overview.
An Administrator can show the panel's own logo there instead: **Settings**,
**Top bar logo**, **Choose image**. Use a PNG, JPEG or WebP file of at most
1 MB; the HMI checks the file's contents, not its name. The logo is drawn as
tall as the bar allows and never wider than about eight times its height.
The bar's colour follows the theme, so choose a logo that reads on the themes
your operators use, or one with its own background. **Remove** brings the
Fraktal logo back.

The logo is part of the panel's customization: exporting the customization
carries it, and importing it on another panel sets it there
([Share a customization](SHARE_A_CUSTOMIZATION.md)). Without an image, a site
title from the language catalogue takes the Fraktal logo's place
([Languages](LANGUAGE_AND_DOCUMENTATION.md#languages)); with one, that title
names the logo for screen readers and still names the window.

## Layout on small screens

On a screen narrower than about 900 pixels, the module tree moves into a
drawer, and with larger control sizes the view and settings actions move into
a menu so the connection, login and reset controls still fit.

## Reference

- [Tree and theming](../../HMI_CONTRACT.md#tree--theming-client-behaviour)

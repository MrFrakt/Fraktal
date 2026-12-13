# HMI design rules

Rules for customizing the generic HMI so that every station still reads the
same way. Each rule restates what the HMI contract and the localization
profile already require; the HMI enforces many of them at publish. They apply
to card tabs, custom and guidance tabs, the station tile and themes
([Customize tabs and cards](CUSTOMIZE_TABS_AND_CARDS.md)).

## Status colours keep their meaning

- READY, BUSY, DONE, ERROR and ABORTED, and high, medium and low severity, mean
  the same in every theme. Only the shade changes, so each indicator stays
  readable on its own background ([Themes](THEMES.md#themes)).
- Authored colour is a **semantic token** (ok, warning, info, a severity or a
  state), never a literal colour. A literal escapes the contrast every theme
  is measured against; a token is measured at 3:1 on a card in every theme
  ([bound presentation](../../LOCALIZATION_AND_MODULE_CONTENT.md#73-bound-presentation)).

## Colour is for the abnormal

- Prefer the industrial standard themes, led by the ISA-101 high-performance
  greys **Process Grey** and **Process Grey Dark**: flat, with colour reserved
  for status ([Themes](THEMES.md#themes)).
- On an operating view an OK state draws neutral. Colour marks what needs
  attention.
- A blinking state rule holds steady when the platform asks for reduced
  motion.

## Choose the display class

Every custom view declares a class, shown as a badge and recorded in exports
([Display class](CUSTOMIZE_TABS_AND_CARDS.md#display-class)):

| Class | For | Allows |
|---|---|---|
| Operating | the primary production display | semantic tokens only; no background or image controls |
| Maintenance | locating a sensor on the real machine | overlays, photographs and renders |
| Engineering | commissioning and diagnosis | anything |

Card tabs and the station tile are operating views. Do not use a maintenance
view as the operating screen: its badge shows it
([display class](../../LOCALIZATION_AND_MODULE_CONTENT.md#74-display-class)).

## Keep the overview comparable

The station tile's geometry is fixed: identity, state, chips and the message
line. Add only its slot contents, at most three metrics and two badges, and
author them per type so every tile of a kind matches. An operator compares
stations by position as much as by value
([the station tile](../../LOCALIZATION_AND_MODULE_CONTENT.md#75-the-station-tile)).

## Author once per type

Author a layout against the module's type key, not its path, so twenty
identical clamps need one layout. Override one module only where it genuinely
differs; an override replaces the type layout whole
([what a type is](../../LOCALIZATION_AND_MODULE_CONTENT.md#71-what-a-type-is)).

## Size for the panel and the hand

- Use the **Compact**, **Medium** and **Large** control sizes rather than
  resizing controls one by one; choose a larger size for a high-resolution
  panel or gloved operation. Glyphs and tap areas grow together
  ([Control size](THEMES.md#control-size)).
- Place controls in fractions of their container, never in pixels, so one
  layout is correct on a 10" desk monitor and a 21" cabinet panel. On a
  picture, use the overlay, which keeps a lamp on its sensor at every size
  ([containers](../../LOCALIZATION_AND_MODULE_CONTENT.md#72-containers)).
- Keep a view within its read budget: 200 bound values unless it declares
  less. Publish refuses a view above it.

## Show, never enforce

- A bound **visible** or **enabled** is presentation. The PLC re-checks every
  command whatever the screen shows: hiding a button removes no capability,
  and a visibility binding is never an interlock.
- Missing data never hides an indicator; Bad or Uncertain data never enables
  an input and never shows as an assumed OFF.
- Buttons map only to existing actions: manual commands, Unit start, stop and
  reset, and decision answers. A layout cannot create a new write
  ([HMI contract: administrator customization](../../HMI_CONTRACT.md#tabbed-module-detail-and-administrator-customization)).
- Dismissing a guidance tab never completes a sequence step
  ([guidance](../../HMI_CONTRACT.md#sequence-triggered-unit-guidance)).

## Naming and phrasing

- No operator text is written in the PLC. Every displayed field carries a
  localization key, `std.<area>.<meaning>` from the standard or
  `project.<area>.<meaning>` from the project, and the text lives in the
  catalogs. A key is an identifier: renaming it is a schema change
  ([design boundary](../../LOCALIZATION_AND_MODULE_CONTENT.md#1-design-boundary)).
- Machine data stays untranslated: instance names, paths, addresses, serial
  and order numbers, and engineering units.
- An I/O channel's name is the approved electrical tag, verbatim; only its
  description is translated
  ([fieldbus and I/O identity](../../HMI_CONTRACT.md#fieldbus-and-io-identity)).
- Name a status as adjective, noun, number, past-tense verb (`ClampClosed`) and
  a command as present-tense verb, adjective, noun, number (`CloseClamp`). A
  device named in the electrical schematic keeps that exact name
  ([Core §4.5](../../Fraktal_Core_Part_I.md#45-status--command-naming-patterns),
  [§4.7](../../Fraktal_Core_Part_I.md#47-schematic-priority)).

## Reference

- [HMI contract](../../HMI_CONTRACT.md)
- [Localization and module content](../../LOCALIZATION_AND_MODULE_CONTENT.md), §1 and §7
- [Themes and appearance](THEMES.md)
- [Customize tabs and cards](CUSTOMIZE_TABS_AND_CARDS.md)

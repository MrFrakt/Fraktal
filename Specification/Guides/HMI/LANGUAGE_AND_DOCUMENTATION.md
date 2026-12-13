# Language, localization and module documentation

## Languages

The first-run wizard enables the languages operators may use. Switch between
them in **Settings, Language** at any time; it does not reconnect. Adding or
removing enabled languages is an administrator's setting for this panel.

Every text on screen comes from a translation catalogue. The PLC never sends
operator prose: it publishes keys such as `std.reason.10` or
`project.step.clamp`, and the panel looks them up in its language. Electrical
tags, units, paths and raw device results are never translated.

There are two catalogues:

- **Standard** strings: the HMI's own texts and the framework's reasons.
  English and Spanish ship.
- **Project** strings: the station's own keys, such as step and module names.

An administrator can export either catalogue for a language as a UTF-8 CSV
file, translate it, and import it again. Changes apply at once; a file that fails
validation changes nothing. A key resolves from the imported override, then
the shipped text for that language, then English, and shows the key itself
only when all three are missing.

The same catalogue names the panel. The top bar shows the Fraktal logo until
the standard catalogue gives `std.app.title` a text of its own, such as the
line or station name; that text then replaces the logo and also names the
window. It is set per language, like any other string. A row that repeats the
shipped text, as every full export does, keeps the logo. A panel logo
image, when an administrator has set one, takes precedence over both
([Themes and appearance](THEMES.md#the-top-bar-logo)).

## Module information

The **Description** tab of every module shows its **Information**: the
description the station publishes for it, or a standard text when there is
none.

## Documents

The same tab lists the module's **Documentation**: PDF manuals, wiring
diagrams, setup guides or maintenance procedures, opened in the panel.

- An Engineer or Administrator adds one with **Upload PDF**; only PDF files
  are accepted, within the panel's size limit.
- An Administrator deletes one.

PDFs are stored on the panel, never in the PLC. The shipped store keeps them
on this device; a plant with several panels should provide a shared document
store, as the localization contract describes. Documents travel with a
[customization bundle](SHARE_A_CUSTOMIZATION.md).

## Who sees which section

An administrator sets the minimum level for each section of a module:
Information, Operations, Diagnostics, Configuration, Documentation and
History. The defaults are open for Information, Operator for operations,
diagnostics and documents, Technician for history and Engineer for
configuration. This controls what the panel shows; it is not secrecy.

## Reference

- [Catalog composition and fallback](../../LOCALIZATION_AND_MODULE_CONTENT.md#2-catalog-composition-and-fallback)
- [First run and administration](../../LOCALIZATION_AND_MODULE_CONTENT.md#3-first-run-and-administration)
- [Module information and documents](../../LOCALIZATION_AND_MODULE_CONTENT.md#4-module-information-and-documents)
- [Per-module section access](../../LOCALIZATION_AND_MODULE_CONTENT.md#5-per-module-section-access)

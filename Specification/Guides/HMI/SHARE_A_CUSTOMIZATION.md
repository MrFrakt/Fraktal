# Share a customization

A panel keeps its customization locally. To back it up, or to give another
panel the same layouts, export it as one file and import it there. Panels of one
TwinCAT station can also keep each other the same by themselves: see
[Set up an HMI cluster](CLUSTER.md).

## What the bundle carries

- module tabs, cards and controls, with their bindings;
- tab and section access levels, tab icons and guidance triggers;
- embedded images and backgrounds;
- module documents (PDFs) and their details;
- standard and project translation overrides for every language;
- the station tiles;
- the panel's top-bar logo;
- the layout history, up to 20 revisions per module.

It deliberately leaves out the connection: the endpoint, the Unit assignment,
the enabled languages, users and sessions. Importing a bundle therefore never
points a panel at another PLC.

## Export

1. Log in as an Administrator.
2. In edit mode, choose **Export HMI customization** and save the file.

The file is versioned UTF-8 JSON. The HMI writes schema 4 when the content
allows it, so older panels can read it, and schema 5 when it uses newer
features (authored groups, state images, navigation) or to keep images from
being stored twice. It says when it upgraded.

## Import

1. Log in as an Administrator on the target panel.
2. Choose **Import HMI customization** and select the file.
3. Confirm the merge.

The HMI checks the whole bundle first; a malformed file changes nothing.
Imported items replace items with the same identity, and anything that exists
only on the target is kept.

## Read the import report

The station on the target may not have the same module paths, for example
after a root rename. The HMI matches modules only where the match is certain:

- **exact**: the same path;
- **remapped**: the same local name under a mapped parent, or one unique
  matching path ending;
- **deferred**: no certain match. The content is kept under its original path,
  not discarded, and becomes active if that module appears later.

Review the remapped and deferred lists before relying on the import.

## Reference

- [Portable HMI customization bundle](../../HMI_CONTRACT.md#portable-hmi-customization-bundle)
- [Portable customization profile](../../LOCALIZATION_AND_MODULE_CONTENT.md#8-portable-customization-profile)

# Customize tabs and cards

An administrator can arrange what each module shows on the HMI. Customization
changes presentation only: it cannot create a new write to the PLC, and the
PLC re-checks every request whatever the screen shows. Customizations are
stored on the panel; share them with a [customization
bundle](SHARE_A_CUSTOMIZATION.md).

## Start editing

1. Log in as an Administrator and open the module.
2. Press **Edit module tabs**. The bar reads "ADMIN EDIT MODE · Changes are
   saved on this HMI".
3. Choose the scope: **This module**, or every module of its type (the option
   names the type, for example "Every Clamp & inspect station" in the demo).
   The type option appears when the module publishes a type key.

A layout made for the type applies to every module of that type. A layout made
for one module replaces the type's layout for that module completely; nothing
is merged. **Drop this module's own layout and use its type's** returns the
module to its type's layout.

## Arrange the card tabs

The built-in tabs (Overview, Hardware, Statistics, Events, Description,
Configuration) are flows of cards. In edit mode you can:

- add a card with **Add card**, remove one, or hide it;
- drag cards into order, and tabs into order under **Tab order**;
- set the minimum access level to see a card or a tab;
- set the number of **Columns**;
- make any tab, a custom one included, the default tab the module opens on.

Each card goes into the shortest column, so columns fill independently and a
tall card leaves no gap beside it. A card with nothing to show takes no space,
and a tab with nothing to show is left out of the tab strip.

## Add a custom or guidance tab

**Add tab** creates a custom tab: a form of text, values, indicators, trend
charts, buttons, configuration inputs, images, shapes, levels and groups,
bound only to values the module publishes. An authored card places one group
of such controls on a card tab. The
[form authoring guide](../HMI_FORM_AUTHORING.md) explains each control and its
settings.

A guidance tab on a Unit opens on its own when the sequence reaches a given
step, with instructions for that step. See [Follow
guidance](RUN_A_UNIT.md#follow-guidance).

## Display class

Every custom view declares what it is for:

- **operating**: semantic colours only, colour reserved for the abnormal, no
  pictures;
- **maintenance**: pictures and overlays allowed, for locating a sensor;
- **engineering**: unrestricted.

The class is shown as a badge on the view and recorded in exports. Publish
refuses a picture on an operating view, and refuses any view that would read
more values than its budget.

## The station tile

From a root Unit's edit bar, an administrator can add up to three metrics and
two status badges to the Unit's tile on the plant overview, for the station or
for its type. The tile's fixed parts never move.

## Drafts, publish and history

Edits are a draft with **Undo** and **Redo**. Operators keep seeing the
published layout until you press **Publish**; **Discard draft** drops the
draft. **Preview authored controls** shows the draft at a narrow and a wide
size, with good or bad data quality, before you publish.

Each publish keeps the previous layout as a revision with the time, the
administrator and an optional note; the panel keeps the last 20 per module.
**Restore** brings one back as a new publish.

## Reference

- [Tabbed module detail and administrator customization](../../HMI_CONTRACT.md#tabbed-module-detail-and-administrator-customization)
- [Tab layouts and guided content](../../LOCALIZATION_AND_MODULE_CONTENT.md#6-tab-layouts-and-guided-content)
- [What a type is](../../LOCALIZATION_AND_MODULE_CONTENT.md#71-what-a-type-is)
- [Display class](../../LOCALIZATION_AND_MODULE_CONTENT.md#74-display-class)
- [The station tile](../../LOCALIZATION_AND_MODULE_CONTENT.md#75-the-station-tile)

# Author Fraktal HMI forms and cards

This guide applies to Fraktal and Fraktal I5.0. The form editor uses the selected
module's published scalar fields and command catalog. PLC capability, quality,
access and release checks also apply on an authored screen.

## Create a form or card

1. Sign in as ADMIN on the station and select the module. Open **Edit module tabs**.
2. Choose **This module** for an instance layout or **Every module of this type** for
   a reusable layout. The type option is available when the module publishes a type
   key. An instance layout replaces the type layout. Use **Use type layout** to
   return that instance to its type.
3. Add a custom tab for a form, or open a card tab and add an **Authored card**.
   An authored card places a control group in the same shortest-column flow as
   the built-in cards. A form can use wrapping widths, a grid, or a maintenance
   picture with positioned overlays. A group has one level of children.
4. Add controls and select their bindings from the current module. Use project
   localization keys for captions that need translations. Use semantic tokens
   and the view class to control appearance.
5. Set the minimum access level for the tab and each authored card placement.
   The card can use up to 16 children. A card tab can show up to eight authored
   cards within its layout and read limits. See the contract for the shared
   limits. [HMI contract](../HMI_CONTRACT.md#tabbed-module-detail-and-administrator-customization)
6. Open **Preview authored controls** to inspect 400 and 1280 dp layouts, Good
   and Bad quality, and the current session or OPERATOR access. Preview uses
   the selected module's snapshot and issues no writes. Publish the draft when
   it is ready. Use layout history to restore a previous revision.

## Choose a control

| Kind | Settings and compatible data |
|---|---|
| Text | Localized or literal text with body, title or caption styling and start, centre or end alignment. |
| Value | One scalar. Automatic, numeric, duration, instant or enum-label format. Set decimals and units where applicable. Instant display can use panel time or UTC. Inspection shows the value's available metadata. |
| Indicator | One Boolean. Optional inversion, on and off text, semantic on token, and unavailable presentation for bad quality. |
| Chart | Up to eight numeric bindings with label overrides, sampling period, bounded history, decimals, unit and optional fixed Y-axis bounds. The operator can toggle series, place the cursor, freeze, pan and jump to live. Hidden series release their chart demand. |
| Button | A published catalog action or local navigation. A catalog action can show Boolean feedback. A held command uses the catalog's held style and releases when the touch ends. Unavailable actions explain the reason. |
| Configuration input | One published configuration Item. Auto, field, checkbox, toggle, dropdown, radio, stepper and slider adapt to the field's type and metadata. Radio uses a dropdown for domains larger than eight. Slider requires a finite published range. |
| Image | Embedded image with fit and alignment. Up to eight distinct Boolean or integer state matches select embedded assets. An unmatched Good value uses the base image. Images belong on maintenance and engineering views. |
| Shape | Rectangle, rounded rectangle, circle, ellipse, triangle or line. Use semantic rules and glyphs for states, pointing for triangles, and direction and arrows for lines. A visible drill-down shape can navigate. Decorative overlay shapes pass touches through. |
| Level | Bar or 270° gauge with ticks, a reference mark, semantic bands and optional PLC bounds with a stored fallback. An unavailable gauge removes the needle and shows `?`. |
| Group | A titled card with up to 16 controls from the same tab. Children inherit the group's visibility and use its interior width. A group can be placed in a grid cell or as an authored card, or flow inside a custom form. |

### Text, values and buttons

A custom tab can be a plain column of readouts: Text for headings and labels,
Value for each published scalar, and a Button for a catalog action with its
feedback.

### Group cards and levels

A Group gathers controls into one titled card, which can sit among the
built-in cards of a tab. Level shows a value against its range and bands.

### Configuration inputs

Each configuration input binds one published configuration Item. The Item's
type and metadata decide which styles fit: a slider, for example, needs a
published range.

### Pictures and shapes

Image and Shape controls are placed over a picture of the machine, so they
belong on maintenance and engineering views.

### Charts

A Chart samples up to eight numeric values, and only while it is on screen.

## Configuration writes and navigation

Select the configuration **Item** published by the target PLC. Its capability
supplies the write key, revision, type, domain, range and required access. A
control can display a read-only Item. The editor stages changes and sends a
write only when **Apply** is pressed. Readback supplies the authoritative value.
A stale revision, insufficient access, an unavailable capability, or a failed
release condition can prevent a write. Check the explanation shown by the
editor. The same configuration editor is used in the built-in Configuration
cards. See the [configuration contract](../HMI_CONTRACT.md#tabbed-module-detail-and-administrator-customization).

For a navigation button or shape, leave the relative module path empty to open
a tab on the current module. To target a child, enter its dotted relative
instance path, such as `ClampStation.Cylinder`. Choose the destination tab or
enter its ID. The HMI resolves the path on each instance and checks the assigned
root scope and destination access again when pressed.

## Use an existing feature when it owns the data

| Need | Existing owner |
|---|---|
| Active events, history, first-out and release conditions | Events and diagnostic cards, release report and the PLC diagnostic model |
| Sequence analysis, cycles and elapsed time | Sequence and cycle-analysis cards, backed by the published step and timing data |
| Parameter sets, configuration records and recipes | Parameter-set dialog and Configuration cards |
| Documentation, language, keyboard and navigation | Description documents, localization settings, on-screen keyboard and module shell |
| Shared styling, state mappings and containers | Theme palette, ordered state rules, tab flow, grid and image overlay |
| Data demand and request lifecycle | Repository read tiers, configuration editor and catalog command handler |

General row and grid controls, histograms, statistical process charts, XY plots
and surfaces require a bounded data contract with units, quality, coherence and
sample identity before they can be added. User account management belongs to
the identity provider. Native application hosts, arbitrary file or URL viewers,
invisible hotspots, custom formulas and literal styling are outside the authored
form model.

## Back up or share a layout

Use **Export HMI customization** before replacing a layout. Import into the other
edition using **Import HMI customization**. The bundle carries layouts, assets,
revision history and portable localization overrides. Connection and login
settings are panel-local. The writer can still emit schema 4 for compatible
content. Schema 5 is required for new settings such as authored groups, state
images and navigation. An older reader needs an export it can parse. Review the
import report for remapped or deferred module paths. [Customization profile](../LOCALIZATION_AND_MODULE_CONTENT.md#8-portable-customization-profile)

The [screenshot tool](../../FraktalCore/HMI/tool/screenshots/README.md) can render
these presentations from the included simulator and synthetic form profile.

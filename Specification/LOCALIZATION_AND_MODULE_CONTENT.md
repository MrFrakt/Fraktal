# Localization and module-content profile

This profile is normative for the Fraktal generic HMI. It extends the data-driven
contract without adding station-specific screens. The PLC publishes stable keys and
structured values; the HMI owns human language, formatting, documents, and view policy.

## 1. Design boundary

Operator-facing prose **shall not be authored in PLC logic**. Every displayed PLC field
(diagnostic, alarm, release condition, interlock/permissive, command label, sequence
step, decision prompt/option, safety-device description, hardware description, and I/O
description) carries an immutable localization key:

- `std.<area>.<meaning>` is owned by the Fraktal standard and is translated in the
  standard catalog.
- `project.<area>.<meaning>` is owned by the machine/project and is translated in the
  project catalog.

Keys are contract identifiers, not English fallback sentences. Renaming a key is a
schema change. The HMI **shall** display the unresolved key conspicuously when no
fallback exists; silently displaying an empty string is forbidden.

The following remain untranslated machine data: OPC UA browse names and paths, module
instance names, model/order/serial identifiers, user names, raw device payloads,
addresses, protocol commands and filenames. An engineering unit published as a code
(`UnitCode`, Core §3.10.2) is shown through its `std.unit.<name>` key; unit text that a
binding publishes without a code is shown as it is. The HMI localizes the
labels around those values and formats dates, times, and numbers using the active locale.
Device reply data that helps diagnosis is carried as a structured value alongside a
message key; it is never concatenated into translated prose in the PLC.

An audit record is one text field, so it carries both parts in a fixed form: the key,
then `: `, then the untranslated details, for example
`std.audit.operatorAction: maria [kind=14]`. The HMI translates the key and shows the
details as published.

The `ReasonCode` remains the stable numeric diagnostic identity. `Description` is now a
localization key rather than fallback prose. Structured context (`SourcePath`, current
step, awaited module/condition, timestamps, and measured values) remains separately
published so translations never need to parse a PLC-built sentence.

## 2. Catalog composition and fallback

For an active locale, resolution order is:

1. the matching scope's override CSV;
2. that scope's shipped/source-language default;
3. the shipped English/source default;
4. the unresolved key.

Standard and project keys stay in their owning files so upgrades cannot silently
shadow each other. Runtime UI source strings are also routed through the catalog; new
code should use semantic keys rather than generated compatibility keys.

Catalog CSV files use UTF-8 and this exact header:

```csv
schemaVersion,scope,locale,key,value
```

`schemaVersion` is currently `1`; `scope` is `standard` or `project`; `locale` is a BCP
47 language code supported by the HMI. RFC 4180 quoting is used for commas, quotes, and
newlines. Import **shall** validate schema, scope, locale, key prefix, duplicate keys,
and row shape before replacing the selected override. A failed import leaves the prior
catalog intact. Export produces one standard file and one project file per language.

## 3. First-run and administration

Before connection configuration, first run presents the languages that have texts:
those the HMI ships (English and Spanish) and any the site has imported a catalog for.
A language without texts **shall not** be offered to operators, because its screens
would read in English under another language's name. The
device language is enabled and selected when it has texts; English is the fallback. The
user may enable several languages and choose the initial language. This choice is
stored locally with connection settings. Operators can switch among enabled languages
without reconnecting.

An authenticated administrator can later import/export the two CSV scopes for any
supported language. Importing a catalog for a language the HMI ships no texts for makes
that language selectable. Catalog changes apply immediately. Adding or removing the set of
enabled languages is an administrative deployment setting; it does not alter PLC data.

## 4. Module information and documents

Every discovered module may publish a `DisplayNameKey` and `DescriptionKey`. The module
detail renders an Information section from those keys. Missing descriptions use the
standard `std.module.noDescription` key.

Any module may have zero or more PDF documents (manuals, wiring diagrams, setup guides,
maintenance procedures). An Engineer or Administrator may upload a PDF; an
Administrator may delete it. Each record contains module path, stable document ID,
filename, localizable title key and source-language title, uploader, UTC timestamp, and
PDF bytes/content reference. Upload validates the `%PDF-` signature and deployment size
limit before committing. PDF binaries never enter PLC memory or recipe data.

The shipped store is device-local (atomic JSON generation plus last-known-good backup
on native platforms, IndexedDB on Web) and is suitable for commissioning/single-HMI
use. An older Web `localStorage` record is migrated into IndexedDB on first load. A
production multi-HMI deployment
**should** replace the `ContentStore` adapter with an authenticated shared document
service/object store, keyed by stable asset/module identity and providing integrity
hashes, backup, malware scanning, retention, and audit. Browser quota makes large local
PDF storage inherently deployment-dependent.

## 5. Per-module section access

The standard sections are Information, Operations, Diagnostics, Configuration,
Documentation, and History. Each module path has an HMI policy giving the minimum
`AccessLevel` for each section. Defaults are:

| Section | Minimum level |
|---|---|
| Information | Open (`NONE`) |
| Operations | Operator |
| Diagnostics | Operator |
| Configuration | Engineer |
| Documentation | Operator |
| History | Technician |

Only an Administrator edits these thresholds. Engineer and Administrator may upload
documents even when ordinary document viewing has a lower threshold. The policy is
local HMI presentation control and defense in depth; it is **not confidentiality**,
because published OPC UA data can be read by another client. If a section contains
sensitive data, the OPC UA server or gateway shall enforce read authorization. Every
write remains independently release-gated and rechecked by the PLC.

## 6. Tab layouts and guided content

Every module has the built-in card tabs that `HMI_CONTRACT.md` lists (Overview, Hardware,
Statistics, Events, Description, Configuration), each shown when it has content; category
capabilities may add standard Motion, Vision, Code Reader, or RFID tabs. An Administrator may change the minimum
view level of every tab and may add custom or Unit-guidance tabs. Custom controls use
the same catalog resolver as the built-in HMI: their source title, label, and text are
stored in the layout, and translated overrides remain in the standard/project catalog.
Identity, paths, and raw device results remain untranslated per §1.
Custom/guidance tabs use a portable icon preset and may include an embedded background
image with aspect-ratio fit, alignment, and margin settings. Control
bindings are selected with autocomplete from compatible scalar OPC UA values owned by
the current module; charts may select up to eight numeric series.

Every bound tag retains OPC UA quality, runtime type, and timestamps. Bad/Uncertain
bindings remain in the layout but render unavailable, do not generate trend samples,
and cannot enable a configuration write. Controls use responsive quarter/third/half/
two-thirds/full width presets in a wrapping flow layout and may be drag-reordered in
edit mode.

Editing uses an HMI-local draft. Mutations and undo/redo never alter the published
operator layout. `Publish` validates the complete draft, stores the previous layout as
a revision with administrator/time/change-note metadata, then atomically makes the new
layout visible. The store retains at most 20 revisions per module. Restore is itself a
publish operation: it saves the layout being replaced before activating the selected
revision.

Guidance tabs bind to `CurrentStep.StepNo` and/or `CurrentStep.StepName`. `*` is reserved
for generic `WAIT_OPERATOR` guidance. The HMI displays guidance; the PLC sequence owns
the wait and the typed decision/condition that releases it. A local layout cannot make
an instruction into a safety acknowledgement or a PLC completion condition.

## 7. Faceplates, containers, and bound presentation

Section 6 describes a layout owned by one module path. That scope does not survive a
real station: twenty identical clamps need twenty layouts, and a correction is twenty
edits. A layout is therefore authored against a module **type** and instantiated for
every module of that type, which is the same self-description the generic HMI already
renders from — a module is found by `Status/ModuleType`, so the type is available
before any layout is resolved; §7.1 says what a type is. A path-scoped layout remains available as an
**override** for the one press that genuinely differs, and resolution is
type-then-override with the override replacing the type layout entirely rather than
merging into it. Partial merge is excluded deliberately: a half-inherited layout is
not reviewable, because nothing on screen says which half came from where.

### 7.1 What a type is

`Status/ModuleType` distinguishes a Unit from an Equipment Module from a Control
Module. It does not distinguish a clamp from a door, and the press publishes three
instances of one declared cylinder under three different display names, so neither the
coarse enum nor the instance name identifies what a faceplate is authored against.

A module therefore publishes a **type key** alongside its display name key: a stable
identifier in the `project.moduleType.*` namespace, resolved through the catalogs of
§2 like any other key. A type the Fraktal standard library ships takes
`std.moduleType.<type>` instead, by the same ownership rule as every other key (§1).
A type key carries no `.name` suffix: that suffix belongs to the display name key. Static text belongs to the front end's dictionaries rather than
to PLC values (§1), and a type is named the same way — the controller publishes the
key, the HMI owns the prose, and the type name is translated with everything else.

The type key is **an identifier first and a display key second**. Every instance of a
type publishes the same key; two types never share one; and renaming it is a breaking
change that re-scopes every faceplate authored against it, exactly as renaming a type
would be. A module that publishes no type key falls back to the coarse `ModuleType`
scope, which is the behaviour before this section existed.

Because the key is a vocabulary entry rather than a controller construct, a faceplate
authored against `project.moduleType.pneumaticCylinder` applies to every station that
declares that type — across bindings. A TwinCAT press and an Allen-Bradley press whose
cylinders declare the same type key share one faceplate, which is the platform-neutral
claim of the standard applied to presentation rather than only to the data contract.

### 7.2 Containers

A view places controls in a container, and two container kinds exist because the two
jobs have different geometry.

A **grid container** divides its width into a fixed column count and places each
control at a column/row origin with a column/row span. Geometry is expressed in
fractions of the container, never in pixels, so the same layout is correct on a 10"
desk monitor and a 21" cabinet panel — the rule §6 states for flow layouts, restated
for placement. A layout may declare per-breakpoint variants keyed to the operator
control-scale presets; a view without variants is scaled rather than reflowed.

An **overlay container** places controls as a percentage of an image's own box, and
exists because a grid cannot hold an annotation onto a picture. A cell is a fraction
of the container; when an image letterboxes inside a container of a different aspect
ratio, the cell no longer covers the thing it annotated, and an indicator that has
silently moved off its sensor is worse than no indicator. Overlay coordinates are
therefore relative to the image, and the image's intrinsic aspect ratio is part of the
stored layout. The image travels embedded in the layout, so its aspect ratio is stored
with it and is not recorded a second time; positions are fractions of the box the image
is actually painted in after fit, alignment and margins, including the part a `cover`
fit crops away.

Controls in either container carry a **z-order** and may belong to a named **layer**.
Layers are show/hide sets, not stacking — a maintenance overlay, a set of sensor
identifiers — and a layer's visibility may itself be bound, so one condition reveals
or hides a whole annotation set.

A **group** is a control in the tab's flat control list. Each child names its group
by `groupId`. Group membership shall stay within the tab and shall be one level deep.
A view may hold 64 controls including groups and their children. A group may hold
16 children. A grid places the group as a unit. Its children flow within its card
and inherit the group's visibility and layer in addition to their own. An authored
card placement on a card tab names the group in `groupId` and carries the same
`hidden` and `requiredLevel` flags as a built-in placement. A card tab may hold up
to eight authored placements and 48 placements overall. Publish and schema 5
import reject an unresolved or nested group, unresolved or duplicate authored
placement, or ungrouped non-group control on a card tab.

### 7.3 Bound presentation

A control property may be bound rather than fixed. A binding names a source — a
compatible scalar owned by the module, as §6 requires of every binding — and a
**transform** that maps the source value onto the property. The transform set is
bounded: comparison against a constant, a range-to-token map, an enum-to-token map,
and boolean inversion. Mapping a value onto a fill level, slider position or
angle changes its presentation. Numeric readouts show the PLC value in its
published unit. An expression language is excluded. It would be a surface
nobody can review, a cost nobody can bound on a display holding two hundred
indicators, and a second place where station behaviour is defined.

Bindable properties are `visible`, `enabled`, colour token, blink, icon, rotation,
fill level, opacity, and layer membership. Enumerating conditions as individual
features — a visibility flag, then an enable flag, then an editable flag — produces a
fourth request for every third delivered; one mechanism over a declared property set
does not.

**A bound `visible` or `enabled` is presentation, never enforcement.** The PLC remains
authoritative for access, releases, interlocks, and acceptance per §6 and Core §7.6/§7.7,
and it re-checks every request whatever the screen showed. A layout that hides a
button has not removed a capability, and a station whose interlock is a visibility
binding has no interlock. This is stated because this is the feature that invites the
mistake.

Authored colour selects a **semantic token** — the ok/warning/info/severity/state
vocabulary the shipped themes already resolve — and never a literal colour. A literal
walks straight out of the contrast guarantees the themes are measured against, and an
operator-authored shade that is legible on the theme it was drawn in is not legible on
every other theme. Tokens keep authored content inside the same measurement as
built-in content.

A view declares a **binding budget**. Every bound property is a read, and a display
holding several hundred of them degrades the session that renders it, so the budget is
part of the layout and refused at publish rather than discovered on the panel. Charts
keep the eight-series limit of §6. Until a view declares its own, the **standard
budget of 200 bound reads per view** applies; a declared budget may lower it, never
raise it.

### 7.4 Display class

Every view declares a class, and the authoring rules tighten with it.

An **operating** view is a primary production display. Colour is reserved for abnormal
conditions, authored content uses semantic tokens only, decorative imagery is refused,
and the contrast requirement is enforced at publish. A **maintenance** view permits the
overlay container and photographic or rendered imagery: locating a sensor on the real
machine is a maintenance task, and a render serves it better than a schematic. An
**engineering** view is unrestricted, for commissioning and diagnosis.

A custom view can declare its class. Card tabs are operating views. A view carries imagery if it has a background or contains an image control.
A stored view without a class takes **maintenance** when it carries imagery and
**operating** otherwise. The class is visible on authored views.

The distinction follows the industrial-HMI practice the display hierarchy already
reflects, where realism on a primary operating display adds visual noise without
information and measurably delays detection of an abnormal condition. It is a
statement about where an image belongs, not a prohibition on images.

A view's class is **visible on the view** and recorded in the exported profile, so a
maintenance display standing in as an operating screen is apparent to anyone at the
panel and auditable afterwards. A class that could be claimed silently would be
claimed silently.

### 7.5 The station tile

The plant overview is the top of the display hierarchy, and its purpose is comparison
across stations at a glance. Its tile geometry is therefore **fixed** — identity,
state, a bounded set of metric slots, a bounded set of badge slots, and the first-out
or step line — while the **contents of each slot are type-authored** from the same
binding and token vocabulary as any other view.

Per-tile freedom is refused for the reason the level exists: tiles that differ in
layout cannot be scanned as a set, and an operator comparing twelve stations is
reading position as much as value. The fixed geometry also bounds the read cost of the
one screen that renders every station at once. A tile is an operating view by
definition and carries those rules whatever class its module's other views declare.

## 8. Portable customization profile

The HMI customization bundle is a portable backup of administrator-owned
presentation state. It includes module documents, section and tab access
thresholds, tab and control definitions, icon choices, canonical repository
bindings, embedded control and custom-tab background images, guidance triggers,
standard and project localization overrides, the panel's top-bar logo, and
bounded layout revision history.

The portable reader accepts customization schemas `1` through `5`. Schema `4`
carries the §7 features, including type scopes, grid geometry and scale variants,
layers and z-order, bound presentation, display classes, read budgets and
station-tile slots. It also carries layout revision history, action confirmation
and responsive control widths. A layout uses legacy defaults for settings absent
from its bundle. Import preserves stored type scopes and geometry.

Schema `5` adds typed input variants and their step and tick settings, readout
format and unit settings, text alignment and role, indicator settings, and the
optional Boolean feedback binding on a catalog action. It also carries control
groups and authored card placements, level variants and settings, ellipse, triangle
and line settings, and image fit, alignment and state selection. Chart settings
can declare `seriesLabels` in binding order and an increasing pair of finite
`yMinimum` and `yMaximum` values. A button or shape with the `navigate` action
stores `navigateTarget` with a relative `path` and destination `tab` ID. Import and
publish reject malformed target paths and incomplete or invalid fixed Y bounds.
Trend samples and viewer settings are session-local. Export writes
schema `4` with inline images when the active layouts, tiles and retained revisions use
schema `4` features and the encoded bundle fits the 64 MiB import limit. Export
uses schema `5` for the new settings or to deduplicate a larger inline bundle.
The export operation reports an automatic upgrade for size.

Schema `5` stores images once in the bundle's `assets` map. Its keys are
`sha256-<lowercase hex SHA-256 of the decoded bytes>` and its values are base64
strings. Image controls, their states and backgrounds refer to an asset by
`imageRef`. An image state stores `equals` as an integer and uses the same
per-control image limit as the base image. The bundle limits are 256 assets,
48 MiB of decoded assets and 64 MiB encoded, with the original per-control
and per-background image limits. The reader verifies hashes
and resolves references before applying any changes. Format errors in control
settings, schema version and asset references identify their JSON Pointer.

The optional top-level `logo` object carries the panel's top-bar logo:
`imageBase64` (schema `4`) or `imageRef` (schema `5`), and `imageName`. The image
is a PNG, JPEG or WebP file, recognised by its signature rather than its name, of
at most 1 MiB. Any schema may carry it; a reader that predates it ignores it. A
bundle without `logo` leaves the target panel's logo unchanged, and an invalid
one fails the whole import before anything changes.

A schema `5`-capable build stores local content in `module_content.v5.json` on
native panels and uses the `.v5` suffix on the Web content key. It reads the
prior store when the new generation is unavailable and writes to the new
generation. If an older build is reinstalled it opens the prior store. Export
edits made in that older build before upgrading again if they need to be merged.

Import validates bundle size, schema, duplicate IDs, enum values, binding
cardinality, chart bounds, document signatures, image payloads and catalog shape
before merging. Imported IDs and keys update matching items, and target-only
tabs, documents, policies and localization overrides are preserved.

Project structure drift is not file corruption. Import reconciles an old module path
to the current live forest only when the match is deterministic: exact identity,
mapped-parent plus identical local name, or one unique longest dotted suffix. It never
guesses between duplicate local names. Unmatched/ambiguous profiles remain stored at
their source paths as deferred content instead of aborting the rest of the import or
being deleted. The completion report lists exact, remapped, and deferred paths so
commissioning can review every decision. A later import or the module's return can make
deferred content active.

Connection/bootstrap configuration is intentionally separate and is never exported:
endpoint, transport, `EverConnected`, selected Unit scope, credentials/session, enabled
languages, and active language remain local to the target HMI. This makes a profile
portable between Windows, Linux, Android, and Web deployments without accidentally
redirecting the target to the source PLC. Imported localized text applies immediately.

## 9. Plug-and-produce consequences

Adding a module type requires no HMI screen. It contributes stable standard/project
keys, optional description/document metadata, and the existing typed facets. Catalog
coverage is lintable: production PLC code may contain key literals, protocol data, and
identities, but no operator prose in displayed fields. A commissioning export supplies
the complete standard and project translation worklists before acceptance testing.

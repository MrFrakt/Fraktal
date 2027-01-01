# Configure and parametrize a station

A station carries two kinds of editable data, and each value lives in the
module that uses it. There is no central configuration block: a value is
declared, bounded and validated by its owner, and the HMI, parameter sets and
persistence all reach it through that one declaration.

## Two kinds of data

| | Model data (`ParCfg`) | Station data (`StationCfg`) |
|---|---|---|
| Varies | per product model | per deployment |
| Examples | target positions, speeds, tolerances, a dwell time | an MES address, a scanner's baud rate, a calibration |
| Selected by | the root's active model, at changeover | nothing: it stays when the model changes |
| Lives in | the module that uses it | the module that uses it |

A module that needs both declares both. A servo's positions belong to the axis
module (or the gantry EM that owns the axes), the MES endpoint to the host
interface module. Data shared by several stations on a line has one owner and
is mirrored by the others; see Core
[§3.8e](../../Fraktal_Core_Part_I.md#38e-line-config--one-owner-mirrored).

Every `ParCfg` and `StationCfg` structure starts with `SchemaVersion : UINT`.
Adding a member is a schema change: stored data with an unknown version is
migrated or refused, never read field by field.

## Models and changeover

A root Unit has an **active model**: a model code, optionally with family,
variant and named fields. Selecting a model resolves the `ParCfg` of every
module under that root through a **recipe provider**. The provider is injected
by the composition root, so the same module works whether its records are held
in the PLC, read over OPC UA, fetched from a REST service or a socket. A
record is addressed by the model code and a **recipe key** naming the module's
role.

A changeover is a transaction across the whole tree:

1. **`PrepareRecipe(Model)`**, called down the tree, loads each module's record
   into staging and validates it: schema version, ranges, anything that can
   fail. A module that rejects it faults with `RECIPE_INVALID`.
2. If anything rejects, **`AbortRecipe()`** discards every staging buffer. No
   active value and no model identity changes.
3. If everything accepts, **`CommitRecipe()`** swaps staging into the active
   `ParCfg` everywhere at one scan boundary. It cannot fail and does no I/O.

The base class does all of this for a module that registers its record, a
staging copy of the same type and its recipe key once in `Setup`:

```iecst
Ok := _M_UseRecipe(pParCfg := ADR(ParCfg), pStaged := ADR(_staged), Size := SIZEOF(ParCfg),
    RecipeKey := 'PusherEM', Provider := Recipe) AND Ok;
```

The provider refuses a record with another schema version. The module adds only
its own limits:

```iecst
METHOD PROTECTED _M_ValidateRecipe : BOOL
_M_ValidateRecipe := SUPER^._M_ValidateRecipe();
IF TIME_TO_UDINT(_staged.Dwell) > MAX_DWELL_MS THEN
    _M_Fault(E_Reason.RECIPE_INVALID, 'std.error.recipeSchemaInvalid');
    _M_ValidateRecipe := FALSE;
END_IF
```

The starter's Pusher still writes the three methods itself. That stays valid; it
must then call `SUPER^` in each, or its children keep the old model.

A Unit with a finite set of models publishes them as a catalog, so the HMI
offers a choice instead of a text field.

## Make a value editable

Being visible is not being writable. A value becomes editable only when its
module **registers it as a write capability**: a key, the label key the HMI
shows, its kind (model or station data), where it is stored, its limits and
whether the module must be idle to change it. The HMI then renders the right
input, the PLC refuses anything out of range, and the change travels through
the acknowledged request mailbox with the user's access level checked.

The starter's Pusher registers its dwell time, 0 to 10 seconds, editable only
while idle:

```iecst
Ok := M_RegisterConfigDuration(Key := 'pusher.dwell', Item := 'ParCfg/Dwell',
    LabelKey := 'project.config.dwell', Kind := E_ConfigKind.PAR_CFG,
    pTarget := ADR(ParCfg.Dwell), MinimumMs := 0, MaximumMs := MAX_DWELL_MS,
    RequiresReady := TRUE) AND Ok;
```

There is one registration method per kind of value: numbers (with an
engineering unit and mandatory limits), durations, flags and choices from a
fixed set. A module that must reject a write for its own reasons, for example
while a manual command is active, adds that rule in its write handler.

**Every offered model is editable.** A root that registers its model region
lets the HMI read and edit the data of any model in its catalog without a
changeover: the value is loaded, changed and saved back to that model's record
through the provider's store, and the running recipe is untouched. An edit of
the active model is saved too, so a changeover away and back keeps it.

A value may also be **taught**: captured from the machine, for example the
current axis position, and offered to an engineer to accept, instead of typed
in. See Core [§3.8c](../../Fraktal_Core_Part_I.md#38c-teach-capture--acquiring-a-value-from-the-machine).

## Keep it across a restart

An accepted write is **live** at once; that does not make it **durable**. A
station declares where its data persists and within what window, and the root
publishes whether any accepted write is still pending or has failed, which the
HMI shows as a banner. At start-up a module runs on its restored values or, if
they are missing or have the wrong schema, on its defaults with an event
naming the module. The station chooses whether that loss only annunciates or
also blocks Start until an engineer acknowledges it.

The medium is pluggable: retentive PLC memory by default, files on the
controller or host, or an external store through a connector. The store only
moves bytes. Everything read back is validated by the owning module.

## Parameter sets

A root may save, list and load **named sets**: a station set carries the
station data of its subtree, a model set the model data of one model. A set
is one record per registered value, never a memory image, so a file, database
or MES can read it, and a value the target no longer has is reported, not
dropped. Loading is staged and all-or-nothing: every record is validated before
anything changes, and a model set is applied as a changeover. Saving or loading
a whole set is its own gated action, separate from editing one value.

## Data classes

Beyond model and station data, a station may declare its own **data classes**,
each with its own read and write access level, and assign values to them. See
Core [§3.8d](../../Fraktal_Core_Part_I.md#38d-data-classes-and-per-value-access).

## What the operator sees

The Configuration tab of each module lists its registered values, grouped and
labelled, with the model selector and parameter sets on the root. See
[Configuration and parameter sets](../HMI/CONFIGURATION.md).

## Per brand

- **TwinCAT 3.** `M_RegisterConfigNumber`, `M_RegisterConfigDuration`,
  `M_RegisterConfigFlag` and `M_RegisterConfigChoice`; the shipped
  `FB_LocalRecipeProvider`; `VAR PERSISTENT` flushed on a rate-limited write so
  a power loss does not discard accepted values.
  [Part II §3.8](../../Fraktal_TC3_Part_II.md#tc3-38-configuration-value-type-binding),
  [§3.8b](../../Fraktal_TC3_Part_II.md#tc3-38b-persistence-mechanics).
- **Siemens TIA Portal.**
  Part IV §3.8,
  §3.8b.
- **Allen-Bradley Studio 5000.** An editable value stands in eight tables and eight
  routines that all count the values, so do not add one by hand.
  [This tool](../../../FraktalCore/PLC/Allen-Bradley/Templates/README.md#make-one-more-value-editable)
  adds it to the exported project, also to the starter.
  [Part III §3.8](../../Fraktal_AB_Part_III.md#ab-38-configuration-providers-and-value-type-binding).

## Reference

- Core [§3.8 Recipe and type data](../../Fraktal_Core_Part_I.md#38-recipe--type-data-and-its-source),
  [§3.8b Persistence and parameter sets](../../Fraktal_Core_Part_I.md#38b-persistence-lifecycle-and-parameter-sets)
- Core [§3.10.2 Configuration manifest and write capabilities](../../Fraktal_Core_Part_I.md#3102-bounded-configuration-manifest-and-typed-write-capabilities)
- Core [§3.1 Root model identity](../../Fraktal_Core_Part_I.md#31-overview),
  [§7.7 Access levels](../../Fraktal_Core_Part_I.md#77-user-access-levels-gated-actions)

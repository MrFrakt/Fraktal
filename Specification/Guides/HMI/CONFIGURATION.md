# Configuration, parameter sets and model export

The **Configuration** tab of a root Unit edits the values the PLC declares as
editable. The HMI builds every field from that declaration: its name, type,
unit, range or list of choices, and whether the Unit must be idle to change
it. A value the PLC does not declare cannot be edited from the HMI.

## The configuration cards

- **Model config**: the recipe of one model. It shows the running model unless
  you pick another; you can edit a model that is not running.
- **Station config**: this station's own settings, whatever the model, such as
  addresses or **Mode-switch protection**.
- **Line config**: settings owned by the line the station belongs to, such as
  its shift calendar.

## Change a value

1. Edit the field. The editor checks the value against the declared type and
   range at once.
2. Press **Apply**. The HMI sends one write and waits for the PLC's answer. On
   acceptance the field shows the value the PLC read back.
3. **Discard** restores the PLC's current value.

The PLC checks the value again and may refuse it; the field then explains why.
Apply is unavailable, with an explanation, when your access level does not
allow the write, when the connection is read-only, or when the Unit must be
idle and is not. A pending edit is dropped when you switch model, lose access
or lose the connection; a write whose answer was lost is reported as unknown
and never sent again.

Some values can be captured from the machine instead of typed, for example a
taught position: the capture is a write whose value comes from the PLC.

## Parameter sets

A parameter set is a named, complete set of values that the PLC stores. From
the configuration card you can save the current values as a set, load a set,
list, delete, export and import sets.

- Loading a set replaces the machine's settings. The PLC checks the whole set
  before applying any of it. If it refuses, it names the one value at fault so
  you can correct it; nothing changed.
- Set operations need the parameter-set access level; a model set also needs
  the model-changeover level. The Unit must be idle.

## Create a model

When the station has room for more models, **New model** copies the running
model, another model or a saved model set under a new model code. The new
model is created inactive; switch to it with an ordinary changeover. **Create
model from set** does the same from a saved model set.

## Export current values

Where the PLC supports it, **Export current values** writes the current values
of a card to a file (`.jsonl`) you can download or copy. It does not use a
saved-set slot.

## Durability

An accepted value is live at once, but reaching non-volatile storage takes a
moment. If a write did not reach storage in time, or the PLC lost its saved
settings at startup, a banner says so. **Acknowledge lost settings** (Engineer
level) accepts the loss; it restores nothing. Until then a station may refuse
Start.

## Reference

- [Configuration write capabilities](../../HMI_CONTRACT.md#configuration-write-capabilities)
- [Parameter sets](../../HMI_CONTRACT.md#parameter-sets-core-38b)
- [Optional model catalog and current-value export](../../HMI_CONTRACT.md#optional-runtime-model-catalog-and-current-value-export)

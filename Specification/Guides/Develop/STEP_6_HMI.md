# Add the HMI

The generic HMI renders any Fraktal station from what it publishes, so there
are no station screens to program. This step installs it, connects it to the
station, sets up users and languages, and arranges what operators see.

## Inputs

- A station that passes its tests on the simulated target ([step 5](STEP_5_TEST.md)).
- From the plan: the HMI platforms, the languages, the user roles and which
  root Units each HMI shows ([step 1](PLAN.md)).

## Actions

1. Read [What the HMI does](../HMI/WHAT_THE_HMI_DOES.md), then
   [install it](../HMI/INSTALL.md): the native Windows HMI, or the Web HMI
   through the gateway ([Windows quick start](../HMI/WINDOWS_QUICKSTART.md)).
2. [Connect to the PLC](../HMI/CONNECT.md) with your brand's transport, and
   assign this panel the root Units it should show.
3. Check that the module tree matches the model: every module, with its tier
   and name. A missing module is a publication fault in the PLC, not something
   to add in the HMI.
4. Raise the PLC's access levels from the open default and provision the users
   on the PLC ([Users and access](../HMI/USERS_AND_ACCESS.md)).
5. Supply the project's translations and module documents
   ([Language and module documentation](../HMI/LANGUAGE_AND_DOCUMENTATION.md)).
6. Check the configuration cards and parameter sets against the model's
   editable values ([Configuration and parameter sets](../HMI/CONFIGURATION.md)).
7. Customize only where the operator needs it: card tabs, custom and guidance
   tabs, the station tile, the theme
   ([Customize tabs and cards](../HMI/CUSTOMIZE_TABS_AND_CARDS.md),
   [Author forms and cards](../HMI_FORM_AUTHORING.md),
   [Themes](../HMI/THEMES.md)). Follow the
   [HMI design rules](../HMI/HMI_DESIGN_RULES.md).
8. Export the customization and keep it with the project
   ([Share a customization](../HMI/SHARE_A_CUSTOMIZATION.md)).

## Deliverable

An HMI connected to the simulated station, showing the right root Units, with
users, languages and documents in place, and the exported customization
bundle stored with the project sources.

Next: [deploy and commission](STEP_7_DEPLOY.md).

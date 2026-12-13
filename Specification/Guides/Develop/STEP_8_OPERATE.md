# Operate and maintain

A handed-over station is run by operators and kept running by controls and
maintenance engineers. Both work from the same HMI: what each person can do is
set by the PLC's access policy, not by a different screen.

## Inputs

- The commissioned station and its handover record
  ([Acceptance and handover](ACCEPTANCE.md)).
- Users provisioned on the PLC for every role.

## Operator tasks

- Find a station and its modules: the plant overview, the module tree and the
  banners ([Navigate the plant](../HMI/NAVIGATE.md)).
- Choose a mode, start and stop, answer a decision, follow guidance and change
  the model ([Run a Unit](../HMI/RUN_A_UNIT.md)).
- Run manual and held commands, read why a control is blocked, and reset after
  a fault. A reset clears the latch, never the condition: remove the cause
  first ([Manual and held commands](../HMI/MANUAL_COMMANDS.md)).
- Read active events and the history, and shelve an alarm where the station
  allows it ([Events, alarms and shelving](../HMI/EVENTS_AND_ALARMS.md)).
- Follow the sequence chart, cycle timing, counters and shifts
  ([Sequences, trends and performance](../HMI/SEQUENCES_AND_TRENDS.md)).

## Controls and maintenance engineer tasks

- Diagnose I/O: the fieldbus view, I/O identity, and forcing in a
  commissioning build only ([Fieldbus, I/O identity and forcing](../HMI/FIELDBUS_AND_IO.md)).
- Read safety and control-power status, device links and tabs, curves and
  part genealogy ([Safety, devices and part genealogy](../HMI/SAFETY_AND_DEVICES.md)).
- Watch system health and clock quality
  ([System health](../HMI/SYSTEM_HEALTH.md)).
- Maintain configuration and parameter sets, and acknowledge lost settings
  ([Configuration and parameter sets](../HMI/CONFIGURATION.md)).
- Maintain users and the access policy ([Users and access](../HMI/USERS_AND_ACCESS.md)).
- Find a symptom and its remedy, then check the layers in order
  ([Troubleshooting by symptom](../Start/TROUBLESHOOTING.md)). When that does
  not settle it, [get help](../Start/GET_HELP.md).
- Change the program only through the steps that built it: model, program,
  test, deploy, with a new acceptance record. Update the backups listed in the
  handover.

## Deliverable

A station that stays in production, with every change, correction and
incident traceable to a record.

# Reusable module catalog

<!-- Generated from the TwinCAT library declarations by tools/module_catalog.py; brand availability comes from Specification/compatibility.json. Edit those sources, never this file. -->

The TwinCAT libraries Fraktal_Core 0.29.2.0 and Fraktal_Modules 0.18.8.0 ship these types. A station composes its machine from them: each type already carries the command handshake, its diagnostics and its published data, so a project adds only its sequences and wiring. Every type is available on TwinCAT 3; the other brands' columns say where the same type is in their public version.

- **Starter**: In the starter: it works in the project you copy.
- **Starter ◐**: In the starter, with the limit the note states.
- **Library**: In the public library: you add it to your project by hand.
- **Library ◐**: In the public library, with the limit the note states.
- **—**: Not in the public version.

Every type is in the public TwinCAT library. Siemens and Allen-Bradley carry the types marked here: Siemens as function blocks in the runtime library, Allen-Bradley as add-on instructions in Fraktal_AB_Runtime 0.2.10. A type marked ◐ is simpler than the TwinCAT one: the cylinder has a move time limit but no valve timing (settling, pulsing, minimum output), the Siemens clamp moves two of these cylinders, and the digital input has no debounce. The Allen-Bradley analog input is an instruction beside the library, in `Templates/AnalogInput.L5X`, and the HMI does not show its live value. For a type that is not in your brand's library, write the module by hand with the [Control Module guide](../../../../Specification/Guides/Station/CONTROL_MODULES.md).

| Type | Kind | Extends | Commands | Reason codes | Siemens TIA | Allen-Bradley |
|---|---|---|---|---|:-:|:-:|
| [`FB_AirPressureMonitorCM`](#fb_airpressuremonitorcm) | Control Module | `FB_ControlModuleBase` | — | 10601 | Library | Library |
| [`FB_AnalogInputCM`](#fb_analoginputcm) | Control Module | `FB_ControlModuleBase` | MEASURE | 10701, 10702, 10703, 10704, 10705 | Library | Library ◐ |
| [`FB_AnalogOutputCM`](#fb_analogoutputcm) | Control Module | `FB_ControlModuleBase` | SET | 10801, 10802 | — | — |
| [`FB_AxisCM`](#fb_axiscm) | Control Module | `FB_ControlModuleBase` | HOME, MOVE_TO, JOG_POS, JOG_NEG, MOVE_REL, STEP_POS, STEP_NEG | 10201, 10202, 10203, 10204, 10205, 10206, 10207, 10208, 10209 | — | — |
| [`FB_ConfigurableCylinderCM`](#fb_configurablecylindercm) | Control Module | `FB_ControlModuleBase` | TO_HOME, TO_WORK | 10111, 10112, 10113, 10115, 10116 | — | — |
| [`FB_CylinderCM`](#fb_cylindercm) | Control Module | `FB_ControlModuleBase` | EXTEND, RETRACT | 10101, 10102, 10103, 10115 | Starter ◐ | Starter ◐ |
| [`FB_DigitalInputCM`](#fb_digitalinputcm) | Control Module | `FB_ControlModuleBase` | — | — | Library ◐ | Library ◐ |
| [`FB_Iv3VisionCM`](#fb_iv3visioncm) | Control Module | `FB_TcpVisionCM` | — | — | — | — |
| [`FB_Matrix220CM`](#fb_matrix220cm) | Control Module | `FB_TcpCodeReaderCM` | — | — | — | — |
| [`FB_PowerGroupCM`](#fb_powergroupcm) | Control Module | `FB_ControlModuleBase` | POWER_ON, POWER_OFF | 10501, 10502 | — | — |
| [`FB_RobotCM`](#fb_robotcm) | Control Module | `FB_ControlModuleBase` | POWER_ON, POWER_OFF, HOME, MOVE_TO, RUN_PATH, RUN_PALLET, MOVE_TEMPLATE, MOVE_FROM_AREA, SET_TOOL, SET_FRAME, RECONNECT, REQUEST_MODE, SET_PAYLOAD, JOG_POS, JOG_NEG, BRAKE_TEST, SAFE_REFERENCE | 10302, 10303, 10304, 10305, 10307, 10311, 10313, 10314, 10315, 10316, 10317 | — | — |
| [`FB_SeparatorCM`](#fb_separatorcm) | Control Module | `FB_ControlModuleBase` | SEPARATE, OPEN_CLOSE | 10001, 10002, 10003, 10004, 10005 | — | — |
| [`FB_TwoHandStartCM`](#fb_twohandstartcm) | Control Module | `FB_ControlModuleBase` | — | — | Library | Library |
| [`FB_TcpCodeReaderCM`](#fb_tcpcodereadercm) | Control Module | `FB_AsciiDeviceCM` | — | — | — | — |
| [`FB_TcpVisionCM`](#fb_tcpvisioncm) | Control Module | `FB_AsciiDeviceCM` | — | 10403 | — | — |
| [`FB_ClampEM`](#fb_clampem) | Equipment Module | `FB_EquipmentModuleBase` | CLAMP, UNCLAMP | 11001 | Library ◐ | — |
| [`FB_CurveMonitor`](#fb_curvemonitor) | Device connectors and helper | — | — | 10901, 10902, 10903, 10904 | — | — |
| [`FB_MoveTimer`](#fb_movetimer) | Device connectors and helper | — | — | — | — | — |
| [`FB_RobotRoutePlanner`](#fb_robotrouteplanner) | Device connectors and helper | — | — | 10308, 10310 | — | — |
| [`FB_SimRobotConnector`](#fb_simrobotconnector) | Device connectors and helper | `FB_DeviceConnectorBase` | — | 10301, 10302, 10304, 10308, 10311, 10313, 10314, 10315 | — | — |
| [`FB_StaubliVal3Connector`](#fb_staublival3connector) | Device connectors and helper | `FB_DeviceConnectorBase` | — | 10302, 10304, 10311, 10314, 10315, 10402, 10405 | — | — |
| [`FB_ValveDrive`](#fb_valvedrive) | Device connectors and helper | — | — | — | — | — |
| [`FB_ConfigurableCylinderSim`](#fb_configurablecylindersim) | Simulation model | — | — | — | — | — |
| [`FB_CylinderSim`](#fb_cylindersim) | Simulation model | — | — | — | Starter | — |

## Control Modules

### FB_AirPressureMonitorCM

Library: Fraktal_Modules (`Fraktal_Modules/FB_AirPressureMonitorCM.TcPOU`); extends `FB_ControlModuleBase`.

Basic passive two-threshold pneumatic-pressure CM. Both switches active is implausible and faults with both exact tags; neither/high-only are status states.

**Configuration** (`ST_AirPressureParCfg`, the first member is its schema version):

| Member | Type | Note |
|---|---|---|
| `SchemaVersion` | `UINT` | §3.8: MUST remain first |

**Hardware signals** (`ST_AirPressureHal`):

| Signal | Type | Note |
|---|---|---|
| `LowPressure` | `BOOL` | — |
| `OperatingPressure` | `BOOL` | — |
| `Quality` | `BOOL` | — |

**Reason codes** it raises, rationalized in the [reason and alarm code catalog](../../../../Specification/REASON_CATALOG.md): 10601 `AIR_SWITCH_CONFLICT`.

### FB_AnalogInputCM

Library: Fraktal_Modules (`Fraktal_Modules/FB_AnalogInputCM.TcPOU`); extends `FB_ControlModuleBase`.

Generic analog-input CM: one type covering a plain signal, a measuring sensor (a value read once it is stable) and a scale (a tared reading) — the differences are configuration, not types (§1.1 O9). Scaling, the two-point adjustment, tare and a first-order filter are computed here, at the signal's owner (§7.2.1), so no sequence re-derives engineering units. Bad quality, a configuration the type cannot honour, or an implausible retained adjustment publishes Valid FALSE and Value 0 (§5.6) — never the last good value, which would be a measurement nobody made.

**Commands** (`E_AnalogInputCommand`):

- `MEASURE`

**Configuration** (`ST_AnalogInputParCfg`, the first member is its schema version):

| Member | Type | Note |
|---|---|---|
| `SchemaVersion` | `UINT` | — |
| `RawMin` | `LREAL` | — |
| `RawMax` | `LREAL` | — |
| `EngMin` | `LREAL` | — |
| `EngMax` | `LREAL` | — |
| `UnitCode` | `E_EngUnit` | — |
| `UnderRange` | `LREAL` | engineering units, judged after tare |
| `OverRange` | `LREAL` | — |
| `FilterTime` | `TIME` | first-order, 0 = off |
| `StableBand` | `LREAL` | engineering units, 0 = no stability wait |
| `StableTime` | `TIME` | — |
| `MeasureTimeout` | `TIME` | — |

**Hardware signals** (`ST_AnalogInputHal`):

| Signal | Type | Note |
|---|---|---|
| `Raw` | `LREAL` | — |
| `Quality` | `BOOL` | — |

**Reason codes** it raises, rationalized in the [reason and alarm code catalog](../../../../Specification/REASON_CATALOG.md): 10701 `AI_UNDER_RANGE`, 10702 `AI_OVER_RANGE`, 10703 `AI_SIGNAL_INVALID`, 10704 `AI_ADJUSTMENT_INVALID`, 10705 `AI_NOT_STABLE`.

### FB_AnalogOutputCM

Library: Fraktal_Modules (`Fraktal_Modules/FB_AnalogOutputCM.TcPOU`); extends `FB_ControlModuleBase`.

Generic analog-output CM. One command, SET, drives the channel to a target inside [ParCfg.Minimum, ParCfg.Maximum] and the value then stays applied until the next SET. Whatever state nobody stands behind drives SafeValue: before the first SET, while an interlock withholds it (§6.1 HELD during the command, no self-resume after Done — §9.3), while withdrawn by the owner's functional stop, and after an abort. Not a certified safe output; the safety system remains authoritative.

**Commands** (`E_AnalogOutputCommand`):

- `SET`

**Configuration** (`ST_AnalogOutputParCfg`, the first member is its schema version):

| Member | Type | Note |
|---|---|---|
| `SchemaVersion` | `UINT` | — |
| `RawMin` | `LREAL` | — |
| `RawMax` | `LREAL` | — |
| `EngMin` | `LREAL` | — |
| `EngMax` | `LREAL` | — |
| `UnitCode` | `E_EngUnit` | — |
| `Minimum` | `LREAL` | — |
| `Maximum` | `LREAL` | — |
| `SafeValue` | `LREAL` | — |

**Hardware signals** (`ST_AnalogOutputHal`):

| Signal | Type | Note |
|---|---|---|
| `Raw` | `LREAL` | — |

**Reason codes** it raises, rationalized in the [reason and alarm code catalog](../../../../Specification/REASON_CATALOG.md): 10801 `AO_TARGET_OOR`, 10802 `AO_CFG_INVALID`.

### FB_AxisCM

Library: Fraktal_Modules (`Fraktal_Modules/FB_AxisCM.TcPOU`); extends `FB_ControlModuleBase`.

Annex G worked example on the base class: PLCopen Motion behind the standard handshake (§10.6). The parent Unit commands MOVE_TO exactly as it commands a cylinder EXTEND — it neither knows nor cares that a servo is involved (§6.1).  The drive is reached ONLY through AXIS_REF and Tc2_MC2. That is what makes the type drive-agnostic: a Jenny Science XENAX linked as a CiA402 EtherCAT axis, a Beckhoff AX5000, or a simulated NC axis are the same code here. Any vendor-specific facility belongs in the driver layer (§10.2), never in a reusable CM.  Like FB_SeparatorCM this type declares NO interlocks of its own (§7.2.1). Safe motion lives in the certified system; this module only READS its status, and the application supplies that status — and any station policy — through DeclareCondition/SetCondition. A library cannot name "STO cleared" for a station it has never seen.

**Commands** (`E_AxisCommand`):

- `HOME`
- `MOVE_TO`
- `JOG_POS`
- `JOG_NEG`
- `MOVE_REL`
- `STEP_POS`
- `STEP_NEG`

**Configuration** (`ST_AxisParCfg`, the first member is its schema version):

| Member | Type | Note |
|---|---|---|
| `SchemaVersion` | `UINT` | v2 appended SpeedScaleMin/SpeedScaleMax |
| `SoftMin` | `LREAL` | — |
| `SoftMax` | `LREAL` | — |
| `Velocity` | `LREAL` | — |
| `Acceleration` | `LREAL` | — |
| `Deceleration` | `LREAL` | — |
| `MoveTimeout` | `TIME` | — |
| `HomeTimeout` | `TIME` | — |
| `JogVelocity` | `LREAL` | — |
| `JogAcceleration` | `LREAL` | — |
| `JogTimeout` | `TIME` | — |
| `SpeedScaleMin` | `REAL` | — |
| `SpeedScaleMax` | `REAL` | — |

**Reason codes** it raises, rationalized in the [reason and alarm code catalog](../../../../Specification/REASON_CATALOG.md): 10201 `AXIS_TARGET_OOR`, 10202 `AXIS_MOVE_TIMEOUT`, 10203 `AXIS_DRIVE_FAULT`, 10204 `AXIS_NOT_HOMED`, 10205 `AXIS_JOG_NOT_ENABLED`, 10206 `AXIS_JOG_RELEASED`, 10207 `AXIS_POSITION_UNDECLARED`, 10208 `AXIS_PARAM_OOR`, 10209 `AXIS_CFG_INVALID`.

### FB_ConfigurableCylinderCM

Library: Fraktal_Modules (`Fraktal_Modules/FB_ConfigurableCylinderCM.TcPOU`); extends `FB_ControlModuleBase`.

Production-grade basic pneumatic cylinder Control Module (Core §2.2 base) with OPTIONAL and REDUNDANT position sensors (safety cylinders). Per position: 0..N sensors; 0 = sensorless (time-based). 'Arrived' = ALL present sensors TRUE (AND, safest); a persistent split of redundant sensors faults (discrepancy monitoring). The type is ONLY its device logic; lifecycle/timing/first-out/abort are inherited.

**Commands** (`E_ConfigurableCylinderCommand`):

- `TO_HOME`
- `TO_WORK`

**Configuration** (`ST_ConfigurableCylinderParCfg`, the first member is its schema version):

| Member | Type | Note |
|---|---|---|
| `SchemaVersion` | `UINT` | v2 appended the valve timing |
| `HomeSensorCount` | `INT` | — |
| `WorkSensorCount` | `INT` | — |
| `MoveTimeout` | `TIME` | max movement time (default 5 s) |
| `SettleTime` | `TIME` | debounce before a move is declared done |
| `TravelTime` | `TIME` | sensorless travel assumption (< MoveTimeout) |
| `DiscrepancyTime` | `TIME` | how long redundant sensors may disagree before fault |
| `SingleActing` | `BOOL` | TRUE: only ToWorkOut driven; spring return home |
| `SafePosOnAbort` | `E_CylinderPosition` | — |
| `DeenergizeOnAbort` | `BOOL` | — |
| `MinOutputTime` | `TIME` | a move is commanded at least this long before Done |
| `PulsingWidth` | `TIME` | a move started from the middle pulses its coil... |
| `PulsingPeriod` | `TIME` | ...for PulsingWidth of every PulsingPeriod until the target makes |
| `ResetOnEndPos` | `BOOL` | withdraw the coil at Done (refused with SingleActing) |
| `ResetOnTimeout` | `BOOL` | withdraw the coil when the move times out |

**Hardware signals** (`ST_ConfigurableCylinderHal`):

| Signal | Type | Note |
|---|---|---|
| `ToWorkOut` | `BOOL` | solenoid: drive to work (extend) |
| `ToHomeOut` | `BOOL` | solenoid: drive to home (retract); single-acting leaves FALSE |
| `HomeFb` | `ARRAY[1..PL_Fraktal.MAX_POS_SENSORS] OF BOOL` | redundant home sensors |
| `WorkFb` | `ARRAY[1..PL_Fraktal.MAX_POS_SENSORS] OF BOOL` | redundant work sensors |

**Reason codes** it raises, rationalized in the [reason and alarm code catalog](../../../../Specification/REASON_CATALOG.md): 10111 `CYL_HOME_NOT_REACHED`, 10112 `CYL_WORK_NOT_REACHED`, 10113 `CYL_POS_IMPLAUSIBLE`, 10115 `CYL_CFG_INVALID`, 10116 `CYL_DISCREPANCY`.

### FB_CylinderCM

Library: Fraktal_Modules (`Fraktal_Modules/FB_CylinderCM.TcPOU`); extends `FB_ControlModuleBase`.

Annex A/B pattern on the base class: the type is ONLY its device logic. Valve timing (ParCfg v2) is configuration, never a weaker stop: OnAbort always de-energizes, a lost interlock always HOLDS with both coils off, and a coil the owner withdrew stays off until RestoreOutputs or the next move — whatever the pulsing, minimum-output or end-of-move settings say.

**Commands** (`E_CylinderCommand`):

- `EXTEND`
- `RETRACT`

**Configuration** (`ST_CylinderParCfg`, the first member is its schema version):

| Member | Type | Note |
|---|---|---|
| `SchemaVersion` | `UINT` | — |
| `MoveTimeout` | `TIME` | — |
| `SettleTime` | `TIME` | end sensor confirmed continuously before Done |
| `MinOutputTime` | `TIME` | a move is commanded at least this long before Done |
| `PulsingWidth` | `TIME` | a move started from no end position pulses its coil... |
| `PulsingPeriod` | `TIME` | ...for PulsingWidth of every PulsingPeriod, until the target makes |
| `ResetOnEndPos` | `BOOL` | withdraw the coil at Done (impulse/bistable valves); FALSE holds it |
| `ResetOnTimeout` | `BOOL` | withdraw the coil when the move times out |

**Hardware signals** (`ST_CylinderHal`):

| Signal | Type | Note |
|---|---|---|
| `ExtendOut` | `BOOL` | — |
| `RetractOut` | `BOOL` | — |
| `ExtendedFb` | `BOOL` | — |
| `RetractedFb` | `BOOL` | — |

**Reason codes** it raises, rationalized in the [reason and alarm code catalog](../../../../Specification/REASON_CATALOG.md): 10101 `CYL_NOT_EXTENDED`, 10102 `CYL_NOT_RETRACTED`, 10103 `CYL_BOTH_SENSORS`, 10115 `CYL_CFG_INVALID`.

### FB_DigitalInputCM

Library: Fraktal_Modules (`Fraktal_Modules/FB_DigitalInputCM.TcPOU`); extends `FB_ControlModuleBase`.

Basic passive digital-input CM. Owning logic consumes semantic Value; the project catalog injects the physical identity separately from the HAL. A bouncing contact is settled here, at the signal's owner (§7.2.1), through ParCfg.DebounceTime — never by a sequence that happens to read it. Bad quality or a configuration the type cannot honour publishes Value FALSE, Quality FALSE (§5.6): an input that is silently slow or stale is worse than one that is off.

**Configuration** (`ST_DigitalInputParCfg`, the first member is its schema version):

| Member | Type | Note |
|---|---|---|
| `SchemaVersion` | `UINT` | — |
| `DebounceTime` | `TIME` | — |

**Hardware signals** (`ST_DigitalInputHal`):

| Signal | Type | Note |
|---|---|---|
| `Value` | `BOOL` | — |
| `Quality` | `BOOL` | — |

### FB_Iv3VisionCM

Library: Fraktal_Modules (`Fraktal_Modules/FB_Iv3VisionCM.TcPOU`); extends `FB_TcpVisionCM`.

MODEL PRESET (Core §3.15.1a): Keyence IV3 = the generic FB_TcpVisionCM with preconfigured protocol strings. Everything below is configuration, not code — a deployment could equally instantiate FB_TcpVisionCM and set these via §3.8. Extend further ONLY for genuinely IV3-specific features (override _M_OnResponse for special result formats, add commands to the §7.6.1 catalog, etc.). Strings are TYPICAL of the IV3 non-procedural protocol — VERIFY vs the IV3 communication manual for the deployed model/firmware.

### FB_Matrix220CM

Library: Fraktal_Modules (`Fraktal_Modules/FB_Matrix220CM.TcPOU`); extends `FB_TcpCodeReaderCM`.

MODEL PRESET (Core §3.15.1a): Datalogic Matrix 220 = the generic FB_TcpCodeReaderCM with preconfigured host-mode strings. Configuration, not code. Extend ONLY for Matrix-specific features. VERIFY strings vs the Matrix host-mode manual for the deployed configuration.

### FB_PowerGroupCM

Library: Fraktal_Modules (`Fraktal_Modules/FB_PowerGroupCM.TcPOU`); extends `FB_ControlModuleBase`.

§9.8 basic power-group CM. It requests functional enable; certified safety logic and field-output watchdogs remain authoritative. Recovery never self-energizes.

**Commands** (`E_PowerGroupCommand`):

- `POWER_ON`
- `POWER_OFF`

**Configuration** (`ST_PowerGroupParCfg`, the first member is its schema version):

| Member | Type | Note |
|---|---|---|
| `SchemaVersion` | `UINT` | — |
| `Kind` | `E_PowerGroupKind` | — |
| `RequiredForControl` | `BOOL` | — |
| `FieldbusLossReaction` | `E_FieldbusLossReaction` | — |
| `FeedbackTimeout` | `TIME` | — |

**Hardware signals** (`ST_PowerGroupHal`):

| Signal | Type | Note |
|---|---|---|
| `EnableRequestOut` | `BOOL` | untrusted functional request; safety system remains authoritative |
| `PowerFeedback` | `BOOL` | — |
| `SafetyPermit` | `BOOL` | read-only alias from certified safety application |
| `FieldbusHealthy` | `BOOL` | — |

**Reason codes** it raises, rationalized in the [reason and alarm code catalog](../../../../Specification/REASON_CATALOG.md): 10501 `POWER_ENABLE_WITHHELD`, 10502 `POWER_FEEDBACK_TIMEOUT`.

### FB_RobotCM

Library: Fraktal_Modules (`Fraktal_Modules/FB_RobotCM.TcPOU`); extends `FB_ControlModuleBase`.

Annex I I.4 — the robot Control Module. An ordinary CM: it EXTENDS FB_ControlModuleBase and adds only its device logic; the handshake, first-out stamping, rollup and publication are base-owned and proven in FB_Base_Tests.  Its additions over a plain CM are the annex's three device facts plus the HELD translation: every command first requires Linked (Annex D), and a refusal is ADOPTED verbatim from the connector's LastResult rather than re-classified (§8.2); validate-then-command (§5.6): the speed band, the controller's reported mode and the reference state are checked BEFORE anything reaches the floor, in that order — a bad parameter is malformed regardless of the mode, and a mode problem is more specific than a reference problem; a protective stop aborts with its OWN reason so the alarm record never misreports a process event as a safety event (I.4a(c)); a lost permissive HOLDS on-path (I.4b): the connector is Interrupted at hold onset and Resumed on release, and a release that cannot resume — the arm was jogged while held — faults ROBOT_RESUME_INVALID instead of driving back through untaught space. HELD, not fault, for the permissive itself: that is this repo's settled doctrine (a lost permissive is restorable operator/process state, Core §6.1).  And the rest of I.4a/I.4 the shipped type now carries: the REQUEST half of the operating mode: the configured most restrictive mode is requested at link-up and on loss of the report, REQUEST_MODE asks for another and completes only when the controller REPORTS it, and the request is published beside the report so an ungranted one stays visible; the S9 safety alias (SetSafetyPermit), read-only: losing it drops arm power and stops a running command with ROBOT_SAFETY_DROPPED; regaining it re-enables nothing (§9.3/§9.4). Kept apart from Intlk on purpose: a lost APPLICATION permissive holds on-path, a lost SAFETY alias does not; a held jog (JOG_POS/JOG_NEG), only in a manual mode reported by the controller, only with the enabling device held, never while a command runs; the active load case (SET_PAYLOAD), the arm-power fact and path progress (PathIndex: an aborted path is continued by a DELIBERATE RUN_PATH from the next point, never automatically); a declared user-signal channel — data for the robot program, never a command (M_DeclareUserSignal / M_WriteUserSignal, published read-only); the controller's capabilities, published read-only: a command it does not offer is refused before anything is sent, jog axes and user signals are bounded by what it carries; the controller's own routines: its demands for a brake test and a safe reference run published as state flags, BRAKE_TEST / SAFE_REFERENCE to run them, passed only when the controller withdraws the demand; no move to a point that was never taught: a point-addressed command without a point is refused here, an untaught one by the controller, both with ROBOT_POINT_UNKNOWN — never a drive to a default pose; declared one-press manual moves to taught points (M_DeclareManualMove), in the static catalog, through every gate a program command meets.

**Commands** (`E_RobotCommand`):

- `POWER_ON`
- `POWER_OFF`
- `HOME`
- `MOVE_TO`: one taught point, by ID
- `RUN_PATH`: a stored list, by ID and optional sub-range
- `RUN_PALLET`: one nest of a generated pallet grid
- `MOVE_TEMPLATE`: route generated by the help/nest graph (I.9)
- `MOVE_FROM_AREA`: start resolved live from the current area (I.11)
- `SET_TOOL`
- `SET_FRAME`
- `RECONNECT`: §3.15.4 deliberate reconnect; never resumes a command
- `REQUEST_MODE`: ask the controller for ParCmd.Mode; Done when it REPORTS it (I.4a(a))
- `SET_PAYLOAD`: select the active load case by ID (ParCmd.TargetId), as SET_TOOL (I.3)
- `JOG_POS`: HELD manual command only (RequestHeldCommand), never Execute (§7.6.1)
- `JOG_NEG`
- `BRAKE_TEST`: run the controller's own brake test; passed when it withdraws its demand
- `SAFE_REFERENCE`: run the controller's own safe reference run; likewise

**Configuration** (`ST_RobotParCfg`, the first member is its schema version):

| Member | Type | Note |
|---|---|---|
| `SchemaVersion` | `UINT` | v2 appended DefaultMode, ModeTimeout, JogTimeout |
| `MoveTimeout` | `TIME` | per-command guard; the Unit step's ExpectedTime (§6.5) remains the outer one |
| `HomeTimeout` | `TIME` | — |
| `SpeedScaleMin` | `REAL` | band a recipe SpeedScale is validated against (I.4a(b)) |
| `SpeedScaleMax` | `REAL` | — |
| `SpeedCeiling` | `ARRAY[0..3] OF REAL` | — |
| `DefaultMode` | `E_RobotOpMode` | — |
| `ModeTimeout` | `TIME` | REQUEST_MODE faults when the controller has not granted it by then |
| `JogTimeout` | `TIME` | a held jog stops when the request stops arriving this long (O10) |

**Reason codes** it raises, rationalized in the [reason and alarm code catalog](../../../../Specification/REASON_CATALOG.md): 10302 `ROBOT_POINT_UNKNOWN`, 10303 `ROBOT_MOVE_TIMEOUT`, 10304 `ROBOT_CONTROLLER_FAULT`, 10305 `ROBOT_NOT_REFERENCED`, 10307 `ROBOT_SAFETY_DROPPED`, 10311 `ROBOT_MODE_NOT_PERMITTED`, 10313 `ROBOT_PROTECTIVE_STOP`, 10314 `ROBOT_PARAM_OOR`, 10315 `ROBOT_RESUME_INVALID`, 10316 `ROBOT_CFG_INVALID`, 10317 `ROBOT_ROUTINE_FAILED`.

### FB_SeparatorCM

Library: Fraktal_Modules (`Fraktal_Modules/FB_SeparatorCM.TcPOU`); extends `FB_ControlModuleBase`.

Annex A worked example on the base class: the type is ONLY its device logic.  It defines NO interlocks of its own, deliberately. Core §7.2.1 confines a reusable library to "device-intrinsic conditions or explicitly injected generic policy", and none of Annex A's four published conditions qualify: area-safe is a §9.2 safety alias, air pressure is a utility, jam is a flag that is not even on this device's HAL, and downstream-ready is line policy. All four belong to the owning Unit's Release/Permissives object (§7.2.1, §4.2).  So the application declares and drives them through DeclareCondition/ SetCondition. They land in this module's own FB_PermIntlk, which keeps the provenance §7.2.1 requires — first-out, release report and HMI drill-down all read the same ST_IntlkCond records — without the library naming policy it cannot see. A per-condition setter was rejected: FB_CylinderCM.SetAreaSafe is exactly that shape and no application has ever called it.

**Commands** (`E_SeparatorCommand`):

- `SEPARATE`: release exactly one carrier
- `OPEN_CLOSE`: hold the stopper open or closed per ParCmd.OpenStopper

**Configuration** (`ST_SeparatorParCfg`, the first member is its schema version):

| Member | Type | Note |
|---|---|---|
| `SchemaVersion` | `UINT` | — |
| `Mode` | `E_SeparatorMode` | — |
| `CheckAfter` | `BOOL` | require the carrier-after arrival/clear checks |
| `UsesOpenFb` | `BOOL` | require the open feedback on OPEN_CLOSE |
| `MaxOpenTime` | `TIME` | CarrierAt must clear within this after opening |
| `SOnMaxTime` | `TIME` | CarrierAfter must arrive/clear within this |
| `CloseDelay` | `TIME` | — |
| `Timeout` | `TIME` | overall command timeout |

**Hardware signals** (`ST_SeparatorHal`):

| Signal | Type | Note |
|---|---|---|
| `CarrierAt` | `BOOL` | input  — carrier present at the separator |
| `CarrierAfter` | `BOOL` | input  — carrier present just past the separator |
| `OpenedFb` | `BOOL` | input  — separator-opened feedback (optional) |
| `ValveOpen` | `BOOL` | output — drives the open solenoid |

**Reason codes** it raises, rationalized in the [reason and alarm code catalog](../../../../Specification/REASON_CATALOG.md): 10001 `SEP_NO_CARRIER_AT`, 10002 `SEP_CARRIER_NOT_CLEARED`, 10003 `SEP_CARRIER_NOT_ARRIVED`, 10004 `SEP_NOT_OPENED_FB`, 10005 `SEP_SON_NOT_CLEARED`.

### FB_TwoHandStartCM

Library: Fraktal_Modules (`Fraktal_Modules/FB_TwoHandStartCM.TcPOU`); extends `FB_ControlModuleBase`.

Functional cycle-start edge from a certified two-hand-control result. This CM does not implement simultaneity, anti-tie-down, PL or safe outputs.

**Configuration** (`ST_TwoHandParCfg`, the first member is its schema version):

| Member | Type | Note |
|---|---|---|
| `SchemaVersion` | `UINT` | — |
| `RequireReleaseBetweenCycles` | `BOOL` | — |

**Hardware signals** (`ST_TwoHandHal`):

| Signal | Type | Note |
|---|---|---|
| `LeftPressed` | `BOOL` | — |
| `RightPressed` | `BOOL` | — |
| `SafeActive` | `BOOL` | — |
| `FieldbusHealthy` | `BOOL` | — |

### FB_TcpCodeReaderCM

Library: Fraktal_Core (`Fraktal_Core/DeviceCMs/FB_TcpCodeReaderCM.TcPOU`); extends `FB_AsciiDeviceCM`.

Core §3.15.1a — CATEGORY CM: triggered TCP/ASCII code reader (barcode/DMC), vendor-neutral. Configure for most readers; extend only for special features. Optional match-code verification: ParCmd.MatchCode <> ''. Publishes: ParCfg, ParCmd, OutCmd, OutImm. Feeds Annex E.

**Configuration** (`ST_TcpCodeReaderParCfg`, the first member is its schema version):

| Member | Type | Note |
|---|---|---|
| `SchemaVersion` | `UINT` | — |
| `Host` | `STRING(80)` | — |
| `Port` | `UINT` | — |
| `Terminator` | `STRING(2)` | — |
| `RespTimeout` | `TIME` | — |
| `TriggerCmd` | `STRING(40)` | — |
| `NoReadText` | `STRING(40)` | — |

### FB_TcpVisionCM

Library: Fraktal_Core (`Fraktal_Core/DeviceCMs/FB_TcpVisionCM.TcPOU`); extends `FB_AsciiDeviceCM`.

Core §3.15.1a — CATEGORY CM: triggered TCP/ASCII vision system, vendor-neutral. Configure for most devices (protocol strings below, §3.8-able, VERIFY vs the vendor manual); extend only for genuinely special features. Function over vendor: the forest shows 'vision inspection', never a brand. Publishes: ParCfg, ParCmd, OutCmd, OutImm.

**Configuration** (`ST_TcpVisionParCfg`, the first member is its schema version):

| Member | Type | Note |
|---|---|---|
| `SchemaVersion` | `UINT` | — |
| `Host` | `STRING(80)` | — |
| `Port` | `UINT` | — |
| `Terminator` | `STRING(2)` | — |
| `RespTimeout` | `TIME` | — |
| `TriggerCmd` | `STRING(40)` | — |
| `OkPrefix` | `STRING(20)` | — |
| `NgPrefix` | `STRING(20)` | — |
| `ResultSep` | `STRING(2)` | — |

**Reason codes** it raises, rationalized in the [reason and alarm code catalog](../../../../Specification/REASON_CATALOG.md): 10403 `DEV_PROTOCOL`.

## Equipment Modules

### FB_ClampEM

Library: Fraktal_Modules (`Fraktal_Modules/FB_ClampEM.TcPOU`); extends `FB_EquipmentModuleBase`.

Annex B on the EM base: orchestration only, no device logic (§3.5); rollup §8.2.

**Commands** (`E_ClampCommand`):

- `CLAMP`
- `UNCLAMP`

**Configuration** (`ST_ClampParCfg`, the first member is its schema version):

| Member | Type | Note |
|---|---|---|
| `SchemaVersion` | `UINT` | — |
| `SettleTime` | `TIME` | — |

**Reason codes** it raises, rationalized in the [reason and alarm code catalog](../../../../Specification/REASON_CATALOG.md): 11001 `CLAMP_NOT_CONFIRMED`.

## Device connectors and helpers

### FB_CurveMonitor

Library: Fraktal_Modules (`Fraktal_Modules/FB_CurveMonitor.TcPOU`).

The verdict on ONE measured curve — force over stroke, pressure over time — judged against windows the curve must pass through and envelopes it must stay on one side of. Owner-private, like FB_ValveDrive: no module identity, no published state, no I/O, and it raises nothing. The owner validates the spec in PrepareRecipe (M_Validate; refuse with CURVE_SPEC_INVALID), calls M_Begin when the curve starts, M_Sample once per measured point and M_Finish when it ends, then decides what a NOK means: a fault (_M_FaultN(Result.Reason, Result.DescriptionKey)) or a part verdict.  Every rule is decided as the samples arrive, O(windows + envelopes) per sample, so the verdict needs no sample buffer. A window is judged on its samples: a curve sampled too sparsely to land one inside it misses it. The first PL_Curve.MAX_SAMPLES samples are kept only so M_Record can publish what was measured.

**Reason codes** it raises, rationalized in the [reason and alarm code catalog](../../../../Specification/REASON_CATALOG.md): 10901 `CURVE_WINDOW_VIOLATED`, 10902 `CURVE_ENVELOPE_VIOLATED`, 10903 `CURVE_INCOMPLETE`, 10904 `CURVE_SPEC_INVALID`.

### FB_MoveTimer

Library: Fraktal_Modules (`Fraktal_Modules/FB_MoveTimer.TcPOU`).

The active time of ONE command, against its limit (Core §6.1): a hold pauses the count and keeps what ran before it, so a blocked move that is held again and again still times out. Owner-private, like FB_ValveDrive: no module identity, no published state. The owner calls M_Reset once per command, M_Run every active scan and M_Pause every held one; M_Start replaces M_Run on a scan that switches the output on.

### FB_RobotRoutePlanner

Library: Fraktal_Modules (`Fraktal_Modules/FB_RobotRoutePlanner.TcPOU`).

Annex I I.9-I.10.2 / Core §10.7 — the generic route planner.  The station supplies a route graph and taught geometry as CONFIGURATION and writes no traversal code. This type resolves, for any pair of positions:  from -> departHelp -> (help-graph search) -> approachHelp -> to  and emits the resulting bounded point list. It is pure logic: no I/O, no connector, no motion. That is deliberate — it makes the part of the robot layer that is genuinely Fraktal's own testable against a fixture with no arm (§5.7, Annex H), which is why it is built first.  Positions are indices, not enum values: the application's HELPn / nest enums map onto 1..MAX_HELPS and 1..MAX_NESTS. 0 means "not this kind of position", so exactly one of Nest/Help is non-zero at each end of a move.

**Reason codes** it raises, rationalized in the [reason and alarm code catalog](../../../../Specification/REASON_CATALOG.md): 10308 `ROBOT_NO_ROUTE`, 10310 `ROBOT_NO_HELP_FOR_NEST`.

### FB_SimRobotConnector

Library: Fraktal_Modules (`Fraktal_Modules/FB_SimRobotConnector.TcPOU`); extends `FB_DeviceConnectorBase`; implements `I_RobotConnector`, `I_RobotRoutines`, `I_SimulatedRobotConnector`.

Annex I I.5c — the SIMULATION connector. O6 requires every module to run unchanged against simulated or real I/O; for a robot the seam is the connector, not the HAL, so without this type a robot CM cannot be virtually commissioned at all and a station containing one cannot be dry-run before the arm arrives.  It is deliberately NOT a kinematic simulator and does not pretend to be one. What it is faithful about is the CONTRACT: the handshake and its timing, the facts it publishes about itself, and its refusals. The pose it reports is a plausible synthetic interpolation so displays and area checks have something real to move on — never a claim about where an actual arm would be.  Selected as configuration (§2.6): the CM holds I_RobotConnector, so swapping this for FB_StaubliVal3Connector changes a declaration and nothing else. That is the whole point — simulation is paid once in the connector family, never per station (§1.1 O1).

**Reason codes** it raises, rationalized in the [reason and alarm code catalog](../../../../Specification/REASON_CATALOG.md): 10301 `ROBOT_POINT_UNREACHABLE`, 10302 `ROBOT_POINT_UNKNOWN`, 10304 `ROBOT_CONTROLLER_FAULT`, 10308 `ROBOT_NO_ROUTE`, 10311 `ROBOT_MODE_NOT_PERMITTED`, 10313 `ROBOT_PROTECTIVE_STOP`, 10314 `ROBOT_PARAM_OOR`, 10315 `ROBOT_RESUME_INVALID`.

### FB_StaubliVal3Connector

Library: Fraktal_Modules (`Fraktal_Modules/FB_StaubliVal3Connector.TcPOU`); extends `FB_DeviceConnectorBase`; implements `I_RobotConnector`, `I_RobotRoutines`.

Annex I I.3/I.5 — Staubli VAL3 connector: one conformant implementation of I_RobotConnector, speaking a line protocol to a `fraktal_server` VAL3 application on the robot controller.  WHY TCP AND NOT uniVAL/EtherCAT. Both are conformant behind this interface and the parent Unit is unchanged either way (I.5), but only this one can be developed and regression-tested with NO ARM: the Staubli Robotics Suite Emulator answers the same TCP sockets as a real CS9 controller, whereas a virtual controller cannot present an EtherCAT slave. uniVAL plc over EtherCAT (Beckhoff TF5130) remains the production binding where cycle determinism matters; this one is what makes O6 — commissioning before hardware — true for a robot cell, and what §5.7 tests run against.  A CONNECTOR, like FB_SimRobotConnector (Core §3.15.1): it is serviced by the robot CM it is composed in (§3.15.3), so swapping the two changes a declaration and not the module tree (I.5). Everything connector-shaped is INHERITED from FB_DeviceConnectorBase — session, heartbeat, loss confirmation after LinkTimeout, bounded reconnect with no self-resume (§3.15.2) — and the ASCII framing and one-outstanding-request rule are FB_AsciiLink's, shared with the device CMs (§1.1 O9). This type adds only the robot protocol.  PROTOCOL (ASCII, one line per message, terminator from ParCfg): request   <CMD>[,<arg>]... response  <CMD>,OK[,<payload>]...   accepted / completed <CMD>,ERR,<code>,<text>   refused or faulted by the controller status    STA[,<out1>,...,<outN>]   the poll carries the to-robot user signals STA,OK,<busy>,<ref>,<mode>,<area>,<prot>,<resumable>,<x>,<y>,<z>, <rx>,<ry>,<rz>,<power>,<pathIdx>,<due>,<in1>,...,<inN> <power>, <pathIdx>, <due> and the user values are appended fields: a server that predates them omits them, which reads as drives not reported powered, no path progress (-1), nothing due and inputs 0. <due> is a bit set: 1 = brake test due, 2 = safe reference run due. Riding the status poll costs the user channel no request slot of its own, so it can never refuse a motion command for being busy. offer     CAP -> CAP,OK,<commands>,<jogAxes>,<userSignals>, asked once per session; <commands> bit n = E_RobotCommand n. A server that answers ERR, or nothing, leaves the set unreported, which filters nothing. routines  BRK (brake test), SRF (safe reference run); completion and verdict through the poll (<busy>, <due>). refusal codes this connector classifies: UNKNOWN_ID (point, list or pallet not taught) -> ROBOT_POINT_UNKNOWN; any other -> ROBOT_CONTROLLER_FAULT. The controller's own text travels verbatim either way (§8.2). Commands are ID-ADDRESSED (I.1): a point, list, pallet, tool, frame or load is named by its identifier and never by a coordinate. The single exception the standard permits — a bounded offset correction for a runtime-located target (I.8a) — is not implemented here yet and is not smuggled in.  ONE ON THE WIRE, TWO WAITING. The link allows one outstanding request, but the CM sends the speed and then the move in the same scan, and the heartbeat's STA (or the once-per-session CAP) can hold the slot at that very scan. Requests arriving while the slot is taken wait in a two-deep queue, oldest first, and go out as the replies land; only a third is refused. (One waiting place was not enough: with the poll on the wire the speed took it and the move was refused.) Abort empties the queue first, so a stop never sits behind the move it stops.  STATUS IS THE HEARTBEAT: every ParCfg.StatusPeriod the connector issues STA, so MotionBusy/Referenced/ActualMode/CurrentArea/ProtectiveStop/Resumable/pose stay current without the robot originating traffic, and a controller that stops answering is declared lost after LinkTimeout rather than trusted forever.

**Configuration** (`ST_StaubliConnParCfg`, the first member is its schema version):

| Member | Type | Note |
|---|---|---|
| `SchemaVersion` | `UINT` | — |
| `Host` | `STRING(80)` | — |
| `Port` | `UINT` | VAL3 fraktal_server command socket |
| `Terminator` | `STRING(2)` | ASCII 13, as the Staubli sioLink default |
| `RespTimeout` | `TIME` | per-request; motion completion is polled, not awaited |
| `StatusPeriod` | `TIME` | idle status poll interval |

**Reason codes** it raises, rationalized in the [reason and alarm code catalog](../../../../Specification/REASON_CATALOG.md): 10302 `ROBOT_POINT_UNKNOWN`, 10304 `ROBOT_CONTROLLER_FAULT`, 10311 `ROBOT_MODE_NOT_PERMITTED`, 10314 `ROBOT_PARAM_OOR`, 10315 `ROBOT_RESUME_INVALID`, 10402 `DEV_RESP_TIMEOUT`, 10405 `DEV_CFG_INVALID`.

### FB_ValveDrive

Library: Fraktal_Modules (`Fraktal_Modules/FB_ValveDrive.TcPOU`).

The coil level of ONE commanded valve move, written once so every cylinder type drives its coils the same way. Owner-private: no module identity, no published state, no I/O — the owner writes the level it returns, and keeps every decision that is not timing (which coil, interlocks, HELD, abort, end-of-move reset).  A move that pulses switches its coil on for PulsingWidth at the start of every PulsingPeriod until the owner reports its target confirmed; any other move holds the coil on. MinTimeElapsed reports that the move has been commanded for at least MinOutputTime, for valves that cannot switch faster than that.

## Simulation models

### FB_ConfigurableCylinderSim

Library: Fraktal_Modules (`Fraktal_Modules/FB_ConfigurableCylinderSim.TcPOU`).

§5.7 sim plant for FB_ConfigurableCylinderCM with redundant sensors: after a travel time it sets all HomeFb[1..HomeN] / WorkFb[1..WorkN] together. StuckWork[i]/StuckHome[i] pin a sensor OFF so a test can inject a discrepancy.

**Hardware signals** (`ST_ConfigurableCylinderHal`):

| Signal | Type | Note |
|---|---|---|
| `ToWorkOut` | `BOOL` | solenoid: drive to work (extend) |
| `ToHomeOut` | `BOOL` | solenoid: drive to home (retract); single-acting leaves FALSE |
| `HomeFb` | `ARRAY[1..PL_Fraktal.MAX_POS_SENSORS] OF BOOL` | redundant home sensors |
| `WorkFb` | `ARRAY[1..PL_Fraktal.MAX_POS_SENSORS] OF BOOL` | redundant work sensors |

### FB_CylinderSim

Library: Fraktal_Modules (`Fraktal_Modules/FB_CylinderSim.TcPOU`).

§5.7 per-type sim plant model: drives the HAL feedback with a travel time — shared by TcUnit suites and virtual commissioning (§2.6).

**Hardware signals** (`ST_CylinderHal`):

| Signal | Type | Note |
|---|---|---|
| `ExtendOut` | `BOOL` | — |
| `RetractOut` | `BOOL` | — |
| `ExtendedFb` | `BOOL` | — |
| `RetractedFb` | `BOOL` | — |

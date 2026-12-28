# Reason and alarm codes

<!-- Generated from the PLC reason declarations and Specification/reason_rationalization.json by FraktalCore/HMI/tool/generate_reason_catalog.dart. Edit those sources, never this file. -->

Every diagnostic a Fraktal module raises carries one of these codes (Core §8.8). Its rationalization (Core §8.9) is the same on the PLC, in the HMI and in this table: the priority that orders the operator's response, the category, whether the alarm may be shelved, what to do, and what happens if nobody acts. The reset class (automatic or manual) is chosen where an event is raised (Core §8.3), so it is not a property of the code. A type declares its own band of codes (10000 and up) in its library.

| Priority | Response |
|---|---|
| Low | Respond during the current operating period. |
| Medium | Respond promptly before production can continue or degradation escalates. |
| High | Respond immediately to contain a material equipment or product consequence. |

Shelving: Shelving suppresses annunciation only, never control, and expires automatically.

99 codes.

## Framework reasons (Fraktal_Core, `E_Reason`)

### System: controller & clock health (10–22)

| Code | Reason | Priority | Category | Shelvable | Operator action | If nobody acts |
|---:|---|---|---|---|---|---|
| 10 | `TASK_OVERRUN`<br>Task overrun. | Medium | System | No | Reduce task load and inspect the longest-running PLC work before restarting. | Deterministic control timing may be lost. |
| 11 | `TASK_JITTER_HIGH`<br>Task jitter high. | Low | System | Yes | Inspect task load, priorities, and external timing disturbance. | Timing-dependent behavior and measurements may become less reliable. |
| 12 | `CPU_LOAD_HIGH`<br>CPU load high. | Low | System | Yes | Identify sustained CPU consumers and restore controller capacity. | Task deadlines may be missed if load increases. |
| 13 | `MEMORY_LOW`<br>Memory low. | Medium | System | No | Stop nonessential consumers and investigate controller memory growth. | The runtime may become unstable or reject new work. |
| 14 | `IPC_TEMP_HIGH`<br>IPC temp high. | Medium | System | No | Check cabinet cooling, filters, fans, and ambient temperature. | The controller may throttle or stop to protect hardware. |
| 15 | `FIELDBUS_MASTER_FAULT`<br>Fieldbus master fault. | High | System | No | Inspect the fieldbus master state, cabling, power, and first failed node. | Field devices are unavailable or no longer trustworthy. |
| 16 | `DC_SYNC_LOST`<br>DC sync lost. | Low | System | Yes | Inspect distributed-clock reference, cabling, and slave synchronization state. | Synchronized motion and timestamps may drift. |
| 17 | `TIME_SYNC_LOST`<br>Time sync lost. | Low | System | Yes | Restore the configured plant time source and verify offset convergence. | Wall-clock event ordering cannot be trusted across systems. |
| 18 | `UTILITY_DEVIATION`<br>Utility deviation. | Medium | System | No | Restore the named utility to its qualified operating range. | Equipment operation may be inhibited or process quality degraded. |
| 19 | `IPC_FAN_FAULT`<br>IPC fan fault. | Low | System | Yes | Inspect and replace the indicated IPC or cabinet fan. | Controller temperature may rise and shorten equipment life. |
| 20 | `STORAGE_HEALTH_LOW`<br>Storage health low. | Medium | System | No | Back up required data and replace the degrading storage device. | Logs, recipes, or runtime data may be lost. |
| 21 | `CONTROLLER_METRICS_UNAVAILABLE`<br>Controller metrics unavailable. | Low | System | Yes | Verify the target health probe and required platform services are configured. | Controller health cannot be supervised. |
| 22 | `CONTROLLER_MAINTENANCE_DEMANDED`<br>Controller maintenance demanded. | Low | System | No | Check the controller's diagnostics for the cause; if an engineering-tool force job is active, end it before production unless its owner has released it. | Forced inputs or outputs no longer follow the program, or a component needs maintenance soon. |

### Framework: common flow reasons (2001–2008)

| Code | Reason | Priority | Category | Shelvable | Operator action | If nobody acts |
|---:|---|---|---|---|---|---|
| 2001 | `TIMEOUT`<br>Timeout. | Medium | Process | No | Inspect the named awaited condition and its owning module before resetting. | The command or sequence cannot complete in its allowed time. |
| 2002 | `PERMISSIVE_NOT_MET`<br>Permissive not met. | Low | Process | No | Restore every failed permissive shown in the release report. | The requested action remains inhibited. |
| 2003 | `INTERLOCK_DROPPED`<br>Interlock dropped. | Medium | Process | No | Restore the first-out interlock and inspect why it changed during operation. | Outputs are withdrawn and the active operation cannot continue. |
| 2004 | `RECIPE_INVALID`<br>Recipe invalid. | Medium | Process | No | Select or repair a recipe whose schema and values validate for the complete subtree. | Changeover is rejected without applying partial configuration. |
| 2005 | `STEP_STALLED`<br>Step stalled. | Low | Process | Yes | Follow the current-step pending condition to the named source module. | The sequence is waiting longer than expected. |
| 2006 | `RETRY_EXHAUSTED`<br>Retry exhausted. | Medium | Process | No | Correct the repeated underlying failure before resetting the retry state. | Automatic recovery has stopped and production cannot continue. |
| 2007 | `CYCLE_TIME_DEGRADED`<br>Cycle time degraded. | Low | Process | Yes | Inspect the named step or command trend and plan corrective maintenance. | Throughput is degrading even though production may continue. |
| 2008 | `UNSUPPORTED_COMMAND`<br>Unsupported command. | Low | Process | No | Correct the caller or command catalog to use a supported command value. | The requested command is rejected. |

### Framework: external device / link supervision (2010–2012)

| Code | Reason | Priority | Category | Shelvable | Operator action | If nobody acts |
|---:|---|---|---|---|---|---|
| 2010 | `LINK_TIMEOUT`<br>Link timeout. | Medium | System | No | Inspect the named connection, peer availability, and network path. | The external device or service is no longer communicating. |
| 2011 | `DEVICE_NOT_READY`<br>Device not ready. | Low | Process | Yes | Restore the external device to its documented ready state. | The requested device operation remains unavailable. |
| 2012 | `DEVICE_PROTOCOL_ERROR`<br>Device protocol error. | Medium | System | No | Verify the device profile, configured protocol, and received response. | Device data cannot be interpreted reliably. |

### Framework: traceability / part context (2020–2028)

| Code | Reason | Priority | Category | Shelvable | Operator action | If nobody acts |
|---:|---|---|---|---|---|---|
| 2020 | `CARRIER_READ_FAILED`<br>Carrier read failed. | Medium | System | No | Inspect the carrier reader, identity medium, and provider connection. | Part identity and genealogy cannot be established. |
| 2021 | `CARRIER_WRITE_FAILED`<br>Carrier write failed. | Medium | System | No | Restore the carrier provider and write the result before releasing the part. | The production result may not follow the physical part. |
| 2022 | `PART_ID_MISMATCH`<br>Part id mismatch. | High | Process | No | Contain the part and reconcile its physical identity with the active record. | Genealogy or processing could be assigned to the wrong part. |
| 2023 | `RESULT_RECORD_REJECTED`<br>Result record rejected. | Medium | Process | No | Correct the result schema or capacity before reprocessing or releasing the part. | Required quality evidence was not recorded. |
| 2024 | `EVENT_PART_RECEIVED`<br>Part received. | Low | Process | No | — | Part identity was confirmed at station entry. |
| 2025 | `EVENT_PART_PROCESSING_STARTED`<br>Part processing started. | Low | Process | No | — | Value-adding processing started for the part. |
| 2026 | `EVENT_PART_PROCESSED`<br>Part processed. | Low | Process | No | — | The part result was committed. |
| 2027 | `EVENT_PART_PROCESSING_ABORTED`<br>Part processing aborted. | Low | Process | No | — | The part left processing without a completed result. |
| 2028 | `NOK_LIMIT_REACHED`<br>NOK limit reached. | Medium | Process | No | Contain the parts made since the first reject and find the cause before resetting. | The station would keep producing rejects. |

### Framework: engineering / commissioning build gates (2030)

| Code | Reason | Priority | Category | Shelvable | Operator action | If nobody acts |
|---:|---|---|---|---|---|---|
| 2030 | `COMMISSIONING_GATE_ACTIVE`<br>Commissioning gate active. | Low | System | No | Rebuild and download this station without the named engineering gate before FAT/SAT and before production release (Core 7.5). | This controller is running a commissioning build that deliberately departs from its production configuration. |

### Framework: configuration persistence & parameter sets (2040–2043)

| Code | Reason | Priority | Category | Shelvable | Operator action | If nobody acts |
|---:|---|---|---|---|---|---|
| 2040 | `CONFIG_RESTORE_LOST`<br>Config restore lost. | Medium | System | No | Restore the named module's configuration before running production: re-enter its values or load a saved parameter set, then acknowledge the loss at ENGINEER level. | The named module is running on its compiled-in defaults instead of the values this machine was commissioned with. |
| 2041 | `CONFIG_PERSIST_FAILED`<br>Config persist failed. | Medium | System | No | Investigate the controller's persistent storage before restarting: configuration accepted since the last successful write will not survive a restart. | Accepted configuration changes are live but not durable, so the station will silently revert to older values at its next restart. |
| 2042 | `CONFIG_SET_REJECTED`<br>Config set rejected. | Low | System | No | Correct the value named by the reported scope and key in the parameter set, or take a fresh set from a machine on this software version, then load it again. | The parameter set was not applied; the machine kept its previous parametrization in full. |
| 2043 | `EVENT_CONFIG_SET_APPLIED`<br>Config set applied. | Low | System | No | — | A named parameter set replaced this root's configuration; the set name and record count are in the audit record. |

### Framework self-test (2901)

| Code | Reason | Priority | Category | Shelvable | Operator action | If nobody acts |
|---:|---|---|---|---|---|---|
| 2901 | `TEST_FAULT`<br>Test fault. | Low | System | No | — | Framework self-test fault; never raised in production. |

## TCP/ASCII device connectors (Fraktal_Core, `PL_TcpDevReasons`)

### TCP/ASCII device CM base band (10401–10406)

| Code | Reason | Priority | Category | Shelvable | Operator action | If nobody acts |
|---:|---|---|---|---|---|---|
| 10401 | `DEV_CHANNEL_FAULT`<br>Device channel fault. | Medium | System | No | Inspect the byte-channel state, endpoint, cabling, and peer service. | The device transport is faulted. |
| 10402 | `DEV_RESP_TIMEOUT`<br>Device response timeout. | Low | System | Yes | Verify the device is connected, responsive, and using the configured terminator. | The requested response did not arrive in time. |
| 10403 | `DEV_PROTOCOL`<br>Device protocol. | Medium | System | No | Compare the received payload with the configured device profile. | The response was rejected and no trustworthy result is available. |
| 10404 | `DEV_NOT_CONNECTED`<br>Device not connected. | Low | System | Yes | Open or restore the configured device connection before retrying. | The device request was rejected while disconnected. |
| 10405 | `DEV_CFG_INVALID`<br>Device configuration invalid. | Medium | System | No | Correct the endpoint, port, channel, framing, and profile configuration. | The device connector cannot start. |
| 10406 | `DEV_RX_OVERFLOW`<br>Device receive overflow. | Medium | System | No | Correct framing or payload bounds and inspect the unexpected device response. | The complete response was not retained and cannot be trusted. |

## Reusable module types (Fraktal_Modules, `PL_ModuleReasons`)

### Separator/stopper CM (10001–10005)

| Code | Reason | Priority | Category | Shelvable | Operator action | If nobody acts |
|---:|---|---|---|---|---|---|
| 10001 | `SEP_NO_CARRIER_AT`<br>Sep no carrier at. | Medium | Process | No | Check upstream feed, the carrier-at sensor, and that a carrier actually reached the separator. | No carrier was present to release, so the cycle cannot proceed. |
| 10002 | `SEP_CARRIER_NOT_CLEARED`<br>Sep carrier not cleared. | Medium | Process | No | Inspect the stopper mechanics, air supply and valve output, and the carrier-at sensor for a stuck signal. | The carrier did not leave the separator, so a jam is likely. |
| 10003 | `SEP_CARRIER_NOT_ARRIVED`<br>Sep carrier not arrived. | Medium | Process | No | Check the downstream conveyor is running and inspect the carrier-after sensor. | The released carrier was not detected downstream and may be lost or stalled. |
| 10004 | `SEP_NOT_OPENED_FB`<br>Sep not opened fb. | Medium | Process | No | Inspect the open-feedback sensor and the stopper mechanics; confirm the station is configured to use this feedback. | The separator cannot prove it opened, so a release cannot be trusted. |
| 10005 | `SEP_SON_NOT_CLEARED`<br>Sep son not cleared. | Medium | Process | No | Check for a carrier stopped on the downstream sensor and inspect that sensor for a stuck signal. | The downstream position did not clear, so the next release would collide. |

### Cylinder CM (10101–10103)

| Code | Reason | Priority | Category | Shelvable | Operator action | If nobody acts |
|---:|---|---|---|---|---|---|
| 10101 | `CYL_NOT_EXTENDED`<br>Cylinder not extended. | Medium | Process | No | Inspect air supply, valve output, mechanics, and the extended sensor. | The cylinder cannot prove its extended position. |
| 10102 | `CYL_NOT_RETRACTED`<br>Cylinder not retracted. | Medium | Process | No | Inspect air supply, valve output, mechanics, and the retracted sensor. | The cylinder cannot prove its retracted position. |
| 10103 | `CYL_BOTH_SENSORS`<br>Cylinder both sensors. | High | Process | No | Stop operation and correct the contradictory cylinder sensor state. | Cylinder position is physically implausible and cannot be trusted. |

### Basic cylinder (10111–10116)

| Code | Reason | Priority | Category | Shelvable | Operator action | If nobody acts |
|---:|---|---|---|---|---|---|
| 10111 | `CYL_HOME_NOT_REACHED`<br>Cylinder home not reached. | Medium | Process | No | Inspect for a jam, verify air and valve operation, and check the home sensor. | The cylinder cannot complete motion to home. |
| 10112 | `CYL_WORK_NOT_REACHED`<br>Cylinder work not reached. | Medium | Process | No | Inspect for a jam, verify air and valve operation, and check the work sensor. | The cylinder cannot complete motion to work. |
| 10113 | `CYL_POS_IMPLAUSIBLE`<br>Cylinder position implausible. | High | Process | No | Stop operation and repair the contradictory position feedback. | Cylinder position cannot be established safely or reliably. |
| 10114 | `CYL_SENSOR_LOST`<br>Cylinder sensor lost. | Medium | Process | No | Inspect the active position sensor, wiring, and mechanical target. | A previously proven cylinder position was lost. |
| 10115 | `CYL_CFG_INVALID`<br>Cylinder configuration invalid. | Medium | System | No | Correct cylinder travel, timeout, and sensor configuration and reload the recipe. | The cylinder command cannot be executed with valid supervision. |
| 10116 | `CYL_DISCREPANCY`<br>Cylinder discrepancy. | Medium | Process | No | Inspect both redundant sensors, their targets, and wiring before resetting. | Redundant position channels disagree beyond the qualified interval. |

### Axis CM (10201–10209)

| Code | Reason | Priority | Category | Shelvable | Operator action | If nobody acts |
|---:|---|---|---|---|---|---|
| 10201 | `AXIS_TARGET_OOR`<br>Axis target oor. | Medium | Process | No | Correct the commanded target, or the soft limits in the recipe if the move is genuinely required. | The move was refused before any motion; the axis has not moved. |
| 10202 | `AXIS_MOVE_TIMEOUT`<br>Axis move timeout. | Medium | Process | No | Check for a mechanical obstruction, and review the move timeout against the configured velocity and distance. | The axis did not reach its target in time and was stopped. |
| 10203 | `AXIS_DRIVE_FAULT`<br>Axis drive fault. | High | System | No | Read the drive's own diagnostic, clear the fault at the drive, then reset and re-home the axis. | The drive rejected or aborted the motion; the axis is not under control until reset. |
| 10204 | `AXIS_NOT_HOMED`<br>Axis not homed. | Medium | Process | No | Home the axis before commanding an absolute move. | Absolute positions are meaningless without a datum, so the move was refused. |
| 10205 | `AXIS_JOG_NOT_ENABLED`<br>Axis jog not enabled. | Medium | Process | No | Hold the enabling device on the handheld terminal in its middle position while jogging. If it is held and this persists, the enabling device or its safety connection needs attention before teaching continues. | Manual jogging is refused because no safety-rated enabling device is currently permitting motion. |
| 10206 | `AXIS_JOG_RELEASED`<br>Axis jog released. | Low | Process | No | None if you released the control deliberately. If you were still holding it, the connection to the panel was interrupted - check the handheld's link before jogging again. | The axis stopped because the jog request stopped arriving. |
| 10207 | `AXIS_POSITION_UNDECLARED`<br>Axis position undeclared. | Low | Process | No | Declare the position in the composition root, or command one that is declared. | The move named a position this installation never declared. |
| 10208 | `AXIS_PARAM_OOR`<br>Axis param oor. | Medium | Process | No | Command a speed scale inside the configured band, or set the manual step before stepping. | The move was refused before motion; the axis did not start. |
| 10209 | `AXIS_CFG_INVALID`<br>Axis configuration invalid. | Medium | System | No | Correct the speed-scale band (positive minimum, ordered, at most 100 percent) and reload the recipe. | The axis command cannot be executed with valid supervision. |

### Robot route planner (10301–10317)

| Code | Reason | Priority | Category | Shelvable | Operator action | If nobody acts |
|---:|---|---|---|---|---|---|
| 10301 | `ROBOT_POINT_UNREACHABLE`<br>Robot point unreachable. | Medium | Process | No | Check that the correct tool and frame are selected for this product, then verify the taught point is still within reach. Re-teach the point if the fixture or gripper has changed. | The move is refused before it starts because the robot cannot reach the commanded point with the tool and frame now active. |
| 10302 | `ROBOT_POINT_UNKNOWN`<br>Robot point unknown. | Medium | Process | No | Check the point, path or pallet number the command names; teach it on the robot controller, or correct the number in the program or in the manual move declaration. | The move is refused before the robot moves; it is never sent to a default position. |
| 10303 | `ROBOT_MOVE_TIMEOUT`<br>Robot move timeout. | Medium | Process | No | Check for obstruction along the taught path, then acknowledge and repeat the command. If the robot reports its own fault, read it on the pendant first. | The robot stopped mid-motion and the sequence cannot advance until the move is repeated. |
| 10304 | `ROBOT_CONTROLLER_FAULT`<br>Robot controller fault. | High | Process | No | Read the fault on the robot's own teach pendant or controller display - its text is carried in the diagnostic - clear the cause there, then acknowledge the controller before restarting the sequence. | The robot has stopped and will accept no motion command until its own fault is acknowledged. |
| 10305 | `ROBOT_NOT_REFERENCED`<br>Robot not referenced. | Medium | Process | No | Home the robot before commanding motion. Run the HOME command, or reference from the robot controller, and wait for Referenced to turn true. | Motion is refused because the robot has no valid position reference. |
| 10307 | `ROBOT_SAFETY_DROPPED`<br>Robot safety dropped. | High | Safety | No | Find why the safety function stopped the robot (guard, E-stop, safe zone); once the safety system is reset, power the robot on deliberately and restart from a defined position. | The robot was stopped and its drives switched off; it does not restart by itself. |
| 10308 | `ROBOT_NO_ROUTE`<br>Robot no route. | Medium | Process | No | Check the robot route graph: the two positions have no connected transit path. Add the missing help-to-help link or correct the nest's help affinity. | The move cannot be planned, so the sequence stops before the robot leaves its current position. |
| 10310 | `ROBOT_NO_HELP_FOR_NEST`<br>Robot no help for nest. | Medium | Process | No | Check the nest's help affinity: no serving help point is valid for this direction of travel. A one-way nest cannot be left the way it was entered unless a DEPART corridor is defined. | The move cannot be planned; the robot holds position rather than approaching the nest from an untaught direction. |
| 10311 | `ROBOT_MODE_NOT_PERMITTED`<br>Robot mode not permitted. | Medium | Process | No | Set the robot controller to Automatic/Remote mode and wait for the reported mode to change, then repeat the command. Jogging requires a manual mode instead. | Motion is refused because the controller mode does not permit it. |
| 10313 | `ROBOT_PROTECTIVE_STOP`<br>Robot protective stop. | High | Process | No | Clear the collision or crash-protection trip at the robot controller, check the tool and fixture for damage, then acknowledge the controller before restarting. | The robot stopped on its protective device and accepts no motion until the trip is acknowledged there. |
| 10314 | `ROBOT_PARAM_OOR`<br>Robot param oor. | Medium | Process | No | Correct the commanded speed scale to the configured range for this product, or have engineering widen the band if the product genuinely needs it. | The command is refused before motion because a parameter is outside its configured band. |
| 10315 | `ROBOT_RESUME_INVALID`<br>Robot resume invalid. | Medium | Process | No | The arm was moved while the sequence was held. Recover by driving to a defined position from the current area, or jog back to a known position, then restart the step. | The held motion cannot resume where it stopped; recovery is required before the sequence continues. |
| 10316 | `ROBOT_CFG_INVALID`<br>Robot configuration invalid. | Medium | System | No | Correct the robot configuration (positive, ordered speed band at most 100 percent, ceilings 0-100, a real default mode, non-zero timeouts) and reload it. | The robot module cannot run with valid supervision; its configuration was not applied. |
| 10317 | `ROBOT_ROUTINE_FAILED`<br>Robot routine failed. | High | Safety | No | Read the robot controller's own report of the brake test or safe reference run, and have the brakes or the position sensing checked by a qualified person before the robot runs again. | The controller still asks for the routine; it decides what the robot may do until the routine passes. |

### Power-group CM (10501–10502)

| Code | Reason | Priority | Category | Shelvable | Operator action | If nobody acts |
|---:|---|---|---|---|---|---|
| 10501 | `POWER_ENABLE_WITHHELD`<br>Power enable withheld. | Low | Process | No | Restore every named control-power permissive and rearm deliberately. | The requested power group remains de-energized. |
| 10502 | `POWER_FEEDBACK_TIMEOUT`<br>Power feedback timeout. | High | Process | No | Inspect the contactor, feedback circuit, control supply, and power-group wiring. | Commanded and proven control-power states do not agree. |

### Air-pressure monitor CM (10601)

| Code | Reason | Priority | Category | Shelvable | Operator action | If nobody acts |
|---:|---|---|---|---|---|---|
| 10601 | `AIR_SWITCH_CONFLICT`<br>Air switch conflict. | Medium | Process | No | Inspect both pressure-switch channels, wiring, and pneumatic pressure. | Air availability cannot be proven from contradictory inputs. |

### Analog input CM (10701–10705)

| Code | Reason | Priority | Category | Shelvable | Operator action | If nobody acts |
|---:|---|---|---|---|---|---|
| 10701 | `AI_UNDER_RANGE`<br>Analog input under range. | Medium | Process | No | Check the sensor, its wiring, and the scaled range, then remeasure. | The measured value is below the range the station accepts. |
| 10702 | `AI_OVER_RANGE`<br>Analog input over range. | Medium | Process | No | Check the sensor, its wiring, and the scaled range, then remeasure. | The measured value is above the range the station accepts. |
| 10703 | `AI_SIGNAL_INVALID`<br>Analog input signal invalid. | Medium | System | No | Inspect the input channel's quality, wiring, and the module's configuration. | No measurement can be taken from an invalid signal. |
| 10704 | `AI_ADJUSTMENT_INVALID`<br>Analog input adjustment invalid. | Medium | System | No | Repeat the two-point adjustment; a plausible pair is refused only after a corrupted restore or a layout change. | Measuring through an implausible adjustment would publish values nobody calibrated. |
| 10705 | `AI_NOT_STABLE`<br>Analog input not stable. | Low | Process | No | Let the value settle within the configured band, or widen the band or the measure timeout. | An unstable value cannot be recorded as a measurement. |

### Analog output CM (10801–10802)

| Code | Reason | Priority | Category | Shelvable | Operator action | If nobody acts |
|---:|---|---|---|---|---|---|
| 10801 | `AO_TARGET_OOR`<br>Analog output target oor. | Medium | Process | No | Command a target inside the accepted band, or have engineering widen it. | The channel was not driven; it keeps its previous state. |
| 10802 | `AO_CFG_INVALID`<br>Analog output configuration invalid. | Medium | System | No | Correct the scaling, band and safe-value configuration and reload the recipe. | The channel cannot be commanded with valid supervision. |

### Curve monitor (10901–10904)

| Code | Reason | Priority | Category | Shelvable | Operator action | If nobody acts |
|---:|---|---|---|---|---|---|
| 10901 | `CURVE_WINDOW_VIOLATED`<br>Curve window violated. | Medium | Process | No | Inspect the part and the process for the measured curve; check the window against the process before changing it. | The measured curve missed a window, or crossed it through an edge it must not. |
| 10902 | `CURVE_ENVELOPE_VIOLATED`<br>Curve envelope violated. | Medium | Process | No | Inspect the part and the process for the measured curve; check the envelope against the process before changing it. | The measured curve crossed an envelope it must stay inside. |
| 10903 | `CURVE_INCOMPLETE`<br>Curve incomplete. | Medium | Process | No | Check why the stroke or the measurement ended early, then repeat the cycle. | The curve ended before every window and envelope was reached, so it could not be judged OK. |
| 10904 | `CURVE_SPEC_INVALID`<br>Curve specification invalid. | Medium | System | No | Correct the curve specification (real windows, envelopes with increasing X, at least one rule) and reload the recipe. | The curve cannot be judged; the recipe was not applied. |

### Clamp EM (11001)

| Code | Reason | Priority | Category | Shelvable | Operator action | If nobody acts |
|---:|---|---|---|---|---|---|
| 11001 | `CLAMP_NOT_CONFIRMED`<br>Clamp not confirmed. | Medium | Process | No | Inspect every clamp child and restore the first unconfirmed clamp condition. | The equipment module cannot prove the requested clamp state. |

## Siemens TIA binding

### Alarm recovery (2044)

| Code | Reason | Priority | Category | Shelvable | Operator action | If nobody acts |
|---:|---|---|---|---|---|---|
| 2044 | `TIA_ALARM_RECOVERY_IMAGE_INVALID`<br>Tia alarm recovery image invalid. | High | System | No | Check the machine state before resetting: alarms raised before the restart may be missing. Have the controller's retained memory checked. | The alarm list and alarm durations from before the restart are lost. |

### Event delivery (11002)

| Code | Reason | Priority | Category | Shelvable | Operator action | If nobody acts |
|---:|---|---|---|---|---|---|
| 11002 | `TIA_EVENT_DELIVERY_RESTORE_LOST`<br>Tia event delivery restore lost. | Low | System | No | Have an engineer check which events reached the plant system, then acknowledge or discard the lost deliveries. | Events that were waiting for delivery before the restart may never reach the plant system. |

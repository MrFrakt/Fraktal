library;

import 'reason_catalog.g.dart';
import 'reason_catalog_es.dart';

const availableLanguages = <String, String>{
  'en': 'std.languageName.en',
  'es': 'std.languageName.es',
  'de': 'std.languageName.de',
  'fr': 'std.languageName.fr',
  'it': 'std.languageName.it',
  'pt': 'std.languageName.pt',
  'zh': 'std.languageName.zh',
  'ja': 'std.languageName.ja',
  'ko': 'std.languageName.ko',
};

/// The languages this HMI carries texts for. The others in [availableLanguages]
/// are offered to operators only once a site imports a catalog for them.
const shippedLanguages = <String>{'en', 'es'};

/// Standard-owned defaults. Project/module defaults live in their own catalog
/// and never overwrite this map.
const standardEnglish = <String, String>{
  // Emitted by the Siemens binding.
  'std.config.cylinderTimeout': 'Cylinder move timeout',
  'std.engineering.registerFull':
      'The commissioning gate register is full; a gate is not listed.',
  'std.error.configRestoreUnacknowledged':
      'Restored configuration data has not been acknowledged.',
  'std.error.partRecordRejected': 'The part record was rejected.',
  'std.error.partRecordTableFull': 'The part record table is full.',
  'std.error.permissiveNotMet': 'A required condition is not met.',
  'std.event.childModeUnsupported':
      'A child module does not support the requested mode.',
  'std.event.configSetApplied': 'Parameter set applied.',
  'std.release.commandOwned':
      'The module is running a command from its parent.',
  'std.release.decisionInterlock': 'This choice is blocked by an interlock.',
  'std.clock.qualityUnavailable': 'TIME QUALITY UNAVAILABLE',
  'std.clock.qualityUnavailable.note':
      'The controller has not provided verified clock synchronization quality.',
  'std.clock.synchronized.note':
      'The controller reports synchronized station time.',
  'std.clock.unsynchronized.note':
      'The controller reports an unsynchronized clock. Check the station time source.',
  'std.config.shift.5.start':
      'Shift 5 start (minutes after midnight, -1 = unused)',
  'std.config.shift.5.duration': 'Shift 5 duration',
  'std.config.shift.5.days': 'Shift 5 active days',
  'std.shift.productionTarget': 'Production target (good parts)',
  'std.shift.targetAchievement': 'Target achieved',
  'std.shift.productionProgress': '{good} / {target} good parts · {percent}%',
  'std.shift.targetUnset': 'No production target configured for this shift.',
  'std.config.shift.1.target':
      'Shift 1 production target (good parts, 0 = unset)',
  'std.config.shift.2.target':
      'Shift 2 production target (good parts, 0 = unset)',
  'std.config.shift.3.target':
      'Shift 3 production target (good parts, 0 = unset)',
  'std.config.shift.4.target':
      'Shift 4 production target (good parts, 0 = unset)',
  'std.config.shift.5.target':
      'Shift 5 production target (good parts, 0 = unset)',
  'std.profile.line': 'Line',
  'std.error.shiftCalendarInvalid':
      'Shift calendar rejected: check ranges and overlapping shifts.',
  'std.config.shift.1.duration': 'Shift 1 duration',
  'std.config.shift.2.duration': 'Shift 2 duration',
  'std.config.shift.3.duration': 'Shift 3 duration',
  'std.config.shift.4.duration': 'Shift 4 duration',
  'std.config.shift.1.days': 'Shift 1 active days',
  'std.config.shift.2.days': 'Shift 2 active days',
  'std.config.shift.3.days': 'Shift 3 active days',
  'std.config.shift.4.days': 'Shift 4 active days',
  'std.weekday.mon': 'Mon', 'std.weekday.tue': 'Tue', 'std.weekday.wed': 'Wed',
  'std.weekday.thu': 'Thu', 'std.weekday.fri': 'Fri', 'std.weekday.sat': 'Sat',
  'std.weekday.sun': 'Sun',
  'std.shift.unscheduled': 'Unscheduled',
  'std.shift.runTime': 'Run time',
  'std.shift.downTime': 'Down time',
  'std.shift.idleTime': 'Idle time',
  'std.shift.endsAt': 'Next boundary: {time}',
  'std.shift.calendarPending': 'Calendar changes apply at the next boundary.',
  'std.shift.clockQuality': 'Shift clock quality is unverified.',
  'std.shift.elapsedRemaining':
      'Elapsed {elapsed} min · remaining {remaining} min',
  'std.config.model.new': 'New model',
  'std.config.model.create': 'Create',
  'std.config.model.copyNote':
      'Creates an inactive copy. Edit its values, then use Changeover to activate it.',
  'std.config.model.code': 'New model code',
  'std.config.model.source': 'Copy values from',
  'std.config.model.uniqueCode':
      'Enter a unique model code (1–80 characters, no spaces).',
  'std.config.model.fromSet': 'Create model from set',
  'std.config.model.plural': 'models',
  'std.config.export.current': 'Export current values',
  'std.config.export.download': 'Download file',
  'std.config.export.failed': 'File export failed',
  'std.timing.shown': 'Shown',
  'std.timing.filteredAxis': 'Filtered time axis — hidden time excluded',
  'std.timing.originalStart': 'Original cycle start: {seconds}',
  // §3.8: the station has models but has not committed one. Distinct from
  // a station with no changeover, which shows no model chip at all.
  'std.model.notSelected': 'No model selected',
  ...generatedReasonEnglish,
  'std.app.title': 'Fraktal HMI',
  'std.common.cancel': 'Cancel',
  'std.common.save': 'Save',
  'std.common.apply': 'Apply',
  'std.common.confirm': 'Confirm',
  'std.common.import': 'Import',
  'std.common.export': 'Export',
  'std.common.delete': 'Delete',
  'std.common.edit': 'Edit',
  'std.common.moveUp': 'Move up',
  'std.common.moveDown': 'Move down',
  'std.common.undo': 'Undo',
  'std.common.redo': 'Redo',
  'std.common.close': 'Close',
  'std.common.none': 'None',
  'std.common.language': 'Language',
  'std.decision.defaultSuffix': ' (default)',
  'std.common.standard': 'Standard',
  'std.common.project': 'Project',
  'std.languageName.en': 'English',
  'std.languageName.es': 'Español',
  'std.languageName.de': 'Deutsch',
  'std.languageName.fr': 'Français',
  'std.languageName.it': 'Italiano',
  'std.languageName.pt': 'Português',
  'std.languageName.zh': '中文',
  'std.languageName.ja': '日本語',
  'std.languageName.ko': '한국어',
  'std.connection.title': 'Connect Fraktal HMI',
  'std.connection.step': 'Step 4 of 5 · Configure the PLC or gateway endpoint.',
  'std.connection.type': 'Connection type',
  'std.connection.gateway': 'PLC / gateway endpoint',
  'std.connection.simulation': 'Built-in simulation',
  'std.connection.endpoint': 'PLC or gateway endpoint',
  'std.connection.saveConnect': 'Save and connect',
  'std.connection.endpointInvalid': 'Enter a complete endpoint URI.',
  'std.connection.schemeInvalid':
      'Use ws, wss, opc.tcp, ads, s7web, or cip.',
  'std.connection.s7webInvalid':
      'An s7web endpoint is s7web://<CPU address>?pin=<SHA-256 fingerprint of the CPU web server certificate>; batch (1-200) and roots are optional.',
  'std.connection.s7webNative':
      'A browser cannot connect to a Siemens CPU directly; use the Fraktal gateway endpoint.',
  'std.connection.s7webHelp':
      'S7 Web API (native Siemens, no gateway): s7web://<CPU address>?pin=<fingerprint>. The pin is the SHA-256 fingerprint of the CPU web server certificate recorded at commissioning; any other certificate is refused. Enter the CPU web user and password below; they are kept in memory only unless you choose to remember them. An unattended panel may provide them in FRAKTAL_TIA_WEB_USER and FRAKTAL_TIA_WEB_PASSWORD instead.',
  'std.connection.s7webUser': 'CPU web user',
  'std.connection.s7webPassword': 'CPU web password',
  'std.connection.s7webLoginTitle': 'CPU web login required',
  'std.connection.s7webLoginHelp':
      'Kept in memory only: enter it again after the HMI restarts. Operator access is the PLC login inside the HMI.',
  'std.connection.s7webLoginHelpRemember':
      'Kept in memory only unless remembered: a remembered login is kept in the protected store of this device for your user account (Windows DPAPI, Linux keyring, Android Keystore, iOS Keychain) and logs in automatically when the HMI starts; untick to forget it. Operator access is the PLC login inside the HMI.',
  'std.connection.s7webRemember': 'Remember on this device and log in automatically',
  'std.connection.s7webLoginRejected': 'The CPU refused this user or password.',
  'std.connection.s7webLoginMissing': 'Enter both the CPU web user and its password.',
  'std.connection.s7webLoginConnect': 'Log in and connect',
  'std.connection.adsNetIdInvalid':
      'An ADS AmsNetId has six parts, e.g. ads://5.1.2.3.1.1:851.',
  'std.connection.transportHelp':
      'External connectivity requires a deployed OPC UA or Web gateway adapter; an IP address or ping alone is not a PLC data connection.',
  'std.connection.adsHelp':
      'ADS (native TwinCAT): ads://<AmsNetId>:<port>. The AmsNetId is the six-part local/target ID from TwinCAT\'s “Choose Target System” dialog (e.g. 5.1.2.3.1.1); the port is the PLC runtime — 851 for the first runtime, 852/853/… for additional ones.',
  'std.connection.connecting': 'Connecting to PLC…',
  'std.connection.loading': 'Loading connection settings…',
  'std.connection.edit': 'Edit connection settings',
  'std.connection.loadingLocked':
      'The operator interface remains locked until startup is complete.',
  'std.connection.connectingLocked':
      'Operator interaction is disabled until a live PLC subscription is established.',
  'std.connection.startFailed':
      'Connection could not be started. Correct the settings and try again.',
  'std.connection.stateConnecting': 'Transport state: connecting',
  'std.connection.stateLive': 'Transport state: live',
  'std.connection.stateStale': 'Transport state: stale',
  'std.connection.stateDown': 'Transport state: offline',
  'std.camera.noMp4':
      'This browser cannot record MP4 video. Take a photo, or record the video in Chrome or Edge.',
  'std.camera.notFound': 'No camera found on this panel.',
  'std.languages.firstTitle': 'Select HMI languages',
  'std.languages.firstHelp':
      'Step 1 of 5 · Enable the languages available to operators. The detected device language is selected by default.',
  'std.languages.active': 'Initial language',
  'std.languages.continue': 'Continue',
  'std.languages.settings': 'Language settings',
  'std.languages.catalogHelp':
      'Import or export one CSV per language and scope. Standard and project keys remain separate. A language that Fraktal ships no texts for can be selected once its file is imported: export it, translate it and import it.',
  'std.languages.standardCatalog': 'Standard language file',
  'std.languages.projectCatalog': 'Project language file',
  'std.units.selectTitle': 'Select Unit modules',
  'std.units.selectHelp':
      'Step 5 of 5 · Choose the root Units this HMI may display and command. An administrator can change this assignment later.',
  'std.units.selectOne': 'Select at least one Unit.',
  'std.units.save': 'Save assignment',
  'std.login.title': 'Login',
  'std.login.user': 'User',
  'std.login.pin': 'PIN',
  'std.login.success': 'Logged in',
  'std.login.failed': 'Login failed',
  'std.login.failedDetail':
      'Login failed. Check the user name and PIN, then try again.',
  'std.login.required': 'Enter both a user name and PIN.',
  'std.login.unavailable':
      'The PLC did not complete the login request. Check the connection and try again.',
  'std.login.noStation': 'No station is connected to log in to.',
  'std.nav.modules': 'Modules',
  'std.nav.fieldbus': 'Fieldbus',
  // Core-owned operator text. These are raised by the framework itself, so they
  // ship with the standard catalogue rather than a project's (Core §8.8).
  'std.interlock.areaSafe': 'Area safe',
  'std.audit.decisionRequested': 'Operator decision requested.',
  'std.audit.decisionAnswerRejected':
      'Decision answer rejected: it does not match the request that is open.',
  'std.audit.decisionInvalidRejected':
      'Decision answer rejected: the chosen option is not on the request.',
  'std.audit.decisionOverlapRejected':
      'Decision request rejected: another decision is already waiting.',
  'std.audit.decisionOperatorResolved': 'Decision answered by the operator.',
  'std.audit.decisionTimeoutResolved':
      'Decision timed out; the configured safe default was applied.',
  'std.audit.decisionWithdrawn':
      'Decision withdrawn by the sequence before it was answered.',
  'std.audit.localResetRequested': 'Reset requested at the machine.',
  'std.error.invalidDecisionRequest':
      'The sequence asked for a decision it did not define. Check the step.',
  'std.error.hostEventRejected':
      'The host rejected this record. Check the MES link, then reset.',
  'std.error.nokLimitReached':
      'Too many NOK parts. The station stops at the end of its cycle; find the cause, then reset.',
  'std.error.nokReasonRequired':
      'A NOK result needs a reason before it can be recorded.',
  'std.error.parallelBranchOutOfRange':
      'A parallel branch number is outside the range this chain supports.',
  'std.error.partCarrierReadFailed':
      'The part carrier could not be read. Check the reader and the carrier, then reset.',
  'std.error.partCarrierWriteFailed':
      'The part result could not be written to the carrier. Check the carrier, then reset.',
  'std.maintenance.cycleTimeDegraded':
      'Cycle time has drifted past its configured band. Production continues.',
  'std.system.taskOverrun':
      'The control task overran its cycle. Reduce task load before restarting.',
  'std.system.taskJitterHigh':
      'Control-task timing is unsteady. Timing-dependent results may be less reliable.',
  'std.system.cpuLoadHigh': 'Controller CPU load is sustained high.',
  'std.system.memoryLow':
      'Controller memory is low. Stop nonessential consumers.',
  'std.system.storageHealthLow':
      'Controller storage health is low. Plan replacement before it fails.',
  'std.system.ipcTemperatureHigh':
      'Controller temperature is high. Check cabinet cooling, filters and fans.',
  'std.system.ipcFanFault':
      'A controller fan has failed. Check cabinet cooling.',
  'std.system.fieldbusMasterFault':
      'The fieldbus master is faulted. Field devices are not trustworthy.',
  'std.system.dcSyncLost':
      'Distributed-clock synchronization lost. Synchronized motion may drift.',
  'std.system.timeSyncLost':
      'Clock synchronization lost. Event times cannot be compared across systems.',
  'std.system.controllerMetricsUnavailable':
      'Controller health metrics are unavailable on this target.',
  'std.system.controllerMaintenanceDemanded':
      'The controller demands maintenance. An active force job from the engineering tool is one cause.',
  'std.fieldbus.openModule': 'Open owning module',
  'std.io.inputs': 'Inputs',
  'std.io.outputs': 'Outputs',
  'std.io.input': 'Input',
  'std.io.output': 'Output',
  'std.io.on': 'ON',
  'std.io.off': 'OFF',
  'std.io.unavailable': 'I/O quality unavailable',
  'std.io.noAssignedSignals': 'No I/O signals assigned to this module.',
  'std.io.forced': 'FORCED',
  'std.fieldbus.loading': 'Loading fieldbus topology…',
  // Core §3.8b — durability. Said in terms of the consequence the operator
  // cares about (it will not survive a restart), not the mechanism.
  'std.config.durability.banner': 'Configuration is not safely stored.',
  'std.config.durability.failed':
      'a setting was accepted but could not be written to permanent storage, '
          'so it will be lost at the next restart.',
  'std.config.durability.restoreLost':
      'stored settings could not be read at startup and defaults are in use',
  'std.config.durability.blocksStart':
      'This station will not start until the loss is acknowledged.',
  'std.config.durability.acknowledge': 'Acknowledge lost settings',

  // Core §7.5.2 — the standing commissioning-gate annunciation. The gate keys
  // are raised by the PLC (framework and project alike) and resolved here.
  'std.condition.sequenceAdvance': 'Operator sequence advance',
  'std.audit.configCaptured': 'Configuration captured from the machine',
  'std.audit.configWritten': 'Configuration value written',
  'std.audit.configValue': 'Stored configuration value',
  'std.audit.reasonRecordRefused': 'A project reason was refused at startup',
  'std.engineering.banner':
      'Commissioning build — this station is not running its production software.',
  'std.engineering.short': 'Commissioning build',
  'std.engineering.outputForcing':
      'Output forcing enabled: fieldbus outputs can be driven by hand from the HMI.',
  'std.engineering.simulation':
      'Simulation driver active: physical outputs are held off while the plant is simulated.',
  'std.engineering.controlCircuitUnconfirmed':
      'Control-circuit mapping not confirmed: the control-power coils are held off every cycle.',
  'std.fieldbus.forceTitle': 'Force output',
  'std.fieldbus.forceWhy':
      'This control exists only because a commissioning gate is active (Core §7.5); a production build offers no forcing at all.',
  'std.fieldbus.forceScope':
      'The force is applied only while this Unit is idle in MANUAL. Starting it, or leaving MANUAL, withdraws every force immediately — the module owns its outputs and its interlocks throughout.',
  'std.fieldbus.forceValue': 'Force value',
  'std.fieldbus.forceInvalid': 'Enter a number, for example 12.5 or -3.',
  'std.fieldbus.forceApply': 'Force',
  'std.fieldbus.forceClear': 'Clear force',
  'std.fieldbus.forceApplied': 'Channel forced (logged)',
  'std.fieldbus.forceCleared': 'Force cleared',
  'std.fieldbus.forceDenied': 'Denied — the PLC refused this force',
  'std.fieldbus.forceNoRoot':
      'Channel has no owning root; forcing is disabled.',
  'std.fieldbus.forceBlocked': 'Channel force blocked',
  'std.fieldbus.forceWhyBlocked': 'Why is forcing unavailable here?',
  'std.nav.overview': 'Plant overview',
  'std.nav.more': 'More',
  'std.nav.language': 'Change language',
  'std.nav.languageSettings': 'Manage language catalogs',
  // Twelve operator-selectable themes (HMI_CONTRACT 'Tree & theming'). The
  // event/state alarm colours stay fixed regardless of the selected theme.
  'std.theme.lightBlue': 'Light Blue',
  'std.theme.cyan': 'Cyan',
  'std.theme.teal': 'Teal',
  'std.theme.indigo': 'Indigo',
  'std.theme.slate': 'Slate',
  'std.theme.amber': 'Amber',
  'std.theme.darkBlue': 'Dark Blue',
  'std.theme.darkCyan': 'Dark Cyan',
  'std.theme.darkTeal': 'Dark Teal',
  'std.theme.graphite': 'Graphite',
  'std.theme.darkSlate': 'Dark Slate',
  'std.theme.oledBlack': 'OLED Black',
  'std.theme.highContrastLight': 'High contrast light',
  'std.theme.highContrastDark': 'High contrast dark',
  'std.theme.neonCyan': 'Neon Cyan',
  'std.theme.neonViolet': 'Neon Violet',
  'std.theme.glassPearl': 'Pearl Glass',
  'std.theme.glassMidnight': 'Midnight Glass',
  'std.theme.aetherBlueprint': 'Aether Blueprint',
  'std.theme.vitalProtocol': 'Vital Protocol',
  'std.theme.copperPatina': 'Copper Patina',
  'std.theme.foldedSand': 'Folded Sand',
  'std.theme.ivoryTeal': 'Ivory Teal',
  'std.theme.cloudLavender': 'Lavender Cloud',
  'std.theme.cloudMint': 'Mint Cloud',
  'std.theme.coralDusk': 'Coral Dusk',
  'std.theme.midnightConsole': 'Midnight Console',
  'std.theme.processGrey': 'Process Grey',
  'std.theme.processGreyDark': 'Process Grey Dark',
  'std.theme.isa101Badge': 'ISA-101',
  'std.theme.group.standard': 'Industrial standard',
  'std.theme.group.standardHelp':
      'Flat, conventional colours with colour reserved for status. ISA-101 marks the high-performance grey themes.',
  'std.theme.group.modern': 'Modern',
  'std.theme.industrialStrip': 'Industrial Strip',
  'std.theme.group.inspired': 'Industry inspired',
  'std.theme.group.inspiredHelp':
      'Themes inspired by familiar industrial interfaces.',
  'std.theme.group.modernHelp':
      'Decorative materials: glow, glass, drafting grid, paper and reflections.',
  // Fullscreen settings dialog (Core O9): theme, language, touch keyboard, station.
  'std.settings.title': 'Settings',
  'std.settings.appearance': 'Appearance',
  'std.settings.language': 'Language',
  'std.settings.touch': 'Touch',
  'std.settings.controlSize': 'Control size',
  'std.settings.sizeCompact': 'Compact',
  'std.settings.sizeMedium': 'Medium',
  'std.settings.sizeLarge': 'Large',
  'std.settings.sizeHelp':
      'Enlarges buttons, tree rows, the command rail and the on-screen keyboard. Use a larger size on high-resolution panels or for gloved operation.',
  'std.access.setupTitle': 'Access and permissions',
  'std.access.setupHelp':
      'Step 3 of 5 · Set the minimum level required on THIS panel. The PLC keeps its own rules and re-checks every request, so these can only make a panel stricter — never more permissive.',
  'std.access.editHelp':
      'Minimum level for manual commands, clearing faults, appearance and closing the HMI.',
  'std.access.panelSetupTitle': 'Panel access floors',
  'std.access.panelEditHelp':
      'Extra restrictions that apply only on this HMI panel.',
  'std.accessPolicy.title': 'PLC access policy',
  'std.accessPolicy.help':
      'Minimum access level for each machine action on this root Unit. The PLC stores and enforces this policy.',
  'std.accessPolicy.tileHelp':
      'Edit the persistent, PLC-authoritative policy for the selected root Unit.',
  'std.accessPolicy.deniedHelp':
      'The current session does not meet the PLC access-policy threshold.',
  'std.accessPolicy.openWarning':
      'Every action is currently open. Commission explicit thresholds before production use.',
  'std.accessPolicy.timeoutMinutes': 'Inactivity timeout (minutes)',
  'std.accessPolicy.timeoutHelp':
      '0 disables automatic logout. Maximum: 10080 minutes (7 days).',
  'std.accessPolicy.timeoutInvalid':
      'Enter an inactivity timeout from 0 to 10080 minutes.',
  'std.accessPolicy.selfLockout':
      'Log in at the new access-policy level before raising that threshold.',
  'std.accessPolicy.rejected':
      'The PLC rejected a policy change. Accepted earlier fields remain applied; refresh and review the current policy.',
  'std.accessPolicy.blocked': 'PLC access-policy editing blocked',
  'std.gatedAction.dataRead': 'Read data',
  'std.gatedAction.dataWrite': 'Write configuration and data',
  'std.gatedAction.manual': 'Manual commands and channel force',
  'std.gatedAction.changeover': 'Model changeover',
  'std.gatedAction.modeChange': 'Mode change',
  'std.gatedAction.startStop': 'Start, stop, and decisions',
  'std.gatedAction.alarmHistory': 'Alarm history',
  'std.gatedAction.alarmReset': 'Alarm reset',
  'std.gatedAction.accessPolicy': 'Access-policy editing',
  'std.gatedAction.alarmShelve': 'Alarm shelving',
  'std.gatedAction.powerControl': 'Control power',
  'std.gatedAction.configSet': 'Parameter sets',
  'std.config.airPressure.conflictTime': 'Switch conflict qualification',
  'std.state.analogInputValid': 'Signal valid',
  'std.state.analogInputInRange': 'In range',
  'std.state.analogInputStable': 'Stable',
  'std.state.robotBrakeTestDue': 'Brake test due',
  'std.state.robotSafeReferenceDue': 'Safe reference run due',
  'std.config.analogInputRef1': 'Adjustment reference 1',
  'std.config.analogInputRef2': 'Adjustment reference 2',
  'std.config.analogInputMeas1': 'Adjustment measured 1',
  'std.config.analogInputMeas2': 'Adjustment measured 2',
  'std.config.analogInputTare': 'Tare',
  'std.config.analogOutputManualTarget': 'Manual set point',
  'std.access.machineActions': 'Machine actions',
  'std.access.panelActions': 'Panel actions',
  'std.access.plcStillDecides':
      'The PLC always decides in the end. A level here is an extra requirement on top of the PLC policy, so it can restrict but never grant.',
  'std.access.noneOrPlc': 'No extra requirement (use PLC policy)',
  'std.access.manualMinLevel': 'Minimum level for manual commands',
  'std.access.manualMinLevelHelp':
      'Manual module commands and channel forcing. These move equipment directly.',
  'std.access.alarmResetMinLevel': 'Minimum level to clear faults',
  'std.access.alarmResetMinLevelHelp':
      'Operator reset, per module and for the whole panel. Clearing a latched fault should follow a look at why it tripped.',
  'std.access.themeMinLevelHelp':
      'Theme and control size. Cosmetic, so this is usually left open.',
  'std.access.closeAppMinLevelHelp':
      'Quitting removes this panel’s view of the process, so it is usually restricted.',
  'std.appearance.title': 'Appearance',
  'std.appearance.help':
      'Step 2 of 5 · Choose the theme and control size for the physical screen in front of you — a sunlit cabinet needs high contrast, a dense screen needs larger targets.',
  'std.appearance.editHelp': 'Theme and control size for this panel.',
  'std.settings.logo': 'Top bar logo',
  'std.settings.logoHelp':
      'Show this panel\'s own logo in place of the Fraktal logo. PNG, JPEG or WebP, up to 1 MB. It is exported with the HMI customization.',
  'std.settings.logoSetHelp':
      'This panel shows its own logo. It is exported with the HMI customization.',
  'std.settings.logoChoose': 'Choose image',
  'std.settings.logoRemove': 'Remove',
  'std.settings.logoInvalid':
      'Choose a PNG, JPEG or WebP image of at most 1 MB.',
  'std.settings.logoSaveFailed':
      'The panel could not store the logo change; the previous logo stays.',
  'std.settings.logoPickFailed':
      'This panel could not open a file dialog to choose the logo.',
  'std.appearance.permissions': 'Who may change this',
  'std.appearance.permissionsHelp':
      'These apply to this panel only. The PLC keeps its own access rules for machine actions.',
  'std.appearance.themeMinLevel': 'Minimum level to change appearance',
  'std.appearance.closeAppMinLevel': 'Minimum level to close the HMI',
  'std.common.back': 'Back',
  'std.settings.display': 'Display',
  'std.settings.enterFullscreen': 'Enter fullscreen',
  'std.settings.exitFullscreen': 'Exit fullscreen',
  'std.settings.fullscreenHelp':
      'Fill the whole panel. A browser only allows this from a button, so it cannot follow the window automatically.',
  'std.settings.session': 'Session',
  'std.connection.disconnect': 'Disconnect',
  'std.connection.disconnectHelp':
      'Disconnect this HMI and return to connection setup to change the endpoint.',
  'std.settings.closeApp': 'Close the HMI',
  'std.settings.closeAppHelp':
      'Quit the application on this panel. The machine keeps running — only this view stops.',
  'std.settings.closeAppDenied':
      'Closing the HMI requires a higher access level.',
  'std.settings.closeAppConfirm':
      'Close the HMI on this panel? The machine is unaffected, but this screen will no longer show its state or alarms.',
  'std.settings.floatingKeyboard': 'On-screen keyboard',
  'std.settings.floatingKeyboardHelp':
      'Show a floating keyboard when a text field is tapped (touch panels).',
  'std.settings.station': 'Station',
  'std.settings.editUnitAssignment': 'Edit Unit assignment',
  'std.settings.editUnitAssignmentHelp':
      'Choose which root Units this HMI displays and commands.',
  'std.settings.adminOnly':
      'Connection and Unit-assignment editing require an admin login.',
  'std.connection.editHelp':
      'Endpoint, transport, and credentials for this HMI.',
  'std.module.info': 'Information',
  'std.module.description': 'Module description',
  'std.module.noDescription': 'No module description configured.',
  'std.module.documents': 'Documentation',
  'std.module.uploadPdf': 'Upload PDF',
  'std.module.noDocuments': 'No documentation uploaded.',
  'std.module.sectionAccess': 'Section access',
  'std.module.sectionAccessHelp':
      'Minimum access required to view each section of this module.',
  'std.module.sectionAccessFailed':
      'The panel could not store the access level; the previous level stays.',
  'std.module.documentTitle': 'Document title',
  'std.module.pdfOnly': 'Select a PDF file.',
  'std.module.pdfTooLarge': 'The PDF exceeds the configured size limit.',
  'std.module.infoSection': 'Information',
  'std.module.operationsSection': 'Operations',
  'std.module.diagnosticsSection': 'Diagnostics',
  'std.module.configurationSection': 'Configuration',
  'std.module.documentationSection': 'Documentation',
  'std.module.historySection': 'History',
  // LOCALIZATION_AND_MODULE_CONTENT 7.1: a module type key names the TYPE a
  // faceplate is authored against; the .name key below is the display name.
  'std.moduleType.clamp': 'Clamp',
  'std.moduleType.clamp.name': 'Clamp',
  'std.moduleType.clamp.description':
      'Coordinates the clamp actuators and verifies clamped/unclamped state.',
  'std.moduleType.powerGroup': 'Control-power group',
  'std.moduleType.powerGroup.name': 'Control-power group',
  'std.moduleType.powerGroup.description':
      'Controls a functional power group subject to safety and fieldbus permission.',
  'std.moduleType.cylinder': 'Cylinder',
  'std.moduleType.cylinder.name': 'Cylinder',
  'std.moduleType.cylinder.description':
      'Controls a two-position pneumatic cylinder with position feedback.',
  'std.moduleType.configurableCylinder': 'Configurable cylinder',
  'std.moduleType.configurableCylinder.name': 'Configurable cylinder',
  'std.moduleType.configurableCylinder.description':
      'Controls a configurable pneumatic cylinder with validated sensor topology.',
  'std.moduleType.twoHand': 'Two-hand start',
  'std.moduleType.twoHand.name': 'Two-hand start',
  'std.moduleType.twoHand.description':
      'Publishes raw button status and a functional start edge from the certified two-hand-control result.',
  'std.moduleType.digitalInput': 'Digital input',
  'std.moduleType.analogInput': 'Analog input',
  'std.moduleType.analogOutput': 'Analog output',
  'std.moduleType.analogOutput.name': 'Analog output',
  'std.moduleType.analogOutput.description':
      'Drives one analog channel to a bounded, release-gated set point.',
  'std.moduleType.analogInput.name': 'Analog input',
  'std.moduleType.analogInput.description':
      'Measures one analog channel: scaled, adjusted, tared and judged for stability.',
  'std.access.none': 'Open',
  'std.access.operator': 'Operator',
  'std.access.technician': 'Technician',
  'std.access.engineer': 'Engineer',
  'std.access.admin': 'Administrator',
  'std.error.catalogInvalid': 'The CSV catalog is invalid.',
  'std.error.catalogImported': 'Language catalog imported.',
  'std.error.accessDenied': 'The current PLC session is not authorized.',
  'std.error.accessPolicyValueInvalid':
      'The requested access-policy level is invalid.',
  'std.error.alarmIdentityNotUnique':
      'No unique active alarm matches the requested identity.',
  // Core §3.8b — configuration durability and parameter sets.
  'std.error.configRestoreLost':
      'This module started on its default configuration: the stored values could not be read by this software version.',
  'std.error.configPersistFailed':
      'Configuration changes are active but could not be saved to permanent storage. They will be lost if the controller restarts.',
  'std.error.alarmRestoreLost':
      'Alarm state could not be restored. Check the machine before resetting.',
  'std.error.eventDeliveryRestoreLost': 'Event delivery state could not be restored. Engineering recovery is required.',
  'std.error.accessRestoreLost':
      'The stored user table could not be restored completely. Users that were not restored cannot log in until they are registered again.',
  'std.error.accessPersistFailed':
      'A user registration is active but could not be saved to permanent storage. It will be lost if the controller restarts.',
  'std.error.storageUnreadable':
      'Saved data could not be read from permanent storage. The station keeps retrying and neither uses nor overwrites it until it can.',
  // HMI cluster SPEC §3 - the PLC panel registry.
  'std.panels.title':
      'Panels',
  'std.panels.help':
      'The operator panels that keep each other up to date on this station. The controller stores this list.',
  'std.panels.count':
      '{count} of {capacity} panels in use',
  'std.panels.empty':
      'No panel is in the cluster yet.',
  'std.panels.openWarning':
      'Anybody on the network can add a panel to this list, because the access policy needs no login on this controller. Set a level for it in the PLC access policy.',
  'std.panels.markThis':
      'This panel',
  'std.panels.markStatic':
      'Fixed entry',
  'std.panels.markStale':
      'Not seen for 30 days',
  'std.panels.markGateway':
      'Web gateway',
  'std.panels.markServiceDown':
      'Not sharing now',
  'std.panels.lastSeen':
      'Last seen {time}',
  'std.panels.lastSeenUnsynchronized':
      'Last seen {time} (controller clock not synchronized)',
  'std.panels.keyChanged':
      'Key set {time}',
  'std.panels.remove':
      'Remove panel',
  'std.panels.removeTitle':
      'Remove this panel?',
  'std.panels.removeConfirm':
      '{name} will no longer exchange changes with the other panels. It can be added again at that panel.',
  'std.panels.removeBlocked':
      'Removing a panel is blocked',
  'std.panels.addressChanges':
      'Address changes',
  'std.panels.addressChangesHelp':
      'Seen since this app was started.',
  'std.panels.clusterUpdate':
      'Cluster update',
  'std.panels.clusterUpdateHelp':
      'This panel joins the others in the list below and shares changes with them.',
  'std.panels.unsupported':
      'This panel cannot take part. A browser needs a web gateway that is set up for it.',
  'std.panels.busy':
      'Another change is still in progress. Try again in a moment.',
  'std.panels.joinTitle':
      'Add this panel to the cluster',
  'std.panels.joinHelp':
      'The other panels reach this one with these details. The controller stores them.',
  'std.panels.join':
      'Add panel',
  'std.panels.name':
      'Panel name',
  'std.panels.nameHelp':
      'For example: Press front',
  'std.panels.nameInvalid':
      'Enter 1 to 32 letters, digits or signs, without accents and without the sign |.',
  'std.panels.address':
      'Address',
  'std.panels.addressHelp':
      'The address of this panel on the plant network, as the other panels reach it.',
  'std.panels.addressInvalid':
      'Enter an IP address or a host name.',
  'std.panels.port':
      'Port',
  'std.panels.portHelp':
      'Must be allowed by the firewall of this panel.',
  'std.panels.portInvalid':
      'Enter a number from 1 to 65535.',
  'std.panels.portInUse':
      'The port cannot be opened on this panel. Another program may be using it; choose another port.',
  'std.panels.keyStoreFailed':
      'This panel cannot store its key safely, so it cannot take part. Check the secure storage of its operating system.',
  'std.panels.keyMissing':
      'The key of this panel is missing. Switch Cluster update off and on again to create a new one.',
  'std.panels.removed':
      'This panel was removed from the list at another panel. Switch Cluster update off and on again to add it.',
  'std.panels.check':
      'Check the other panels',
  'std.panels.peerChecking':
      'Checking…',
  'std.panels.peerReachable':
      'Connected',
  'std.panels.peerUnreachable':
      'Not reachable',
  'std.panels.peerUntrusted':
      'Key does not match',
  'std.panels.revisionFrom':
      'Cluster update from {name}',
  'std.panels.joinDeclined':
      'This panel was not added. It shows what it showed before.',
  'std.panels.contentInStep':
      'Same layouts',
  'std.panels.contentWaiting':
      'Changes wait for an administrator',
  'std.panels.contentOff':
      'Cluster update off',
  'std.panels.contentOtherVersion':
      'Other HMI version',
  'std.panels.contentFailed':
      'Changes could not be exchanged',
  'std.merge.waiting':
      'Another panel changed the same things as this one. Choose what to keep.',
  'std.merge.waitingAdmin':
      'Changes from another panel are waiting for an administrator.',
  'std.merge.review':
      'Choose',
  'std.merge.title':
      'Differences with {name}',
  'std.merge.help':
      'Both panels changed what is listed here. Choose which one to keep. Everything else is already combined.',
  'std.merge.thisPanel':
      'This panel',
  'std.merge.changedBy':
      'last changed by {name}, {time}',
  'std.merge.allMine':
      'Keep all of this panel',
  'std.merge.allTheirs':
      'Take all from {name}',
  'std.merge.open':
      'Still to choose: {count}',
  'std.merge.allAnswered':
      'Everything is chosen.',
  'std.merge.apply':
      'Apply on all panels',
  'std.merge.preview':
      'Compare',
  'std.merge.invalid':
      'The combination chosen for {name} does not work. Take it whole from one panel:',
  'std.merge.default':
      'Default',
  'std.merge.absent':
      'Not there',
  'std.merge.present':
      'Keep it as it is there',
  'std.merge.type':
      'All of type {name}',
  'std.merge.tab':
      'Tab {name}',
  'std.merge.control':
      'Element {name}',
  'std.merge.card':
      'Card {name}',
  'std.merge.texts':
      'Texts',
  'std.merge.policies':
      'Access levels',
  'std.merge.tiles':
      'Station tiles',
  'std.merge.documents':
      'Documents',
  'std.merge.logo':
      'Logo',
  'std.merge.prop.title':
      'Title',
  'std.merge.prop.label':
      'Label',
  'std.merge.prop.text':
      'Text',
  'std.merge.prop.kind':
      'Kind',
  'std.merge.prop.unit':
      'Unit',
  'std.merge.prop.width':
      'Width',
  'std.merge.prop.requiredLevel':
      'Access level',
  'std.merge.prop.columns':
      'Columns',
  'std.merge.prop.background':
      'Background',
  'std.merge.prop.viewClass':
      'View class',
  'std.merge.prop.tabIcon':
      'Icon',
  'std.merge.prop.readBudget':
      'Read limit',
  'std.merge.prop.groupId':
      'Group',
  'std.merge.prop.layer':
      'Layer',
  'std.merge.prop.placement':
      'Position on the picture',
  'std.merge.prop.visibleWhen':
      'Visible when',
  'std.merge.prop.enabledWhen':
      'Enabled when',
  'std.merge.prop.layerConditions':
      'Layer conditions',
  'std.merge.prop.format':
      'Number format',
  'std.merge.prop.faultNotes':
      'Access level for fault notes',
  'std.merge.prop.guidanceNotes':
      'Access level for guidance notes',
  'std.merge.prop.data':
      'Linked values',
  'std.merge.prop.range':
      'Range',
  'std.merge.prop.action':
      'Action',
  'std.merge.prop.image':
      'Picture',
  'std.merge.prop.trigger':
      'When it opens',
  'std.merge.prop.order':
      'Order',
  'std.merge.prop.defaultTab':
      'Tab shown first',
  'std.merge.prop.cell':
      'Position in the grid',
  'std.merge.prop.cellAt':
      'Position in the grid ({size})',
  'std.panels.gatewayNoAnswer':
      'The web gateway did not answer. Try again in a moment.',
  'std.panels.noAnswer':
      'The controller did not answer. Check the connection and try again.',
  'std.error.panelRegistryRestoring':
      'The panel registry is still being read from permanent storage. Try again in a moment.',
  'std.error.panelArgumentInvalid':
      'The panel registration was refused: a field is missing, too long or not in the expected form.',
  'std.error.panelLevelRequired':
      'Adding, changing or removing a cluster panel requires the access-policy login level.',
  'std.error.panelRegistryFull':
      'The panel registry is full. Remove a panel that is no longer used before adding another.',
  'std.error.panelKeyChangeRefused':
      'This panel is registered with a different key. Changing the key requires the access-policy login level.',
  'std.error.panelStaticRow':
      'This panel is a fixed entry. It changes only through a registration at the access-policy login level.',
  'std.error.panelUnknown': 'This panel is not in the registry.',
  'std.error.panelWrongRoot':
      'This unit does not keep the panel registry. Send the request to the unit named as its owner.',
  'std.error.panelRegistryAbsent': 'This controller has no panel registry.',
  'std.error.panelRegistryRestoreLost':
      'The stored panel registry could not be restored completely. Panels that were not restored must be registered again.',
  'std.error.panelRegistryPersistFailed':
      'A panel registration is active but could not be saved to permanent storage. It will be lost if the controller restarts.',
  'std.error.panelRegistryOwner':
      'The panel registry needs exactly one owning unit. Check the controller configuration.',
  'std.error.configRestoreAckRefused':
      'Acknowledging a lost configuration requires an Engineer-level login.',
  'std.error.configSetRejected':
      'The parameter set was not applied. Nothing on the machine was changed.',
  'std.error.configSetHalfApplied':
      'A parameter set failed partway through applying. Check the reported value before running production.',
  'std.error.configSetKindInvalid':
      'The requested parameter-set type is not station config or model config.',
  'std.error.configSetLineRejected':
      'That line of the parameter-set document could not be read.',
  'std.audit.dataAccessDenied': 'Configuration access denied.',
  'std.error.lineDataStale':
      'Line config has not been updated from its owner within the declared window.',
  'std.config.shiftUtcOffset': 'Line clock offset from UTC',
  'std.config.shift.1.start':
      'Shift 1 start (minutes after midnight, -1 = unused)',
  'std.config.shift.2.start':
      'Shift 2 start (minutes after midnight, -1 = unused)',
  'std.config.shift.3.start':
      'Shift 3 start (minutes after midnight, -1 = unused)',
  'std.config.shift.4.start':
      'Shift 4 start (minutes after midnight, -1 = unused)',
  'std.audit.shiftClosed': 'Shift closed.',
  'std.error.configSetDeleteRefused':
      'The parameter set was not deleted: it does not exist, or it is being written.',
  'std.release.configRestoreUnacknowledged':
      'A lost configuration must be acknowledged by an Engineer before this station can start.',
  'std.release.configRestoring':
      'The saved configuration is still being read back; the station starts when it is restored.',
  'std.release.noActiveDecision':
      'No decision is currently awaiting an answer.',
  'std.release.invalidDecisionOption':
      'The selected answer is not one of the active decision options.',
  'std.release.modeSwitchBlockedWhileRunning':
      'Stop the running sequence before leaving the current mode.',
  'std.error.fieldbusNodeMappingInvalid':
      'A fieldbus node mapping is incomplete or out of range.',
  'std.error.fieldbusMappingInvalid':
      'The fieldbus I/O mapping is invalid. Commissioning is required.',
  'std.error.fieldbusChannelMappingInvalid':
      'An I/O channel mapping is incomplete or out of range.',
  'std.error.fieldbusValueMappingInvalid':
      'A live I/O value references an unknown channel.',
  'std.error.fieldbusTopologyEmpty': 'The fieldbus topology contains no nodes.',
  'std.error.fieldbusChannelIdentityDuplicate':
      'Two I/O channels use the same electrical tag or audit path.',
  'std.error.passiveInputHasNoCommand':
      'This passive input module has no executable command.',
  'fraktal.command.unsupported':
      'The module does not support the requested command.',
  'fraktal.command.timeout':
      'The command did not complete within its configured time.',
  'fraktal.command.timeout.invalid':
      'The command has no valid timeout configured.',
  'std.error.airPressureSwitchConflict':
      'The low-pressure and operating-pressure switches are active together.',
  'std.moduleType.airPressure': 'Air pressure monitor',
  'std.moduleType.airPressure.name': 'Air pressure monitor',
  'std.moduleType.airPressure.description':
      'Monitors low and operating pneumatic-pressure switches.',
  'std.release.insufficientStartStop': 'Insufficient access for Start/Stop.',
  'std.release.manualReset': 'A manual-reset alarm is active — reset required.',
  'std.release.controlPowerOff': 'Control power is off.',
  'std.release.notRunnable': 'Unit is not in a runnable mode.',
  'std.release.insufficientAction': 'Insufficient access for this action.',
  'std.release.changeoverRunning':
      'Changeover is not allowed while running — stop first.',
  'std.release.noBlockingAlarm': 'No blocking alarm to reset.',
  'std.release.manualModeRequired': 'Unit must be in MANUAL mode.',
  'std.release.insufficientManual': 'Insufficient access for manual commands.',
  'std.release.outsideAssignment': 'Unit is outside this HMI assignment.',
  'std.release.modeChangePending': 'A mode change is pending.',
  'std.release.modeChangeAlreadyPending': 'A mode change is already pending.',
  'std.release.manualHasNoAutoSequence':
      'MANUAL mode has no automatic run sequence.',
  'std.release.manualHierarchyBusy': 'A parent or child module is busy.',
  'std.config.cylinder.moveTimeout': 'Cylinder move timeout',
  'std.release.unitNotReady': 'Unit is not ready (not idle).',
  'std.release.controlDomainNotReady':
      'The assigned control domain is not ready (safety, power, or rearm).',
  'std.release.startBlocked': 'Start blocked',
  'std.release.manualBlocked': 'Manual command blocked',
  'std.release.checking': 'Checking release conditions…',
  'std.release.noDetails':
      'The PLC rejected the action but published no release details.',
  'std.command.powerOn': 'Power On',
  'std.command.powerOff': 'Power Off',
  'std.command.extend': 'Extend',
  'std.command.retract': 'Retract',
  'std.command.toHome': 'To Home',
  'std.command.toWork': 'To Work',
  'std.command.clamp': 'Clamp',
  'std.command.unclamp': 'Unclamp',
  'std.command.trigger': 'Trigger',
  'std.command.triggerRead': 'Trigger read',
  'std.manual.commandAccepted': 'Manual command accepted and logged.',
  'std.manual.commandRejected':
      'Manual command rejected. Review the release conditions.',
  'std.error.recipeSchemaInvalid': 'Recipe schema validation failed.',
  'std.error.unsupportedCylinderCommand': 'Unsupported cylinder command.',
  'std.error.unsupportedAnalogInputCommand': 'Unsupported analog-input command.',
  'std.error.unsupportedAnalogOutputCommand': 'Unsupported analog-output command.',
  'std.error.analogOutputTargetOutOfRange':
      'The set point is outside the accepted band.',
  'std.error.analogOutputConfigurationInvalid':
      'The analog output configuration is invalid.',
  'std.error.analogInputUnderRange':
      'The measured value is below the configured range.',
  'std.error.analogInputOverRange':
      'The measured value is above the configured range.',
  'std.error.analogInputSignalInvalid': 'The analog input signal is invalid.',
  'std.error.analogInputAdjustmentInvalid':
      'The two-point adjustment is implausible and was refused.',
  'std.error.analogInputNotStable':
      'The analog input did not become stable within the measure timeout.',
  'std.error.axisPositionUndeclared':
      'The move names a position this installation never declared.',
  'std.error.axisSpeedScaleOutOfRange':
      'The speed scale is outside the configured band.',
  'std.error.axisConfigurationInvalid':
      'The axis speed-scale configuration is invalid.',
  'std.error.axisManualStepNotSet':
      'The manual step is not set; stepping is refused.',
  'std.error.curveWindowViolated':
      'The measured curve missed a window or crossed it through a wrong edge.',
  'std.error.curveEnvelopeViolated':
      'The measured curve crossed its envelope.',
  'std.error.curveIncomplete':
      'The measured curve ended before it could be judged.',
  'std.error.curveSpecInvalid': 'The curve specification is invalid.',
  'std.error.unsupportedManualTarget': 'Unsupported manual-command target.',
  'std.error.cylinderBothSensors': 'Both cylinder position sensors are active.',
  'std.error.cylinderRetractTimeout':
      'Cylinder did not reach retracted position.',
  'std.error.cylinderExtendTimeout':
      'Cylinder did not reach extended position.',
  'std.error.cylinderHomeTimeout': 'Cylinder did not reach home in time.',
  'std.error.cylinderWorkTimeout': 'Cylinder did not reach work in time.',
  'std.error.cylinderConfigurationInvalid':
      'Cylinder sensor count, travel, or timeout configuration is invalid.',
  'std.error.cylinderSensorDiscrepancy':
      'Redundant cylinder position sensors disagree.',
  'std.error.cylinderPositionImplausible':
      'Cylinder home and work positions are both confirmed.',
  'std.error.undefinedStep': 'The module entered an undefined sequence step.',
  'std.error.powerEnableWithheld':
      'Safety permission or fieldbus health withheld control power.',
  'std.error.modelNotAvailable':
      'That model is not in the station catalog, or its recipe could not be loaded.',
  // Raised by the reusable module library, so owned by the standard (LOCALIZATION §1).
  'std.error.clampNotConfirmedAfterSettle':
      'Clamp was not confirmed after the settling time.',
  'std.safety.twoHandControl':
      'Certified two-hand-control evaluation and button status.',
  'std.error.unsupportedPowerCommand': 'Unsupported control-power command.',
  'std.error.powerOnFeedbackTimeout': 'Control-power ON feedback timed out.',
  'std.error.powerOffFeedbackTimeout': 'Control-power OFF feedback timed out.',
  'std.error.undefinedPowerStep':
      'The control-power module entered an undefined sequence step.',
  'std.error.unsupportedClampCommand': 'Unsupported clamp command.',
  'std.error.unexpectedVisionReply':
      'The vision device returned an unexpected reply.',
  'std.error.heartbeatBadReply':
      'The device refused the heartbeat or returned a bad reply.',
  'std.error.heartbeatResultInvalid': 'The heartbeat result is invalid.',
  'std.error.heartbeatLapsed': 'The device heartbeat elapsed.',
  'std.error.deviceConnectionNotConfigured':
      'The device channel or host is not configured.',
  'std.error.deviceResponseOverflow':
      'An unterminated device response exceeded the receive buffer.',
  'std.error.transportChannelFault': 'The device transport channel faulted.',
  'std.error.byteChannelStateInvalid': 'The byte-channel state is invalid.',
  'std.error.deviceResponseTimeout':
      'The device did not answer within its response timeout.',
  'std.error.deviceNotConnected':
      'A request was made while the device was disconnected.',
  'std.error.identityAlarmRequestNotSupported':
      'This transport cannot yet resolve an alarm identity to its PLC slot.',
  'std.error.emptyHmiRequest': 'The HMI request operation is empty.',
  'std.error.unsupportedHmiRequest':
      'The HMI request operation is unsupported.',
  'std.error.hmiRequestRejected': 'The PLC rejected the HMI request.',
  'std.error.unsupportedModeRequest': 'The requested mode ordinal is invalid.',
  'std.error.unsupportedRunStyleRequest':
      'The requested run-style ordinal is invalid.',
  'std.error.unsupportedGatedActionRequest':
      'The requested gated-action ordinal is invalid.',
  'std.release.transportUnavailable':
      'The PLC transport or request acknowledgement is unavailable.',
  'std.release.gatewayReadOnly':
      'This gateway is read-only for this Unit. It refuses commands before the PLC receives them.',
  'std.error.twoHandHasNoCommand':
      'The two-hand status module does not accept commands.',
  'std.interlock.directionPermitted':
      'The commanded cylinder direction is permitted.',
  'std.diagnostic.stepStalled':
      'The active sequence step is waiting for a condition.',
  'std.step.current': 'Step {number} · {name}',
  'std.step.awaitingModule': 'Awaiting: {module}',
  'std.step.awaitingCondition': "Awaiting '{condition}' = FALSE",
  'std.step.expectedMaximum': 'Expected ≤ {seconds} s',
  'std.audit.loginFailed': 'Login failed',
  'std.audit.login': 'Login',
  'std.audit.logout': 'Logout',
  'std.audit.autoLogout': 'Automatic logout',
  'std.audit.accessDenied': 'Access denied',
  'std.audit.accessPolicyRecordInvalid':
      'Access policy recovery record unreadable; check the access levels',
  'std.audit.accessPolicyRestored': 'Access policy restored from its record',
  'std.audit.operatorAction': 'Accepted operator action',
  'std.health.fanOk': 'Fan OK',
  'std.health.fanFault': 'Fan fault',
  'std.health.storage': 'Storage health {percent}%',
  'std.connection.cipInvalid':
      'A CIP endpoint is cip://<controller address>?slot=<n>&serial=<8 hex digits>; slot and serial are optional.',
  'std.connection.webSchemeOnly':
      'A browser connects through the Fraktal gateway: use a ws:// or wss:// endpoint.',
  'std.audit.accessPolicyChanged': 'Access level changed.',
  'std.audit.sessionTimeoutChanged': 'Session timeout changed.',
  'std.audit.dataClassLevelChanged': 'Data class level changed.',
  'std.audit.modeChanged': 'Mode changed.',
  'std.audit.controlOn': 'Control on.',
  'std.audit.controlOnRefused': 'Control on refused by the safety state.',
  'std.audit.controlOff': 'Control off.',
  'std.audit.lampTest': 'Signal tower lamp test.',
  'std.audit.alarmShelveRefused':
      'Shelving refused: this alarm cannot be shelved.',
  'std.audit.configSetSaved': 'Parameter set saved.',
  'std.audit.modelCreated': 'Model created.',
  'std.audit.configRestoreAcknowledged':
      'Loss of stored configuration acknowledged.',
  'std.audit.configWriteRejected': 'Configuration value rejected.',
  'std.error.accessLoginBusy':
      'A login is already being checked. Try again shortly.',
  'std.error.accessPolicyInvalid':
      'The access action, level or timeout is invalid.',
  'std.audit.manualCommandWrongMode':
      'Manual command rejected because the Unit is not in MANUAL.',
  'std.audit.manualCommandAccepted': 'Manual command accepted.',
  'std.audit.manualCommandRejected': 'Manual command rejected.',
  // Core §10.5.1 — every output force and clear is logged against its channel.
  'std.audit.channelForced': 'Output channel forced.',
  'std.audit.channelForceCleared': 'Output channel force cleared.',
  'std.audit.channelForceRejected': 'Output channel force rejected.',
  'std.audit.forcesWithdrawn':
      'Output forces withdrawn: the Unit left idle MANUAL.',
  'std.audit.oeeReset': 'OEE counters reset.',
  'std.config.axisJogRequiresEnable': 'Jog requires an enabling device',
  'std.engineering.jogEnableDeviceNotRequired':
      'Manual motion without a safety-rated enabling device.',
  'std.audit.configSetApplied': 'Parameter set applied.',
  'std.reason.2043.action': '',
  'std.audit.alarmShelved': 'Alarm shelved.',
  'std.audit.alarmUnshelved': 'Alarm unshelved.',
  'std.changeover.requestRejected':
      'Changeover could not start. Check access, mode, alarms, control power, and the selected recipe.',
  'std.module.tab.overview': 'Overview',
  'std.module.tab.description': 'Description',
  'std.module.tab.configuration': 'Configuration',
  'std.module.tab.motion': 'Motion',
  'std.module.tab.curve': 'Curve',
  'std.module.tab.sequence': 'Sequence',
  'std.module.sequence.empty': 'This module has not published any steps yet.',
  'std.module.sequence.name': 'Step',
  'std.module.sequence.awaiting': 'Awaiting',
  'std.module.sequence.timeClass': 'Time class',
  'std.module.sequence.expected': 'Expected',
  'std.module.sequence.lastDuration': 'Last duration',
  'std.module.sequence.commands': 'Commands',
  'std.module.sequence.error': 'Error raised by',
  'std.module.sequence.warning': 'Message',
  'std.module.sequence.reportedBy': 'Reported by',
  'std.module.sequence.branch': 'Parallel branch',
  'std.module.tab.vision': 'Vision',
  'std.module.tab.codeReader': 'Code reader',
  'std.module.tab.rfid': 'RFID',
  'std.module.tab.custom': 'Custom',
  'std.module.tab.guidance': 'Operator guidance',
  'std.module.tabs.noneVisible':
      'No module tabs are available at the current access level.',
  'std.module.control.text': 'Text',
  'std.module.control.value': 'Value / output',
  'std.module.control.indicator': 'LED indicator',
  'std.module.control.chart': 'Trend chart',
  'std.module.control.button': 'Button',
  'std.module.control.textInput': 'Text input',
  'std.module.control.image': 'Image',
  'std.module.control.shape': 'State shape',
  'std.module.control.level': 'Level bar',
  'std.module.shape.rectangle': 'Rectangle',
  'std.module.shape.rounded': 'Rounded rectangle',
  'std.module.shape.circle': 'Circle',
  'std.module.state.neutral': 'Neutral',
  'std.module.state.ok': 'OK',
  'std.module.state.warning': 'Warning',
  'std.module.state.error': 'Fault',
  'std.module.state.info': 'Information',
  'std.module.state.off': 'Off',
  'std.module.compare.isTrue': 'is TRUE',
  'std.module.compare.isFalse': 'is FALSE',
  'std.module.compare.equals': '=',
  'std.module.compare.notEquals': '≠',
  'std.module.compare.above': '>',
  'std.module.compare.below': '<',
  'std.module.editor.shape': 'Shape',
  'std.module.editor.minimum': 'Minimum',
  'std.module.editor.maximum': 'Maximum',
  'std.module.editor.rangeInvalid': 'Maximum must be greater than minimum.',
  'std.module.editor.stateRules': 'State rules',
  'std.module.editor.stateRulesHelp':
      'Checked in order; the first rule that matches sets the colour, otherwise the default state applies.',
  'std.module.editor.ruleBinding': 'Tag',
  'std.module.editor.ruleCompare': 'Condition',
  'std.module.editor.ruleConstant': 'Value',
  'std.module.editor.ruleState': 'State',
  'std.module.editor.addRule': 'Add rule',
  'std.module.editor.defaultState': 'Default state',
  'std.module.editor.paletteTitle': 'Controls',
  'std.module.editor.paletteHelp':
      'Drag a control onto the picture. Drag a placed control to move it, and its corner to resize it.',
  'std.module.editor.notOnImage': 'Not on the picture',
  'std.module.editor.dragOntoImage': 'Drag onto the picture',
  'std.module.editor.removeFromImage': 'Take off the picture',
  'std.module.editor.scopeModule': 'This module',
  'std.module.editor.bringToFront': 'Bring to front',
  'std.module.editor.sendToBack': 'Send to back',
  'std.module.editor.layer': 'Layer',
  'std.module.editor.layerHelp':
      'Controls sharing a layer name can be shown or hidden together by the viewer, e.g. "Sensor names". Empty = always shown.',
  'std.module.editor.visibleWhen': 'Show only while',
  'std.module.editor.visibleWhenHelp':
      'Presentation only - the PLC still checks every request. While the tag is unavailable the control stays shown.',
  'std.module.editor.ruleBlink': 'Flash',
  'std.module.editor.enabledWhen': 'Enable only while',
  'std.unit.millisecond': 'ms',
  'std.unit.second': 's',
  'std.unit.minute': 'min',
  'std.unit.hour': 'h',
  'std.unit.micrometer': 'µm',
  'std.unit.millimeter': 'mm',
  'std.unit.meter': 'm',
  'std.unit.degree': '°',
  'std.unit.millimeterPerSecond': 'mm/s',
  'std.unit.meterPerMinute': 'm/min',
  'std.unit.degreePerSecond': '°/s',
  'std.unit.millimeterPerSecondSquared': 'mm/s²',
  'std.unit.bar': 'bar',
  'std.unit.kilopascal': 'kPa',
  'std.unit.newton': 'N',
  'std.unit.kilonewton': 'kN',
  'std.unit.newtonMeter': 'N·m',
  'std.unit.gram': 'g',
  'std.unit.kilogram': 'kg',
  'std.unit.degreeCelsius': '°C',
  'std.unit.percent': '%',
  'std.unit.revolutionPerMinute': 'rpm',
  'std.unit.hertz': 'Hz',
  'std.unit.volt': 'V',
  'std.unit.ampere': 'A',
  'std.unit.watt': 'W',
  'std.unit.kilowatt': 'kW',
  'std.unit.liter': 'l',
  'std.unit.literPerMinute': 'l/min',
  'std.unit.piece': 'pcs',
  'std.unit.piecePerMinute': 'pcs/min',
  'std.unit.piecePerHour': 'pcs/h',
  'std.enum.modeSwitchShield': 'Mode-switch protection',
  'std.enum.modeSwitchShield.0': 'Interruptible – the switch goes ahead',
  'std.enum.modeSwitchShield.1':
      'Confirm first – the HMI asks before switching',
  'std.enum.modeSwitchShield.2': 'Blocked while running – press Stop first',
  'std.enum.modeSwitchStyle': 'Mode-switch style',
  'std.config.group.model': 'Model config',
  'std.config.group.model.note':
      'The recipe of one model - the running one unless you pick another (ParCfg)',
  'std.config.model.shown': 'Model',
  'std.config.model.running': 'running',
  'std.config.model.reload': 'Read again',
  'std.config.group.station': 'Station config',
  'std.config.group.station.note':
      'This station, whatever the model - not part of any recipe (StationCfg)',
  'std.config.group.line': 'Line config',
  'std.config.group.line.note':
      'Held once and shared by every station on the line (LineCfg)',
  'std.enum.modeSwitchStyle.0': 'Graceful – finish the cycle, then switch',
  'std.enum.modeSwitchStyle.1': 'Immediate – abort now, then switch',
  'std.config.modePolicy.0.shield': 'AUTO – mode-switch protection',
  'std.config.modePolicy.0.style': 'AUTO – mode-switch style',
  'std.config.modePolicy.1.shield': 'MANUAL – mode-switch protection',
  'std.config.modePolicy.1.style': 'MANUAL – mode-switch style',
  'std.config.modePolicy.2.shield': 'HOME – mode-switch protection',
  'std.config.modePolicy.2.style': 'HOME – mode-switch style',
  'std.config.modePolicy.3.shield': 'CHANGEOVER – mode-switch protection',
  'std.config.modePolicy.3.style': 'CHANGEOVER – mode-switch style',
  'std.config.modePolicy.4.shield': 'CALIBRATION – mode-switch protection',
  'std.config.modePolicy.4.style': 'CALIBRATION – mode-switch style',
  'std.config.modePolicy.5.shield': 'CAPABILITY – mode-switch protection',
  'std.config.modePolicy.5.style': 'CAPABILITY – mode-switch style',
  'std.config.modePolicy.6.shield': 'ADJUSTMENT – mode-switch protection',
  'std.config.modePolicy.6.style': 'ADJUSTMENT – mode-switch style',
  'std.module.editor.stationTile': 'Station tile',
  'std.module.editor.stationTileHelp':
      'What this station\'s overview tile shows. The tile\'s layout is fixed so every station reads the same; each metric keeps its column on every tile.',
  'std.module.editor.tileMetrics': 'Metrics',
  'std.module.editor.tileBadges': 'Badges',
  'std.module.editor.tileAddSlot': 'Add',
  'std.module.editor.tileInvalid':
      'A tile holds at most 3 metrics (values) and 2 badges (state shapes).',
  'std.module.editor.enabledWhenHelp':
      'Presentation only - the PLC still checks every request. While the tag is unavailable the control is disabled.',
  'std.module.grid.useGrid': 'Grid layout',
  'std.module.grid.useGridHelp':
      'Place controls in a fixed grid of columns and rows instead of the flow. Cells are fractions of the tab, so the grid scales with the panel.',
  'std.module.grid.pictureWins':
      'This view has a picture: its controls are placed on the picture, so a grid is not kept.',
  'std.module.grid.base': 'Base',
  'std.module.grid.columns': 'Columns',
  'std.module.grid.rows': 'Rows',
  'std.module.grid.addVariant': 'Create a variant from the base',
  'std.module.grid.removeVariant': 'Remove this variant',
  'std.module.grid.noVariant':
      'No variant for this control size: the base grid is shown, scaled.',
  'std.module.grid.unplaced': 'Not in the grid',
  'std.module.grid.place': 'Place',
  'std.module.grid.takeOff': 'Take off the grid',
  'std.module.grid.cell': 'Grid cell',
  'std.module.grid.column': 'Column',
  'std.module.grid.row': 'Row',
  'std.module.grid.columnSpan': 'Columns wide',
  'std.module.grid.rowSpan': 'Rows high',
  'std.module.grid.cellInvalid': 'The cell must lie inside the grid.',
  'std.module.editor.dimmedWhen': 'Dimmed while',
  'std.module.editor.dimmedWhenHelp':
      'The control is drawn faded while this holds. While the tag is unavailable it is drawn normally.',
  'std.module.editor.glyph': 'Icon',
  'std.module.editor.defaultGlyph': 'Icon of the default state',
  'std.module.editor.rotation': 'Rotation',
  'std.module.editor.rotationHelp':
      'Turns the shape with a value: the range is mapped onto the two angles, clamped at both ends.',
  'std.module.editor.rotationFrom': 'Angle at minimum (°)',
  'std.module.editor.rotationTo': 'Angle at maximum (°)',
  'std.module.editor.degreesInvalid': 'An angle between -360 and 360',
  'std.module.editor.readBudget': 'Read budget',
  'std.module.editor.readBudgetHelp':
      'Tag reads this view may make; blank = the standard. It can lower the standard, never raise it.',
  'std.module.editor.readBudgetInvalid': 'A whole number from 1 to 200',
  'std.module.editor.layerConditions': 'Layer conditions',
  'std.module.editor.layerConditionsHelp':
      'A layer with a condition is shown only while it holds. While the tag is unavailable the layer stays shown.',
  'std.module.glyph.none': 'No icon',
  'std.module.glyph.check': 'Check',
  'std.module.glyph.close': 'Cross',
  'std.module.glyph.warning': 'Warning',
  'std.module.glyph.info': 'Information',
  'std.module.glyph.lock': 'Locked',
  'std.module.glyph.lockOpen': 'Unlocked',
  'std.module.glyph.arrowUp': 'Arrow up',
  'std.module.glyph.arrowDown': 'Arrow down',
  'std.module.glyph.arrowLeft': 'Arrow left',
  'std.module.glyph.arrowRight': 'Arrow right',
  'std.module.glyph.play': 'Running',
  'std.module.glyph.pause': 'Paused',
  'std.module.glyph.stop': 'Stopped',
  'std.module.glyph.block': 'Blocked',
  'std.module.glyph.power': 'Power',
  'std.module.viewClass.operating': 'OPERATING',
  'std.module.viewClass.maintenance': 'MAINTENANCE',
  'std.module.viewClass.engineering': 'ENGINEERING',
  'std.module.editor.viewClass': 'Display class',
  'std.module.tab.hardware': 'Hardware',
  'std.module.tab.statistics': 'Statistics',
  'std.module.tab.events': 'Events',
  'std.module.cards.none': 'No cards to show on this tab.',
  'std.module.card.diagnostic': 'Diagnostic',
  'std.module.card.decision': 'Operator decision',
  'std.module.card.currentStep': 'Current step',
  'std.module.card.link': 'Device link',
  'std.module.card.packML': 'PackML state',
  'std.module.card.motion': 'Motion',
  'std.module.card.part': 'Part',
  'std.module.card.safety': 'Safety',
  'std.module.card.systemHealth': 'System health',
  'std.module.card.controlPower': 'Control power',
  'std.module.card.nameplate': 'Nameplate',
  'std.module.card.shift': 'Shift',
  'std.module.card.oee': 'OEE',
  'std.module.card.manualCommands': 'Manual commands',
  'std.module.card.unitControls': 'Unit controls',
  'std.module.card.counters': 'Counters',
  'std.module.card.cycleAnalysis': 'Cycle analysis',
  'std.module.card.activeEvents': 'Active events',
  'std.module.card.history': 'Event history',
  'std.module.card.description': 'Description',
  'std.module.card.documents': 'Documents',
  'std.module.card.modelData': 'Model config',
  'std.module.card.stationData': 'Station config',
  'std.module.card.lineData': 'Line config',
  'std.module.card.operatorGuidance': 'Operator guidance',
  'std.module.editor.setDefaultTab': 'Make this the default tab (shown first)',
  'std.module.editor.clearDefaultTab': 'Stop being the default tab',
  'std.module.editor.oneDefaultTab': 'Only one tab can be the default tab.',
  'std.module.editor.columns': 'Columns',
  'std.module.editor.addCard': 'Add card',
  'std.module.editor.dragCard': 'Drag to reorder',
  'std.module.editor.cardLevel': 'Access level needed to see this card',
  'std.module.editor.hideCard': 'Hide card',
  'std.module.editor.showCard': 'Show card',
  'std.module.editor.removeCard': 'Remove card from this tab',
  'std.module.editor.cardNoData':
      'This module has no data for this card right now.',
  'std.module.editor.dropCardHere': 'Drop here to move a card to the end',
  'std.module.editor.tabOrder': 'Tab order',
  'std.module.editor.viewClassHelp':
      'Operating: a primary production display, no pictures. Maintenance: may carry a machine picture with controls placed on it. Engineering: unrestricted.',
  'std.module.editor.operatingNoImagery':
      'An operating view carries no picture. Choose Maintenance or Engineering to add one.',
  'std.module.editor.classMovedForPicture':
      'Display class set to Maintenance: an operating view carries no picture.',
  'std.module.editor.operatingDropsPicture':
      'Saving as Operating removes the picture: an operating view carries none.',
  'std.module.editor.overBudget':
      'This view reads more tags than its budget of 200. Remove some bindings, or split it into two views.',
  'std.module.editor.scopeType': 'Every {type}',
  'std.module.editor.useTypeLayout':
      'Drop this module\'s own layout and use its type\'s',
  'std.module.action.none': 'No action',
  'std.module.action.manualCommand': 'PLC manual command',
  'std.module.action.unitStart': 'Start Unit',
  'std.module.action.unitStop': 'Stop Unit',
  'std.module.action.operatorReset': 'Operator reset',
  'std.module.action.decisionAnswer': 'Answer operator decision',
  // Always-visible fault clear: one press resets every root Unit this HMI shows.
  'std.alarm.resetAll': 'Reset faults',
  'std.alarm.resetAllTooltip':
      'Clear latched faults on every Unit shown on this HMI. A condition that is still present is reported again immediately.',
  'std.alarm.resetAllAccepted': 'Reset accepted by {count} Unit(s).',
  'std.alarm.resetAllPartial':
      'Reset accepted by {count} Unit(s); {refused} refused.',
  'std.release.why': 'Why?',
  'std.module.action.writeConfig': 'Write PLC configuration',
  'std.module.editor.active':
      'ADMIN EDIT MODE · Changes are saved on this HMI.',
  'std.module.editor.startEditing': 'Edit module tabs',
  'std.module.editor.finishEditing': 'Finish editing',
  'std.module.editor.publish': 'Publish',
  'std.module.editor.publishTitle': 'Publish module layout',
  'std.module.editor.changeComment': 'Change note (optional)',
  'std.module.editor.discardDraft': 'Discard draft',
  'std.module.editor.history': 'Layout history',
  'std.module.editor.noHistory': 'No earlier published layout is available.',
  'std.module.editor.restore': 'Restore',
  'std.module.editor.addTab': 'Add tab',
  'std.module.editor.editTab': 'Edit tab',
  'std.module.editor.deleteTab': 'Delete tab',
  'std.module.editor.deleteTabConfirm': "Delete the '{title}' tab?",
  'std.module.editor.tabTitle': 'Tab title',
  'std.module.editor.tabKind': 'Tab type',
  'std.module.editor.customTab': 'Custom module tab',
  'std.module.editor.guidanceTab': 'Sequence guidance tab',
  'std.module.editor.minimumAccess': 'Minimum access to view',
  'std.module.editor.localizedHelp':
      'This text can be translated through the language catalogs.',
  'std.module.editor.required': 'A value is required.',
  'std.module.editor.guidanceTriggerHelp':
      'Open this guidance screen when either configured step identity matches.',
  'std.module.editor.triggerStepNumber': 'Trigger step number (optional)',
  'std.module.editor.triggerStepName': 'Trigger step name (optional)',
  'std.module.editor.triggerWildcardHelp':
      "Use * to open for every WAIT_OPERATOR step.",
  'std.module.editor.triggerModes': 'Open only in these modes',
  'std.module.editor.triggerModesHelp':
      'Leave all cleared to open in every mode. AUTO is normally excluded: a '
          'running cycle waits for the operator routinely, so guidance there '
          'interrupts production.',
  'std.module.editor.invalidNumber': 'Enter a valid non-negative number.',
  'std.module.editor.addControl': 'Add control',
  'std.module.editor.editControl': 'Edit control',
  'std.module.editor.controlKind': 'Control type',
  'std.module.editor.controlWidth': 'Responsive width',
  'std.module.width.quarter': 'Quarter',
  'std.module.width.third': 'Third',
  'std.module.width.half': 'Half',
  'std.module.width.twoThirds': 'Two thirds',
  'std.module.width.full': 'Full width',
  'std.module.editor.label': 'Label',
  'std.module.editor.text': 'Text',
  'std.module.editor.binding': 'Published PLC value',
  'std.module.editor.bindingSearch': 'Search published OPC UA tags',
  'std.module.editor.bindingSelected': 'Linked OPC UA tags',
  'std.module.editor.bindingHelp':
      'Select a published scalar tag owned by this module.',
  'std.module.editor.bindingRequired': 'Select at least one OPC UA tag.',
  'std.module.editor.tooManyBindings': 'Too many OPC UA tags are selected.',
  'std.module.editor.multiBindingHelp':
      'This control can read up to {maximum} tags.',
  'std.module.editor.bindingLimitReached':
      'Maximum number of linked tags selected.',
  'std.module.editor.bindingUnavailable':
      'Not present in the current module snapshot. The link is preserved for reconnect or import recovery.',
  'std.module.editor.unit': 'Engineering unit',
  'std.module.editor.samplePeriod': 'Sampling period',
  'std.module.editor.historyPoints': 'History points',
  'std.module.editor.action': 'PLC-validated action',
  'std.module.editor.manualCommand': 'Published manual command',
  'std.module.editor.decisionOption': 'Published decision option',
  'std.module.editor.catalogActionHelp':
      'Only choices currently published by the PLC can be selected.',
  'std.module.editor.catalogRequired':
      'The PLC is not publishing a selectable choice.',
  'std.module.editor.confirmAction': 'Require operator confirmation',
  'std.module.editor.confirmActionHelp':
      'Recommended for commands and state-changing actions.',
  'std.module.editor.actionValue': 'Command / answer value',
  'std.module.editor.targetPath': 'Target module path (optional)',
  'std.module.editor.plcWriteNotice':
      'The PLC mailbox, access rules, release report, and command catalog remain authoritative.',
  'std.module.editor.noImage': 'No image selected',
  'std.module.editor.chooseImage': 'Choose image',
  'std.module.editor.imageTooLarge': 'The image exceeds the 5 MB limit.',
  'std.module.editor.imageRequired': 'Choose an image.',
  'std.module.editor.tabIcon': 'Tab icon',
  'std.module.editor.backgroundImage': 'Tab background image',
  'std.module.editor.backgroundHelp':
      'The image stays behind the live controls of this tab and is included in customization export/import.',
  'std.module.editor.noBackgroundImage': 'No background image selected',
  'std.module.editor.backgroundImageTooLarge':
      'The background image exceeds the 10 MB limit.',
  'std.module.editor.backgroundFit': 'Image sizing preset',
  'std.module.editor.backgroundPosition': 'Image position',
  'std.module.editor.backgroundMargins': 'Image margins',
  'std.module.editor.margin.left': 'Left',
  'std.module.editor.margin.top': 'Top',
  'std.module.editor.margin.right': 'Right',
  'std.module.editor.margin.bottom': 'Bottom',
  'std.module.editor.range': 'Enter a value from {minimum} to {maximum}.',
  'std.module.editor.emptyTab':
      'This tab is empty. Use Add control to build it.',
  'std.module.custom.empty': 'No content has been configured for this tab.',
  'std.module.custom.trend': 'Trend',
  'std.module.control.group': 'Control group',
  'std.module.card.authored': 'Authored card',
  'std.module.shape.ellipse': 'Ellipse',
  'std.module.shape.triangle': 'Triangle',
  'std.module.shape.line': 'Line',
  'std.module.editor.addAuthoredCard': 'Add authored card',
  'std.module.editor.controlGroup': 'Control group',
  'std.module.editor.imageStateValue': 'State value',
  'std.module.editor.addImageState': 'Add state image',
  'std.module.editor.imageBindingRequired': 'Bind a Boolean or integer tag to select the state image.',
  'std.module.action.navigate': 'Open module tab',
  'std.module.custom.action.navigate': 'Open module tab',
  'std.module.custom.navigationUnavailable': 'Navigation is unavailable from this view.',
  'std.module.custom.navigationMissingModule': 'The descendant module is unavailable on this instance.',
  'std.module.custom.navigationMissingTab': 'The destination tab is unavailable on this module.',
  'std.module.custom.navigationAccess': 'Your session cannot open the destination tab.',
  'std.module.editor.navigatePath': 'Relative module path',
  'std.module.editor.navigatePathHelp': 'Leave empty for this module. Separate descendant names with dots.',
  'std.module.editor.navigateTab': 'Destination tab ID',
  'std.module.editor.chooseNavigateTab': 'Choose a destination tab',
  'std.module.editor.seriesLabel': 'Series label',
  'std.module.editor.yMinimum': 'Y-axis minimum (optional)',
  'std.module.editor.yMaximum': 'Y-axis maximum (optional)',
  'std.module.trend.live': 'Jump to live',
  'std.module.trend.freeze': 'Freeze trend',
  'std.module.trend.earlier': 'Move back a quarter window',
  'std.module.trend.later': 'Move forward a quarter window',
  'std.module.trend.earlierWindow': 'Move back a full window',
  'std.module.trend.laterWindow': 'Move forward a full window',
  'std.module.trend.cursor': 'Sample cursor',
  'std.module.editor.preview': 'Preview authored controls',
  'std.module.editor.previewBad': 'Bad quality',
  'std.module.editor.previewGood': 'Good quality',
  'std.module.editor.previewAccess': 'The selected access level cannot open this view.',
  'std.module.editor.previewCurrent': 'Current session',
  'std.module.custom.rangeFallback': 'The stored range is shown because the PLC does not publish a valid range.',
  'std.module.custom.setting.levelVariant': 'Level view',
  'std.module.custom.setting.orientation': 'Orientation',
  'std.module.custom.setting.reference': 'Reference value',
  'std.module.custom.setting.showValue': 'Show value',
  'std.module.custom.setting.rangeFromPlc': 'Use published range',
  'std.module.custom.setting.pointing': 'Pointing direction',
  'std.module.custom.setting.lineDirection': 'Line direction',
  'std.module.custom.setting.arrowheads': 'Arrowheads',
  'std.module.custom.setting.fit': 'Image fit',
  'std.module.custom.setting.position': 'Image alignment',
  'std.module.custom.option.bar': 'Bar',
  'std.module.custom.option.gauge': 'Gauge',
  'std.module.custom.option.horizontal': 'Horizontal',
  'std.module.custom.option.vertical': 'Vertical',
  'std.module.custom.option.up': 'Up',
  'std.module.custom.option.right': 'Right',
  'std.module.custom.option.down': 'Down',
  'std.module.custom.option.left': 'Left',
  'std.module.custom.option.diagonalDown': 'Diagonal down',
  'std.module.custom.option.diagonalUp': 'Diagonal up',
  'std.module.custom.option.both': 'Both ends',
  'std.module.custom.option.contain': 'Contain',
  'std.module.custom.option.cover': 'Cover',
  'std.module.custom.option.fitWidth': 'Fit width',
  'std.module.custom.option.fitHeight': 'Fit height',
  'std.module.custom.option.topLeft': 'Top left',
  'std.module.custom.option.topCenter': 'Top centre',
  'std.module.custom.option.topRight': 'Top right',
  'std.module.custom.option.centerLeft': 'Centre left',
  'std.module.custom.option.centerRight': 'Centre right',
  'std.module.custom.option.bottomLeft': 'Bottom left',
  'std.module.custom.option.bottomCenter': 'Bottom centre',
  'std.module.custom.option.bottomRight': 'Bottom right',
  'std.module.custom.inspect': 'Inspect value',
  'std.module.custom.sourceTime': 'Source time {time}',
  'std.module.custom.clockUnsynchronized': 'Source clock is unsynchronized.',
  'std.module.custom.rawValue': 'Raw value {value}',
  'std.module.custom.quality.good': 'GOOD',
  'std.module.custom.quality.bad': 'BAD',
  'std.module.custom.quality.uncertain': 'UNCERTAIN',
  'std.module.custom.commandStyle.held': 'Hold to run',
  'std.module.custom.commandStyle.oneShot': 'One-shot command',
  'std.module.custom.configReadBlocked': 'This field requires read access.',
  'std.module.custom.configWriteBlocked': 'This field requires write access.',
  'std.module.custom.configNoCapability': 'No PLC write capability for this field.',
  'std.module.custom.configReady': 'Unit must be READY.',
  'std.module.custom.configPending': 'Waiting for PLC acknowledgment…',
  'std.module.custom.configUnknown': 'Result unknown. Check the PLC value.',
  'std.module.custom.configDraft': 'Not applied',
  'std.module.custom.configConflict': 'Changed on PLC to {value}',
  'std.module.custom.configDiscard': 'Discard',
  'std.module.custom.configInvalid': 'Invalid value. Allowed range {min} to {max} {unit}',
  'std.module.custom.configLimits': 'Range {min} to {max} {unit}',
  'std.module.custom.configReadback': 'PLC stored {value}',
  'std.module.custom.configDecrease': 'Decrease value',
  'std.module.custom.configIncrease': 'Increase value',
  'std.module.custom.feedback': 'PLC feedback',
  'std.module.custom.actionUnknown': 'Result unknown. Check the machine state.',
  'std.module.custom.variantFallback': 'This field uses its automatic editor.',
  'std.module.custom.settingInvalid': 'Enter a valid setting.',
  'std.module.custom.exportFailed': 'The bundle could not be exported. {reason}',
  'std.module.custom.exportPacked': 'Exported as schema 5 with shared image assets.',
  'std.module.custom.setting.variant': 'Input variant',
  'std.module.custom.setting.step': 'Step size',
  'std.module.custom.setting.ticks': 'Major ticks',
  'std.module.custom.setting.format': 'Value format',
  'std.module.custom.setting.labelKeyPrefix': 'Label key prefix',
  'std.module.custom.setting.instantStyle': 'Time format',
  'std.module.custom.setting.zone': 'Time zone',
  'std.module.custom.setting.decimals': 'Decimal places',
  'std.module.custom.setting.unitCode': 'Display unit code',
  'std.module.custom.setting.alignment': 'Alignment',
  'std.module.custom.setting.textRole': 'Text role',
  'std.module.custom.setting.onText': 'On label',
  'std.module.custom.setting.offText': 'Off label',
  'std.module.custom.setting.invert': 'Invert indicator',
  'std.module.custom.setting.onToken': 'On state',
  'std.module.custom.option.auto': 'Automatic',
  'std.module.custom.option.checkbox': 'Checkbox',
  'std.module.custom.option.toggle': 'Switch',
  'std.module.custom.option.dropdown': 'Dropdown',
  'std.module.custom.option.radio': 'Radio group',
  'std.module.custom.option.field': 'Field',
  'std.module.custom.option.stepper': 'Stepper',
  'std.module.custom.option.slider': 'Slider',
  'std.module.custom.option.number': 'Number',
  'std.module.custom.option.duration': 'Duration',
  'std.module.custom.option.instant': 'Timestamp',
  'std.module.custom.option.enumLabel': 'Enum label',
  'std.module.custom.option.date': 'Date',
  'std.module.custom.option.time': 'Time',
  'std.module.custom.option.dateTime': 'Date and time',
  'std.module.custom.option.dateTimeSeconds': 'Date and time with seconds',
  'std.module.custom.option.panel': 'Panel time',
  'std.module.custom.option.utc': 'UTC',
  'std.module.custom.option.start': 'Start',
  'std.module.custom.option.center': 'Center',
  'std.module.custom.option.end': 'End',
  'std.module.custom.option.body': 'Body',
  'std.module.custom.option.title': 'Title',
  'std.module.custom.option.caption': 'Caption',
  'std.module.custom.option.none': 'None',
  'std.module.custom.on': 'ON',
  'std.module.custom.off': 'OFF',
  'std.module.custom.unavailable': 'UNAVAILABLE',
  'std.module.custom.actionBlocked': 'Action blocked',
  'std.module.custom.readOnly': 'This connection is read-only.',
  'std.module.custom.targetUnavailable': 'The target module is unavailable.',
  'std.module.custom.conditionBlocked':
      'The layout condition is false or unavailable.',
  'std.module.custom.panelAccessBlocked':
      'This panel requires a higher access level.',
  'std.module.custom.action.none': 'Action',
  'std.module.custom.action.manualCommand': 'Manual command',
  'std.module.custom.action.unitStart': 'Start',
  'std.module.custom.action.unitStop': 'Stop',
  'std.module.custom.action.operatorReset': 'Reset',
  'std.module.custom.action.decisionAnswer': 'Answer decision',
  'std.module.custom.action.writeConfig': 'Apply configuration',
  'std.module.background.fit.contain': 'Contain (keep ratio)',
  'std.module.background.fit.cover': 'Cover (keep ratio)',
  'std.module.background.fit.fitWidth': 'Fit width (keep ratio)',
  'std.module.background.fit.fitHeight': 'Fit height (keep ratio)',
  'std.module.background.position.topLeft': 'Top left',
  'std.module.background.position.topCenter': 'Top center',
  'std.module.background.position.topRight': 'Top right',
  'std.module.background.position.centerLeft': 'Center left',
  'std.module.background.position.center': 'Center',
  'std.module.background.position.centerRight': 'Center right',
  'std.module.background.position.bottomLeft': 'Bottom left',
  'std.module.background.position.bottomCenter': 'Bottom center',
  'std.module.background.position.bottomRight': 'Bottom right',
  'std.module.icon.widgets': 'Widgets',
  'std.module.icon.dashboard': 'Dashboard',
  'std.module.icon.tune': 'Adjustments',
  'std.module.icon.monitoring': 'Monitoring',
  'std.module.icon.chart': 'Chart',
  'std.module.icon.information': 'Information',
  'std.module.icon.build': 'Tools',
  'std.module.icon.science': 'Process / lab',
  'std.module.icon.machine': 'Machine',
  'std.module.icon.camera': 'Camera',
  'std.module.icon.scanner': 'Scanner',
  'std.module.icon.contactless': 'RFID / contactless',
  'std.module.icon.checklist': 'Checklist',
  'std.module.icon.guidance': 'Guidance',
  'std.module.icon.image': 'Image',
  'std.module.icon.description': 'Document',
  'std.module.icon.settings': 'Settings',
  'std.module.icon.speed': 'Performance',
  'std.module.icon.electrical': 'Electrical',
  'std.module.editor.exportTitle': 'Export HMI customization',
  'std.module.editor.importTitle': 'Import HMI customization',
  'std.module.editor.importConfirmTitle': 'Merge HMI customization?',
  'std.module.editor.importConfirmBody':
      'Imported tabs, access policies, controls, images, documents, and localized text will update matching items. Target-only customization is preserved. Connection settings are not changed.',
  'std.module.editor.imported': 'HMI customization imported.',
  'std.module.editor.importSummary':
      'Exact modules: {exact} · Remapped: {remapped} · Deferred: {deferred}',
  'std.module.editor.remappedPaths': 'Remapped module paths',
  'std.module.editor.deferredPaths': 'Deferred module profiles',
  'std.module.editor.deferredHelp':
      'These profiles were preserved under their original paths because no unique current module match was safe. They can apply if that module returns or be reconciled in a later import.',
  'std.module.editor.invalidBundle':
      'The selected HMI customization file is invalid.',
  'std.module.motion.actualPosition': 'Actual position',
  'std.module.motion.targetPosition': 'Target position',
  'std.module.motion.velocity': 'Velocity',
  'std.module.motion.positionError': 'Position error',
  'std.module.motion.axisState': 'Axis state',
  'std.module.motion.homed': 'Homed',
  'std.module.motion.moving': 'Moving',
  'std.module.motion.fault': 'Fault',
  'std.module.motion.nonSafetyNotice':
      'Motion controls shown by the standard HMI are not safety functions.',
  'std.module.motion.notPublished': 'No motion facet is published.',
  'std.module.curve.notPublished': 'No curve record is published.',
  'std.module.curve.loading': 'Reading the last curve…',
  'std.module.curve.title': 'Last curve',
  'std.module.curve.legendCurve': 'Measured',
  'std.module.curve.legendEnvelope': 'Envelope',
  'std.module.curve.legendWindowPassed': 'Window passed',
  'std.module.curve.legendWindowFailed': 'Window failed',
  'std.module.curve.samples': '{count} samples shown, {judged} judged',
  'std.module.curve.truncated':
      'Only the first {count} samples are kept; the verdict covers all of them.',
  'std.module.vision.noResult': 'No inspection result',
  'std.module.vision.ok': 'Inspection OK',
  'std.module.vision.ng': 'Inspection NG',
  'std.module.vision.trigger': 'Trigger inspection',
  'std.module.vision.imageUnavailable': 'Inspection image not published',
  'std.module.vision.imagePublicationHelp':
      'Result data remains live. Image and overlay history appears only when the device module publishes that optional data.',
  'std.module.reader.triggers': 'Triggers',
  'std.module.reader.goodReads': 'Good reads',
  'std.module.reader.noReads': 'No reads',
  'std.module.reader.lastResult': 'Last decoded result',
  'std.module.reader.trigger': 'Trigger',
  'std.module.reader.noRead': 'No read',
  'std.module.reader.matchOk': 'Match OK',
  'std.module.reader.linked': 'Linked',
  'std.module.rfid.currentTag': 'Current tag',
  'std.module.rfid.read': 'Read',
  'std.module.rfid.tagPresent': 'Tag present',
  'std.module.rfid.quality': 'Quality',
  'std.module.custom.writeAccepted': 'Configuration write accepted.',
  'std.module.custom.writeRejected': 'Configuration write rejected by PLC.',
  'std.module.custom.actionAccepted': 'Action accepted.',
  'std.module.custom.actionRejected': 'Action rejected by PLC.',
  'std.module.custom.catalogUnavailable':
      'The configured choice is not in the current PLC catalog.',
  'std.module.custom.confirmActionTitle': 'Confirm PLC action',
  'std.module.custom.confirmActionBody': 'Run “{action}”?',
  'std.release.configBlocked': 'Configuration write blocked',
  'std.release.stopBlocked': 'Stop blocked',
  'std.release.resetBlocked': 'Reset blocked',
  'std.guidance.step': 'Step {number} · {name}',
  'std.guidance.acknowledge': 'Acknowledge',
  'std.guidance.forcedNotice':
      'This step is waiting for you. Read the instructions, complete any '
          'decision below, then acknowledge to continue.',
  'std.module.editor.guidanceMode': 'When it opens automatically',
  'std.module.editor.guidanceModeOptional':
      'Optional — the operator can close it and keep working',
  'std.module.editor.guidanceModeForced':
      'Forced — must be acknowledged (decisions, safety confirmations)',
  'std.module.editor.guidanceModeHelp':
      'Use Forced only when the step genuinely waits on the operator, such as '
          'selecting a changeover model or confirming it is safe to open the '
          'doors. Blocking the panel when it was not necessary teaches operators '
          'to dismiss guidance without reading it.',
  'std.moduleType.separator': 'Separator',
  'std.moduleType.separator.name': 'Separator',
  'std.moduleType.separator.description':
      'Separator/stopper releasing carriers one at a time',
  'std.command.separate': 'Separate',
  'std.command.openClose': 'Open / Close',
  'std.error.unsupportedSeparatorCommand': 'Unsupported separator command',
  'std.error.separatorNoCarrierAt': 'No carrier at separator',
  'std.error.separatorCarrierNotCleared': 'Carrier did not clear separator',
  'std.error.separatorCarrierNotArrived':
      'Carrier did not arrive after separator',
  'std.error.separatorSonNotCleared': 'Carrier did not clear downstream sensor',
  'std.error.separatorNotOpenedFb': 'Separator did not report open',
  'std.moduleType.axis': 'Axis',
  'std.moduleType.axis.name': 'Axis',
  'std.moduleType.axis.description': 'Servo axis driven through PLCopen Motion',
  'std.moduleType.visionCamera': 'Vision camera',
  'std.moduleType.visionCamera.name': 'Vision camera',
  'std.moduleType.visionCamera.description':
      'Vision sensor triggered over a line protocol',
  'std.moduleType.codeReader': 'Code reader',
  'std.moduleType.codeReader.name': 'Code reader',
  'std.moduleType.codeReader.description':
      'Barcode/DataMatrix reader triggered over a line protocol',
  'std.moduleType.robot': 'Robot',
  'std.moduleType.robot.name': 'Robot',
  'std.moduleType.robot.description':
      'Robot commanded by position identifiers through its connector',
  'std.command.home': 'Home',
  'std.command.measure': 'Measure',
  'std.command.moveRelative': 'Move relative',
  'std.command.stepPositive': 'Step +',
  'std.command.stepNegative': 'Step -',
  'std.command.set': 'Set',
  'std.command.moveTo': 'Move to',
  'std.config.axisTaughtPosition': 'Taught position',
  'std.config.axisManualStep': 'Manual step',
  'std.command.jogPositive': 'Jog +',
  'std.command.jogNegative': 'Jog −',
  'std.command.robotRunPath': 'Run path',
  'std.command.robotRunPallet': 'Run pallet',
  'std.command.robotMoveTemplate': 'Move by template',
  'std.command.robotMoveFromArea': 'Move from current area',
  'std.command.robotSetTool': 'Select tool',
  'std.command.robotSetFrame': 'Select frame',
  'std.command.robotReconnect': 'Reconnect',
  'std.command.robotRequestMode': 'Request mode',
  'std.command.robotSetPayload': 'Set payload',
  'std.command.robotBrakeTest': 'Brake test',
  'std.command.robotSafeReference': 'Safe reference run',
  'std.error.unsupportedAxisCommand': 'Unsupported axis command',
  'std.error.axisNotBound': 'Axis reference not bound',
  'std.error.axisDriveFault': 'Drive reported a fault',
  'std.error.axisMoveTimeout': 'Move did not complete in time',
  'std.error.robotLinkDown': 'No connection to the robot controller',
  'std.error.robotControllerFault': 'Robot controller reported a fault',
  'std.error.robotPointUnreachable': 'Robot cannot reach the commanded point',
  'std.error.axisJogNotEnabled': 'Jog refused: enabling device not held',
  'std.error.axisTaughtPositionLost':
      'Taught position lost; running on defaults',
  'std.error.axisJogReleased': 'Jog stopped: request no longer received',
  'std.error.robotBusy': 'Robot is still executing the previous command',
  'std.error.robotNotPowered': 'Robot drives are not powered',
  'std.error.robotPathRangeInvalid': 'Path segment range is invalid',
  'std.error.robotNestInvalid': 'Pallet nest number is invalid',
  'std.error.robotJogParamInvalid': 'Jog axis or direction is invalid',
  'std.error.robotMoveTimeout': 'Robot motion did not complete in time',
  'std.error.robotNotReferenced': 'Robot motion before homing',
  'std.error.robotModeNotPermitted':
      'Robot controller mode does not permit this command',
  'std.error.robotProtectiveStop': 'Robot protective stop tripped',
  'std.error.robotSpeedScaleOutOfRange':
      'Robot speed scale outside its configured band',
  'std.error.robotResumeInvalid': 'Robot cannot resume: it moved while held',
  'std.error.unsupportedRobotCommand': 'Unsupported robot command',
  'std.error.robotNoRoute': 'No route between these positions',
  'std.error.robotNoHelpForNest': 'No approach path for this position',
  'std.error.robotConfigurationInvalid':
      'The robot configuration is invalid (speed band, ceilings, default mode or timeouts).',
  'std.error.robotSafetyDropped':
      'The robot safety signal dropped; the robot was stopped and its power switched off.',
  'std.error.robotSafetyNotPermitted':
      'The robot safety signal is not present; power and motion are not requested.',
  'std.error.robotModeNotGranted':
      'The robot controller did not grant the requested operating mode.',
  'std.error.robotModeRequestInvalid': 'The requested operating mode is not a valid mode.',
  'std.error.robotRequestRefused':
      'The robot connector refused the request without giving a reason.',
  'std.error.robotCommandNotOffered':
      'The connected robot controller does not offer this command.',
  'std.error.robotPointNotGiven': 'The command names no point, path or pallet.',
  'std.error.robotPointUnknown':
      'The point, path or pallet is not taught on the robot controller.',
  'std.error.robotRoutineNotPassed':
      'The brake test or safe reference run ended with the controller still asking for it.',
  'std.error.axisTargetOutOfRange': 'Target outside soft limits',
  'std.error.axisNotHomed': 'Move requested before homing',
  // Texts the HMI itself shows.
  'std.common.add': 'Add',
  'std.common.remove': 'Remove',
  'std.common.discard': 'Discard',
  'std.common.copy': 'Copy',
  'std.common.dismiss': 'Dismiss',
  'std.common.default': 'Default',
  'std.common.readOnly': 'read-only',
  'std.access.dataClasses': 'Data classes',
  'std.access.dataClassesHelp':
      'A value in a class needs its class level, or its own higher one.',
  'std.access.write': 'Write',
  'std.access.read': 'Read',
  'std.access.logoutUser': 'Logout {user} ({level})',
  'std.config.dataClass': 'Data class',
  'std.config.set.unreachable': 'The request did not reach the PLC',
  'std.config.set.refused': 'Refused by the PLC',
  'std.config.set.model': 'Model set',
  'std.config.set.station': 'Station set',
  'std.config.set.line': 'Line set',
  'std.config.set.exportRefused': 'Export refused by the PLC',
  'std.config.set.importTitle': 'Import parameter set',
  'std.config.set.importHint': 'Paste an exported set (JSON lines)',
  'std.config.set.imported': 'Parameter set imported',
  'std.config.set.needsLevel': 'Parameter sets require the CONFIG_SET level',
  'std.config.set.newName': 'New set name',
  'std.config.set.saved': 'Parameter set saved',
  'std.config.set.noListing': 'The PLC did not return a set listing.',
  'std.config.set.empty': 'No parameter sets are stored.',
  'std.config.set.values': 'values',
  'std.config.set.clockUnsynchronized': 'clock not synchronized',
  'std.config.set.loadHelp': 'Load (replaces the current values)',
  'std.config.set.loaded': 'Parameter set loaded',
  'std.config.set.deleted': 'Parameter set deleted',
  'std.history.noMatch': 'No matching events',
  'std.release.decisionBlocked': 'Decision answer blocked',
  'std.release.modeChangeBlocked': 'Mode change blocked',
  'std.release.runStyleBlocked': 'Run-style change blocked',
  'std.release.stepBlocked': 'Step blocked',
  'std.release.holdToRunBlocked': 'Hold-to-run blocked',
  'std.release.lampTestBlocked': 'Lamp test blocked',
  'std.release.controlPowerBlocked': 'Control power blocked',
  'std.release.oeeResetBlocked': 'OEE reset blocked',
  'std.release.changeoverBlocked': 'Changeover blocked',
  'std.release.shelveBlocked': 'Shelve blocked',
  'std.release.unshelveBlocked': 'Unshelve blocked',
  'std.release.nowReleased': 'Now released — you can proceed',
  'std.release.bypassable': ' (bypassable)',
  'std.timing.total': 'Total',
  'std.timing.work': 'Work',
  'std.timing.wait': 'Wait',
  'std.timing.waitUpstream': 'Wait ↑ (starved)',
  'std.timing.waitDownstream': 'Wait ↓ (blocked)',
  'std.timing.waitOperator': 'Wait operator',
  'std.timing.waitExternal': 'Wait external',
  'std.timing.step': 'Step',
  'std.timing.name': 'Name',
  'std.timing.start': 'Start',
  'std.timing.duration': 'Duration',
  'std.timing.allFiltered': 'Every time class is filtered out',
  'std.timing.pickCycle': 'Hover or tap a cycle for its split',
  'std.timing.count': 'Count',
  'std.timing.last': 'Last',
  'std.timing.minimum': 'Min',
  'std.timing.average': 'Avg',
  'std.timing.maximum': 'Max',
  'std.timing.stepPareto': 'Step Pareto (Avg, Max marker)',
  'std.health.healthy': 'HEALTHY',
  'std.health.attention': 'ATTENTION',
  'std.health.testing': 'TESTING',
  'std.health.lampTest': 'Lamp test',
  'std.health.signalTower': 'Signal tower',
  'std.clock.unsynchronizedChip': 'TIME UNSYNCHRONIZED',
  'std.safety.ready': 'READY',
  'std.safety.safeState': 'SAFE STATE',
  'std.safety.bridgeActive': 'KEY BRIDGE ACTIVE',
  'std.safety.mutingActive': 'MUTING ACTIVE',
  'std.safety.resetRequired': 'Physical safety reset required',
  'std.power.controlOn': 'Control On',
  'std.power.controlOff': 'Control Off',
  'std.power.rearmRequired': 'Deliberate rearm required',
  'std.power.rearm': 'REARM',
  'std.link.linked': 'Device linked',
  'std.link.lost': 'Link lost',
  'std.link.noHeartbeat': 'No heartbeat',
  'std.link.live': 'Live',
  'std.link.connecting': 'Connecting',
  'std.link.stale': 'Stale',
  'std.link.offline': 'Offline',
  'std.motion.homed': 'HOMED',
  'std.motion.notHomed': 'NOT HOMED',
  'std.nameplate.manufacturer': 'Manufacturer',
  'std.nameplate.product': 'Product',
  'std.nameplate.serial': 'Serial',
  'std.nameplate.year': 'Year',
  'std.nameplate.hardware': 'Hardware',
  'std.nameplate.firmware': 'Firmware',
  'std.nameplate.software': 'Software',
  'std.nameplate.orderCode': 'Order code',
  'std.nameplate.docs': 'Docs',
  'std.shift.title': 'Shifts',
  'std.shift.since': 'since',
  'std.shift.noneClosed': 'No shift has closed yet.',
  'std.shift.from': 'From',
  'std.shift.to': 'To',
  'std.shift.good': 'Good',
  'std.shift.rework': 'Rework',
  'std.shift.boundaryUnsynchronized':
      'Boundary crossed on an unsynchronized clock',
  'std.shift.manualReset': 'Counts were reset by hand during this shift',
  'std.shift.truncated': 'Older shifts are no longer held on the controller.',
  'std.oee.reset': 'Reset OEE (shift start, logged)',
  'std.oee.availability': 'Availability',
  'std.oee.performance': 'Performance',
  'std.oee.quality': 'Quality',
  'std.verdict.rework': 'REWORK',
  'std.notes.videoTooLarge': 'The video is larger than {limit} MiB.',
  'std.notes.recordVideo': 'Record video',
  'std.notes.takePhoto': 'Take photo',
  'std.notes.choosePhoto': 'Choose photo',
  'std.notes.videoLimit': 'Up to {s} s, no sound',
  'std.notes.noteOnFault': 'Note on: {fault}',
  'std.notes.add': 'Add note',
  'std.notes.title': 'Field notes',
  'std.notes.showAll': 'Show all {n}',
  'std.notes.cameraAllowTitle': 'Allow camera on this panel?',
  'std.notes.cameraAllowHelp':
      'Technicians can then take photos and record video for field notes. Follow your plant\'s photo policy: no people, no screens with personal data. Photos can be blurred before they are saved; videos cannot, and are recorded without sound.',
  'std.notes.cameraAllow': 'Allow camera',
  'std.notes.cameraSetting': 'Camera for field notes',
  'std.notes.cameraSettingHelp':
      'Photo and video capture on this panel. Viewing notes never needs it.',
  'std.notes.cameraUnsupported':
      'This platform has no camera support; photos can be chosen from files.',
  'std.notes.storage': 'Media storage on this panel',
  'std.notes.storageUsed': '{used} MiB used of {quota} MiB',
  'std.notes.levels': 'Who may add notes (all panels)',
  'std.notes.levelFault': 'Fault notes',
  'std.notes.levelGuidance': 'Guidance step notes',
  'std.notes.onStep': 'Notes on this step',
  'std.notes.noteOnStep': 'Note on step {step}',
  'std.notes.thisStep': 'This step',
  'std.notes.noneOnStep': 'No notes on this step yet.',
  'std.notes.count': '{n} field note(s)',
  'std.notes.scopeModule': 'This module: {path}',
  'std.notes.scopeType': 'Every module of type {type}',
  'std.notes.none': 'No field notes yet.',
  'std.notes.editText': 'Edit text',
  'std.notes.editDrawing': 'Edit drawing',
  'std.notes.edited': 'edited {when}',
  'std.notes.storeFull':
      'The media store on this panel is full. Ask an administrator to raise the quota or remove old notes.',
  'std.notes.saveFailed': 'The note could not be saved.',
  'std.notes.deleteTitle': 'Delete this note?',
  'std.notes.deleteHelp':
      'The note is hidden at once. Its record and media are kept for 180 days, then removed.',
  'std.notes.saveVideo': 'Save video to file',
  'std.notes.photoUnreadable': 'This photo could not be read.',
  'std.notes.photoAbsent': 'This photo is not on this panel yet.',
  'std.notes.videoAbsent': 'This video is not on this panel yet.',
  'std.notes.videoUnplayable': 'This panel cannot play the video.',
  'std.notes.pause': 'Pause',
  'std.notes.play': 'Play',
  'std.notes.adminOnlyCamera': 'Only an admin can switch the camera on.',
  'std.notes.scope': 'Show this note on',
  'std.notes.textHint': 'What did you find or do?',
  'std.notes.cameraOffAdmin':
      'Camera capture is switched off on this panel. Take photo switches it on.',
  'std.notes.cameraOff':
      'Camera capture is switched off on this panel. An admin can switch it on in Settings.',
  'std.notes.storeNearlyFull':
      'The media store on this panel is over 80 % full.',
  'std.notes.browserMayClear':
      'This browser may clear stored photos and videos.',
  'std.notes.save': 'Save note',
  'std.notes.photoReady': 'Photo ready',
  'std.notes.videoReady': 'Video, {s} s',
  'std.fieldbus.unavailable':
      'No fieldbus diagnostics available on this transport.',
  'std.fieldbus.selectNode': 'Select a node to see its I/O',
  'std.photo.discardTitle': 'Discard this photo?',
  'std.photo.discardHelp': 'The photo and your changes are not saved anywhere.',
  'std.photo.keepEditing': 'Keep editing',
  'std.photo.textLabel': 'Text label',
  'std.photo.select': 'Select',
  'std.photo.pen': 'Pen',
  'std.photo.arrow': 'Arrow',
  'std.photo.text': 'Text',
  'std.photo.crop': 'Crop',
  'std.photo.blur': 'Blur',
  'std.photo.pixelate': 'Pixelate',
  'std.photo.edit': 'Edit photo',
  'std.photo.rotate': 'Rotate',
  'std.photo.redactHelp':
      'Blur or pixelate faces and screens before saving. Blur, pixelate and crop are permanent once saved.',
  'std.photo.saveFailed': 'The photo could not be saved: {reason}',
  'std.photo.applyCrop': 'Apply crop',
  'std.photo.openFailed': 'The photo could not be opened: {reason}',
  'std.photo.brushSize': 'Brush size',
  'std.photo.tapItem': 'Tap a drawn item to move, resize or turn it.',
  'std.mode.blockedWhy': 'Mode change blocked — tap to see why',
  'std.mode.select': 'Select mode',
  'std.mode.changeTitle': 'Change mode?',
  'std.mode.finishSwitch': 'Finish & switch',
  'std.mode.interruptSwitch': 'Interrupt & switch',
  'std.mode.stepOn': 'Step mode ON — tap to run continuous',
  'std.mode.stepEnable': 'Enable step-by-step',
  'std.mode.holdToRun': 'Hold to run (non-safety)',
  'std.mode.stopping': 'Stopping — finishing sequence',
  'std.mode.stop': 'Stop (finish sequence safely)',
  'std.mode.notReleased': 'Not released — tap to see why',
  'std.mode.run': 'Run mode',
  'std.module.selectModule': 'Select a module',
  'std.module.blockedManualReset':
      'Blocked — a manual-reset event awaits operator intervention (8.3)',
  'std.manual.unitNotManual': 'Unit not in MANUAL',
  'std.manual.access': 'MANUAL access',
  'std.manual.routed':
      'Routed through the module — interlocks still apply (§7.6.1).',
  'std.changeover.controlsNote':
      'Sequence and mode controls are in the mode bar.',
  'std.changeover.action': 'Changeover',
  'std.changeover.title': 'Changeover — set model',
  'std.changeover.modelCode': 'Model code',
  'std.changeover.start': 'Start changeover',
  'std.alarm.shelved': 'SHELVED',
  'std.alarm.awaitingReset': 'awaiting reset',
  'std.alarm.closed': 'closed',
  'std.alarm.unshelve': 'Unshelve (restore annunciation)',
  'std.alarm.shelve': 'Shelve annunciation (§8.10, logged; control unaffected)',
  'std.alarm.notShelvable': 'Not shelvable — rationalize first (§8.10)',
  'std.alarm.notShelvableWhy':
      'Not shelvable: this reason has no rationalization record or is flagged non-shelvable (§8.10). Safety alarms are never shelvable.',
  'std.alarm.shelvedDone':
      'Shelved 30 min (logged). Control is unaffected — a blocking alarm still blocks.',
  'std.alarm.shelveRefused': 'Shelve refused by the PLC',
  'std.alarm.showAllActive': 'Show all active messages',
  'std.step.starved': 'STARVED',
  'std.step.blocked': 'BLOCKED',
  'std.nav.showModules': 'Show modules',
  'std.nav.showFieldbus': 'Show fieldbus',
  'std.config.set.lineTooLong':
      'Line {line} is longer than the PLC accepts ({maximum})',
  'std.config.set.loadConfirm':
      'Load "{name}"? Every value it carries replaces the current one; if any is refused, nothing changes.',
  'std.config.set.deleteConfirm': 'Delete "{name}"?',
  'std.timing.cycle': 'Cycle #{number}',
  'std.timing.filteredOne':
      'Filtered out {names} — {hidden} in {steps}; the cycle without it is {rest}',
  'std.timing.filteredMany':
      'Filtered out {names} — {hidden} in {steps}; the cycle without them is {rest}',
  'std.timing.oneStep': '1 step',
  'std.timing.steps': '{count} steps',
  'std.timing.trend': 'Cycle-time trend ({count} cycles)',
  'std.timing.best': 'best {time}',
  'std.timing.totalOf': 'total {time}',
  'std.timing.workOf': 'work {time}',
  'std.timing.command': 'Command timing — {module}',
  'std.health.task': 'Task {value} µs',
  'std.health.jitter': 'Jitter {value} µs',
  'std.health.cpu': 'CPU {value}%',
  'std.health.memory': 'Memory {value} MB',
  'std.safety.zones': 'Zones {mask}',
  'std.power.domain': 'Shared control domain {domain} · affects {units}',
  'std.power.thisUnit': 'this Unit',
  'std.power.safetyPermitted': 'safety permitted',
  'std.power.safetyWithheld': 'safety withheld',
  'std.power.busHealthy': 'bus healthy',
  'std.power.busFault': 'bus fault',
  'std.link.lastSeen': 'Last seen {time}',
  'std.link.justNow': 'just now',
  'std.link.secondsAgo': '{seconds}s ago',
  'std.motion.actual': 'Actual {value}',
  'std.motion.target': 'Target {value}',
  'std.part.title': 'Part {uid}',
  'std.part.none': '(none)',
  'std.nameplate.documentation': 'Documentation: {url}',
  'std.fieldbus.noChannels': 'No channels (coupler/master)',
  'std.fieldbus.linkDown': 'LINK DOWN',
  'std.fieldbus.forced': 'FORCED',
  'std.fieldbus.badQuality': 'BAD QUALITY',
  'std.mode.confirmGraceful':
      'A sequence is running. It will finish the current cycle, then switch to {mode}.',
  'std.mode.confirmImmediate':
      'A sequence is running. It will be interrupted immediately, then switch to {mode}.',
  'std.unit.modelChip': 'Model {value}',
  'std.unit.modeChip': 'Mode {value}',
  'std.counter.good': 'Good {count}',
  'std.counter.nok': 'NOK {count}',
  'std.counter.rework': 'Rework {count}',
  'std.counter.cycle': 'Cycle {time} (best {best})',
  'std.photo.color.red': 'Red',
  'std.photo.color.orange': 'Orange',
  'std.photo.color.yellow': 'Yellow',
  'std.photo.color.green': 'Green',
  'std.photo.color.blue': 'Blue',
  'std.photo.color.white': 'White',
  'std.photo.color.black': 'Black',
  'std.photo.width.thin': 'Thin',
  'std.photo.width.medium': 'Medium',
  'std.photo.width.thick': 'Thick',
  'std.severity.high': 'high',
  'std.severity.medium': 'medium',
  'std.severity.low': 'low',
  'std.resetClass.autoReset': 'autoReset',
  'std.resetClass.manualReset': 'manualReset',
  'std.channelDir.input': 'input',
  'std.channelDir.output': 'output',
  'std.channelKind.digital': 'digital',
  'std.channelKind.analog': 'analog',
  'std.safetyDevice.none': 'none',
  'std.safetyDevice.estop': 'estop',
  'std.safetyDevice.guardDoor': 'guardDoor',
  'std.safetyDevice.lightCurtain': 'lightCurtain',
  'std.safetyDevice.safetyScanner': 'safetyScanner',
  'std.safetyDevice.safetyMat': 'safetyMat',
  'std.safetyDevice.enableSwitch': 'enableSwitch',
  'std.safetyDevice.safetyValve': 'safetyValve',
  'std.safetyDevice.safeDrive': 'safeDrive',
  'std.safetyDevice.safetySensor': 'safetySensor',
  'std.safetyDevice.other': 'other',
  'std.safetyDevice.twoHandControl': 'twoHandControl',
  'std.safetyState.unavailable': 'unavailable',
  'std.safetyState.safeState': 'safeState',
  'std.safetyState.ready': 'ready',
  'std.safetyState.demand': 'demand',
  'std.safetyState.resetRequired': 'resetRequired',
  'std.safetyState.fault': 'fault',
  'std.powerGroup.control': 'control',
  'std.powerGroup.valveZone': 'valveZone',
  'std.powerGroup.driveGroup': 'driveGroup',
  'std.powerGroup.heater': 'heater',
  'std.powerGroup.processEnergy': 'processEnergy',
  'std.powerGroup.auxiliary': 'auxiliary',
  'std.powerState.off': 'off',
  'std.powerState.energizing': 'energizing',
  'std.powerState.on': 'on',
  'std.powerState.deenergizing': 'deenergizing',
  'std.powerState.tripped': 'tripped',
  'std.powerState.fault': 'fault',
  'std.machineState.producing': 'PRODUCING',
  'std.machineState.idle': 'IDLE',
  'std.machineState.blocked': 'BLOCKED',
  'std.machineState.starved': 'STARVED',
  'std.machineState.down': 'DOWN',
  'std.machineState.changeover': 'CHANGEOVER',
  'std.machineState.stopped': 'STOPPED',
  'std.timing.showAll': 'Show all',
  'std.timing.filterOut': 'Filter out of the chart',
  'std.timing.addBack': 'Add to the chart',
  'std.nav.expandMenu': 'Expand menu',
  'std.nav.collapseMenu': 'Collapse menu',
  'std.nav.allStations': 'All stations',
  'std.access.requires': 'Requires {level}',
  'std.accessLevel.none': 'none',
  'std.accessLevel.operator': 'operator',
  'std.accessLevel.technician': 'technician',
  'std.accessLevel.engineer': 'engineer',
  'std.accessLevel.admin': 'admin',
};

const standardSpanish = <String, String>{
  // Emitted by the Siemens binding.
  'std.config.cylinderTimeout': 'Tiempo límite de movimiento del cilindro',
  'std.engineering.registerFull':
      'El registro de puesta en marcha está lleno; falta una entrada en la lista.',
  'std.error.configRestoreUnacknowledged':
      'Los datos de configuración restaurados no se han confirmado.',
  'std.error.partRecordRejected': 'Se rechazó el registro de la pieza.',
  'std.error.partRecordTableFull':
      'La tabla de registros de la pieza está llena.',
  'std.error.permissiveNotMet': 'No se cumple una condición requerida.',
  'std.event.childModeUnsupported':
      'Un módulo hijo no admite el modo solicitado.',
  'std.event.configSetApplied': 'Conjunto de parámetros aplicado.',
  'std.release.commandOwned':
      'El módulo está ejecutando un comando de su módulo padre.',
  'std.release.decisionInterlock':
      'Esta opción está bloqueada por un enclavamiento.',
  'std.release.manualHierarchyBusy': 'Un módulo padre o hijo está ocupado.',
  'std.config.cylinder.moveTimeout': 'Tiempo límite de movimiento del cilindro',
  'std.clock.qualityUnavailable': 'CALIDAD DEL RELOJ NO DISPONIBLE',
  'std.clock.qualityUnavailable.note':
      'El controlador no ha proporcionado una calidad verificada de sincronización del reloj.',
  'std.clock.synchronized.note':
      'El controlador informa que la hora de la estación está sincronizada.',
  'std.clock.unsynchronized.note':
      'El controlador informa que el reloj no está sincronizado. Revise la fuente de hora de la estación.',
  'std.config.shift.5.start':
      'Inicio del turno 5 (minutos tras medianoche, -1 = sin uso)',
  'std.config.shift.5.duration': 'Duración del turno 5',
  'std.config.shift.5.days': 'Días activos del turno 5',
  'std.shift.productionTarget': 'Objetivo de producción (piezas buenas)',
  'std.shift.targetAchievement': 'Objetivo alcanzado',
  'std.shift.productionProgress':
      '{good} / {target} piezas buenas · {percent}%',
  'std.shift.targetUnset':
      'No hay objetivo de producción configurado para este turno.',
  'std.config.shift.1.target':
      'Objetivo de producción del turno 1 (piezas buenas, 0 = sin definir)',
  'std.config.shift.2.target':
      'Objetivo de producción del turno 2 (piezas buenas, 0 = sin definir)',
  'std.config.shift.3.target':
      'Objetivo de producción del turno 3 (piezas buenas, 0 = sin definir)',
  'std.config.shift.4.target':
      'Objetivo de producción del turno 4 (piezas buenas, 0 = sin definir)',
  'std.config.shift.5.target':
      'Objetivo de producción del turno 5 (piezas buenas, 0 = sin definir)',
  'std.profile.line': 'Línea',
  'std.error.shiftCalendarInvalid':
      'Calendario rechazado: revise los límites y los turnos superpuestos.',
  'std.config.shift.1.duration': 'Duración del turno 1',
  'std.config.shift.2.duration': 'Duración del turno 2',
  'std.config.shift.3.duration': 'Duración del turno 3',
  'std.config.shift.4.duration': 'Duración del turno 4',
  'std.config.shift.1.days': 'Días activos del turno 1',
  'std.config.shift.2.days': 'Días activos del turno 2',
  'std.config.shift.3.days': 'Días activos del turno 3',
  'std.config.shift.4.days': 'Días activos del turno 4',
  'std.weekday.mon': 'Lun', 'std.weekday.tue': 'Mar', 'std.weekday.wed': 'Mié',
  'std.weekday.thu': 'Jue', 'std.weekday.fri': 'Vie', 'std.weekday.sat': 'Sáb',
  'std.weekday.sun': 'Dom',
  'std.shift.unscheduled': 'Sin programación',
  'std.shift.runTime': 'Tiempo en marcha',
  'std.shift.downTime': 'Tiempo detenido',
  'std.shift.idleTime': 'Tiempo inactivo',
  'std.shift.endsAt': 'Próximo límite: {time}',
  'std.shift.calendarPending':
      'Los cambios se aplican en el próximo límite de turno.',
  'std.shift.clockQuality': 'La calidad del reloj de turno no está verificada.',
  'std.shift.elapsedRemaining':
      'Transcurrido {elapsed} min · restante {remaining} min',
  'std.config.model.new': 'Nuevo modelo',
  'std.config.model.create': 'Crear',
  'std.config.model.copyNote':
      'Crea una copia inactiva. Edite sus valores y luego use Cambio de modelo para activarla.',
  'std.config.model.code': 'Código del nuevo modelo',
  'std.config.model.source': 'Copiar valores de',
  'std.config.model.uniqueCode':
      'Introduzca un código único (1–80 caracteres, sin espacios).',
  'std.config.model.fromSet': 'Crear modelo desde conjunto',
  'std.config.model.plural': 'modelos',
  'std.config.export.current': 'Exportar valores actuales',
  'std.config.export.download': 'Descargar archivo',
  'std.config.export.failed': 'Falló la exportación del archivo',
  'std.timing.shown': 'Visible',
  'std.timing.filteredAxis': 'Eje de tiempo filtrado — tiempo oculto excluido',
  'std.timing.originalStart': 'Inicio en el ciclo original: {seconds}',
  'std.model.notSelected': 'Sin modelo seleccionado',
  'std.common.cancel': 'Cancelar',
  'std.common.save': 'Guardar',
  'std.common.apply': 'Aplicar',
  'std.common.confirm': 'Confirmar',
  'std.common.import': 'Importar',
  'std.common.export': 'Exportar',
  'std.common.delete': 'Eliminar',
  'std.common.edit': 'Editar',
  'std.common.moveUp': 'Mover arriba',
  'std.common.moveDown': 'Mover abajo',
  'std.common.undo': 'Deshacer',
  'std.common.redo': 'Rehacer',
  'std.common.close': 'Cerrar',
  'std.common.none': 'Ninguno',
  'std.common.language': 'Idioma',
  'std.common.standard': 'Estándar',
  'std.common.project': 'Proyecto',
  'std.connection.title': 'Conectar Fraktal HMI',
  'std.connection.step':
      'Paso 4 de 5 · Configure el punto de conexión del PLC o gateway.',
  'std.connection.type': 'Tipo de conexión',
  'std.connection.gateway': 'PLC / gateway',
  'std.connection.simulation': 'Simulación integrada',
  'std.connection.endpoint': 'Dirección del PLC o gateway',
  'std.connection.saveConnect': 'Guardar y conectar',
  'std.connection.endpointInvalid': 'Introduzca una URI de destino completa.',
  'std.connection.schemeInvalid':
      'Use ws, wss, http, https, opc.tcp, ads, s7web o cip.',
  'std.connection.s7webInvalid':
      'Un destino s7web es s7web://<dirección de la CPU>?pin=<huella SHA-256 del certificado del servidor web de la CPU>; batch (1-200) y roots son opcionales.',
  'std.connection.s7webNative':
      'Un navegador no puede conectarse directamente a una CPU Siemens; use la dirección del gateway Fraktal.',
  'std.connection.s7webHelp':
      'S7 Web API (Siemens nativo, sin gateway): s7web://<dirección de la CPU>?pin=<huella>. El pin es la huella SHA-256 del certificado del servidor web de la CPU registrada en la puesta en marcha; cualquier otro certificado se rechaza. Introduzca abajo el usuario web de la CPU y su contraseña; solo se guardan en memoria salvo que elija recordarlos. Un panel desatendido puede proporcionarlos en FRAKTAL_TIA_WEB_USER y FRAKTAL_TIA_WEB_PASSWORD.',
  'std.connection.s7webUser': 'Usuario web de la CPU',
  'std.connection.s7webPassword': 'Contraseña web de la CPU',
  'std.connection.s7webLoginTitle': 'Se requiere el inicio de sesión web de la CPU',
  'std.connection.s7webLoginHelp':
      'Solo en memoria: vuelva a introducirlo tras reiniciar la HMI. El acceso del operador es el inicio de sesión del PLC dentro de la HMI.',
  'std.connection.s7webLoginHelpRemember':
      'Solo en memoria salvo que se recuerde: un inicio de sesión recordado se guarda en el almacén protegido de este equipo para su cuenta de usuario (DPAPI de Windows, llavero de Linux, Android Keystore, llavero de iOS) e inicia sesión automáticamente al arrancar la HMI; desmarque para olvidarlo. El acceso del operador es el inicio de sesión del PLC dentro de la HMI.',
  'std.connection.s7webRemember': 'Recordar en este dispositivo e iniciar sesión automáticamente',
  'std.connection.s7webLoginRejected': 'La CPU rechazó este usuario o contraseña.',
  'std.connection.s7webLoginMissing': 'Introduzca el usuario web de la CPU y su contraseña.',
  'std.connection.s7webLoginConnect': 'Iniciar sesión y conectar',
  'std.connection.adsNetIdInvalid':
      'Un AmsNetId de ADS tiene seis partes, p. ej. ads://5.1.2.3.1.1:851.',
  'std.connection.adsHelp':
      'ADS (TwinCAT nativo): ads://<AmsNetId>:<puerto>. El AmsNetId es el identificador local/destino de seis partes del diálogo «Choose Target System» de TwinCAT (p. ej. 5.1.2.3.1.1); el puerto es el runtime del PLC: 851 para el primero, 852/853/… para los siguientes.',
  'std.connection.connecting': 'Conectando al PLC…',
  'std.connection.loading': 'Cargando configuración de conexión…',
  'std.connection.edit': 'Editar configuración de conexión',
  'std.connection.transportHelp':
      'La conexión externa requiere un adaptador OPC UA o gateway Web desplegado; una dirección IP o el ping no son una conexión de datos del PLC.',
  'std.connection.startFailed':
      'No se pudo iniciar la conexión. Corrija la configuración e intente de nuevo.',
  'std.connection.stateConnecting': 'Estado del transporte: conectando',
  'std.connection.stateLive': 'Estado del transporte: conectado',
  'std.connection.stateStale': 'Estado del transporte: datos obsoletos',
  'std.connection.stateDown': 'Estado del transporte: sin conexión',
  'std.camera.noMp4':
      'Este navegador no puede grabar vídeo MP4. Haga una foto o grabe el vídeo en Chrome o Edge.',
  'std.camera.notFound': 'No se encontró ninguna cámara en este panel.',
  'std.languages.firstTitle': 'Seleccionar idiomas de la HMI',
  'std.languages.firstHelp':
      'Paso 1 de 5 · Habilite los idiomas disponibles. El idioma detectado queda seleccionado por defecto.',
  'std.languages.active': 'Idioma inicial',
  'std.languages.continue': 'Continuar',
  'std.languages.settings': 'Configuración de idiomas',
  'std.languages.catalogHelp':
      'Importe o exporte un CSV por idioma y ámbito. Las claves estándar y de proyecto permanecen separadas. Un idioma sin textos incluidos en Fraktal puede seleccionarse cuando se importa su archivo: expórtelo, tradúzcalo e impórtelo.',
  'std.languages.standardCatalog': 'Archivo de idioma estándar',
  'std.languages.projectCatalog': 'Archivo de idioma del proyecto',
  'std.units.selectTitle': 'Seleccionar módulos Unit',
  'std.units.selectHelp':
      'Paso 5 de 5 · Elija los Unit raíz que esta HMI puede mostrar y comandar.',
  'std.units.selectOne': 'Seleccione al menos un Unit.',
  'std.units.save': 'Guardar asignación',
  'std.login.title': 'Iniciar sesión',
  'std.login.user': 'Usuario',
  'std.login.pin': 'PIN',
  'std.login.success': 'Sesión iniciada',
  'std.login.failed': 'Inicio de sesión fallido',
  'std.login.failedDetail':
      'No se pudo iniciar sesión. Verifique el usuario y el PIN e inténtelo de nuevo.',
  'std.login.required': 'Ingrese el usuario y el PIN.',
  'std.login.unavailable':
      'El PLC no completó la solicitud de inicio de sesión. Verifique la conexión e inténtelo de nuevo.',
  'std.login.noStation': 'No hay ninguna estación conectada para iniciar sesión.',
  'std.nav.modules': 'Módulos',
  'std.nav.fieldbus': 'Bus de campo',
  'std.interlock.areaSafe': 'Área segura',
  'std.audit.decisionRequested': 'Se solicitó una decisión del operador.',
  'std.audit.decisionAnswerRejected':
      'Respuesta rechazada: no corresponde a la solicitud abierta.',
  'std.audit.decisionInvalidRejected':
      'Respuesta rechazada: la opción elegida no figura en la solicitud.',
  'std.audit.decisionOverlapRejected':
      'Solicitud rechazada: ya hay otra decisión pendiente.',
  'std.audit.decisionOperatorResolved': 'Decisión respondida por el operador.',
  'std.audit.decisionTimeoutResolved':
      'La decisión expiró; se aplicó el valor seguro configurado.',
  'std.audit.decisionWithdrawn':
      'La secuencia retiró la decisión antes de recibir respuesta.',
  'std.audit.localResetRequested': 'Se solicitó un reinicio en la máquina.',
  'std.error.invalidDecisionRequest':
      'La secuencia pidió una decisión que no definió. Revise el paso.',
  'std.error.hostEventRejected':
      'El host rechazó este registro. Revise el enlace MES y reinicie.',
  'std.error.nokLimitReached':
      'Demasiadas piezas NOK. La estación se detiene al final de su ciclo; busque la causa y reinicie.',
  'std.error.nokReasonRequired':
      'Un resultado NOK necesita un motivo antes de poder registrarse.',
  'std.error.parallelBranchOutOfRange':
      'El número de rama paralela está fuera del rango admitido por esta cadena.',
  'std.error.partCarrierReadFailed':
      'No se pudo leer el portador de pieza. Revise el lector y el portador, luego reinicie.',
  'std.error.partCarrierWriteFailed':
      'No se pudo escribir el resultado en el portador. Revise el portador y reinicie.',
  'std.maintenance.cycleTimeDegraded':
      'El tiempo de ciclo superó su banda configurada. La producción continúa.',
  'std.system.taskOverrun':
      'La tarea de control excedió su ciclo. Reduzca la carga antes de reiniciar.',
  'std.system.taskJitterHigh':
      'La temporización de la tarea es inestable. Los resultados por tiempo pueden ser menos fiables.',
  'std.system.cpuLoadHigh':
      'La carga de CPU del controlador es alta y sostenida.',
  'std.system.memoryLow':
      'Memoria baja en el controlador. Detenga los consumidores no esenciales.',
  'std.system.storageHealthLow':
      'El almacenamiento del controlador se está degradando. Prevea su reemplazo.',
  'std.system.ipcTemperatureHigh':
      'Temperatura alta del controlador. Revise refrigeración, filtros y ventiladores.',
  'std.system.ipcFanFault':
      'Falló un ventilador del controlador. Revise la refrigeración del armario.',
  'std.system.fieldbusMasterFault':
      'El maestro de bus de campo está en fallo. Los dispositivos no son fiables.',
  'std.system.dcSyncLost':
      'Se perdió la sincronización de reloj distribuido. El movimiento sincronizado puede desviarse.',
  'std.system.timeSyncLost':
      'Se perdió la sincronización horaria. No se pueden comparar tiempos entre sistemas.',
  'std.system.controllerMetricsUnavailable':
      'Las métricas de salud del controlador no están disponibles en este destino.',
  'std.system.controllerMaintenanceDemanded':
      'El controlador solicita mantenimiento. Un forzado activo desde la herramienta de ingeniería es una de las causas.',
  'std.fieldbus.openModule': 'Abrir el módulo propietario',
  'std.io.inputs': 'Entradas',
  'std.io.outputs': 'Salidas',
  'std.io.input': 'Entrada',
  'std.io.output': 'Salida',
  'std.io.on': 'ACTIVA',
  'std.io.off': 'INACTIVA',
  'std.io.unavailable': 'Calidad de E/S no disponible',
  'std.io.noAssignedSignals': 'No hay señales de E/S asignadas a este módulo.',
  'std.io.forced': 'FORZADA',
  'std.fieldbus.loading': 'Cargando topología de bus de campo…',
  'std.config.durability.banner':
      'La configuración no está guardada de forma segura.',
  'std.config.durability.failed':
      'se aceptó un ajuste pero no pudo escribirse en el almacenamiento '
          'permanente, por lo que se perderá en el próximo reinicio.',
  'std.config.durability.restoreLost':
      'los ajustes guardados no pudieron leerse al arrancar y se están usando '
          'los valores por defecto',
  'std.config.durability.blocksStart':
      'Esta estación no arrancará hasta que se acepte la pérdida.',
  'std.config.durability.acknowledge': 'Aceptar los ajustes perdidos',
  'std.condition.sequenceAdvance': 'Avance de secuencia del operador',
  'std.audit.configCaptured': 'Configuración capturada de la máquina',
  'std.audit.configWritten': 'Valor de configuración escrito',
  'std.audit.configValue': 'Valor de configuración guardado',
  'std.audit.reasonRecordRefused':
      'Se rechazó un motivo del proyecto al arrancar',
  'std.engineering.banner':
      'Compilación de puesta en marcha: esta estación no ejecuta su software de producción.',
  'std.engineering.short': 'Compilación de puesta en marcha',
  'std.engineering.outputForcing':
      'Forzado de salidas habilitado: las salidas de bus de campo pueden accionarse a mano desde el HMI.',
  'std.engineering.simulation':
      'Controlador de simulación activo: las salidas físicas se mantienen desactivadas mientras se simula la planta.',
  'std.engineering.controlCircuitUnconfirmed':
      'Mapeo del circuito de mando sin confirmar: las bobinas de mando se mantienen desactivadas en cada ciclo.',
  'std.engineering.jogEnableDeviceNotRequired':
      'Movimiento manual sin un dispositivo de habilitación calificado para seguridad.',
  'std.config.axisJogRequiresEnable':
      'El jog requiere un dispositivo de habilitación',
  'std.fieldbus.forceTitle': 'Forzar salida',
  'std.fieldbus.forceWhy':
      'Este control existe solo porque hay una puerta de puesta en marcha activa (Core §7.5); una compilación de producción no ofrece forzado alguno.',
  'std.fieldbus.forceScope':
      'El forzado se aplica solo mientras esta unidad está inactiva en MANUAL. Arrancarla, o salir de MANUAL, retira de inmediato todos los forzados: el módulo conserva sus salidas y sus enclavamientos en todo momento.',
  'std.fieldbus.forceValue': 'Valor forzado',
  'std.fieldbus.forceInvalid': 'Introduzca un número, por ejemplo 12.5 o -3.',
  'std.fieldbus.forceApply': 'Forzar',
  'std.fieldbus.forceClear': 'Quitar forzado',
  'std.fieldbus.forceApplied': 'Canal forzado (registrado)',
  'std.fieldbus.forceCleared': 'Forzado retirado',
  'std.fieldbus.forceDenied': 'Denegado: el PLC rechazó este forzado',
  'std.fieldbus.forceNoRoot':
      'El canal no tiene raíz propietaria; el forzado está deshabilitado.',
  'std.fieldbus.forceBlocked': 'Forzado de canal bloqueado',
  'std.fieldbus.forceWhyBlocked': '¿Por qué no puedo forzar esto?',
  'std.nav.overview': 'Vista general',
  'std.nav.more': 'Más',
  'std.nav.language': 'Cambiar idioma',
  'std.nav.languageSettings': 'Gestionar catálogos de idioma',
  'std.theme.lightBlue': 'Azul claro',
  'std.theme.cyan': 'Cian',
  'std.theme.teal': 'Verde azulado',
  'std.theme.indigo': 'Índigo',
  'std.theme.slate': 'Pizarra',
  'std.theme.amber': 'Ámbar',
  'std.theme.darkBlue': 'Azul oscuro',
  'std.theme.darkCyan': 'Cian oscuro',
  'std.theme.darkTeal': 'Verde azulado oscuro',
  'std.theme.graphite': 'Grafito',
  'std.theme.darkSlate': 'Pizarra oscura',
  'std.theme.oledBlack': 'Negro OLED',
  'std.theme.highContrastLight': 'Alto contraste claro',
  'std.theme.highContrastDark': 'Alto contraste oscuro',
  'std.theme.neonCyan': 'Neón cian',
  'std.theme.neonViolet': 'Neón violeta',
  'std.theme.glassPearl': 'Cristal perla',
  'std.theme.glassMidnight': 'Cristal medianoche',
  'std.theme.aetherBlueprint': 'Plano etéreo',
  'std.theme.vitalProtocol': 'Protocolo vital',
  'std.theme.copperPatina': 'Pátina de cobre',
  'std.theme.foldedSand': 'Arena plegada',
  'std.theme.ivoryTeal': 'Marfil y turquesa',
  'std.theme.cloudLavender': 'Nube lavanda',
  'std.theme.cloudMint': 'Nube menta',
  'std.theme.coralDusk': 'Atardecer coral',
  'std.theme.midnightConsole': 'Consola nocturna',
  'std.theme.processGrey': 'Gris de proceso',
  'std.theme.processGreyDark': 'Gris de proceso oscuro',
  'std.theme.isa101Badge': 'ISA-101',
  'std.theme.group.standard': 'Estándar industrial',
  'std.theme.group.standardHelp':
      'Colores planos y convencionales; el color se reserva para el estado. ISA-101 marca los temas grises de alto rendimiento.',
  'std.theme.group.modern': 'Modernos',
  'std.theme.industrialStrip': 'Franja industrial',
  'std.theme.group.inspired': 'Inspirados en la industria',
  'std.theme.group.inspiredHelp':
      'Temas inspirados en interfaces industriales conocidas.',
  'std.theme.group.modernHelp':
      'Materiales decorativos: brillo, vidrio, cuadrícula de dibujo, papel y reflejos.',
  'std.settings.title': 'Ajustes',
  'std.settings.appearance': 'Apariencia',
  'std.settings.language': 'Idioma',
  'std.settings.touch': 'Táctil',
  'std.settings.controlSize': 'Tamaño de controles',
  'std.settings.sizeCompact': 'Compacto',
  'std.settings.sizeMedium': 'Medio',
  'std.settings.sizeLarge': 'Grande',
  'std.settings.sizeHelp':
      'Aumenta botones, filas del árbol, la barra de comandos y el teclado en pantalla. Use un tamaño mayor en paneles de alta resolución o para operación con guantes.',
  'std.access.setupTitle': 'Acceso y permisos',
  'std.access.setupHelp':
      'Paso 3 de 5 · Defina el nivel mínimo exigido EN ESTE panel. El PLC mantiene sus propias reglas y vuelve a comprobar cada petición, por lo que esto solo puede hacer el panel más estricto, nunca más permisivo.',
  'std.access.editHelp':
      'Nivel mínimo para comandos manuales, borrar fallos, apariencia y cerrar la HMI.',
  'std.access.panelSetupTitle': 'Restricciones de acceso del panel',
  'std.access.panelEditHelp':
      'Restricciones adicionales que solo se aplican en este panel HMI.',
  'std.accessPolicy.title': 'Política de acceso del PLC',
  'std.accessPolicy.help':
      'Nivel mínimo para cada acción de máquina en esta unidad raíz. El PLC almacena y aplica esta política.',
  'std.accessPolicy.tileHelp':
      'Editar la política persistente y autoritativa del PLC para la unidad raíz seleccionada.',
  'std.accessPolicy.deniedHelp':
      'La sesión actual no cumple el umbral del PLC para editar la política.',
  'std.accessPolicy.openWarning':
      'Todas las acciones están abiertas. Configure umbrales explícitos antes del uso en producción.',
  'std.accessPolicy.timeoutMinutes': 'Tiempo de inactividad (minutos)',
  'std.accessPolicy.timeoutHelp':
      '0 desactiva el cierre automático de sesión. Máximo: 10080 minutos (7 días).',
  'std.accessPolicy.timeoutInvalid':
      'Ingrese un tiempo de inactividad entre 0 y 10080 minutos.',
  'std.accessPolicy.selfLockout':
      'Inicie sesión con el nuevo nivel antes de elevar el umbral de la política.',
  'std.accessPolicy.rejected':
      'El PLC rechazó un cambio. Los campos aceptados antes permanecen aplicados; actualice y revise la política.',
  'std.accessPolicy.blocked': 'Edición de política del PLC bloqueada',
  'std.gatedAction.dataRead': 'Lectura de datos',
  'std.gatedAction.dataWrite': 'Escritura de configuración y datos',
  'std.gatedAction.manual': 'Comandos manuales y forzado de canal',
  'std.gatedAction.changeover': 'Cambio de modelo',
  'std.gatedAction.modeChange': 'Cambio de modo',
  'std.gatedAction.startStop': 'Inicio, parada y decisiones',
  'std.gatedAction.alarmHistory': 'Historial de alarmas',
  'std.gatedAction.alarmReset': 'Reinicio de alarmas',
  'std.gatedAction.accessPolicy': 'Edición de política de acceso',
  'std.gatedAction.alarmShelve': 'Inhibición de alarmas',
  'std.gatedAction.powerControl': 'Potencia de control',
  'std.gatedAction.configSet': 'Juegos de parámetros',
  'std.config.airPressure.conflictTime': 'Cualificación de conflicto',
  'std.access.machineActions': 'Acciones de máquina',
  'std.access.panelActions': 'Acciones del panel',
  'std.access.plcStillDecides':
      'El PLC siempre decide al final. Un nivel aquí es un requisito adicional sobre la política del PLC: puede restringir, pero nunca conceder.',
  'std.access.noneOrPlc': 'Sin requisito adicional (usar política del PLC)',
  'std.access.manualMinLevel': 'Nivel mínimo para comandos manuales',
  'std.access.manualMinLevelHelp':
      'Comandos manuales de módulo y forzado de canales. Mueven equipo directamente.',
  'std.access.alarmResetMinLevel': 'Nivel mínimo para borrar fallos',
  'std.access.alarmResetMinLevelHelp':
      'Reinicio del operador, por módulo y para todo el panel. Borrar un fallo enclavado debería seguir a revisar por qué saltó.',
  'std.access.themeMinLevelHelp':
      'Tema y tamaño de controles. Es estético, por lo que suele dejarse abierto.',
  'std.access.closeAppMinLevelHelp':
      'Cerrar elimina la vista del proceso en este panel, por lo que suele restringirse.',
  'std.appearance.title': 'Apariencia',
  'std.appearance.help':
      'Paso 2 de 5 · Elija el tema y el tamaño de los controles según la pantalla física que tiene delante: un armario con sol necesita alto contraste y una pantalla densa necesita objetivos más grandes.',
  'std.appearance.editHelp': 'Tema y tamaño de controles de este panel.',
  'std.settings.logo': 'Logotipo de la barra superior',
  'std.settings.logoHelp':
      'Muestra el logotipo propio de este panel en lugar del logotipo de Fraktal. PNG, JPEG o WebP, hasta 1 MB. Se exporta con la personalización de la HMI.',
  'std.settings.logoSetHelp':
      'Este panel muestra su propio logotipo. Se exporta con la personalización de la HMI.',
  'std.settings.logoChoose': 'Elegir imagen',
  'std.settings.logoRemove': 'Quitar',
  'std.settings.logoInvalid':
      'Elija una imagen PNG, JPEG o WebP de 1 MB como máximo.',
  'std.module.sectionAccessFailed':
      'El panel no pudo guardar el nivel de acceso; se mantiene el anterior.',
  'std.settings.logoSaveFailed':
      'El panel no pudo guardar el cambio de logotipo; se mantiene el anterior.',
  'std.settings.logoPickFailed':
      'Este panel no pudo abrir un diálogo de archivos para elegir el logotipo.',
  'std.appearance.permissions': 'Quién puede cambiar esto',
  'std.appearance.permissionsHelp':
      'Se aplican solo a este panel. El PLC mantiene sus propias reglas de acceso para las acciones de máquina.',
  'std.appearance.themeMinLevel': 'Nivel mínimo para cambiar la apariencia',
  'std.appearance.closeAppMinLevel': 'Nivel mínimo para cerrar la HMI',
  'std.common.back': 'Atrás',
  'std.settings.display': 'Pantalla',
  'std.settings.enterFullscreen': 'Pantalla completa',
  'std.settings.exitFullscreen': 'Salir de pantalla completa',
  'std.settings.fullscreenHelp':
      'Ocupa todo el panel. Un navegador solo lo permite desde un botón, por lo que no puede seguir la ventana automáticamente.',
  'std.settings.session': 'Sesión',
  'std.connection.disconnect': 'Desconectar',
  'std.connection.disconnectHelp':
      'Desconectar esta HMI y volver a la configuración de conexión para cambiar el endpoint.',
  'std.settings.closeApp': 'Cerrar la HMI',
  'std.settings.closeAppHelp':
      'Cierra la aplicación en este panel. La máquina sigue funcionando; solo se detiene esta vista.',
  'std.settings.closeAppDenied':
      'Cerrar la HMI requiere un nivel de acceso superior.',
  'std.settings.closeAppConfirm':
      '¿Cerrar la HMI en este panel? La máquina no se ve afectada, pero esta pantalla dejará de mostrar su estado y sus alarmas.',
  'std.settings.floatingKeyboard': 'Teclado en pantalla',
  'std.settings.floatingKeyboardHelp':
      'Mostrar un teclado flotante al tocar un campo de texto (paneles táctiles).',
  'std.settings.station': 'Estación',
  'std.settings.editUnitAssignment': 'Editar asignación de unidades',
  'std.settings.editUnitAssignmentHelp':
      'Elegir qué unidades raíz muestra y controla esta HMI.',
  'std.settings.adminOnly':
      'La edición de conexión y asignación de unidades requiere inicio de sesión de administrador.',
  'std.connection.editHelp': 'Endpoint, transporte y credenciales de esta HMI.',
  'std.module.info': 'Información',
  'std.module.description': 'Descripción del módulo',
  'std.module.noDescription': 'No hay descripción configurada.',
  'std.module.documents': 'Documentación',
  'std.module.uploadPdf': 'Subir PDF',
  'std.module.noDocuments': 'No hay documentación cargada.',
  'std.module.sectionAccess': 'Acceso por sección',
  'std.module.documentTitle': 'Título del documento',
  'std.module.infoSection': 'Información',
  'std.module.operationsSection': 'Operación',
  'std.module.diagnosticsSection': 'Diagnóstico',
  'std.module.configurationSection': 'Configuración',
  'std.module.documentationSection': 'Documentación',
  'std.module.historySection': 'Historial',
  'std.access.none': 'Abierto',
  'std.access.operator': 'Operador',
  'std.access.technician': 'Técnico',
  'std.access.engineer': 'Ingeniero',
  'std.access.admin': 'Administrador',
  'std.error.catalogInvalid': 'El catálogo CSV no es válido.',
  'std.error.catalogImported': 'Catálogo de idioma importado.',
  'std.error.accessDenied': 'La sesión actual del PLC no está autorizada.',
  'std.audit.operatorAction': 'Acción de operador aceptada',
  'std.health.fanOk': 'Ventilador correcto',
  'std.health.fanFault': 'Fallo del ventilador',
  'std.health.storage': 'Estado del almacenamiento {percent} %',
  'std.connection.cipInvalid':
      'Un punto de conexión CIP es cip://<dirección del controlador>?slot=<n>&serial=<8 dígitos hexadecimales>; slot y serial son opcionales.',
  'std.connection.webSchemeOnly':
      'Un navegador se conecta a través de la pasarela Fraktal: use una dirección ws:// o wss://.',
  'std.audit.accessPolicyChanged': 'Nivel de acceso cambiado.',
  'std.audit.sessionTimeoutChanged': 'Tiempo de sesión cambiado.',
  'std.audit.dataClassLevelChanged': 'Nivel de la clase de datos cambiado.',
  'std.audit.modeChanged': 'Modo cambiado.',
  'std.audit.controlOn': 'Control activado.',
  'std.audit.controlOnRefused':
      'Activación del control rechazada por el estado de seguridad.',
  'std.audit.controlOff': 'Control desactivado.',
  'std.audit.lampTest': 'Prueba de la torre de señales.',
  'std.audit.alarmShelveRefused': 'No se puede archivar esta alarma.',
  'std.audit.configSetSaved': 'Juego de parámetros guardado.',
  'std.audit.modelCreated': 'Modelo creado.',
  'std.audit.configRestoreAcknowledged':
      'Pérdida de la configuración guardada confirmada.',
  'std.audit.configWriteRejected': 'Valor de configuración rechazado.',
  'std.error.accessLoginBusy':
      'Ya se está verificando un inicio de sesión. Intente de nuevo en un momento.',
  'std.error.accessPolicyInvalid':
      'La acción, el nivel o el tiempo de acceso no es válido.',
  'std.error.accessPolicyValueInvalid':
      'El nivel solicitado para la política de acceso no es válido.',
  'std.error.alarmIdentityNotUnique':
      'Ninguna alarma activa coincide de forma única con la identidad solicitada.',
  // Core §3.8b — durabilidad de la configuración y juegos de parámetros.
  'std.error.configRestoreLost':
      'Este módulo arrancó con su configuración por defecto: esta versión del software no pudo leer los valores guardados.',
  'std.error.configPersistFailed':
      'Los cambios de configuración están activos pero no se pudieron guardar en memoria permanente. Se perderán si el controlador se reinicia.',
  'std.error.alarmRestoreLost':
      'No se pudo restaurar el estado de alarmas. Revise la maquina antes de restablecer.',
  'std.error.eventDeliveryRestoreLost': 'No se pudo restaurar el envio de eventos. Se requiere recuperacion de ingenieria.',
  'std.error.accessRestoreLost':
      'La tabla de usuarios guardada no se pudo restaurar por completo. Los usuarios no restaurados no pueden iniciar sesión hasta que se registren de nuevo.',
  'std.error.accessPersistFailed':
      'Un registro de usuario está activo pero no se pudo guardar en memoria permanente. Se perderá si el controlador se reinicia.',
  'std.error.storageUnreadable':
      'No se pudieron leer los datos guardados de la memoria permanente. La estación sigue reintentando y no los usa ni los sobrescribe hasta poder leerlos.',
  // HMI cluster SPEC §3 - el registro de paneles del PLC.
  'std.panels.title':
      'Paneles',
  'std.panels.help':
      'Los paneles de operador que se mantienen al día entre sí en esta estación. El controlador guarda esta lista.',
  'std.panels.count':
      '{count} de {capacity} paneles en uso',
  'std.panels.empty':
      'Todavía no hay ningún panel en el clúster.',
  'std.panels.openWarning':
      'Cualquiera en la red puede añadir un panel a esta lista, porque la política de acceso no pide sesión en este controlador. Fije un nivel en la política de acceso del PLC.',
  'std.panels.markThis':
      'Este panel',
  'std.panels.markStatic':
      'Entrada fija',
  'std.panels.markStale':
      'Sin señal desde hace 30 días',
  'std.panels.markGateway':
      'Pasarela web',
  'std.panels.markServiceDown':
      'No comparte ahora',
  'std.panels.lastSeen':
      'Visto por última vez {time}',
  'std.panels.lastSeenUnsynchronized':
      'Visto por última vez {time} (reloj del controlador sin sincronizar)',
  'std.panels.keyChanged':
      'Clave fijada {time}',
  'std.panels.remove':
      'Quitar panel',
  'std.panels.removeTitle':
      '¿Quitar este panel?',
  'std.panels.removeConfirm':
      '{name} dejará de intercambiar cambios con los demás paneles. Se puede volver a añadir en ese panel.',
  'std.panels.removeBlocked':
      'Quitar un panel está bloqueado',
  'std.panels.addressChanges':
      'Cambios de dirección',
  'std.panels.addressChangesHelp':
      'Vistos desde que se inició esta aplicación.',
  'std.panels.clusterUpdate':
      'Actualización de grupo',
  'std.panels.clusterUpdateHelp':
      'Este panel se une a los de la lista de abajo y comparte los cambios con ellos.',
  'std.panels.unsupported':
      'Este panel no puede participar. Un navegador necesita una pasarela web configurada para ello.',
  'std.panels.busy':
      'Todavía hay otro cambio en curso. Inténtelo de nuevo en un momento.',
  'std.panels.joinTitle':
      'Añadir este panel al grupo',
  'std.panels.joinHelp':
      'Los demás paneles llegan a este con estos datos. El controlador los guarda.',
  'std.panels.join':
      'Añadir panel',
  'std.panels.name':
      'Nombre del panel',
  'std.panels.nameHelp':
      'Por ejemplo: Prensa frente',
  'std.panels.nameInvalid':
      'Escriba de 1 a 32 letras, cifras o signos, sin acentos y sin el signo |.',
  'std.panels.address':
      'Dirección',
  'std.panels.addressHelp':
      'La dirección de este panel en la red de planta, tal como llegan a ella los demás paneles.',
  'std.panels.addressInvalid':
      'Escriba una dirección IP o un nombre de equipo.',
  'std.panels.port':
      'Puerto',
  'std.panels.portHelp':
      'El cortafuegos de este panel debe permitirlo.',
  'std.panels.portInvalid':
      'Escriba un número de 1 a 65535.',
  'std.panels.portInUse':
      'No se puede abrir el puerto en este panel. Puede que otro programa lo esté usando; elija otro puerto.',
  'std.panels.keyStoreFailed':
      'Este panel no puede guardar su clave de forma segura, por lo que no puede participar. Revise el almacenamiento seguro de su sistema operativo.',
  'std.panels.keyMissing':
      'Falta la clave de este panel. Apague y encienda la actualización de grupo para crear una nueva.',
  'std.panels.removed':
      'Este panel se quitó de la lista desde otro panel. Apague y encienda la actualización de grupo para añadirlo.',
  'std.panels.check':
      'Comprobar los demás paneles',
  'std.panels.peerChecking':
      'Comprobando…',
  'std.panels.peerReachable':
      'Conectado',
  'std.panels.peerUnreachable':
      'No se puede acceder',
  'std.panels.peerUntrusted':
      'La clave no coincide',
  'std.panels.revisionFrom':
      'Actualización del clúster desde {name}',
  'std.panels.joinDeclined':
      'Este panel no se agregó. Muestra lo mismo que antes.',
  'std.panels.contentInStep':
      'Mismos diseños',
  'std.panels.contentWaiting':
      'Hay cambios que esperan a un administrador',
  'std.panels.contentOff':
      'Actualización del clúster desactivada',
  'std.panels.contentOtherVersion':
      'Otra versión del HMI',
  'std.panels.contentFailed':
      'No se pudieron intercambiar los cambios',
  'std.merge.waiting':
      'Otro panel cambió lo mismo que este. Elija qué conservar.',
  'std.merge.waitingAdmin':
      'Hay cambios de otro panel que esperan a un administrador.',
  'std.merge.review':
      'Elegir',
  'std.merge.title':
      'Diferencias con {name}',
  'std.merge.help':
      'Los dos paneles cambiaron lo que aparece aquí. Elija cuál conservar. Todo lo demás ya está combinado.',
  'std.merge.thisPanel':
      'Este panel',
  'std.merge.changedBy':
      'último cambio de {name}, {time}',
  'std.merge.allMine':
      'Conservar todo lo de este panel',
  'std.merge.allTheirs':
      'Tomar todo de {name}',
  'std.merge.open':
      'Por elegir: {count}',
  'std.merge.allAnswered':
      'Todo está elegido.',
  'std.merge.apply':
      'Aplicar en todos los paneles',
  'std.merge.preview':
      'Comparar',
  'std.merge.invalid':
      'La combinación elegida para {name} no funciona. Tómela completa de un panel:',
  'std.merge.default':
      'Valor predeterminado',
  'std.merge.absent':
      'No existe',
  'std.merge.present':
      'Conservar como está ahí',
  'std.merge.type':
      'Todos los de tipo {name}',
  'std.merge.tab':
      'Pestaña {name}',
  'std.merge.control':
      'Elemento {name}',
  'std.merge.card':
      'Tarjeta {name}',
  'std.merge.texts':
      'Textos',
  'std.merge.policies':
      'Niveles de acceso',
  'std.merge.tiles':
      'Mosaicos de estación',
  'std.merge.documents':
      'Documentos',
  'std.merge.logo':
      'Logotipo',
  'std.merge.prop.title':
      'Título',
  'std.merge.prop.label':
      'Etiqueta',
  'std.merge.prop.text':
      'Texto',
  'std.merge.prop.kind':
      'Tipo',
  'std.merge.prop.unit':
      'Unidad',
  'std.merge.prop.width':
      'Ancho',
  'std.merge.prop.requiredLevel':
      'Nivel de acceso',
  'std.merge.prop.columns':
      'Columnas',
  'std.merge.prop.background':
      'Fondo',
  'std.merge.prop.viewClass':
      'Clase de vista',
  'std.merge.prop.tabIcon':
      'Icono',
  'std.merge.prop.readBudget':
      'Límite de lecturas',
  'std.merge.prop.groupId':
      'Grupo',
  'std.merge.prop.layer':
      'Capa',
  'std.merge.prop.placement':
      'Posición en la imagen',
  'std.merge.prop.visibleWhen':
      'Visible cuando',
  'std.merge.prop.enabledWhen':
      'Habilitado cuando',
  'std.merge.prop.layerConditions':
      'Condiciones de las capas',
  'std.merge.prop.format':
      'Formato numérico',
  'std.merge.prop.faultNotes':
      'Nivel de acceso para notas de fallas',
  'std.merge.prop.guidanceNotes':
      'Nivel de acceso para notas de guía',
  'std.merge.prop.data':
      'Valores vinculados',
  'std.merge.prop.range':
      'Rango',
  'std.merge.prop.action':
      'Acción',
  'std.merge.prop.image':
      'Imagen',
  'std.merge.prop.trigger':
      'Cuándo se abre',
  'std.merge.prop.order':
      'Orden',
  'std.merge.prop.defaultTab':
      'Pestaña que se muestra primero',
  'std.merge.prop.cell':
      'Posición en la cuadrícula',
  'std.merge.prop.cellAt':
      'Posición en la cuadrícula ({size})',
  'std.panels.gatewayNoAnswer':
      'La pasarela web no respondió. Inténtelo de nuevo en un momento.',
  'std.panels.noAnswer':
      'El controlador no respondió. Revise la conexión e inténtelo de nuevo.',
  'std.error.panelRegistryRestoring':
      'El registro de paneles todavía se está leyendo de la memoria permanente. Inténtelo de nuevo en un momento.',
  'std.error.panelArgumentInvalid':
      'Se rechazó el registro del panel: falta un campo, es demasiado largo o no tiene la forma esperada.',
  'std.error.panelLevelRequired':
      'Añadir, cambiar o quitar un panel del clúster requiere el nivel de sesión de la política de acceso.',
  'std.error.panelRegistryFull':
      'El registro de paneles está lleno. Quite un panel que ya no se use antes de añadir otro.',
  'std.error.panelKeyChangeRefused':
      'Este panel está registrado con otra clave. Cambiar la clave requiere el nivel de sesión de la política de acceso.',
  'std.error.panelStaticRow':
      'Este panel es una entrada fija. Solo cambia mediante un registro con el nivel de sesión de la política de acceso.',
  'std.error.panelUnknown': 'Este panel no está en el registro.',
  'std.error.panelWrongRoot':
      'Esta unidad no guarda el registro de paneles. Envíe la petición a la unidad indicada como propietaria.',
  'std.error.panelRegistryAbsent': 'Este controlador no tiene registro de paneles.',
  'std.error.panelRegistryRestoreLost':
      'El registro de paneles guardado no se pudo restaurar por completo. Los paneles no restaurados deben registrarse de nuevo.',
  'std.error.panelRegistryPersistFailed':
      'Un registro de panel está activo pero no se pudo guardar en memoria permanente. Se perderá si el controlador se reinicia.',
  'std.error.panelRegistryOwner':
      'El registro de paneles necesita exactamente una unidad propietaria. Revise la configuración del controlador.',
  'std.error.configRestoreAckRefused':
      'Reconocer una configuración perdida requiere una sesión de nivel Ingeniero.',
  'std.error.configSetRejected':
      'El juego de parámetros no se aplicó. No se modificó nada en la máquina.',
  'std.error.configSetHalfApplied':
      'Un juego de parámetros falló a mitad de la aplicación. Revise el valor indicado antes de producir.',
  'std.error.configSetKindInvalid':
      'El tipo de juego de parámetros solicitado no es configuración de estación ni datos de modelo.',
  'std.error.configSetLineRejected':
      'No se pudo leer esa línea del documento del juego de parámetros.',
  'std.release.configRestoreUnacknowledged':
      'Un Ingeniero debe reconocer la configuración perdida antes de que esta estación pueda arrancar.',
  'std.release.configRestoring':
      'La configuración guardada aún se está leyendo; la estación arranca cuando esté restaurada.',
  'std.release.noActiveDecision': 'No hay una decisión esperando respuesta.',
  'std.release.invalidDecisionOption':
      'La respuesta elegida no pertenece a las opciones activas.',
  'std.release.modeSwitchBlockedWhileRunning':
      'Detenga la secuencia en ejecución antes de salir del modo actual.',
  'std.error.identityAlarmRequestNotSupported':
      'Este transporte aún no puede resolver la identidad de la alarma a su posición en el PLC.',
  'std.error.emptyHmiRequest': 'La operación solicitada por la HMI está vacía.',
  'std.error.unsupportedHmiRequest':
      'La operación solicitada por la HMI no es compatible.',
  'std.error.hmiRequestRejected': 'El PLC rechazó la solicitud de la HMI.',
  'std.error.unsupportedModeRequest':
      'El ordinal del modo solicitado no es válido.',
  'std.error.unsupportedRunStyleRequest':
      'El ordinal del estilo de ejecución no es válido.',
  'std.error.unsupportedGatedActionRequest':
      'El ordinal de la acción protegida no es válido.',
  'std.release.transportUnavailable':
      'El transporte o la confirmación de la solicitud del PLC no está disponible.',
  'std.release.gatewayReadOnly':
      'Esta pasarela es de solo lectura para esta unidad. Rechaza los comandos antes de que lleguen al PLC.',
  'std.release.startBlocked': 'Inicio bloqueado',
  'std.release.manualBlocked': 'Comando manual bloqueado',
  'std.release.checking': 'Verificando condiciones de liberación…',
  'std.release.noDetails':
      'El PLC rechazó la acción, pero no publicó detalles de liberación.',
  'std.error.fieldbusNodeMappingInvalid':
      'Un nodo de bus de campo está incompleto o fuera de rango.',
  'std.error.fieldbusMappingInvalid':
      'El mapeo de E/S del bus no es válido. Se requiere puesta en marcha.',
  'std.error.fieldbusChannelMappingInvalid':
      'Un canal de E/S está incompleto o fuera de rango.',
  'std.error.fieldbusValueMappingInvalid':
      'Un valor de E/S referencia un canal desconocido.',
  'std.error.fieldbusTopologyEmpty': 'La topología de bus no contiene nodos.',
  'std.error.fieldbusChannelIdentityDuplicate':
      'Dos canales usan la misma etiqueta eléctrica o ruta de auditoría.',
  'std.error.passiveInputHasNoCommand':
      'Este módulo de entrada pasiva no tiene comandos ejecutables.',
  'fraktal.command.unsupported':
      'El módulo no admite el comando solicitado.',
  'fraktal.command.timeout':
      'El comando no terminó dentro del tiempo configurado.',
  'fraktal.command.timeout.invalid':
      'El comando no tiene un tiempo límite válido configurado.',
  'std.error.airPressureSwitchConflict':
      'Los interruptores de presión baja y de operación están activos simultáneamente.',
  'std.moduleType.airPressure': 'Monitor de presión de aire',
  'std.moduleType.airPressure.name': 'Monitor de presión de aire',
  'std.moduleType.airPressure.description':
      'Supervisa los interruptores de presión neumática baja y de operación.',
  'std.changeover.requestRejected':
      'No se pudo iniciar el cambio de modelo. Revise acceso, modo, alarmas, Control On y la receta seleccionada.',
  'std.module.tab.overview': 'Vista general',
  'std.module.tab.description': 'Descripción',
  'std.module.tab.configuration': 'Configuración',
  'std.module.tab.motion': 'Movimiento',
  'std.module.tab.curve': 'Curva',
  'std.module.tab.sequence': 'Secuencia',
  'std.module.sequence.empty': 'Este módulo aún no ha publicado ningún paso.',
  'std.module.sequence.name': 'Paso',
  'std.module.sequence.awaiting': 'Esperando',
  'std.module.sequence.timeClass': 'Clase de tiempo',
  'std.module.sequence.expected': 'Previsto',
  'std.module.sequence.lastDuration': 'Última duración',
  'std.module.sequence.commands': 'Comanda',
  'std.module.sequence.error': 'Error generado por',
  'std.module.sequence.warning': 'Mensaje',
  'std.module.sequence.reportedBy': 'Reportado por',
  'std.module.sequence.branch': 'Rama paralela',
  'std.module.tab.vision': 'Visión',
  'std.module.tab.codeReader': 'Lector de códigos',
  'std.module.tab.rfid': 'RFID',
  'std.module.tab.custom': 'Personalizada',
  'std.module.tab.guidance': 'Guía del operador',
  'std.module.tabs.noneVisible':
      'No hay pestañas disponibles para el nivel de acceso actual.',
  'std.module.editor.active':
      'MODO DE EDICIÓN ADMIN · Los cambios se guardan en esta HMI.',
  'std.module.editor.startEditing': 'Editar pestañas del módulo',
  'std.module.editor.finishEditing': 'Terminar edición',
  'std.module.editor.publish': 'Publicar',
  'std.module.editor.publishTitle': 'Publicar diseño del módulo',
  'std.module.editor.changeComment': 'Nota del cambio (opcional)',
  'std.module.editor.discardDraft': 'Descartar borrador',
  'std.module.editor.history': 'Historial del diseño',
  'std.module.editor.noHistory':
      'No hay un diseño publicado anterior disponible.',
  'std.module.editor.restore': 'Restaurar',
  'std.module.editor.addTab': 'Agregar pestaña',
  'std.module.editor.editTab': 'Editar pestaña',
  'std.module.editor.deleteTab': 'Eliminar pestaña',
  'std.module.editor.deleteTabConfirm': "¿Eliminar la pestaña '{title}'?",
  'std.module.editor.tabTitle': 'Título de pestaña',
  'std.module.editor.tabKind': 'Tipo de pestaña',
  'std.module.editor.customTab': 'Pestaña personalizada',
  'std.module.editor.guidanceTab': 'Pestaña de guía de secuencia',
  'std.module.editor.minimumAccess': 'Acceso mínimo para verla',
  'std.module.editor.localizedHelp':
      'Este texto se puede traducir mediante los catálogos de idioma.',
  'std.module.editor.required': 'Se requiere un valor.',
  'std.module.editor.guidanceTriggerHelp':
      'Abre esta guía cuando coincida cualquiera de las identidades de paso.',
  'std.module.editor.triggerStepNumber': 'Número de paso (opcional)',
  'std.module.editor.triggerStepName': 'Nombre de paso (opcional)',
  'std.module.editor.triggerWildcardHelp':
      'Use * para abrir en cada paso WAIT_OPERATOR.',
  'std.module.editor.triggerModes': 'Abrir solo en estos modos',
  'std.module.editor.triggerModesHelp':
      'Deje todo sin marcar para abrir en cualquier modo. AUTO se excluye '
          'normalmente: un ciclo en marcha espera al operador de forma rutinaria, '
          'por lo que la guía allí interrumpe la producción.',
  'std.module.editor.invalidNumber': 'Ingrese un número no negativo válido.',
  'std.module.editor.addControl': 'Agregar control',
  'std.module.editor.editControl': 'Editar control',
  'std.module.editor.controlKind': 'Tipo de control',
  'std.module.editor.controlWidth': 'Ancho adaptable',
  'std.module.width.quarter': 'Un cuarto',
  'std.module.width.third': 'Un tercio',
  'std.module.width.half': 'Mitad',
  'std.module.width.twoThirds': 'Dos tercios',
  'std.module.width.full': 'Ancho completo',
  'std.module.editor.label': 'Etiqueta',
  'std.module.editor.text': 'Texto',
  'std.module.editor.binding': 'Valor publicado por el PLC',
  'std.module.editor.bindingSearch': 'Buscar etiquetas OPC UA publicadas',
  'std.module.editor.bindingSelected': 'Etiquetas OPC UA vinculadas',
  'std.module.editor.bindingHelp':
      'Seleccione una etiqueta escalar publicada que pertenezca a este módulo.',
  'std.module.editor.bindingRequired':
      'Seleccione al menos una etiqueta OPC UA.',
  'std.module.editor.tooManyBindings':
      'Se seleccionaron demasiadas etiquetas OPC UA.',
  'std.module.editor.multiBindingHelp':
      'Este control puede leer hasta {maximum} etiquetas.',
  'std.module.editor.bindingLimitReached':
      'Se alcanzó el máximo de etiquetas vinculadas.',
  'std.module.editor.bindingUnavailable':
      'No está presente en la captura actual del módulo. El vínculo se conserva para reconexión o recuperación de importación.',
  'std.module.editor.unit': 'Unidad de ingeniería',
  'std.module.editor.samplePeriod': 'Periodo de muestreo',
  'std.module.editor.historyPoints': 'Puntos de historial',
  'std.module.editor.action': 'Acción validada por el PLC',
  'std.module.editor.manualCommand': 'Comando manual publicado',
  'std.module.editor.decisionOption': 'Opción de decisión publicada',
  'std.module.editor.catalogActionHelp':
      'Solo pueden seleccionarse opciones publicadas actualmente por el PLC.',
  'std.module.editor.catalogRequired':
      'El PLC no publica una opción seleccionable.',
  'std.module.editor.confirmAction': 'Solicitar confirmación del operador',
  'std.module.editor.confirmActionHelp':
      'Recomendado para comandos y acciones que cambian el estado.',
  'std.module.editor.actionValue': 'Valor de comando / respuesta',
  'std.module.editor.targetPath': 'Ruta del módulo destino (opcional)',
  'std.module.editor.plcWriteNotice':
      'El buzón, acceso, reporte de liberación y catálogo de comandos del PLC siguen siendo autoritativos.',
  'std.module.editor.noImage': 'Sin imagen seleccionada',
  'std.module.editor.chooseImage': 'Elegir imagen',
  'std.module.editor.imageTooLarge': 'La imagen supera el límite de 5 MB.',
  'std.module.editor.imageRequired': 'Seleccione una imagen.',
  'std.module.editor.tabIcon': 'Ícono de pestaña',
  'std.module.editor.backgroundImage': 'Imagen de fondo de la pestaña',
  'std.module.editor.backgroundHelp':
      'La imagen permanece detrás de los controles activos de esta pestaña y se incluye al exportar/importar la personalización.',
  'std.module.editor.noBackgroundImage': 'Sin imagen de fondo',
  'std.module.editor.backgroundImageTooLarge':
      'La imagen de fondo supera el límite de 10 MB.',
  'std.module.editor.backgroundFit': 'Preajuste de tamaño',
  'std.module.editor.backgroundPosition': 'Posición de imagen',
  'std.module.editor.backgroundMargins': 'Márgenes de imagen',
  'std.module.editor.margin.left': 'Izquierda',
  'std.module.editor.margin.top': 'Arriba',
  'std.module.editor.margin.right': 'Derecha',
  'std.module.editor.margin.bottom': 'Abajo',
  'std.module.editor.range': 'Ingrese un valor de {minimum} a {maximum}.',
  'std.module.editor.emptyTab':
      'Esta pestaña está vacía. Use Agregar control para construirla.',
  'std.module.custom.empty': 'No hay contenido configurado en esta pestaña.',
  'std.module.custom.trend': 'Tendencia',
  'std.module.control.group': 'Grupo de controles',
  'std.module.card.authored': 'Tarjeta personalizada',
  'std.module.shape.ellipse': 'Elipse',
  'std.module.shape.triangle': 'Triángulo',
  'std.module.shape.line': 'Línea',
  'std.module.editor.addAuthoredCard': 'Agregar tarjeta personalizada',
  'std.module.editor.controlGroup': 'Grupo de controles',
  'std.module.editor.imageStateValue': 'Valor del estado',
  'std.module.editor.addImageState': 'Agregar imagen de estado',
  'std.module.editor.imageBindingRequired': 'Vincule una variable booleana o entera para seleccionar la imagen.',
  'std.module.action.navigate': 'Abrir pestaña del módulo',
  'std.module.custom.action.navigate': 'Abrir pestaña del módulo',
  'std.module.custom.navigationUnavailable': 'La navegación no está disponible desde esta vista.',
  'std.module.custom.navigationMissingModule': 'El módulo descendiente no está disponible en esta instancia.',
  'std.module.custom.navigationMissingTab': 'La pestaña de destino no está disponible en este módulo.',
  'std.module.custom.navigationAccess': 'Su sesión no puede abrir la pestaña de destino.',
  'std.module.editor.navigatePath': 'Ruta relativa del módulo',
  'std.module.editor.navigatePathHelp': 'Deje este campo vacío para este módulo. Separe los nombres descendientes con puntos.',
  'std.module.editor.navigateTab': 'ID de pestaña de destino',
  'std.module.editor.chooseNavigateTab': 'Elegir una pestaña de destino',
  'std.module.editor.seriesLabel': 'Etiqueta de la serie',
  'std.module.editor.yMinimum': 'Mínimo del eje Y (opcional)',
  'std.module.editor.yMaximum': 'Máximo del eje Y (opcional)',
  'std.module.trend.live': 'Ir a los datos en vivo',
  'std.module.trend.freeze': 'Congelar tendencia',
  'std.module.trend.earlier': 'Retroceder un cuarto de ventana',
  'std.module.trend.later': 'Avanzar un cuarto de ventana',
  'std.module.trend.earlierWindow': 'Retroceder una ventana completa',
  'std.module.trend.laterWindow': 'Avanzar una ventana completa',
  'std.module.trend.cursor': 'Cursor de muestras',
  'std.module.editor.preview': 'Vista previa de controles',
  'std.module.editor.previewBad': 'Calidad mala',
  'std.module.editor.previewGood': 'Calidad buena',
  'std.module.editor.previewAccess': 'El nivel de acceso seleccionado no puede abrir esta vista.',
  'std.module.editor.previewCurrent': 'Sesión actual',
  'std.module.custom.rangeFallback': 'Se muestra el rango guardado porque el PLC no publica un rango válido.',
  'std.module.custom.setting.levelVariant': 'Vista de nivel',
  'std.module.custom.setting.orientation': 'Orientación',
  'std.module.custom.setting.reference': 'Valor de referencia',
  'std.module.custom.setting.showValue': 'Mostrar valor',
  'std.module.custom.setting.rangeFromPlc': 'Usar el rango publicado',
  'std.module.custom.setting.pointing': 'Orientación del triángulo',
  'std.module.custom.setting.lineDirection': 'Dirección de la línea',
  'std.module.custom.setting.arrowheads': 'Puntas de flecha',
  'std.module.custom.setting.fit': 'Ajuste de la imagen',
  'std.module.custom.setting.position': 'Alineación de la imagen',
  'std.module.custom.option.bar': 'Barra',
  'std.module.custom.option.gauge': 'Indicador circular',
  'std.module.custom.option.horizontal': 'Horizontal',
  'std.module.custom.option.vertical': 'Vertical',
  'std.module.custom.option.up': 'Arriba',
  'std.module.custom.option.right': 'Derecha',
  'std.module.custom.option.down': 'Abajo',
  'std.module.custom.option.left': 'Izquierda',
  'std.module.custom.option.diagonalDown': 'Diagonal descendente',
  'std.module.custom.option.diagonalUp': 'Diagonal ascendente',
  'std.module.custom.option.both': 'Ambos extremos',
  'std.module.custom.option.contain': 'Ajustar',
  'std.module.custom.option.cover': 'Cubrir',
  'std.module.custom.option.fitWidth': 'Ajustar al ancho',
  'std.module.custom.option.fitHeight': 'Ajustar a la altura',
  'std.module.custom.option.topLeft': 'Arriba izquierda',
  'std.module.custom.option.topCenter': 'Arriba centro',
  'std.module.custom.option.topRight': 'Arriba derecha',
  'std.module.custom.option.centerLeft': 'Centro izquierda',
  'std.module.custom.option.centerRight': 'Centro derecha',
  'std.module.custom.option.bottomLeft': 'Abajo izquierda',
  'std.module.custom.option.bottomCenter': 'Abajo centro',
  'std.module.custom.option.bottomRight': 'Abajo derecha',
  'std.module.custom.inspect': 'Inspeccionar valor',
  'std.module.custom.sourceTime': 'Hora de origen {time}',
  'std.module.custom.clockUnsynchronized': 'El reloj de origen no está sincronizado.',
  'std.module.custom.rawValue': 'Valor bruto {value}',
  'std.module.custom.quality.good': 'BUENA',
  'std.module.custom.quality.bad': 'MALA',
  'std.module.custom.quality.uncertain': 'INCIERTA',
  'std.module.custom.commandStyle.held': 'Mantener pulsado',
  'std.module.custom.commandStyle.oneShot': 'Comando de una pulsación',
  'std.module.custom.configReadBlocked': 'Este campo requiere acceso de lectura.',
  'std.module.custom.configWriteBlocked': 'Este campo requiere acceso de escritura.',
  'std.module.custom.configNoCapability': 'El PLC no permite escribir en este campo.',
  'std.module.custom.configReady': 'La unidad debe estar en READY.',
  'std.module.custom.configPending': 'Esperando confirmación del PLC…',
  'std.module.custom.configUnknown': 'Resultado desconocido. Compruebe el valor del PLC.',
  'std.module.custom.configDraft': 'Sin aplicar',
  'std.module.custom.configConflict': 'El PLC cambió el valor a {value}',
  'std.module.custom.configDiscard': 'Descartar',
  'std.module.custom.configInvalid': 'Valor no válido. Rango permitido de {min} a {max} {unit}',
  'std.module.custom.configLimits': 'Rango de {min} a {max} {unit}',
  'std.module.custom.configReadback': 'El PLC guardó {value}',
  'std.module.custom.configDecrease': 'Disminuir valor',
  'std.module.custom.configIncrease': 'Aumentar valor',
  'std.module.custom.feedback': 'Confirmación del PLC',
  'std.module.custom.actionUnknown': 'Resultado desconocido. Compruebe el estado de la máquina.',
  'std.module.custom.variantFallback': 'Este campo usa su editor automático.',
  'std.module.custom.settingInvalid': 'Introduzca un ajuste válido.',
  'std.module.custom.exportFailed': 'No se pudo exportar el archivo. {reason}',
  'std.module.custom.exportPacked': 'Exportado con el esquema 5 y recursos de imagen compartidos.',
  'std.module.custom.setting.variant': 'Variante de entrada',
  'std.module.custom.setting.step': 'Tamaño del paso',
  'std.module.custom.setting.ticks': 'Marcas principales',
  'std.module.custom.setting.format': 'Formato del valor',
  'std.module.custom.setting.labelKeyPrefix': 'Prefijo de etiquetas',
  'std.module.custom.setting.instantStyle': 'Formato de hora',
  'std.module.custom.setting.zone': 'Zona horaria',
  'std.module.custom.setting.decimals': 'Decimales',
  'std.module.custom.setting.unitCode': 'Código de unidad',
  'std.module.custom.setting.alignment': 'Alineación',
  'std.module.custom.setting.textRole': 'Estilo del texto',
  'std.module.custom.setting.onText': 'Etiqueta de encendido',
  'std.module.custom.setting.offText': 'Etiqueta de apagado',
  'std.module.custom.setting.invert': 'Invertir indicador',
  'std.module.custom.setting.onToken': 'Estado encendido',
  'std.module.custom.option.auto': 'Automático',
  'std.module.custom.option.checkbox': 'Casilla',
  'std.module.custom.option.toggle': 'Interruptor',
  'std.module.custom.option.dropdown': 'Lista desplegable',
  'std.module.custom.option.radio': 'Botones de opción',
  'std.module.custom.option.field': 'Campo',
  'std.module.custom.option.stepper': 'Control por pasos',
  'std.module.custom.option.slider': 'Deslizador',
  'std.module.custom.option.number': 'Número',
  'std.module.custom.option.duration': 'Duración',
  'std.module.custom.option.instant': 'Fecha y hora',
  'std.module.custom.option.enumLabel': 'Etiqueta de enumeración',
  'std.module.custom.option.date': 'Fecha',
  'std.module.custom.option.time': 'Hora',
  'std.module.custom.option.dateTime': 'Fecha y hora',
  'std.module.custom.option.dateTimeSeconds': 'Fecha y hora con segundos',
  'std.module.custom.option.panel': 'Hora del panel',
  'std.module.custom.option.utc': 'UTC',
  'std.module.custom.option.start': 'Inicio',
  'std.module.custom.option.center': 'Centro',
  'std.module.custom.option.end': 'Fin',
  'std.module.custom.option.body': 'Cuerpo',
  'std.module.custom.option.title': 'Título',
  'std.module.custom.option.caption': 'Leyenda',
  'std.module.custom.option.none': 'Ninguna',
  'std.module.custom.on': 'ENCENDIDO',
  'std.module.custom.off': 'APAGADO',
  'std.module.custom.unavailable': 'NO DISPONIBLE',
  'std.module.custom.actionBlocked': 'Acción bloqueada',
  'std.module.custom.readOnly': 'Esta conexión es de solo lectura.',
  'std.module.custom.targetUnavailable':
      'El módulo de destino no está disponible.',
  'std.module.custom.conditionBlocked':
      'La condición de la vista es falsa o no está disponible.',
  'std.module.custom.panelAccessBlocked':
      'Este panel requiere un nivel de acceso superior.',
  'std.module.custom.action.none': 'Acción',
  'std.module.custom.action.manualCommand': 'Comando manual',
  'std.module.custom.action.unitStart': 'Arrancar',
  'std.module.custom.action.unitStop': 'Parar',
  'std.module.custom.action.operatorReset': 'Reiniciar',
  'std.module.custom.action.decisionAnswer': 'Responder decisión',
  'std.module.custom.action.writeConfig': 'Aplicar configuración',
  'std.module.background.fit.contain': 'Contener (mantener proporción)',
  'std.module.background.fit.cover': 'Cubrir (mantener proporción)',
  'std.module.background.fit.fitWidth':
      'Ajustar al ancho (mantener proporción)',
  'std.module.background.fit.fitHeight':
      'Ajustar a la altura (mantener proporción)',
  'std.module.background.position.topLeft': 'Arriba izquierda',
  'std.module.background.position.topCenter': 'Arriba centro',
  'std.module.background.position.topRight': 'Arriba derecha',
  'std.module.background.position.centerLeft': 'Centro izquierda',
  'std.module.background.position.center': 'Centro',
  'std.module.background.position.centerRight': 'Centro derecha',
  'std.module.background.position.bottomLeft': 'Abajo izquierda',
  'std.module.background.position.bottomCenter': 'Abajo centro',
  'std.module.background.position.bottomRight': 'Abajo derecha',
  'std.module.icon.widgets': 'Controles',
  'std.module.icon.dashboard': 'Panel',
  'std.module.icon.tune': 'Ajustes',
  'std.module.icon.monitoring': 'Monitoreo',
  'std.module.icon.chart': 'Gráfica',
  'std.module.icon.information': 'Información',
  'std.module.icon.build': 'Herramientas',
  'std.module.icon.science': 'Proceso / laboratorio',
  'std.module.icon.machine': 'Máquina',
  'std.module.icon.camera': 'Cámara',
  'std.module.icon.scanner': 'Escáner',
  'std.module.icon.contactless': 'RFID / sin contacto',
  'std.module.icon.checklist': 'Lista de verificación',
  'std.module.icon.guidance': 'Guía',
  'std.module.icon.image': 'Imagen',
  'std.module.icon.description': 'Documento',
  'std.module.icon.settings': 'Configuración',
  'std.module.icon.speed': 'Rendimiento',
  'std.module.icon.electrical': 'Eléctrico',
  'std.module.editor.exportTitle': 'Exportar personalización HMI',
  'std.module.editor.importTitle': 'Importar personalización HMI',
  'std.module.editor.importConfirmTitle': '¿Combinar personalización HMI?',
  'std.module.editor.importConfirmBody':
      'Las pestañas, accesos, controles, imágenes, documentos y textos importados actualizarán los elementos coincidentes. Se conserva la personalización exclusiva del destino. La conexión no cambia.',
  'std.module.editor.imported': 'Personalización HMI importada.',
  'std.module.editor.importSummary':
      'Módulos exactos: {exact} · Reasignados: {remapped} · Diferidos: {deferred}',
  'std.module.editor.remappedPaths': 'Rutas de módulo reasignadas',
  'std.module.editor.deferredPaths': 'Perfiles de módulo diferidos',
  'std.module.editor.deferredHelp':
      'Estos perfiles se conservaron en sus rutas originales porque no había una coincidencia actual única y segura. Podrán aplicarse si el módulo regresa o reconciliarse en otra importación.',
  'std.module.editor.invalidBundle':
      'El archivo de personalización HMI no es válido.',
  'std.module.control.text': 'Texto',
  'std.module.control.value': 'Valor / salida',
  'std.module.control.indicator': 'Indicador LED',
  'std.module.control.chart': 'Gráfica de tendencia',
  'std.module.control.button': 'Botón',
  'std.module.control.textInput': 'Entrada de texto',
  'std.module.control.image': 'Imagen',
  'std.module.control.shape': 'Forma de estado',
  'std.module.control.level': 'Barra de nivel',
  'std.module.shape.rectangle': 'Rectángulo',
  'std.module.shape.rounded': 'Rectángulo redondeado',
  'std.module.shape.circle': 'Círculo',
  'std.module.state.neutral': 'Neutro',
  'std.module.state.ok': 'Correcto',
  'std.module.state.warning': 'Advertencia',
  'std.module.state.error': 'Falla',
  'std.module.state.info': 'Información',
  'std.module.state.off': 'Apagado',
  'std.module.compare.isTrue': 'es VERDADERO',
  'std.module.compare.isFalse': 'es FALSO',
  'std.module.compare.equals': '=',
  'std.module.compare.notEquals': '≠',
  'std.module.compare.above': '>',
  'std.module.compare.below': '<',
  'std.module.editor.shape': 'Forma',
  'std.module.editor.minimum': 'Mínimo',
  'std.module.editor.maximum': 'Máximo',
  'std.module.editor.rangeInvalid': 'El máximo debe ser mayor que el mínimo.',
  'std.module.editor.stateRules': 'Reglas de estado',
  'std.module.editor.stateRulesHelp':
      'Se evalúan en orden; la primera regla que se cumple fija el color; si ninguna se cumple, se aplica el estado predeterminado.',
  'std.module.editor.ruleBinding': 'Etiqueta',
  'std.module.editor.ruleCompare': 'Condición',
  'std.module.editor.ruleConstant': 'Valor',
  'std.module.editor.ruleState': 'Estado',
  'std.module.editor.addRule': 'Agregar regla',
  'std.module.editor.defaultState': 'Estado predeterminado',
  'std.module.editor.paletteTitle': 'Controles',
  'std.module.editor.paletteHelp':
      'Arrastre un control sobre la imagen. Arrastre un control colocado para moverlo y su esquina para cambiar su tamaño.',
  'std.module.editor.notOnImage': 'Fuera de la imagen',
  'std.module.editor.dragOntoImage': 'Arrastrar sobre la imagen',
  'std.module.editor.removeFromImage': 'Quitar de la imagen',
  'std.module.editor.scopeModule': 'Este módulo',
  'std.module.editor.bringToFront': 'Traer al frente',
  'std.module.editor.sendToBack': 'Enviar al fondo',
  'std.module.editor.layer': 'Capa',
  'std.module.editor.layerHelp':
      'Los controles con el mismo nombre de capa pueden mostrarse u ocultarse juntos, p. ej. "Nombres de sensores". Vacío = siempre visible.',
  'std.module.editor.visibleWhen': 'Mostrar solo mientras',
  'std.module.editor.visibleWhenHelp':
      'Solo presentación: el PLC sigue verificando cada solicitud. Mientras la etiqueta no esté disponible, el control permanece visible.',
  'std.module.editor.ruleBlink': 'Parpadear',
  'std.module.editor.enabledWhen': 'Habilitar solo mientras',
  'std.unit.millisecond': 'ms',
  'std.unit.second': 's',
  'std.unit.minute': 'min',
  'std.unit.hour': 'h',
  'std.unit.micrometer': 'µm',
  'std.unit.millimeter': 'mm',
  'std.unit.meter': 'm',
  'std.unit.degree': '°',
  'std.unit.millimeterPerSecond': 'mm/s',
  'std.unit.meterPerMinute': 'm/min',
  'std.unit.degreePerSecond': '°/s',
  'std.unit.millimeterPerSecondSquared': 'mm/s²',
  'std.unit.bar': 'bar',
  'std.unit.kilopascal': 'kPa',
  'std.unit.newton': 'N',
  'std.unit.kilonewton': 'kN',
  'std.unit.newtonMeter': 'N·m',
  'std.unit.gram': 'g',
  'std.unit.kilogram': 'kg',
  'std.unit.degreeCelsius': '°C',
  'std.unit.percent': '%',
  'std.unit.revolutionPerMinute': 'rpm',
  'std.unit.hertz': 'Hz',
  'std.unit.volt': 'V',
  'std.unit.ampere': 'A',
  'std.unit.watt': 'W',
  'std.unit.kilowatt': 'kW',
  'std.unit.liter': 'l',
  'std.unit.literPerMinute': 'l/min',
  'std.unit.piece': 'pzs',
  'std.unit.piecePerMinute': 'pzs/min',
  'std.unit.piecePerHour': 'pzs/h',
  'std.enum.modeSwitchShield': 'Protección del cambio de modo',
  'std.enum.modeSwitchShield.0': 'Interrumpible – el cambio se realiza',
  'std.enum.modeSwitchShield.1':
      'Confirmar primero – la HMI pregunta antes de cambiar',
  'std.enum.modeSwitchShield.2': 'Bloqueado en marcha – pulse Paro primero',
  'std.enum.modeSwitchStyle': 'Estilo del cambio de modo',
  'std.config.shiftUtcOffset': 'Desfase del reloj de línea respecto a UTC',
  'std.config.shift.1.start':
      'Inicio del turno 1 (minutos tras medianoche, -1 = sin uso)',
  'std.config.shift.2.start':
      'Inicio del turno 2 (minutos tras medianoche, -1 = sin uso)',
  'std.config.shift.3.start':
      'Inicio del turno 3 (minutos tras medianoche, -1 = sin uso)',
  'std.config.shift.4.start':
      'Inicio del turno 4 (minutos tras medianoche, -1 = sin uso)',
  'std.error.clampNotConfirmedAfterSettle':
      'La sujeción no se confirmó tras el tiempo de asentamiento.',
  'std.error.modelNotAvailable':
      'Ese modelo no está en el catálogo de esta estación, o su receta no se pudo cargar.',
  'std.safety.twoHandControl':
      'Evaluación certificada del mando a dos manos y estado de los pulsadores.',
  'std.config.group.model': 'Configuración del modelo',
  'std.config.group.model.note':
      'La receta de un modelo - el que está en marcha, salvo que elija otro (ParCfg)',
  'std.config.model.shown': 'Modelo',
  'std.config.model.running': 'en marcha',
  'std.config.model.reload': 'Leer de nuevo',
  'std.config.group.station': 'Configuración de la estación',
  'std.config.group.station.note':
      'Esta estación, sea cual sea el modelo - no forma parte de ninguna receta (StationCfg)',
  'std.config.group.line': 'Configuración de línea',
  'std.config.group.line.note':
      'Se guardan una vez y los comparten todas las estaciones de la línea (LineCfg)',
  'std.enum.modeSwitchStyle.0': 'Ordenado – termina el ciclo y luego cambia',
  'std.enum.modeSwitchStyle.1': 'Inmediato – aborta ahora y luego cambia',
  'std.config.modePolicy.0.shield':
      'AUTOMÁTICO – protección del cambio de modo',
  'std.config.modePolicy.0.style': 'AUTOMÁTICO – estilo del cambio de modo',
  'std.config.modePolicy.1.shield': 'MANUAL – protección del cambio de modo',
  'std.config.modePolicy.1.style': 'MANUAL – estilo del cambio de modo',
  'std.config.modePolicy.2.shield':
      'REFERENCIA – protección del cambio de modo',
  'std.config.modePolicy.2.style': 'REFERENCIA – estilo del cambio de modo',
  'std.config.modePolicy.3.shield':
      'CAMBIO DE MODELO – protección del cambio de modo',
  'std.config.modePolicy.3.style':
      'CAMBIO DE MODELO – estilo del cambio de modo',
  'std.config.modePolicy.4.shield':
      'CALIBRACIÓN – protección del cambio de modo',
  'std.config.modePolicy.4.style': 'CALIBRACIÓN – estilo del cambio de modo',
  'std.config.modePolicy.5.shield': 'CAPACIDAD – protección del cambio de modo',
  'std.config.modePolicy.5.style': 'CAPACIDAD – estilo del cambio de modo',
  'std.config.modePolicy.6.shield': 'AJUSTE – protección del cambio de modo',
  'std.config.modePolicy.6.style': 'AJUSTE – estilo del cambio de modo',
  'std.module.editor.stationTile': 'Mosaico de estación',
  'std.module.editor.stationTileHelp':
      'Lo que muestra el mosaico de esta estación en la vista general. Su disposición es fija para que todas las estaciones se lean igual; cada métrica conserva su columna en todos los mosaicos.',
  'std.module.editor.tileMetrics': 'Métricas',
  'std.module.editor.tileBadges': 'Indicadores',
  'std.module.editor.tileAddSlot': 'Agregar',
  'std.module.editor.tileInvalid':
      'Un mosaico admite como máximo 3 métricas (valores) y 2 indicadores (formas de estado).',
  'std.module.editor.enabledWhenHelp':
      'Solo presentación: el PLC sigue verificando cada solicitud. Mientras la etiqueta no esté disponible, el control queda deshabilitado.',
  'std.module.grid.useGrid': 'Diseño en cuadrícula',
  'std.module.grid.useGridHelp':
      'Coloca los controles en una cuadrícula fija de columnas y filas en lugar del flujo. Las celdas son fracciones de la pestaña, así que la cuadrícula se escala con el panel.',
  'std.module.grid.pictureWins':
      'Esta vista tiene una imagen: sus controles se colocan sobre la imagen, así que no se conserva una cuadrícula.',
  'std.module.grid.base': 'Base',
  'std.module.grid.columns': 'Columnas',
  'std.module.grid.rows': 'Filas',
  'std.module.grid.addVariant': 'Crear una variante a partir de la base',
  'std.module.grid.removeVariant': 'Eliminar esta variante',
  'std.module.grid.noVariant':
      'No hay variante para este tamaño de control: se muestra la cuadrícula base, escalada.',
  'std.module.grid.unplaced': 'Fuera de la cuadrícula',
  'std.module.grid.place': 'Colocar',
  'std.module.grid.takeOff': 'Quitar de la cuadrícula',
  'std.module.grid.cell': 'Celda de la cuadrícula',
  'std.module.grid.column': 'Columna',
  'std.module.grid.row': 'Fila',
  'std.module.grid.columnSpan': 'Columnas de ancho',
  'std.module.grid.rowSpan': 'Filas de alto',
  'std.module.grid.cellInvalid':
      'La celda debe quedar dentro de la cuadrícula.',
  'std.module.editor.dimmedWhen': 'Atenuado mientras',
  'std.module.editor.dimmedWhenHelp':
      'El control se dibuja atenuado mientras se cumpla. Mientras la etiqueta no esté disponible se dibuja normal.',
  'std.module.editor.glyph': 'Icono',
  'std.module.editor.defaultGlyph': 'Icono del estado por defecto',
  'std.module.editor.rotation': 'Rotación',
  'std.module.editor.rotationHelp':
      'Gira la forma según un valor: el rango se asigna a los dos ángulos, limitado en ambos extremos.',
  'std.module.editor.rotationFrom': 'Ángulo en el mínimo (°)',
  'std.module.editor.rotationTo': 'Ángulo en el máximo (°)',
  'std.module.editor.degreesInvalid': 'Un ángulo entre -360 y 360',
  'std.module.editor.readBudget': 'Presupuesto de lecturas',
  'std.module.editor.readBudgetHelp':
      'Lecturas de etiquetas que puede hacer esta vista; vacío = el estándar. Puede reducir el estándar, nunca aumentarlo.',
  'std.module.editor.readBudgetInvalid': 'Un número entero de 1 a 200',
  'std.module.editor.layerConditions': 'Condiciones de capa',
  'std.module.editor.layerConditionsHelp':
      'Una capa con condición solo se muestra mientras se cumpla. Mientras la etiqueta no esté disponible, la capa sigue visible.',
  'std.module.glyph.none': 'Sin icono',
  'std.module.glyph.check': 'Correcto',
  'std.module.glyph.close': 'Cruz',
  'std.module.glyph.warning': 'Advertencia',
  'std.module.glyph.info': 'Información',
  'std.module.glyph.lock': 'Bloqueado',
  'std.module.glyph.lockOpen': 'Desbloqueado',
  'std.module.glyph.arrowUp': 'Flecha arriba',
  'std.module.glyph.arrowDown': 'Flecha abajo',
  'std.module.glyph.arrowLeft': 'Flecha izquierda',
  'std.module.glyph.arrowRight': 'Flecha derecha',
  'std.module.glyph.play': 'En marcha',
  'std.module.glyph.pause': 'En pausa',
  'std.module.glyph.stop': 'Detenido',
  'std.module.glyph.block': 'Bloqueado (prohibido)',
  'std.module.glyph.power': 'Energía',
  'std.module.viewClass.operating': 'OPERACIÓN',
  'std.module.viewClass.maintenance': 'MANTENIMIENTO',
  'std.module.viewClass.engineering': 'INGENIERÍA',
  'std.module.editor.viewClass': 'Clase de pantalla',
  'std.module.tab.hardware': 'Hardware',
  'std.module.tab.statistics': 'Estadísticas',
  'std.module.tab.events': 'Eventos',
  'std.module.cards.none': 'No hay tarjetas que mostrar en esta pestaña.',
  'std.module.card.diagnostic': 'Diagnóstico',
  'std.module.card.decision': 'Decisión del operador',
  'std.module.card.currentStep': 'Paso actual',
  'std.module.card.link': 'Enlace del dispositivo',
  'std.module.card.packML': 'Estado PackML',
  'std.module.card.motion': 'Movimiento',
  'std.module.card.part': 'Pieza',
  'std.module.card.safety': 'Seguridad',
  'std.module.card.systemHealth': 'Salud del sistema',
  'std.module.card.controlPower': 'Tensión de mando',
  'std.module.card.nameplate': 'Placa de características',
  'std.module.card.shift': 'Turno',
  'std.module.card.oee': 'OEE',
  'std.module.card.manualCommands': 'Mandos manuales',
  'std.module.card.unitControls': 'Controles de la unidad',
  'std.module.card.counters': 'Contadores',
  'std.module.card.cycleAnalysis': 'Análisis del ciclo',
  'std.module.card.activeEvents': 'Eventos activos',
  'std.module.card.history': 'Historial de eventos',
  'std.module.card.description': 'Descripción',
  'std.module.card.documents': 'Documentos',
  'std.module.card.modelData': 'Configuración del modelo',
  'std.module.card.stationData': 'Configuración de la estación',
  'std.module.card.lineData': 'Configuración de línea',
  'std.module.card.operatorGuidance': 'Guía del operador',
  'std.module.editor.setDefaultTab':
      'Hacer esta la pestaña predeterminada (se muestra primero)',
  'std.module.editor.clearDefaultTab': 'Dejar de ser la pestaña predeterminada',
  'std.module.editor.oneDefaultTab':
      'Solo una pestaña puede ser la predeterminada.',
  'std.module.editor.columns': 'Columnas',
  'std.module.editor.addCard': 'Añadir tarjeta',
  'std.module.editor.dragCard': 'Arrastrar para reordenar',
  'std.module.editor.cardLevel':
      'Nivel de acceso necesario para ver esta tarjeta',
  'std.module.editor.hideCard': 'Ocultar tarjeta',
  'std.module.editor.showCard': 'Mostrar tarjeta',
  'std.module.editor.removeCard': 'Quitar la tarjeta de esta pestaña',
  'std.module.editor.cardNoData':
      'Este módulo no tiene datos para esta tarjeta ahora mismo.',
  'std.module.editor.dropCardHere':
      'Suelte aquí para mover una tarjeta al final',
  'std.module.editor.tabOrder': 'Orden de pestañas',
  'std.module.editor.classMovedForPicture':
      'Clase de pantalla cambiada a Mantenimiento: una pantalla de operación no lleva imagen.',
  'std.module.editor.operatingDropsPicture':
      'Guardar como Operación elimina la imagen: una pantalla de operación no lleva ninguna.',
  'std.module.editor.viewClassHelp':
      'Operación: pantalla principal de producción, sin imágenes. Mantenimiento: puede llevar una imagen de la máquina con controles sobre ella. Ingeniería: sin restricciones.',
  'std.module.editor.operatingNoImagery':
      'Una vista de operación no lleva imagen. Elija Mantenimiento o Ingeniería para agregar una.',
  'std.module.editor.overBudget':
      'Esta vista lee más etiquetas que su presupuesto de 200. Quite enlaces o divídala en dos vistas.',
  'std.module.editor.scopeType': 'Todos: {type}',
  'std.module.editor.useTypeLayout':
      'Descartar el diseño propio de este módulo y usar el de su tipo',
  'std.module.action.none': 'Sin acción',
  'std.module.action.manualCommand': 'Comando manual del PLC',
  'std.module.action.unitStart': 'Iniciar Unit',
  'std.module.action.unitStop': 'Detener Unit',
  'std.module.action.operatorReset': 'Reinicio del operador',
  'std.alarm.resetAll': 'Reiniciar fallos',
  'std.alarm.resetAllTooltip':
      'Borra los fallos enclavados en todas las unidades mostradas en esta HMI. Una condición que siga presente se vuelve a notificar de inmediato.',
  'std.alarm.resetAllAccepted': 'Reinicio aceptado por {count} unidad(es).',
  'std.alarm.resetAllPartial':
      'Reinicio aceptado por {count} unidad(es); {refused} rechazada(s).',
  'std.release.why': '¿Por qué?',
  'std.module.action.decisionAnswer': 'Responder decisión del operador',
  'std.module.action.writeConfig': 'Escribir configuración del PLC',
  'std.module.motion.actualPosition': 'Posición actual',
  'std.module.motion.targetPosition': 'Posición objetivo',
  'std.module.motion.velocity': 'Velocidad',
  'std.module.motion.positionError': 'Error de posición',
  'std.module.motion.axisState': 'Estado del eje',
  'std.module.motion.homed': 'Referenciado',
  'std.module.motion.moving': 'En movimiento',
  'std.module.motion.fault': 'Falla',
  'std.module.motion.nonSafetyNotice':
      'Los controles de movimiento de la HMI estándar no son funciones de seguridad.',
  'std.module.motion.notPublished': 'No se publicó la faceta de movimiento.',
  'std.module.curve.notPublished': 'No se publica ningún registro de curva.',
  'std.module.curve.loading': 'Leyendo la última curva…',
  'std.module.curve.title': 'Última curva',
  'std.module.curve.legendCurve': 'Medida',
  'std.module.curve.legendEnvelope': 'Envolvente',
  'std.module.curve.legendWindowPassed': 'Ventana superada',
  'std.module.curve.legendWindowFailed': 'Ventana no superada',
  'std.module.curve.samples': '{count} muestras mostradas, {judged} evaluadas',
  'std.module.curve.truncated':
      'Solo se conservan las primeras {count} muestras; el veredicto las cubre todas.',
  'std.module.vision.noResult': 'Sin resultado de inspección',
  'std.module.vision.ok': 'Inspección OK',
  'std.module.vision.ng': 'Inspección NG',
  'std.module.vision.trigger': 'Disparar inspección',
  'std.module.vision.imageUnavailable': 'Imagen de inspección no publicada',
  'std.module.vision.imagePublicationHelp':
      'Los resultados permanecen activos. La imagen y sus capas aparecen cuando el módulo publica esos datos opcionales.',
  'std.module.reader.triggers': 'Disparos',
  'std.module.reader.goodReads': 'Lecturas correctas',
  'std.module.reader.noReads': 'Sin lectura',
  'std.module.reader.lastResult': 'Último resultado decodificado',
  'std.module.reader.trigger': 'Disparar',
  'std.module.reader.noRead': 'Sin lectura',
  'std.module.reader.matchOk': 'Coincidencia OK',
  'std.module.reader.linked': 'Conectado',
  'std.module.rfid.currentTag': 'Etiqueta actual',
  'std.module.rfid.read': 'Leer',
  'std.module.rfid.tagPresent': 'Etiqueta presente',
  'std.module.rfid.quality': 'Calidad',
  'std.module.custom.writeAccepted': 'Escritura de configuración aceptada.',
  'std.module.custom.writeRejected':
      'El PLC rechazó la escritura de configuración.',
  'std.module.custom.catalogUnavailable':
      'La opción configurada no está en el catálogo actual del PLC.',
  'std.module.custom.confirmActionTitle': 'Confirmar acción del PLC',
  'std.module.custom.confirmActionBody': '¿Ejecutar “{action}”?',
  'std.module.custom.actionAccepted': 'Acción aceptada.',
  'std.module.custom.actionRejected': 'El PLC rechazó la acción.',
  'std.release.configBlocked': 'Escritura de configuración bloqueada',
  'std.release.stopBlocked': 'Paro bloqueado',
  'std.release.resetBlocked': 'Reinicio bloqueado',
  'std.guidance.step': 'Paso {number} · {name}',
  'std.guidance.acknowledge': 'Confirmar',
  'std.guidance.forcedNotice':
      'Este paso le está esperando. Lea las instrucciones, complete cualquier '
          'decisión y confirme para continuar.',
  'std.module.editor.guidanceMode': 'Cuándo se abre automáticamente',
  'std.module.editor.guidanceModeOptional':
      'Opcional: el operador puede cerrarla y seguir trabajando',
  'std.module.editor.guidanceModeForced':
      'Forzada: debe confirmarse (decisiones, confirmaciones de seguridad)',
  'std.module.editor.guidanceModeHelp':
      'Use Forzada solo cuando el paso realmente espera al operador, como '
          'seleccionar un modelo de cambio o confirmar que es seguro abrir las '
          'puertas. Bloquear el panel sin necesidad enseña a descartar la guía '
          'sin leerla.',
  'std.moduleType.separator': 'Separador',
  'std.moduleType.separator.name': 'Separador',
  'std.moduleType.separator.description':
      'Separador/tope que libera portapiezas de uno en uno',
  'std.command.separate': 'Separar',
  'std.command.openClose': 'Abrir / Cerrar',
  'std.error.unsupportedSeparatorCommand': 'Comando de separador no admitido',
  'std.error.separatorNoCarrierAt': 'No hay portapiezas en el separador',
  'std.error.separatorCarrierNotCleared':
      'El portapiezas no liberó el separador',
  'std.error.separatorCarrierNotArrived':
      'El portapiezas no llegó tras el separador',
  'std.error.separatorSonNotCleared':
      'El portapiezas no liberó el sensor posterior',
  'std.error.separatorNotOpenedFb': 'El separador no confirmó apertura',
  'std.moduleType.axis': 'Eje',
  'std.moduleType.axis.name': 'Eje',
  'std.moduleType.axis.description':
      'Eje servo accionado mediante PLCopen Motion',
  'std.moduleType.visionCamera': 'Cámara de visión',
  'std.moduleType.visionCamera.name': 'Cámara de visión',
  'std.moduleType.visionCamera.description':
      'Sensor de visión disparado mediante un protocolo de líneas',
  'std.moduleType.codeReader': 'Lector de códigos',
  'std.moduleType.codeReader.name': 'Lector de códigos',
  'std.moduleType.codeReader.description':
      'Lector de códigos de barras/DataMatrix disparado mediante un protocolo de líneas',
  'std.moduleType.robot': 'Robot',
  'std.moduleType.robot.name': 'Robot',
  'std.moduleType.robot.description':
      'Robot mandado por identificadores de posición a través de su conector',
  'std.command.home': 'Referenciar',
  'std.command.measure': 'Medir',
  'std.state.analogInputValid': 'Señal válida',
  'std.state.analogInputInRange': 'En rango',
  'std.state.analogInputStable': 'Estable',
  'std.state.robotBrakeTestDue': 'Prueba de frenos pendiente',
  'std.state.robotSafeReferenceDue': 'Recorrido de referencia seguro pendiente',
  'std.config.analogInputRef1': 'Referencia de ajuste 1',
  'std.config.analogInputRef2': 'Referencia de ajuste 2',
  'std.config.analogInputMeas1': 'Medido de ajuste 1',
  'std.config.analogInputMeas2': 'Medido de ajuste 2',
  'std.config.analogInputTare': 'Tara',
  'std.moduleType.analogInput': 'Entrada analógica',
  'std.moduleType.analogInput.name': 'Entrada analógica',
  'std.moduleType.analogInput.description':
      'Mide un canal analógico: escalado, ajustado, tarado y juzgado por estabilidad.',
  'std.error.unsupportedAnalogInputCommand': 'Comando de entrada analógica no admitido.',
  'std.error.analogInputUnderRange':
      'El valor medido está por debajo del rango configurado.',
  'std.error.analogInputOverRange':
      'El valor medido está por encima del rango configurado.',
  'std.error.analogInputSignalInvalid': 'La señal de entrada analógica no es válida.',
  'std.error.analogInputAdjustmentInvalid':
      'El ajuste de dos puntos es implausible y fue rechazado.',
  'std.error.analogInputNotStable':
      'La entrada analógica no se estabilizó dentro del tiempo de medida.',
  'std.moduleType.analogOutput': 'Salida analógica',
  'std.moduleType.analogOutput.name': 'Salida analógica',
  'std.moduleType.analogOutput.description':
      'Impulsa un canal analógico a un punto de consigna acotado y liberado.',
  'std.command.set': 'Fijar',
  'std.command.moveRelative': 'Mover relativo',
  'std.command.stepPositive': 'Paso +',
  'std.command.stepNegative': 'Paso -',
  'std.config.analogOutputManualTarget': 'Punto de consigna manual',
  'std.config.axisManualStep': 'Paso manual',
  'std.error.unsupportedAnalogOutputCommand': 'Comando de salida analógica no admitido.',
  'std.error.analogOutputTargetOutOfRange':
      'El punto de consigna está fuera de la banda aceptada.',
  'std.error.analogOutputConfigurationInvalid':
      'La configuración de la salida analógica no es válida.',
  'std.error.axisPositionUndeclared':
      'El movimiento nombra una posición que esta instalación nunca declaró.',
  'std.error.axisSpeedScaleOutOfRange':
      'La escala de velocidad está fuera de la banda configurada.',
  'std.error.axisConfigurationInvalid':
      'La configuración de la banda de velocidad del eje no es válida.',
  'std.error.axisManualStepNotSet':
      'El paso manual no está fijado; se rechaza el paso.',
  'std.error.curveWindowViolated':
      'La curva medida no pasó por una ventana o la cruzó por un borde incorrecto.',
  'std.error.curveEnvelopeViolated':
      'La curva medida cruzó su envolvente.',
  'std.error.curveIncomplete':
      'La curva medida terminó antes de poder evaluarse.',
  'std.error.curveSpecInvalid': 'La especificación de la curva no es válida.',
  'std.command.moveTo': 'Mover a',
  'std.config.axisTaughtPosition': 'Posición enseñada',
  'std.command.jogPositive': 'Mover +',
  'std.command.jogNegative': 'Mover −',
  'std.command.robotRunPath': 'Ejecutar trayectoria',
  'std.command.robotRunPallet': 'Ejecutar paletizado',
  'std.command.robotMoveTemplate': 'Mover por plantilla',
  'std.command.robotMoveFromArea': 'Mover desde el área actual',
  'std.command.robotSetTool': 'Seleccionar herramienta',
  'std.command.robotSetFrame': 'Seleccionar marco',
  'std.command.robotReconnect': 'Reconectar',
  'std.command.robotRequestMode': 'Solicitar modo',
  'std.command.robotSetPayload': 'Seleccionar carga',
  'std.command.robotBrakeTest': 'Prueba de frenos',
  'std.command.robotSafeReference': 'Recorrido de referencia seguro',
  'std.error.unsupportedAxisCommand': 'Comando de eje no admitido',
  'std.error.axisNotBound': 'Referencia de eje no vinculada',
  'std.error.axisDriveFault': 'El variador notificó un fallo',
  'std.error.axisMoveTimeout': 'El movimiento no terminó a tiempo',
  'std.error.robotLinkDown': 'Sin conexión con el controlador del robot',
  'std.error.robotControllerFault':
      'El controlador del robot notificó un fallo',
  'std.error.robotPointUnreachable':
      'El robot no puede alcanzar el punto indicado',
  'std.error.axisJogNotEnabled':
      'Movimiento manual rechazado: dispositivo de habilitación no accionado',
  'std.error.axisTaughtPositionLost':
      'Posición enseñada perdida; usando valores por defecto',
  'std.error.axisJogReleased':
      'Movimiento manual detenido: ya no se recibe la petición',
  'std.error.robotBusy': 'El robot aún está ejecutando el comando anterior',
  'std.error.robotNotPowered':
      'Los accionamientos del robot no tienen potencia',
  'std.error.robotPathRangeInvalid':
      'El rango de segmentos de la trayectoria no es válido',
  'std.error.robotNestInvalid': 'El número de nido del paletizado no es válido',
  'std.error.robotJogParamInvalid':
      'El eje o la dirección de movimiento manual no son válidos',
  'std.error.robotMoveTimeout': 'El movimiento del robot no terminó a tiempo',
  'std.error.robotNotReferenced': 'Movimiento del robot antes de referenciar',
  'std.error.robotModeNotPermitted':
      'El modo del controlador no permite este comando',
  'std.error.robotProtectiveStop':
      'Disparada la protección de colisión del robot',
  'std.error.robotSpeedScaleOutOfRange':
      'Velocidad del robot fuera de la banda configurada',
  'std.error.robotResumeInvalid':
      'El robot no puede reanudar: se movió mientras estaba en espera',
  'std.error.unsupportedRobotCommand': 'Comando de robot no admitido',
  'std.error.robotNoRoute': 'No hay ruta entre estas posiciones',
  'std.error.robotNoHelpForNest':
      'No hay trayecto de aproximación para esta posición',
  'std.error.robotConfigurationInvalid':
      'La configuración del robot no es válida (banda de velocidad, límites, modo por defecto o tiempos).',
  'std.error.robotSafetyDropped':
      'Se perdió la señal de seguridad del robot; se detuvo y se desconectó su potencia.',
  'std.error.robotSafetyNotPermitted':
      'La señal de seguridad del robot no está presente; no se solicita potencia ni movimiento.',
  'std.error.robotModeNotGranted':
      'El controlador del robot no concedió el modo de operación solicitado.',
  'std.error.robotModeRequestInvalid': 'El modo de operación solicitado no es válido.',
  'std.error.robotRequestRefused':
      'El conector del robot rechazó la solicitud sin indicar el motivo.',
  'std.error.robotCommandNotOffered':
      'El controlador del robot conectado no ofrece este comando.',
  'std.error.robotPointNotGiven': 'El comando no indica ningún punto, trayectoria o palé.',
  'std.error.robotPointUnknown':
      'El punto, la trayectoria o el palé no está programado en el controlador del robot.',
  'std.error.robotRoutineNotPassed':
      'La prueba de frenos o el recorrido de referencia seguro terminó con el controlador aún solicitándolo.',
  'std.error.axisTargetOutOfRange': 'Destino fuera de los límites de software',
  'std.error.axisNotHomed': 'Movimiento solicitado antes de referenciar',
  ...reasonSpanish,
  'std.app.title': 'Fraktal HMI',
  'std.decision.defaultSuffix': ' (por defecto)',
  'std.connection.loadingLocked':
      'La interfaz de operador permanece bloqueada hasta que termine el arranque.',
  'std.connection.connectingLocked':
      'La operación está deshabilitada hasta que haya una conexión activa con el PLC.',
  'std.module.sectionAccessHelp':
      'Acceso mínimo necesario para ver cada sección de este módulo.',
  'std.module.pdfOnly': 'Seleccione un archivo PDF.',
  'std.module.pdfTooLarge': 'El PDF supera el tamaño máximo configurado.',
  'std.moduleType.clamp': 'Sujeción',
  'std.moduleType.clamp.name': 'Sujeción',
  'std.moduleType.clamp.description':
      'Coordina los actuadores de sujeción y verifica el estado sujeto o suelto.',
  'std.moduleType.powerGroup': 'Grupo de potencia de control',
  'std.moduleType.powerGroup.name': 'Grupo de potencia de control',
  'std.moduleType.powerGroup.description':
      'Controla un grupo de potencia funcional sujeto al permiso de seguridad y del bus de campo.',
  'std.moduleType.cylinder': 'Cilindro',
  'std.moduleType.cylinder.name': 'Cilindro',
  'std.moduleType.cylinder.description':
      'Controla un cilindro neumático de dos posiciones con señal de posición.',
  'std.moduleType.configurableCylinder': 'Cilindro configurable',
  'std.moduleType.configurableCylinder.name': 'Cilindro configurable',
  'std.moduleType.configurableCylinder.description':
      'Controla un cilindro neumático configurable con una disposición de sensores validada.',
  'std.moduleType.twoHand': 'Inicio bimanual',
  'std.moduleType.twoHand.name': 'Inicio bimanual',
  'std.moduleType.twoHand.description':
      'Publica el estado de los botones y una señal funcional de inicio a partir del resultado del mando bimanual certificado.',
  'std.moduleType.digitalInput': 'Entrada digital',
  'std.audit.dataAccessDenied': 'Acceso a la configuración denegado.',
  'std.error.lineDataStale':
      'La configuración de línea no se ha actualizado desde su propietario dentro del plazo declarado.',
  'std.audit.shiftClosed': 'Turno cerrado.',
  'std.error.configSetDeleteRefused':
      'No se borró el conjunto de parámetros: no existe o se está escribiendo.',
  'std.release.insufficientStartStop':
      'Acceso insuficiente para Iniciar/Detener.',
  'std.release.manualReset':
      'Hay una alarma activa de restablecimiento manual: debe restablecerla.',
  'std.release.controlPowerOff': 'La potencia de control está desconectada.',
  'std.release.notRunnable':
      'La unidad no está en un modo que pueda ejecutarse.',
  'std.release.insufficientAction': 'Acceso insuficiente para esta acción.',
  'std.release.changeoverRunning':
      'No se permite el cambio de modelo en marcha: detenga primero.',
  'std.release.noBlockingAlarm':
      'No hay ninguna alarma bloqueante que restablecer.',
  'std.release.manualModeRequired': 'La unidad debe estar en modo MANUAL.',
  'std.release.insufficientManual':
      'Acceso insuficiente para comandos manuales.',
  'std.release.outsideAssignment': 'La unidad no está asignada a esta HMI.',
  'std.release.modeChangePending': 'Hay un cambio de modo pendiente.',
  'std.release.modeChangeAlreadyPending': 'Ya hay un cambio de modo pendiente.',
  'std.release.manualHasNoAutoSequence':
      'El modo MANUAL no tiene secuencia automática.',
  'std.release.unitNotReady': 'La unidad no está lista (no está en reposo).',
  'std.release.controlDomainNotReady':
      'El dominio de control asignado no está listo (seguridad, potencia o rearme).',
  'std.command.powerOn': 'Conectar potencia',
  'std.command.powerOff': 'Desconectar potencia',
  'std.command.extend': 'Extender',
  'std.command.retract': 'Retraer',
  'std.command.toHome': 'A inicio',
  'std.command.toWork': 'A trabajo',
  'std.command.clamp': 'Sujetar',
  'std.command.unclamp': 'Soltar',
  'std.command.trigger': 'Disparar',
  'std.command.triggerRead': 'Disparar lectura',
  'std.manual.commandAccepted': 'Comando manual aceptado y registrado.',
  'std.manual.commandRejected':
      'Comando manual rechazado. Revise las condiciones de liberación.',
  'std.error.recipeSchemaInvalid':
      'Falló la validación del esquema de la receta.',
  'std.error.unsupportedCylinderCommand': 'Comando de cilindro no admitido.',
  'std.error.unsupportedManualTarget': 'Destino de comando manual no admitido.',
  'std.error.cylinderBothSensors':
      'Los dos sensores de posición del cilindro están activos.',
  'std.error.cylinderRetractTimeout':
      'El cilindro no llegó a la posición retraída.',
  'std.error.cylinderExtendTimeout':
      'El cilindro no llegó a la posición extendida.',
  'std.error.cylinderHomeTimeout': 'El cilindro no llegó a inicio a tiempo.',
  'std.error.cylinderWorkTimeout': 'El cilindro no llegó a trabajo a tiempo.',
  'std.error.cylinderConfigurationInvalid':
      'La cantidad de sensores, la carrera o el tiempo límite del cilindro no son válidos.',
  'std.error.cylinderSensorDiscrepancy':
      'Los sensores de posición redundantes del cilindro no coinciden.',
  'std.error.cylinderPositionImplausible':
      'Las posiciones de inicio y de trabajo del cilindro están confirmadas a la vez.',
  'std.error.undefinedStep':
      'El módulo entró en un paso de secuencia no definido.',
  'std.error.powerEnableWithheld':
      'El permiso de seguridad o el estado del bus de campo impidió conectar la potencia de control.',
  'std.error.unsupportedPowerCommand':
      'Comando de potencia de control no admitido.',
  'std.error.powerOnFeedbackTimeout':
      'No llegó a tiempo la confirmación de potencia de control conectada.',
  'std.error.powerOffFeedbackTimeout':
      'No llegó a tiempo la confirmación de potencia de control desconectada.',
  'std.error.undefinedPowerStep':
      'El módulo de potencia de control entró en un paso de secuencia no definido.',
  'std.error.unsupportedClampCommand': 'Comando de sujeción no admitido.',
  'std.error.unexpectedVisionReply':
      'El dispositivo de visión dio una respuesta inesperada.',
  'std.error.heartbeatBadReply':
      'El dispositivo rechazó la señal de vida o dio una respuesta incorrecta.',
  'std.error.heartbeatResultInvalid':
      'El resultado de la señal de vida no es válido.',
  'std.error.heartbeatLapsed':
      'Se agotó el tiempo de la señal de vida del dispositivo.',
  'std.error.deviceConnectionNotConfigured':
      'El canal o la dirección del dispositivo no están configurados.',
  'std.error.deviceResponseOverflow':
      'Una respuesta del dispositivo sin terminador superó el búfer de recepción.',
  'std.error.transportChannelFault':
      'Falló el canal de comunicación del dispositivo.',
  'std.error.byteChannelStateInvalid':
      'El estado del canal de datos no es válido.',
  'std.error.deviceResponseTimeout':
      'El dispositivo no respondió dentro de su tiempo de respuesta.',
  'std.error.deviceNotConnected':
      'Se hizo una solicitud con el dispositivo desconectado.',
  'std.error.twoHandHasNoCommand':
      'El módulo de estado bimanual no acepta comandos.',
  'std.interlock.directionPermitted':
      'La dirección ordenada del cilindro está permitida.',
  'std.diagnostic.stepStalled':
      'El paso de secuencia activo está esperando una condición.',
  'std.step.current': 'Paso {number} · {name}',
  'std.step.awaitingModule': 'Esperando: {module}',
  'std.step.awaitingCondition': 'Esperando \'{condition}\' = FALSE',
  'std.step.expectedMaximum': 'Previsto ≤ {seconds} s',
  'std.audit.loginFailed': 'Inicio de sesión fallido',
  'std.audit.login': 'Inicio de sesión',
  'std.audit.logout': 'Cierre de sesión',
  'std.audit.autoLogout': 'Cierre de sesión automático',
  'std.audit.accessDenied': 'Acceso denegado',
  'std.audit.accessPolicyRecordInvalid':
      'El registro de recuperación de la política de acceso es ilegible; revise los niveles de acceso',
  'std.audit.accessPolicyRestored':
      'Política de acceso restaurada desde su registro',
  'std.audit.manualCommandWrongMode':
      'Comando manual rechazado porque la unidad no está en MANUAL.',
  'std.audit.manualCommandAccepted': 'Comando manual aceptado.',
  'std.audit.manualCommandRejected': 'Comando manual rechazado.',
  'std.audit.channelForced': 'Canal de salida forzado.',
  'std.audit.channelForceCleared': 'Forzado del canal de salida retirado.',
  'std.audit.channelForceRejected': 'Forzado del canal de salida rechazado.',
  'std.audit.forcesWithdrawn':
      'Forzados de salida retirados: la unidad salió de MANUAL en reposo.',
  'std.audit.oeeReset': 'Contadores OEE restablecidos.',
  'std.audit.configSetApplied': 'Conjunto de parámetros aplicado.',
  'std.audit.alarmShelved': 'Alarma aplazada.',
  'std.audit.alarmUnshelved': 'Aplazamiento de alarma retirado.',
  // Texts the HMI itself shows.
  'std.common.add': 'Añadir',
  'std.common.remove': 'Quitar',
  'std.common.discard': 'Descartar',
  'std.common.copy': 'Copiar',
  'std.common.dismiss': 'Cerrar aviso',
  'std.common.default': 'Predeterminado',
  'std.common.readOnly': 'solo lectura',
  'std.access.dataClasses': 'Clases de datos',
  'std.access.dataClassesHelp':
      'Un valor de una clase necesita el nivel de su clase, o el suyo propio si es más alto.',
  'std.access.write': 'Escribir',
  'std.access.read': 'Leer',
  'std.access.logoutUser': 'Cerrar la sesión de {user} ({level})',
  'std.config.dataClass': 'Clase de datos',
  'std.config.set.unreachable': 'La solicitud no llegó al PLC',
  'std.config.set.refused': 'Rechazado por el PLC',
  'std.config.set.model': 'Juego de modelo',
  'std.config.set.station': 'Juego de estación',
  'std.config.set.line': 'Juego de línea',
  'std.config.set.exportRefused': 'El PLC rechazó la exportación',
  'std.config.set.importTitle': 'Importar juego de parámetros',
  'std.config.set.importHint': 'Pegue un juego exportado (líneas JSON)',
  'std.config.set.imported': 'Juego de parámetros importado',
  'std.config.set.needsLevel':
      'Los juegos de parámetros requieren el nivel CONFIG_SET',
  'std.config.set.newName': 'Nombre del nuevo juego',
  'std.config.set.saved': 'Juego de parámetros guardado',
  'std.config.set.noListing': 'El PLC no devolvió la lista de juegos.',
  'std.config.set.empty': 'No hay juegos de parámetros guardados.',
  'std.config.set.values': 'valores',
  'std.config.set.clockUnsynchronized': 'reloj no sincronizado',
  'std.config.set.loadHelp': 'Cargar (sustituye los valores actuales)',
  'std.config.set.loaded': 'Juego de parámetros cargado',
  'std.config.set.deleted': 'Juego de parámetros eliminado',
  'std.history.noMatch': 'No hay eventos que coincidan',
  'std.release.decisionBlocked': 'Respuesta a la decisión bloqueada',
  'std.release.modeChangeBlocked': 'Cambio de modo bloqueado',
  'std.release.runStyleBlocked': 'Cambio del estilo de marcha bloqueado',
  'std.release.stepBlocked': 'Paso bloqueado',
  'std.release.holdToRunBlocked': 'Marcha mantenida bloqueada',
  'std.release.lampTestBlocked': 'Prueba de lámparas bloqueada',
  'std.release.controlPowerBlocked': 'Tensión de mando bloqueada',
  'std.release.oeeResetBlocked': 'Restablecimiento de OEE bloqueado',
  'std.release.changeoverBlocked': 'Cambio de modelo bloqueado',
  'std.release.shelveBlocked': 'Aplazamiento bloqueado',
  'std.release.unshelveBlocked': 'Retirada del aplazamiento bloqueada',
  'std.release.nowReleased': 'Ya está liberado: puede continuar',
  'std.release.bypassable': ' (se puede anular)',
  'std.timing.total': 'Total',
  'std.timing.work': 'Trabajo',
  'std.timing.wait': 'Espera',
  'std.timing.waitUpstream': 'Espera ↑ (sin piezas)',
  'std.timing.waitDownstream': 'Espera ↓ (salida bloqueada)',
  'std.timing.waitOperator': 'Espera al operador',
  'std.timing.waitExternal': 'Espera externa',
  'std.timing.step': 'Paso',
  'std.timing.name': 'Nombre',
  'std.timing.start': 'Inicio',
  'std.timing.duration': 'Duración',
  'std.timing.allFiltered': 'Todas las clases de tiempo están ocultas',
  'std.timing.pickCycle': 'Señale o toque un ciclo para ver su reparto',
  'std.timing.count': 'Cantidad',
  'std.timing.last': 'Último',
  'std.timing.minimum': 'Mín.',
  'std.timing.average': 'Media',
  'std.timing.maximum': 'Máx.',
  'std.timing.stepPareto': 'Pareto de pasos (media, marca de máximo)',
  'std.health.healthy': 'CORRECTO',
  'std.health.attention': 'ATENCIÓN',
  'std.health.testing': 'PROBANDO',
  'std.health.lampTest': 'Prueba de lámparas',
  'std.health.signalTower': 'Torre de señales',
  'std.clock.unsynchronizedChip': 'HORA SIN SINCRONIZAR',
  'std.safety.ready': 'LISTO',
  'std.safety.safeState': 'ESTADO SEGURO',
  'std.safety.bridgeActive': 'PUENTE POR LLAVE ACTIVO',
  'std.safety.mutingActive': 'MUTING ACTIVO',
  'std.safety.resetRequired': 'Se requiere el rearme de seguridad físico',
  'std.power.controlOn': 'Conectar mando',
  'std.power.controlOff': 'Desconectar mando',
  'std.power.rearmRequired': 'Se requiere un rearme intencionado',
  'std.power.rearm': 'REARME',
  'std.link.linked': 'Dispositivo conectado',
  'std.link.lost': 'Conexión perdida',
  'std.link.noHeartbeat': 'Sin señal de vida',
  'std.link.live': 'En línea',
  'std.link.connecting': 'Conectando',
  'std.link.stale': 'Datos antiguos',
  'std.link.offline': 'Sin conexión',
  'std.motion.homed': 'REFERENCIADO',
  'std.motion.notHomed': 'SIN REFERENCIAR',
  'std.nameplate.manufacturer': 'Fabricante',
  'std.nameplate.product': 'Producto',
  'std.nameplate.serial': 'N.º de serie',
  'std.nameplate.year': 'Año',
  'std.nameplate.hardware': 'Hardware',
  'std.nameplate.firmware': 'Firmware',
  'std.nameplate.software': 'Software',
  'std.nameplate.orderCode': 'Referencia de pedido',
  'std.nameplate.docs': 'Documentos',
  'std.shift.title': 'Turnos',
  'std.shift.since': 'desde',
  'std.shift.noneClosed': 'Todavía no se ha cerrado ningún turno.',
  'std.shift.from': 'Desde',
  'std.shift.to': 'Hasta',
  'std.shift.good': 'Buenas',
  'std.shift.rework': 'Retrabajo',
  'std.shift.boundaryUnsynchronized':
      'El cambio de turno ocurrió con el reloj sin sincronizar',
  'std.shift.manualReset':
      'Los contadores se restablecieron a mano durante este turno',
  'std.shift.truncated':
      'El controlador ya no conserva los turnos más antiguos.',
  'std.oee.reset': 'Restablecer OEE (inicio de turno, se registra)',
  'std.oee.availability': 'Disponibilidad',
  'std.oee.performance': 'Rendimiento',
  'std.oee.quality': 'Calidad',
  'std.verdict.rework': 'RETRABAJO',
  'std.notes.videoTooLarge': 'El vídeo supera los {limit} MiB.',
  'std.notes.recordVideo': 'Grabar vídeo',
  'std.notes.takePhoto': 'Hacer foto',
  'std.notes.choosePhoto': 'Elegir foto',
  'std.notes.videoLimit': 'Hasta {s} s, sin sonido',
  'std.notes.noteOnFault': 'Nota sobre: {fault}',
  'std.notes.add': 'Añadir nota',
  'std.notes.title': 'Notas de campo',
  'std.notes.showAll': 'Mostrar las {n}',
  'std.notes.cameraAllowTitle': '¿Permitir la cámara en este panel?',
  'std.notes.cameraAllowHelp':
      'Los técnicos podrán hacer fotos y grabar vídeos para las notas de campo. Siga las normas de fotografía de su planta: sin personas ni pantallas con datos personales. Las fotos se pueden difuminar antes de guardarlas; los vídeos no, y se graban sin sonido.',
  'std.notes.cameraAllow': 'Permitir cámara',
  'std.notes.cameraSetting': 'Cámara para notas de campo',
  'std.notes.cameraSettingHelp':
      'Captura de fotos y vídeos en este panel. Para ver las notas no hace falta.',
  'std.notes.cameraUnsupported':
      'Esta plataforma no admite cámara; las fotos se pueden elegir desde archivos.',
  'std.notes.storage': 'Almacenamiento multimedia en este panel',
  'std.notes.storageUsed': '{used} MiB usados de {quota} MiB',
  'std.notes.levels': 'Quién puede añadir notas (todos los paneles)',
  'std.notes.levelFault': 'Notas de fallo',
  'std.notes.levelGuidance': 'Notas de pasos de guía',
  'std.notes.onStep': 'Notas de este paso',
  'std.notes.noteOnStep': 'Nota sobre el paso {step}',
  'std.notes.thisStep': 'Este paso',
  'std.notes.noneOnStep': 'Este paso todavía no tiene notas.',
  'std.notes.count': '{n} nota(s) de campo',
  'std.notes.scopeModule': 'Este módulo: {path}',
  'std.notes.scopeType': 'Todos los módulos de tipo {type}',
  'std.notes.none': 'Todavía no hay notas de campo.',
  'std.notes.editText': 'Editar texto',
  'std.notes.editDrawing': 'Editar dibujo',
  'std.notes.edited': 'editada {when}',
  'std.notes.storeFull':
      'El almacenamiento multimedia de este panel está lleno. Pida a un administrador que amplíe la cuota o quite notas antiguas.',
  'std.notes.saveFailed': 'No se pudo guardar la nota.',
  'std.notes.deleteTitle': '¿Eliminar esta nota?',
  'std.notes.deleteHelp':
      'La nota se oculta de inmediato. Su registro y sus archivos se conservan 180 días y después se eliminan.',
  'std.notes.saveVideo': 'Guardar el vídeo en un archivo',
  'std.notes.photoUnreadable': 'No se pudo leer esta foto.',
  'std.notes.photoAbsent': 'Esta foto todavía no está en este panel.',
  'std.notes.videoAbsent': 'Este vídeo todavía no está en este panel.',
  'std.notes.videoUnplayable': 'Este panel no puede reproducir el vídeo.',
  'std.notes.pause': 'Pausar',
  'std.notes.play': 'Reproducir',
  'std.notes.adminOnlyCamera': 'Solo un administrador puede activar la cámara.',
  'std.notes.scope': 'Mostrar esta nota en',
  'std.notes.textHint': '¿Qué encontró o hizo?',
  'std.notes.cameraOffAdmin':
      'La captura con cámara está desactivada en este panel. Hacer foto la activa.',
  'std.notes.cameraOff':
      'La captura con cámara está desactivada en este panel. Un administrador puede activarla en Ajustes.',
  'std.notes.storeNearlyFull':
      'El almacenamiento multimedia de este panel supera el 80 %.',
  'std.notes.browserMayClear':
      'Este navegador puede borrar las fotos y los vídeos guardados.',
  'std.notes.save': 'Guardar nota',
  'std.notes.photoReady': 'Foto lista',
  'std.notes.videoReady': 'Vídeo, {s} s',
  'std.fieldbus.unavailable':
      'Este transporte no ofrece diagnóstico del bus de campo.',
  'std.fieldbus.selectNode': 'Seleccione un nodo para ver sus E/S',
  'std.photo.discardTitle': '¿Descartar esta foto?',
  'std.photo.discardHelp':
      'La foto y sus cambios no se guardan en ningún sitio.',
  'std.photo.keepEditing': 'Seguir editando',
  'std.photo.textLabel': 'Etiqueta de texto',
  'std.photo.select': 'Seleccionar',
  'std.photo.pen': 'Lápiz',
  'std.photo.arrow': 'Flecha',
  'std.photo.text': 'Texto',
  'std.photo.crop': 'Recortar',
  'std.photo.blur': 'Difuminar',
  'std.photo.pixelate': 'Pixelar',
  'std.photo.edit': 'Editar foto',
  'std.photo.rotate': 'Girar',
  'std.photo.redactHelp':
      'Difumine o pixele las caras y las pantallas antes de guardar. Difuminar, pixelar y recortar son permanentes una vez guardado.',
  'std.photo.saveFailed': 'No se pudo guardar la foto: {reason}',
  'std.photo.applyCrop': 'Aplicar recorte',
  'std.photo.openFailed': 'No se pudo abrir la foto: {reason}',
  'std.photo.brushSize': 'Tamaño del pincel',
  'std.photo.tapItem':
      'Toque un elemento dibujado para moverlo, cambiar su tamaño o girarlo.',
  'std.mode.blockedWhy': 'Cambio de modo bloqueado: toque para ver el motivo',
  'std.mode.select': 'Seleccionar modo',
  'std.mode.changeTitle': '¿Cambiar de modo?',
  'std.mode.finishSwitch': 'Terminar y cambiar',
  'std.mode.interruptSwitch': 'Interrumpir y cambiar',
  'std.mode.stepOn': 'Modo paso a paso ACTIVO: toque para marcha continua',
  'std.mode.stepEnable': 'Activar paso a paso',
  'std.mode.holdToRun':
      'Mantener pulsado para marcha (no es función de seguridad)',
  'std.mode.stopping': 'Parando: terminando la secuencia',
  'std.mode.stop': 'Parar (termina la secuencia de forma ordenada)',
  'std.mode.notReleased': 'Sin liberar: toque para ver el motivo',
  'std.mode.run': 'Iniciar el modo',
  'std.module.selectModule': 'Seleccione un módulo',
  'std.module.blockedManualReset':
      'Bloqueado: un evento de restablecimiento manual espera la intervención del operador (8.3)',
  'std.manual.unitNotManual': 'La unidad no está en MANUAL',
  'std.manual.access': 'Acceso MANUAL',
  'std.manual.routed':
      'Pasa por el módulo: los enclavamientos siguen activos (§7.6.1).',
  'std.changeover.controlsNote':
      'Los controles de secuencia y de modo están en la barra de modos.',
  'std.changeover.action': 'Cambio de modelo',
  'std.changeover.title': 'Cambio de modelo: elegir modelo',
  'std.changeover.modelCode': 'Código de modelo',
  'std.changeover.start': 'Iniciar cambio de modelo',
  'std.alarm.shelved': 'APLAZADA',
  'std.alarm.awaitingReset': 'en espera de restablecimiento',
  'std.alarm.closed': 'cerrada',
  'std.alarm.unshelve': 'Retirar el aplazamiento (vuelve a avisar)',
  'std.alarm.shelve':
      'Aplazar el aviso (§8.10, se registra; no afecta al control)',
  'std.alarm.notShelvable':
      'No se puede aplazar: primero hay que racionalizarla (§8.10)',
  'std.alarm.notShelvableWhy':
      'No se puede aplazar: este motivo no tiene registro de racionalización o está marcado como no aplazable (§8.10). Las alarmas de seguridad nunca se pueden aplazar.',
  'std.alarm.shelvedDone':
      'Aplazada 30 min (registrado). No afecta al control: una alarma bloqueante sigue bloqueando.',
  'std.alarm.shelveRefused': 'El PLC rechazó el aplazamiento',
  'std.alarm.showAllActive': 'Mostrar todos los mensajes activos',
  'std.step.starved': 'SIN PIEZAS',
  'std.step.blocked': 'BLOQUEADO',
  'std.nav.showModules': 'Mostrar módulos',
  'std.nav.showFieldbus': 'Mostrar bus de campo',
  'std.config.set.lineTooLong':
      'La línea {line} es más larga de lo que admite el PLC ({maximum})',
  'std.config.set.loadConfirm':
      '¿Cargar "{name}"? Cada valor que contiene sustituye al actual; si se rechaza alguno, no cambia nada.',
  'std.config.set.deleteConfirm': '¿Eliminar "{name}"?',
  'std.timing.cycle': 'Ciclo n.º {number}',
  'std.timing.filteredOne':
      'Oculto: {names} — {hidden} en {steps}; el ciclo sin esa clase dura {rest}',
  'std.timing.filteredMany':
      'Oculto: {names} — {hidden} en {steps}; el ciclo sin esas clases dura {rest}',
  'std.timing.oneStep': '1 paso',
  'std.timing.steps': '{count} pasos',
  'std.timing.trend': 'Tendencia del tiempo de ciclo ({count} ciclos)',
  'std.timing.best': 'mejor {time}',
  'std.timing.totalOf': 'total {time}',
  'std.timing.workOf': 'trabajo {time}',
  'std.timing.command': 'Tiempos de comandos — {module}',
  'std.health.task': 'Tarea {value} µs',
  'std.health.jitter': 'Fluctuación {value} µs',
  'std.health.cpu': 'CPU {value}%',
  'std.health.memory': 'Memoria {value} MB',
  'std.safety.zones': 'Zonas {mask}',
  'std.power.domain':
      'Dominio de control compartido {domain} · afecta a {units}',
  'std.power.thisUnit': 'esta unidad',
  'std.power.safetyPermitted': 'seguridad: permitido',
  'std.power.safetyWithheld': 'seguridad: retenido',
  'std.power.busHealthy': 'bus correcto',
  'std.power.busFault': 'bus en fallo',
  'std.link.lastSeen': 'Visto por última vez: {time}',
  'std.link.justNow': 'ahora mismo',
  'std.link.secondsAgo': 'hace {seconds} s',
  'std.motion.actual': 'Real {value}',
  'std.motion.target': 'Destino {value}',
  'std.part.title': 'Pieza {uid}',
  'std.part.none': '(ninguna)',
  'std.nameplate.documentation': 'Documentación: {url}',
  'std.fieldbus.noChannels': 'Sin canales (acoplador/maestro)',
  'std.fieldbus.linkDown': 'SIN ENLACE',
  'std.fieldbus.forced': 'FORZADO',
  'std.fieldbus.badQuality': 'MALA CALIDAD',
  'std.mode.confirmGraceful':
      'Hay una secuencia en marcha. Terminará el ciclo actual y después cambiará a {mode}.',
  'std.mode.confirmImmediate':
      'Hay una secuencia en marcha. Se interrumpirá de inmediato y después cambiará a {mode}.',
  'std.unit.modelChip': 'Modelo {value}',
  'std.unit.modeChip': 'Modo {value}',
  'std.counter.good': 'Buenas {count}',
  'std.counter.nok': 'NOK {count}',
  'std.counter.rework': 'Retrabajo {count}',
  'std.counter.cycle': 'Ciclo {time} (mejor {best})',
  'std.photo.color.red': 'Rojo',
  'std.photo.color.orange': 'Naranja',
  'std.photo.color.yellow': 'Amarillo',
  'std.photo.color.green': 'Verde',
  'std.photo.color.blue': 'Azul',
  'std.photo.color.white': 'Blanco',
  'std.photo.color.black': 'Negro',
  'std.photo.width.thin': 'Fino',
  'std.photo.width.medium': 'Medio',
  'std.photo.width.thick': 'Grueso',
  'std.severity.high': 'alta',
  'std.severity.medium': 'media',
  'std.severity.low': 'baja',
  'std.resetClass.autoReset': 'restablecimiento automático',
  'std.resetClass.manualReset': 'restablecimiento manual',
  'std.channelDir.input': 'entrada',
  'std.channelDir.output': 'salida',
  'std.channelKind.digital': 'digital',
  'std.channelKind.analog': 'analógico',
  'std.safetyDevice.none': 'ninguno',
  'std.safetyDevice.estop': 'parada de emergencia',
  'std.safetyDevice.guardDoor': 'puerta de protección',
  'std.safetyDevice.lightCurtain': 'cortina óptica',
  'std.safetyDevice.safetyScanner': 'escáner de seguridad',
  'std.safetyDevice.safetyMat': 'alfombra de seguridad',
  'std.safetyDevice.enableSwitch': 'pulsador de habilitación',
  'std.safetyDevice.safetyValve': 'válvula de seguridad',
  'std.safetyDevice.safeDrive': 'accionamiento seguro',
  'std.safetyDevice.safetySensor': 'sensor de seguridad',
  'std.safetyDevice.other': 'otro',
  'std.safetyDevice.twoHandControl': 'mando a dos manos',
  'std.safetyState.unavailable': 'no disponible',
  'std.safetyState.safeState': 'estado seguro',
  'std.safetyState.ready': 'listo',
  'std.safetyState.demand': 'demanda activa',
  'std.safetyState.resetRequired': 'requiere rearme',
  'std.safetyState.fault': 'fallo',
  'std.powerGroup.control': 'mando',
  'std.powerGroup.valveZone': 'zona de válvulas',
  'std.powerGroup.driveGroup': 'grupo de accionamientos',
  'std.powerGroup.heater': 'calefactor',
  'std.powerGroup.processEnergy': 'energía de proceso',
  'std.powerGroup.auxiliary': 'auxiliar',
  'std.powerState.off': 'desconectado',
  'std.powerState.energizing': 'conectando',
  'std.powerState.on': 'conectado',
  'std.powerState.deenergizing': 'desconectando',
  'std.powerState.tripped': 'disparado',
  'std.powerState.fault': 'fallo',
  'std.machineState.producing': 'PRODUCIENDO',
  'std.machineState.idle': 'EN REPOSO',
  'std.machineState.blocked': 'SALIDA BLOQUEADA',
  'std.machineState.starved': 'SIN PIEZAS',
  'std.machineState.down': 'AVERIADA',
  'std.machineState.changeover': 'CAMBIO DE MODELO',
  'std.machineState.stopped': 'PARADA',
  'std.timing.showAll': 'Mostrar todo',
  'std.timing.filterOut': 'Ocultar en el gráfico',
  'std.timing.addBack': 'Mostrar en el gráfico',
  'std.nav.expandMenu': 'Ampliar el menú',
  'std.nav.collapseMenu': 'Contraer el menú',
  'std.nav.allStations': 'Todas las estaciones',
  'std.access.requires': 'Requiere {level}',
  'std.accessLevel.none': 'ninguno',
  'std.accessLevel.operator': 'operador',
  'std.accessLevel.technician': 'técnico',
  'std.accessLevel.engineer': 'ingeniero',
  'std.accessLevel.admin': 'admin',
};

const projectEnglish = <String, String>{
  'project.line.trace': 'MES trace history',
  'project.line.drain': 'Finishing current batch',
  'project.line.offline': 'MES offline • results queued',
  'project.line.contact': 'Engage probes',
  'project.line.test': 'Measure resistance',
  'project.line.retract': 'Retract probes',
  'project.line.expose': 'Capture image',
  'project.line.inspect': 'Check image',
  'project.line.feed': 'Feed lid',
  'project.line.grip': 'Pick up lid',
  'project.line.slide': 'Align lid',
  'project.line.seat': 'Press lid',
  'project.line.withdraw': 'Retract slide',
  'project.line.position': 'Position axes',
  'project.line.supply': 'Blow screw to nose',
  'project.line.lower': 'Lower spindle',
  'project.line.torque': 'Tighten screw',
  'project.line.raise': 'Raise spindle',
  'project.line.park': 'Park axes',
  'project.line.load': 'Load chamber',
  'project.line.close': 'Close door',
  'project.line.clamp': 'Clamp part',
  'project.line.fill': 'Pressurize',
  'project.line.stabilize': 'Stabilize',
  'project.line.measure': 'Measure pressure drop',
  'project.line.vent': 'Vent chamber',
  'project.line.unclamp': 'Release part',
  'project.line.open': 'Open door',
  'project.line.return': 'Return to carrier',
  'project.line.transfer': 'Transfer carrier',
  'project.moduleType.carrierStop': 'Carrier stop',
  'project.moduleType.electricalPosition': 'Electrical test',
  'project.moduleType.electrical': 'Contact fixture',
  'project.moduleType.electricalTester': 'Resistance meter',
  'project.moduleType.testAndAssembly': 'Test and assembly',
  'project.moduleType.visionPosition': 'Vision test',
  'project.moduleType.inspection': 'Inspection',
  'project.moduleType.light': 'Strobe',
  'project.moduleType.lidPosition': 'Lid fitting',
  'project.moduleType.lidAssembly': 'Lid feed and press',
  'project.moduleType.vibratoryBowl': 'Vibratory bowl',
  'project.moduleType.fasteningStation': 'Screw assembly',
  'project.moduleType.fasteningPosition': 'Automatic screwdriver',
  'project.moduleType.fasten': 'Tightening head',
  'project.moduleType.spindle': 'Spindle',
  'project.moduleType.tubeFeeder': 'Tube feeder',
  'project.moduleType.valve': 'Pulse valve',
  'project.moduleType.leakPosition': 'Leak test',
  'project.moduleType.leakChamber': 'Test chamber',
  'project.moduleType.leakTester': 'Leak tester',
  'project.moduleType.motor': 'Motor',
  'project.moduleType.leakStation': 'Leak testing',
  'project.moduleType.handling': 'Robot handling',
  // Emitted by the Siemens binding.
  'project.condition.LoadDone': 'Load position reached',
  'project.condition.ModeStartAirPressureOk': 'Air pressure OK to start',
  'project.condition.RamAirPressureOk': 'Air pressure OK for the ram',
  'project.condition.RamDevicesHealthy': 'Ram, door and slide are fault-free',
  'project.condition.RamGuardClosed': 'Door closed for the ram',
  'project.condition.RamSlideInside': 'Slide inside for the ram',
  'project.condition.RamTwoHandHeld': 'Two-hand control held',
  'project.config.requireTwoHandStart': 'Require two-hand start',
  'project.pressDemo': 'Pneumatic press',
  'project.sequence.invalidStep':
      'The sequence reached a step that does not exist.',
  'project.starter.config.cellTimeout': 'Cell timeout',
  'project.starter.config.dwell': 'Pusher dwell time',
  'project.step.pressHomeDoorAndSlide': 'Home the door and slide',
  'project.step.pressLoadPositionComplete': 'Load position complete',
  'project.step.pressReturnDoor': 'Open the door',
  'project.step.pressReturnRam': 'Retract the ram',
  'project.step.pressReturnSlide': 'Move the slide out',
  'project.step.pressReturnToLoad': 'Return to the load position',
  'project.demo.tab.cellView': 'Cell view',
  'project.demo.guardDoor': 'Guard door',
  'project.demo.clamp': 'Clamp',
  'project.demo.lastCycle': 'Last cycle',
  'project.demo.guidance.title': 'Swap the gripper fingers',
  'project.demo.guidance.steps': '1. Open the north guard door - the valve zones drop out.\n2. Release both quick-change pins and lift the fingers off.\n3. Fit the finger set marked with the new model code.\n4. Push both pins home until they click, then close the guard.\n5. Confirm on the station: "Yes - fingers swapped".',
  'project.demo.guidance.picture': 'Gripper location',
  'project.demo.tile.partsPerHour': 'Parts / h',
  'project.demo.tile.cycle': 'Cycle',
  'project.demo.tile.guard': 'Guard',
  'project.demo.tile.air': 'Air',
  'project.demo.tile.belt': 'Belt',
  'project.demo.tile.cartonsPerMinute': 'Cartons / min',
  'project.demo.tile.glue': 'Glue',
  'project.demo.tab.process': 'Process',
  'project.demo.tab.line': 'Line',
  'project.demo.tab.packing': 'Packing',
  'project.demo.heading.output': 'Output',
  'project.demo.heading.air': 'Compressed air',
  'project.demo.heading.belt': 'Belt',
  'project.demo.heading.glue': 'Hot-melt glue',
  'project.demo.partsPerHour': 'Parts per hour',
  'project.demo.cycleTime': 'Cycle time',
  'project.demo.goodParts': 'Good parts',
  'project.demo.nokParts': 'Rejected',
  'project.demo.supplyPressure': 'Supply pressure',
  'project.demo.clampPressure': 'Clamp pressure',
  'project.demo.airOk': 'Air OK',
  'project.demo.doorClosed': 'Door closed',
  'project.demo.clampClosed': 'Clamp closed',
  'project.demo.partPresent': 'Part present',
  'project.demo.pressureTrend': 'Pressures, last 3 minutes',
  'project.demo.openClamp': 'Open the clamp',
  'project.demo.openCamera': 'Open the camera',
  'project.demo.openReader': 'Open the code reader',
  'project.demo.beltSpeed': 'Belt speed',
  'project.demo.palletAtStop': 'Pallet at stop',
  'project.demo.palletsMoved': 'Pallets moved',
  'project.demo.beltTrend': 'Belt speed, last 3 minutes',
  'project.demo.openLift': 'Open the lift',
  'project.demo.cartonsPerMinute': 'Cartons per minute',
  'project.demo.goodCartons': 'Good cartons',
  'project.demo.glueTemperature': 'Glue temperature',
  'project.demo.cpuLoad': 'Controller CPU load',
  'project.demo.packingTrend': 'Output and glue, last 3 minutes',
  'project.demo.openLabeler': 'Open the labeler',
  // Core §6.11 operator decisions on the AB press. The FIRST option is the
  // one that continues the chain - the emitted logic jumps on anything else.
  'project.decision.changeoverConfirm':
      'Is the tooling and material for this model in place?',
  'project.decision.repeatPosition': 'Drive the load position again',
  'project.decision.scrapPart': 'Scrap the part',
  'project.decision.retryPress': 'Try pressing again',

  // Core §3.8 changeover on the AB press. A model is a set of ParCfg values,
  // so these name products, not screens.
  'project.chain.changeover': 'Changeover',
  'project.model.m100': 'Standard part, 300 ms dwell',
  'project.model.m200': 'Heavy part, 600 ms dwell',
  'project.model.m050': 'Light part, 150 ms dwell',
  'project.mailbox.refused.model_not_declared':
      'This station has no model with that code',
  'project.step.changeoverInitialize': 'Start the changeover',
  'project.step.changeoverValidateModel': 'Waiting for a model to be selected',
  'project.step.changeoverRamUp': 'Raise the press ram to the load position',
  'project.step.changeoverDoorOpen': 'Open the guard door for changeover',
  'project.step.changeoverSlideOutside': 'Move the part slide out of the press',
  'project.step.changeoverConfirm': 'Confirm the tooling and material',
  'project.step.changeoverCommit': 'Apply the model settings',
  'project.step.changeoverComplete': 'The press is set up for this model',

  // The Fraktal/AB press demo. Its keys are the generated station's own,
  // and they differ from the TwinCAT bench above: the AB declaration
  // names its steps without a `press` prefix.
  'project.chain.auto': 'Automatic',
  'project.chain.home': 'Homing',
  'project.chain.manual': 'Manual',

  // Modules the AB press publishes.
  'project.module.door': 'Access door',
  'project.module.partslide': 'Part slide',
  'project.module.partpresentsensor': 'Part-present sensor',
  'project.module.twohand': 'Two-hand start',
  'project.module.airpressuremonitor': 'Air pressure monitor',
  'project.module.press': 'Pneumatic press',
  'project.module.pressram': 'Press ram',

  // Cabinet I/O. The electrical TAG is never localized - it is published
  // verbatim so an alarm cross-links to the fieldbus view; this is the
  // description beside it.
  'project.io.air_above_working': 'Air above 4.5 bar',
  'project.io.air_below_low': 'Air below 0.3 bar',
  'project.io.close_door': 'Close door',
  'project.io.door_closed': 'Door closed',
  'project.io.door_opened': 'Door opened',
  'project.io.embedded': 'Embedded discrete I/O',
  'project.io.estop_not_pressed': 'E-stop panel not pressed',
  'project.io.feeder_backward': 'Feeder backward',
  'project.io.feeder_extended': 'Feeder extended',
  'project.io.feeder_forward': 'Feeder forward',
  'project.io.feeder_retracted': 'Feeder retracted',
  'project.io.lamp_left': 'Left-hand lamp',
  'project.io.lamp_right': 'Right-hand lamp',
  'project.io.open_door': 'Open door',
  'project.io.part_present': 'Part present',
  'project.io.press_down': 'Press down',
  'project.io.press_downward': 'Press downward',
  'project.io.press_up': 'Press up',
  'project.io.press_upward': 'Press upward',
  'project.io.two_hand_left': 'Left two-hand button',
  'project.io.two_hand_right': 'Right two-hand button',

  // Flow-chart steps (§3.13). Rendered verbatim, so operator sentences.
  'project.step.autoComplete': 'Count the cycle and start the next',
  'project.step.autoInitialize': 'Start the automatic cycle',
  'project.step.awaitTwoHandStart':
      'Waiting for a part, air pressure and a two-hand start',
  'project.step.doorClose': 'Close the guard door',
  'project.step.doorOpen': 'Open the guard door',
  'project.step.doorReopen': 'Reopen the guard door',
  'project.step.slideOutsideAfterAbort':
      'Return the part slide outside after abort',
  'project.step.homeComplete': 'Load position established',
  'project.step.homeDoorOpen': 'Open the guard door',
  'project.step.homeInitialize': 'Start homing',
  'project.step.homeRamUp': 'Raise the press ram',
  'project.step.homeSlideOutside': 'Move the part slide outside',
  'project.step.manualIdle': 'Waiting for a manual command',
  'project.step.manualJogExtend': 'Jog the selected module out',
  'project.step.manualJogRetract': 'Jog the selected module back',
  'project.step.notReachedConfirm': 'Confirm before the part is scrapped',
  'project.step.ramDown': 'Press the part',
  'project.step.ramUp': 'Raise the press ram',
  'project.step.recordResult': 'Record the applied dwell',
  'project.step.safeDoorOpen': 'Open the guard door for loading',
  'project.step.safeRamUp': 'Raise the press ram to the load position',
  'project.step.safeSlideOutside': 'Move the part slide out for loading',
  'project.step.scrapPart': 'Scrap the part',
  'project.step.slideInside': 'Move the part slide inside',
  'project.step.transferSettle': 'Let the transfer settle',

  // Why the command mailbox refused a request.
  'project.mailbox.refused.alarm_blocks_start':
      'Reset the active alarm before starting',
  'project.mailbox.refused.command_not_in_catalog':
      'That command is not one this module takes',
  'project.mailbox.refused.module_busy':
      'The module is still running its last command',
  'project.mailbox.refused.step_needs_running_single_step':
      'Step works only while a single-step sequence is running',
  'project.mailbox.refused.hold_needs_running_hold_to_run':
      'Hold-to-run works only while a hold-to-run sequence is running',
  'project.mailbox.refused.access_not_enforced':
      'This station does not manage operator accounts',
  'project.mailbox.refused.decision_out_of_range':
      'That answer is not one of the offered choices',
  'project.mailbox.refused.force_not_permitted':
      'Forcing is only available in Manual with the unit stopped',
  'project.mailbox.refused.force_target_unknown':
      'That output channel is not on this station',
  'project.mailbox.refused.mode_not_declared':
      'This station has no sequence for that mode',
  'project.mailbox.refused.no_config_manifest':
      'This station publishes no configuration',
  'project.mailbox.refused.no_config_sets':
      'This station stores no configuration sets',
  'project.mailbox.refused.no_control_power':
      'This station has no control-power domain',
  'project.mailbox.refused.no_shelving': 'This station does not shelve alarms',
  'project.mailbox.refused.no_hold_run_control':
      'This station has no hold-to-run control for the sequence',
  'project.mailbox.refused.no_hold_to_run':
      'This station has no hold-to-run control for manual commands',
  'project.mailbox.refused.no_oee': 'This station does not accumulate OEE',
  'project.mailbox.refused.no_recipes':
      'This station has no recipes or changeover',
  'project.mailbox.refused.no_release_reports':
      'This station publishes no release report',
  'project.mailbox.refused.no_run_style': 'This station has a single run style',
  'project.mailbox.refused.no_signal_tower': 'This station has no signal tower',
  'project.mailbox.refused.no_step_control':
      'This station does not allow stepping the sequence',
  'project.mailbox.refused.rejected': 'The command was rejected',
  'project.mailbox.refused.target_not_addressable':
      'That target cannot be addressed from here',
  'project.mailbox.refused.unknown_kind': 'Unknown command',
  'project.mailbox.refused.command_ingress_collision':
      'Another request arrived at the same time; send it again',
  'project.mailbox.refused.command_payload_invalid':
      'The request is malformed',
  'project.mailbox.refused.command_sequence_stale':
      'The request is out of sequence; send it again',

  // First-out reasons: what happened, then what to do about it.
  'project.reason.part_not_present': 'No part present',
  'project.reason.two_hand_released': 'Two-hand control released',
  'project.reason.wait_condition': 'Waiting on a condition',
  'project.reason.wait_decision': 'Waiting for an operator decision',
  'project.reason.wait_delay': 'Waiting for a timed delay',
  'project.reason.part_not_present.action': 'Load a part',
  'project.reason.part_not_present.consequence':
      'The cycle waits until a part is loaded',
  'project.reason.two_hand_released.action': 'Hold both start buttons',
  'project.reason.two_hand_released.consequence':
      'Motion is held while the two-hand control is released',
  'project.reason.wait_condition.action':
      'Satisfy the condition the step names',
  'project.reason.wait_condition.consequence':
      'The step is waiting on a condition',
  'project.reason.wait_decision.action': 'Answer the prompt',
  'project.reason.wait_decision.consequence':
      'The step is waiting for an operator decision',
  'project.reason.wait_delay.action': 'No action needed',
  'project.reason.wait_delay.consequence':
      'The step is waiting for a timed delay',

  // Press feature-bench keys. Step names and conditions the §3.13 flow chart and
  // the first-out diagnostic render verbatim, so they are operator sentences.
  'project.step.pressSlideInside': 'Move the part slide inside',
  'project.step.pressSlideOutsideAfterAbort':
      'Return the part slide outside after abort',
  'project.step.pressDoorClose': 'Close the access door',
  'project.step.pressDoorOpen': 'Open the access door',
  'project.step.pressDoorReopen': 'Reopen the access door',
  'project.step.pressRamDown': 'Drive the press ram down',
  'project.step.pressRamUp': 'Raise the press ram',
  'project.step.pressNotReachedConfirm':
      'Waiting for the operator to confirm the incomplete stroke',
  'project.step.pressScrapPart': 'Scrap the part and return it',
  'project.step.pressParallelWork': 'Run the parallel work branch',
  'project.step.pressAwaitParallelBranch': 'Wait for the parallel branch',
  'project.step.pressAwaitParallelJoin':
      'Wait for the parallel branches to join',
  'project.step.bothPositions': 'Both positions reached',
  'project.condition.pressRamExtended': 'Press ram extended',
  'project.condition.pressFailureConfirmation':
      'Operator confirmation of the press failure',
  'project.condition.twoHandHeldDuringDoorClose':
      'Two-hand control held while the door closes',
  'project.decision.pressNotReached':
      'The ram did not reach its position. Scrap the part, or return it for another attempt?',
  'project.decision.confirmScrapAndReturn': 'Scrap the part and return it',
  'project.warning.twoHandReleasedDuringDoorClose':
      'Two-hand control was released while the door was closing; the door stops until it is held again.',
  'project.error.pressManualHasNoSequence':
      'MANUAL mode runs no sequence on this station; command the devices individually.',
  'project.state.atHome': 'At home position',
  'project.state.pressAtLoadPosition': 'At load position',
  'project.state.pressTwoHandStartReady': 'Ready for a two-hand start',
  // Press bench §3.8a/§3.8b configuration: station and model config.
  'project.config.pressRequireTwoHandStart': 'Require two-hand start',
  'project.config.pressStallGuardMs': 'Step stall guard',
  'project.config.pressSettleTime': 'Press settle time',
  'project.config.modeSwitchTimeout': 'Mode switch timeout',
  'project.config.transferSettleTime': 'Transfer settle time',
  'project.config.idealCycleMs': 'Ideal cycle time (OEE performance)',
  'project.config.degradationPercent': 'Work-time degradation threshold (%)',
  'project.config.baselineWorkMs': 'Baseline work time (degradation watch)',
  'project.io.el6001Status': 'RS232 terminal status word',
  'project.io.el6001Ctrl': 'RS232 terminal control word',
  'project.io.el6001DataIn': 'RS232 terminal receive byte',
  'project.io.el6001DataOut': 'RS232 terminal transmit byte',
  'project.module.StationA.name': 'Station A',
  'project.module.StationA.description':
      'Clamp and inspection station for the current product model.',
  'project.module.ConveyorB.name': 'Conveyor B',
  'project.module.ConveyorB.description':
      'Independent material-transfer conveyor.',
  // Core demo (Examples/CoreDemo): two peer clamp-cell roots.
  // Official TwinCAT starter: Cell -> Pusher -> Cylinder.
  'project.starter.cell': 'Cell',
  'project.starter.cellDescription': 'Starter cell with one pusher and one cylinder.',
  'project.starter.pusher': 'Pusher',
  'project.starter.pusherDescription': 'Extends, dwells and retracts one cylinder.',
  'project.starter.dwell': 'Pusher dwell time',
  'project.starter.push': 'Push',
  'project.starter.home': 'Retract to home',
  'project.starter.homed': 'At home position',
  'project.starter.retracted': 'Retracted',
  'project.starter.requiresHome': 'Retract the cylinder with HOME before starting AUTO.',
  'project.starter.sequenceStart': 'Start the sequence',
  'project.starter.sequenceComplete': 'Sequence complete',
  'project.starter.unsupportedMode': 'This mode has no sequence.',
  'project.starter.unsupportedPusherCommand': 'The pusher command is unsupported.',
  // The Siemens TIA starter (Starter/src/Cell/28_CellChains.scl): HOME and
  // AUTO step names and the condition AUTO waits on.
  'project.step.cellHomeInitialize': 'Start homing',
  'project.step.cellHomeRetract': 'Retract the pusher',
  'project.step.cellHomeComplete': 'Home position reached',
  'project.step.cellAutoInitialize': 'Start the automatic cycle',
  'project.step.cellAutoAwaitRetracted': 'Wait for the pusher to retract',
  'project.step.cellAutoPush': 'Push and retract',
  'project.step.cellAutoCycleEnd': 'Count the cycle and start the next',
  'project.condition.pusherRetracted': 'Pusher retracted',
  // The Allen-Bradley starter (Starter/Starter.L5X): its module, command, configuration and step keys.
  'project.module.cell': 'Cell',
  'project.module.pusher': 'Pusher',
  'project.module.cylinder': 'Cylinder',
  'project.moduleType.cell': 'Starter cell',
  'project.moduleType.pusher': 'Pusher',
  'project.command.push': 'Push',
  'project.config.dwell': 'Dwell time',
  'project.config.cylinder.moveTimeout': 'Cylinder move timeout',
  'project.step.sequenceStart': 'Start the sequence',
  'project.step.home': 'Retract to home',
  'project.step.push': 'Push',
  'project.step.sequenceComplete': 'Sequence complete',
  'project.moduleType.clampCell': 'Clamp cell',
  'project.module.clampCell.name': 'Clamp cell',
  'project.module.clampCell.description':
      'Runs the clamp and unclamp cycle for the configured product.',
  'project.error.clampCellModeHasNoSequence':
      'Only AUTO runs a sequence on this cell; command the clamp individually in MANUAL.',
  'project.reason.cylinderTimeout':
      'Cylinder did not reach the commanded position.',
  'project.reason.airPressureLow':
      'Air pressure is below the operating threshold.',
  'project.reason.toolChange': 'Tool change advised.',
  'project.status.awaitingReset': 'Cleared — awaiting operator reset.',
  'project.status.clampStep': 'Clamping part.',
  'project.status.transporting': 'Transporting.',
  'project.status.heartbeatLost': 'Heartbeat lapsed.',
  'project.reason.clampNotConfirmed': 'Clamp not confirmed.',
  'project.interlock.cylinderPosition': 'Cylinder is not at position.',
  'project.interlock.areaSafe': 'The working area is safe.',
  'project.command.toHome': 'To Home',
  'project.command.toWork': 'To Work',
  'project.step.transport': 'Transport',
  'project.step.clampCellStart': 'Start the cycle',
  'project.step.clampCellClamp': 'Clamp the part',
  'project.step.clampCellUnclamp': 'Unclamp the part',
  'project.step.clampCellComplete': 'Cycle complete',
  'project.safety.doorNorth': 'North access guard with guard locking.',
  'project.safety.lightCurtain': 'Infeed light curtain, muted while a pallet passes.',
  'project.safety.safeValve': 'Safety-rated pneumatic exhaust valve.',
  'project.hardware.ethercatMaster':
      'Primary real-time fieldbus master for this controller.',
  'project.hardware.ek1100': 'EtherCAT station coupler for the clamp cell.',
  'project.hardware.el1008': 'Eight-channel 24 V DC digital-input terminal.',
  'project.hardware.cx2030':
      'CX2030 controller and EtherCAT master for the training press.',
  'project.hardware.ek1200':
      'EK1200-5000 EtherCAT Box coupler for the press I/O station.',
  'project.hardware.el1809': 'Sixteen-channel 24 V DC digital-input terminal.',
  'project.hardware.el2809': 'Sixteen-channel 24 V DC digital-output terminal.',
  'project.hardware.el6001':
      'Single-channel RS232 serial-interface terminal; no press HAL consumer is assigned.',
  'project.hardware.el9011': 'EtherCAT end terminal for the press I/O station.',
  'project.hardware.s71214c':
      'S7-1200 CPU holding the press I/O, reached over the ordinary I/O bridge.',
  'project.hardware.s71214cDi': 'Onboard 14-channel 24 V DC digital inputs of the I/O CPU.',
  'project.hardware.s71214cDq': 'Onboard 10-channel 24 V DC digital outputs of the I/O CPU.',
  'project.io.101B301A': 'Part feeder retracted / slide inside sensor.',
  'project.io.101B301B': 'Part feeder extended / slide outside sensor.',
  'project.io.101B201A': 'Press access door closed sensor.',
  'project.io.101B201B': 'Press access door open sensor.',
  'project.io.101B202A': 'Press ram down sensor.',
  'project.io.101B202B': 'Press ram up sensor.',
  'project.io.101S101': 'Right two-hand-control pushbutton raw input.',
  'project.io.101S102': 'Left two-hand-control pushbutton raw input.',
  'project.io.000MB085A_2': 'Compressed-air pressure below 0.3 bar.',
  'project.io.000MB085A_4': 'Compressed-air pressure above 4.5 bar.',
  'project.io.101B601': 'Part-present sensor.',
  'project.io.000K911_Y32': 'Control On feedback.',
  'project.io.000K910A':
      'Ordinary emergency-stop healthy mirror (not a safety input).',
  'project.io.EvaluatedTwoHand':
      'Evaluated two-hand relay result (requires verified wiring).',
  'project.io.101K301A': 'Command part feeder backward / slide inside.',
  'project.io.101K301B': 'Command part feeder forward / slide outside.',
  'project.io.101K201A': 'Command press access door closed.',
  'project.io.101K201B': 'Command press access door open.',
  'project.io.101K202A': 'Command press ram downward.',
  'project.io.101K202B': 'Command press ram upward.',
  'project.io.101P101': 'Right two-hand-control indicator lamp.',
  'project.io.101P102': 'Left two-hand-control indicator lamp.',
  'project.io.000K951_A1': 'Switch Control On functional request.',
  'project.io.000K911_A1': 'Enable Control On functional request.',
  'project.io.cylBWorkFb1': 'Primary work-position feedback for cylinder B.',
  'project.io.cylBWorkFb2': 'Redundant work-position feedback for cylinder B.',
  'project.io.guardClosed':
      'Guard-door closed input from the safety interface.',
  'project.config.mesEndpointIp': 'MES endpoint IP address',
  'project.config.mesPort': 'MES port',
  'project.config.clampSettleTime': 'Clamp settling time',
  // Core §3.10.2 — the press demo's editable values. The bounds live in the
  // declaration and the PLC enforces them; these are only the names.
  'project.config.transferSettleMs': 'Transfer settling time',
  'project.config.pressDwellMs': 'Press dwell time',
  'project.config.stationNumber': 'Station number in the line',
  'project.dataClass.public': 'Public data',
  'project.dataClass.commissioning': 'Commissioning data',
  'project.config.ramExtendLimitMs': 'Ram extend time limit',
  'project.config.airPressureMinKpa': 'Minimum air pressure',
  // Why a configuration write was refused. Each names what the operator can
  // do about it, because a refusal they cannot act on is just a closed door.
  'project.mailbox.refused.config_key_unknown':
      'This station does not have that setting. The screen may be showing an '
          'older version of the machine — reconnect and try again.',
  'project.mailbox.refused.config_out_of_range':
      'That value is outside the range this setting allows. Enter a value '
          'within the limits shown.',
  'project.mailbox.refused.config_requires_ready':
      'This setting can only be changed while the station is stopped. Stop '
          'the station and try again.',
  'project.mailbox.refused.capture_not_registered':
      'This setting has no machine value to capture. Enter its value instead.',
  'project.mailbox.refused.capture_needs_setup':
      'Capture requires manual setup with no fault. Stop and reset the station first.',
  'project.mailbox.refused.config_revision_stale':
      'The configuration capability has changed. Reconnect and try again.',
  'project.mailbox.refused.config_set_model_load':
      'Model parameter sets cannot be loaded until a recipe store is connected. Use the model config page.',
  'project.decision.toolWorn':
      'The tool is worn. Replace it now or finish the batch?',
  'project.decision.replaceNow': 'Replace now',
  'project.decision.finishBatch': 'Finish batch',
  'project.moduleType.pneumaticPress': 'Pneumatic press',
  'project.module.pneumaticPress.name': 'Pneumatic press',
  'project.module.pneumaticPress.description':
      'Pneumatic press with an interlocked access door, part-transfer slide, two-hand start and controlled pneumatic power.',
  'project.module.partPresentSensor.name': 'Part-present sensor',
  'project.module.partPresentSensor.description':
      'Detects the part at the press loading position.',
  'project.controlDomain.press.name': 'Press safety and pneumatic-power domain',
  'project.safety.estopNc': 'Normally closed emergency-stop circuit healthy.',
  'project.safety.pressGuard':
      'Press access guard position from the safety system.',
  'project.safety.twoHandControl':
      'Certified two-hand-control evaluation and button status.',
  'project.safety.pressSafeValve':
      'Safety-rated pneumatic dump valve feedback.',
  'project.interlock.doorCloseRequiresSlideInside':
      'The door may close only when the part slide is fully inside and stopped.',
  'project.interlock.doorOpenPermitted': 'Opening the press door is permitted.',
  'project.interlock.slideMoveRequiresDoorOpen':
      'The part slide may move only while the door is fully open and stopped.',
  'project.interlock.slideOutsideRequiresDoorOpen':
      'The part slide may move outside only while the door is fully open and stopped.',
  'project.interlock.pressRequiresGuardSlideTwoHandPower':
      'Ram down requires the door closed, slide inside, two-hand control active and pneumatic power proven.',
  // First-out ram-extend conditions. The composite key above named four things
  // at once, so an operator releasing the two-hand button saw the same text as a
  // guard fault or an air loss. These identify the single missing condition.
  'project.interlock.pressRequiresTwoHandHeld':
      'Two-hand control was released. Hold both buttons for the whole ram stroke.',
  'project.interlock.pressRequiresGuardClosed':
      'Ram down requires the guard door fully closed.',
  'project.interlock.pressRequiresSlideInside':
      'Ram down requires the part slide fully inside.',
  'project.interlock.pressRequiresAirPressure':
      'Ram down requires proven compressed air pressure.',
  'project.interlock.pressRequiresControlPower':
      'Ram down requires pneumatic control power to be on.',
  'project.interlock.pressRequiresHealthyGuardSlide':
      'Ram down is blocked while the guard door or part slide reports a fault.',
  'project.interlock.pressRamExtendPermitted': 'Ram down is permitted.',
  'project.interlock.pressRetractPermitted': 'Ram retraction is permitted.',
  'project.condition.twoHandStart': 'Two-hand start accepted',
  'project.condition.jogRequested': 'A jog is requested',
  'project.condition.twoHandHeldDuringPress':
      'Two-hand control held for the press dwell',
  'project.condition.partPresent': 'Part present at the loading position',
  'project.condition.airPressureOk':
      'Compressed-air pressure above the operating threshold',
  'project.error.pressRecipeInvalid':
      'The press or transfer settling time is outside the validated range.',
  'project.error.pressModeHasNoSequence':
      'The selected press mode has no automatic sequence.',
  'project.error.twoHandReleasedDuringPress':
      'The evaluated two-hand signal was released during the press dwell.',
  'project.error.pressDownSensorTimeout':
      'Press ram did not reach DOWN sensor _101B202A (EL1809 channel 5).',
  'project.error.pressUpSensorTimeout':
      'Press ram did not reach UP sensor _101B202B (EL1809 channel 6).',
  'project.error.pressPositionSensorsConflict':
      'Press position sensors _101B202A and _101B202B are active together.',
  'project.error.doorClosedSensorTimeout':
      'Door did not reach CLOSED sensor _101B201A (EL1809 channel 3).',
  'project.error.doorOpenSensorTimeout':
      'Door did not reach OPEN sensor _101B201B (EL1809 channel 4).',
  'project.error.doorPositionSensorsConflict':
      'Both door position sensors are active together.',
  'project.error.slideInsideSensorTimeout':
      'Part slide did not reach the INSIDE sensor.',
  'project.error.slideOutsideSensorTimeout':
      'Part slide did not reach the OUTSIDE sensor.',
  'project.error.slidePositionSensorsConflict':
      'Both slide position sensors are active together.',
  'project.alarmAction.pressInterlock':
      'Check the E-stop, safety valve, door, part slide, two-hand controls and pneumatic pressure before resetting.',
  'project.alarmConsequence.pressInterlock':
      'The press sequence is stopped and functional pneumatic requests are withdrawn.',
  'project.step.pressAutoInitialize': 'Initialize automatic press cycle',
  'project.step.pressAutoComplete': 'Complete automatic press cycle',
  'project.step.pressRecordResult': 'Record press result',
  'project.step.pressAwaitTwoHand': 'Wait for two-hand start',
  'project.step.pressCommandRamUp': 'Command press ram up',
  'project.step.pressAwaitRamUp': 'Wait for press ram up',
  'project.step.pressCommandDoorOpen': 'Command press door open',
  'project.step.pressAwaitDoorOpen': 'Wait for press door open',
  'project.step.pressCommandSlideInside': 'Command part slide inside',
  'project.step.pressAwaitSlideInside': 'Wait for part slide inside',
  'project.step.pressTransferSettle': 'Settle transferred part',
  'project.step.pressCommandDoorClose': 'Command press door closed',
  'project.step.pressAwaitDoorClosed': 'Wait for press door closed',
  'project.step.pressCommandRamDown': 'Command press ram down',
  'project.step.pressAwaitRamDown': 'Wait for press ram down',
  'project.step.pressDwell': 'Hold press force for recipe dwell',
  'project.step.pressCommandSlideOutside': 'Command part slide outside',
  'project.step.pressAwaitSlideOutside': 'Wait for part slide outside',
  'project.step.pressSafePositionRamUp':
      'Move press ram up for the shared safe load position',
  'project.step.pressSafePositionDoorOpen':
      'Open press door for the shared safe load position',
  'project.step.pressSafePositionSlideOutside':
      'Move part slide outside for the shared safe load position',
  'project.step.pressSafePositionComplete':
      'Shared safe load position established',
  'project.step.pressHomeRam': 'Home press ram up',
  'project.step.pressHomeDoor': 'Home press door open',
  'project.step.pressHomeSlide': 'Home part slide outside',
  'project.step.pressHomeInitialize': 'Initialize press homing',
  'project.step.pressHomeComplete': 'Press homing complete',
  'project.step.pressChangeoverInitialize': 'Initialize press changeover',
  'project.step.pressChangeoverComplete': 'Press changeover complete',
  'project.step.pressChangeoverValidateModel':
      'Validate selected changeover model',
  'project.step.pressChangeoverRamUp': 'Move press ram up for changeover',
  'project.step.pressChangeoverDoorOpen': 'Open press door for changeover',
  'project.step.pressChangeoverSlideOutside':
      'Move part slide outside for changeover',
  'project.step.pressChangeoverRequestConfirmation':
      'Request tooling and material confirmation',
  'project.step.pressChangeoverAwaitConfirmation':
      'Wait for changeover confirmation',
  'project.condition.pressModelSelected': 'A model recipe is selected',
  'project.condition.pressChangeoverConfirmation':
      'Tooling and material setup confirmed',
  'project.decision.pressChangeoverConfirm':
      'Confirm that tooling and material match the active model recipe.',
  'project.decision.confirmChangeover': 'Confirm changeover',
  'project.decision.repeatChangeoverPosition':
      'Repeat safe changeover positioning',
  'project.interlock.feedRequiresControlPower':
      'Part feed requires control power on',
  'project.interlock.feedRequiresGuardClosed':
      'Part feed requires the guard closed',
  // Integrated demo (SimRepository): Station A, Conveyor B and Packer C.
  'project.module.PackerC.name': 'Packer C',
  'project.module.PackerC.description':
      'Case packer with an integrated labeling sub-unit.',
  'project.moduleType.clampStation': 'Clamp & inspect station',
  'project.moduleType.transferConveyor': 'Transfer conveyor',
  'project.moduleType.casePacker': 'Case packer',
  'project.moduleType.labeler': 'Labeler',
  'project.moduleType.lift': 'Lift',
  'project.moduleType.rfidReader': 'RFID reader',
  'project.step.awaitPallet': 'Wait for a pallet from the conveyor',
  'project.step.readPalletTag': 'Read the pallet tag',
  'project.step.separatePart': 'Separate the next part',
  'project.step.clampPart': 'Clamp the part',
  'project.step.inspectAndRead': 'Inspect and read the code',
  'project.step.inspectPart': 'Inspect the part',
  'project.step.readPartCode': 'Read the part code',
  'project.step.robotPick': 'Pick the part with the robot',
  'project.step.unclampPart': 'Release the clamp',
  'project.step.awaitOutfeed': 'Wait for the packer to accept',
  'project.step.homeUnclamp': 'Open both clamps',
  'project.step.homeRobot': 'Move the robot to its home position',
  'project.step.homeDone': 'Station homed',
  'project.step.changeoverUnclamp': 'Open the fixture clamps',
  'project.step.changeoverSwapFingers': 'Swap the gripper fingers',
  'project.step.changeoverDone': 'Station set up for the new model',
  'project.step.conveyorInfeed': 'Transport the pallet to the stop',
  'project.step.liftRaise': 'Raise the lift',
  'project.step.handOver': 'Hand the pallet to Station A',
  'project.step.liftLower': 'Lower the lift',
  'project.step.formCarton': 'Form a carton',
  'project.step.fillCarton': 'Fill the carton',
  'project.step.labelCarton': 'Label the carton',
  'project.step.sealCarton': 'Seal the carton',
  'project.step.printLabel': 'Print the label',
  'project.step.applyLabel': 'Apply the label',
  'project.status.producing': 'Producing.',
  'project.status.stopped': 'Stopped — press Start to run.',
  'project.status.stopping': 'Finishing the cycle, then stopping.',
  'project.status.starved': 'Starved — no pallet from the conveyor.',
  'project.status.waitingClamp': 'Waiting for the clamp to close.',
  'project.status.decisionPending': 'Waiting for an operator decision.',
  'project.status.manualReady': 'Manual mode — ready for commands.',
  'project.status.homing': 'Homing.',
  'project.status.homed': 'Homed — ready.',
  'project.status.changeover': 'Changeover in progress.',
  'project.status.changeoverDone': 'Changeover complete.',
  'project.status.safetyDemand': 'Guard open — outputs withdrawn.',
  'project.status.safetyResetRequired':
      'Press the safety reset button at the guard.',
  'project.status.rearmRequired': 'Control power off — press Control On.',
  'project.status.packing': 'Packing.',
  'project.status.labeling': 'Labeling.',
  'project.reason.readRetry': 'First code read failed — read again.',
  'project.reason.guardOpened': 'Guard door opened.',
  'project.reason.visionReject':
      'Inspection rejected the part — sent to rework.',
  'project.reason.dimensionOutOfTolerance': 'Measured depth out of tolerance.',
  'project.reason.cartonJam': 'Carton jammed in the case former.',
  'project.action.cylinderTimeout':
      'Check both position sensors and the cylinder air supply; test in MANUAL.',
  'project.consequence.cylinderTimeout':
      'The cycle is blocked until the cylinder reaches its position.',
  'project.action.positionDiscrepancy':
      'Check both position sensors and their wiring.',
  'project.consequence.positionDiscrepancy':
      'Clamp position unproven — parts may be unclamped during the process.',
  'project.action.readRetry': 'Clean the reader window if this repeats.',
  'project.consequence.readRetry':
      'The cycle takes longer while the code is read again.',
  'project.action.visionReject':
      'Check the rework bin; inspect the part surface.',
  'project.consequence.visionReject':
      'The part is not packed; it goes to rework.',
  'project.action.toolChange':
      'Plan a tool change; answer the decision on the station.',
  'project.consequence.toolChange': 'Pick accuracy degrades as the tool wears.',
  'project.action.airPressureLow':
      'Check the compressor and the conveyor service unit.',
  'project.consequence.airPressureLow':
      'The conveyor slows down; Station A may starve.',
  'project.action.linkLost': 'Check the network cable to the line controller.',
  'project.consequence.linkLost':
      'Downstream readiness is unknown until the link returns.',
  'project.action.guardOpened': 'Close the guard and press the safety reset.',
  'project.consequence.guardOpened':
      'Outputs are withdrawn until Control On is pressed again.',
  'project.command.extend': 'Extend',
  'project.command.retract': 'Retract',
  'project.command.clamp': 'Clamp',
  'project.command.unclamp': 'Unclamp',
  'project.command.robotHome': 'Move to home',
  'project.command.jogPlus': 'Jog +',
  'project.command.jogMinus': 'Jog −',
  'project.command.pick': 'Pick part',
  'project.command.triggerInspection': 'Trigger inspection',
  'project.command.triggerRead': 'Trigger read',
  'project.command.readTag': 'Read tag',
  'project.command.raise': 'Raise',
  'project.command.lower': 'Lower',
  'project.command.open': 'Open',
  'project.command.close': 'Close',
  'project.command.formCarton': 'Form carton',
  'project.command.vacuumOn': 'Vacuum on',
  'project.command.vacuumOff': 'Vacuum off',
  'project.command.printTestLabel': 'Print test label',
  'project.cond.cylBExtended': 'Cylinder B extended',
  'project.cond.areaSafe': 'Working area safe',
  'project.state.homed': 'Homed',
  'project.state.guardClosed': 'Guard closed',
  'project.state.airOk': 'Air pressure OK',
  'project.state.partPresent': 'Part present',
  'project.state.clamped': 'Clamped',
  'project.state.palletAtStop': 'Pallet at stop',
  'project.state.downstreamReady': 'Downstream ready',
  'project.decision.fingersSwapped': 'Gripper fingers swapped and locked?',
  'project.decision.confirmSwapped': 'Yes — fingers swapped',
  'project.safety.estop': 'Emergency-stop circuit of the cell.',
  'project.safety.packerGuard': 'Packer guard fence.',
  'project.config.inspectionThreshold': 'Inspection score threshold',
  'project.config.rejectBinCapacity': 'Reject bin capacity',
  'project.config.mesHeartbeat': 'MES heartbeat interval',
  'project.config.clampPressure': 'Clamp pressure set point',
  'project.config.extendTimeout': 'Extend time limit',
  'project.config.inspectionProgram': 'Inspection program',
  'project.config.beltSpeed': 'Belt speed',
  'project.config.cartonsPerLayer': 'Cartons per layer',
  'project.config.glueTemperature': 'Glue temperature',
  'project.config.labelTemplate': 'Label template',
  'project.config.lineTakt': 'Line takt time',
  'project.dataClass.quality': 'Quality',
  'project.dataClass.integration': 'MES integration',
  'project.hardware.el1904': 'Four-channel TwinSAFE safety-input terminal.',
  'project.hardware.el2008': 'Eight-channel 24 V DC digital-output terminal.',
  'project.hardware.el3021': 'Single-channel 4–20 mA analog-input terminal.',
  'project.hardware.ax5103': 'Servo drive for the robot axis.',
  'project.hardware.ek1100Conveyor': 'EtherCAT station coupler for the conveyor.',
  'project.hardware.ep2338': 'IP67 EtherCAT box on the packer frame.',
  'project.hardware.spareSlot': 'Spare slot reserved for future inputs.',
  'project.hardware.identityMismatch':
      'Identity mismatch: configured EL1809, found EL1808.',
  'project.io.cylAHomeFb': 'Home-position feedback for cylinder A.',
  'project.io.cylBToWork': 'Drive cylinder B to its work position.',
  'project.io.cylAToWork': 'Drive cylinder A to its work position.',
  'project.io.separatorExtended': 'Separator extended feedback.',
  'project.io.separatorExtend': 'Extend the separator.',
  'project.io.partPresent': 'Part present in the clamp.',
  'project.io.statusLamp': 'Station status lamp.',
  'project.io.clampPressure': 'Clamp pressure.',
  'project.io.robotAxis': 'Robot axis position.',
  'project.io.palletAtStop': 'Pallet at the stop.',
  'project.io.liftUp': 'Lift in upper position.',
  'project.io.liftDown': 'Lift in lower position.',
  'project.io.stopperOpen': 'Open the pallet stopper.',
  'project.io.liftRaise': 'Raise the lift.',
  'project.io.conveyorAir': 'Conveyor air pressure.',
  'project.io.cartonPresent': 'Carton present at the case former.',
  'project.io.vacuumOn': 'Case former vacuum on.',
};

/// Shipped project translation for the demo. Imported project CSV values still
/// take precedence, so integrators can change terminology without PLC edits.
const projectSpanish = <String, String>{
  'project.line.trace': 'Historial de trazabilidad MES',
  'project.line.drain': 'Finalizando el lote actual',
  'project.line.offline': 'MES sin conexión • resultados en cola',
  'project.line.contact': 'Acercar sondas',
  'project.line.test': 'Medir resistencia',
  'project.line.retract': 'Retirar sondas',
  'project.line.expose': 'Capturar imagen',
  'project.line.inspect': 'Comprobar imagen',
  'project.line.feed': 'Alimentar tapa',
  'project.line.grip': 'Recoger tapa',
  'project.line.slide': 'Alinear tapa',
  'project.line.seat': 'Prensar tapa',
  'project.line.withdraw': 'Retirar carro',
  'project.line.position': 'Posicionar ejes',
  'project.line.supply': 'Enviar tornillo a la boquilla',
  'project.line.lower': 'Bajar husillo',
  'project.line.torque': 'Apretar tornillo',
  'project.line.raise': 'Subir husillo',
  'project.line.park': 'Retirar ejes',
  'project.line.load': 'Cargar cámara',
  'project.line.close': 'Cerrar puerta',
  'project.line.clamp': 'Sujetar pieza',
  'project.line.fill': 'Presurizar',
  'project.line.stabilize': 'Estabilizar',
  'project.line.measure': 'Medir caída de presión',
  'project.line.vent': 'Ventear cámara',
  'project.line.unclamp': 'Soltar pieza',
  'project.line.open': 'Abrir puerta',
  'project.line.return': 'Devolver al portapiezas',
  'project.line.transfer': 'Transferir portapiezas',
  'project.moduleType.carrierStop': 'Tope de portapiezas',
  'project.moduleType.electricalPosition': 'Prueba eléctrica',
  'project.moduleType.electrical': 'Útil de contacto',
  'project.moduleType.electricalTester': 'Ohmímetro',
  'project.moduleType.testAndAssembly': 'Pruebas y montaje',
  'project.moduleType.visionPosition': 'Inspección visual',
  'project.moduleType.inspection': 'Inspección',
  'project.moduleType.light': 'Iluminación',
  'project.moduleType.lidPosition': 'Montaje de tapa',
  'project.moduleType.lidAssembly': 'Alimentación y prensado',
  'project.moduleType.vibratoryBowl': 'Cuba vibratoria',
  'project.moduleType.fasteningStation': 'Atornillado',
  'project.moduleType.fasteningPosition': 'Atornillador automático',
  'project.moduleType.fasten': 'Cabezal de apriete',
  'project.moduleType.spindle': 'Husillo',
  'project.moduleType.tubeFeeder': 'Alimentador neumático',
  'project.moduleType.valve': 'Válvula de impulso',
  'project.moduleType.leakPosition': 'Prueba de estanqueidad',
  'project.moduleType.leakChamber': 'Cámara de prueba',
  'project.moduleType.leakTester': 'Detector de fugas',
  'project.moduleType.motor': 'Motor',
  'project.moduleType.leakStation': 'Pruebas de estanqueidad',
  'project.moduleType.handling': 'Manipulación robotizada',
  // Emitted by the Siemens binding.
  'project.condition.LoadDone': 'Posición de carga alcanzada',
  'project.condition.ModeStartAirPressureOk':
      'Presión de aire correcta para iniciar',
  'project.condition.RamAirPressureOk':
      'Presión de aire correcta para la prensa',
  'project.condition.RamDevicesHealthy':
      'Prensa, puerta y corredera sin fallas',
  'project.condition.RamGuardClosed': 'Puerta cerrada para la prensa',
  'project.condition.RamSlideInside': 'Corredera adentro para la prensa',
  'project.condition.RamTwoHandHeld': 'Mando bimanual presionado',
  'project.config.requireTwoHandStart': 'Requerir inicio bimanual',
  'project.pressDemo': 'Prensa neumática',
  'project.sequence.invalidStep': 'La secuencia llegó a un paso que no existe.',
  'project.starter.config.cellTimeout': 'Tiempo límite de la celda',
  'project.starter.config.dwell': 'Tiempo de espera del empujador',
  'project.step.pressHomeDoorAndSlide': 'Llevar puerta y corredera a inicio',
  'project.step.pressLoadPositionComplete': 'Posición de carga completa',
  'project.step.pressReturnDoor': 'Abrir la puerta',
  'project.step.pressReturnRam': 'Retraer la prensa',
  'project.step.pressReturnSlide': 'Sacar la corredera',
  'project.step.pressReturnToLoad': 'Volver a la posición de carga',
  'project.demo.tab.cellView': 'Vista de la celda',
  'project.demo.guardDoor': 'Puerta de protección',
  'project.demo.clamp': 'Sujeción',
  'project.demo.lastCycle': 'Último ciclo',
  'project.demo.guidance.title': 'Cambiar los dedos de la pinza',
  'project.demo.guidance.steps': '1. Abra la puerta de protección norte: las zonas de válvulas se desactivan.\n2. Suelte los dos pasadores de cambio rápido y retire los dedos.\n3. Monte el juego de dedos marcado con el nuevo código de modelo.\n4. Empuje los dos pasadores hasta que encajen y cierre la protección.\n5. Confirme en la estación: "Sí, dedos cambiados".',
  'project.demo.guidance.picture': 'Ubicación de la pinza',
  'project.demo.tile.partsPerHour': 'Piezas / h',
  'project.demo.tile.cycle': 'Ciclo',
  'project.demo.tile.guard': 'Protección',
  'project.demo.tile.air': 'Aire',
  'project.demo.tile.belt': 'Banda',
  'project.demo.tile.cartonsPerMinute': 'Cajas / min',
  'project.demo.tile.glue': 'Adhesivo',
  'project.demo.tab.process': 'Proceso',
  'project.demo.tab.line': 'Línea',
  'project.demo.tab.packing': 'Empaque',
  'project.demo.heading.output': 'Producción',
  'project.demo.heading.air': 'Aire comprimido',
  'project.demo.heading.belt': 'Banda',
  'project.demo.heading.glue': 'Adhesivo termofusible',
  'project.demo.partsPerHour': 'Piezas por hora',
  'project.demo.cycleTime': 'Tiempo de ciclo',
  'project.demo.goodParts': 'Piezas buenas',
  'project.demo.nokParts': 'Rechazadas',
  'project.demo.supplyPressure': 'Presión de suministro',
  'project.demo.clampPressure': 'Presión de sujeción',
  'project.demo.airOk': 'Aire correcto',
  'project.demo.doorClosed': 'Puerta cerrada',
  'project.demo.clampClosed': 'Sujeción cerrada',
  'project.demo.partPresent': 'Pieza presente',
  'project.demo.pressureTrend': 'Presiones, últimos 3 minutos',
  'project.demo.openClamp': 'Abrir la sujeción',
  'project.demo.openCamera': 'Abrir la cámara',
  'project.demo.openReader': 'Abrir el lector de códigos',
  'project.demo.beltSpeed': 'Velocidad de banda',
  'project.demo.palletAtStop': 'Palé en el tope',
  'project.demo.palletsMoved': 'Palés transportados',
  'project.demo.beltTrend': 'Velocidad de banda, últimos 3 minutos',
  'project.demo.openLift': 'Abrir el elevador',
  'project.demo.cartonsPerMinute': 'Cajas por minuto',
  'project.demo.goodCartons': 'Cajas buenas',
  'project.demo.glueTemperature': 'Temperatura del adhesivo',
  'project.demo.cpuLoad': 'Carga de CPU del controlador',
  'project.demo.packingTrend': 'Producción y adhesivo, últimos 3 minutos',
  'project.demo.openLabeler': 'Abrir la etiquetadora',
  'project.dataClass.public': 'Datos públicos',
  'project.dataClass.commissioning': 'Datos de puesta en marcha',
  // Official TwinCAT starter: Cell -> Pusher -> Cylinder.
  'project.starter.cell': 'Celda',
  'project.starter.cellDescription': 'Celda inicial con un empujador y un cilindro.',
  'project.starter.pusher': 'Empujador',
  'project.starter.pusherDescription': 'Extiende, espera y retrae un cilindro.',
  'project.starter.dwell': 'Tiempo de espera del empujador',
  'project.starter.push': 'Empujar',
  'project.starter.home': 'Retraer a origen',
  'project.starter.homed': 'En posición de origen',
  'project.starter.retracted': 'Retraído',
  'project.starter.requiresHome': 'Retraiga el cilindro con HOME antes de iniciar AUTO.',
  'project.starter.sequenceStart': 'Iniciar la secuencia',
  'project.starter.sequenceComplete': 'Secuencia completa',
  'project.starter.unsupportedMode': 'Este modo no tiene secuencia.',
  'project.starter.unsupportedPusherCommand': 'El comando del empujador no está admitido.',
  // The Siemens TIA starter (Starter/src/Cell/28_CellChains.scl).
  'project.step.cellHomeInitialize': 'Iniciar la referencia',
  'project.step.cellHomeRetract': 'Retraer el empujador',
  'project.step.cellHomeComplete': 'Posición de origen alcanzada',
  'project.step.cellAutoInitialize': 'Iniciar el ciclo automático',
  'project.step.cellAutoAwaitRetracted': 'Esperar a que el empujador se retraiga',
  'project.step.cellAutoPush': 'Empujar y retraer',
  'project.step.cellAutoCycleEnd': 'Contar el ciclo e iniciar el siguiente',
  'project.condition.pusherRetracted': 'Empujador retraído',
  // El iniciador Allen-Bradley (Starter/Starter.L5X).
  'project.module.cell': 'Celda',
  'project.module.pusher': 'Empujador',
  'project.module.cylinder': 'Cilindro',
  'project.moduleType.cell': 'Celda inicial',
  'project.moduleType.pusher': 'Empujador',
  'project.command.push': 'Empujar',
  'project.config.dwell': 'Tiempo de permanencia',
  'project.config.cylinder.moveTimeout': 'Tiempo límite de movimiento del cilindro',
  'project.step.sequenceStart': 'Iniciar la secuencia',
  'project.step.home': 'Retraer a origen',
  'project.step.push': 'Empujar',
  'project.step.sequenceComplete': 'Secuencia completa',
  'project.moduleType.clampCell': 'Celda de sujeción',
  'project.module.clampCell.name': 'Celda de sujeción',
  'project.module.clampCell.description':
      'Ejecuta el ciclo de sujeción y liberación para el producto configurado.',
  'project.error.clampCellModeHasNoSequence':
      'Solo AUTOMÁTICO ejecuta una secuencia en esta celda; accione la sujeción individualmente en MANUAL.',
  'project.step.clampCellStart': 'Iniciar el ciclo',
  'project.step.clampCellClamp': 'Sujetar la pieza',
  'project.step.clampCellUnclamp': 'Liberar la pieza',
  'project.step.clampCellComplete': 'Ciclo completo',
  'project.step.pressSlideInside': 'Mover el deslizador de pieza al interior',
  'project.step.pressSlideOutsideAfterAbort':
      'Devolver el deslizador al exterior tras la cancelación',
  'project.step.pressDoorClose': 'Cerrar la puerta de acceso',
  'project.step.pressDoorOpen': 'Abrir la puerta de acceso',
  'project.step.pressDoorReopen': 'Volver a abrir la puerta de acceso',
  'project.step.pressRamDown': 'Bajar el ariete de la prensa',
  'project.step.pressRamUp': 'Subir el ariete de la prensa',
  'project.step.pressNotReachedConfirm':
      'Esperando que el operador confirme la carrera incompleta',
  'project.step.pressScrapPart': 'Desechar la pieza y devolverla',
  'project.step.pressParallelWork': 'Ejecutar la rama de trabajo paralela',
  'project.step.pressAwaitParallelBranch': 'Esperar la rama paralela',
  'project.step.pressAwaitParallelJoin':
      'Esperar la unión de las ramas paralelas',
  'project.step.bothPositions': 'Ambas posiciones alcanzadas',
  'project.condition.pressRamExtended': 'Ariete de la prensa extendido',
  'project.condition.pressFailureConfirmation':
      'Confirmación del operador del fallo de prensado',
  'project.condition.twoHandHeldDuringDoorClose':
      'Mando a dos manos mantenido mientras se cierra la puerta',
  'project.decision.pressNotReached':
      'El ariete no alcanzó su posición. ¿Desechar la pieza o devolverla para otro intento?',
  'project.decision.confirmScrapAndReturn': 'Desechar la pieza y devolverla',
  'project.warning.twoHandReleasedDuringDoorClose':
      'Se soltó el mando a dos manos mientras la puerta se cerraba; la puerta se detiene hasta volver a mantenerlo.',
  'project.error.pressManualHasNoSequence':
      'El modo MANUAL no ejecuta secuencia en esta estación; accione los dispositivos individualmente.',
  'project.state.atHome': 'En posición de reposo',
  'project.state.pressAtLoadPosition': 'En posición de carga',
  'project.state.pressTwoHandStartReady': 'Listo para arranque a dos manos',
  'project.config.pressRequireTwoHandStart': 'Exigir arranque a dos manos',
  'project.config.pressStallGuardMs': 'Vigilancia de paso detenido',
  'project.config.pressSettleTime': 'Tiempo de asentamiento de la prensa',
  'project.config.modeSwitchTimeout': 'Tiempo límite del cambio de modo',
  'project.config.transferSettleTime':
      'Tiempo de asentamiento de la transferencia',
  'project.config.idealCycleMs': 'Tiempo de ciclo ideal (rendimiento OEE)',
  'project.config.degradationPercent': 'Umbral de degradación del tiempo de trabajo (%)',
  'project.config.baselineWorkMs':
      'Tiempo de trabajo de referencia (vigilancia de degradación)',
  'project.io.el6001Status': 'Palabra de estado del terminal RS232',
  'project.io.el6001Ctrl': 'Palabra de control del terminal RS232',
  'project.io.el6001DataIn': 'Byte de recepción del terminal RS232',
  'project.io.el6001DataOut': 'Byte de transmisión del terminal RS232',
  'project.step.pressAutoInitialize': 'Inicializar ciclo automatico de prensa',
  'project.step.pressAutoComplete': 'Completar ciclo automatico de prensa',
  'project.step.pressRecordResult': 'Registrar resultado de prensado',
  'project.step.pressHomeInitialize': 'Inicializar referenciado de la prensa',
  'project.step.pressHomeComplete': 'Referenciado de la prensa completo',
  'project.step.pressChangeoverInitialize':
      'Inicializar cambio de modelo de la prensa',
  'project.step.pressChangeoverComplete':
      'Cambio de modelo de la prensa completo',
  'project.module.partPresentSensor.name': 'Sensor de presencia de pieza',
  'project.module.partPresentSensor.description':
      'Detecta la pieza en la posición de carga de la prensa.',
  'project.hardware.cx2030':
      'Controlador CX2030 y maestro EtherCAT de la prensa de entrenamiento.',
  'project.hardware.ek1200':
      'Acoplador EtherCAT Box EK1200-5000 de la estación de E/S de la prensa.',
  'project.hardware.el1809':
      'Terminal de entradas digitales de 24 V CC y 16 canales.',
  'project.hardware.el2809':
      'Terminal de salidas digitales de 24 V CC y 16 canales.',
  'project.hardware.el6001':
      'Terminal de interfaz serie RS232 de un canal; no tiene consumidor HAL asignado en la prensa.',
  'project.hardware.el9011':
      'Terminal final EtherCAT de la estación de E/S de la prensa.',
  'project.hardware.s71214c':
      'CPU S7-1200 con las E/S de la prensa, conectada por el puente de E/S ordinario.',
  'project.hardware.s71214cDi': 'Entradas digitales integradas de 14 canales a 24 V DC de la CPU de E/S.',
  'project.hardware.s71214cDq': 'Salidas digitales integradas de 10 canales a 24 V DC de la CPU de E/S.',
  'project.io.101B301A': 'Alimentador retraído / sensor de corredera adentro.',
  'project.io.101B301B': 'Alimentador extendido / sensor de corredera afuera.',
  'project.io.101B201A': 'Sensor de puerta de acceso cerrada.',
  'project.io.101B201B': 'Sensor de puerta de acceso abierta.',
  'project.io.101B202A': 'Sensor de prensa abajo.',
  'project.io.101B202B': 'Sensor de prensa arriba.',
  'project.io.101S101': 'Entrada directa del pulsador bimanual derecho.',
  'project.io.101S102': 'Entrada directa del pulsador bimanual izquierdo.',
  'project.io.000MB085A_2': 'Presión de aire comprimido menor de 0.3 bar.',
  'project.io.000MB085A_4': 'Presión de aire comprimido mayor de 4.5 bar.',
  'project.io.101B601': 'Sensor de presencia de pieza.',
  'project.io.000K911_Y32': 'Realimentación de Control On.',
  'project.io.000K910A':
      'Espejo ordinario de paro de emergencia sano (no es entrada de seguridad).',
  'project.io.EvaluatedTwoHand':
      'Resultado del relé evaluado de mando a dos manos (requiere cableado verificado).',
  'project.io.101K301A': 'Orden de alimentador atrás / corredera adentro.',
  'project.io.101K301B': 'Orden de alimentador adelante / corredera afuera.',
  'project.io.101K201A': 'Orden de cerrar la puerta de acceso.',
  'project.io.101K201B': 'Orden de abrir la puerta de acceso.',
  'project.io.101K202A': 'Orden de mover la prensa hacia abajo.',
  'project.io.101K202B': 'Orden de mover la prensa hacia arriba.',
  'project.io.101P101': 'Lámpara del pulsador bimanual derecho.',
  'project.io.101P102': 'Lámpara del pulsador bimanual izquierdo.',
  'project.io.000K951_A1': 'Solicitud funcional Switch Control On.',
  'project.io.000K911_A1': 'Solicitud funcional Enable Control On.',
  'project.error.pressDownSensorTimeout':
      'La prensa no alcanzó el sensor ABAJO _101B202A (EL1809 canal 5).',
  'project.error.pressUpSensorTimeout':
      'La prensa no alcanzó el sensor ARRIBA _101B202B (EL1809 canal 6).',
  'project.error.pressPositionSensorsConflict':
      'Los sensores de prensa _101B202A y _101B202B están activos simultáneamente.',
  'project.error.doorClosedSensorTimeout':
      'La puerta no alcanzó el sensor CERRADA _101B201A (EL1809 canal 3).',
  'project.error.doorOpenSensorTimeout':
      'La puerta no alcanzó el sensor ABIERTA _101B201B (EL1809 canal 4).',
  'project.error.doorPositionSensorsConflict':
      'Ambos sensores de puerta están activos simultáneamente.',
  'project.error.slideInsideSensorTimeout':
      'La corredera no alcanzó el sensor de posición ADENTRO.',
  'project.error.slideOutsideSensorTimeout':
      'La corredera no alcanzó el sensor de posición AFUERA.',
  'project.error.slidePositionSensorsConflict':
      'Ambos sensores de corredera están activos simultáneamente.',
  'project.step.pressChangeoverValidateModel':
      'Validar el modelo seleccionado para el cambio',
  'project.step.pressChangeoverRamUp':
      'Subir la prensa para el cambio de modelo',
  'project.step.pressChangeoverDoorOpen':
      'Abrir la puerta para el cambio de modelo',
  'project.step.pressChangeoverSlideOutside':
      'Mover la corredera afuera para el cambio de modelo',
  'project.step.pressSafePositionRamUp':
      'Subir la prensa para la posiciÃ³n segura de carga compartida',
  'project.step.pressSafePositionDoorOpen':
      'Abrir la puerta para la posiciÃ³n segura de carga compartida',
  'project.step.pressSafePositionSlideOutside':
      'Mover la corredera afuera para la posiciÃ³n segura de carga compartida',
  'project.step.pressSafePositionComplete':
      'PosiciÃ³n segura de carga compartida establecida',
  'project.step.pressChangeoverRequestConfirmation':
      'Solicitar confirmación de herramental y material',
  'project.step.pressChangeoverAwaitConfirmation':
      'Esperar confirmación del cambio de modelo',
  'project.condition.pressModelSelected':
      'Hay una receta de modelo seleccionada',
  'project.condition.pressChangeoverConfirmation':
      'Herramental y material confirmados',
  'project.decision.pressChangeoverConfirm':
      'Confirme que el herramental y el material coinciden con la receta activa.',
  'project.decision.confirmChangeover': 'Confirmar cambio de modelo',
  'project.decision.repeatChangeoverPosition':
      'Repetir posicionamiento seguro para cambio',
  'project.interlock.feedRequiresControlPower':
      'El avance de pieza requiere mando activado',
  'project.interlock.feedRequiresGuardClosed':
      'El avance de pieza requiere el resguardo cerrado',
  // Demo integrada (SimRepository): estación A, transportador B, encajadora C.
  'project.module.StationA.name': 'Estación A',
  'project.module.StationA.description':
      'Estación de sujeción e inspección para el modelo de producto actual.',
  'project.module.ConveyorB.name': 'Transportador B',
  'project.module.ConveyorB.description':
      'Transportador independiente de transferencia de material.',
  'project.module.PackerC.name': 'Encajadora C',
  'project.module.PackerC.description':
      'Encajadora con una subunidad de etiquetado integrada.',
  'project.moduleType.clampStation': 'Estación de sujeción e inspección',
  'project.moduleType.transferConveyor': 'Transportador de transferencia',
  'project.moduleType.casePacker': 'Encajadora',
  'project.moduleType.labeler': 'Etiquetadora',
  'project.moduleType.lift': 'Elevador',
  'project.moduleType.rfidReader': 'Lector RFID',
  'project.step.awaitPallet': 'Esperar un palé del transportador',
  'project.step.readPalletTag': 'Leer la etiqueta del palé',
  'project.step.separatePart': 'Separar la siguiente pieza',
  'project.step.clampPart': 'Sujetar la pieza',
  'project.step.inspectAndRead': 'Inspeccionar y leer el código',
  'project.step.inspectPart': 'Inspeccionar la pieza',
  'project.step.readPartCode': 'Leer el código de la pieza',
  'project.step.robotPick': 'Recoger la pieza con el robot',
  'project.step.unclampPart': 'Soltar la sujeción',
  'project.step.awaitOutfeed': 'Esperar a que la encajadora acepte',
  'project.step.homeInitialize': 'Iniciar la referencia',
  'project.step.homeUnclamp': 'Abrir ambas sujeciones',
  'project.step.homeRobot': 'Llevar el robot a su posición de referencia',
  'project.step.homeDone': 'Estación referenciada',
  'project.step.changeoverInitialize': 'Iniciar el cambio de formato',
  'project.step.changeoverUnclamp': 'Abrir las sujeciones del útil',
  'project.step.changeoverSwapFingers': 'Cambiar los dedos de la pinza',
  'project.step.changeoverCommit': 'Aplicar los ajustes del modelo',
  'project.step.changeoverDone': 'Estación preparada para el nuevo modelo',
  'project.step.manualIdle': 'Esperando un comando manual',
  'project.step.conveyorInfeed': 'Transportar el palé hasta el tope',
  'project.step.liftRaise': 'Subir el elevador',
  'project.step.handOver': 'Entregar el palé a la estación A',
  'project.step.liftLower': 'Bajar el elevador',
  'project.step.formCarton': 'Formar una caja',
  'project.step.fillCarton': 'Llenar la caja',
  'project.step.labelCarton': 'Etiquetar la caja',
  'project.step.sealCarton': 'Cerrar la caja',
  'project.step.printLabel': 'Imprimir la etiqueta',
  'project.step.applyLabel': 'Aplicar la etiqueta',
  'project.status.producing': 'Produciendo.',
  'project.status.stopped': 'Detenida — pulse Inicio para arrancar.',
  'project.status.stopping': 'Terminando el ciclo y deteniéndose.',
  'project.status.starved':
      'Sin material — no llega palé del transportador.',
  'project.status.waitingClamp': 'Esperando a que cierre la sujeción.',
  'project.status.decisionPending': 'Esperando una decisión del operador.',
  'project.status.manualReady': 'Modo manual — lista para comandos.',
  'project.status.homing': 'Referenciando.',
  'project.status.homed': 'Referenciada — lista.',
  'project.status.changeover': 'Cambio de formato en curso.',
  'project.status.changeoverDone': 'Cambio de formato completado.',
  'project.status.safetyDemand': 'Resguardo abierto — salidas retiradas.',
  'project.status.safetyResetRequired':
      'Pulse el rearme de seguridad junto al resguardo.',
  'project.status.rearmRequired':
      'Tensión de mando desconectada — pulse Control On.',
  'project.status.packing': 'Encajando.',
  'project.status.labeling': 'Etiquetando.',
  'project.status.awaitingReset':
      'Despejado — esperando el rearme del operador.',
  'project.status.clampStep': 'Sujetando la pieza.',
  'project.status.transporting': 'Transportando.',
  'project.status.heartbeatLost': 'Se perdió la señal de vida.',
  'project.reason.cylinderTimeout':
      'El cilindro no alcanzó la posición ordenada.',
  'project.reason.airPressureLow':
      'La presión de aire está por debajo del umbral de servicio.',
  'project.reason.toolChange': 'Se recomienda cambiar la herramienta.',
  'project.reason.readRetry':
      'Falló la primera lectura del código — se lee de nuevo.',
  'project.reason.guardOpened': 'Se abrió la puerta del resguardo.',
  'project.reason.visionReject':
      'La inspección rechazó la pieza — enviada a retrabajo.',
  'project.reason.dimensionOutOfTolerance':
      'Profundidad medida fuera de tolerancia.',
  'project.reason.cartonJam': 'Caja atascada en la formadora.',
  'project.action.cylinderTimeout':
      'Compruebe ambos sensores de posición y el aire del cilindro; pruebe en MANUAL.',
  'project.consequence.cylinderTimeout':
      'El ciclo queda bloqueado hasta que el cilindro alcance su posición.',
  'project.action.positionDiscrepancy':
      'Compruebe ambos sensores de posición y su cableado.',
  'project.consequence.positionDiscrepancy':
      'Posición de sujeción no probada — las piezas podrían quedar sueltas.',
  'project.action.readRetry': 'Limpie la ventana del lector si se repite.',
  'project.consequence.readRetry':
      'El ciclo se alarga mientras se vuelve a leer el código.',
  'project.action.visionReject':
      'Revise el contenedor de retrabajo; inspeccione la superficie de la pieza.',
  'project.consequence.visionReject': 'La pieza no se encaja; va a retrabajo.',
  'project.action.toolChange':
      'Planifique un cambio de herramienta; responda la decisión en la estación.',
  'project.consequence.toolChange':
      'La precisión de recogida empeora con el desgaste de la herramienta.',
  'project.action.airPressureLow':
      'Compruebe el compresor y la unidad de mantenimiento del transportador.',
  'project.consequence.airPressureLow':
      'El transportador se ralentiza; la estación A puede quedarse sin material.',
  'project.action.linkLost':
      'Compruebe el cable de red al controlador de línea.',
  'project.consequence.linkLost':
      'La disponibilidad aguas abajo es desconocida hasta que vuelva el enlace.',
  'project.action.guardOpened':
      'Cierre el resguardo y pulse el rearme de seguridad.',
  'project.consequence.guardOpened':
      'Las salidas quedan retiradas hasta pulsar de nuevo Control On.',
  'project.command.toHome': 'A reposo',
  'project.command.toWork': 'A trabajo',
  'project.command.extend': 'Extender',
  'project.command.retract': 'Retraer',
  'project.command.clamp': 'Sujetar',
  'project.command.unclamp': 'Soltar',
  'project.command.robotHome': 'Ir a reposo',
  'project.command.jogPlus': 'Avance +',
  'project.command.jogMinus': 'Avance −',
  'project.command.pick': 'Recoger pieza',
  'project.command.triggerInspection': 'Disparar inspección',
  'project.command.triggerRead': 'Disparar lectura',
  'project.command.readTag': 'Leer etiqueta',
  'project.command.raise': 'Subir',
  'project.command.lower': 'Bajar',
  'project.command.open': 'Abrir',
  'project.command.close': 'Cerrar',
  'project.command.formCarton': 'Formar caja',
  'project.command.vacuumOn': 'Vacío activado',
  'project.command.vacuumOff': 'Vacío desactivado',
  'project.command.printTestLabel': 'Imprimir etiqueta de prueba',
  'project.cond.cylBExtended': 'Cilindro B extendido',
  'project.cond.areaSafe': 'Zona de trabajo segura',
  'project.state.homed': 'Referenciada',
  'project.state.guardClosed': 'Resguardo cerrado',
  'project.state.airOk': 'Presión de aire correcta',
  'project.state.partPresent': 'Pieza presente',
  'project.state.clamped': 'Sujetada',
  'project.state.palletAtStop': 'Palé en el tope',
  'project.state.downstreamReady': 'Aguas abajo lista',
  'project.decision.toolWorn':
      'La herramienta está desgastada. ¿Cambiarla ahora o terminar el lote?',
  'project.decision.replaceNow': 'Cambiar ahora',
  'project.decision.finishBatch': 'Terminar el lote',
  'project.decision.fingersSwapped':
      '¿Dedos de la pinza cambiados y bloqueados?',
  'project.decision.confirmSwapped': 'Sí — dedos cambiados',
  'project.interlock.cylinderPosition': 'El cilindro no está en posición.',
  'project.interlock.areaSafe': 'La zona de trabajo es segura.',
  'project.safety.doorNorth': 'Resguardo de acceso norte con bloqueo.',
  'project.safety.lightCurtain': 'Cortina fotoeléctrica de entrada, silenciada al pasar un palé.',
  'project.safety.safeValve': 'Válvula de escape neumática de seguridad.',
  'project.safety.estop': 'Circuito de parada de emergencia de la celda.',
  'project.safety.packerGuard': 'Vallado de la encajadora.',
  'project.config.mesEndpointIp': 'Dirección IP del MES',
  'project.config.mesPort': 'Puerto del MES',
  'project.config.clampSettleTime': 'Tiempo de asentamiento de la sujeción',
  'project.config.inspectionThreshold': 'Umbral de puntuación de inspección',
  'project.config.rejectBinCapacity': 'Capacidad del contenedor de rechazo',
  'project.config.mesHeartbeat': 'Intervalo de señal de vida del MES',
  'project.config.clampPressure': 'Consigna de presión de sujeción',
  'project.config.extendTimeout': 'Tiempo límite de extensión',
  'project.config.inspectionProgram': 'Programa de inspección',
  'project.config.beltSpeed': 'Velocidad de la cinta',
  'project.config.cartonsPerLayer': 'Cajas por capa',
  'project.config.glueTemperature': 'Temperatura de la cola',
  'project.config.labelTemplate': 'Plantilla de etiqueta',
  'project.config.lineTakt': 'Tiempo de ciclo de la línea',
  'project.dataClass.quality': 'Calidad',
  'project.dataClass.integration': 'Integración MES',
  'project.hardware.ethercatMaster':
      'Maestro de bus de campo en tiempo real de este controlador.',
  'project.hardware.ek1100': 'Acoplador EtherCAT de la celda de sujeción.',
  'project.hardware.ek1100Conveyor': 'Acoplador EtherCAT del transportador.',
  'project.hardware.el1008': 'Terminal de ocho entradas digitales de 24 V CC.',
  'project.hardware.el1904':
      'Terminal de cuatro entradas de seguridad TwinSAFE.',
  'project.hardware.el2008': 'Terminal de ocho salidas digitales de 24 V CC.',
  'project.hardware.el3021': 'Terminal de una entrada analógica de 4–20 mA.',
  'project.hardware.ax5103': 'Servoaccionamiento del eje del robot.',
  'project.hardware.ep2338':
      'Caja EtherCAT IP67 en el bastidor de la encajadora.',
  'project.hardware.spareSlot': 'Ranura de reserva para futuras entradas.',
  'project.hardware.identityMismatch':
      'La identidad no coincide: configurado EL1809, encontrado EL1808.',
  'project.io.cylBWorkFb1':
      'Realimentación principal de posición de trabajo del cilindro B.',
  'project.io.cylBWorkFb2':
      'Realimentación redundante de posición de trabajo del cilindro B.',
  'project.io.cylAHomeFb': 'Realimentación de posición de reposo del cilindro A.',
  'project.io.cylBToWork': 'Llevar el cilindro B a su posición de trabajo.',
  'project.io.cylAToWork': 'Llevar el cilindro A a su posición de trabajo.',
  'project.io.separatorExtended': 'Realimentación de separador extendido.',
  'project.io.separatorExtend': 'Extender el separador.',
  'project.io.partPresent': 'Pieza presente en la sujeción.',
  'project.io.guardClosed':
      'Entrada de puerta de resguardo cerrada desde la interfaz de seguridad.',
  'project.io.statusLamp': 'Lámpara de estado de la estación.',
  'project.io.clampPressure': 'Presión de sujeción.',
  'project.io.robotAxis': 'Posición del eje del robot.',
  'project.io.palletAtStop': 'Palé en el tope.',
  'project.io.liftUp': 'Elevador en posición superior.',
  'project.io.liftDown': 'Elevador en posición inferior.',
  'project.io.stopperOpen': 'Abrir el tope de palés.',
  'project.io.liftRaise': 'Subir el elevador.',
  'project.io.conveyorAir': 'Presión de aire del transportador.',
  'project.io.cartonPresent': 'Caja presente en la formadora.',
  'project.io.vacuumOn': 'Vacío de la formadora activado.',
  'project.decision.changeoverConfirm':
      '¿Están listos el herramental y el material de este modelo?',
  'project.decision.repeatPosition': 'Volver a llevar a la posición de carga',
  'project.decision.scrapPart': 'Desechar la pieza',
  'project.decision.retryPress': 'Intentar prensar de nuevo',
  'project.chain.changeover': 'Cambio de modelo',
  'project.model.m100': 'Pieza estándar, espera de 300 ms',
  'project.model.m200': 'Pieza pesada, espera de 600 ms',
  'project.model.m050': 'Pieza ligera, espera de 150 ms',
  'project.mailbox.refused.model_not_declared':
      'Esta estación no tiene ningún modelo con ese código',
  'project.step.changeoverValidateModel': 'Esperando la selección de un modelo',
  'project.step.changeoverRamUp': 'Subir la prensa a la posición de carga',
  'project.step.changeoverDoorOpen': 'Abrir la puerta para el cambio de modelo',
  'project.step.changeoverSlideOutside': 'Sacar la corredera de la prensa',
  'project.step.changeoverConfirm': 'Confirmar el herramental y el material',
  'project.step.changeoverComplete':
      'La prensa está preparada para este modelo',
  'project.chain.auto': 'Automático',
  'project.chain.home': 'Ir a inicio',
  'project.chain.manual': 'Manual',
  'project.module.door': 'Puerta de acceso',
  'project.module.partslide': 'Corredera de piezas',
  'project.module.partpresentsensor': 'Sensor de pieza presente',
  'project.module.twohand': 'Inicio bimanual',
  'project.module.airpressuremonitor': 'Monitor de presión de aire',
  'project.module.press': 'Prensa neumática',
  'project.module.pressram': 'Pistón de la prensa',
  'project.io.air_above_working': 'Aire por encima de 4.5 bar',
  'project.io.air_below_low': 'Aire por debajo de 0.3 bar',
  'project.io.close_door': 'Cerrar puerta',
  'project.io.door_closed': 'Puerta cerrada',
  'project.io.door_opened': 'Puerta abierta',
  'project.io.embedded': 'E/S discretas integradas',
  'project.io.estop_not_pressed': 'Paro de emergencia del panel sin presionar',
  'project.io.feeder_backward': 'Alimentador hacia atrás',
  'project.io.feeder_extended': 'Alimentador extendido',
  'project.io.feeder_forward': 'Alimentador hacia adelante',
  'project.io.feeder_retracted': 'Alimentador retraído',
  'project.io.lamp_left': 'Lámpara izquierda',
  'project.io.lamp_right': 'Lámpara derecha',
  'project.io.open_door': 'Abrir puerta',
  'project.io.part_present': 'Pieza presente',
  'project.io.press_down': 'Prensa abajo',
  'project.io.press_downward': 'Bajar prensa',
  'project.io.press_up': 'Prensa arriba',
  'project.io.press_upward': 'Subir prensa',
  'project.io.two_hand_left': 'Botón bimanual izquierdo',
  'project.io.two_hand_right': 'Botón bimanual derecho',
  'project.step.autoComplete': 'Contar el ciclo e iniciar el siguiente',
  'project.step.autoInitialize': 'Iniciar el ciclo automático',
  'project.step.awaitTwoHandStart':
      'Esperando pieza, presión de aire e inicio bimanual',
  'project.step.doorClose': 'Cerrar la puerta de protección',
  'project.step.doorOpen': 'Abrir la puerta de protección',
  'project.step.doorReopen': 'Volver a abrir la puerta de protección',
  'project.step.slideOutsideAfterAbort':
      'Volver a sacar la corredera tras la cancelación',
  'project.step.homeComplete': 'Posición de carga establecida',
  'project.step.homeDoorOpen': 'Abrir la puerta de protección',
  'project.step.homeRamUp': 'Subir el pistón de la prensa',
  'project.step.homeSlideOutside': 'Sacar la corredera',
  'project.step.manualJogExtend': 'Extender en manual el módulo seleccionado',
  'project.step.manualJogRetract': 'Retraer en manual el módulo seleccionado',
  'project.step.notReachedConfirm': 'Confirmar antes de desechar la pieza',
  'project.step.ramDown': 'Prensar la pieza',
  'project.step.ramUp': 'Subir el pistón de la prensa',
  'project.step.recordResult': 'Registrar el tiempo de prensado aplicado',
  'project.step.safeDoorOpen': 'Abrir la puerta de protección para cargar',
  'project.step.safeRamUp': 'Subir el pistón a la posición de carga',
  'project.step.safeSlideOutside': 'Sacar la corredera para cargar',
  'project.step.scrapPart': 'Desechar la pieza',
  'project.step.slideInside': 'Meter la corredera',
  'project.step.transferSettle': 'Dejar que la transferencia se estabilice',
  'project.mailbox.refused.alarm_blocks_start':
      'Restablezca la alarma activa antes de iniciar',
  'project.mailbox.refused.command_not_in_catalog':
      'Este módulo no acepta ese comando',
  'project.mailbox.refused.module_busy':
      'El módulo sigue ejecutando su último comando',
  'project.mailbox.refused.step_needs_running_single_step':
      'Avanzar un paso solo funciona con una secuencia paso a paso en marcha',
  'project.mailbox.refused.hold_needs_running_hold_to_run':
      'Mantener para mover solo funciona con una secuencia de ese tipo en marcha',
  'project.mailbox.refused.access_not_enforced':
      'Esta estación no gestiona cuentas de operador',
  'project.mailbox.refused.decision_out_of_range':
      'Esa respuesta no es una de las opciones ofrecidas',
  'project.mailbox.refused.force_not_permitted':
      'Solo se puede forzar en Manual y con la unidad detenida',
  'project.mailbox.refused.force_target_unknown':
      'Ese canal de salida no existe en esta estación',
  'project.mailbox.refused.mode_not_declared':
      'Esta estación no tiene secuencia para ese modo',
  'project.mailbox.refused.no_config_manifest':
      'Esta estación no publica configuración',
  'project.mailbox.refused.no_config_sets':
      'Esta estación no guarda conjuntos de configuración',
  'project.mailbox.refused.no_control_power':
      'Esta estación no tiene dominio de potencia de control',
  'project.mailbox.refused.no_shelving':
      'Esta estación no permite aplazar alarmas',
  'project.mailbox.refused.no_hold_run_control':
      'Esta estación no tiene mando de mantener para mover en la secuencia',
  'project.mailbox.refused.no_hold_to_run':
      'Esta estación no tiene mando de mantener para mover en comandos manuales',
  'project.mailbox.refused.no_oee': 'Esta estación no acumula OEE',
  'project.mailbox.refused.no_recipes':
      'Esta estación no tiene recetas ni cambio de modelo',
  'project.mailbox.refused.no_release_reports':
      'Esta estación no publica informe de liberación',
  'project.mailbox.refused.no_run_style':
      'Esta estación tiene un único estilo de marcha',
  'project.mailbox.refused.no_signal_tower':
      'Esta estación no tiene torre de señales',
  'project.mailbox.refused.no_step_control':
      'Esta estación no permite avanzar la secuencia paso a paso',
  'project.mailbox.refused.rejected': 'El comando fue rechazado',
  'project.mailbox.refused.target_not_addressable':
      'Ese destino no se puede alcanzar desde aquí',
  'project.mailbox.refused.unknown_kind': 'Comando desconocido',
  'project.mailbox.refused.command_ingress_collision':
      'Otra solicitud llegó al mismo tiempo; envíela de nuevo',
  'project.mailbox.refused.command_payload_invalid':
      'La solicitud está mal formada',
  'project.mailbox.refused.command_sequence_stale':
      'La solicitud está fuera de secuencia; envíela de nuevo',
  'project.reason.part_not_present': 'No hay pieza',
  'project.reason.two_hand_released': 'Mando bimanual soltado',
  'project.reason.wait_condition': 'Esperando una condición',
  'project.reason.wait_decision': 'Esperando una decisión del operador',
  'project.reason.wait_delay': 'Esperando un tiempo programado',
  'project.reason.part_not_present.action': 'Cargue una pieza',
  'project.reason.part_not_present.consequence':
      'El ciclo espera hasta que se cargue una pieza',
  'project.reason.two_hand_released.action':
      'Mantenga presionados los dos botones de inicio',
  'project.reason.two_hand_released.consequence':
      'El movimiento queda en espera mientras el mando bimanual está suelto',
  'project.reason.wait_condition.action':
      'Cumpla la condición que indica el paso',
  'project.reason.wait_condition.consequence':
      'El paso está esperando una condición',
  'project.reason.wait_decision.action': 'Responda la pregunta',
  'project.reason.wait_decision.consequence':
      'El paso está esperando una decisión del operador',
  'project.reason.wait_delay.action': 'No se requiere ninguna acción',
  'project.reason.wait_delay.consequence':
      'El paso está esperando un tiempo programado',
  'project.reason.clampNotConfirmed': 'Sujeción no confirmada.',
  'project.step.transport': 'Transporte',
  'project.config.transferSettleMs':
      'Tiempo de estabilización de la transferencia',
  'project.config.pressDwellMs': 'Tiempo de prensado',
  'project.config.stationNumber': 'Número de estación en la línea',
  'project.config.ramExtendLimitMs': 'Tiempo límite de bajada del pistón',
  'project.config.airPressureMinKpa': 'Presión de aire mínima',
  'project.mailbox.refused.config_key_unknown':
      'Esta estación no tiene ese ajuste. Es posible que la pantalla muestre una versión anterior de la máquina: vuelva a conectar e inténtelo de nuevo.',
  'project.mailbox.refused.config_out_of_range':
      'Ese valor está fuera del rango que permite este ajuste. Introduzca un valor dentro de los límites mostrados.',
  'project.mailbox.refused.config_requires_ready':
      'Este ajuste solo puede cambiarse con la estación detenida. Detenga la estación e inténtelo de nuevo.',
  'project.mailbox.refused.capture_not_registered':
      'Este ajuste no tiene un valor de máquina que capturar. Introduzca su valor.',
  'project.mailbox.refused.capture_needs_setup':
      'La captura requiere preparación manual sin fallas. Detenga y restablezca primero la estación.',
  'project.mailbox.refused.config_revision_stale':
      'La configuración disponible cambió. Vuelva a conectar e inténtelo de nuevo.',
  'project.mailbox.refused.config_set_model_load':
      'Los conjuntos de parámetros de modelo no pueden cargarse hasta conectar un almacén de recetas. Use la página de configuración del modelo.',
  'project.moduleType.pneumaticPress': 'Prensa neumática',
  'project.module.pneumaticPress.name': 'Prensa neumática',
  'project.module.pneumaticPress.description':
      'Prensa neumática con puerta de acceso enclavada, corredera de transferencia de piezas, inicio bimanual y potencia neumática controlada.',
  'project.controlDomain.press.name':
      'Dominio de seguridad y potencia neumática de la prensa',
  'project.safety.estopNc':
      'Circuito de paro de emergencia normalmente cerrado en buen estado.',
  'project.safety.pressGuard':
      'Posición del resguardo de acceso a la prensa según el sistema de seguridad.',
  'project.safety.twoHandControl':
      'Evaluación certificada del mando bimanual y estado de los botones.',
  'project.safety.pressSafeValve':
      'Confirmación de la válvula neumática de descarga con certificación de seguridad.',
  'project.interlock.doorCloseRequiresSlideInside':
      'La puerta solo puede cerrarse con la corredera totalmente adentro y detenida.',
  'project.interlock.doorOpenPermitted':
      'Se permite abrir la puerta de la prensa.',
  'project.interlock.slideMoveRequiresDoorOpen':
      'La corredera solo puede moverse con la puerta totalmente abierta y detenida.',
  'project.interlock.slideOutsideRequiresDoorOpen':
      'La corredera solo puede salir con la puerta totalmente abierta y detenida.',
  'project.interlock.pressRequiresGuardSlideTwoHandPower':
      'Bajar el pistón requiere la puerta cerrada, la corredera adentro, el mando bimanual activo y la potencia neumática confirmada.',
  'project.interlock.pressRequiresTwoHandHeld':
      'Se soltó el mando bimanual. Mantenga los dos botones presionados durante toda la carrera del pistón.',
  'project.interlock.pressRequiresGuardClosed':
      'Bajar el pistón requiere la puerta de protección totalmente cerrada.',
  'project.interlock.pressRequiresSlideInside':
      'Bajar el pistón requiere la corredera totalmente adentro.',
  'project.interlock.pressRequiresAirPressure':
      'Bajar el pistón requiere presión de aire comprimido confirmada.',
  'project.interlock.pressRequiresControlPower':
      'Bajar el pistón requiere la potencia de control neumática conectada.',
  'project.interlock.pressRequiresHealthyGuardSlide':
      'No se puede bajar el pistón mientras la puerta de protección o la corredera indiquen una falla.',
  'project.interlock.pressRamExtendPermitted': 'Se permite bajar el pistón.',
  'project.interlock.pressRetractPermitted': 'Se permite retraer el pistón.',
  'project.condition.twoHandStart': 'Inicio bimanual aceptado',
  'project.condition.jogRequested': 'Se solicita un movimiento manual',
  'project.condition.twoHandHeldDuringPress':
      'Mando bimanual mantenido durante el prensado',
  'project.condition.partPresent': 'Pieza presente en la posición de carga',
  'project.condition.airPressureOk':
      'Presión de aire comprimido por encima del umbral de operación',
  'project.error.pressRecipeInvalid':
      'El tiempo de prensado o de estabilización está fuera del rango validado.',
  'project.error.pressModeHasNoSequence':
      'El modo seleccionado de la prensa no tiene secuencia automática.',
  'project.error.twoHandReleasedDuringPress':
      'La señal bimanual evaluada se perdió durante el tiempo de prensado.',
  'project.alarmAction.pressInterlock':
      'Revise el paro de emergencia, la válvula de seguridad, la puerta, la corredera, el mando bimanual y la presión neumática antes de restablecer.',
  'project.alarmConsequence.pressInterlock':
      'La secuencia de la prensa está detenida y las solicitudes neumáticas funcionales se retiraron.',
  'project.step.pressAwaitTwoHand': 'Esperar el inicio bimanual',
  'project.step.pressCommandRamUp': 'Ordenar subir el pistón',
  'project.step.pressAwaitRamUp': 'Esperar pistón arriba',
  'project.step.pressCommandDoorOpen': 'Ordenar abrir la puerta',
  'project.step.pressAwaitDoorOpen': 'Esperar puerta abierta',
  'project.step.pressCommandSlideInside': 'Ordenar meter la corredera',
  'project.step.pressAwaitSlideInside': 'Esperar corredera adentro',
  'project.step.pressTransferSettle': 'Estabilizar la pieza transferida',
  'project.step.pressCommandDoorClose': 'Ordenar cerrar la puerta',
  'project.step.pressAwaitDoorClosed': 'Esperar puerta cerrada',
  'project.step.pressCommandRamDown': 'Ordenar bajar el pistón',
  'project.step.pressAwaitRamDown': 'Esperar pistón abajo',
  'project.step.pressDwell':
      'Mantener la fuerza durante el tiempo de la receta',
  'project.step.pressCommandSlideOutside': 'Ordenar sacar la corredera',
  'project.step.pressAwaitSlideOutside': 'Esperar corredera afuera',
  'project.step.pressHomeRam': 'Llevar el pistón arriba',
  'project.step.pressHomeDoor': 'Llevar la puerta a abierta',
  'project.step.pressHomeSlide': 'Llevar la corredera afuera',
};

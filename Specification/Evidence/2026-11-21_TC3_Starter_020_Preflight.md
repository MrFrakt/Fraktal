# TwinCAT starter 0.2.0 source and preflight — 2026-11-21

Source candidate based on Fraktal-I5.0 `eb714aefb`, with Core `0.26.11.0`, Modules
`0.18.1.0`, and starter `0.2.0`. Local compiler and test logs are in
`artifacts/tc3-020/`.

| Gate | Measured result |
| --- | --- |
| TwinCAT XAE, 3.1.4026.24 x64 | Installed Core, then Modules. Check All Objects passed for the eight repository solutions with zero compiler errors and warnings. Core and Modules reinstalled after the active-model selection fix. |
| Hand-authoring builds | Separately checked the PartPresent app and tests and the renamed MyMachine app and tests. All four passed. The renamed test manifest resolves all 13 source links and six folder entries. |
| TwinCAT static gates | Modern and 4024 source lint passed. The tool unittest suite ran 84 tests, including one skip. Strict consistency and generated compatibility checks passed. The export dry run reported zero errors. |
| HMI | Flutter 3.47.5 restored the lockfile, analysis passed, and 907 tests passed with 14 opt-in skips. The live starter test also passed analysis after adding the optional Hold injection. |
| Gateway | The gateway suite passed 44 tests. Live TwinCAT ADS-to-gateway acceptance remains pending. |
| Wiki preview | FraktalWeb preview of the TwinCAT quick start and hand-authoring page built. The generated station page links to the new page. Native capture tooling passed 33 tests. |

The native starter gate checked the isolated `UmRT_Default` target with no devices
and boot autostart off. The StarterTests application compiled and XAE activated
its configuration. Restart reported `license not found`. The trial file had
expired on November 19, the runtime remained in Config, and ADS port 851 did not
come up. The gate restored the original solution file. No PLC tests ran.
CoreModules, Press, the renamed runtime test, and the direct ADS and gateway
walkthroughs remain open pending a valid runtime license. The existing
0.1.0 qualification remains the last measured starter runtime record.

The public export retains CoreDemo pending qualification of 0.2.0. Tutorial
capture records still refer to their original source checkpoints. The new
captures need a committed candidate and the qualified capture VM.

| Local artifact | SHA-256 |
| --- | --- |
| Fraktal_Core.library | `590ac4f1e7925523e5693ed4d33c850b81f7de33a5af3268655c85494a165481` |
| Fraktal_Modules.library | `62ecbdf232a1a53e8cb0a48fde92d592a7bd7b001750c4935501425b3d7be29c` |
| hmi-tests.log | `cacd1b0e44198c94e780c6ea00c5cc123952f665aeaa0ed0ca80d8a5f521fac8` |
| web-native-capture-tests.log | `7abd49c82341a72e904976e34d17a803532d8539c21b55606220d05e53371ae5` |

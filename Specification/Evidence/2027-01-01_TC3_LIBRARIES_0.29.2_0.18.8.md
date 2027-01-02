# Fraktal_Core 0.29.2.0 and Fraktal_Modules 0.18.8.0: compile and tests, 2027-01-01

Source: commit `aa9116cda4c08b86a86f526e702545e598ad4294`. TwinCAT XAE 4026.29 on the test PC. Runtime: the PC's own usermode runtime, no I/O. Both libraries were built from that commit and installed with `Invoke-TwinCatLibraryInstall.ps1`, so this record also covers the changes of IMPLEMENTATION_NOTES §204 and §205.

| Built library | SHA-256 of the file |
| --- | --- |
| Fraktal_Core 0.29.2.0 | `d55f0239109f95ceca1f50f244365ab2df97aed76ae9730e22696b3feb919c9f` |
| Fraktal_Modules 0.18.8.0 | `dbde1eba833d145a3d341f7585653e4b924bf204485792ebedecf5a9b798c5cf` |

A library file carries its build time, so another build of the same source has another hash.

**Compile:** all 11 solutions of `Invoke-TwinCatBuild.ps1` passed with 0 errors and 0 warnings.

| Tests | Result | Raw log SHA-256 |
| --- | --- | --- |
| Core/Modules | 440 of 440 | `030b940c52e8e231557b2aff08adcc647987f18e71b586f7b7405ad18a6ede75` |
| Press | 9 of 9 | `ee25c15cab85ac4eec4f994d7ec6fe3c17b68fbf42e328a1c8be63fb5ffc9508` |
| Starter 0.2.6 | 15 of 15 | `6cc00602eca1288e295d074399514de43cda183e664c221daf77a65c729c5f92` |
| Screwdriver example | 28 of 28 | `cfb6853b31bc5b1c2a8d1357eaf029731c49ff4909a87f4062536748dc3eeb70` |
| Text channel over TCP | 17 of 17 | `526edc9241362a5d5a4bd3f4ec2c7de8afb272146acf56873b26ecad6286e8f7` |

Each passed on its first run. The text channel's tests used TF6310 and `Siemens/Tests/TextChannel/device.py` on the same PC.

**On the old code** the two extended tests fail, and only those:

| Run | Result | Failed test | Raw log SHA-256 |
| --- | --- | --- | --- |
| Core/Modules on the installed 0.29.1.0 and 0.18.7.0 | 439 of 440 | `A_device_without_wiring_refuses_its_command` (analog output) | `2d4ec8862540931f585e8ca003aac579c10c8eb8dd8d62eb70f9824608e255f1` |
| Press with the old `FB_PressDemoUnit` | 8 of 9 | `Model_changeover_is_transactional` (commit with nothing staged) | `1b805515316bcc80b7bf720717c7fa7ac04bf9e33013ab76880e296bf57af1f3` |

The installed 0.29.1.0 and 0.18.7.0 were builds of the source with §204, not the released files of starter 0.2.5.

**Not tested:** a physical controller, the HMI against this version, and the tutorial's steps with the new versions.

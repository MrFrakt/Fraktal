# Starter tutorial drafts

These pages are draft authoring material. Screenshot coverage, qualified capture
environment and second-person clean-machine acceptance are pending. They do not
replace the released onboarding pages yet.

Use [Quick Start](../QUICK_START.md) as the entry page. The
chapters below expand it into individual development actions. Capture every
visible action, including intermediate dialogs and before/after views where
needed; the pilot counts below are not a coverage limit.

| Chapter | Scope | Authored actions |
|---|---|---:|
| [TwinCAT starter](B/TwinCAT/STARTER.md) | Open, inspect, build and run the unmodified starter on an isolated simulated target | 66 |
| [Copy and rename](B/TwinCAT/RENAME.md) | Copy the starter folder, rename the solution, TwinCAT project and PLC project, then prove the copy still builds | 28 |
| [TIA starter](B/Siemens/STARTER.md) | Build the TIA starter by hand in TIA Portal V20, download it to a simulated CPU, read it in a watch table and prepare and download the web server | 59 |
| [Allen-Bradley starter](B/AllenBradley/STARTER.md) | Import `Starter.L5X` as your own Studio 5000 v38 project, inspect and verify it, download it to an emulated Logix Echo controller and read it in a Watch list | 37 |
| [Sequence languages](D/TwinCAT/SEQUENCE_LANGUAGES.md) | Read one chain in Structured Text, SFC and ladder. Internal press example, so not published until the starter has its own renditions | 8 |
| [Shared HMI](B/Shared/STARTER_HMI.md) | Discover, command, HOME/AUTO/Stop, inspect a travel fault and recover with one Reset | 36 |

The `.steps.yaml` beside each page is the authoritative authored step list. The
Markdown is generated from it using the native capture tools in FraktalWeb.
Capture IDs and HTML anchors stay stable. Text inputs remain copyable even when
an image is unavailable. Step counts here describe this authoring checkpoint;
the manifest supplies the exact count to the website gate.

The captured code checkpoint is `905558477f89a44aad4604c9cd2416677362195a`:
Core 0.26.10.0, Modules 0.18.0.2, starter-tc3-v0.1.0-rc1 and XAE/XAR 4026.24 x64.
The TIA chapter's checkpoint is `0e6b106b9e84da91dcd7d4c87dd1c3e475c0c929`:
starter-tia-v0.1.0-rc1 over the runtime source candidate, TIA Portal V20 and
S7-PLCSIM Advanced ([capture record](../../Siemens/Evidence/TIA_STARTER_CAPTURE_2026-11-17.md)).
The Allen-Bradley chapter's checkpoint is `66665c181a7796875c8888287d6428a8282cf799`:
starter-ab 0.2.0 with Fraktal_AB_Runtime 0.2.0 inside `Starter.L5X`, Studio 5000
Logix Designer v38 and FactoryTalk Logix Echo (1756-L81E at 38.011).
The manifests fingerprint the actual source bytes, so changing an input requires
capture revalidation. Tool, source, image, authored-step and review hashes are
checked independently.

Development pilot images remain outside this public guide tree. A screenshot
showing a native IDE does not prove that the PLC was running; its source-kind
credit states exactly what was captured. The browser HMI demo is a simulation
and cannot substitute for the shared chapter's native PLC connection.

Prerequisite installation (track A), the first developer modification (track C),
block-catalog pages, deployment fault entries and the full press/plant tutorials
are subsequent chapters. The two draft chapters above assume the exact native
libraries, IDE, HMI and isolated target are already prepared.

# Starter tutorials

The TwinCAT chapters, the shared HMI chapter, the three TIA chapters and the four
Allen-Bradley chapters are released: every picture was reviewed and approved. No second person has repeated a chapter on a clean machine yet.

Use [Quick Start](../QUICK_START.md) as the entry page. The
chapters below expand it into individual development actions. Capture every
visible action, including intermediate dialogs and before/after views where
needed; the pilot counts below are not a coverage limit.

| Chapter | Scope | Authored actions |
|---|---|---:|
| [TwinCAT starter](B/TwinCAT/STARTER.md) | Open, inspect, build and run the unmodified starter on an isolated simulated target | 71 |
| [Copy and rename](B/TwinCAT/RENAME.md) | Copy the starter folder, rename the solution, TwinCAT project and PLC project, then prove the copy still builds | 28 |
| [TIA starter](B/Siemens/STARTER.md) | Build the TIA starter by hand in TIA Portal V20, download it to a simulated CPU, read it in a watch table and prepare and download the web server | 63 |
| [Allen-Bradley starter](B/AllenBradley/STARTER.md) | Import `Starter.L5X` as your own Studio 5000 v38 project, inspect and verify it, download it to an emulated Logix Echo controller and read it in a Watch list | 37 |
| [Sequence languages](D/TwinCAT/SEQUENCE_LANGUAGES.md) | Read one chain in Structured Text, SFC and ladder, in the starter | 8 |
| [Shared HMI](B/Shared/STARTER_HMI.md) | Discover, command, HOME/AUTO/Stop, inspect a travel fault and recover with one Reset | 54 |

The `.steps.yaml` beside each page is the authoritative authored step list. The
Markdown is generated from it using the native capture tools in FraktalWeb.
Capture IDs and HTML anchors stay stable. Text inputs remain copyable even when
an image is unavailable. Step counts here describe this authoring checkpoint;
the manifest supplies the exact count to the website gate.

The TwinCAT chapters and the shared HMI chapter are pinned to
`dbfc467f3aaa0bdf2efae844a655bb7ec415ca75`: starter-tc3-v0.2.4 on Core 0.29.0.0
and Modules 0.18.6.0, XAE/XAR 4026.24 x64. All 161 frames were retaken on the
qualified TwinCAT capture host on 2026-12-28 UTC.
The three TIA chapters are pinned to `f5bcd1ee33dc037a252af9059bacb6a4e4d80739`:
starter-tia-v0.3.0, TIA Portal V20 and S7-PLCSIM Advanced V7.0. 39 of the 104 frames
were taken with it on the qualified TIA capture host on 2026-12-31 and approved on
2027-01-01. The other 65 were
taken with 0.2.2 at `c85b22cc972080b83ec28a0418936a07e336bfc3` and approved on
2026-12-28; a comparison report in each chapter's figures folder says why they still hold.
The four Allen-Bradley chapters are pinned to `45683f360b2d58e880b1b120421ff5d62f1d7c11`:
starter-ab 0.2.15 with Fraktal_AB_Runtime 0.2.10 inside `Starter.L5X`, Studio 5000
Logix Designer v38 and FactoryTalk Logix Echo (1756-L81E at 38.011). Twenty-five of the 128
frames were taken with it. The other 103 were taken with 0.2.12 at
`b62e75c8cf5d39ee6f2a57562046111c474537b9` and approved on 2026-12-28; a comparison
report in each chapter's figures folder says why they still hold.
The manifests fingerprint the actual source bytes, so changing an input requires
capture revalidation. Tool, source, image, authored-step and review hashes are
checked independently.

Unreviewed development pilot images remain outside this public guide tree. A screenshot
showing a native IDE does not prove that the PLC was running; its source-kind
credit states exactly what was captured. The browser HMI demo is a simulation
and cannot substitute for the shared chapter's native PLC connection.

Prerequisite installation (track A), the first developer modification (track C),
block-catalog pages, deployment fault entries and the full press/plant tutorials
are subsequent chapters. The chapters above assume the exact native
libraries, IDE, HMI and isolated target are already prepared.

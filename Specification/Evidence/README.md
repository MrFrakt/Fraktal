# Evidence

Dated records of what was actually built and run, behind the claims this project makes about itself (Part I §1.1 O10: status is reported as measured, not as hoped).

## What is published here

| File | Content |
|---|---|
| `<date>_<topic>.md` | The **summary**: what was run, on which compiler, runtime and library versions, against which source revision, and with what result. Each one states its own scope. |
| `<date>_<topic>.json` | The summary's **machine-readable record**: versions, gate results and the SHA-256 of every input and output it relies on. It is published only when its summary is. |

## What is not published, and how it stays checkable

**Kept in the maintainers' private archive:** the raw material behind each record:

- runtime and compiler logs;
- JUnit and TMC files;
- source snapshots and captures;
- the scripts used for a run;
- some review reports.

Two consequences:

- **Raw files are pinned by hash.** A summary names each raw file with its SHA-256, so the archived original can be shown to be the one the summary describes, without the file itself being public.
- **Some links do not resolve.** A link from a summary to a report that is not published here will not open. The summary still states what that report concluded; the link is kept rather than edited, because the records hash their summaries and the published bytes must match.

## Rules for these files

- **Append-only.** A record is never edited to match today. A correction is a new, dated record that says what it corrects.
- **Names removed.** On 2026-12-28 third-party names were taken out of the published copies of four files: `2026-10-06_TC3_MissingFeatures.md` and its `.json`, `2026-10-06_TC3_PersistMedium.md` and `2026-11-21_TC3_Starter_020_Runtime.md`. No result, version or hash was changed, and the archived originals are unchanged.
- **Bench identities.** AMS Net IDs, host names and paths that appear in records are those of the maintainers' isolated development and test benches at the time, not of any production machine.
- **Scope.** A compile result, a runtime test on a usermode runtime, and a run on physical I/O are different claims. Each record says which one it makes.

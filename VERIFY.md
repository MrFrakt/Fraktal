# Verifying a Fraktal download

Each file on a Fraktal release page on GitHub has a published SHA-256. Check it
before you use the file. A file whose hash differs from the published one is not
the file we released: delete it and download it again from the release page.

Fraktal is alpha. What each release was qualified on is in
[Specification/COMPATIBILITY.md](Specification/COMPATIBILITY.md), under the
release's own tag, for example `starter-tc3-v0.2.5`.

## What a release carries

| Release | Tag form | Files |
| --- | --- | --- |
| TwinCAT starter | `starter-tc3-vMAJOR.MINOR.PATCH` | `starter-tc3-vX.Y.Z.zip`, `starter-tc3-vX.Y.Z.zip.sha256` |
| Siemens TIA Portal starter | `starter-tia-vMAJOR.MINOR.PATCH` | `starter-tia-vX.Y.Z.zip`, `starter-tia-vX.Y.Z.zip.sha256` |
| Allen-Bradley starter | `starter-ab-vMAJOR.MINOR.PATCH` | `starter-ab-vX.Y.Z.zip`, `starter-ab-vX.Y.Z.zip.sha256` |

A starter archive is the starter's folder (`FraktalCore/PLC/<brand>/Starter`) at
the commit the release names, and nothing else. The PLC libraries it builds on
are not in the archive: they are in this public repository at the same commit,
in `FraktalCore/PLC/TwinCAT/Framework/`, `FraktalCore/PLC/Siemens/Library/` and
`FraktalCore/PLC/Allen-Bradley/Library/`, and are installed as the starter's README says. (The Allen-Bradley
`Starter.L5X` also carries copies of the Add-On Instructions it uses.)

The HMI has its own pre-releases, `hmi-vX.Y.Z-alpha`: the Windows installer
`FraktalSetup-X.Y.Z-alpha.exe` with the native HMI and the gateway, and the
Android app `fraktal-hmi-android-X.Y.Z-alpha.apk`, each with its `.sha256` file.
Neither is signed with a release key. They are compiled files, so a rebuild can
differ in time stamps and in the build path; the release page names the commit
and the commands.

## Check the hash

Download the file and its `.sha256` file from the release page into one folder.

**Windows (PowerShell):**

```powershell
(Get-FileHash .\starter-tc3-v0.2.5.zip -Algorithm SHA256).Hash -eq (Get-Content -Raw .\starter-tc3-v0.2.5.zip.sha256).Trim().Split()[0]
```

It must print `True`.

**Linux:**

```sh
sha256sum -c starter-tc3-v0.2.5.zip.sha256
```

**macOS:**

```sh
shasum -a 256 -c starter-tc3-v0.2.5.zip.sha256
```

Both must print `OK`.

GitHub also shows each file's SHA-256 next to it on the release page; it must
match the `.sha256` file.

## Rebuild a starter archive yourself

A starter archive is made from the public repository with Git (2.42 or later),
so you can rebuild it and compare it with the release, file by file:

```sh
git clone https://github.com/MrFrakt/Fraktal && cd Fraktal
git archive --format=zip -9 --mtime=<commit time> --prefix=starter-tc3-v0.2.5/ \
  -o starter-tc3-v0.2.5.zip <commit>:FraktalCore/PLC/TwinCAT/Starter
```

`<commit>` is the commit the release names, and `<commit time>` is that commit's
committer date (`git show -s --format=%cI <commit>`). With the same Git and zlib
the result is byte-identical. With another version the compression can differ,
so if your hash does not match the release, compare the extracted files instead:
they must be identical to the folder at that commit.

## Report a mismatch

If a file from a Fraktal release page does not match its published hash, do not
use it. Open an issue on [MrFrakt/Fraktal](https://github.com/MrFrakt/Fraktal/issues)
with the file name, the hash you computed and where you downloaded it.

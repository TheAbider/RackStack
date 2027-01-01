# Security assurance case

This page says what RackStack promises about security, what backs that up, and what it doesn't promise. The OpenSSF Best Practices badge asks for a page like this under the name `assurance_case`. If you've found a hole, [SECURITY.md](../SECURITY.md) says how to report it.

## The claim

RackStack runs as administrator, and it's made for administrators. So the claim is about everybody else:

> Somebody who isn't an administrator on a server can't use RackStack to become one, and can't use it to get at the passwords and keys it handles.

It only holds if nobody but administrators can write to the folder RackStack runs from. The program, `rackstack.config.json`, and `batch_config.json` are in there, and RackStack does what they say. `Install-RackStack.ps1` uses two such folders: `C:\Program Files\RackStack` with `-Install`, and `C:\ProgramData\RackStack\program` without. `C:\Temp` isn't one.

## Threats

What's worth protecting:

- Administrator rights on the server. Everything else rests on them.
- Passwords and keys. Some you type in, such as the password of a domain account. Others RackStack shows you, such as a BitLocker recovery key.
- `rackstack.config.json`. It says what gets installed and where it comes from, and it can hold license keys and the access secret of your file server.
- The releases. A bad one reaches everybody who uses RackStack.
- The logs. They say what was done on the server, and passwords must not get into them.

Who it's protected from:

- Somebody who is signed in to the same server without administrator rights. They can start programs and put files into open folders such as `C:\Temp`.
- Somebody on the same network. They can listen, change what isn't encrypted, and answer in the name of another computer.
- Somebody who wants to slip something into a release, directly or through a GitHub action that the build uses.

What RackStack can't do anything about:

- An administrator of the same server. They can do everything RackStack can.
- Malware in the session it runs in, a keylogger, or a rootkit.
- Holes in Windows, .NET, PowerShell, or Hyper-V.
- The people who run the file server you tell it to use. They decide what's in an installer there.
- A protection you turn off yourself, such as `RequireHash`.

## Where something comes in from outside

<picture>
  <source media="(max-width: 600px) and (prefers-color-scheme: dark)" srcset="images/trust-boundaries-phone-dark.svg">
  <source media="(max-width: 600px)" srcset="images/trust-boundaries-phone.svg">
  <source media="(prefers-color-scheme: dark)" srcset="images/trust-boundaries-dark.svg">
  <img alt="RackStack.exe runs as administrator and has seven boundaries. It reads (1) its settings in rackstack.config.json, (2) its entry in the registry, (3) state files in %ProgramData%, for admins and SYSTEM only, and (4) downloaded updates and installers next to them, with the same rights. It starts (5) tools of Windows such as msiexec.exe, and talks to (6) the file server, over HTTPS or, inside your own network, HTTP, and (7) the iSCSI and SAN network, which is unencrypted and belongs on a VLAN of its own." src="images/trust-boundaries.svg">
</picture>

1. Settings: RackStack reads `rackstack.config.json`, and in batch mode `batch_config.json`, from its own folder. `Test-BatchConfig` checks a batch file before the first step.
2. Registry: the update and the weekly update check look up where RackStack is installed. Only administrators can write to that place. A path with `..`, control characters, or characters that mean something to `cmd.exe` is refused all the same.
3. State files: the undo list of a batch, the list of past actions, and backups that can hold secrets are in `%ProgramData%\RackStack\state`. Only Administrators and SYSTEM can open that folder.
4. Downloads: updates and installers go into folders next to it, with the same rights. They're checked there and started from there.
5. Other programs: RackStack starts tools that belong to Windows, such as `msiexec.exe` and `dism.exe`. What comes from outside is checked before it gets into a command line, and quotes are doubled where it becomes part of a command.
6. File server: you decide between HTTPS and HTTP. With HTTPS, Windows checks the certificate, and nothing in RackStack skips that. With HTTP, everybody on the way can read and change what's sent, and that includes the access secret. Use HTTPS as soon as you set a `ClientSecret`.
7. iSCSI and SAN: this traffic isn't encrypted, so it belongs on a VLAN of its own.

## What backs it up

### SC-1: What comes in is checked before it's used

- Host names, IP addresses, VLANs, license keys, and passwords are each checked by a function of their own, for example `Test-ValidHostname` and `Test-ValidIPAddress` in `Modules/03-InputValidation.ps1`.
- These functions say what's allowed, not what's forbidden. So a null byte is refused, and so is a Cyrillic letter that looks like a Latin one. `Tests/Pester/InputValidation.Tests.ps1` tries both.
- Every build throws random input at three of them: 500 host names, 500 IP addresses, and 300 VLANs (`Tests/Pester/Fuzz.Tests.ps1`).
- Options on the command line that have a fixed set of values, such as `-Tier`, take nothing else.

What speaks against it: somebody can write anything into `batch_config.json` and skip the questions. That's why `Test-BatchConfig` checks the file with the same functions.

### SC-2: Nobody else decides what runs as administrator

- `Get-ProtectedDirectory` in `Modules/35-Utilities.ps1` makes the folders in `%ProgramData%\RackStack`. Everybody may create folders in `%ProgramData%`, so somebody else could have been there first. That's why it looks at the folder again each time: who owns it, who has rights to it, and whether it's a link. If it isn't ours, it gets another name and a new one takes its place. If there's no safe folder, RackStack stops.
- Updates, installers, and the script that removes RackStack after a restart are only ever in these folders. So nobody can swap a file after it was checked and before it's started.
- `Install-RackStack.ps1` has copies of the functions for this and for updates, and a test compares them with the originals. It downloads RackStack into a folder of the same kind, and starts nothing that doesn't match the hash in the text of the release, also if the file was there already.
- The undo list is PowerShell code. `Test-RackStackStateFileAcl` checks who owns that file and who can change it before RackStack reads it.
- Installers from Microsoft need a valid signature from Microsoft. Updates have to match the SHA-256 hash in the text of the release.
- Agents from your file server have to match a SHA-256 hash, too. If there isn't one, RackStack asks you. With `-Silent` and in batch mode it refuses.

What speaks against it: the hash of an agent usually comes from the same file server as the agent. Put it into your settings instead (`HashManifest`, see [Configuration](Configuration.md#agent-installer)), and the file server alone can't change it.

### SC-3: Passwords and keys stay out of files

- Passwords are kept as `SecureString`. Where Windows wants plain text, that memory is overwritten right after (`ZeroFreeBSTR`).
- While a new password, a BitLocker recovery key, or the secret for Azure Arc is in use, the log is paused.
- `Write-StructuredLog` replaces every value whose name contains a word such as `password`, `token`, or `secret`. The list is in `Modules/02-Logging.ps1`.
- A batch file can't hold passwords. RackStack asks for them when it needs them.
- gitleaks looks for secrets in every push and pull request, and once a week in the whole history.

What speaks against it: somebody could log a password under a name that isn't on the list. No test can rule that out, so new names are added together with the code that uses them. And where Windows wants plain text, .NET makes a copy that RackStack can't overwrite. It stays in memory until .NET cleans up.

### SC-4: You can check a release

- Each release has the SHA-256 hash of every file, in its text and in `release-hashes.txt`.
- Each file is signed with Sigstore (`.sig` and `.pem`), since 1.98.54. There's no private key that could get lost or stolen.
- GitHub certifies which workflow built the file, and from which commit: `gh attestation verify RackStack.zip --owner TheAbider`. In the words of SLSA, that's Build Level 2.
- The build only uses GitHub actions that are pinned to a commit. The repository's settings refuse all others.
- Nothing gets into `master` without a pull request.

What speaks against it: whoever takes over the maintainer's account can publish a bad release, and all of this would still say it's genuine. The account needs a second factor to sign in, and Sigstore keeps a public log of every signature, so it wouldn't stay a secret. RackStack's own update compares the hash, but doesn't check the signature.

### SC-5: The log says what was done

- Functions that change something note it with `Add-SessionChange`. When you exit, RackStack shows the list.
- The whole session is recorded in a transcript, apart from the pauses above.
- Reports and exports get their real name only once they're complete, so you never mistake half a file for a whole one.

What speaks against it: a new function could forget to note its change. The tests look for that in many functions, but not in every one.

## Known risks

### CR-1: There's one maintainer

Only one person can publish a fix. If that person is gone for long, somebody has to fork RackStack; [GOVERNANCE.md](../GOVERNANCE.md) says how. The source is public, and the builds run on GitHub.

### CR-2: CodeQL can't read PowerShell

It only checks the JavaScript and the workflows here. The PowerShell code is checked by PSScriptAnalyzer, by `Tests/command-check.ps1`, which finds calls that can't work, and by the tests.

### CR-3: Most tests read the code instead of running it

They notice when a protection disappears from the source, but not whether it works. Section 211 in `Tests/Run-Tests.ps1` tries the protections from SC-2 for real. Line coverage is measured for two modules, `02-Logging` and `03-InputValidation`, and says nothing about the others. Measuring more of them is on the [roadmap](../ROADMAP.md).

### CR-4: Two builds of the same source aren't identical

The script is the same down to the last byte. In `RackStack.exe`, the compiler that comes with Windows writes the time of the build and a random ID. So compare the hash and the signature of the published file, not your own build with it. The `RackStack.exe` in `RackStack.zip` is built once and used for every release. Its hash is in [`dist/launcher/starter.json`](../dist/launcher/starter.json), and the build stops if the file doesn't match.

### CR-5: Settings can turn protections off

`rackstack.config.json` can switch off the hash check for agents and exclude folders from Defender. `-Silent` answers every question with its default. RackStack doesn't check who can write to its own folder. That matters even more once you schedule the export or the update check, because they start the program from there as SYSTEM.

### CR-6: Logs and reports are in an open folder

`C:\Temp` is a normal folder. Everybody who can sign in to the server can read what's in it and add files. RackStack writes its log and most reports there, and never starts anything from it. If people without administrator rights sign in to your servers, set `TempPath` to a folder that's closed to them.

### CR-7: A saved password passes through a command line

To save a credential, RackStack hands the password to `cmdkey.exe`, which only takes it as an option. If a server records the command lines of new processes (event 4688), the password is in its security log afterwards.

## Keeping this page right

A change that touches one of these points changes this page in the same commit, and the drawing with it. If something here isn't true, please report it like a hole.

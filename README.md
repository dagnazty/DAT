# DAT · Dag's Audit Tool

Read-only auditing for local Windows machines. Run a single check, take a full snapshot, or compare two snapshots to see what changed. No agent, network scan, upload, or registry changes.

## Quick start

Run from Windows PowerShell 5.1 or PowerShell 7 on 64-bit Windows:

```powershell
# Interactive menu. Use 23 for Full audit, 24 to save, and 25 to compare.
.\dat_main.ps1

# Only check the security and endpoint collectors listed here.
.\dat_main.ps1 -Audit -Section Defender,Firewall,TcpListeners,UdpBindings

# Save a baseline, then run again later to produce a current snapshot.
.\dat_main.ps1 -Audit -SnapshotPath .\baseline.json
.\dat_main.ps1 -Audit -SnapshotPath .\current.json

# Compare the same machine over time and save a shareable summary.
.\dat_main.ps1 -Baseline .\baseline.json -Current .\current.json -HtmlPath .\changes.html -Redacted
```

A one-off audit can also produce HTML: `-Audit -HtmlPath .\audit.html -Redacted`. Output files must be new; DAT will not overwrite an existing baseline. Snapshots can be compared on any platform with PowerShell 7.

## What DAT checks

The menu covers OS, CPU, memory, disks, local accounts and groups, adapters, services, installed software, hardware, licensing, Windows event logs, Defender and firewall, performance, uptime, processes, hotfixes, drivers, Windows Server Backup, TCP listeners, UDP bindings, registry startup entries, scheduled tasks, and physical disk health.

Capture both snapshots under the same Windows account with comparable privileges. If the accounts differ or an older snapshot has no account marker, DAT skips current-user software and startup changes but still compares machine-wide entries. The private JSON stores an account fingerprint; HTML and redacted console output omit it.

A comparison focuses on software additions, removals and changes; Defender and local Windows Firewall profile settings; listening endpoints and their owning process names; Run/RunOnce entries; and scheduled-task actions. It ignores process-ID churn. The firewall check compares the locally saved profile enabled state and default inbound/outbound actions (`PersistentStore`), not the effective policy that includes Group Policy (`ActiveStore`) or individual firewall rules. A bound port does not prove remote reachability, and a startup entry is an inventory item, not a malware verdict.

- **Collected**: the provider returned successfully, possibly with zero records. This is not a security pass.
- **Not checked**: the command failed or the provider is unavailable. Some checks need elevated rights or optional Windows components. Uncollected or missing sections are shown as **Not compared**.
- Software inventory uses the local-machine native and 32-bit uninstall keys and the current user’s uninstall key. Portable software, other users' private installs, and some Store apps may not appear.
- Raw JSON and ordinary HTML can contain hostnames, IPs, account names, command arguments and event text. Keep them private. `-Redacted` emits counts and categories only in the HTML and console output; it **does not redact** a JSON snapshot requested in the same command.

## Test

```powershell
.\tests\Test-Dat.ps1       # Mocked end-to-end checks using the actual entry point
.\tests\Test-Dat.ps1 -Live # Add read-only checks against Windows providers
```

[MIT License](LICENSE). Provided as-is without warranty.

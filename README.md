<p align="center">
  <img src="Assets/dat_logo.webp" alt="DAT skull logo" width="260">
</p>

# DAT - Desktop Audit Tool

**dag's Audit Tool** is a comprehensive PowerShell-based security and compliance auditing platform for Windows environments. It provides both an advanced GUI and command-line interface for in-depth system analysis, compliance checking, and automated monitoring.

The GUI is built around the DAT skull mark with two monochrome themes: **Reaper** (dark, default) and **Bone** (light). Blood red is reserved for destructive and critical actions.

---

## 🚀 **Quick Start**

### **Launch Advanced GUI (Recommended)**
```cmd
.\Launch_DAT_GUI_Advanced.bat
```

### **Launch Interactive CLI**
```powershell
.\dat_main.ps1
```

### **Run Tests**
```powershell
.\Tests\Test_Advanced_Features.ps1
```

---

## ✨ **Key Features**

### **Core Audit Functions (27, organized in 5 categories)**

Checks are grouped in the GUI as **System Health**, **Inventory**, **Security Posture**, **Threat Hunting**, and **Accounts & Access**.
- ✅ **System Uptime** - Boot time and uptime tracking
- ✅ **Running Processes** - Active process monitoring
- ✅ **Performance Metrics** - CPU, Memory, Disk usage
- ✅ **Hardware Inventory** - Complete hardware details
- ✅ **Event Log Summary** - Event log analysis
- ✅ **Security Update Status** - Windows Update status
- ✅ **Software Licensing** - License and activation info
- ✅ **Windows Update History** - Update installation history
- ✅ **Drivers Information** - Driver inventory
- ✅ **Backup Status** - Backup configuration check
- ✅ **Open Network Ports** - Network port scanning
- ✅ **User Groups** - User and group memberships
- ✅ **Registry Scan** - Suspicious registry entry detection
- ✅ **Disk Health** - HDD/SSD health check
- ✅ **Firewall Status** - Per-profile firewall state and defaults
- ✅ **BitLocker Status** - Volume encryption and key protectors
- ✅ **Installed Software** - Full software inventory from the registry
- ✅ **Pending Reboot** - CBS / Windows Update / file-rename reboot flags
- ✅ **Autoruns** - Run keys, startup folders, non-Microsoft scheduled tasks
- ✅ **Services Audit** - Unquoted paths, non-standard accounts, stopped auto-start services
- ✅ **Defender Health** - Real-time protection, tamper protection, signature age, scan times
- ✅ **Insecure Protocols** - SMBv1, RDP/NLA, legacy TLS, LLMNR
- ✅ **Certificate Expiry** - Expired and expiring machine certificates
- ✅ **Failed Logons** - Event 4625 aggregation with brute-force flagging
- ✅ **USB History** - Historical USB storage devices
- ✅ **Privileged Accounts** - Local admins, non-expiring passwords, stale accounts
- ✅ **Shares Audit** - SMB shares with Everyone access flagged

### **Advanced Features**
- 🎨 **Advanced GUI** - 4-tab interface with all features
- 📊 **Multi-Format Export** - CSV, HTML, JSON
- 🔒 **Compliance Framework** - CIS & NIST benchmarks
- 🚨 **Multi-Channel Alerting** - Email, Discord, Slack, Teams, Event Log
- 📅 **Scheduled Audits** - Windows Task Scheduler integration
- 🔌 **Plugin System** - Extensible custom checks
- 🌐 **Remote Auditing** - Audit multiple computers
- 📈 **Historical Analysis** - Trend tracking and statistics
- ⚙️ **Configuration Management** - JSON-based settings

---

## 🖥️ **Advanced GUI**

The Advanced GUI provides easy access to all features through 4 organized tabs:

### **Tab 1: Run Audits**
- Select audit functions with checkboxes
- Run audits with real-time progress
- View results in data grid
- Export to CSV (separate files per function)
- Generate HTML reports
- Run compliance checks
- Send test alerts

### **Tab 2: Settings**
- Configure performance thresholds (CPU, Memory)
- Set up email alerts (SMTP configuration)
- Configure webhooks (Discord, Slack, Teams)
- Save and test alert configurations

### **Tab 3: Scheduled Audits**
- Create automated daily/weekly/monthly audits
- Configure task schedules
- View and manage scheduled tasks
- Enable email notifications

### **Tab 4: Plugins**
- View available plugins
- Run custom plugins
- Create new plugins from templates
- Extend functionality

---

## 📋 **Usage**

### **Interactive Mode**
```powershell
.\dat_main.ps1
```

### Selective audits and before/after snapshots

The legacy CLI menu still includes its existing CSV export at **24**. Open the new selective audit menu with **25**, or run these commands from PowerShell:

```powershell
.\dat_main.ps1 -Audit -Section Defender,Firewall,TcpListeners,UdpBindings
.\dat_main.ps1 -Audit -SnapshotPath .\baseline.json
.\dat_main.ps1 -Audit -SnapshotPath .\current.json
.\dat_main.ps1 -Baseline .\baseline.json -Current .\current.json -HtmlPath .\changes.html -Redacted
```

- Selective audit runs only the requested sections. A missing or failing Windows provider is labeled **Not checked**. Collection requires Windows; comparing saved snapshots does not.
- The diff covers software, Defender, local Windows Firewall profile settings, listening TCP and bound UDP endpoints, Run/RunOnce entries, and scheduled-task actions. It ignores process-ID churn. The firewall check reads locally saved enabled/default inbound/default outbound settings (`PersistentStore`), not effective Group Policy or individual rules. A bound port does not prove remote reachability.
- Use comparable privileges on the same PC for both captures. Current-user software and startup changes require a matching account marker; machine-level checks remain comparable without it.
- Raw JSON and ordinary HTML contain private machine details. The redacted HTML and console summaries show counts, not inventory values. These snapshot commands do not send alerts or modify the existing GUI, scheduler, or audit history.

### Compare snapshots in Mayhem's GUI

1. Open **Compare** and use **Capture snapshot** before and after a change, or browse to two existing DAT JSON snapshots. The first capture fills **Baseline** and the next fills **Current**. Captures run only the eight comparable checks.
2. Click **Compare**. Filter by Added, Removed, Changed, or Not compared, and select a finding to see its baseline and current values.
3. Use **Export redacted HTML** for a counts-only copy of the entire comparison. The export does not include raw findings, host or account identity, or file paths; the on-screen filter does not limit the export.

Keep raw JSON snapshots private. Neither capture nor comparison sends alerts, changes the scheduler, or updates audit history. Use new output filenames; existing files are not overwritten.

### Scheduled Compare (Mayhem)

1. Capture a known-good snapshot in **Compare**. In **Scheduled Compare**, use **Use Compare baseline** or browse to that snapshot.
2. Choose local checks and click **Run now (preview)**. This reads current settings without saving a job, state, or alerts. The result separates collected checks, change counts, and sections that could not be compared.
3. Pick daily or weekly (including the day) and a local time, then **Create schedule**. It pins a private copy under your own Local AppData and creates a new Windows task without replacing existing tasks. Keep DAT in its current folder. The task runs under your Windows account only while signed in; missing permissions show as unavailable, not as removals.
4. **Record local change alerts** is off by default. Enable it if you want the most recent new drift displayed in the tab after refreshing. There is no email, webhook, or automatic repair. Identical drift does not raise another alert unless conditions first return to the baseline or change again. Last-run summaries and alerts contain counts, not raw details; the pinned snapshot remains private.
5. Use **Pause**, **Resume**, or **Remove schedule** in Scheduled Compare to manage that job, without changing existing legacy audits. Removing a Windows task leaves the pinned baseline and last-run record in Local AppData; remove that job's folder separately if you no longer need the private files.

Direct Administrators membership uses the built-in group SID (it does not expand domain or nested group membership). Firewall still means local profile settings, not effective policy. Scheduled-task changes remain available in manual Compare so DAT does not alert on its own new schedule. Legacy audit jobs are not rewritten automatically; newly saved legacy schedules use a corrected check-list argument.

### **Standalone Function Usage**

#### Run a single function:
```powershell
. .\Functions\Get-SystemUptime.ps1
Get-SystemUptime
```

#### Run with CSV export:
```powershell
. .\Functions\Get-SystemUptime.ps1
Get-SystemUptime -CsvPath "SystemUptime.csv"
```

#### Run directly from PowerShell:
```powershell
powershell -Command ". .\Functions\Get-RunningProcesses.ps1; Get-RunningProcesses -CsvPath 'processes.csv'"
```

---

## 🔒 **Compliance Checks**

Run automated compliance checks against industry standards:

```powershell
. .\Functions\Test-Compliance.ps1
Test-Compliance -Standards CIS,NIST -CsvPath "compliance_report.csv"
```

**Supported Standards:**
- **CIS Benchmarks** - Password policies, Firewall, Defender, Audit policies
- **NIST Controls** - Account management, Guest accounts, Password requirements

---

## 🚨 **Alerting System**

Send alerts through multiple channels:

```powershell
. .\Functions\Send-Alert.ps1
Send-Alert -Subject "Alert Title" -Message "Alert message" -Channels EventLog,Email,Webhook -Severity Critical
```

**Supported Channels:**
- 📝 **Event Log** - Windows Application Event Log (always available)
- 📧 **Email** - SMTP email alerts
- 🎮 **Discord** - Rich embedded Discord messages
- 💬 **Slack** - Slack workspace notifications
- 📊 **Microsoft Teams** - Teams channel alerts

**Severity Levels:** Critical, Warning, Info

---

## 📅 **Scheduled Audits**

Create automated audits using Windows Task Scheduler:

```powershell
. .\Functions\New-ScheduledAudit.ps1
New-ScheduledAudit -TaskName "Daily_Security_Audit" -Frequency Daily -Time "09:00" -EnabledChecks SystemUptime,SecurityUpdateStatus,OpenPorts
```

**Frequencies:** Daily, Weekly, Monthly

---

## 🌐 **Remote Auditing**

Audit multiple computers simultaneously:

```powershell
. .\Functions\Invoke-RemoteAudit.ps1
Invoke-RemoteAudit -ComputerName "SERVER01","SERVER02" -AuditFunctions @("Get-SystemUptime","Get-SecurityUpdateStatus") -CsvPath "remote_audit.csv"
```

**Requirements:**
- WinRM enabled on target systems
- Administrator rights
- Network connectivity

---

## 📈 **Historical Analysis**

Track performance and trends over time:

```powershell
. .\Functions\Save-AuditHistory.ps1

# Save audit results
Save-AuditHistory -AuditData $auditResults

# Analyze trends
Get-AuditTrends -FunctionName "Get-PerformanceMetrics" -Days 30 -CsvPath "trends.csv"

# Retrieve history
Get-AuditHistory -FunctionName "Get-SystemUptime" -Days 7
```

---

## 🔌 **Plugin System**

Extend DAT with custom plugins:

```powershell
. .\Functions\Invoke-Plugin.ps1

# List available plugins
Get-AvailablePlugins

# Run a plugin
Invoke-Plugin -PluginName "Custom-SecurityScan"

# Create new plugin
New-PluginTemplate -PluginName "MyCustomCheck" -Description "My custom audit"
```

---

## ⚙️ **Configuration**

Edit `Config\DefaultConfig.json` to customize:

```json
{
  "thresholds": {
    "cpuUsageWarning": 70,
    "cpuUsageCritical": 90,
    "memoryUsageWarning": 80,
    "memoryUsageCritical": 95
  },
  "alerting": {
    "enabled": true,
    "email": {
      "smtpServer": "smtp.company.com",
      "port": 587,
      "from": "audit@company.com",
      "to": ["admin@company.com"]
    },
    "webhook": {
      "url": "https://discord.com/api/webhooks/YOUR_ID/YOUR_TOKEN"
    }
  },
  "compliance": {
    "enabled": true,
    "standards": ["CIS", "NIST"]
  }
}
```

---

## 📊 **Export Formats**

### **CSV Export**
```powershell
Get-SystemUptime -CsvPath "uptime.csv"
```
- Separate file per function
- Timestamped filenames
- Excel-compatible

### **HTML Reports**
```powershell
. .\Functions\New-HTMLReport.ps1
New-HTMLReport -OutputPath "report.html" -AuditData $auditResults -CompanyName "Your Company"
```
- Professional formatting
- All audit data in one report
- Print-ready

---

## 🎯 **Common Use Cases**

### **Daily Security Monitoring**
1. Schedule daily audit at 6 AM
2. Include: SecurityUpdateStatus, OpenPorts, RegistryScan
3. Enable Discord alerts
4. Review reports each morning

### **Weekly Compliance Reports**
1. Schedule weekly audit on Mondays
2. Run full compliance check
3. Export to CSV and HTML
4. Send to compliance team

### **On-Demand Investigation**
1. Open Advanced GUI
2. Select specific functions
3. Run audit immediately
4. Export results for analysis

### **Fleet Management**
1. Use remote auditing
2. Audit all servers/workstations
3. Aggregate results
4. Identify issues across fleet

---

## 📁 **File Structure**

```
DAT\
├── DAT_GUI_Advanced.ps1          # Advanced GUI (skull-branded, Reaper/Bone themes)
├── Launch_DAT_GUI_Advanced.bat   # GUI launcher
├── dat_main.ps1                  # Interactive CLI
├── Run-ScheduledAudit.ps1        # Entry point used by scheduled tasks
├── Assets\
│   ├── dat_logo.webp             # Original skull mark
│   ├── dat_logo.png              # PNG version (light backgrounds)
│   └── dat_logo_dark.png         # White-on-transparent (GUI header / icon)
├── Config\
│   └── DefaultConfig.json        # Configuration
├── Functions\
│   ├── Get-*.ps1                 # 27 audit functions
│   ├── Test-Compliance.ps1       # Compliance checks
│   ├── Send-Alert.ps1            # Multi-channel alerts
│   ├── New-ScheduledAudit.ps1    # Task scheduling
│   ├── Invoke-Plugin.ps1         # Plugin system
│   ├── Invoke-RemoteAudit.ps1    # Remote auditing
│   ├── Save-AuditHistory.ps1     # Historical analysis
│   └── New-HTMLReport.ps1        # HTML reports
├── Plugins\
│   └── Custom-SecurityScan.ps1   # Sample plugin
├── Examples\
│   ├── Examples.ps1              # Usage examples (run from repo root)
│   └── Demo-DAT-Features.ps1     # Feature demo (run from repo root)
├── Tests\                        # Test & debug scripts
└── Legacy\
    ├── DAT_GUI.ps1               # Old basic GUI
    └── Launch_DAT_GUI.bat        # Old GUI launcher
```

---

## 🔧 **Requirements**

- **Windows 10/11** or **Windows Server 2016+**
- **PowerShell 5.1** or higher
- **Administrator rights** (for most functions)
- **.NET Framework 4.5+** (for GUI)

**Optional:**
- SMTP server (for email alerts)
- Discord/Slack/Teams webhook (for chat alerts)
- WinRM enabled (for remote auditing)

---

## 🚀 **Getting Started**

1. **Clone or download** the repository
2. **Open PowerShell** as Administrator
3. **Navigate** to the DAT directory
4. **Set execution policy** (if needed):
   ```powershell
   Set-ExecutionPolicy -ExecutionPolicy RemoteSigned -Scope CurrentUser
   ```
5. **Launch the GUI**:
   ```cmd
   .\Launch_DAT_GUI_Advanced.bat
   ```
6. **Configure settings** (Tab 2)
7. **Run your first audit** (Tab 1)

---

## 📚 **Documentation**

- **`Examples\Examples.ps1`** - Code examples
- **`Tests\Test_Advanced_Features.ps1`** - Feature testing
- **`Tests\Test-SendAlert.ps1`** - Alert system test
- **`Tests\Test-DiscordWebhook.ps1`** - Discord webhook test

---

## 🆘 **Troubleshooting**

### **GUI won't launch**
```powershell
Set-ExecutionPolicy -ExecutionPolicy RemoteSigned -Scope CurrentUser
```

### **Functions not recognized**
```powershell
# Load function manually
. .\Functions\FunctionName.ps1
```

### **Access denied errors**
Run PowerShell as Administrator

### **Remote auditing fails**
Enable WinRM on target systems:
```powershell
Enable-PSRemoting -Force
```

---

## 🎉 **Features Summary**

| Feature | GUI | CLI | Status |
|---------|-----|-----|--------|
| 27 Audit Functions | ✅ | ✅ | Complete |
| CSV Export | ✅ | ✅ | Complete |
| HTML Reports | ✅ | ✅ | Complete |
| Compliance Checks | ✅ | ✅ | Complete |
| Email Alerts | ✅ | ✅ | Complete |
| Discord Webhooks | ✅ | ✅ | Complete |
| Slack Webhooks | ✅ | ✅ | Complete |
| Teams Webhooks | ✅ | ✅ | Complete |
| Scheduled Audits | ✅ | ✅ | Complete |
| Remote Auditing | ❌ | ✅ | Complete |
| Historical Analysis | ❌ | ✅ | Complete |
| Plugin System | ✅ | ✅ | Complete |
| Configuration | ✅ | ✅ | Complete |

**Total: 25+ Features - All Complete!** 🎉

---

## 🤝 **Contributing**

Contributions are welcome! Feel free to:
- Report bugs
- Suggest features
- Submit pull requests
- Create custom plugins

---

## ⚠️ **Disclaimer**

This tool is provided **'as is'**, without warranty of any kind. Use at your own risk. Always test in a non-production environment first.

---

## 📄 **License**

This project is licensed under the MIT License - see the [LICENSE.md](https://github.com/dagnazty/dags-audit-tool/blob/main/LICENSE) file for details.

---

## 🌟 **What's New**

### **Version 2.0 - Advanced Features**
- ✨ Advanced GUI with 4 tabs
- 🚨 Multi-channel alerting (Email, Discord, Slack, Teams)
- 🔒 CIS & NIST compliance checks
- 📅 Scheduled audit automation
- 🌐 Remote system auditing
- 📈 Historical data and trend analysis
- 🔌 Extensible plugin architecture
- ⚙️ JSON-based configuration

---

**DAT - Your complete enterprise security and compliance platform!** 🚀

For questions or support, please open an issue on GitHub.

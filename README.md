<div align="center">

# 🛠️ PowerShell IT Support Toolkit

### A professional collection of PowerShell scripts for Windows administration, IT support, troubleshooting, automation, and system diagnostics.

![PowerShell](https://img.shields.io/badge/PowerShell-5.1%2B%20%7C%207.x-5391FE?logo=powershell&logoColor=white)
![Windows](https://img.shields.io/badge/Platform-Windows-0078D6?logo=windows&logoColor=white)
![License](https://img.shields.io/badge/License-Proprietary-red.svg)
![Status](https://img.shields.io/badge/Status-Active-success)
![Maintenance](https://img.shields.io/badge/Maintained-Yes-brightgreen)

</div>

---

## 📖 Overview

PowerShell IT Support Toolkit is a curated collection of PowerShell scripts designed to simplify common IT support and Windows administration tasks.

The project focuses on real-world scenarios encountered by IT Support Engineers, Help Desk Technicians, and System Administrators, providing practical scripts for system diagnostics, troubleshooting, automation, reporting, networking, and Windows management.

Every script is written with readability, consistency, and maintainability in mind while following PowerShell best practices and Microsoft's approved naming conventions.

---

# ✨ Features

- Windows Administration
- IT Support Automation
- Network Diagnostics
- Service Management
- Event Log Analysis
- Storage Management
- User Management
- System Health Reporting
- PowerShell Best Practices
- Professional Documentation

---

# 📂 Project Structure

```text
PowerShell-IT-Support-Toolkit
│
├── assets/
├── docs/
├── examples/
├── output/
├── screenshots/
│
├── scripts/
│   ├── automation/
│   ├── common/
│   ├── eventlogs/
│   ├── networking/
│   ├── reports/
│   ├── services/
│   ├── storage/
│   ├── system/
│   └── users/
│
├── .gitignore
├── LICENSE
└── README.md
```

---

# 📁 Repository Organization

| Directory | Purpose |
|-----------|---------|
| assets | Images and project branding |
| docs | Documentation for scripts and guides |
| examples | Example outputs and demonstrations |
| logs | Local log files generated during script execution |
| output | Local generated reports and exported files |
| screenshots | Screenshots used in the documentation |
| scripts | PowerShell scripts organized by category |

*Note: The `output` and `logs` directories contain local generated files and are not intended to be committed to the repository.*

---

# 📦 Script Categories

## 🖥️ System

Scripts related to Windows system information, resource monitoring, and hardware diagnostics.

- Get-SystemInfo
- Get-Uptime
- Get-DiskInfo
- Get-MemoryUsage
- Get-CPUUsage

---

## 🌐 Networking

Scripts for network troubleshooting and diagnostics.

- Invoke-NetworkDiagnostics
- Get-IPConfiguration
- Test-Internet
- Test-Ping
- Test-Port
- TraceRoute
- Flush-DNS
- Renew-IP

---

## ⚙️ Services

Manage Windows Services.

- Get-AllServices
- Restart-ServiceSafely
- Start-Service
- Stop-Service

---

## 📋 Event Logs

Analyze Windows Event Viewer logs.

- Export-EventLogs
- Get-BootEvents
- Get-SystemErrors

---

## 💾 Storage

Storage management and cleanup.

- Clear-TempFiles
- Find-LargeFile
- Get-DiskSpaceReport

---

## 👤 Users

Local Windows user management.

- List-LocalUsers
- Enable-User
- Disable-User
- Password-Expiry

---

## 📊 Reports

Generate useful system reports.

- Get-SystemInventory
- New-PCReport

---

## 🤖 Automation

Automation scripts for repetitive IT tasks.

- Backup-FolderData
- New-LocalUser
- Scheduled-Cleanup

---

# 🎯 Project Goals

The primary objectives of this project are:

- Build a reusable PowerShell toolkit for IT professionals.
- Automate repetitive administrative tasks.
- Demonstrate practical PowerShell scripting skills.
- Follow Microsoft's PowerShell best practices.
- Create a well-documented GitHub portfolio project.

---

# 🚧 Project Status

**Version:** v1.0.0

This repository is currently under **Active Development**. New scripts, improvements, and releases will be added progressively.

---

# 📄 License

This project is **proprietary and closed-source**. All rights are reserved by the copyright holder.

---

<div align="center">

Made with ❤️ using PowerShell

</div>
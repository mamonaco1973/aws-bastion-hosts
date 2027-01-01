<powershell>
# ==============================================================================
# windows_server.ps1 — Remote Desktop on, firewall open to the bastions, rename
#
# Needs no network. The rename needs a restart, so it comes last.
# ==============================================================================

# Remote Desktop on, with Network Level Authentication
$ts = 'HKLM:\System\CurrentControlSet\Control\Terminal Server'
Set-ItemProperty -Path $ts -Name fDenyTSConnections -Value 0
Set-ItemProperty -Path "$ts\WinStations\RDP-Tcp" -Name UserAuthentication -Value 1

# The built-in Remote Desktop rules, on every profile, from the two bastions only
Get-NetFirewallRule -DisplayGroup 'Remote Desktop' |
  Set-NetFirewallRule -Enabled True -Profile Any -RemoteAddress ${bastion_public_ip}, ${bastion_ssm_ip}

Rename-Computer -NewName 'WINDOWS-SERVER' -Force -Restart
</powershell>

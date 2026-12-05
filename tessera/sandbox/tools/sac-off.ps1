# Smart App Control off - only inside Sandbox, never on the host: it blocks installers without reputation
$key = "HKLM:\SYSTEM\CurrentControlSet\Control\CI\Policy"
Set-ItemProperty -Path $key -Name VerifiedAndReputablePolicyState -Value 0 -Type DWord
"state: " + (Get-ItemProperty $key).VerifiedAndReputablePolicyState
& CiTool.exe --refresh --json | Out-Null
"citool exit: " + $LASTEXITCODE

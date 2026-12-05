# Installed Slate: version, signer, service, processes
$app = "C:\Program Files\Slate\Slate.exe"
if (Test-Path $app) {
    $signature = Get-AuthenticodeSignature $app
    "app: " + (Get-Item $app).VersionInfo.ProductVersion + ", signer " + $signature.SignerCertificate.Subject + " " + $signature.SignerCertificate.Thumbprint
} else { "app: not installed" }
Get-Service slate-daemon -ErrorAction SilentlyContinue | ForEach-Object { "service: " + $_.Name + " " + $_.Status + " " + $_.StartType }
Get-Process slate* -ErrorAction SilentlyContinue | Group-Object Name | ForEach-Object { "process: " + $_.Name + " x" + $_.Count }

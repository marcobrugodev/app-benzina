# Crea la chiave con cui si firma CarburAuto per il Play Store.
# Si usa una volta sola. La password resta sul computer.
param(
  [string]$Cartella = (Join-Path $env:USERPROFILE 'Documents\CarburAuto-firma'),
  [string]$Impostazioni = (Join-Path $PSScriptRoot '..\..\android\key.properties'),
  [string]$Keytool = 'C:\Program Files\Android\Android Studio\jbr\bin\keytool.exe',
  [Security.SecureString]$Password
)
$ErrorActionPreference = 'Stop'
$chiave = Join-Path $Cartella 'carburauto.jks'
$Impostazioni = [IO.Path]::GetFullPath($Impostazioni)

function ConvertTo-Testo([Security.SecureString]$s) {
  (New-Object Net.NetworkCredential('', $s)).Password
}

if (-not (Test-Path $Keytool)) { Write-Host "Non trovo keytool: $Keytool"; exit 1 }
foreach ($f in $chiave, $Impostazioni) {
  if (Test-Path $f) { Write-Host "Esiste gia': $f. Non tocco nulla."; exit 1 }
}

if ($Password) { $testo = ConvertTo-Testo $Password }
else {
  Write-Host 'Scegli una password di almeno 12 caratteri: lettere, numeri e . _ -'
  Write-Host 'Mentre scrivi vedrai solo asterischi.'
  $testo = ConvertTo-Testo (Read-Host 'Password' -AsSecureString)
  if ($testo -cne (ConvertTo-Testo (Read-Host 'Ripeti la password' -AsSecureString))) {
    Write-Host 'Le due password sono diverse. Riprova.'; exit 1
  }
}
if ($testo -notmatch '^[A-Za-z0-9._-]{12,}$') {
  Write-Host 'Password non valida: almeno 12 caratteri, solo lettere, numeri e . _ -'; exit 1
}

New-Item -ItemType Directory -Force $Cartella | Out-Null
$env:PASSWORD_FIRMA = $testo
try {
  & $Keytool -genkeypair -keystore $chiave -storetype PKCS12 -alias carburauto `
    -keyalg RSA -keysize 2048 -validity 10000 -dname 'CN=MarcoBrugo, C=IT' `
    -storepass:env PASSWORD_FIRMA
  if ($LASTEXITCODE -ne 0) { Write-Host 'Chiave non creata.'; exit 1 }
} finally { Remove-Item Env:PASSWORD_FIRMA }

$righe = "storeFile=$($chiave -replace '\\', '/')", 'keyAlias=carburauto', "storePassword=$testo"
[IO.File]::WriteAllLines($Impostazioni, $righe, (New-Object Text.UTF8Encoding $false))
Write-Host ''
Write-Host "Fatto. La chiave e' qui: $chiave"
Write-Host 'Fanne una copia fuori da questo computer e segnati la password.'

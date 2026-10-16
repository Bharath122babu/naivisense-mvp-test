<#! Prepare new, independent production secrets and Android signing locally.
Never reads or rotates the demo database's encryption/signing keys. No deployment.
#>
$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent $PSScriptRoot
$privateRoot = [IO.Path]::GetFullPath((Join-Path $projectRoot '.local/production'))
if (Test-Path -LiteralPath $privateRoot) { throw 'Production private directory already exists; refusing to overwrite keys.' }
[IO.Directory]::CreateDirectory($privateRoot) | Out-Null
$currentSid = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
& icacls.exe $privateRoot /inheritance:r /grant:r "*${currentSid}:(OI)(CI)F" '*S-1-5-18:(OI)(CI)F' | Out-Null
if ($LASTEXITCODE -ne 0) { throw 'Private production directory permissions could not be restricted.' }
function New-Secret {
    $bytes = New-Object byte[] 32
    $generator = [Security.Cryptography.RandomNumberGenerator]::Create()
    try { $generator.GetBytes($bytes) } finally { $generator.Dispose() }
    return [BitConverter]::ToString($bytes).Replace('-','').ToLowerInvariant()
}
$productionValues = @{}
foreach ($name in @('POSTGRES_PASSWORD','RUNTIME_DB_PASSWORD','JWT_ACCESS_SECRET','JWT_REFRESH_SECRET','GOOGLE_OAUTH_STATE_SECRET','FIELD_ENCRYPTION_KEY','BACKUP_ENCRYPTION_KEY')) {
    $productionValues[$name] = New-Secret
}
$template = [IO.File]::ReadAllText((Join-Path $projectRoot 'deploy/.env.production.example'))
foreach ($name in $productionValues.Keys) {
    $template = [regex]::Replace($template,"(?m)^${name}=.*$",("${name}=" + $productionValues[$name]))
}
$template += "`nBACKUP_ENCRYPTION_KEY=$($productionValues['BACKUP_ENCRYPTION_KEY'])`n"
$utf8 = New-Object Text.UTF8Encoding $false
[IO.File]::WriteAllText((Join-Path $privateRoot 'environment.env'), $template, $utf8)
$env:NS_PRODUCTION_STORE_PASSWORD = New-Secret
try {
    $keytool = (Get-Command keytool.exe -ErrorAction Stop).Source
    $store = Join-Path $privateRoot 'upload.p12'
    & $keytool -genkeypair -noprompt -storetype PKCS12 -keystore $store -alias naivisense-production -keyalg RSA -keysize 3072 -sigalg SHA256withRSA -validity 10000 -storepass:env NS_PRODUCTION_STORE_PASSWORD -keypass:env NS_PRODUCTION_STORE_PASSWORD -dname 'CN=NaiviSense Production, OU=Release, O=NaiviSense, C=IN'
    if ($LASTEXITCODE -ne 0) { throw 'Production Android keystore generation failed; existing files preserved for inspection.' }
    $properties = "storeFile=$($store.Replace('\','/'))`nstorePassword=$env:NS_PRODUCTION_STORE_PASSWORD`nkeyPassword=$env:NS_PRODUCTION_STORE_PASSWORD`nkeyAlias=naivisense-production`n"
    [IO.File]::WriteAllText((Join-Path $privateRoot 'key.properties'), $properties, $utf8)
    $certificate = & $keytool -list -v -keystore $store -storepass:env NS_PRODUCTION_STORE_PASSWORD -alias naivisense-production
    if ($LASTEXITCODE -ne 0) { throw 'Production signing identity could not be verified.' }
    $certificate | Select-String -Pattern 'SHA1:|SHA256:' | ForEach-Object { $_.Line.Trim() }
} finally {
    Remove-Item Env:NS_PRODUCTION_STORE_PASSWORD -ErrorAction SilentlyContinue
}
Write-Output 'Separate production secrets and signing identity prepared under .local/production with restricted Windows permissions.'
Write-Output 'Host, domain, SMTP, Google consent, off-host backup and alert configuration still require real provider values.'

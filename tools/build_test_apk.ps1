param([Parameter(Mandatory=$true)][string]$ServerUrl, [switch]$Optimized, [string]$WakeUrl = '')
$ErrorActionPreference = 'Stop'
$projectRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$server = [Uri]$ServerUrl
if (-not $server.IsAbsoluteUri -or $server.Scheme -notin @('http','https') -or $server.UserInfo -or $server.Query -or $server.Fragment -or $server.AbsolutePath -ne '/') {
    throw 'Supply only a server origin, for example http://192.168.1.5:8000 or https://app.example.com'
}
$origin = $server.GetLeftPart([UriPartial]::Authority)
if ($WakeUrl -and (-not $WakeUrl.StartsWith('https://') -or ([Uri]$WakeUrl).UserInfo)) { throw 'WakeUrl must be a credential-free HTTPS endpoint.' }
if ($Optimized -and $server.Scheme -ne 'https') { throw 'Public optimized test builds require HTTPS.' }
$toolchainRoot = Join-Path ([Environment]::GetFolderPath('UserProfile')) '.naivisense/toolchains'
$sdkPath = Join-Path $toolchainRoot 'android-sdk'
if (-not (Test-Path -LiteralPath $sdkPath)) { $sdkPath = Join-Path $projectRoot '.local/android-sdk' }
$flutterSdk = Join-Path $toolchainRoot 'flutter-sdk'
if (-not (Test-Path -LiteralPath $flutterSdk)) { $flutterSdk = Join-Path $projectRoot '.local/flutter-sdk' }
$flutterPath = Join-Path $flutterSdk 'bin/flutter.bat'
if (-not (Test-Path -LiteralPath $sdkPath) -or -not (Test-Path -LiteralPath $flutterPath)) { throw 'Install this project''s Android SDK and Flutter tools first.' }
$env:JAVA_HOME = Split-Path (Split-Path (Get-Command java.exe).Source -Parent) -Parent
$env:ANDROID_HOME = $sdkPath
$env:ANDROID_SDK_ROOT = $sdkPath
$env:ANDROID_USER_HOME = Join-Path $projectRoot '.local/android-user'
$env:GRADLE_USER_HOME = Join-Path ([Environment]::GetFolderPath('UserProfile')) '.naivisense/cache/gradle'
$env:FLUTTER_SUPPRESS_ANALYTICS = 'true'
$env:CI = 'true'
$env:GIT_CONFIG_COUNT = '1'
$env:GIT_CONFIG_KEY_0 = 'safe.directory'
$env:GIT_CONFIG_VALUE_0 = $flutterSdk
$env:NAIVISENSE_DEBUG_KEYSTORE = Join-Path $env:ANDROID_USER_HOME 'debug.keystore'
New-Item -ItemType Directory -Path $env:ANDROID_USER_HOME,$env:GRADLE_USER_HOME -Force | Out-Null
if (-not (Test-Path -LiteralPath $env:NAIVISENSE_DEBUG_KEYSTORE)) {
    & (Join-Path $env:JAVA_HOME 'bin/keytool.exe') -genkeypair -keystore $env:NAIVISENSE_DEBUG_KEYSTORE -storepass android -keypass android -alias AndroidDebugKey -dname 'CN=Android Debug,O=Android,C=US' -keyalg RSA -keysize 2048 -validity 10000
    if ($LASTEXITCODE -ne 0) { throw 'Testing key generation failed' }
}
Push-Location (Join-Path $projectRoot 'naivisense')
$previousTestBuild = $env:NAIVISENSE_OPTIMIZED_TEST_BUILD
try {
    & $flutterPath precache --android
    if ($LASTEXITCODE -ne 0) { throw 'Android engine download failed' }
    if ($Optimized) {
        $env:NAIVISENSE_OPTIMIZED_TEST_BUILD = 'true'
        # One shareable APK for modern and older ARM phones, excluding emulators.
        & $flutterPath build apk --release --target-platform android-arm,android-arm64 --no-pub "--dart-define=NAIVISENSE_API_BASE_URL=$origin/api/v1" "--dart-define=NAIVISENSE_SOCKET_URL=$origin" "--dart-define=NAIVISENSE_WAKE_URL=$WakeUrl"
    } else {
        Remove-Item Env:NAIVISENSE_OPTIMIZED_TEST_BUILD -ErrorAction SilentlyContinue
        & $flutterPath build apk --debug --no-pub "--dart-define=NAIVISENSE_API_BASE_URL=$origin/api/v1" "--dart-define=NAIVISENSE_SOCKET_URL=$origin"
    }
    if ($LASTEXITCODE -ne 0) { throw 'APK build failed' }
} finally {
    $env:NAIVISENSE_OPTIMIZED_TEST_BUILD = $previousTestBuild
    Pop-Location
}
$outputName = if ($Optimized) { 'NaiviSense.apk' } else { 'NaiviSense-phone-test.apk' }
$builtName = if ($Optimized) { 'app-release.apk' } else { 'app-debug.apk' }
$releaseDirectory = Join-Path $projectRoot 'releases'
New-Item -ItemType Directory -Path $releaseDirectory -Force | Out-Null
$destination = Join-Path $releaseDirectory $outputName
Copy-Item -LiteralPath (Join-Path $projectRoot "naivisense/build/app/outputs/flutter-apk/$builtName") -Destination $destination -Force
$checksum = (Get-FileHash -LiteralPath $destination -Algorithm SHA256).Hash.ToLowerInvariant()
[IO.File]::WriteAllText("$destination.sha256", "$checksum  $outputName`n")
Write-Output "Created: $destination"
Write-Output "Backend: $origin"
Write-Output "SHA-256: $checksum"

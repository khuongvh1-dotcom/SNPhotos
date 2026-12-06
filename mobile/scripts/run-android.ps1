param(
    [string]$DeviceId,
    [switch]$BuildOnly
)

$ErrorActionPreference = 'Stop'
$repo = (Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
$workspace = Split-Path -Parent $repo
$buildMobile = Join-Path $workspace '.android-build/current/mobile'
$flutterRoot = Join-Path $workspace '.android-build/flutter'
$cargoRoot = Join-Path $env:TEMP 'snphotos-p05-rust/cargo'
$flutter = Join-Path $flutterRoot 'bin/flutter.bat'
$dart = Join-Path $flutterRoot 'bin/cache/dart-sdk/bin/dart.exe'

foreach ($path in @($flutter, $dart, (Join-Path $cargoRoot 'bin/rustup.exe'),
    (Join-Path $repo 'mobile/generated/openapi/pubspec.yaml'), (Join-Path $repo 'mobile/lib/routing/router.gr.dart'))) {
    if (!(Test-Path -LiteralPath $path -PathType Leaf)) { throw "Missing build input: $path" }
}

if (!$BuildOnly -and !$DeviceId) {
    $devices = @(adb.exe devices | ForEach-Object {
        if ($_ -match '^(\S+)\s+device\s*$') { $Matches[1] }
    })
    if ($LASTEXITCODE -ne 0 -or $devices.Count -ne 1) { throw 'Connect one Android device or specify -DeviceId.' }
    $DeviceId = $devices[0]
}

$savedEnvironment = @{}
foreach ($key in 'FLUTTER_ROOT','CARGO_HOME','RUSTUP_TOOLCHAIN','Path') {
    $savedEnvironment[$key] = [Environment]::GetEnvironmentVariable($key, 'Process')
}
Push-Location -LiteralPath $repo
try {
    # Windows PowerShell can turn a redirected native stderr progress line into an
    # exception. The tools below report failure through their process exit codes.
    $ErrorActionPreference = 'Continue'
    & wsl.exe -- env "FORK_VERSION=$env:FORK_VERSION" bash mobile/scripts/prepare-android-debug.sh
    if ($LASTEXITCODE -ne 0) { throw 'Could not prepare the Android source and brand assets.' }
    $env:FLUTTER_ROOT = $flutterRoot
    $env:CARGO_HOME = $cargoRoot
    $channel = Select-String -LiteralPath 'native/crates/native_core_ffi/rust-toolchain.toml' -Pattern '^channel = "([^"]+)"'
    $env:RUSTUP_TOOLCHAIN = $channel.Matches[0].Groups[1].Value
    $env:Path = "$flutterRoot\bin\cache\dart-sdk\bin;$flutterRoot\bin;$cargoRoot\bin;$env:Path"
    Set-Location -LiteralPath $buildMobile -ErrorAction Stop
    & $flutter pub get --offline --enforce-lockfile
    if ($LASTEXITCODE -ne 0) {
        & $flutter pub get --enforce-lockfile
        if ($LASTEXITCODE -ne 0) { throw 'Could not resolve the prepared Flutter dependencies.' }
    }
    & $dart run easy_localization:generate -S ../i18n/gallery/merged
    if ($LASTEXITCODE -ne 0) { throw 'Could not generate the branded translations.' }
    & $dart run bin/generate_keys.dart
    if ($LASTEXITCODE -ne 0) { throw 'Could not generate the translation keys.' }
    if ($BuildOnly) {
        & $flutter build apk --debug --no-pub
    } else {
        & $flutter run --no-pub -d $DeviceId
    }
    $flutterExitCode = $LASTEXITCODE
} finally {
    Pop-Location
    foreach ($key in $savedEnvironment.Keys) {
        [Environment]::SetEnvironmentVariable($key, $savedEnvironment[$key], 'Process')
    }
}
exit $flutterExitCode

[CmdletBinding()]
param(
    [string]$TemplatesArchive = (Join-Path $env:USERPROFILE 'Downloads/Godot_v4.3-stable_export_templates.tpz'),
    [string]$OpenXRArchive = (Join-Path $env:USERPROFILE 'Downloads/godotopenxrvendorsaddon.zip'),
    [string]$JavaSdk = $env:JAVA_HOME,
    [string]$AndroidSdk = (Join-Path $env:LOCALAPPDATA 'Android/Sdk'),
    [switch]$DownloadDependencies,
    [switch]$Install,
    [switch]$Auditorium
)

$ErrorActionPreference = 'Stop'
$buildRoot = $PSScriptRoot
$root = if ($Auditorium) { (Resolve-Path -LiteralPath (Join-Path $buildRoot '../auditorium-game')).ProviderPath } else { $buildRoot }
$workspace = Join-Path $root 'tmp/quest3s-build'
$sharedCache = Join-Path $buildRoot 'tmp/quest3s-build'
$editorData = Join-Path $sharedCache 'editor'
$godotData = Join-Path $editorData 'Godot'
$templatesDir = Join-Path $godotData 'export_templates/4.3.stable'
$androidSource = Join-Path $templatesDir 'android_source.zip'
$androidProject = Join-Path $root 'android'
$gradleProject = Join-Path $androidProject 'build'
$vendor = Join-Path $root 'addons/godotopenxrvendors'
$godot = Join-Path $root 'runtime/Godot.exe'
$adb = Join-Path $AndroidSdk 'platform-tools/adb.exe'
$installedTemplate = Join-Path $env:APPDATA 'Godot/export_templates/4.3.stable/android_source.zip'
$appName = if ($Auditorium) { 'ENSA Auditorium' } else { 'ENSA Games' }
$packageName = if ($Auditorium) { 'com.ensaf.auditorium' } else { 'com.ensaf.ensagames' }
$apkName = $appName.Replace(' ', '-') + '-Quest3S.apk'
$dependencyCache = Join-Path $sharedCache 'dependencies'

function Test-Java17([string]$Path) {
    return ($Path -and
        (Test-Path -LiteralPath (Join-Path $Path 'bin/javac.exe')) -and
        (Select-String -LiteralPath (Join-Path $Path 'release') -Pattern '^JAVA_VERSION="17[."]' -Quiet -ErrorAction SilentlyContinue))
}

function Get-QuestDependency([string]$Name, [string]$Url) {
    $PSNativeCommandUseErrorActionPreference = $false
    $archive = Join-Path $dependencyCache $Name
    if (Test-Path -LiteralPath $archive) { return $archive }
    New-Item -ItemType Directory -Force -Path $dependencyCache | Out-Null
    $partial = "$archive.partial"
    $downloadLock = [IO.File]::Open("$archive.lock", [IO.FileMode]::OpenOrCreate, [IO.FileAccess]::ReadWrite, [IO.FileShare]::None)
    try {
        if (Test-Path -LiteralPath $archive) { return $archive }
        for ($attempt = 1; $attempt -le 3; $attempt++) {
            $existing = Get-Item -LiteralPath $partial -ErrorAction SilentlyContinue
            if ($existing -and $existing.Length -gt 0) {
                Write-Host ("Resuming {0} at {1:N1} MB" -f $Name, ($existing.Length / 1000000))
            } else {
                Write-Host "Downloading $Name"
            }
            & curl.exe --fail --location --connect-timeout 20 --speed-limit 1024 --speed-time 90 --continue-at - --progress-bar --output $partial $Url
            $downloadCode = $LASTEXITCODE
            if ($downloadCode -eq 0) {
                Move-Item -LiteralPath $partial -Destination $archive
                return $archive
            }
            if ($downloadCode -in 33,36 -and $existing -and $existing.Length -gt 0) {
                Write-Host 'The download server refused to resume. Restarting this file.'
                Remove-Item -LiteralPath $partial -Force
            }
            if ($attempt -lt 3) { Start-Sleep -Seconds 2 }
        }
        throw "Download failed for $Name (curl exit $downloadCode). Run the build again to resume, or open $Url and save the complete file to $dependencyCache."
    } finally {
        $downloadLock.Dispose()
    }
}

if (-not (Test-Java17 $JavaSdk) -and -not $PSBoundParameters.ContainsKey('JavaSdk')) {
    $JavaSdk = Get-ChildItem 'C:/Program Files/Microsoft','C:/Program Files/Eclipse Adoptium','C:/Program Files/Java' -Directory -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -match 'jdk-17(\.|$)' -and (Test-Java17 $_.FullName) } | Select-Object -First 1 -ExpandProperty FullName
}

$portableJava = Join-Path $dependencyCache 'jdk17'
if (-not (Test-Java17 $JavaSdk) -and (Test-Path -LiteralPath $portableJava)) {
    $JavaSdk = Get-ChildItem -LiteralPath $portableJava -Directory | Where-Object { Test-Java17 $_.FullName } |
        Select-Object -First 1 -ExpandProperty FullName
}

if (-not (Test-Path -LiteralPath $OpenXRArchive)) {
    $cachedVendor = Join-Path $dependencyCache 'godotopenxrvendorsaddon.zip'
    if (Test-Path -LiteralPath $cachedVendor) { $OpenXRArchive = $cachedVendor }
}

if ($DownloadDependencies -and (Test-Path -LiteralPath $adb) -and (Test-Path -LiteralPath $godot)) {
    if (-not (Test-Java17 $JavaSdk)) {
        $javaArchive = Get-QuestDependency 'microsoft-jdk-17-windows-x64.zip' 'https://aka.ms/download-jdk/microsoft-jdk-17-windows-x64.zip'
        Expand-Archive -LiteralPath $javaArchive -DestinationPath $portableJava -Force
        $JavaSdk = Get-ChildItem -LiteralPath $portableJava -Directory | Where-Object { Test-Java17 $_.FullName } |
            Select-Object -First 1 -ExpandProperty FullName
    }
    if (-not (Test-Path -LiteralPath $androidSource) -and -not (Test-Path -LiteralPath $installedTemplate) -and -not (Test-Path -LiteralPath $TemplatesArchive)) {
        $TemplatesArchive = Get-QuestDependency 'Godot_v4.3-stable_export_templates.tpz' 'https://github.com/godotengine/godot-builds/releases/download/4.3-stable/Godot_v4.3-stable_export_templates.tpz'
    }
    if (-not (Test-Path -LiteralPath (Join-Path $vendor 'plugin.gdextension')) -and -not (Test-Path -LiteralPath $OpenXRArchive)) {
        $OpenXRArchive = Get-QuestDependency 'godotopenxrvendorsaddon.zip' 'https://github.com/GodotVR/godot_openxr_vendors/releases/download/3.1.2-stable/godotopenxrvendorsaddon.zip'
    }
}

$missing = @()
if (-not (Test-Java17 $JavaSdk)) {
    $missing += 'OpenJDK 17. Pass -JavaSdk with the path to the JDK folder.'
}
if (-not (Test-Path -LiteralPath $adb)) {
    $missing += 'Android SDK platform-tools. Pass -AndroidSdk with the path to the Android SDK folder.'
}
if (-not (Test-Path -LiteralPath $godot)) {
    $missing += 'The project runtime at runtime/Godot.exe.'
}
if (-not (Test-Path -LiteralPath $androidSource) -and
    -not (Test-Path -LiteralPath $installedTemplate) -and
    -not (Test-Path -LiteralPath $TemplatesArchive)) {
    $missing += 'Godot_v4.3-stable_export_templates.tpz. Place it in Downloads or pass -TemplatesArchive.'
}
if (-not (Test-Path -LiteralPath (Join-Path $vendor 'plugin.gdextension')) -and
    -not (Test-Path -LiteralPath $OpenXRArchive)) {
    $missing += 'OpenXR Vendors 3.1.2-stable godotopenxrvendorsaddon.zip. Place it in Downloads or pass -OpenXRArchive.'
}
if ($missing.Count) {
    throw ("Quest 3S build prerequisites:" + [Environment]::NewLine + ($missing -join [Environment]::NewLine))
}

$JavaSdk = (Resolve-Path -LiteralPath $JavaSdk).ProviderPath
$AndroidSdk = (Resolve-Path -LiteralPath $AndroidSdk).ProviderPath
Add-Type -AssemblyName System.IO.Compression.FileSystem
New-Item -ItemType Directory -Force -Path $templatesDir | Out-Null
New-Item -ItemType Directory -Force -Path $workspace | Out-Null
if (-not (Test-Path -LiteralPath $androidSource)) {
    if (Test-Path -LiteralPath $installedTemplate) {
        Copy-Item -LiteralPath $installedTemplate -Destination $androidSource
    } else {
        $templates = [IO.Compression.ZipFile]::OpenRead($TemplatesArchive)
        try {
            $entry = $templates.GetEntry('templates/android_source.zip')
            if (-not $entry) { throw 'The archive does not contain the Godot Android source template.' }
            [IO.Compression.ZipFileExtensions]::ExtractToFile($entry, $androidSource, $true)
        } finally {
            $templates.Dispose()
        }
    }
}

$marker = Join-Path $androidProject '.build_version'
if (Test-Path -LiteralPath $gradleProject) {
    if (-not (Test-Path -LiteralPath $marker) -or (Get-Content -LiteralPath $marker -Raw).Trim() -ne '4.3.stable') {
        throw 'The existing Android project uses another template. Back it up before installing the Godot 4.3 template.'
    }
} else {
    New-Item -ItemType Directory -Force -Path $androidProject | Out-Null
    $stagedAndroid = Join-Path $workspace "android-$PID"
    [IO.Compression.ZipFile]::ExtractToDirectory($androidSource, $stagedAndroid)
    [IO.Directory]::Move($stagedAndroid, $gradleProject)
    Set-Content -LiteralPath $marker -Value '4.3.stable' -Encoding Ascii
}
$gradleFile = Join-Path $gradleProject 'build.gradle'
$gradleWrapper = Join-Path $gradleProject 'gradlew.bat'
if (-not (Test-Path -LiteralPath $gradleFile) -or -not (Test-Path -LiteralPath $gradleWrapper)) {
    throw 'The installed Android template is incomplete. Restore the Godot 4.3 Android build template.'
}
New-Item -ItemType File -Force -Path (Join-Path $gradleProject '.gdignore') | Out-Null
if ($Auditorium) {
    $cinemaJava = Join-Path $gradleProject 'src/com/ensaf/auditorium'
    New-Item -ItemType Directory -Force -Path $cinemaJava | Out-Null
    Copy-Item -LiteralPath (Join-Path $root 'tools/quest/QuestCinemaPlugin.java') -Destination $cinemaJava -Force
}
Copy-Item -LiteralPath (Join-Path $buildRoot 'tools/quest/quest3s-manifest.gradle') -Destination $gradleProject
$applyManifest = "apply from: 'quest3s-manifest.gradle'"
if (-not (Select-String -LiteralPath $gradleFile -Pattern $applyManifest -SimpleMatch -Quiet)) {
    Add-Content -LiteralPath $gradleFile -Value ([Environment]::NewLine + $applyManifest)
}

if (-not (Test-Path -LiteralPath (Join-Path $vendor 'plugin.gdextension'))) {
    $prefix = 'asset/addons/godotopenxrvendors/'
    $stagedVendor = Join-Path $workspace "vendor-$PID"
    New-Item -ItemType Directory -Force -Path $stagedVendor,(Split-Path -Parent $vendor) | Out-Null
    $addonZip = [IO.Compression.ZipFile]::OpenRead($OpenXRArchive)
    try {
        foreach ($entry in $addonZip.Entries) {
            if (-not $entry.Name -or -not $entry.FullName.StartsWith($prefix, [StringComparison]::Ordinal)) { continue }
            $destination = [IO.Path]::GetFullPath((Join-Path $stagedVendor $entry.FullName.Substring($prefix.Length)))
            if (-not $destination.StartsWith($stagedVendor + [IO.Path]::DirectorySeparatorChar, [StringComparison]::OrdinalIgnoreCase)) {
                throw 'Invalid archive entry in the OpenXR Vendors ZIP.'
            }
            New-Item -ItemType Directory -Force -Path (Split-Path -Parent $destination) | Out-Null
            [IO.Compression.ZipFileExtensions]::ExtractToFile($entry, $destination, $true)
        }
    } finally {
        $addonZip.Dispose()
    }
    if (-not (Test-Path -LiteralPath (Join-Path $stagedVendor 'plugin.gdextension'))) {
        throw 'The archive does not contain the OpenXR Vendors add-on.'
    }
    if (Test-Path -LiteralPath $vendor) {
        throw 'An incomplete OpenXR Vendors directory already exists. Keep a backup before reinstalling the add-on.'
    }
    [IO.Directory]::Move($stagedVendor, $vendor)
}

$debugKey = Join-Path $env:USERPROFILE '.android/debug.keystore'
if (-not (Test-Path -LiteralPath $debugKey)) {
    $debugKey = Join-Path $workspace 'debug.keystore'
    if (-not (Test-Path -LiteralPath $debugKey)) {
        & (Join-Path $JavaSdk 'bin/keytool.exe') -genkeypair -keystore $debugKey -storepass android -keypass android -alias androiddebugkey -keyalg RSA -keysize 2048 -validity 10000 -dname 'CN=Android Debug,O=Android,C=US'
        if ($LASTEXITCODE) { throw "Debug keystore generation failed (exit $LASTEXITCODE)." }
    }
}

$editorSettings = @(
    '[gd_resource type="EditorSettings" format=3]'
    '[resource]'
    'export/android/java_sdk_path = "' + $JavaSdk.Replace('\', '/') + '"'
    'export/android/android_sdk_path = "' + $AndroidSdk.Replace('\', '/') + '"'
    'export/android/debug_keystore = "' + $debugKey.Replace('\', '/') + '"'
    'export/android/debug_keystore_user = "androiddebugkey"'
    'export/android/debug_keystore_pass = "android"'
)
[IO.File]::WriteAllLines((Join-Path $godotData 'editor_settings-4.3.tres'), $editorSettings)
$output = Join-Path $root 'output'
New-Item -ItemType Directory -Force -Path $output | Out-Null
New-Item -ItemType File -Force -Path (Join-Path $output '.gdignore') | Out-Null
$candidate = Join-Path $workspace "quest3s-$PID.apk"
$oldEditorData = $env:APPDATA
try {
    $env:APPDATA = $editorData
    $exportLog = Join-Path $workspace "godot-export-$PID.log"
    $exportArguments = '--headless --path "{0}" --log-file "{1}" --export-debug "Meta Quest 3S" "{2}"' -f $root, $exportLog, $candidate
    Write-Host "Exporting $appName for Quest 3S with Godot..."
    $exportProcess = Start-Process -FilePath $godot -ArgumentList $exportArguments -NoNewWindow -PassThru
    $exportProcess.WaitForExit()
    if ($exportProcess.ExitCode -ne 0) {
        throw "Godot Quest 3S export failed (exit $($exportProcess.ExitCode)). Log file $exportLog"
    }
    if (-not (Test-Path -LiteralPath $candidate -PathType Leaf)) {
        throw "Godot finished without producing a Quest 3S APK. Log file $exportLog"
    }
} finally {
    $env:APPDATA = $oldEditorData
}

$aapt = Get-ChildItem (Join-Path $AndroidSdk 'build-tools') -Recurse -Filter 'aapt.exe' -File |
    Sort-Object FullName -Descending | Select-Object -First 1 -ExpandProperty FullName
if (-not $aapt) { throw 'Android SDK Build-Tools are required to verify the APK manifest.' }
$badging = (& $aapt dump badging $candidate) -join [Environment]::NewLine
if ($LASTEXITCODE -or $badging -notmatch ('(?m)^package: name=''{0}''' -f [regex]::Escape($packageName)) -or
    $badging -notmatch ('(?m)^application-label:''{0}''\s*$' -f [regex]::Escape($appName))) {
    throw "The exported APK identity does not match $appName ($packageName)."
}
$manifest = (& $aapt dump xmltree $candidate AndroidManifest.xml) -join [Environment]::NewLine
if ($LASTEXITCODE -or $manifest -notmatch '(?m)android:name[^=]*="com\.oculus\.supportedDevices".*\r?\n\s+A: android:value[^=]*="[^"]*\bquest3s\b' -or
    $manifest -notmatch 'org\.khronos\.openxr\.intent\.category\.IMMERSIVE_HMD') {
    throw 'The APK does not declare Quest 3S and immersive OpenXR in its final manifest.'
}
if ($Auditorium -and ($manifest -notmatch 'org\.godotengine\.plugin\.v2\.QuestCinema' -or
    $manifest -notmatch 'android\.permission\.INTERNET')) {
    throw 'The auditorium APK is missing the Quest cinema plugin or its Internet permission.'
}
$apk = [IO.Compression.ZipFile]::OpenRead($candidate)
try {
    $projectSettings = $apk.GetEntry('assets/project.binary')
    if (-not $projectSettings -or $projectSettings.Length -eq 0) {
        throw 'The APK is missing its Godot project settings.'
    }
    if (-not $apk.GetEntry('lib/arm64-v8a/libopenxr_loader.so') -or -not $apk.GetEntry('lib/arm64-v8a/libgodot_android.so') -or
        ($apk.Entries | Where-Object FullName -Match '^lib/(?!arm64-v8a/)[^/]+/[^/]+\.so$')) {
        throw 'The APK must contain the ARM64 Godot engine and Meta OpenXR loader.'
    }
} finally {
    $apk.Dispose()
}
$final = Join-Path $output $apkName
Move-Item -LiteralPath $candidate -Destination $final -Force
$apkSizeMB = (Get-Item -LiteralPath $final).Length / 1000000
Write-Output ("Quest 3S APK verified: {0} ({1:N1} MB)" -f $final, $apkSizeMB)

if ($Install) {
    $devices = @(& $adb devices | Where-Object { $_ -match '\s+device$' })
    if ($LASTEXITCODE -or $devices.Count -ne 1) { throw 'Connect one Quest 3S and accept the USB debugging prompt.' }
    $serial = ($devices[0] -split '\s+')[0]
    $model = ([string](& $adb -s $serial shell getprop ro.product.model)).Trim()
    if ($LASTEXITCODE -or $model -notmatch 'Quest\s*3S') { throw "The connected device reports '$model'. Connect your Quest 3S to install." }
    & $adb -s $serial install -r $final
    if ($LASTEXITCODE) { throw "Installation failed (exit $LASTEXITCODE)." }
    $installed = & $adb -s $serial shell pm path $packageName
    if ($LASTEXITCODE -or $installed -notmatch '^package:') { throw 'The installation could not be verified on the headset.' }
    Write-Output "$appName installed on $model."
}

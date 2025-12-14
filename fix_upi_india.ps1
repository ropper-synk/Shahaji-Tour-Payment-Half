# Script to fix upi_india package build issues
# Run this after 'flutter pub get' if the package gets updated

$packagePath = "$env:LOCALAPPDATA\Pub\Cache\hosted\pub.dev\upi_india-3.0.1\android\build.gradle"

if (Test-Path $packagePath) {
    $content = @"
group 'com.az.upi_india'
version '1.0'

buildscript {
    repositories {
        google()
        mavenCentral()
    }

    dependencies {
        classpath 'com.android.tools.build:gradle:7.3.0'
    }
}

rootProject.allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

apply plugin: 'com.android.library'

android {
    namespace 'com.az.upi_india'
    compileSdkVersion 33

    defaultConfig {
        minSdkVersion 16
    }
    lintOptions {
        disable 'InvalidPackage'
    }
}
"@
    Set-Content -Path $packagePath -Value $content
    Write-Host "Fixed upi_india package build.gradle"
} else {
    Write-Host "Package not found at: $packagePath"
}

# Fix Java plugin file - remove deprecated Registrar import
$javaPluginPath = "$env:LOCALAPPDATA\Pub\Cache\hosted\pub.dev\upi_india-3.0.1\android\src\main\java\com\az\upi_india\UpiIndiaPlugin.java"
if (Test-Path $javaPluginPath) {
    $javaContent = Get-Content $javaPluginPath -Raw
    # Remove the deprecated Registrar import line
    $javaContent = $javaContent -replace 'import io\.flutter\.plugin\.common\.PluginRegistry\.Registrar;\s*\r?\n', ''
    Set-Content -Path $javaPluginPath -Value $javaContent -NoNewline
    Write-Host "Fixed upi_india Java plugin file"
} else {
    Write-Host "Java plugin file not found at: $javaPluginPath"
}


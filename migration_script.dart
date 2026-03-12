// ignore_for_file: unnecessary_raw_strings

import 'dart:io';
import 'dart:convert';

void main(List<String> arguments) async {
  print('🚀 Starting Flutter Version Migration Script');
  
  // Step 1: Get available Flutter versions
  print('\n📋 Fetching available Flutter versions...');
  final versions = await _getFlutterVersions();
  
  if (versions.isEmpty) {
    print('❌ No Flutter versions found. Make sure FVM is installed and has versions cached.');
    exit(1);
  }
  
  // Step 2: Prompt user to select a version
  final selectedVersion = _promptForVersion(versions);
  if (selectedVersion == null) {
    print('❌ No version selected. Exiting.');
    exit(1);
  }
  
  print('\n✅ Selected Flutter version: $selectedVersion');
  
  // Step 3: Get package ID from pubspec.yaml
  print('\n📦 Reading package ID from pubspec.yaml...');
  final packageId = await _getPackageIdFromPubspec();
  if (packageId == null) {
    print('❌ Could not find package ID in pubspec.yaml');
    exit(1);
  }
  print('✅ Found package ID: $packageId');
  
  // Step 4: Ask about OneSignal
  print('\n🔔 OneSignal Detection:');
  final usesOneSignal = _promptForOneSignal();
  
  // Step 5: Use selected Flutter version with FVM
  print('\n🔧 Setting Flutter version with FVM...');
  await _runCommand('fvm', ['use', selectedVersion]);
  
  // Step 6: Delete pubspec.lock and run Flutter commands
  print('\n🗑️  Deleting pubspec.lock...');
  final pubspecLock = File('pubspec.lock');
  if (await pubspecLock.exists()) {
    await pubspecLock.delete();
  }
  
  print('\n🧹 Running fvm flutter clean...');
  await _runCommand('fvm', ['flutter', 'clean']);
  
  print('\n📦 Running fvm flutter pub get...');
  await _runCommand('fvm', ['flutter', 'pub', 'get']);
  
  print('\n⬆️  Running fvm flutter pub upgrade...');
  await _runCommand('fvm', ['flutter', 'pub', 'upgrade']);
  
  print('\n🆙 Running fvm flutter pub upgrade --major-versions...');
  await _runCommand('fvm', ['flutter', 'pub', 'upgrade', '--major-versions']);
  
  // Step 7: Fix .withOpacity deprecations
  print('\n🔍 Fixing .withOpacity deprecations...');
  await _fixWithOpacity();
  
  // Step 8: Update all Android Gradle files
  print('\n🤖 Updating Android Gradle configuration...');
  await _updateAllGradleFiles(packageId, usesOneSignal);
  
  // Step 9: Check for connectivity package
  print('\n📡 Checking for connectivity package...');
  await _checkConnectivityPackage();
  
  print('\n✨ Migration script completed!');
  print('\n📝 Next steps:');
  print('1. Fix any remaining compilation errors');
  print('2. Test the app thoroughly');
  print('3. Update signing configs in build.gradle files before building release');
  print('4. Check gradle-wrapper.properties and update distributionUrl if needed');
}

Future<List<String>> _getFlutterVersions() async {
  try {
    final result = await Process.run('fvm', ['list']);
    if (result.exitCode != 0) {
      print('❌ Error running fvm list: ${result.stderr}');
      return [];
    }
    
    final lines = LineSplitter.split(result.stdout);
    final versions = <String>[];
    
    for (var line in lines) {
      // Match lines that contain version numbers (e.g., "3.16.0" or "v3.16.0")
      final match = RegExp(r'[> ]*([\d.]+)(?:\s|$)').firstMatch(line);
      if (match != null) {
        versions.add(match.group(1)!);
      }
    }
    
    return versions.toSet().toList(); // Remove duplicates
  } catch (e) {
    print('❌ Error: $e');
    return [];
  }
}

String? _promptForVersion(List<String> versions) {
  print('\nAvailable Flutter versions:');
  for (var i = 0; i < versions.length; i++) {
    print('${i + 1}. ${versions[i]}');
  }
  
  stdout.write('\nSelect version number (or "q" to quit): ');
  final input = stdin.readLineSync();
  
  if (input?.toLowerCase() == 'q') {
    return null;
  }
  
  final index = int.tryParse(input ?? '');
  if (index == null || index < 1 || index > versions.length) {
    print('❌ Invalid selection. Please try again.');
    return _promptForVersion(versions);
  }
  
  return versions[index - 1];
}

bool _promptForOneSignal() {
  print('Does your project use OneSignal? (y/n): ');
  final input = stdin.readLineSync()?.toLowerCase();
  
  if (input == 'y' || input == 'yes') {
    print('✅ OneSignal will be configured');
    return true;
  } else if (input == 'n' || input == 'no') {
    print('❌ OneSignal will be removed from configuration');
    return false;
  } else {
    print('⚠️  Invalid input. Please enter y or n');
    return _promptForOneSignal();
  }
}

Future<String?> _getPackageIdFromPubspec() async {
  final pubspecFile = File('pubspec.yaml');
  if (!await pubspecFile.exists()) {
    print('❌ pubspec.yaml not found in current directory');
    return null;
  }
  
  final content = await pubspecFile.readAsString();
  final lines = LineSplitter.split(content);
  
  for (var line in lines) {
    if (line.trim().startsWith('name:')) {
      final parts = line.split(':');
      if (parts.length >= 2) {
        return parts[1].trim();
      }
    }
  }
  
  return null;
}

Future<void> _runCommand(String command, List<String> arguments) async {
  print('⚙️  Running: $command ${arguments.join(' ')}');
  
  try {
    final result = await Process.run(command, arguments);
    if (result.exitCode != 0) {
      print('⚠️  Command failed with exit code ${result.exitCode}');
      if (result.stderr != null && result.stderr.toString().isNotEmpty) {
        print('Error: ${result.stderr}');
      }
    } else {
      print('✅ Command completed successfully');
    }
  } catch (e) {
    print('❌ Failed to run command: $e');
  }
}

Future<void> _fixWithOpacity() async {
  final dartFiles = Directory('lib').listSync(recursive: true);
  int fixedCount = 0;
  
  for (var file in dartFiles) {
    if (file is File && file.path.endsWith('.dart')) {
      final content = await file.readAsString();
      final modified = content.replaceAllMapped(
        RegExp(r'\.withOpacity\(([^)]+)\)'),
        (match) => '.withValues(alpha: ${match.group(1)})',
      );
      
      if (modified != content) {
        await file.writeAsString(modified);
        fixedCount++;
        print('  🔧 Fixed: ${file.path}');
      }
    }
  }
  
  print('✅ Fixed .withOpacity in $fixedCount files');
}

Future<void> _updateAllGradleFiles(String packageId, bool usesOneSignal) async {
  // Update android/app/build.gradle
  await _updateAppBuildGradle(packageId, usesOneSignal);
  
  // Create/Update android/app/build.gradle.kts
  await _updateAppBuildGradleKts(packageId, usesOneSignal);
  
  // Update android/build.gradle
  await _updateBuildGradle(usesOneSignal);
  
  // Create/Update android/build.gradle.kts
  await _updateBuildGradleKts();
  
  // Update android/settings.gradle
  await _updateSettingsGradle();
  
  // Create/Update android/settings.gradle.kts
  await _updateSettingsGradleKts();
}

Future<void> _updateAppBuildGradle(String packageId, bool usesOneSignal) async {
  final file = File('android/app/build.gradle');
  
  String onesignalPlugin = '';
  String onesignalApply = '';
  String onesignalDependency = '';
  
  if (usesOneSignal) {
    onesignalPlugin = '    id "com.onesignal.androidsdk.onesignal-gradle-plugin" version "0.14.0"\n';
    onesignalApply = 'apply plugin: \'com.onesignal.androidsdk.onesignal-gradle-plugin\'\n\n';
    onesignalDependency = "    implementation 'com.onesignal:OneSignal:[4.8.0, 4.99.99]'\n";
  }
  
  final content = '''plugins {
    id "com.android.application"
    id "kotlin-android"
    id "dev.flutter.flutter-gradle-plugin"
${onesignalPlugin}}
def localProperties = new Properties()
def localPropertiesFile = rootProject.file('local.properties')
if (localPropertiesFile.exists()) {
    localPropertiesFile.withReader('UTF-8') { reader ->
        localProperties.load(reader)
    }
}

def flutterVersionCode = localProperties.getProperty('flutter.versionCode')
if (flutterVersionCode == null) {
    flutterVersionCode = '1'
}

def flutterVersionName = localProperties.getProperty('flutter.versionName')
if (flutterVersionName == null) {
    flutterVersionName = '1.0'
}

${onesignalApply}android {
    namespace "$packageId"
    compileSdk 36
    ndkVersion flutter.ndkVersion

    compileOptions {
        coreLibraryDesugaringEnabled true
        sourceCompatibility JavaVersion.VERSION_17
        targetCompatibility JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = '17'
    }

    sourceSets {
        main.java.srcDirs += 'src/main/kotlin'
    }

    defaultConfig {
        applicationId "$packageId"
        minSdkVersion flutter.minSdkVersion
        targetSdkVersion 36
        versionCode flutterVersionCode.toInteger()
        versionName flutterVersionName
        multiDexEnabled true
    }

    buildTypes {
        release {
            signingConfig signingConfigs.debug
        }
    }

    buildFeatures {
        viewBinding true
    }

    packaging {
        jniLibs {
            useLegacyPackaging = false
            pickFirsts += setOf("lib/**/libc++_shared.so")
        }
    }
}

flutter {
    source '../..'
}

dependencies {
${onesignalDependency}    implementation 'androidx.multidex:multidex:2.0.1'
    coreLibraryDesugaring 'com.android.tools:desugar_jdk_libs:2.1.4'
}
''';
  
  await file.writeAsString(content);
  print('✅ Updated android/app/build.gradle');
}

Future<void> _updateAppBuildGradleKts(String packageId, bool usesOneSignal) async {
  final file = File('android/app/build.gradle.kts');
  
  final content = '''plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "$packageId"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "$packageId"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    buildTypes {
        release {
            // TODO: Add your own signing config for the release build.
            // Signing with the debug keys for now, so `flutter run --release` works.
            signingConfig = signingConfigs.getByName("debug")
        }
    }
}

flutter {
    source = "../.."
}
''';
  
  await file.writeAsString(content);
  print('✅ Created/Updated android/app/build.gradle.kts');
}

Future<void> _updateBuildGradle(bool usesOneSignal) async {
  final file = File('android/build.gradle');
  
  String onesignalClasspath = usesOneSignal 
      ? "        classpath 'gradle.plugin.com.onesignal:onesignal-gradle-plugin:[0.12.10, 0.99.99]'\n"
      : '';
  
  final content = '''buildscript {
    ext.kotlin_version = '2.3.10'
    repositories {
        google()
        mavenCentral()
        maven { url 'https://plugins.gradle.org/m2/' }
    }

    dependencies {
        classpath 'com.android.tools.build:gradle:8.9.1'
        classpath 'com.google.gms:google-services:4.3.10'
        classpath "org.jetbrains.kotlin:kotlin-gradle-plugin:\\\$kotlin_version"
${onesignalClasspath}    }
}

allprojects {
    repositories {
        google()
        mavenCentral()
    }

    tasks.withType(JavaCompile) {
        options.compilerArgs << '-Xlint:-options'
    }
}

rootProject.buildDir = '../build'
subprojects {
    project.buildDir = "\${rootProject.buildDir}/\${project.name}"
}
subprojects {
    afterEvaluate { project ->
        if (project.hasProperty('android')) {
            if (project.android.namespace == null) {
                project.android.namespace = project.group
            }
        }
    }
}
subprojects{
     project.evaluationDependsOn(':app')
}

tasks.register("clean", Delete) {
    delete rootProject.buildDir
}
''';
  
  await file.writeAsString(content);
  print('✅ Updated android/build.gradle');
}

Future<void> _updateBuildGradleKts() async {
  final file = File('android/build.gradle.kts');
  
  final content = '''allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

val newBuildDir: Directory =
    rootProject.layout.buildDirectory
        .dir("../../build")
        .get()
rootProject.layout.buildDirectory.value(newBuildDir)

subprojects {
    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)
}
subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
''';
  
  await file.writeAsString(content);
  print('✅ Created/Updated android/build.gradle.kts');
}

Future<void> _updateSettingsGradle() async {
  final file = File('android/settings.gradle');
  
  final content = '''pluginManagement {
    def flutterSdkPath = {
        def properties = new Properties()
        file("local.properties").withInputStream { properties.load(it) }
        def flutterSdkPath = properties.getProperty("flutter.sdk")
        assert flutterSdkPath != null, "flutter.sdk not set in local.properties"
        return flutterSdkPath
    }
    settings.ext.flutterSdkPath = flutterSdkPath()

    includeBuild("\${settings.ext.flutterSdkPath}/packages/flutter_tools/gradle")

    repositories {
        google()
        mavenCentral()
        gradlePluginPortal()
    }

    plugins {
        id "dev.flutter.flutter-gradle-plugin" version "1.0.0" apply false
    }
}

plugins {
    id "dev.flutter.flutter-plugin-loader" version "1.0.0"
    id "com.android.application" version "8.9.1" apply false
    id "org.jetbrains.kotlin.android" version "2.3.10" apply false
}

include ":app"
''';
  
  await file.writeAsString(content);
  print('✅ Updated android/settings.gradle');
}

Future<void> _updateSettingsGradleKts() async {
  final file = File('android/settings.gradle.kts');
  
  final content = '''pluginManagement {
    val flutterSdkPath =
        run {
            val properties = java.util.Properties()
            file("local.properties").inputStream().use { properties.load(it) }
            val flutterSdkPath = properties.getProperty("flutter.sdk")
            require(flutterSdkPath != null) { "flutter.sdk not set in local.properties" }
            flutterSdkPath
        }

    includeBuild("\\\$flutterSdkPath/packages/flutter_tools/gradle")

    repositories {
        google()
        mavenCentral()
        gradlePluginPortal()
    }
}

plugins {
    id("dev.flutter.flutter-plugin-loader") version "1.0.0"
    id("com.android.application") version "8.11.1" apply false
    id("org.jetbrains.kotlin.android") version "2.2.20" apply false
}

include(":app")
''';
  
  await file.writeAsString(content);
  print('✅ Created/Updated android/settings.gradle.kts');
}

Future<void> _checkConnectivityPackage() async {
  final pubspecFile = File('pubspec.yaml');
  if (!await pubspecFile.exists()) return;
  
  final content = await pubspecFile.readAsString();
  if (content.contains('connectivity:') && !content.contains('connectivity_plus:')) {
    print('⚠️  Found "connectivity" package in pubspec.yaml');
    print('   IMPORTANT: Replace "connectivity" with "connectivity_plus"');
    print('   Run: fvm flutter pub add connectivity_plus');
    print('   Then remove the connectivity dependency');
  } else {
    print('✅ No "connectivity" package found (good!)');
  }
}

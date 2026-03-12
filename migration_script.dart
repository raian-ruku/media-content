import 'dart:io';
import 'dart:convert';

void main(List<String> arguments) async {
  print('🚀 Starting Flutter Version Migration Script');

  // Step 1: Get available Flutter versions
  print('\n📋 Fetching available Flutter versions...');
  final versions = await _getFlutterVersions();

  if (versions.isEmpty) {
    print(
      '❌ No Flutter versions found. Make sure FVM is installed and has versions cached.',
    );
    exit(1);
  }

  // Step 2: Prompt user to select a version
  final selectedVersion = _promptForVersion(versions);
  if (selectedVersion == null) {
    print('❌ No version selected. Exiting.');
    exit(1);
  }

  print('\n✅ Selected Flutter version: $selectedVersion');

  // Step 3: Get package ID from android/app/build.gradle
  print('\n📦 Reading package ID from android/app/build.gradle...');
  final packageId = await _getPackageIdFromAppBuildGradle();
  if (packageId == null) {
    print('❌ Could not find package ID in android/app/build.gradle');
    exit(1);
  }
  print('✅ Found package ID: $packageId');

  // Step 4: Ask about OneSignal
  print('\n🔔 OneSignal Detection:');
  final usesOneSignal = _promptForOneSignal();

  // Step 5: Update pubspec.yaml SDK constraint FIRST (before fvm use)
  print('\n🔄 Updating pubspec.yaml SDK constraint...');
  await _updatePubspecSdk();

  // Step 6: Use selected Flutter version with FVM (with auto-confirm)
  print('\n🔧 Setting Flutter version with FVM...');
  final fvmResult = await _runFvmUse(selectedVersion);
  if (!fvmResult) {
    print('❌ Failed to set Flutter version. Exiting.');
    exit(1);
  }

  // Step 7: Delete pubspec.lock and run Flutter commands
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

  // Step 8: Fix .withOpacity deprecations
  print('\n🔍 Fixing .withOpacity deprecations...');
  await _fixWithOpacity();

  // Step 9: Migrate connectivity to connectivity_plus
  print('\n📡 Migrating connectivity to connectivity_plus...');
  await _migrateConnectivityPackage();

  // Step 10: Update all Android Gradle files
  print('\n🤖 Updating Android Gradle configuration...');
  await _updateAllGradleFiles(packageId, usesOneSignal);

  // Step 11: Update gradle-wrapper.properties
  print('\n📦 Updating gradle-wrapper.properties distributionUrl...');
  await _updateGradleWrapper();

  // Step 12: Fix escape characters in all gradle files
  print('\n🔧 Fixing escape characters in gradle files...');
  await _fixGradleEscapeCharacters();

  print('\n✨ Migration script completed!');
  print('\n📝 Next steps:');
  print('1. Fix any remaining compilation errors');
  print('2. Test the app thoroughly');
  print(
    '3. Update signing configs in build.gradle files before building release',
  );
  print('4. Run "fvm flutter pub get" again if needed');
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

    // Remove duplicates
    return versions.toSet().toList();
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
  stdout.write('Does your project use OneSignal? (y/n): ');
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

Future<String?> _getPackageIdFromAppBuildGradle() async {
  final appBuildGradle = File('android/app/build.gradle');
  if (!await appBuildGradle.exists()) {
    print('❌ android/app/build.gradle not found');
    return null;
  }

  final content = await appBuildGradle.readAsString();

  // Look for applicationId or namespace
  final applicationIdMatch = RegExp(
    r'applicationId\s+"([^"]+)"',
  ).firstMatch(content);
  if (applicationIdMatch != null) {
    return applicationIdMatch.group(1);
  }

  // Also check for namespace (newer format)
  final namespaceMatch = RegExp(r'namespace\s+"([^"]+)"').firstMatch(content);
  if (namespaceMatch != null) {
    return namespaceMatch.group(1);
  }

  // Check for applicationId with single quotes
  final applicationIdSingleQuoteMatch = RegExp(
    r"applicationId\s+'([^']+)'",
  ).firstMatch(content);
  if (applicationIdSingleQuoteMatch != null) {
    return applicationIdSingleQuoteMatch.group(1);
  }

  return null;
}

Future<void> _updatePubspecSdk() async {
  final pubspecFile = File('pubspec.yaml');
  if (!await pubspecFile.exists()) {
    print('❌ pubspec.yaml not found');
    return;
  }

  final content = await pubspecFile.readAsString();
  final lines = LineSplitter.split(content).toList();
  bool updated = false;
  int environmentLineIndex = -1;
  int sdkLineIndex = -1;

  // First find the environment section
  for (int i = 0; i < lines.length; i++) {
    if (lines[i].trim() == 'environment:' ||
        lines[i].trim().startsWith('environment:')) {
      environmentLineIndex = i;
      // Look for sdk line in the next few lines
      for (int j = i + 1; j < lines.length && j <= i + 5; j++) {
        if (lines[j].trim().startsWith('sdk:')) {
          sdkLineIndex = j;
          break;
        }
      }
      break;
    }
  }

  if (sdkLineIndex != -1) {
    // Update the SDK constraint
    final sdkLine = lines[sdkLineIndex];
    final indent = sdkLine.substring(0, sdkLine.indexOf('sdk:'));

    // Replace with new SDK constraint
    lines[sdkLineIndex] = '${indent}sdk: ">=3.10.0 <4.0.0"';
    updated = true;
    print('✅ Found and updated SDK constraint');
  } else if (environmentLineIndex != -1) {
    // If no sdk line found but environment exists, add it
    final environmentLine = lines[environmentLineIndex];
    final indent = environmentLine.substring(
      0,
      environmentLine.indexOf('environment:'),
    );

    // Insert sdk line after environment
    lines.insert(environmentLineIndex + 1, '${indent}  sdk: ">=3.10.0 <4.0.0"');
    updated = true;
    print('✅ Added SDK constraint to environment section');
  } else {
    // If no environment section at all, add it at the end
    lines.add('');
    lines.add('environment:');
    lines.add('  sdk: ">=3.10.0 <4.0.0"');
    updated = true;
    print('✅ Added environment section with SDK constraint');
  }

  if (updated) {
    await pubspecFile.writeAsString(lines.join('\n'));
    print('✅ Updated SDK constraint to ">=3.10.0 <4.0.0" in pubspec.yaml');
  } else {
    print('⚠️  Could not update SDK constraint in pubspec.yaml');
    print('   Please manually update to: sdk: ">=3.10.0 <4.0.0"');
  }
}

Future<bool> _runFvmUse(String version) async {
  print('⚙️  Running: fvm use $version --force');

  try {
    // Use --force flag to skip confirmation prompts
    final result = await Process.run('fvm', ['use', version, '--force']);

    if (result.exitCode != 0) {
      print('⚠️  Command failed with exit code ${result.exitCode}');
      if (result.stderr != null && result.stderr.toString().isNotEmpty) {
        print('Error: ${result.stderr}');
      }
      return false;
    } else {
      if (result.stdout != null && result.stdout.toString().isNotEmpty) {
        print(result.stdout);
      }
      print('✅ FVM version set successfully');
      return true;
    }
  } catch (e) {
    print('❌ Failed to run command: $e');
    return false;
  }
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
      if (result.stdout != null && result.stdout.toString().isNotEmpty) {
        // Only print stdout if it's not too long
        final output = result.stdout.toString();
        if (output.length < 500) {
          print(output);
        }
      }
      print('✅ Command completed successfully');
    }
  } catch (e) {
    print('❌ Failed to run command: $e');
  }
}

Future<void> _fixWithOpacity() async {
  if (!await Directory('lib').exists()) {
    print('⚠️  lib directory not found, skipping .withOpacity fix');
    return;
  }

  final dartFiles = Directory('lib').listSync(recursive: true);
  int fixedCount = 0;

  for (var file in dartFiles) {
    if (file is File && file.path.endsWith('.dart')) {
      try {
        final content = await file.readAsString();
        final modified = content.replaceAllMapped(
          RegExp(r'\.withOpacity\(([^)]+)\)'),
          (match) {
            return '.withValues(alpha: ${match.group(1)})';
          },
        );

        if (modified != content) {
          await file.writeAsString(modified);
          fixedCount++;
          print('  🔧 Fixed: ${file.path}');
        }
      } catch (e) {
        print('  ⚠️  Error processing ${file.path}: $e');
      }
    }
  }

  print('✅ Fixed .withOpacity in $fixedCount files');
}

Future<void> _migrateConnectivityPackage() async {
  final pubspecFile = File('pubspec.yaml');
  if (!await pubspecFile.exists()) {
    print('❌ pubspec.yaml not found');
    return;
  }

  // Check if connectivity is in pubspec.yaml
  final content = await pubspecFile.readAsString();
  final hasConnectivity =
      content.contains('connectivity:') &&
      !content.contains('connectivity_plus:');

  if (!hasConnectivity) {
    print('✅ No connectivity package found, skipping migration');
    return;
  }

  print('⚠️  Found connectivity package, migrating to connectivity_plus...');

  // Add connectivity_plus
  print('📦 Adding connectivity_plus package...');
  await _runCommand('fvm', ['flutter', 'pub', 'add', 'connectivity_plus']);

  // Remove connectivity
  print('🗑️  Removing connectivity package...');
  await _runCommand('fvm', ['flutter', 'pub', 'remove', 'connectivity']);

  // Now replace all imports and usage in Dart files
  print('🔍 Replacing connectivity imports and usage in Dart files...');

  if (!await Directory('lib').exists()) {
    print('⚠️  lib directory not found, skipping import replacement');
    return;
  }

  final dartFiles = Directory('lib').listSync(recursive: true);
  int modifiedFiles = 0;

  for (var file in dartFiles) {
    if (file is File && file.path.endsWith('.dart')) {
      try {
        final content = await file.readAsString();
        String modified = content;

        // Replace imports
        modified = modified.replaceAll(
          "import 'package:connectivity/connectivity.dart';",
          "import 'package:connectivity_plus/connectivity_plus.dart';",
        );

        modified = modified.replaceAll(
          'import "package:connectivity/connectivity.dart";',
          'import "package:connectivity_plus/connectivity_plus.dart";',
        );

        // Note: The class names and method names are the same in connectivity_plus
        // so no need to replace them, just the import path

        if (modified != content) {
          await file.writeAsString(modified);
          modifiedFiles++;
          print('  🔧 Updated: ${file.path}');
        }
      } catch (e) {
        print('  ⚠️  Error processing ${file.path}: $e');
      }
    }
  }

  print('✅ Migrated connectivity to connectivity_plus in $modifiedFiles files');
  print('   Note: The API is the same, only the import path changed.');
}

Future<void> _updateAllGradleFiles(String packageId, bool usesOneSignal) async {
  // Ensure android directory exists
  if (!await Directory('android').exists()) {
    print('❌ android directory not found');
    return;
  }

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
    onesignalPlugin =
        '    id "com.onesignal.androidsdk.onesignal-gradle-plugin" version "0.14.0"\n';
    onesignalApply =
        'apply plugin: \'com.onesignal.androidsdk.onesignal-gradle-plugin\'\n\n';
    onesignalDependency =
        "    implementation 'com.onesignal:OneSignal:[4.8.0, 4.99.99]'\n";
  }

  final content =
      '''plugins {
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

Future<void> _updateAppBuildGradleKts(
  String packageId,
  bool usesOneSignal,
) async {
  final file = File('android/app/build.gradle.kts');

  final content =
      '''plugins {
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

  final content =
      '''buildscript {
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
    project.buildDir = "\\\${rootProject.buildDir}/\\\${project.name}"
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

    includeBuild("\\\${settings.ext.flutterSdkPath}/packages/flutter_tools/gradle")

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

    includeBuild("\\\\\\\$flutterSdkPath/packages/flutter_tools/gradle")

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

Future<void> _updateGradleWrapper() async {
  final wrapperFile = File('android/gradle/wrapper/gradle-wrapper.properties');
  if (!await wrapperFile.exists()) {
    print(
      '⚠️  gradle-wrapper.properties not found at android/gradle/wrapper/gradle-wrapper.properties',
    );
    return;
  }

  try {
    final content = await wrapperFile.readAsString();
    final lines = LineSplitter.split(content).toList();
    bool updated = false;

    for (int i = 0; i < lines.length; i++) {
      if (lines[i].startsWith('distributionUrl=')) {
        // Update to Gradle 8.12
        lines[i] =
            'distributionUrl=https\\://services.gradle.org/distributions/gradle-8.12-all.zip';
        updated = true;
        break;
      }
    }

    if (updated) {
      await wrapperFile.writeAsString(lines.join('\n'));
      print('✅ Updated gradle-wrapper.properties to use Gradle 8.12');
    } else {
      print('⚠️  Could not find distributionUrl in gradle-wrapper.properties');
    }
  } catch (e) {
    print('❌ Error updating gradle-wrapper.properties: $e');
  }
}

Future<void> _fixGradleEscapeCharacters() async {
  print('🔧 Removing escape characters from gradle files...');

  final androidDir = Directory('android');
  if (!await androidDir.exists()) {
    print('⚠️  android directory not found');
    return;
  }

  final gradleFiles = androidDir
      .listSync(recursive: true)
      .whereType<File>()
      .where((file) {
        return file.path.endsWith('.gradle') ||
            file.path.endsWith('.gradle.kts');
      });

  int fixedCount = 0;

  for (var file in gradleFiles) {
    try {
      final content = await file.readAsString();
      // Remove backslashes before $ symbols
      final modified = content.replaceAllMapped(
        RegExp(r'\\(\$)'),
        (match) => match.group(1)!,
      );

      if (modified != content) {
        await file.writeAsString(modified);
        fixedCount++;
        print('  🔧 Fixed: ${file.path}');
      }
    } catch (e) {
      print('  ⚠️  Error processing ${file.path}: $e');
    }
  }

  print('✅ Fixed escape characters in $fixedCount gradle files');
}

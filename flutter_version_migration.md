- **create a separate branch for migration**.

- `fvm use {version}`

- delete `pubspec.lock`

- `fvm flutter clean`

- `fvm flutter pub get`

- `fvm flutter pub upgrade`

- `fvm flutter pub upgrade --major-versions`

- then continue to fix the errors that occur throughout the whole project.

- search `.withOpacity(` globally and replace with `.withValues(alpha:` to remove the deprecated warnings.

> [!IMPORTANT]
>
> - must not use `connectivity` package, use `connectivity_plus` instead.
> - packages that occur **javalang** **Registrar** errors must be **removed** or **replaced** with alternatives.

- replace `android/app/build.gradle` with the following:

```gradle
plugins {
    id "com.android.application"
    id "kotlin-android"
    id "dev.flutter.flutter-gradle-plugin"
    //id "com.onesignal.androidsdk.onesignal-gradle-plugin" version "0.14.0" // Add version here
}
def localProperties = new Properties()
def localPropertiesFile = rootProject.file('local.properties')
if (localPropertiesFile.exists()) {
    localPropertiesFile.withReader('UTF-8') { reader ->
        localProperties.load(reader)
    }
}

// def keystoreProperties = new Properties()
// def keystorePropertiesFile = rootProject.file('key.properties')
// if (keystorePropertiesFile.exists()) {
//     keystoreProperties.load(new FileInputStream(keystorePropertiesFile))
// }

def flutterVersionCode = localProperties.getProperty('flutter.versionCode')
if (flutterVersionCode == null) {
    flutterVersionCode = '1'
}

def flutterVersionName = localProperties.getProperty('flutter.versionName')
if (flutterVersionName == null) {
    flutterVersionName = '1.0'
}
apply plugin: 'com.onesignal.androidsdk.onesignal-gradle-plugin'
android {
    namespace "your_package_id_here"
    compileSdkVersion 36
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
        applicationId "your_package_id_here"
        minSdkVersion flutter.minSdkVersion
        targetSdkVersion 36
        versionCode flutterVersionCode.toInteger()
        versionName flutterVersionName
        multiDexEnabled true

    }

    //   signingConfigs {
    //     release {
    //         keyAlias keystoreProperties['keyAlias']
    //         keyPassword keystoreProperties['keyPassword']
    //         storeFile keystoreProperties['storeFile'] ? file(keystoreProperties['storeFile']) : null
    //         storePassword keystoreProperties['storePassword']
    //     }
    // }

    // splits {
    //     abi {
    //         enable true
    //         reset()
    //         include 'armeabi-v7a', 'arm64-v8a'
    //         universalApk false
    //     }
    // }

   buildTypes {
        release {
            signingConfig signingConfigs.debug
        }
    }

    buildFeatures {
        viewBinding true
    }

    packaging     {
      jniLibs  {
          useLegacyPackaging = false
          pickFirsts += setOf("lib/**/libc++_shared.so")
        }
    }
}

flutter {
    source '../..'
}

dependencies {
    implementation 'com.onesignal:OneSignal:[4.8.0, 4.99.99]'
    implementation 'androidx.multidex:multidex:2.0.1'
    coreLibraryDesugaring 'com.android.tools:desugar_jdk_libs:2.1.4'
}

```

> [!IMPORTANT]
>
> remember to replace `your_package_id_here` with your package id. remove the following if not using **OneSignal**.
>
> ```gradle
> 'com.onesignal:OneSignal:[4.8.0, 4.99.99]'
> apply plugin: 'com.onesignal.androidsdk.onesignal-gradle-plugin'
> ```
>
> and set `signingConfig signingConfigs.debug`to` signingConfig signingConfigs.release` when building appbundle.

- create `build.gradle.kts` in the **`android/app`** directory and paste the following:

```kts
 plugins {
   id("com.android.application")
   id("kotlin-android")
   // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
   id("dev.flutter.flutter-gradle-plugin")
 }

android {
namespace = "your_package_id_here"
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
       applicationId = "your_package_id_here"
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
```

> [!IMPORTANT]
>
> remember to replace `your_package_id_here` with your package id. set `signingConfig = signingConfigs.getByName("debug")` to ` signingConfig = signingConfigs.getByName("release")` when building appbundle.

- replace `android/build.gradle` with following:

```gradle
  buildscript {
    ext.kotlin_version = '2.3.10'
    repositories {
        google()
        mavenCentral()
        maven { url 'https://plugins.gradle.org/m2/' }
    }

    dependencies {
        classpath 'com.android.tools.build:gradle:8.9.1'
        classpath 'com.google.gms:google-services:4.3.10'
        classpath "org.jetbrains.kotlin:kotlin-gradle-plugin:$kotlin_version"
        classpath 'gradle.plugin.com.onesignal:onesignal-gradle-plugin:[0.12.10, 0.99.99]'
    }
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
    project.buildDir = "${rootProject.buildDir}/${project.name}"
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
```

> [!IMPORTANT]
>
> remove the following if not using **OneSignal**.
>
> ```gradle
> 'classpath 'gradle.plugin.com.onesignal:onesignal-gradle-plugin:[0.12.10, 0.99.99]'
> ```

> [!NOTE]
>
> may need to change following versions as per flutter version requirements.
>
> ```gradle
> ext.kotlin_version = '2.3.10'
> classpath 'com.android.tools.build:gradle:8.9.1'
> ```

- create `build.gradle.kts` in **`android`** directory and paste the following:

```kts
allprojects {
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
```

> [!IMPORTANT]
>
> change distributionUrl in `gradle-wrapper.properties` to `gradle-8.12-all` or higher depending on flutter version.

- replace `android/settings.gradle` with the following:

```gradle
pluginManagement {
    def flutterSdkPath = {
        def properties = new Properties()
        file("local.properties").withInputStream { properties.load(it) }
        def flutterSdkPath = properties.getProperty("flutter.sdk")
        assert flutterSdkPath != null, "flutter.sdk not set in local.properties"
        return flutterSdkPath
    }
    settings.ext.flutterSdkPath = flutterSdkPath()

    includeBuild("${settings.ext.flutterSdkPath}/packages/flutter_tools/gradle")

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
```

> [!NOTE]
>
> may need to change their versions as per flutter version requirements.
>
> ```gradle
> id "com.android.application" version "8.9.1" apply false
> id "org.jetbrains.kotlin.android" version "2.3.10" apply false
> ```

- create `settings.gradle.kts` in **`android`** directory and paste the following:

```kts
pluginManagement {
    val flutterSdkPath =
        run {
            val properties = java.util.Properties()
            file("local.properties").inputStream().use { properties.load(it) }
            val flutterSdkPath = properties.getProperty("flutter.sdk")
            require(flutterSdkPath != null) { "flutter.sdk not set in local.properties" }
            flutterSdkPath
        }

    includeBuild("$flutterSdkPath/packages/flutter_tools/gradle")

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
```

> [!NOTE]
>
> may need to change versions as per flutter version requirements.
>
> ```kts
> id("com.android.application") version "8.11.1" apply false
> id("org.jetbrains.kotlin.android") version "2.2.20" apply false
> ```

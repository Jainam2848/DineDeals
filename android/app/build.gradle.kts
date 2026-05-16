import java.util.Properties
import java.io.FileInputStream

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
    id("com.google.gms.google-services")
    id("com.google.firebase.crashlytics")
    id("com.google.firebase.firebase-perf")
}

// Function to extract Supabase host from .env file
fun getSupabaseHost(): String {
    val envFile = rootProject.file("../.env")
    if (envFile.exists()) {
        try {
            val lines = envFile.readLines()
            val urlLine = lines.find { it.startsWith("SUPABASE_URL=") }
            if (urlLine != null) {
                // Extract URL value (handles quoted and unquoted values)
                val url = urlLine.substringAfter("=").trim()
                    .removeSurrounding(""", """)
                    .removeSurrounding("'", "'")
                
                // Extract host from URL (e.g., https://abc.supabase.co -> abc.supabase.co)
                if (url.isNotEmpty()) {
                    val host = url.removePrefix("https://")
                        .removePrefix("http://")
                        .split("/")
                        .first()
                    if (host.isNotEmpty()) {
                        println("✅ Found Supabase host from .env: $host")
                        return host
                    }
                }
            }
        } catch (e: Exception) {
            println("⚠️ Warning: Could not read .env file: ${e.message}")
        }
    } else {
        println("⚠️ Warning: .env file not found at ${envFile.absolutePath}")
    }
    // Fallback to default host
    val fallbackHost = "ayniilyupwdstfsxdbbn.supabase.co"
    println("⚠️ Using fallback Supabase host: $fallbackHost")
    return fallbackHost
}

// Fix #8: Load keystore properties for release signing
val keystorePropertiesFile = rootProject.file("keystore.properties")
val keystoreProperties = Properties()
if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))
}

android {
    namespace = "com.example.dinedeals_app"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        // Upgrade build to use Java 17 (recommended for Android Gradle Plugin 8+)
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        isCoreLibraryDesugaringEnabled = true
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }
    
    lint {
        abortOnError = false
        // Suppress warnings about obsolete Java versions from dependencies
        disable.add("ObsoleteLintCustomCheck")
    }

    defaultConfig {
        // Fix #8: Application ID configuration
        applicationId = "com.example.dinedeals_app"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        
        // Dynamically set Supabase host from .env file for OAuth deep linking
        // This allows the app to work with different Supabase projects (dev/staging/prod)
        manifestPlaceholders["supabaseHost"] = getSupabaseHost()
    }

    // Fix #8: Signing configurations for release builds
    signingConfigs {
        create("release") {
            if (keystorePropertiesFile.exists()) {
                keyAlias = keystoreProperties["keyAlias"] as String?
                keyPassword = keystoreProperties["keyPassword"] as String?
                storeFile = keystoreProperties["storeFile"]?.let { file(it as String) }
                storePassword = keystoreProperties["storePassword"] as String?
            }
        }
    }

    buildTypes {
        release {
            // Fix #8: Use release signing config if available, otherwise fall back to debug
            signingConfig = if (keystorePropertiesFile.exists()) {
                signingConfigs.getByName("release")
            } else {
                signingConfigs.getByName("debug")
            }
            
            // Fix #8: Enable code obfuscation and minification
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro"
            )
        }
    }
}

// Ensure Kotlin uses the Java 17 toolchain for compilation
kotlin {
    jvmToolchain(17)
}

flutter {
    source = "../.."
}

dependencies {
    // Required for core library desugaring
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.0.4")

    // Import the Firebase BoM
    implementation(platform("com.google.firebase:firebase-bom:34.6.0"))
    
    // Add Firebase Analytics
    implementation("com.google.firebase:firebase-analytics")
    
    // Add Firebase Cloud Messaging (for push notifications)
    implementation("com.google.firebase:firebase-messaging")
    
    // Add Firebase Crashlytics
    implementation("com.google.firebase:firebase-crashlytics")
    
    // Add Firebase Performance Monitoring
    implementation("com.google.firebase:firebase-perf")
}

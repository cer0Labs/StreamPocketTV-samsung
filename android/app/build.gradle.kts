import java.util.Properties

plugins {
    id("com.android.application")
    id("kotlin-android")
    // El de Flutter va siempre detrás de los otros dos.
    id("dev.flutter.flutter-gradle-plugin")
}

// La clave con la que se firma está fuera del repositorio. android/key.properties, que tampoco se sube, dice dónde.
val signing = Properties().apply {
    rootProject.file("key.properties").takeIf { it.exists() }?.inputStream()?.use { load(it) }
}

android {
    namespace = "com.lab0126.streampockettv.samsung"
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
        // No se puede cambiar una vez publicada.
        applicationId = "com.lab0126.streampockettv.samsung"
        minSdk = flutter.minSdkVersion
        // Con 37 hay que pedir permiso para ver la red de casa: antes de subirlo, leer el aviso de AndroidManifest.xml.
        targetSdk = 36
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (signing.containsKey("storeFile")) {
            create("release") {
                storeFile = file(signing.getProperty("storeFile"))
                storePassword = signing.getProperty("storePassword")
                keyAlias = signing.getProperty("keyAlias")
                keyPassword = signing.getProperty("keyPassword")
            }
        }
    }

    packaging {
        jniLibs {
            // Comprimidas dentro del APK: al repartirlo como fichero, ocupa la mitad.
            useLegacyPackaging = true
        }
    }

    buildTypes {
        release {
            // Sin la clave de verdad se firma con la de depuración, para que cualquiera pueda compilarla y probarla.
            signingConfig = signingConfigs.findByName("release") ?: signingConfigs.getByName("debug").also {
                // Flutter esconde los avisos normales de Gradle.
                logger.quiet("Falta android/key.properties: este APK va firmado con la clave de depuración. Vale para probar, NO para repartirlo.")
            }
        }
    }
}

flutter {
    source = "../.."
}

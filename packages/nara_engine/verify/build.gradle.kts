plugins {
    kotlin("jvm") version "2.4.20"
}

group = "dev.amkyaw.nara"
version = "1.0.0"

repositories {
    mavenCentral()
}

dependencies {
    implementation("com.microsoft.onnxruntime:onnxruntime:1.31.1")
    implementation("de.sciss:jump3r:1.0.5")
    testImplementation(kotlin("test"))
    testImplementation("org.junit.jupiter:junit-jupiter:5.11.4")
}

kotlin {
    jvmToolchain(17)
}

sourceSets {
    named("main") {
        kotlin.srcDir("../android/src/main/kotlin")
        kotlin.exclude("**/NaraEnginePlugin.kt")
        // Android-only shim; the JVM has the real javax.sound.sampled
        kotlin.exclude("**/javax/**")
    }
    named("test") {
        kotlin.srcDir("src/test/kotlin")
        resources.setSrcDirs(listOf("src/test/resources", "../android/src/main/assets"))
    }
}

tasks.test {
    useJUnitPlatform()
    maxHeapSize = "3g"
    systemProperty("nara.voices", System.getenv("NARA_VOICES_DIR") ?: "${System.getProperty("user.home")}/.nara/voices")
    testLogging {
        events("passed", "failed", "skipped")
        showStandardStreams = true
    }
}

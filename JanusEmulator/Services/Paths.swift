import Foundation

/// Every filesystem location the app touches, resolved once at launch (SDD §3, §8).
struct Paths: Sendable {
    let home: URL
    let sdkRoot: URL
    let avdHome: URL
    let appSupport: URL
    var javaHome: URL?

    var downloads: URL { appSupport.appending(path: "downloads") }
    var logs: URL { appSupport.appending(path: "logs") }
    var avdState: URL { appSupport.appending(path: "avd/\(JanusConfig.avdName)") }
    var patchedRamdisk: URL { avdState.appending(path: "ramdisk-magisk.img") }
    var magiskAPK: URL { downloads.appending(path: JanusConfig.magiskFileName) }

    var sdkmanager: URL { sdkRoot.appending(path: "cmdline-tools/latest/bin/sdkmanager") }
    var avdmanager: URL { sdkRoot.appending(path: "cmdline-tools/latest/bin/avdmanager") }
    var adb: URL { sdkRoot.appending(path: "platform-tools/adb") }
    var emulator: URL { sdkRoot.appending(path: "emulator/emulator") }
    var systemImage: URL { sdkRoot.appending(path: JanusConfig.systemImageRelativePath) }
    func avdConfig(_ avdName: String = JanusConfig.avdName) -> URL {
        avdHome.appending(path: "\(avdName).avd/config.ini")
    }
    var java: URL? { javaHome?.appending(path: "bin/java") }

    /// Env for child processes. GUI apps don't inherit the shell's PATH.
    var environment: [String: String] {
        var env = ProcessInfo.processInfo.environment
        env["ANDROID_HOME"] = sdkRoot.path
        env["ANDROID_SDK_ROOT"] = sdkRoot.path
        env["ANDROID_AVD_HOME"] = avdHome.path
        if let javaHome { env["JAVA_HOME"] = javaHome.path }
        let extra: [String] = [javaHome?.appending(path: "bin").path,
                               sdkRoot.appending(path: "platform-tools").path,
                               sdkRoot.appending(path: "emulator").path,
                               sdkRoot.appending(path: "cmdline-tools/latest/bin").path].compactMap { $0 }
        env["PATH"] = (extra + ["/usr/bin", "/bin", "/usr/sbin", "/sbin", "/opt/homebrew/bin"]).joined(separator: ":")
        return env
    }

    static func resolve() async -> Paths {
        let fm = FileManager.default
        let env = ProcessInfo.processInfo.environment
        let home = fm.homeDirectoryForCurrentUser

        let sdkCandidates = [env["ANDROID_HOME"], env["ANDROID_SDK_ROOT"]]
            .compactMap { $0 }.map { URL(filePath: $0) }
        let defaultSDK = home.appending(path: "Library/Android/sdk")
        let sdkRoot = sdkCandidates.first { fm.fileExists(atPath: $0.path) } ?? defaultSDK

        let avdHome = env["ANDROID_AVD_HOME"].map { URL(filePath: $0) } ?? home.appending(path: ".android/avd")
        let appSupport = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appending(path: "JanusEmulator")

        var paths = Paths(home: home, sdkRoot: sdkRoot, avdHome: avdHome, appSupport: appSupport, javaHome: nil)
        paths.javaHome = await findJavaHome(appSupport: appSupport)
        return paths
    }

    /// java_home → Homebrew openjdk@17 → app-local JDK (SDD §5 step 3).
    static func findJavaHome(appSupport: URL) async -> URL? {
        let result = await ProcessRunner.run(URL(filePath: "/usr/libexec/java_home"),
                                             ["-v", "\(JanusConfig.minJavaMajor)+"])
        if result.succeeded {
            let path = result.output.trimmingCharacters(in: .whitespacesAndNewlines)
            if !path.isEmpty { return URL(filePath: path) }
        }
        let candidates = [
            URL(filePath: "/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home"),
            appSupport.appending(path: "jdk/Contents/Home"),
        ]
        return candidates.first { FileManager.default.isExecutableFile(atPath: $0.appending(path: "bin/java").path) }
    }
}

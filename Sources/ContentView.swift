import SwiftUI

/// 探针界面：不追求好看，只用来证明「SwiftUI 能在云端 macOS 上编译、在模拟器里跑起来」。
/// 真实业务屏由 apps/<app>/code/ios 提供，替换 Sources 即可。
struct ContentView: View {
    @State private var taps = 0

    private var buildTag: String {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        let b = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "?"
        return "v\(v) (\(b))"
    }

    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: "apple.logo")
                .font(.system(size: 56, weight: .semibold))
                .foregroundStyle(.primary)

            Text("iOS 云端编译链路 OK")
                .font(.title2.weight(.semibold))

            Text(buildTag)
                .font(.footnote.monospaced())
                .foregroundStyle(.secondary)

            Text("Swift \(swiftVersion)")
                .font(.caption)
                .foregroundStyle(.secondary)

            Button("点我 \(taps)") { taps += 1 }
                .buttonStyle(.borderedProminent)
        }
        .padding(32)
    }

    private var swiftVersion: String {
        #if swift(>=6.0)
        return "6.x"
        #elseif swift(>=5.10)
        return "5.10+"
        #else
        return "5.x"
        #endif
    }
}

#Preview {
    ContentView()
}

// trigger probe

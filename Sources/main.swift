import AppKit

if CommandLine.arguments.contains("--cli") {
    runCLI()
}
let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.regular)
app.run()

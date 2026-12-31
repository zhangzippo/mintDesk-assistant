import Foundation
@main struct FocusProbe {
    static func main() async {
        let args = CommandLine.arguments
        let bridge = WindowFocus(root: URL(fileURLWithPath: args[1]))
        let ssh = args[2] != "local"
        let result = await bridge.request(project:args[3],ssh:ssh,token:ssh ? args[2] : nil)
        print(result)
    }
}

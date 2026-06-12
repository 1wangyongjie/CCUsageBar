import Foundation

if CommandLine.arguments.contains("--report") {
    Report.run()
    exit(0)
}

CCUsageBarApp.main()

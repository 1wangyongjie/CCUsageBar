import Foundation

/// 零依赖测试 harness（替代 XCTest，因本机只有 Command Line Tools）。
/// 用法：
///   let t = TestRunner()
///   t.test("xxx") { t in t.expectEqual(a, b) }
///   t.finish()   // 有失败则退出码非 0
public final class TestRunner {
    private var failures = 0
    private var checks = 0
    private var currentTest = ""

    public init() {}

    public func test(_ name: String, _ body: (TestRunner) throws -> Void) {
        currentTest = name
        let before = failures
        do {
            try body(self)
        } catch {
            failures += 1
            print("  ✗ \(name): threw \(error)")
            return
        }
        print(failures == before ? "  ✓ \(name)" : "  ✗ \(name)")
    }

    public func expectEqual<T: Equatable>(_ a: T, _ b: T, _ msg: String = "",
                                          file: StaticString = #file, line: UInt = #line) {
        checks += 1
        if a != b {
            failures += 1
            print("  ✗ [\(currentTest)] expectEqual: \(a) != \(b) \(msg) (\(file):\(line))")
        }
    }

    public func expectTrue(_ c: Bool, _ msg: String = "",
                           file: StaticString = #file, line: UInt = #line) {
        checks += 1
        if !c {
            failures += 1
            print("  ✗ [\(currentTest)] expectTrue failed: \(msg) (\(file):\(line))")
        }
    }

    public func expectNil<T>(_ v: T?, _ msg: String = "",
                             file: StaticString = #file, line: UInt = #line) {
        checks += 1
        if v != nil {
            failures += 1
            print("  ✗ [\(currentTest)] expectNil failed: got \(String(describing: v)) \(msg) (\(file):\(line))")
        }
    }

    public func expectNotNil<T>(_ v: T?, _ msg: String = "",
                                file: StaticString = #file, line: UInt = #line) {
        checks += 1
        if v == nil {
            failures += 1
            print("  ✗ [\(currentTest)] expectNotNil failed: \(msg) (\(file):\(line))")
        }
    }

    public func expectClose(_ a: Double, _ b: Double, accuracy: Double, _ msg: String = "",
                            file: StaticString = #file, line: UInt = #line) {
        checks += 1
        if abs(a - b) > accuracy {
            failures += 1
            print("  ✗ [\(currentTest)] expectClose: \(a) !~ \(b) (±\(accuracy)) \(msg) (\(file):\(line))")
        }
    }

    public func finish() -> Never {
        print("\n\(checks - failures)/\(checks) checks passed, \(failures) failure(s)")
        exit(failures == 0 ? 0 : 1)
    }
}

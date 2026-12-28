//
//  IgnoreRulesCacheRaceTests.swift
//  FileToolsTests
//
//  Rules read before an ignore file changed never replace the ones read after it.
//
//  Created by David Sherlock on 12/29/26.
//  Copyright © 2026 ArrayPress Limited. MIT licence.
//

import Foundation
import XCTest

@testable import FileTools

final class IgnoreRulesCacheRaceTests: XCTestCase {
    /// A loader whose first held call reads the old rules and waits; every other call reads what is set now.
    private final class Loader: @unchecked Sendable {
        private let lock = NSLock()
        private var ignored = "old.log"
        private var holds = false
        private var count = 0
        var loads: Int { lock.withLock { count } }
        let began = DispatchSemaphore(value: 0), release = DispatchSemaphore(value: 0)

        func holdNext() { lock.withLock { holds = true } }
        func change(to name: String) { lock.withLock { ignored = name } }
        func load(_ root: URL) -> IgnoreRules {
            let (name, waits) = lock.withLock {
                defer { holds = false }
                count += 1
                return (ignored, holds)
            }
            if waits { began.signal(); _ = release.wait(timeout: .now() + 5) }
            return IgnoreRules(root: root, git: GitIgnoredSet(files: [name], directories: []))
        }
    }

    private let root = URL(fileURLWithPath: "/ignore-race-\(UUID().uuidString)")
    private let loader = Loader()

    override func setUp() {
        super.setUp()
        IgnoreRulesCache.load = { [loader] in loader.load($0) }
    }

    override func tearDown() {
        IgnoreRulesCache.load = { IgnoreRules.load(root: $0) }
        IgnoreRulesCache.lifetime = 10
        IgnoreRulesCache.invalidateAll()
        super.tearDown()
    }

    private var ignored: [String] {
        let rules = IgnoreRulesCache.rules(for: root)
        return ["old.log", "new.log"].filter { rules.isIgnored(relativePath: $0, isDirectory: false, stack: IgnoreStack()) }
    }

    func testARefreshBegunBeforeAChangeDoesNotPutTheOldRulesBack() {
        XCTAssertEqual(ignored, ["old.log"])
        IgnoreRulesCache.lifetime = 0
        loader.holdNext()
        _ = ignored  // old: a refresh begins
        XCTAssertEqual(loader.began.wait(timeout: .now() + 5), .success)
        IgnoreRulesCache.lifetime = 10

        loader.change(to: "new.log")
        IgnoreRulesCache.invalidate(root: root)
        XCTAssertEqual(ignored, ["new.log"])
        loader.release.signal()
        Thread.sleep(forTimeInterval: 0.2)
        XCTAssertEqual(ignored, ["new.log"], "the refresh that began before the change landed after it")
    }

    func testAFirstLoadBegunBeforeAChangeIsNotKept() {
        loader.holdNext()
        let landed = expectation(description: "the first load ends")
        DispatchQueue.global().async { [root] in
            _ = IgnoreRulesCache.rules(for: root)
            landed.fulfill()
        }
        XCTAssertEqual(loader.began.wait(timeout: .now() + 5), .success)
        loader.change(to: "new.log")
        IgnoreRulesCache.invalidateAll()
        loader.release.signal()
        wait(for: [landed], timeout: 5)
        XCTAssertEqual(ignored, ["new.log"])
    }

    func testARefreshWithNoChangeIsKept() {
        _ = ignored
        _ = ignored
        XCTAssertEqual(loader.loads, 1, "a set still fresh is not read again")
        IgnoreRulesCache.lifetime = 0
        loader.change(to: "new.log")
        _ = ignored
        let until = Date(timeIntervalSinceNow: 5)
        while ignored != ["new.log"], Date() < until { Thread.sleep(forTimeInterval: 0.02) }
        XCTAssertEqual(ignored, ["new.log"])
    }
}

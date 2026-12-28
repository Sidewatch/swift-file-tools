//
//  IgnoreRulesCache.swift
//  FileTools
//
//  Per-root cache with a short lifetime: a search re-runs on every keystroke and must not spawn
//  `git` each time, yet a `.gitignore` edit should be noticed within seconds.
//
//  Created by David Sherlock on 9/5/26.
//  Copyright © 2026 ArrayPress Limited. MIT licence.
//

import Foundation

/// Per-root cache of ``IgnoreRules`` with a short lifetime: a search re-runs on every keystroke and must not
/// spawn `git` each time, yet a `.gitignore` edit should be noticed within seconds. Hosts
/// that watch the tree can call ``invalidate(root:)`` the moment an ignore file changes.
public enum IgnoreRulesCache {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var entries: [URL: (rules: IgnoreRules, at: Date)] = [:]
    /// Bumps whenever a root's rules are (re)loaded or invalidated, so a consumer holding
    /// derived state (``IgnoreMatcher``'s per-directory stacks) knows to rebuild.
    nonisolated(unsafe) public private(set) static var generation = 0
    /// How long a loaded set stays fresh without an explicit invalidation.
    nonisolated(unsafe) public static var lifetime: TimeInterval = 10

    /// How many times sets were dropped: a load that began before the last drop may have read the
    /// ignore files as they were, so its answer is not kept.
    nonisolated(unsafe) private static var invalidations = 0

    /// Reads a root's rules; a test puts a slow one in its place.
    nonisolated(unsafe) static var load: @Sendable (URL) -> IgnoreRules = { IgnoreRules.load(root: $0) }

    /// Roots whose rules are being reloaded in the background, so a burst of callers starts one load.
    nonisolated(unsafe) private static var refreshing: Set<URL> = []

    /// The rules for `root`. Absent, they are loaded now (running `git` once, tens of
    /// milliseconds). Older than ``lifetime``, the cached set is returned AT ONCE and a fresh one
    /// loads in the background — a search or a tree walk never waits on `git` for a set that is
    /// merely old. An explicit ``invalidate(root:)`` (an ignore file changed) still drops the entry,
    /// so the next caller loads the new rules before walking.
    public static func rules(for root: URL) -> IgnoreRules {
        lock.lock()
        // A root given in its standardised form (every matcher's is) hits without the cost
        // of standardising it again on each of the thousands of rows a tree asks about.
        let key = entries[root] == nil ? root.standardizedFileURL : root
        let load = load, begun = invalidations
        if let hit = entries[key] {
            let stale = Date().timeIntervalSince(hit.at) >= lifetime
            let startRefresh = stale && refreshing.insert(key).inserted
            lock.unlock()
            if startRefresh {
                DispatchQueue.global(qos: .utility).async {
                    let fresh = load(key)
                    lock.lock()
                    refreshing.remove(key)
                    keep(fresh, for: key, begun: begun)
                    lock.unlock()
                }
            }
            return hit.rules
        }
        lock.unlock()
        let fresh = load(key)
        lock.lock()
        keep(fresh, for: key, begun: begun)
        lock.unlock()
        return fresh
    }

    /// Stores a set whose load began after `begun` drops, unless one came while it was read. Under the lock.
    private static func keep(_ rules: IgnoreRules, for key: URL, begun: Int) {
        guard begun == invalidations else { return }
        entries[key] = (rules, Date())
        generation &+= 1
    }

    /// Loads (or refreshes) the rules for `roots` in the background, so a walk about to start —
    /// a search box just opened — finds them ready.
    public static func warm(_ roots: [URL]) {
        DispatchQueue.global(qos: .userInitiated).async {
            for root in roots { _ = rules(for: root) }
        }
    }

    /// Drops the cached set for `root` (and any root above it, whose rules may include it).
    public static func invalidate(root: URL) {
        let path = root.standardizedFileURL.path
        lock.lock()
        entries = entries.filter { !path.hasPrefix($0.key.path) && !$0.key.path.hasPrefix(path) }
        generation &+= 1
        invalidations &+= 1
        lock.unlock()
    }

    /// Drops every cached set.
    public static func invalidateAll() { lock.lock(); entries = [:]; generation &+= 1; invalidations &+= 1; lock.unlock() }
}

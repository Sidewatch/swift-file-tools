# Swift File Tools

A small bundle of macOS file utilities for tooling and code-review UIs — an ASCII project-tree renderer, a fast recursive project-wide text search, a `UserDefaults`-backed recent-files list, and a self-contained FSEvents directory watcher. Pure Foundation, zero dependencies.

## Features

- **ASCII tree** — `FileTree.ascii(of:maxDepth:maxEntries:)` renders a folder as a `tree`-style diagram, directories first, depth- and entry-bounded so a huge tree can't run away
- **Project search** — `ProjectSearch.search(query:in:caseSensitive:regex:isCancelled:)` recursively finds text or regex matches, skipping oversized files, binaries, symlinks and special files, with per-file and total match caps
- **Images for a document** — `DocumentImages.place(_:for:project:)`: an image inside the project is linked where it is, one from outside is copied beside the document, or into its `img` or `images` folder when it has one (a copy already there with the same bytes is reused); `save(_:named:pathExtension:for:)` for image bytes, `path(to:from:)` for the relative path
- **Recent items** — `RecentItems.addFile` / `addFolder` / `files` / `folders`: a persistent, capped, most-recent-first list that drops paths no longer on disk
- **Directory watching** — `DirectoryEventStream` streams debounced FSEvents batches as `[Event]` of typed `FSEvent` kinds, on its own queue, to a `@Sendable` callback (a closure written in main-actor code is then not isolated to the main actor, which would trap on that queue); `cancel()` is thread-safe and idempotent
- **Replace All** — `ProjectSearch.replaceAll(query:in:caseSensitive:regex:replacement:commit:isCancelled:)` rewrites every match per line (the same matching as search), dry-run or commit, and a rewritten file keeps its own bytes: encoding (UTF-8, Windows-1252, Latin-1 or UTF-16), UTF-8 byte-order mark and permission bits (`TextFileContents` + `FileRewrite`)
- **Project scripts** — `ProjectScripts.detect(root:)` lists the runnable tasks in a project's manifests — `package.json` scripts (with the runner from the `packageManager` field, else the lockfile: npm/pnpm/yarn/bun), `composer.json` scripts (reserved lifecycle hooks filtered out), and `GNUmakefile`/`makefile`/`Makefile` targets — each as a `ProjectScript { name, command, source }`; a script name that is not plain (letters, digits, `_-.:@/+`) is single-quoted in `command`, so a manifest key holding `;` names a script and never runs a second command. Read-only: it reflects the project, it doesn't run anything
- **New folders that never collide** — `FileNaming.availableName(_:pathExtension:in:)` returns `base`, else the first free `base 2`, `base 3`, … (suffix before the extension; a dangling link still holds its name); `ProjectFolder.create(at:)` makes a new project's folder or accepts an existing empty one (Finder's `.DS_Store` aside), and throws `ProjectFolderError.notEmpty` / `.notAFolder` without touching anything already there
- **Terminal path references** — `TerminalPathParser.match(in:at:)` pulls `path:line:col` or `path(line,col)` out of a line of terminal output at a clicked column; `FileLocationLink` reads and builds an app's `scheme://open?path=…&line=…` link with the same `file:line:col` rules; `FileComparisonLink` and `WaitMarker` add a two-file diff link and a `--wait` handshake
- **Noise-aware, and configurable** — both scanners honor the one `SkippedDirs.names` set (`.git`, `node_modules`, `.build`, `DerivedData`, …). Matching is by *name*, so the list is settable: a project with real sources in `dist/` can take it off the list, and `SkippedDirs.resetToDefault()` restores `SkippedDirs.defaultNames`
- **Text files of any size** — `LargeTextFile` reads a file in pieces with `pread` (never a mapping a truncation could turn into a crash): it opens in a millisecond, finds its lines in the background (a sparse index, a checkpoint every 256 lines, long lines noted), hands out any line or byte range, and reads on as a log grows. `LargeTextSearch` with a `LargeTextMatcher` (a literal swept for in the raw bytes, or a regular expression over blocks of whole lines) never holds the matches: the next match from a place and the one before, both wrapping; the matches in a screenful; and a count of them all that can then say where any one falls. A 1 GB log: a full literal pass 0.36 s, a count of 4.9 million matches 1.1 s, a regex count 3 s, in the memory of one 8 MB read
- **Log files as entries (module `LogReader`)** — `LogIndex` reads a log of any size once, in the background, as entries: a line with a header starts one and the lines without (a stack trace, PostgreSQL's DETAIL) continue it, about 30 bytes an entry, the text read from the file when shown; a growing file reads on, a half-written last line is read again whole. `LogLineParser` reads the header of every popular format: plain `time LEVEL [component]` lines, JSON lines (pino, bunyan, winston, structlog, zap, slog, ECS, Docker's json-file), logfmt (and Heroku), Python's logging, log4j / logback / Spring Boot, java.util.logging, Rust's env_logger and tracing, Ruby's Logger and Rails, Laravel / Monolog, PHP's error log, Apache's access and error logs, nginx's, Go's log and slog, syslog (RFC 3164 and 5424), journald, macOS's `log show`, klog, logcat, PostgreSQL, MySQL, Redis, Elixir. `matching(_:)` filters by level, time, component and text (`LargeTextMatcher`, once over each 8 MB run). Checked against 44 logs real tools wrote (and documentation samples for the ones not installed) with their generators' own answers, 3,208 entries in `Tests/LogReaderTests/Fixtures/logs`. A 73 MB log: 512,161 entries in 1.0 s, a level filter in 1 ms, a text filter in 49 ms
- **Small** — Foundation plus swift-foundation-extensions (FoundationExtensions, ProcessRunner)
- **Ignore rules without walking** — `IgnoreMatcher(root:nestedRoots:)` answers "is this URL ignored?" for a file tree or an index that enumerates on its own: git's own answer inside a checkout (`GitIgnoredSet`, one `git ls-files` per root), the parser for a plain folder, and the `.ignore` / `.rgignore` / `.fdignore` stack on top. A checkout nested inside the root is judged by its own rules once the host names it (`setNestedRoots(_:)`), the way `git check-ignore` run in that checkout would; a lookup costs one set probe per path component, never a scan of the ignored directories. `reason(url:isDirectory:)` names the rule (`IgnoreReason`: file, line, pattern) — `git check-ignore -v` inside a checkout, the stack's last matching pattern elsewhere
- **Tested** — tree rendering, search caps/cancellation/symlink handling, replace fidelity (encoding, BOM, permissions), recents persistence, watcher lifecycle + flag mapping, manifest script detection (runner choice, reserved-hook filtering, Makefile heuristics), and the ignore parser against git itself (`IgnoreGitParityTests` writes pattern corpora into real repositories and compares the walk with `git ls-files`)

## Requirements

- macOS 14+
- Swift 6.2+ (Swift 6 language mode)

> **Platform note:** `DirectoryEventStream` wraps the FSEvents/CoreServices API, so the package is macOS-only.

## Installation

### Swift Package Manager

```swift
dependencies: [
    .package(url: "https://github.com/Sidewatch/swift-file-tools.git", from: "0.1.0")
]
```

## Usage

```swift
import FileTools

// Render a project as an ASCII tree (bounded: default maxDepth 8, maxEntries 800).
print(FileTree.ascii(of: projectURL))
// MyApp/
// ├── Sources/
// │   └── main.swift
// └── README.md

// Search the project for a query. Runs synchronously — dispatch it to a
// background queue yourself, and use `isCancelled` to stop early.
let hits = ProjectSearch.search(query: "TODO", in: projectURL,
                                caseSensitive: false, regex: false,
                                isCancelled: { false })
for file in hits {                    // [SearchFileResult], sorted by path
    for match in file.matches {       // [SearchMatch]
        print("\(file.url.lastPathComponent):\(match.line): \(match.lineText)")
    }
}

// Track recently-opened files and folders.
RecentItems.addFile(fileURL)
RecentItems.addFolder(folderURL)
let recent = RecentItems.files        // [URL], newest first, missing paths dropped
RecentItems.clearAll()
RecentItems.defaults = UserDefaults(suiteName: "my.app.tests")!  // a test run's own store

// Watch a directory for changes. The stream starts immediately; events arrive
// batched every `debounceDuration` (default 0.1 s), on no particular queue.
let watcher = DirectoryEventStream(directory: projectURL.path) { events in
    for event in events {
        print(event.eventType, event.path)   // e.g. itemModified /path/to/file
    }
}
watcher.cancel()   // thread-safe, idempotent; also runs on deinit

// Rewrite a user's file in its own bytes: the encoding it was read in (UTF-8, Windows-1252, Latin-1, UTF-16
// behind its mark), its permission bits, group and extended attributes; a symbolic link is
// followed to its target. A text the encoding cannot hold is nil — ask, never switch silently.
if let file = TextFileContents(contentsOf: url), let bytes = file.data(for: newText) {
    try FileRewrite.write(bytes, to: url)        // FileRewriteError: a dangling link, a read-only file
    if file.decodedByFallback { /* "Windows-1252 (assumed)": the bytes were not UTF-8 */ }
}

// Keep versions on save (VS Code's rules), and bound the whole store now and then.
let history = LocalHistory(root: appSupport.appendingPathComponent("History"))
try history.record(bytes, for: url)                      // LocalHistorySource.saved
try history.record(diskBytes, for: url, source: .overwritten)
try history.move(from: oldURL, to: newURL)               // a rename keeps its versions
history.trimToTotalSize()                                 // oldest first, across files (256 MB)
history.entries(for: url).last?.kind                      // .saved, .agent, .changedOnDisk, .overwritten, .previous

// Keep what another writer (an agent, a formatter) changed, read from disk OFF the main thread:
// at most `limit` files per call in path order; directories, pipes, binaries, files over the
// ceiling and unchanged bytes are skipped. A file with no versions yet asks `previous` (once, for
// all such files) what it held before, kept first as `.previous` so the first change has a "before".
let outcome = history.recordFromDisk(changedURLs, source: .agent, limit: 200) { firstSeen in
    cleanBuffersOrCommittedBlobs(firstSeen)              // [URL: Data]
}
outcome.recorded; outcome.previousKept; outcome.skipped; outcome.unexamined

// Or hand over a whole batch of outside changes: `.git` and ignored paths are left out (git is asked
// now about brand-new files), and a first sighting's "before" comes from `previous`, else HEAD.
var waiting = LocalHistoryDiskBatch(paths: changedPaths, source: .agent, previous: cleanBuffers,
                                    ignoreRoots: openedFolders, repoRoots: repositories)
waiting.merge(laterBatch)                                // the earlier "before" wins
let kept = history.recordDiskBatch(waiting)

// Reuse the shared noise-directory set in your own scanners.
if SkippedDirs.names.contains(url.lastPathComponent) { /* skip it */ }

// Override it — this project keeps real sources in dist/, so stop hiding them.
SkippedDirs.names = SkippedDirs.defaultNames.subtracting(["dist"])
SkippedDirs.resetToDefault()   // back to the shipped list

// Ask about single URLs without walking: a file tree dimming rows, an index enumerating
// on its own. Inside a checkout git itself answers; a plain folder's ignore files are parsed.
let matcher = IgnoreMatcher(root: projectURL)
matcher.isIgnored(url: projectURL.appendingPathComponent("build/out.o"), isDirectory: false)
// …and why: IgnoreReason(source: ".gitignore", line: 3, pattern: "build/"). One git process, so ask on demand.
matcher.reason(url: projectURL.appendingPathComponent("build/out.o"), isDirectory: false)

// A checkout nested inside the project is its own git root once you name it: everything
// beneath it is judged by its own .gitignore, as `git check-ignore` run there would.
matcher.setNestedRoots([projectURL.appendingPathComponent("vendor/lib")])   // or IgnoreMatcher(root:nestedRoots:)
IgnoreRulesCache.warm(matcher.nestedRoots)   // optional: load their rules before the first question

// One matcher per root, shared by every scanner. `matcher(for:onReady:)` never waits: nil
// until the rules are loaded off-main, then `onReady` runs on the main queue.
let shared = IgnoreMatcherCache.shared.matcher(for: projectURL)
IgnoreMatcherCache.shared.noteChanged(under: projectURL) { /* an ignore file changed: rescan */ }

// An "open this file at this line" link for your app's URL scheme. A command-line wrapper can send
// the argument as typed (made absolute); `resolve` splits a trailing :line:col only when the literal
// path is not a file. Links reach the app from anywhere, so only absolute paths to FILES resolve.
let link = FileLocationLink.url(scheme: "myapp", path: "/p/src/a.ts", line: 42)
if let ref = FileLocationLink.reference(from: incomingURL, scheme: "myapp"),
   let target = FileLocationLink.resolve(ref, fileExists: { path in
       var isDir: ObjCBool = false
       return FileManager.default.fileExists(atPath: path, isDirectory: &isDir) && !isDir.boolValue
   }) {
    open(target.path, line: target.line)
}

// "Compare these two files": `scheme://diff?old=/a&new=/b`. Both sides absolute; check each is a file.
let diffLink = FileComparisonLink.url(scheme: "myapp", old: "/p/a.txt", new: "/p/b.txt")
if let (old, new) = FileComparisonLink.paths(from: incomingURL, scheme: "myapp") { compare(old, new) }

// `--wait`: the wrapper makes an empty marker in `getconf DARWIN_USER_TEMP_DIR`, adds `&wait=<path>`
// to its link and blocks while the marker exists. The app deletes it once the file is closed.
var waits = WaitingFiles()
if let marker = WaitMarker.marker(in: incomingURL, directory: NSTemporaryDirectory(), prefix: "myapp-wait.") {
    waits.add(file: openedRealPath, marker: marker)
}
// …whenever a tab closes:
for marker in waits.settle(open: realPathsOfOpenTabs) { WaitMarker.release(marker) }

// A search that streams: the first file at once, then batches, then exactly one final batch.
ProjectSearch.stream(query: "TODO", roots: [root], caseSensitive: false, regex: false, isCancelled: { cancelled }) { batch, final in
    DispatchQueue.main.async { show(batch); if final { done() } }
}

// Excerpts: two lines of context around each match, overlapping windows merged.
let runs = ExcerptWindows.runs(around: [12, 14, 80], context: 2, lineCount: lines.count)   // [10...16, 78...82]

// A file of any size: open at once, find the lines in the background, read only what is shown.
let file = LargeTextFile(url: logURL)!
file.scanLines { progress in label.stringValue = "\(progress.lineCount) lines" }   // on the main queue
let line = file.text(ofLine: 1_000_000)
// Search it without holding the matches: the next from a place, its place among them all.
let matcher = LargeTextMatcher(text: "status=5\\d\\d", caseSensitive: true, isRegex: true, encoding: file.encoding)!
let next = LargeTextSearch.next(matcher, in: file, from: caretByte)          // wraps at the end
let count = LargeTextSearch.count(matcher, in: file)                         // off the main thread
let place = count.flatMap { c in next.flatMap { LargeTextSearch.index(of: $0, in: c, matcher, file: file) } }

// Duplicating: Finder's next free name.
let copy = FileNaming.copyDestination(for: url)     // "a copy.txt", then "a copy 2.txt", …
```

```swift
import LogReader

// A log read as entries, then filtered (scan runs in the background; `update` on the main queue).
let index = LogIndex(url: URL(fileURLWithPath: "/var/log/app.log"))!
index.scan { summary in print(summary.entryCount, summary.levelCounts) }
let errors = index.matching(LogFilter(levels: [.error, .fatal], showsUnleveled: false, text: "timeout"))
```

## Notes

- `ProjectSearch.search` and `FileTree.ascii` are **synchronous** and do blocking file I/O — keep them off the main queue for large projects.
- Search caps: files over 2 MB are skipped, at most 200 matches per file and 5,000 in total.
- Two global switches shape the search walk, both meant to be set once at start-up from the host's preferences: `ProjectSearch.respectIgnoreFiles` (default on — `.gitignore` / `.ignore` / `.rgignore` / `.fdignore`, as ripgrep and fd) and `ProjectSearch.includeHiddenFiles` (default off — dot-files and dot-directories, ripgrep's `--hidden`). The name skip list applies on top of both.
- `IgnoreMatcher` without nested roots sees a nested checkout the way `git ls-files` reports it: one untracked directory, nothing beneath it ignored. Name the checkouts and each answers from its own rules; an outer `.gitignore` never reaches inside one (git's rule), while the `.ignore` stack flows down through it (ripgrep's). The search walk (`ProjectSearch`) still answers from the opened root alone.
- `SkippedDirs.names` is global mutable state read by both scanners. Set it once during start-up rather than mutating it concurrently with a walk; `FileTree.ascii` snapshots it per render.
- `DirectoryEventStream` callbacks may arrive on an unpredictable dispatch queue; hop to the main queue before touching UI. Unrecognized or coalesced FSEvents flags are surfaced as `.changeInDirectory` rather than dropped.
- `RecentItems` persists to `RecentItems.defaults`, `UserDefaults.standard` unless set (caps: 15 files, 5 folders). Set a scratch suite in tests so they never write the person's list.

## For agents

Read `CONTRIBUTING.md` first: the folder layout and the PR rules. `swift test` is the whole
check, and a new test must fail before the change it covers. `AGENTS.md` carries a
module map (`CLAUDE.md` imports it).

## License

MIT — see [LICENSE](LICENSE).

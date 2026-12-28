//
//  DocumentImagesTests.swift
//  FileToolsTests
//
//  Where a document's images are put, and how it links them.
//
//  Created by David Sherlock on 12/28/26.
//  Copyright © 2026 ArrayPress Limited. MIT licence.
//

import XCTest
@testable import FileTools

/// `DocumentImages`, on real folders: a project with `docs/guide.md`, and an outside folder.
final class DocumentImagesTests: XCTestCase {
    private var root: URL!, project: URL!, outside: URL!, document: URL!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("images-\(UUID().uuidString.prefix(8))")
        project = root.appendingPathComponent("project")
        outside = root.appendingPathComponent("desktop")
        for folder in ["project/docs", "project/assets", "desktop"] {
            try FileManager.default.createDirectory(at: root.appendingPathComponent(folder), withIntermediateDirectories: true)
        }
        document = project.appendingPathComponent("docs/guide.md")
        try Data("# Guide".utf8).write(to: document)
    }

    override func tearDown() { try? FileManager.default.removeItem(at: root) }

    private func image(_ url: URL, _ bytes: String = "image") throws -> URL { try Data(bytes.utf8).write(to: url); return url }
    private var inDocs: [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: project.appendingPathComponent("docs").path)) ?? []).sorted()
    }

    func testAnImageInTheProjectIsLinkedWhereItIs() throws {
        let logo = try image(project.appendingPathComponent("assets/logo.png"))
        XCTAssertEqual(try DocumentImages.place(logo, for: document, project: project), logo)
        XCTAssertEqual(DocumentImages.path(to: logo, from: document), "../assets/logo.png")
        XCTAssertEqual(inDocs, ["guide.md"], "nothing copied")
    }

    func testWithNoProjectAnImageUnderTheDocumentsFolderIsLinkedWhereItIs() throws {
        let folder = project.appendingPathComponent("docs/images")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let shot = try image(folder.appendingPathComponent("shot.png"))
        XCTAssertEqual(try DocumentImages.place(shot, for: document, project: nil), shot)
        XCTAssertEqual(DocumentImages.path(to: shot, from: document), "images/shot.png")
        XCTAssertEqual(inDocs, ["guide.md", "images"], "nothing copied")
    }

    func testAnImageFromOutsideIsCopiedBesideTheDocument() throws {
        let shot = try image(outside.appendingPathComponent("shot.png"))
        let placed = try DocumentImages.place(shot, for: document, project: project)
        XCTAssertEqual(DocumentImages.path(to: placed, from: document), "shot.png")
        XCTAssertEqual(try Data(contentsOf: placed), Data("image".utf8))
        XCTAssertTrue(FileManager.default.fileExists(atPath: shot.path), "a copy, not a move")
    }

    func testTheSameImageTwiceIsOneCopyAndAnotherOfItsNameIsNumbered() throws {
        let shot = try image(outside.appendingPathComponent("shot.png"))
        let first = try DocumentImages.place(shot, for: document, project: project)
        XCTAssertEqual(try DocumentImages.place(shot, for: document, project: project), first)
        _ = try image(shot, "another picture")
        let other = try DocumentImages.place(shot, for: document, project: project)
        XCTAssertEqual(other.lastPathComponent, "shot-2.png")
        XCTAssertEqual(try Data(contentsOf: first), Data("image".utf8), "the first is not overwritten")
        XCTAssertEqual(inDocs, ["guide.md", "shot-2.png", "shot.png"])
    }

    /// A document outside the open project must not link into it: the project's image is copied.
    func testADocumentOutsideTheProjectTakesACopy() throws {
        let logo = try image(project.appendingPathComponent("assets/logo.png"))
        let note = outside.appendingPathComponent("note.md")
        let placed = try DocumentImages.place(logo, for: note, project: project)
        XCTAssertEqual(DocumentImages.path(to: placed, from: note), "logo.png")
    }

    func testWithNoProjectTheDocumentsFolderIsEnough() throws {
        let near = try image(project.appendingPathComponent("docs/near.png"))
        XCTAssertEqual(try DocumentImages.place(near, for: document, project: nil), near)
        let far = try image(project.appendingPathComponent("assets/far.png"))
        XCTAssertEqual(try DocumentImages.place(far, for: document, project: nil).lastPathComponent, "far.png")
        XCTAssertEqual(inDocs, ["far.png", "guide.md", "near.png"])
    }

    /// The project opened through a link: the same folder under two spellings is still one folder.
    func testAProjectOpenedThroughALinkIsStillTheProject() throws {
        let logo = try image(project.appendingPathComponent("assets/logo.png"))
        let link = root.appendingPathComponent("link")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: project)
        let linked = link.appendingPathComponent("docs/guide.md")
        XCTAssertEqual(try DocumentImages.place(logo, for: linked, project: link), logo)
        XCTAssertEqual(DocumentImages.path(to: logo, from: linked), "../assets/logo.png")
    }

    func testSavedBytesNeverOverwrite() throws {
        let names = try (0..<3).map {
            try DocumentImages.save(Data([UInt8($0)]), named: "image", pathExtension: "png", for: document).lastPathComponent
        }
        XCTAssertEqual(names, ["image.png", "image-2.png", "image-3.png"])
        XCTAssertEqual(try Data(contentsOf: project.appendingPathComponent("docs/image.png")), Data([0]))
    }

    /// A document that keeps its pictures in `img` or `images` gets the new ones there.
    func testANewImageGoesToTheDocumentsImageFolder() throws {
        let docs = project.appendingPathComponent("docs")
        try Data().write(to: docs.appendingPathComponent("img"))
        XCTAssertEqual(DocumentImages.folder(for: document).lastPathComponent, "docs", "a file named img is no folder")
        try FileManager.default.removeItem(at: docs.appendingPathComponent("img"))
        for name in ["images", "img"] {
            try FileManager.default.createDirectory(at: docs.appendingPathComponent(name), withIntermediateDirectories: true)
            let pasted = try DocumentImages.save(Data([1]), named: "image", pathExtension: "png", for: document)
            XCTAssertEqual(DocumentImages.path(to: pasted, from: document), "\(name)/image.png")
            let shot = try image(outside.appendingPathComponent("shot.png"))
            let placed = try DocumentImages.place(shot, for: document, project: project)
            XCTAssertEqual(DocumentImages.path(to: placed, from: document), "\(name)/shot.png")
            XCTAssertEqual(try DocumentImages.place(shot, for: document, project: project), placed, "the same image is one copy")
        }
        XCTAssertEqual(inDocs, ["guide.md", "images", "img"], "nothing beside the document")
    }

    func testAFolderThatCannotBeWrittenThrows() throws {
        let gone = root.appendingPathComponent("gone/note.md")
        XCTAssertThrowsError(try DocumentImages.save(Data([1]), named: "image", pathExtension: "png", for: gone))
    }
}

//
//  DocumentImages.swift
//  FileTools
//
//  Where an image a document embeds lives: where it is when the project holds it, else a copy beside the document.
//
//  Created by David Sherlock on 12/28/26.
//  Copyright © 2026 ArrayPress Limited. MIT licence.
//

import Foundation
import FoundationExtensions

/// Places the images a document embeds, so its relative links keep working when the project moves or is
/// shared. An image the project already holds is linked where it is; one from outside (the Desktop, a
/// download, the clipboard) is written beside the document. Nothing already there is ever overwritten.
public enum DocumentImages {
    /// The file `document` should link for `image`: `image` itself when it is in the document's folder or
    /// in the `project` that holds the document, else a copy beside the document. A copy already there
    /// with the same name and bytes is used again.
    public static func place(_ image: URL, for document: URL, project: URL?) throws -> URL {
        let folder = document.deletingLastPathComponent()
        let source = resolved(image)
        if source.isInside(resolved(folder)) { return image }
        if let project = project.map(resolved), resolved(folder).isInside(project), source.isInside(project) { return image }
        let wanted = folder.appendingPathComponent(image.lastPathComponent)
        if FileManager.default.contentsEqual(atPath: source.path, andPath: wanted.path) { return wanted }
        let copy = free(image.deletingPathExtension().lastPathComponent, image.pathExtension, in: folder)
        try FileManager.default.copyItem(at: source, to: copy)
        return copy
    }

    /// Writes image `data` beside `document` as `name.ext`, else `name-2.ext`, `name-3.ext`, ….
    public static func save(_ data: Data, named name: String, pathExtension: String, for document: URL) throws -> URL {
        let url = free(name, pathExtension, in: document.deletingLastPathComponent())
        try data.write(to: url, options: .withoutOverwriting)
        return url
    }

    /// `file`'s path as `document` links it: relative to the document's folder, `../` for each folder up.
    /// Both are read with their links resolved, as opening the path would.
    public static func path(to file: URL, from document: URL) -> String {
        let from = resolved(document.deletingLastPathComponent()).pathComponents
        let to = resolved(file).pathComponents
        let shared = zip(from, to).prefix { $0 == $1 }.count
        return (Array(repeating: "..", count: from.count - shared) + to[shared...]).joined(separator: "/")
    }

    /// The first free name, counted with a dash: a space in an address has to be encoded.
    private static func free(_ name: String, _ pathExtension: String, in folder: URL) -> URL {
        folder.appendingPathComponent(FileNaming.availableName(name, pathExtension: pathExtension, in: folder, separator: "-"))
    }

    private static func resolved(_ url: URL) -> URL { url.realPath.map { URL(fileURLWithPath: $0) } ?? url.standardizedFileURL }
}

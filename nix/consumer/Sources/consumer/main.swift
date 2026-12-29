import Foundation
import SwiftExif

let result = try Image.parse(at: URL(fileURLWithPath: CommandLine.arguments[1]))
guard !result.exif.isEmpty else { fatalError("no EXIF read") }

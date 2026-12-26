// Turns the face model into the form macOS runs. Apple's own tool for this comes only with Xcode.
import CoreML
let a = CommandLine.arguments, out = URL(fileURLWithPath: a[2])
let made = try MLModel.compileModel(at: URL(fileURLWithPath: a[1]))
try? FileManager.default.removeItem(at: out); try FileManager.default.moveItem(at: made, to: out)

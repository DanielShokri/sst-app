import ArgumentParser
import Foundation
import ParrotCore

// Developer benchmark for Parrot. Not part of Parrot.app.

/// `parrot-bench capture` times the microphone.
struct Bench: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "parrot-bench",
        abstract: "Measure microphone capture latency.",
        subcommands: [BenchCapture.self],
        defaultSubcommand: BenchCapture.self
    )
}

/// Press-to-first-sample of the default input (#52).
struct BenchCapture: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "capture",
        abstract: "Time press-to-first-sample on the default input, cold and warm.",
        discussion: """
            Opens and closes the default input the way a dictation does and \
            prints the median and p90, in milliseconds, of the time from the \
            press to the first captured sample, cold (after --idle seconds \
            without capture) and warm (--gap seconds after the last). It also \
            checks between presses that the input is not running. Speak or \
            not; no audio is kept.
            """
    )

    @Option(name: .long, help: "Rounds: one cold and one warm capture each.") var runs: Int = 5

    @Option(name: .long, help: "Seconds without capture before each cold capture.") var idle: Double = 300

    @Option(name: .long, help: "Seconds between a cold capture and the warm one.") var gap: Double = 2

    @Option(name: .long, help: "Seconds to hold each capture after its first buffer.") var hold: Double = 0.5

    @Option(
        name: .long,
        help: "Capture mode: \(CaptureMode.allCases.map(\.rawValue).joined(separator: ", ")).",
        transform: parseCaptureMode
    )
    var mode: CaptureMode = .standard

    @Flag(name: .long, help: "Write the last capture to ~/Library/Caches/parrot/last-capture.wav.") var dumpWav: Bool = false

    func run() throws {
        try exiting {
            try CaptureBench.run(CaptureBenchOptions(runs: runs, idle: idle, gap: gap, hold: hold, mode: mode, dumpWav: dumpWav))
        }
    }
}

/// `--mode`: a `CaptureMode` by name.
private func parseCaptureMode(_ raw: String) throws -> CaptureMode {
    guard let mode = CaptureMode(rawValue: raw) else {
        throw ValidationError("expected one of: \(CaptureMode.allCases.map(\.rawValue).joined(separator: ", "))")
    }
    return mode
}

/// Maps ParrotCore's `SilentExit` to an exit code. Any other error reaches
/// ArgumentParser, which prints it and exits nonzero.
private func exiting(_ body: () throws -> Void) throws {
    do {
        try body()
    } catch let exit as SilentExit {
        throw ExitCode(exit.code)
    }
}

Bench.main()

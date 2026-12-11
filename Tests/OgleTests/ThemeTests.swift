import AppKit
import XCTest
@testable import Ogle

@MainActor
final class ThemeTests: XCTestCase {
    func testTheUsersThemesFollowTheBundledOnesAndReplaceThoseOfTheSameName() throws {
        let resources = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appending(path: "Resources")
        let folder = FileManager.default.temporaryDirectory.appending(path: "ogle-themes-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: folder) }
        for name in ["Solarized.css", "GitHub.css", "mine.css", "notes.txt", ".#mine.css"] {
            try "".write(to: folder.appending(path: name), atomically: true, encoding: .utf8)
        }

        let themes = try Theme.all(resources: resources, userFolder: folder)

        XCTAssertEqual(
            [themes.bundled.map(\.name), themes.user.map(\.name)],
            [
                ["Atom One", "Catppuccin", "Dracula", "Gruvbox", "Monokai", "Mustang", "Nord", "Rosé Pine", "Sepia", "Tokyo Night"],
                ["GitHub", "mine", "Solarized"],
            ])
    }

    func testAThemeColorsThePageItsDiagramsAndTheStatusBar() throws {
        let window = try makeLightWindow()

        window.controller.lightTheme = window.bundledTheme("Dracula")
        let expected = ["rgb(255, 251, 235)", "rgb(255, 251, 235)", "rgb(99, 93, 69)", "#fffbeb"]
        let colors = { try window.pageColors() + [window.statusBarBackground()] }
        _ = try? window.wait("the theme to apply", timeout: 5) { try colors() == expected }

        XCTAssertEqual(try colors(), expected)
    }

    func testADarkOnlyThemeHasTheWindowDarkUntilAnotherIsChosen() throws {
        let window = try makeLightWindow()

        let state = { try [window.appearance(), window.statusBarBackground()] + window.pageColors() }
        let expected = [
            [NSAppearance.Name.darkAqua.rawValue, "#202020", "rgb(32, 32, 32)", "rgb(45, 45, 45)", "rgb(147, 147, 149)"],
            [NSAppearance.Name.aqua.rawValue, "#ffffff", "rgb(255, 255, 255)", "rgb(255, 255, 255)", "rgb(89, 99, 110)"],
        ]

        window.controller.lightTheme = window.bundledTheme("Mustang")
        _ = try? window.wait("the theme to apply", timeout: 5) { try state() == expected[0] }
        let mustang = try state()
        window.controller.lightTheme = .github
        _ = try? window.wait("GitHub's look", timeout: 5) { try state() == expected[1] }

        XCTAssertEqual([mustang, try state()], expected)
    }

    func testChoosingTheThemeAgainShowsTheChangesToItsFile() throws {
        let window = try makeLightWindow()
        let file = window.url.deletingLastPathComponent().appending(path: "mine.css")
        let theme = Theme(name: "mine", url: file)
        let background = { try window.pageColors()[0] }

        try ".markdown-body { --bgColor-default: #ff0000; }".write(to: file, atomically: true, encoding: .utf8)
        window.controller.lightTheme = theme
        _ = try? window.wait("the theme", timeout: 5) { try background() == "rgb(255, 0, 0)" }
        let before = try background()
        try ".markdown-body { --bgColor-default: #0000ff; }".write(to: file, atomically: true, encoding: .utf8)
        window.controller.lightTheme = theme
        _ = try? window.wait("the changed theme", timeout: 5) { try background() == "rgb(0, 0, 255)" }

        XCTAssertEqual([before, try background()], ["rgb(255, 0, 0)", "rgb(0, 0, 255)"])
    }

    func testAThemeThatFailsToLoadLeavesGitHubsLookEverywhere() throws {
        let window = try makeLightWindow()
        let state = { try [window.appearance(), window.statusBarBackground(), window.pageColors()[0]] }
        let github = [NSAppearance.Name.aqua.rawValue, "#ffffff", "rgb(255, 255, 255)"]
        window.controller.lightTheme = window.bundledTheme("Mustang")
        _ = try? window.wait("the theme", timeout: 5) { try state()[2] == "rgb(32, 32, 32)" }

        // As the app does, which then shows an alert.
        let missing = window.url.deletingLastPathComponent().appending(path: "missing.css").absoluteString
        XCTAssertThrowsError(try window.script("await ogle.setTheme(href)", ["href": missing]))
        _ = try? window.wait("GitHub's look", timeout: 5) { try state() == github }

        XCTAssertEqual(try state(), github)
    }

    func testTheDarkThemeShowsWhileMacOSIsInDarkMode() throws {
        let window = try makeLightWindow()
        let alucard = "rgb(255, 251, 235)"
        let mustang = "rgb(32, 32, 32)"
        let background = { try window.pageColors()[0] }

        window.controller.lightTheme = window.bundledTheme("Dracula")
        window.controller.darkTheme = window.bundledTheme("Mustang")
        _ = try? window.wait("the light theme", timeout: 5) { try background() == alucard }
        let light = try background()
        NSApplication.shared.appearance = NSAppearance(named: .darkAqua)
        _ = try? window.wait("the dark theme", timeout: 5) { try background() == mustang }
        let dark = try background()
        NSApplication.shared.appearance = NSAppearance(named: .aqua)
        _ = try? window.wait("the light theme again", timeout: 5) { try background() == alucard }

        XCTAssertEqual([light, dark, try background()], [alucard, mustang, alucard])
    }

    func testLabelsOnFillsTheAuthorChoseStayReadable() throws {
        let window = try makeLightWindow()
        let url = window.url.deletingLastPathComponent().appending(path: "filled.md")
        let diagram = "flowchart LR\n  A[Filled] --> B[Plain]\n  classDef light fill:#fff3cd\n  class A light"
        let svgText = "---\nconfig:\n  htmlLabels: false\n---\n" + diagram
        try "```mermaid\n\(diagram)\n```\n\n```mermaid\n\(svgText)\n```\n".write(to: url, atomically: true, encoding: .utf8)
        window.controller.open(url)

        window.controller.lightTheme = window.bundledTheme("Mustang")
        // The labels of the first diagram, in HTML, then those of the second, in SVG text.
        let expected = ["rgb(32, 32, 32)", "rgb(226, 226, 229)", "rgb(32, 32, 32)", "rgb(226, 226, 229)"]
        let colors = {
            try window.script("""
                return [...document.querySelectorAll(".mermaid-diagram")].flatMap((diagram) => ["Filled", "Plain"].map((text) => {
                  const label = [...diagram.querySelectorAll(".node *")].findLast((element) => element.textContent.trim() === text);
                  return label ? getComputedStyle(label)[label instanceof SVGElement ? "fill" : "color"] : "none";
                }));
                """) as! [String]
        }
        _ = try? window.wait("the diagram in the theme", timeout: 5) { try colors() == expected }

        XCTAssertEqual(try colors(), expected)
    }

    /// A window in light mode, whatever the system's is.
    private func makeLightWindow() throws -> TestWindow {
        let appearance = NSApplication.shared.appearance
        NSApplication.shared.appearance = NSAppearance(named: .aqua)
        addTeardownBlock { @MainActor in NSApplication.shared.appearance = appearance }
        let window = try TestWindow(kind: .text)
        addTeardownBlock { @MainActor in window.close() }
        return window
    }
}

private extension TestWindow {
    func bundledTheme(_ name: String) -> Theme {
        Theme(name: name, url: controller.resources.appending(path: "web/themes/\(name).css"))
    }

    /// The page's background, the fill of the diagram's first node, and the color of its first
    /// edge.
    func pageColors() throws -> [String] {
        try script("""
            const node = getComputedStyle(document.querySelector(".mermaid-figure .node rect"));
            const edge = getComputedStyle(document.querySelector(".mermaid-figure .flowchart-link"));
            return [getComputedStyle(document.body).backgroundColor, node.fill, edge.stroke];
            """) as! [String]
    }

    func statusBarBackground() -> String {
        func statusBar(in view: NSView) -> StatusBarView? {
            view as? StatusBarView ?? view.subviews.lazy.compactMap(statusBar).first
        }
        let color = statusBar(in: controller.window!.contentView!)!.background.usingColorSpace(.sRGB)!
        return String(
            format: "#%02x%02x%02x", Int((color.redComponent * 255).rounded()), Int((color.greenComponent * 255).rounded()),
            Int((color.blueComponent * 255).rounded()))
    }

    func appearance() -> String {
        controller.window!.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua])!.rawValue
    }
}

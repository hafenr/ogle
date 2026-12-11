import AppKit

/// Ogle › Settings…: which editor the editor pane runs, and the preview's themes in light and
/// dark mode.
@MainActor
final class SettingsWindowController: NSWindowController, NSMenuDelegate {
    static let lightThemeKey = "lightTheme"
    static let darkThemeKey = "darkTheme"

    let editorPopUp = NSPopUpButton(frame: .zero, pullsDown: false)
    let lightThemePopUp = NSPopUpButton(frame: .zero, pullsDown: false)
    let darkThemePopUp = NSPopUpButton(frame: .zero, pullsDown: false)
    private let mainWindow: MainWindowController

    init(mainWindow: MainWindowController) {
        self.mainWindow = mainWindow
        let window = NSWindow(contentRect: .zero, styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.title = "Settings"
        super.init(window: window)

        for kind in EditorViewController.Kind.allCases {
            editorPopUp.addItem(withTitle: kind.title)
            editorPopUp.lastItem!.representedObject = kind.rawValue
        }
        editorPopUp.target = self
        editorPopUp.action = #selector(chooseEditor(_:))
        let editorNote = Self.note("Neovim runs with your own configuration. The text editor edits as other Mac apps do.")

        for popUp in [lightThemePopUp, darkThemePopUp] {
            popUp.target = self
            popUp.action = #selector(chooseTheme(_:))
            // Lists the themes folder each time it opens, so that new files show up.
            popUp.menu!.delegate = self
        }
        let folder = (Theme.userFolder.path as NSString).abbreviatingWithTildeInPath
        let themeNote = Self.note(
            "One for each of macOS's light and dark modes. Add your own as CSS files in\n\(folder). Choosing one again shows its changes.")
        let folderButton = NSButton(title: "Show Themes Folder", target: self, action: #selector(showThemesFolder(_:)))

        let grid = NSGridView(views: [
            [NSTextField(labelWithString: "Editor:"), editorPopUp],
            [NSGridCell.emptyContentView, editorNote],
            [NSTextField(labelWithString: "Light theme:"), lightThemePopUp],
            [NSTextField(labelWithString: "Dark theme:"), darkThemePopUp],
            [NSGridCell.emptyContentView, themeNote],
            [NSGridCell.emptyContentView, folderButton],
        ])
        grid.column(at: 0).xPlacement = .trailing
        grid.rowAlignment = .firstBaseline
        grid.row(at: 2).topPadding = 12
        grid.translatesAutoresizingMaskIntoConstraints = false
        let content = NSView()
        content.addSubview(grid)
        NSLayoutConstraint.activate([
            grid.topAnchor.constraint(equalTo: content.topAnchor, constant: 20),
            grid.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -20),
            grid.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 20),
            grid.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -20),
        ])
        window.contentView = content
        window.setContentSize(content.fittingSize)
        window.center()
        showEditorKind()
        listThemes()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    private static func note(_ text: String) -> NSTextField {
        let note = NSTextField(wrappingLabelWithString: text)
        note.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        note.textColor = .secondaryLabelColor
        note.preferredMaxLayoutWidth = 260
        return note
    }

    override func showWindow(_ sender: Any?) {
        showEditorKind()
        listThemes()
        super.showWindow(sender)
    }

    @objc private func chooseEditor(_ sender: NSPopUpButton) {
        mainWindow.switchEditor(to: EditorViewController.Kind(rawValue: sender.selectedItem!.representedObject as! String)!)
        showEditorKind()
    }

    /// Selects the editor's kind, also after a switch was cancelled.
    private func showEditorKind() {
        editorPopUp.selectItem(at: editorPopUp.indexOfItem(withRepresentedObject: mainWindow.editor.kind.rawValue))
    }

    @objc private func chooseTheme(_ sender: NSPopUpButton) {
        let theme = sender.selectedItem!.representedObject as! Theme
        if sender === lightThemePopUp {
            mainWindow.lightTheme = theme
            UserDefaults.standard.set(theme.name, forKey: Self.lightThemeKey)
        } else {
            mainWindow.darkTheme = theme
            UserDefaults.standard.set(theme.name, forKey: Self.darkThemeKey)
        }
    }

    @objc private func showThemesFolder(_ sender: Any?) {
        do {
            try FileManager.default.createDirectory(at: Theme.userFolder, withIntermediateDirectories: true)
        } catch {
            presentError(error)
            return
        }
        NSWorkspace.shared.open(Theme.userFolder)
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        listThemes()
    }

    /// Lists the bundled themes, then the user's, in both menus, and selects the chosen ones.
    private func listThemes() {
        let themes: (bundled: [Theme], user: [Theme])
        do {
            themes = try Theme.all(resources: mainWindow.resources)
        } catch {
            presentError(error)
            return
        }
        for (popUp, chosen) in [(lightThemePopUp, mainWindow.lightTheme), (darkThemePopUp, mainWindow.darkTheme)] {
            let menu = popUp.menu!
            menu.removeAllItems()
            // A chosen theme whose file is gone still shows, as what the preview has.
            if !(themes.bundled + themes.user).contains(where: { $0.name == chosen.name }) {
                menu.addItem(withTitle: "\(chosen.name) (gone)", action: nil, keyEquivalent: "").representedObject = chosen
            }
            for group in [themes.bundled, themes.user] where !group.isEmpty {
                if menu.numberOfItems > 0 { menu.addItem(.separator()) }
                for theme in group {
                    menu.addItem(withTitle: theme.name, action: nil, keyEquivalent: "").representedObject = theme
                }
            }
            popUp.select(menu.items.first { ($0.representedObject as? Theme)?.name == chosen.name })
        }
    }
}

import SwiftUI

@main
struct AvatarMintApp: App {
    @State private var studio = Studio()

    var body: some Scene {
        Window("Avatar Mint", id: "main") {
            ContentView(studio: studio)
                .frame(minWidth: 860, minHeight: 560)
        }
        .defaultSize(width: 1180, height: 780)
        .commands {
            CommandGroup(replacing: .newItem) {}
            CommandGroup(after: .saveItem) {
                Button("Export PNG…") { studio.export() }
                    .keyboardShortcut("s")
            }
            CommandGroup(after: .pasteboard) {
                Button("Copy Image") { studio.copyImage() }
                    .keyboardShortcut("c", modifiers: [.command, .shift])
            }
            CommandMenu("Avatar") {
                Button("Shuffle") { studio.shuffle() }
                    .keyboardShortcut("r")
                Toggle("Circle Preview", isOn: $studio.circleCrop)
                    .keyboardShortcut("k")
                Toggle("Fit to Circle", isOn: $studio.fitCircle)
                Divider()
                ForEach(Array(Style.allCases.enumerated()), id: \.element) { i, style in
                    if i < 9 {
                        Button(style.name) { studio.style = style }
                            .keyboardShortcut(KeyEquivalent(Character("\(i + 1)")), modifiers: .command)
                    } else {
                        Button(style.name) { studio.style = style }
                    }
                }
            }
        }
    }
}

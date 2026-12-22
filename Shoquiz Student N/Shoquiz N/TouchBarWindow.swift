//
//  TouchBarWindow.swift
//  Shoquiz N
//
//

import SwiftUI
import AppKit

struct TouchBarWindow<Content: View>: NSViewControllerRepresentable {
    let content: Content

    func makeNSViewController(context: Context) -> NSHostingController<Content> {
        let host = NSHostingController(rootView: content)

        DispatchQueue.main.async {
            host.view.window?.makeFirstResponder(host)
        }

        return host
    }

    func updateNSViewController(_ controller: NSHostingController<Content>, context: Context) {
        controller.rootView = content
        DispatchQueue.main.async {
            controller.view.window?.makeFirstResponder(controller)
        }
    }
}

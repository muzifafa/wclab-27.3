// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 huamidev
import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// 自签名安装时 SwiftUI 的 fileImporter 点文件没反应，改用 UIKit 选择器并以副本方式打开，
/// 系统把文件拷进 App 自己的 tmp，不依赖安全作用域授权。
struct DocumentPicker: UIViewControllerRepresentable {
    let types: [UTType]
    var asCopy: Bool = true
    let onPick: (URL) -> Void

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: types, asCopy: asCopy)
        picker.allowsMultipleSelection = false
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIDocumentPickerViewController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(onPick: onPick) }

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        let onPick: (URL) -> Void

        init(onPick: @escaping (URL) -> Void) { self.onPick = onPick }

        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            if let url = urls.first { onPick(url) }
        }
    }
}

extension View {
    func documentPicker(isPresented: Binding<Bool>, types: [UTType], asCopy: Bool = true, onPick: @escaping (URL) -> Void) -> some View {
        // Folder picks (asCopy false) go through direct UIKit presentation;
        // the SwiftUI-sheet embedding leaves Open dead under some signers.
        Group {
            if asCopy {
                sheet(isPresented: isPresented) {
                    DocumentPicker(types: types, asCopy: asCopy, onPick: onPick)
                        .ignoresSafeArea()
                }
            } else {
                onChange(of: isPresented.wrappedValue) { _, shown in
                    if shown {
                        isPresented.wrappedValue = false
                        WCLabFolderPickerPresenter.shared.present(onPick: onPick)
                    }
                }
            }
        }
    }
}

/// Direct UIKit presentation (WQ Files route): embedding the folder picker
/// in a SwiftUI sheet makes its Open button dead under some signing tools.
final class WCLabFolderPickerPresenter: NSObject, UIDocumentPickerDelegate {
    static let shared = WCLabFolderPickerPresenter()
    private var onPick: ((URL) -> Void)?
    func present(onPick: @escaping (URL) -> Void) {
        self.onPick = onPick
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.folder], asCopy: false)
        picker.delegate = self
        picker.allowsMultipleSelection = false
        picker.modalPresentationStyle = .formSheet
        var top = UIApplication.shared.connectedScenes
            .compactMap { ($0 as? UIWindowScene)?.keyWindow?.rootViewController }.first
        while let presented = top?.presentedViewController { top = presented }
        top?.present(picker, animated: true)
    }
    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        if let url = urls.first { onPick?(url) }
        onPick = nil
    }
    func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) { onPick = nil }
}

import SwiftUI
import MarkdownUI

struct ReplyView: View {
    let line: Line
    let streaming: Bool
    let regenerate: (() -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(line.model).font(.caption).foregroundStyle(.secondary)
            if streaming && line.text.isEmpty { ProgressView() }
            if !line.text.isEmpty {
                Markdown(line.text)
                    .markdownImageProvider(.asset)
                    .markdownInlineImageProvider(.asset)
                    .markdownTextStyle(\.link) { ForegroundColor(.copper) }
                    .markdownBlockStyle(\.codeBlock) { code in
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Text(code.language ?? "").font(.caption.monospaced())
                                Spacer()
                                CopyButton(text: code.content)
                            }
                            ScrollView(.horizontal) {
                                code.label.font(.system(.callout, design: .monospaced))
                                    .fixedSize(horizontal: true, vertical: false)
                            }
                        }.padding(12).background(Color.quiet, in: RoundedRectangle(cornerRadius: 14))
                    }
                    .textSelection(.enabled)
                    .environment(\.openURL, OpenURLAction { url in
                        guard ["http","https"].contains(url.scheme?.lowercased() ?? "") else { return .discarded }
                        return .systemAction
                    })
            }
            ForEach(Array((line.images ?? []).enumerated()),id:\.offset) { _, data in
                OutputImage(bytes:data,url:nil)
            }
            ForEach(line.remoteImages ?? [],id:\.self) { url in
                OutputImage(bytes:nil,url:url)
            }
            if let issue = line.issue { Text(issue).font(.callout).foregroundStyle(.secondary) }
            if !streaming, let seconds = line.duration {
                Metrics(input:line.input.map { String($0) } ?? "—",output:line.output.map { String($0) } ?? "—",seconds:seconds)
            }
            if !streaming {
                HStack(spacing: 20) {
                    if !line.text.isEmpty { CopyButton(text: line.text) }
                    if let regenerate {
                        Button("Regenerate", systemImage:"arrow.clockwise", action:regenerate).labelStyle(.iconOnly)
                    }
                }.foregroundStyle(.secondary).font(.subheadline)
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct CopyButton: View {
    let text: String
    @State private var copied = false
    var body: some View {
        Button("Copy", systemImage: copied ? "checkmark" : "doc.on.doc") {
            UIPasteboard.general.string = text
            copied = true
            Task { try? await Task.sleep(for:.seconds(1.5)); copied = false }
        }.labelStyle(.iconOnly)
    }
}

extension Color {
    static let canvas = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark ? UIColor(red:0.105,green:0.098,blue:0.09,alpha:1) :
            UIColor(red:0.977,green:0.972,blue:0.961,alpha:1)
    })
    static let copper = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark ? UIColor(red:0.89,green:0.58,blue:0.37,alpha:1) :
            UIColor(red:0.64,green:0.30,blue:0.15,alpha:1)
    })
    static let quiet = Color.primary.opacity(0.065)
}

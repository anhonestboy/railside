import AppKit
import RailsideCore
import SwiftUI

/// Raycast-style quick tools: calculator, lorem ipsum, text transforms, UUIDs, timestamps.
struct ToolsModule: NotchModule {
    let id = "tools"
    var title: String { L("Quick tools") }
    var tabTitle: String { L("Tools") }
    let symbol = "wand.and.stars"

    func gauges(_ context: ModuleContext) -> [RailGauge] {
        [RailGauge(id: "tools", moduleID: id, symbol: symbol, value: 0, label: "fx", caption: L("tools"),
                   tint: Theme.pink,
                   tooltip: [TooltipItem(L("Quick tools"), detail: L("Calculator, lorem ipsum, UUID, timestamps, text"), tint: Theme.pink)])]
    }

    func content(_ context: ModuleContext) -> AnyView {
        AnyView(ToolsView())
    }
}

private enum Tool: String, CaseIterable, Identifiable {
    case lorem, text, uuid, time
    var id: Self { self }

    var label: String {
        switch self {
        case .lorem: "Lorem"
        case .text: L("Text")
        case .uuid: "UUID"
        case .time: L("Time")
        }
    }
}

private struct ToolsView: View {
    @State private var tool: Tool = .lorem

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 8) {
                CalculatorCard()
                Picker("", selection: $tool) {
                    ForEach(Tool.allCases) { Text($0.label).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .padding(.top, 6)

                Group {
                    switch tool {
                    case .lorem: LoremTool()
                    case .text: TextTool()
                    case .uuid: UUIDTool()
                    case .time: TimeTool()
                    }
                }
                .card()
            }
        }
    }
}

// MARK: - Calculator

private struct CalculatorCard: View {
    @State private var input = ""

    var body: some View {
        let result = Calculator.evaluate(input)
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Image(systemName: "equal.square").font(.system(size: 15)).foregroundStyle(Theme.pink)
                TextField(L("Calculate: 12 × (3 + 4), 15% × 80, sqrt(2)…"), text: $input)
                    .textFieldStyle(.plain)
                    .font(.system(size: 15, design: .monospaced))
            }
            HStack {
                Text(result.map { "= " + Calculator.format($0) } ?? (input.isEmpty ? L("+ − × ÷ ^ % mod · sqrt sin cos log ln · pi e") : "…"))
                    .font(.system(size: result == nil ? 11 : 22, weight: .semibold, design: .rounded))
                    .foregroundStyle(result == nil ? Theme.faint : Theme.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .textSelection(.enabled)
                Spacer()
                if let result { CopyButton(text: Calculator.format(result, locale: Locale(identifier: "en_US_POSIX"))) }
            }
            .frame(minHeight: 30)
        }
        .card()
    }
}

// MARK: - Lorem ipsum

private struct LoremTool: View {
    @State private var count = 2
    @State private var unit: LoremIpsum.Unit = .paragraphs

    var body: some View {
        let text = LoremIpsum.generate(count, unit, seed: UInt64(count * 31 + unit.rawValue.count))
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Stepper(value: $count, in: 1...50) {
                    Text(verbatim: "\(count)").font(.system(size: 13, weight: .semibold)).monospacedDigit().frame(minWidth: 22)
                }
                Picker("", selection: $unit) {
                    Text(L("words")).tag(LoremIpsum.Unit.words)
                    Text(L("sentences")).tag(LoremIpsum.Unit.sentences)
                    Text(L("paragraphs")).tag(LoremIpsum.Unit.paragraphs)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                Spacer()
                CopyButton(text: text)
            }
            Text(text)
                .font(.system(size: 11.5))
                .foregroundStyle(Theme.muted)
                .lineLimit(7)
                .textSelection(.enabled)
        }
    }
}

// MARK: - Text transforms

private struct TextTool: View {
    @State private var input = ""
    @State private var transform: TextTransform = .camel

    var body: some View {
        let output = input.isEmpty ? "" : transform.apply(input)
        VStack(alignment: .leading, spacing: 8) {
            TextEditor(text: $input)
                .font(.system(size: 12, design: .monospaced))
                .scrollContentBackground(.hidden)
                .frame(height: 58)
                .padding(6)
                .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.white.opacity(0.05)))
                .overlay(alignment: .topLeading) {
                    if input.isEmpty {
                        Text(L("Paste or type text…")).font(.system(size: 12)).foregroundStyle(Theme.faint)
                            .padding(.horizontal, 11).padding(.vertical, 6).allowsHitTesting(false)
                    }
                }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 92), spacing: 4)], spacing: 4) {
                ForEach(TextTransform.allCases) { item in
                    Button { transform = item } label: {
                        Text(item.label)
                            .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                            .lineLimit(1)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 5)
                            .foregroundStyle(item == transform ? .black : Theme.text)
                            .background(RoundedRectangle(cornerRadius: 7).fill(item == transform ? Theme.pink : Color.white.opacity(0.07)))
                    }
                    .buttonStyle(.plain)
                }
            }
            HStack(alignment: .top) {
                Text(output ?? L("Can't convert this input"))
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(output == nil ? Theme.orange : Theme.text)
                    .lineLimit(5)
                    .textSelection(.enabled)
                Spacer()
                if let output, !output.isEmpty { CopyButton(text: output) }
            }
        }
    }
}

// MARK: - UUID

private struct UUIDTool: View {
    @State private var uuids = (0..<4).map { _ in UUID().uuidString }
    @State private var lowercase = true

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Toggle(L("lowercase"), isOn: $lowercase).toggleStyle(.switch).tint(Theme.purple).controlSize(.mini)
                Spacer()
                PillButton(title: L("Regenerate")) { uuids = (0..<4).map { _ in UUID().uuidString } }
            }
            ForEach(uuids, id: \.self) { uuid in
                let value = lowercase ? uuid.lowercased() : uuid
                HStack {
                    Text(value).font(.system(size: 11.5, design: .monospaced)).textSelection(.enabled)
                    Spacer()
                    CopyButton(text: value)
                }
            }
        }
    }
}

// MARK: - Timestamps

private struct TimeTool: View {
    @State private var input = ""

    var body: some View {
        let result = TimestampTool.parse(input)
        VStack(alignment: .leading, spacing: 6) {
            TextField(L("Unix time, milliseconds or ISO 8601 (empty = now)"), text: $input)
                .textFieldStyle(.plain)
                .font(.system(size: 12, design: .monospaced))
                .padding(.horizontal, 9)
                .padding(.vertical, 7)
                .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.white.opacity(0.05)))
            if let result {
                row(L("Unix (s)"), result.unixSeconds)
                row(L("Unix (ms)"), result.unixMilliseconds)
                row("ISO 8601", result.iso8601)
                row(L("Local"), result.local)
                row(L("Relative"), result.relative)
            } else {
                Text(L("Not a date I understand")).font(.system(size: 11.5)).foregroundStyle(Theme.orange)
            }
        }
    }

    private func row(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label).font(.system(size: 11)).foregroundStyle(Theme.muted).frame(width: 74, alignment: .leading)
            Text(value).font(.system(size: 11.5, design: .monospaced)).lineLimit(1).textSelection(.enabled)
            Spacer()
            CopyButton(text: value)
        }
    }
}
